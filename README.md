# 🧫 BioTherm — Incubadora Bacteriológica con PIC16F887

Sistema Electrónico Programable (SEP) de control térmico autónomo para incubación de muestras biológicas, desarrollado como Trabajo Práctico Integrador (TPI) de la materia **Electrónica Digital II** — Facultad de Ciencias Exactas, Físicas y Naturales, Universidad Nacional de Córdoba (UNC).

---

## 📋 Descripción del Proyecto

**BioTherm** es una incubadora bacteriana de bajo costo diseñada para laboratorios de microbiología de bajo recurso (centros de salud rurales, instituciones educativas). Monitorea en tiempo real la **temperatura interna** (sensor LM35) y el **estado de apertura de la tapa** (fotorresistencia LDR), y activa de forma autónoma un elemento calefactor de 5W mediante control On-Off (Bang-Bang) cuando la temperatura desciende por debajo del umbral preestablecido (30 °C).

El operador puede navegar entre pantallas de visualización (°C, °F, Lux) mediante un teclado matricial 1×3, y los datos se muestran en un módulo de 4 displays de 7 segmentos multiplexados. Además, el sistema transmite telemetría en tiempo real a una PC mediante UART (CP2102), donde un dashboard en Python grafica la temperatura en tiempo real.

---

## 🎯 Características Principales

| Subsistema | Componente | Función |
|------------|-----------|---------|
| **MCU** | PIC16F887 (Microchip) | Núcleo de 8 bits, cristal 4 MHz, ADC 10 bits, Timer 0, EUSART |
| **Sensor de temperatura** | LM35 | Lectura analógica de temperatura (°C) en canal AN0 |
| **Sensor de apertura** | LDR (fotorresistencia) | Detección de apertura de tapa mediante iluminancia en canal AN1 |
| **Control térmico** | Resistencia calefactora 5W | Control Bang-Bang (On-Off) a 30 °C |
| **Aislamiento galvánico** | Optoacoplador PC817 | Separa lógica 5V de potencia 12V |
| **Driver de potencia** | Transistor TIP31 | Conmutación del actuador de 12V |
| **Comunicación** | CP2102 (USB-UART TTL) | Telemetría en tiempo real a PC |
| **Visualización** | 4 displays 7 segmentos | Multiplexados por interrupción TMR0 |
| **Señalización óptica** | LEDs Verde / Rojo / Amarillo | Rango normal / Alarma / Actuador activo |
| **Señalización acústica** | Buzzer piezoeléctrico activo | Alarma tras 7 s de tapa abierta |
| **Entrada de datos** | Teclado matricial 1×3 | Selección °C / °F / Lux (pull-ups internas) |
| **Dashboard PC** | Python + matplotlib | Gráficos tiempo real + registro CSV |

---

## 🏗️ Arquitectura del Sistema

El sistema se organiza en 6 subsistemas (SSE):

1. **SSE.1 — Interfaz con Usuario**: LEDs, buzzer, teclado matricial, 4 displays 7-segmentos.
2. **SSE.2 — Etapa de Control**: PIC16F887 como unidad central de procesamiento.
3. **SSE.3 — Etapa de Adquisición**: Sensores LM35 (temperatura) y LDR (iluminancia/apertura).
4. **SSE.4 — Etapa de Aislamiento**: Optoacoplador PC817 (aislamiento galvánico 5V ↔ 12V).
5. **SSE.5 — Etapa de Potencia**: Transistor TIP31 + resistencia calefactora 5W.
6. **SSE.6 — Etapa de Comunicación**: CP2102 USB-UART TTL hacia la PC.

![Diagrama de bloques del SEP](images/diagrama_bloques_sep.png)

---

## ⚙️ Firmware (Assembler — MPLAB X)

El firmware está escrito en **lenguaje ensamblador** para el PIC16F887, desarrollado y compilado en **MPLAB X IDE** de Microchip.

**Archivo principal:** `firmware/G6_TPI_EDII.asm`

### Funcionamiento punto por punto

