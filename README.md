Proyecto final de **Sistemas Embebidos** (UDLAP, diciembre de 2026). El reporte está en `docs/`.

Proyecto final de **Arquitecturas Computacionales** (UDLAP, noviembre de 2026).

Un procesador RISC-V multiciclo descrito en Verilog, que corre en una FPGA **DE10-Lite**, controla un dispensador de medicinas con cinco contenedores y tres dosis al día. Un **reloj simulado en Python** (un día dura 180 s en la demostración) y un **ESP32** agregan la alarma de cada dosis, una pausa para presionar el botón y una advertencia si una dosis se omite.

**Video del funcionamiento:** https://youtu.be/K9QS3CesiQQ

![Montaje funcionando](docs/img/montaje_funcionando.jpg)

## Objetivo

Diseñar e implementar en una FPGA un sistema embebido para dispensar medicinas, controlado por un procesador RISC-V propio, y complementarlo con una alarma de horario y detección de dosis omitida mediante un ESP32 y un programa en Python.

Objetivos específicos:

- Describir en Verilog un procesador RISC-V multiciclo (ALU, decodificador, unidad de control, banco de registros y memorias) e integrarlo en la tarjeta DE10-Lite.
- Escribir en lenguaje máquina el programa que cuenta las pastillas, enciende los LEDs de dosis y avisa cuando quedan pocas.
- Agregar un reloj simulado (un día de 180 s) con alarma, pausa y advertencia de dosis omitida, usando un ESP32 y Python como interfaz y supervisión.
- Verificar el sistema con simulación, pruebas en la tarjeta y un análisis de tiempos y recursos.
- Dejar el proyecto reproducible en un repositorio de GitHub.

Objetivos específicos:

- Describir en Verilog la ALU (suma, multiplicación, operaciones lógicas, corrimientos y comparación para los saltos) y los demás bloques del procesador: PC, ROM, IR, decoder, banco de registros y RAM.
- Controlar esos bloques con una unidad de control multiciclo (máquina de estados que ejecuta cada instrucción en varios pasos).
- Conectar el procesador con el exterior: los botones se leen como un registro y los contadores, displays y LEDs se escriben en otros registros.
- Escribir en lenguaje máquina RISC-V el programa del dispensador y guardarlo en un archivo de texto que la ROM lee al iniciar.
- Agregar un reloj simulado con alarma, conectado con un ESP32 y Python, sin modificar el procesador.

## ¿Qué hace?

- Cada contenedor empieza con **9 pastillas** y cada botón quita 1 pastilla a dos contenedores.
- Los **LEDs** muestran qué pastillas se dispensaron y los **displays** muestran cuántas quedan.
- Cuando un contenedor llega a **2**, se enciende su LED de advertencia (poco stock) y sigue encendido hasta el **reset**.
- Al inicio solo funciona el botón de 8 am. Si se presionan dos botones a la vez, no pasa nada.

| Botón | Valor en `x31` | Pastillas | LEDs de dosis |
|---|---|---|---|
| 8 am | 1 | Paracetamol + Ibuprofeno | `10010` |
| 4 pm | 2 | Naproxeno + Loratadina | `01100` |
| 12 am | 4 | Paracetamol + Aspirina | `10001` |

## Cómo está construido

![Arquitectura del sistema](docs/img/arquitectura_sistema.png)

**FPGA (`fpga/`)**

| Módulo | ¿Qué hace? |
|---|---|
| `top_dispensador` | Une todas las partes y conecta la tarjeta con el procesador (incluye el sincronizador de botones y reset) |
| `freq_divider` | Baja el reloj de 50 MHz a 500 Hz |
| `seg7` | Convierte un número de 0 a 9 en el dibujo del display |
| `riscv_dispensador` | Procesador completo: PC, ROM, IR, decoder, unidad de control, registros, ALU y RAM |
| `rom` | Guarda el programa; lo lee de `programa_dispensador.txt` con `$readmemh` |
| `decoder` | Separa los campos de la instrucción |
| `uc_simple` | Unidad de control: máquina de 11 estados |
| `alu_riscv` | Hace sumas, multiplicaciones, operaciones lógicas y corrimientos, y decide si se salta |
| `regfile` | Banco de registros; sus salidas van a los displays y a los LEDs |
| `pipo_register` | Registros del PC y de la instrucción |
| `ram` | Memoria de datos |

**Registros que usa el programa**

| Registro | Uso |
|---|---|
| `x1` a `x5` | Contadores: paracetamol, naproxeno, loratadina, ibuprofeno y aspirina (inician en 9) |
| `x6` | LEDs de dosis (un bit por medicina) |
| `x7` | LEDs de advertencia (un bit por medicina) |
| `x8` | Registro temporal para comparar |
| `x31` | Botones (solo lectura): 1 = 8 am, 2 = 4 pm, 4 = 12 am |

