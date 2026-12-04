# Validación temporal PPG: MAX30102 frente a Biopac SS4LA

Práctica 6 de **Tópicos Avanzados de Ingeniería en Instrumentación Electrónica II: Instrumentación Biomédica**
(Facultad de Instrumentación Electrónica, Universidad Veracruzana).
Docente: Dr. Pablo Samuel Luna Lozano. Alumno: César Arturo del Ángel Alvino.

Un sensor óptico digital conectado por I²C entrega sus muestras con un retardo determinista y con variabilidad
temporal respecto a una cadena analógica continua. Si ese retardo no se compensa, el tiempo de llegada del pulso
(PAT) queda sesgado y la estimación de presión arterial que depende de él se interpreta mal. Este repositorio
reúne todo lo necesario para estimar el desfase relativo y el jitter entre el **MAX30102** (controlado por un ESP32)
y el transductor analógico **Biopac SS4LA**, y para validar la compensación del PAT en seis voluntarios.

## Método en una línea

Correlación cruzada de la primera derivada de la PPG (dPPG/dt) en doce ventanas de 10 s, con los sensores en el
dedo índice y el medio (Registro 1) y luego intercambiados (Registro 2). El PAT se mide del pico R del ECG al
máximo de dPPG/dt de cada sensor y se compensa con el desfase medio.

## Contenido

```
README.md
bitacora/
  Bitacora_Sujetos.csv
firmware/
  Firmware_MAX30102_P1_v2.ino        ESP32 + MAX30102
scripts/
  guardar.m                          captura serie del ESP32 y guarda el CSV
  procesar_sujeto.m                  procesa los dos registros de un voluntario
  resumen_grupal.m                   reúne los resumen.csv de todos los sujetos
datos_crudos/
  SUJ01/ ... SUJ06/                  por sujeto: REG1 y REG2 en .csv, .acq y .txt (6 archivos)
  mapa_nombres.csv                   nombre original -> nombre de la práctica
capturas_max30102/                   una imagen por captura en modo S (12 en total)
resultados/
  SUJ1Y/ ... SUJ6Y/                  9 archivos por sujeto (ver "Archivos de resultados")
  resumen_grupal.csv                 resumen de los 12 registros
calibracion/                         toma inicial, pilotos A y C y su figura
reporte/                             reporte en formato IEEE (PDF, .tex y figuras)
```

## Voluntarios y bitácora

- Seis voluntarios, tres masculinos y tres femeninos, de 19 a 22 años. Longitud del brazo de 76 a 84 cm,
  medida desde la horquilla esternal hasta la punta del dedo medio.
- Todos firmaron una carta de consentimiento. Las cartas no forman parte del repositorio.
- Cada voluntario aportó **cuatro archivos**: REG1 y REG2 del MAX30102 (`.csv`) y REG1 y REG2 del Biopac (`.txt`,
  exportado desde el `.acq`).
- `Bitacora_Sujetos.csv` tiene las columnas `ID_Sujeto`, `Iniciales`, `Edad`, `Sexo`, `Longitud_Brazo_cm` y
  `Corriente_LED_mA`.
- `Sexo` usa **M = masculino** y **F = femenino**. La guía de la práctica escribe 3 H y 3 M, donde M son mujeres.
- `Corriente_LED_mA` es la corriente **nominal programada** del LED infrarrojo: 8,0 mA para los seis voluntarios
  (`0x28` equivale a 40 pasos de 0,2 mA según la tabla de amplitud de pulso de la hoja técnica del MAX30102).
  No es una corriente medida.

## Nomenclatura

Datos crudos: `P1_CADAA_SUJ0Y_REG1.*` y `P1_CADAA_SUJ0Y_REG2.*`, donde `CADAA` son las iniciales del alumno y
`0Y` es el número de sujeto con dos dígitos. La extensión indica el origen: `.csv` (MAX30102), `.acq` (Biopac,
formato nativo) y `.txt` (Biopac, exportado).

Durante la adquisición los archivos se llamaron `P1_CADAA_SUJ1Y_REG1` y `P2_CADAA_SUJ1Y_REG2`, y las carpetas de
`resultados/` conservan los identificadores del procesamiento. `datos_crudos/mapa_nombres.csv` relaciona ambos
nombres de cada archivo.