1. **Inicialización (`INICIO`)** — Configura puertos (TRIS), pull-ups internas del Puerto B, ADC (justificación a derecha), Timer 0 e interrupciones globales.
2. **Bucle principal (`LOOP_PRINCIPAL`)** — En cada ciclo se muestrean ambos canales analógicos en registros separados: `ADC_H`/`ADC_L` para la temperatura (LM35 en AN0) y `LDR_H`/`LDR_L` para el estado de la tapa (LDR en AN1), evitando colisiones de memoria entre lecturas.
3. **Máquina de estados (FSM)** — Según `ESTADO_FSM` (0=°C, 1=°F, 2=Lux), se ramifica a `CALC_CELSIUS`, `CALC_FAHRENHEIT` o `CALC_LUX`.
4. **Cálculo de temperatura** — Acondicionamiento digital por desplazamientos de bits (`RLF`, `RRF`) que multiplica el valor crudo por 4,5 (calibración empírica contra caída de tensión en el bus lógico). Conversión a BCD para display.
5. **Cálculo Fahrenheit** — Álgebra de punto fijo: `°F = (°C × 1,8) + 320` (entero escalado).
6. **Cálculo Lux** — Caracterización por tramos (lookup table empírica) sobre `ADRESH`, ya que calcular logaritmos en un MCU de 8 bits en assembler puro es inviable. Devuelve códigos BCD fijos (0L a 99L, con L en 0x38 en cátodo común, sin punto decimal).
7. **Evaluación de alarmas (`EVAL_ALARMAS`)** — Si T < 30 °C: activa calefacción, LED rojo fijo, LED amarillo. Si T normal: LED verde.
8. **Detección de puerta (`EVAL_PUERTA`)** — Lee LDR; si hay luz (tapa abierta), incrementa `CONT_LDR` y parpadea LED rojo. Tras 7 s, activa buzzer.
9. **Polling de botones (`POLL_BOTONES`)** — Escaneo no bloqueante a 50 Hz (cada 20 ms) de RB0, RB1, RB2 con antirrebote por software. Cambia el estado de la FSM.
10. **Multiplexado de displays (`ISR_TMR0`)** — Interrupción por desbordamiento de Timer 0 que barre los 4 dígitos secuencialmente (efecto de persistencia retiniana).
11. **Comunicación UART (`SSE.6`)** — Envía telemetría de **temperatura** por EUSART al CP2102 para el dashboard de Python.

### Conversión de temperatura (detalle técnico)

El bus lógico mide 4,77 V en lugar de 5 V, por lo que el quantum real es 4,65 mV/bit. El firmware compensa por software multiplicando el valor crudo del ADC por 4,5 mediante desplazamientos aritméticos:

```
valor_corregido = (adc << 2) + (adc >> 1)   ; adc × 4,5
```

Luego convierte el resultado binario de 16 bits a BCD (centenas, decenas, unidades) para visualizar en los displays.

---

## 🖥️ Dashboard de Python (Tiempo Real)

**Archivo:** `dashboard/monitor_incubadora.py`

Lee por puerto serial (COM3 a 9600 baudios) los datos de **temperatura** que envía el PIC y los grafica en tiempo real con `matplotlib`. Guarda un registro histórico en `registro_incubadora.csv`.

**Requisitos:**
```bash
pip install pyserial matplotlib
```

**Uso:**
```bash
python dashboard/monitor_incubadora.py
```

*Cambia `PUERTO = 'COM3'` por el puerto que asigne Windows al conectar el adaptador CP2102.*

---

## 📂 Estructura del Repositorio

```
BioTherm-IncubadoraBacteriologica-ED2/
├── dashboard/
│   ├── monitor_incubadora.py # Dashboard Python en tiempo real
│   └── registro_incubadora.csv # Ejemplo de registro (vacío)
├── firmware/
│   └── G6_TPI_EDII.asm       # Código fuente en assembler (PIC16F887)
├── images/
│   ├── diagrama_bloques_sep.png  # Diagrama de bloques del SEP
│   ├── incubadora_caja.jpg       # Incubadora con aislamiento y sensores
│   ├── pcb_componentes.jpg       # Placa perforada con todos los componentes
│   └── sistema_completo.jpg      # Sistema completo en funcionamiento
├── informe/
│   └── G6_TPI_EDII.pdf         # Informe completo del TPI
├── .gitignore                # Archivos ignorados por Git
├── CONTRIBUTING.md           # Guía de contribución
├── LICENSE                   # Licencia MIT (educativa)
└── README.md                 # Esta documentación
```

---

## 🛠️ Cómo Compilar el Firmware