El programa usa solo `addi`, `beq` y `bne`. Cada línea de `programa_dispensador.txt` es una instrucción de 32 bits en hexadecimal; lo que sigue a `//` es un comentario. La ROM tiene 64 líneas.

## Estructura del repositorio

```
dispensador-riscv-fpga/
├── fpga/                      Fuentes Verilog + programa del procesador
│   ├── top_dispensador.v ... ram.v
│   └── programa_dispensador.txt
├── esp32/esp32_dispensador/   Código del ESP32 (Arduino)
├── python/                    Reloj simulado y ventana (Python)
└── docs/                      Reporte e imágenes
```

> `programa_dispensador.txt` está junto a los `.v` porque `rom.v` lo busca con una ruta relativa a la carpeta del proyecto de Quartus (ver *Cómo usarlo → FPGA*).

## Requisitos

- Tarjeta **DE10-Lite** y **Quartus Prime** (con el programador USB).
- Un **ESP32** (probado como "ESP32 Dev Module") con cable USB de datos.
- Un botón en el protoboard para el reset y cables jumper.
- **Python 3** con `pyserial` (`tkinter` viene incluido en Windows; en Linux: `sudo apt install python3-tk`).
- **Arduino IDE** con el paquete *esp32 by Espressif Systems*.

## Cómo usarlo

### 1. FPGA

El repositorio guarda los fuentes (Verilog y el programa del procesador). No incluye el archivo de proyecto de Quartus (`.qpf` / `.qsf`), así que hay que crear uno:

1. En Quartus Prime crea un proyecto nuevo **dentro de la carpeta `fpga/`** para la DE10-Lite (dispositivo `10M50DAF484C7G`) y agrega todos los archivos de esa carpeta. Así `rom.v` encuentra `programa_dispensador.txt`.
2. Elige `top_dispensador` como módulo principal (*top-level entity*).
3. Asigna los pines en el *Pin Planner* con ayuda del manual de la DE10-Lite. Los puertos del módulo principal son:

| Puerto | Dirección | Se conecta a |
|---|---|---|
| `clk50` | entrada | Reloj de 50 MHz de la tarjeta |
| `rst_n` | entrada | Botón de reset (activo en bajo), en el protoboard |
| `btn_n[0]`, `btn_n[1]`, `btn_n[2]` | entrada | 3 pines de la GPIO, los que reciben los pulsos del ESP32 (activos en bajo) |
| `led_disp[4:0]` | salida | `LEDR4` a `LEDR0` (bit 4 = paracetamol, bit 0 = aspirina): qué pastillas se dispensaron |
| `led_warn[4:0]` | salida | `LEDR9` a `LEDR5` (bit 4 = paracetamol, bit 0 = aspirina): advertencia de poco stock |
| `hex_par`, `hex_nap`, `hex_lor`, `hex_ibu`, `hex_asp` (`[6:0]`) | salida | `HEX4`, `HEX3`, `HEX2`, `HEX1`, `HEX0`, en ese orden (segmentos activos en bajo) |

4. Compila y programa la tarjeta con el programador de Quartus. Los displays deben mostrar `99999`.

### 2. ESP32

1. En Arduino IDE, agrega a *File → Preferences → Additional boards manager URLs*:
   `https://espressif.github.io/arduino-esp32/package_esp32_index.json`
2. Instala *esp32 by Espressif Systems* en el Boards Manager y elige la placa **ESP32 Dev Module** y su puerto.
3. Abre `esp32/esp32_dispensador/esp32_dispensador.ino` y súbelo.
4. Prueba en el Serial Monitor (115200 baudios, "New Line"): debe salir `READY`. Al mandar `B1`, la FPGA dispensa la dosis de 8 am.

### 3. Python

```bash
cd python
pip install -r requirements.txt
python reloj_dispensador.py --puerto COM7 --dia 162 --pausa 6
```

Con `--dia 162 --pausa 6` un día completo dura 180 s, que es la escala de demostración del reporte. Sin esas opciones, un día dura 300 s.

Cierra el Serial Monitor antes de ejecutarlo, porque ocupa el puerto. Si no se da `--puerto`, el programa busca el ESP32 solo; si no lo encuentra, entra en **modo prueba** (todo funciona, pero solo imprime lo que mandaría).