| Procesamiento | Práctica |
|---|---|
| SUJ1Y | SUJ01 |
| SUJ2Y | SUJ02 |
| SUJ3Y | SUJ03 |
| SUJ4Y | SUJ04 |
| SUJ5Y | SUJ05 |
| SUJ6Y | SUJ06 |

## Configuración de adquisición

**Biopac MP36** (1000 Hz en todos los canales, según la guía):

| Canal | Señal | Preajuste |
|---|---|---|
| CH1 | ECG, derivación I | 0,5–35 Hz, ganancia 1000 |
| CH2 | PPG infrarroja (SS4LA), dedo medio en REG1 | Acoplamiento AC, 0,5–35 Hz |
| CH3 | Pulso de sincronización del ESP32 | Acoplamiento DC, sin filtrado |

**MAX30102 + ESP32** (`firmware/Firmware_MAX30102_P1_v2.ino`), dedo índice en REG1:

| Parámetro | Valor |
|---|---|
| Modo | SpO2 (rojo e infrarrojo activos; se procesa el infrarrojo) |
| `SAMPLE_AVG` | 1 |
| Frecuencia de muestreo óptica | 400 Hz nominales |
| Ancho de pulso del LED | 411 µs (18 bits) |
| Rango del ADC | 4096 nA |
| Corriente LED IR | `0x28` (8,0 mA) |
| Corriente LED rojo | `0x2F` (9,4 mA), fija |
| Lectura | Interrupción por el pin INT (GPIO 27), sin sondeo por `delay()` |
| Trigger | GPIO 25: sube en la muestra 0 y baja en la muestra de cierre |
| Puerto serie | 250000 baudios |

El firmware acepta por serie el comando `P` (piloto de 10 s) o `S` (registro de 121 s) y termina con `# FIN,n`.
Los 121 s son un margen de adquisición: el análisis usa los primeros 120 s desde el flanco de subida del trigger.

## Cómo reproducir

1. Carga el firmware en el ESP32 con el IDE de Arduino. Requiere la biblioteca de SparkFun para MAX3010x
   (`MAX30105.h`).
2. Verifica el nivel y el pulso con un piloto de 10 s y captura el registro de 121 s. Cada captura guarda un CSV
   y muestra cinco segundos centrales de la señal.
   ```matlab
   guardar("COM3", "P1_CADAA_SUJ01_REG1", "P");   % piloto de 10 s
   guardar("COM3", "P1_CADAA_SUJ01_REG1", "S");   % registro de 121 s
   ```
3. Registra con Biopac Student Lab, arranca el ESP32 unos 3 s después y exporta cada `.acq` a `.txt`.
4. Procesa los dos registros de un voluntario con la matriz de signos `[BIOPAC MAX]` por registro:
   ```matlab
   S = procesar_sujeto("SUJ1Y", ...
       ["datos_crudos/SUJ01/P1_CADAA_SUJ01_REG1.csv", "datos_crudos/SUJ01/P1_CADAA_SUJ01_REG2.csv"], ...
       ["datos_crudos/SUJ01/P1_CADAA_SUJ01_REG1.txt", "datos_crudos/SUJ01/P1_CADAA_SUJ01_REG2.txt"], ...
       "resultados", [1 -1; 1 -1]);
   ```
   Sin argumentos, `procesar_sujeto` abre un selector por registro. Para excluir latidos tras revisar las marcas,
   agrega una celda `{latidos_REG1, latidos_REG2}` como último argumento.
5. Reúne los resultados de todos los sujetos con `resumen_grupal.m`.

Requisitos: MATLAB con Signal Processing Toolbox.

## Procesamiento

1. Recorte por los flancos del trigger y verificación de 120 s completos dentro de ambos pulsos.
2. Interpolación del canal IR del MAX30102 a una rejilla de 1000 Hz (120 000 puntos, de 0 a 119,999 s) con un
   spline cúbico sobre `Tiempo_us`. No se estiran los relojes ni se extrapola.
3. Calidad de señal: PSD de Welch (ventana Hann de 4 s, traslape del 50 %) y relación de potencias entre bandas.
   PPG: señal 0,5–12 Hz y ruido 15–35 Hz. ECG: señal 0,5–35 Hz y ruido 40–100 Hz. Criterio: PPG ≥ 12 dB.
