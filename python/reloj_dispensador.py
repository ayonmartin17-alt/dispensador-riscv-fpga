#!/usr/bin/env python3
"""
Reloj simulado + botones del dispensador   (PC  <-USB->  ESP32  ->  DE10-Lite)

* Un dia simulado dura DIA_REAL_S segundos reales (300 s = 5 min).
* A las 8:00, 16:00 y 00:00 el reloj SE DETIENE PAUSA_S segundos y suena la alarma.
* Si el boton correcto se presiona, Python manda un pulso a la FPGA (via ESP32) y
  la FPGA dispensa. Un boton incorrecto, o uno fuera de hora, NO llega a la FPGA.
* Despues de la pausa el reloj sigue corriendo y todavia se acepta el boton hasta
  que pase 1 hora simulada. Si pasa esa hora sin presionar -> ADVERTENCIA (dosis omitida).

Uso:
    pip install pyserial
    python reloj_dispensador.py                 (busca el ESP32 solo)
    python reloj_dispensador.py --puerto COM5   (o /dev/ttyUSB0)
    python reloj_dispensador.py --dia 60        (dia de 1 min, para probar rapido)

Sin ESP32 funciona en "modo prueba": todo igual, pero solo imprime lo que mandaria.
Teclas 1, 2, 3 = botones 8 am, 4 pm, 12 am (tambien sirven los botones de la ventana
y los botones fisicos conectados al ESP32).
"""
import argparse
import queue
import threading
import time
import tkinter as tk
from tkinter import scrolledtext

try:
    import serial
    from serial.tools import list_ports
except ImportError:
    serial = None

# ----------------------------------------------------------------- configuracion
BAUDIOS = 115200
GRACIA_MIN = 60          # minutos simulados que se acepta el boton despues de la hora

# hora del dia (0-23) -> (numero de boton, texto de la hora, pastillas)
# Debe coincidir con el programa del procesador:
#   boton 1 = DOSE1 (par + ibu),  boton 2 = DOSE2 (nap + lor),  boton 3 = DOSE3 (par + asp)
DOSIS = {
    8:  (1, "8:00 am",  "Paracetamol + Ibuprofeno"),
    16: (2, "4:00 pm",  "Naproxeno + Loratadina"),
    0:  (3, "12:00 am", "Paracetamol + Aspirina"),
}