| Opción | Qué hace | Valor por omisión |
|---|---|---|
| `--puerto` | Puerto del ESP32 (`COM7`, `/dev/ttyUSB0`...) | se busca solo |
| `--dia` | Segundos reales que dura un día simulado | 300 |
| `--pausa` | Segundos que se detiene el reloj en cada dosis | 6 |
| `--inicio` | Hora simulada de arranque | 7 (07:00) |

Los botones de dosis son los tres de la ventana; también sirven las teclas **1**, **2** y **3**.

![Ventana de Python](docs/img/ventana_python.png)

## Conexiones

El ESP32 hace de puente entre la computadora y la FPGA. Ambos trabajan a 3.3 V, así que se conectan directo con **GND común**.

| ESP32 | Va a | Función |
|---|---|---|
| GPIO 25 | Pin de la GPIO de la DE10-Lite asignado a `btn_n[0]` | Pulso de 8 am |
| GPIO 26 | Pin asignado a `btn_n[1]` | Pulso de 4 pm |
| GPIO 27 | Pin asignado a `btn_n[2]` | Pulso de 12 am |
| GPIO 2 | LED integrado del ESP32 | Alarma (parpadea) |
| GND | GND de la DE10-Lite | Referencia común |

El botón de **reset** va directo a la FPGA (`rst_n`), no pasa por el ESP32.

El código del ESP32 también prevé tres botones físicos (GPIO 32, 33 y 18), un LED de advertencia (GPIO 22) y un buzzer (GPIO 21), pero en esta versión no se conectaron: los botones de dosis son los de la ventana y la advertencia se ve en la ventana.

## Reloj simulado y alarma

![Línea de tiempo de una dosis](docs/img/linea_tiempo_dosis.png)

- Un día simulado dura `--dia` segundos reales (300 s = 5 min), así que 1 hora simulada dura 12.5 s.
- A las **8:00, 16:00 y 00:00** el reloj se detiene (`--pausa`) y suena la alarma: la ventana parpadea y el LED del ESP32 también.
- Solo el botón de la dosis pendiente llega a la FPGA. Un botón equivocado, o uno presionado sin dosis pendiente, se ignora y se anota en el registro.
- Después de la pausa el reloj sigue corriendo y el botón todavía se acepta durante 1 hora simulada. Si pasa ese tiempo sin presionarlo, aparece la **advertencia de dosis omitida**.

Tiempos (calculados a partir de los parámetros):

| | `--dia 300` | `--dia 120` |
|---|---|---|
| 1 hora simulada | 12.5 s | 5 s |
| De una dosis a la siguiente (8 h) | 100 s | 40 s |
| Pausa en cada dosis | 6 s | 6 s |
| Tiempo para presionar (pausa + 1 h simulada) | 18.5 s | 11 s |
| Un día completo con las 3 pausas | 5 min 18 s | 2 min 18 s |

### Mensajes entre Python y el ESP32

Texto, una orden por línea, a 115200 baudios.

| Mensaje | Sentido | Qué hace |
|---|---|---|
| `B1`, `B2`, `B3` | Python → ESP32 | Pulso de 300 ms hacia la FPGA (8 am, 4 pm, 12 am) |
| `A1` / `A0` | Python → ESP32 | Enciende / apaga la alarma |
| `W1` / `W0` | Python → ESP32 | Enciende / apaga la advertencia (LED en GPIO 22, si se conecta) |
| `P1`, `P2`, `P3` | ESP32 → Python | Botón físico presionado (si se conectan) |
| `READY`, `OK Bn` | ESP32 → Python | El ESP32 arrancó / se envió el pulso `Bn` |

El pulso dura 300 ms porque el procesador revisa los botones cada ~70 ms; uno más corto podría pasar sin verse. Las líneas hacia la FPGA son activas en bajo, igual que `btn_n`.

## Limitaciones

- La comunicación va en un solo sentido: Python no sabe cuántas pastillas quedan ni si la FPGA se reseteó. **Después de un reset de la FPGA, reinicia el script**, porque el programa vuelve a esperar el botón de 8 am al inicio (por eso el reloj arranca a las 07:00).
- El programa no impide que un contador baje de 0. Al pasar de 0 el display se apaga (se ve en la foto con el paracetamol).

## Autores

- Sarahi Juárez García
- Martín Ayón Castañeda

Universidad de las Américas Puebla (UDLAP), Sistemas Embebidos.

---

**Nota sobre Quartus:** el proyecto de Quartus (`.qpf` y `.qsf`) no se incluye en el repositorio. Las asignaciones de pines se describen arriba por nombre de puerto y de tarjeta. Para `btn_n[0]`, `btn_n[1]` y `btn_n[2]` sirve cualquier pin GPIO libre del header, siempre que coincida con los cables del ESP32 (Tabla de conexiones).
