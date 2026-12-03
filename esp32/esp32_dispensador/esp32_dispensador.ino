/*
  ESP32 = puente entre Python (USB/serial) y la DE10-Lite

  Python -> ESP32 (una orden por linea, 115200 baud):
    B1 / B2 / B3   pulso de ~300 ms en la linea hacia la FPGA (8 am / 4 pm / 12 am)
    A1 / A0        alarma encendida / apagada   (LED integrado parpadea + buzzer)
    W1 / W0        advertencia encendida / apagada (LED fijo)

  ESP32 -> Python:
    READY          el ESP32 arranco
    P1 / P2 / P3   se presiono el boton fisico 1 / 2 / 3 (Python decide si lo acepta)
    OK Bn          se envio el pulso Bn a la FPGA

  Las lineas hacia la FPGA son ACTIVAS EN BAJO igual que btn_n[2:0] del top:
  reposo = 3.3 V (HIGH), "boton presionado" = 0 V (LOW).
*/

// ---------------- Pines (ESP32 DevKit) ----------------
const uint8_t BTN_IN[3]   = {32, 33, 18};   // botones fisicos 8am, 4pm, 12am (otra pata a GND)
const uint8_t FPGA_OUT[3] = {25, 26, 27};   // -> btn_n[0], btn_n[1], btn_n[2] de la DE10-Lite
const uint8_t PIN_LED_ALARMA = 2;           // LED integrado de la tarjeta
const uint8_t PIN_LED_AVISO  = 22;          // LED externo (con resistencia de 330 ohm)
const uint8_t PIN_BUZZER     = 21;          // buzzer activo (opcional)

// ---------------- Tiempos ----------------
// El procesador revisa los botones a 500 Hz y una vuelta del POLL tarda ~70 ms,
// por eso el pulso debe durar bastante mas que eso.
const unsigned long PULSO_MS  = 300;
const unsigned long REBOTE_MS = 40;

// ---------------- Estado ----------------
bool alarma = false;
bool aviso  = false;
bool pulsando[3]            = {false, false, false};
unsigned long finPulso[3]   = {0, 0, 0};
bool nivelPrev[3]           = {HIGH, HIGH, HIGH};
unsigned long tCambio[3]    = {0, 0, 0};

char bufRx[16];
uint8_t nRx = 0;

// ---------------- Ordenes desde Python ----------------
void procesar(const char* cmd) {
  if (cmd[0] == 'B' && cmd[1] >= '1' && cmd[1] <= '3' && cmd[2] == '\0') {
    uint8_t i = cmd[1] - '1';
    digitalWrite(FPGA_OUT[i], LOW);              // "boton presionado" para la FPGA
    pulsando[i] = true;
    finPulso[i] = millis() + PULSO_MS;
    Serial.print("OK B");
    Serial.println(i + 1);
  } else if (!strcmp(cmd, "A1")) { alarma = true;
  } else if (!strcmp(cmd, "A0")) { alarma = false;
  } else if (!strcmp(cmd, "W1")) { aviso = true;
  } else if (!strcmp(cmd, "W0")) { aviso = false;
  }
}

void leerSerial() {
  while (Serial.available()) {
    char c = Serial.read();
    if (c == '\n') {
      bufRx[nRx] = '\0';
      procesar(bufRx);
      nRx = 0;
    } else if (c != '\r' && nRx < sizeof(bufRx) - 1) {
      bufRx[nRx++] = c;
    }
  }
}

// ---------------- Botones fisicos -> Python ----------------
void leerBotones() {
  for (uint8_t i = 0; i < 3; i++) {
    bool nivel = digitalRead(BTN_IN[i]);
    if (nivel != nivelPrev[i] && millis() - tCambio[i] > REBOTE_MS) {
      tCambio[i] = millis();
      nivelPrev[i] = nivel;
      if (nivel == LOW) {                        // flanco de bajada = presionado
        Serial.print("P");
        Serial.println(i + 1);
      }
    }
  }
}

// ---------------- Fin de los pulsos hacia la FPGA ----------------
void actualizarPulsos() {
  for (uint8_t i = 0; i < 3; i++) {
    if (pulsando[i] && (long)(millis() - finPulso[i]) >= 0) {
      digitalWrite(FPGA_OUT[i], HIGH);           // suelta el "boton"
      pulsando[i] = false;
    }
  }
}

// ---------------- LEDs y buzzer ----------------
void actualizarIndicadores() {
  bool parpadeo = ((millis() / 250) % 2) == 0;
  digitalWrite(PIN_LED_ALARMA, alarma ? parpadeo : LOW);
  digitalWrite(PIN_BUZZER,     alarma ? parpadeo : LOW);
  digitalWrite(PIN_LED_AVISO,  aviso ? HIGH : LOW);
}

void setup() {
  Serial.begin(115200);
  for (uint8_t i = 0; i < 3; i++) {
    pinMode(BTN_IN[i], INPUT_PULLUP);
    pinMode(FPGA_OUT[i], OUTPUT);
    digitalWrite(FPGA_OUT[i], HIGH);             // reposo = no presionado
  }
  pinMode(PIN_LED_ALARMA, OUTPUT);
  pinMode(PIN_LED_AVISO, OUTPUT);
  pinMode(PIN_BUZZER, OUTPUT);
  Serial.println("READY");
}

void loop() {
  leerSerial();
  leerBotones();
  actualizarPulsos();
  actualizarIndicadores();
}
