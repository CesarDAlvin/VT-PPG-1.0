"""Compara la señal IR cruda y filtrada de las tres tomas entre 60 y 65 s."""

from pathlib import Path
import argparse

import numpy as np
import matplotlib
matplotlib.use("Agg")  # Permite guardar el PNG incluso sin una ventana gráfica.
import matplotlib.pyplot as plt
from matplotlib.ticker import FuncFormatter
from scipy import signal
from scipy.interpolate import CubicSpline

CARPETA = Path(__file__).resolve().parent
ARCHIVOS = {
    "Inicial": "P1_ALU_SUJ01_REG1.csv",
    "Piloto A": "Piloto_IR28-A.csv",
    "Piloto C": "Piloto_IR28-C.csv",
}
COLORES = {"Inicial": "#485464", "Piloto A": "#125f96", "Piloto C": "#a34627"}


def leer_ir(ruta):
    """Devuelve los tiempos desde la primera muestra (µs) y el IR crudo (cuentas)."""
    datos = np.genfromtxt(
        ruta, delimiter=",", names=True, dtype=float, encoding="utf-8-sig",
        usecols=("Tiempo_us", "PPG_IR_MAX30102"), ndmin=1,
    )
    tiempo = datos["Tiempo_us"]
    ir = datos["PPG_IR_MAX30102"]
    if len(tiempo) < 2 or not np.isfinite(tiempo).all() or not np.isfinite(ir).all():
        raise ValueError(f"{ruta.name}: faltan muestras o hay valores no numéricos.")
    if np.any(np.diff(tiempo) <= 0):
        raise ValueError(f"{ruta.name}: las marcas de tiempo deben ser crecientes.")
    return tiempo - tiempo[0], ir


def decimal(x, posicion=None):
    return f"{x:g}".replace(".", ",").replace("-", "−")


def cuentas(x):
    return f"{x:,.0f}".replace(",", " ")


def preparar_estilo():
    plt.rcParams.update({
        "font.family": "DejaVu Sans", "font.size": 10,
        "axes.labelcolor": "#263747", "axes.edgecolor": "#a4b1bd",
        "xtick.color": "#344554", "ytick.color": "#344554",
        "axes.titlecolor": "#172f41", "text.color": "#263747",
        "axes.spines.top": False, "axes.spines.right": False, "axes.linewidth": 0.65,
        "xtick.major.size": 3, "ytick.major.size": 3, "axes.unicode_minus": True,
        "figure.facecolor": "white", "axes.facecolor": "white", "savefig.facecolor": "white",
    })


def preparar_eje(eje):
    eje.grid(True, axis="y", color="#dce3e8", linewidth=0.68)
    eje.grid(True, axis="x", color="#ebeff3", linewidth=0.52)
    eje.axhline(0, color="#a0aeb7", linewidth=0.70)
    eje.set_axisbelow(True)
    eje.xaxis.set_major_formatter(FuncFormatter(decimal))
    eje.yaxis.set_major_formatter(FuncFormatter(decimal))
    eje.tick_params(labelsize=9)


# Las tres filas comparten el eje vertical crudo. Los ejes filtrados se amplían por toma.
ESCALA_FILTRADA = {
    "Inicial": (50, [-40, 0, 40]),
    "Piloto A": (1900, [-1500, 0, 1500]),
    "Piloto C": (290, [-200, 0, 200]),
}


def crear_figura(datos, salida):
    preparar_estilo()
    figura, ejes = plt.subplots(3, 2, figsize=(11.2, 7.65), sharex=True)
    figura.subplots_adjust(top=0.803, bottom=0.102, hspace=0.54, wspace=0.22, left=0.090, right=0.98)
    figura.text(0.048, 0.952, "Pulso infrarrojo antes y después del ajuste",
                fontsize=21, weight="bold", color="#192e40")
    figura.text(0.048, 0.905, "La misma ventana de 60 a 65 s en tres adquisiciones independientes del MAX30102.",
                fontsize=12)
    figura.text(0.090, 0.850, "Señal cruda centrada  ·  escala común", fontsize=13, weight="bold")
    figura.text(0.583, 0.850, "Señal filtrada  ·  escala por toma", fontsize=13, weight="bold")

    fs = 1000  # Malla de análisis en Hz. La adquisición original fue de unos 400 Hz.
    filtro = signal.butter(4, [0.5, 15], btype="bandpass", fs=fs, output="sos")
    for (nombre, archivo), (izquierda, derecha) in zip(ARCHIVOS.items(), ejes):
        tiempo_us, ir = leer_ir(datos / archivo)
        tiempo = tiempo_us / 1e6
        if tiempo[-1] < 65:
            raise ValueError(f"{archivo}: la toma debe llegar a 65 s.")
        ventana = (tiempo >= 60) & (tiempo <= 65)
        cruda = ir[ventana]
        centrada = cruda - np.median(cruda)
        recorrido = np.ptp(cruda)

        # Interpolar y filtrar la toma completa antes de recortar evita bordes artificiales en 60 y 65 s.
        tiempo_uniforme = np.arange(int(tiempo_us[-1] // 1000) + 1) / fs
        uniforme = CubicSpline(tiempo, ir)(tiempo_uniforme)
        filtrada = signal.sosfiltfilt(filtro, uniforme)
        ventana_uniforme = (tiempo_uniforme >= 60) & (tiempo_uniforme <= 65)
        pulso = filtrada[ventana_uniforme]
        p5, p95 = np.percentile(pulso, [5, 95])
        amplitud = p95 - p5

        color = COLORES[nombre]
        for eje in (izquierda, derecha):
            preparar_eje(eje)
            eje.set_xlim(60, 65)
        izquierda.plot(tiempo[ventana], centrada, color=color, linewidth=1.05)
        izquierda.set_ylim(-1700, 2900)
        izquierda.set_yticks([-1000, 0, 1000, 2000])
        izquierda.set_title(f"{nombre}   ·   recorrido {cuentas(recorrido)} cuentas",
                            fontsize=10, loc="left", pad=6, color=color)

        derecha.plot(tiempo_uniforme[ventana_uniforme], pulso, color=color, linewidth=1.2)
        limite_minimo, marcas = ESCALA_FILTRADA[nombre]
        limite = max(limite_minimo, np.max(np.abs(pulso)) * 1.12)
        derecha.set_ylim(-limite, limite)
        derecha.set_yticks(marcas)
        derecha.set_title(f"{nombre}   ·   P95 − P5 = {cuentas(amplitud)} cuentas",
                          fontsize=10, loc="left", pad=6, color=color)
        print(f"{nombre}: recorrido crudo = {recorrido:.0f}; P95-P5 filtrado = {amplitud:.2f} cuentas")

    for eje in ejes[-1]:
        eje.set_xlabel("Tiempo desde el inicio de la toma (s)", labelpad=5, fontsize=10)
    figura.text(0.013, 0.46, "Variación IR (cuentas)", rotation=90, va="center", fontsize=11)
    salida.mkdir(parents=True, exist_ok=True)
    destino = salida / "comparacion_MAX30102.png"
    figura.savefig(destino, dpi=225)
    plt.close(figura)
    print(f"Figura guardada en {destino}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--datos", type=Path, default=CARPETA, help="Carpeta de los tres CSV")
    parser.add_argument("--salida", type=Path, default=CARPETA, help="Carpeta del PNG")
    args = parser.parse_args()
    crear_figura(args.datos, args.salida)