# ----------------------------------------------------------------- logica (sin GUI)
class Dispensador:
    """Reloj simulado y reglas de las dosis. No sabe nada de pantalla ni de serial."""

    def __init__(self, dia_real_s=300.0, hora_inicio=7.0, pausa_s=6.0, gracia_min=GRACIA_MIN):
        self.dia_real_s = dia_real_s
        self.min_por_s = 1440.0 / dia_real_s      # minutos simulados por segundo real
        self.t = hora_inicio * 60.0               # minutos simulados desde el inicio
        self.pausa_s = pausa_s
        self.gracia_min = gracia_min
        self.estado = "CORRIENDO"                 # CORRIENDO | PAUSADO
        self.pendiente = None                     # hora (0-23) de la dosis por confirmar
        self.t_dosis = 0.0                        # minuto simulado en que sono la alarma
        self.fin_pausa = 0.0                      # instante real en que termina la pausa
        self.alarma = False
        self.aviso = False

    # --- utilidades de presentacion
    def hora_texto(self):
        m = int(self.t) % 1440
        return "%02d:%02d" % (m // 60, m % 60)

    def dia(self):
        return int(self.t // 1440) + 1

    def proxima(self):
        """(hora de la proxima dosis, minutos simulados que faltan)."""
        h = int(self.t // 60) + 1
        while (h % 24) not in DOSIS:
            h += 1
        return h % 24, h * 60.0 - self.t

    # --- reloj
    def avanzar(self, ahora, dt):
        """Avanza dt segundos reales. Devuelve una lista de eventos."""
        eventos = []
        if self.estado == "PAUSADO":
            if ahora >= self.fin_pausa:
                self.estado = "CORRIENDO"
                eventos.append(("REANUDA", self.pendiente))
            return eventos

        t_ant = self.t
        self.t += dt * self.min_por_s

        # cruzamos una hora en punto que sea de dosis?
        for h in range(int(t_ant // 60) + 1, int(self.t // 60) + 1):
            if (h % 24) in DOSIS:
                self.t = h * 60.0                 # el reloj se frena justo en la hora
                self.pendiente = h % 24
                self.t_dosis = self.t
                self.estado = "PAUSADO"
                self.fin_pausa = ahora + self.pausa_s
                self.alarma = True
                self.aviso = False                # una alarma nueva limpia la advertencia vieja
                eventos.append(("ALARMA", self.pendiente))
                return eventos

        # paso la hora de gracia sin presionar?
        if self.pendiente is not None and self.t - self.t_dosis >= self.gracia_min:
            eventos.append(("OMITIDA", self.pendiente))
            self.pendiente = None
            self.alarma = False
            self.aviso = True
        return eventos

    # --- botones
    def presionar(self, n):
        """Devuelve ('OK', hora, min_tarde) | ('INCORRECTO', boton_esperado) | ('SIN_DOSIS',)."""
        if self.pendiente is None:
            return ("SIN_DOSIS",)
        esperado = DOSIS[self.pendiente][0]
        if n != esperado:
            return ("INCORRECTO", esperado)
        h = self.pendiente
        tarde = self.t - self.t_dosis
        self.pendiente = None
        self.alarma = False
        self.estado = "CORRIENDO"                 # si estaba en pausa, el reloj sigue
        return ("OK", h, tarde)


# ----------------------------------------------------------------- enlace serial
class Enlace:
    """Puerto serie con el ESP32. Sin ESP32 trabaja en modo prueba (solo imprime)."""

    def __init__(self, puerto=None):
        self.ser = None
        self.cola = queue.Queue()
        if serial is None:
            print("[enlace] pyserial no esta instalado (pip install pyserial) -> MODO PRUEBA")
            return
        puerto = puerto or self._buscar()
        if puerto is None:
            print("[enlace] no encontre el ESP32 -> MODO PRUEBA (usa --puerto COMx si esta conectado)")
            return
        try:
            self.ser = serial.Serial(puerto, BAUDIOS, timeout=0.2)
        except serial.SerialException as e:
            print("[enlace] no pude abrir %s: %s -> MODO PRUEBA" % (puerto, e))
            return
        print("[enlace] conectado a %s" % puerto)
        time.sleep(2)                             # el ESP32 se reinicia al abrir el puerto
        self.ser.reset_input_buffer()
        threading.Thread(target=self._leer, daemon=True).start()

    @staticmethod
    def _buscar():
        claves = ("cp210", "ch340", "ch910", "silicon labs", "wch", "usb serial", "usb-serial")
        for p in list_ports.comports():
            texto = ("%s %s" % (p.description, p.manufacturer)).lower()
            if any(k in texto for k in claves):
                return p.device
        return None

    def _leer(self):
        while True:
            try:
                linea = self.ser.readline().decode(errors="ignore").strip()
            except (serial.SerialException, OSError):
                self.cola.put("ERROR: se perdio la conexion con el ESP32")
                return
            if linea:
                self.cola.put(linea)

    def enviar(self, cmd):
        print("[->ESP32] " + cmd)
        if self.ser:
            try:
                self.ser.write((cmd + "\n").encode())
            except (serial.SerialException, OSError):
                self.cola.put("ERROR: no pude escribir en el ESP32")

    def leer(self):
        while not self.cola.empty():
            yield self.cola.get()

    def cerrar(self):
        if self.ser:
            self.ser.close()


# ----------------------------------------------------------------- ventana
class App:
    def __init__(self, root, logica, enlace):
        self.root, self.L, self.enlace = root, logica, enlace
        self.ultimo = time.monotonic()
        self.prox_bip = 0.0

        root.title("Dispensador de pastillas - reloj simulado")
        root.configure(padx=16, pady=12)
        self.color_normal = root.cget("bg")

        self.lbl_hora = tk.Label(root, font=("Consolas", 64, "bold"))
        self.lbl_hora.pack()
        self.lbl_dia = tk.Label(root, font=("Segoe UI", 12))
        self.lbl_dia.pack()
        self.lbl_estado = tk.Label(root, font=("Segoe UI", 16, "bold"), width=48, height=2)
        self.lbl_estado.pack(pady=6)
        self.lbl_aviso = tk.Label(root, font=("Segoe UI", 14, "bold"), fg="#b00020")
        self.lbl_aviso.pack()

        fila = tk.Frame(root)
        fila.pack(pady=10)
        for h, (n, txt, pastillas) in sorted(DOSIS.items(), key=lambda kv: kv[1][0]):
            tk.Button(fila, text="[%d]  %s\n%s" % (n, txt, pastillas), width=26, height=3,
                      command=lambda n=n: self.pulsar(n)).grid(row=0, column=n - 1, padx=6)
            root.bind(str(n), lambda e, n=n: self.pulsar(n))

        self.log = scrolledtext.ScrolledText(root, height=10, width=90, state="disabled")
        self.log.pack()

        root.protocol("WM_DELETE_WINDOW", self.cerrar)
        self.escribir("Reloj iniciado. Primera dosis a las 8:00 am.")
        self.tick()

    # --- utilidades
    def escribir(self, texto):
        self.log.configure(state="normal")
        self.log.insert("end", "[Dia %d %s] %s\n" % (self.L.dia(), self.L.hora_texto(), texto))
        self.log.see("end")
        self.log.configure(state="disabled")

    def pulsar(self, n):
        """Un boton (de la ventana, del teclado o fisico en el ESP32)."""
        r = self.L.presionar(n)
        if r[0] == "OK":
            _, h, tarde = r
            self.enlace.enviar("B%d" % n)         # pulso hacia la FPGA
            self.enlace.enviar("A0")              # apaga la alarma
            extra = "" if tarde == 0 else " (%d min tarde)" % round(tarde)
            self.escribir("Dosis de %s dispensada%s." % (DOSIS[h][1], extra))
        elif r[0] == "INCORRECTO":
            self.escribir("Boton %d incorrecto: ahora toca el boton %d. No se envio a la FPGA." % (n, r[1]))
        else:
            self.escribir("Boton %d ignorado: no hay ninguna dosis pendiente." % n)

    def manejar(self, ev):
        if ev[0] == "ALARMA":
            n, txt, pastillas = DOSIS[ev[1]]
            self.enlace.enviar("W0")
            self.enlace.enviar("A1")
            self.escribir("ALARMA %s: %s -> presiona el boton %d. Reloj detenido %.0f s."
                          % (txt, pastillas, n, self.L.pausa_s))
        elif ev[0] == "REANUDA":
            self.escribir("El reloj sigue corriendo; la dosis todavia se puede confirmar.")
        elif ev[0] == "OMITIDA":
            self.enlace.enviar("A0")
            self.enlace.enviar("W1")
            self.escribir("ADVERTENCIA: paso 1 hora y NO se presiono el boton de las %s." % DOSIS[ev[1]][1])

    # --- ciclo principal (cada 50 ms)
    def tick(self):
        ahora = time.monotonic()
        dt, self.ultimo = ahora - self.ultimo, ahora

        for linea in self.enlace.leer():          # lo que manda el ESP32
            if len(linea) == 2 and linea[0] == "P" and linea[1] in "123":
                self.pulsar(int(linea[1]))        # boton fisico
            else:
                self.escribir("ESP32: " + linea)

        for ev in self.L.avanzar(ahora, dt):
            self.manejar(ev)

        self.dibujar(ahora)
        if self.L.alarma and ahora >= self.prox_bip:
            self.root.bell()
            self.prox_bip = ahora + 1.0
        self.root.after(50, self.tick)

    def dibujar(self, ahora):
        L = self.L
        self.lbl_hora.config(text=L.hora_texto())
        self.lbl_dia.config(text="Dia %d   |   1 dia = %.0f s reales" % (L.dia(), L.dia_real_s))

        if L.pendiente is not None:
            n, txt, pastillas = DOSIS[L.pendiente]
            if L.estado == "PAUSADO":
                texto = "ALARMA %s: presiona el boton %d\nReloj detenido %.0f s" % (
                    txt, n, max(0.0, L.fin_pausa - ahora))
            else:
                texto = "Dosis de %s PENDIENTE: boton %d\nFaltan %.0f min simulados" % (
                    txt, n, max(0.0, L.gracia_min - (L.t - L.t_dosis)))
            if int(ahora * 2) % 2 == 0:
                bg, fg = "#c62828", "white"
            else:
                bg, fg = "#ffcdd2", "#c62828"
        else:
            h, falta = L.proxima()
            texto = "Reloj en marcha\nProxima dosis: %s (en %.0f min simulados)" % (DOSIS[h][1], falta)
            bg, fg = self.color_normal, "black"
        self.lbl_estado.config(text=texto, bg=bg, fg=fg)

        self.lbl_aviso.config(text="ADVERTENCIA: dosis anterior OMITIDA" if L.aviso else "")

    def cerrar(self):
        self.enlace.enviar("A0")
        self.enlace.enviar("W0")
        self.enlace.cerrar()
        self.root.destroy()


# ----------------------------------------------------------------- main
def main():
    ap = argparse.ArgumentParser(description="Reloj simulado del dispensador")
    ap.add_argument("--puerto", help="ej. COM5 o /dev/ttyUSB0 (si no se da, se busca solo)")
    ap.add_argument("--dia", type=float, default=300.0, help="segundos reales por dia simulado (300 = 5 min)")
    ap.add_argument("--pausa", type=float, default=6.0, help="segundos que se detiene el reloj en cada dosis")
    ap.add_argument("--inicio", type=float, default=7.0, help="hora simulada de arranque (7 = 07:00)")
    args = ap.parse_args()

    enlace = Enlace(args.puerto)
    logica = Dispensador(args.dia, args.inicio, args.pausa)
    root = tk.Tk()
    App(root, logica, enlace)
    root.mainloop()


if __name__ == "__main__":
    main()