1. Instala **MPLAB X IDE v5.35** con el compilador/ensamblador **MPASM** de Microchip (versiones posteriores a v5.40 eliminaron MPASM y lo reemplazan por pic-as, incompatible con esta sintaxis `.asm`).
2. Crea un nuevo proyecto para `PIC16F887`.
3. Agrega `firmware/G6_TPI_EDII.asm` al proyecto.
4. Configura los bits de configuración (`__CONFIG`) ya incluidos en el archivo:
   - Oscilador: XT (4 MHz)
   - Watchdog Timer: OFF
   - MCLR: ON
   - Code Protect: OFF
5. Compila y graba el `.hex` resultante en el PIC16F887 mediante tu programador (PICkit, etc.).

---

## 🔌 Esquema de Conexiones (Resumen)

| Pin PIC | Función | Conectado a |
|---------|---------|-------------|
| AN0 / RA0 | Entrada analógica | Sensor LM35 (temperatura) |
| AN1 / RA1 | Entrada analógica | LDR (divisor de tensión, estado de tapa) |
| RA2 | Salida digital | LED Verde (rango normal) |
| RA3 | Salida digital | LED Rojo (alarma) |
| RA4 | Salida digital | Transistor driver del buzzer piezoeléctrico |
| RE0 | Salida digital | LED Amarillo + Optoacoplador PC817 → TIP31 → Calefactor (en paralelo, con resistencias independientes) |
| RB0, RB1, RB2 | Entrada (pull-up) | Pulsadores °C / °F / Lux |
| RC0–RC3 | Salida digital | 4 transistores NPN de multiplexado (selección de dígitos displays) |
| RD0–RD7 | Salida digital | Segmentos de los 4 displays de 7 segmentos |
| RC6 / TX | EUSART TX | RX del CP2102 (telemetría a PC) |
| RC7 / RX | EUSART RX | TX del CP2102 |
| OSC1 / OSC2 | Reloj | Cristal 4 MHz |
| VDD / VSS | Alimentación | 5V / GND |
| MCLR | Reset maestro | Pull-up a 5V |

---

## 📄 Documentación Incluida

- `informe/G6_TPI_EDII.pdf` — Informe completo del TPI con memoria descriptiva, diagramas de flujo, cálculos de diseño, esquemáticos y conclusiones.
- `images/diagrama_bloques_sep.png` — Diagrama de bloques funcional del SEP (formato draw.io exportado a PNG).

---

## 📸 Galería del Proyecto

### 🔧 Implementación en placa perforada (perfboard)
Foto de la placa perforada (perfboard) cableada y soldada a mano, con todos los componentes conectados. Etapa escalada para mayor robustez del proyecto, migrando de protoboard a placa perforada soldada.

<div align="center">
<img src="images/pcb_componentes.jpg" alt="Placa perforada con componentes" width="500"/>
</div>

### 📦 Incubadora — Caja de poliestireno expandido (EPS) con aislamiento
Vista de la incubadora: caja de poliestireno expandido (EPS) recubierta interiormente con aluminio, resistencia de potencia con disipador, sensor de temperatura LM35 y sensor de luz LDR.

<div align="center">
<img src="images/incubadora_caja.jpg" alt="Incubadora con sensores" width="500"/>
</div>

### 🖥️ Sistema completo en funcionamiento
Protoboard montada sobre la incubadora con todas las conexiones funcionando, marcando **27.0 °C** en los displays. De fondo, la PC con el dashboard de Python graficando la temperatura en tiempo real.

<div align="center">
<img src="images/sistema_completo.jpg" alt="Sistema completo" width="500"/>
</div>

> 🎥 **Videos explicativos:** Los videos del sistema funcionando (fuera de rango y rango óptimo) se publicaron en la publicación de LinkedIn del proyecto.

---

## 👥 Autores

**Grupo N° 6 — Electrónica Digital II, Comisión 3.3**
- Diaz Sarmiento, Franco
- Perez, Daira Ariana

Profesor: Ing. Migliore, Emiliano Elvio  
Universidad Nacional de Córdoba — Facultad de Ciencias Exactas, Físicas y Naturales  
Fecha de entrega: 17/06/2026

---

## 📜 Licencia

Este proyecto se publica bajo la **Licencia MIT**. Está destinado a fines educativos y de referencia para estudiantes y docentes de electrónica digital y sistemas embebidos.

---

## 🙏 Agradecimientos

A la cátedra de Electrónica Digital II de la UNC y al Ing. Emiliano Elvio Migliore por guiar este trabajo integrador.

---

*¿Usás este proyecto como referencia o lo adaptaste? Dejá una estrella ⭐ en el repositorio y compartí tu experiencia.*