4. Pasabanda Butterworth de 4.º orden (`butter(2,...)` en MATLAB) de 0,5 a 15 Hz con `filtfilt`.
5. Signos: matriz `[1 -1; 1 -1]`, con filas REG1 y REG2 y columnas BIOPAC y MAX30102. En cuentas crudas el
   frente sistólico es un descenso, por eso el canal IR se invierte.
6. Desfase: correlación cruzada normalizada de dPPG/dt, normalizada por ventana, en doce ventanas de 10 s.
   τ = lag/fs, con signo positivo si el MAX30102 se retrasa respecto al Biopac. Se reportan la media τ̄ y la
   desviación estándar σ_τ entre ventanas.
7. PAT: picos R por energía de la derivada del ECG y pie de onda como máximo de dPPG/dt entre 50 y 500 ms
   después de cada R.
8. Compensación: `PAT_MAX_comp = PAT_MAX_crudo − τ̄`. Error: `ΔPAT = PAT_MAX − PAT_BIO`, antes y después de
   compensar.

## Archivos de resultados

Cada carpeta `resultados/SUJxY/` contiene nueve archivos:

| Archivo | Contenido |
|---|---|
| `resumen.csv` | Una fila por registro con calidad, desfase y PAT (media y DE) |
| `REGk_ventanas.csv` | `Ventana`, `Inicio_s`, `Fin_exclusivo_s`, `Lag_muestras`, `Tau_ms`, `Rho_max` |
| `REGk_latidos.csv` | Por latido: `R_s`, `Pie_BIO_s`, `Pie_MAX_s`, `Incluir`, `Motivo`, `PAT_BIO_ms`, `PAT_MAX_crudo_ms`, `PAT_MAX_comp_ms`, `Error_crudo_ms`, `Error_comp_ms` |
| `REGk_senales.png` | ECG, ambas PPG, marcas de pie y pendiente normalizada |
| `REGk_calidad_y_resultados.png` | PSD, τ por ventana, PAT y error por latido |

Los latidos excluidos quedan registrados en la columna `Motivo` de cada `REGk_latidos.csv`.

## Resultados principales

Detalle completo en `resultados/resumen_grupal.csv` y en el reporte.

| Medida | Valor |
|---|---|
| Registros | 12 (6 voluntarios × 2) |
| SNR PPG | MAX30102 27,1–50,9 dB; Biopac 28,2–59,5 dB (todos ≥ 12 dB) |
| Frecuencia efectiva del MAX30102 | 399,29–399,51 Hz |
| τ̄ REG1 (n = 6) | −37,5 ± 3,6 ms |
| τ̄ REG2 (n = 5, sin SUJ6Y) | −39,8 ± 8,6 ms |
| τ̄ global (11 registros) | −38,5 ± 6,1 ms |
| τ̄ global con SUJ6Y REG2 (12 registros) | −48,6 ± 35,3 ms |
| ΔPAT crudo (11 registros) | −39,7 ± 8,7 ms |
| ΔPAT compensado con τ̄ de cada registro | −0,9 ± 6,1 ms |
| ΔPAT compensado con τ̄ de grupo | −1,2 ± 8,7 ms |

τ negativo significa que la señal del MAX30102 llega antes que la del SS4LA. El valor mide la diferencia entre
ambas cadenas de adquisición, no la latencia interna del chip.

## Notas y limitaciones

- **SUJ6Y REG2** presenta una anomalía en la PPG del Biopac (PAT de 347 ± 52 ms frente a 284 ± 9 ms en REG1) y
  no pudo repetirse. Se conserva en las tablas y se excluye de los estadísticos de grupo; el reporte incluye la
  sensibilidad con y sin ese registro.
- El Biopac mide el trigger 10,5 ± 0,5 ms más largo que el MAX30102 en los 12 registros. El reporte lo declara
  como incertidumbre sistemática de τ̄.
- La resolución de τ por ventana es de 1 ms, igual a la rejilla de remuestreo.
- La muestra es de seis adultos jóvenes en reposo; los resultados no se extrapolan a otras poblaciones.

## Privacidad

El repositorio es privado. `Bitacora_Sujetos.csv` contiene iniciales, edad, sexo y longitud del brazo de los
voluntarios, y no debe hacerse público sin revisar el alcance del consentimiento firmado.
