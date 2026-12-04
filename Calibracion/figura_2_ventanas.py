"""Reproduce la figura de las ventanas de cinco segundos. Con --piloto A o B exporta una curva individual."""

from pathlib import Path
import argparse

import numpy as np
import matplotlib
matplotlib.use("Agg")  # Permite guardar el PNG incluso sin una ventana gráfica.
import matplotlib.pyplot as plt
from matplotlib.ticker import FuncFormatter
from scipy import signal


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


INICIO = {"Inicial": 60.0, "Piloto A": 2.5, "Piloto C": 57.5}


def leer_ventana(datos, nombre):
    tiempo_us, ir = leer_ir(datos / ARCHIVOS[nombre])
    tiempo = tiempo_us / 1e6
    inicio = INICIO[nombre]
    fin = inicio + 5
    if tiempo[-1] < fin:
        raise ValueError(f"{ARCHIVOS[nombre]}: la toma debe llegar a {fin} s.")
    ventana = (tiempo >= inicio) & (tiempo <= fin)
    cruda = ir[ventana]
    fs_efectiva = (len(tiempo) - 1) / tiempo[-1]
    print(f"{nombre}: {inicio:g} a {fin:g} s; mediana = {np.median(cruda):g}; recorrido = {np.ptp(cruda):g} cuentas")
    return tiempo[ventana], cruda - np.median(cruda), fs_efectiva, cruda


def crear_figura(datos, salida):
    preparar_estilo()
    figura, ejes = plt.subplots(3, 1, figsize=(10.1, 8.3))
    figura.subplots_adjust(top=0.845, bottom=0.084, hspace=0.83, left=0.118, right=0.97)
    figura.text(0.055, 0.949, "Cinco segundos de señal cruda en cada toma",
                fontsize=20, weight="bold", color="#192e40")
    figura.text(0.055, 0.901, "Señal IR cruda menos la mediana local. Cada panel usa su propia escala vertical.",
                fontsize=11.5)

    for nombre, eje in zip(ARCHIVOS, ejes):
        tiempo, centrada, fs_efectiva, cruda = leer_ventana(datos, nombre)
        inicio = INICIO[nombre]
        fin = inicio + 5
        color = COLORES[nombre]
        titulo = f"{nombre}   ·   {decimal(inicio)} a {decimal(fin)} s   ·   recorrido {cuentas(np.ptp(cruda))} cuentas"
        eje.set_title(titulo, fontsize=12, loc="left", weight="bold", pad=11, color=color)
        preparar_eje(eje)
        eje.plot(tiempo, centrada, color=color, linewidth=1.05)
        eje.set_xlim(inicio, fin)
        eje.set_xticks(np.arange(inicio, fin + 0.01, 0.5))
        eje.set_ylabel("Variación IR\n(cuentas)", fontsize=10.5)
        eje.set_xlabel("Tiempo desde el inicio de la toma (s)", fontsize=10, labelpad=4)

        if nombre == "Piloto B":
            # La derivada localiza los descensos. La curva visible conserva las muestras crudas centradas.
            pendiente = signal.savgol_filter(cruda, 25, 3, deriv=1, delta=1 / fs_efectiva)
            indices, _ = signal.find_peaks(-pendiente, distance=int(0.5 * fs_efectiva), prominence=800)
            eje.scatter(tiempo[indices], centrada[indices], s=32, marker="o", facecolor="white",
                        edgecolor=color, linewidths=1.35, zorder=3, label="Descenso principal")
            eje.legend(loc="upper right", frameon=False, fontsize=9)
            print(f"Descensos detectados en B: {len(indices)}")
            if len(indices) >= 2:
                print(f"Intervalo medio entre descensos: {np.mean(np.diff(tiempo[indices])):.3f} s")
        elif nombre == "Piloto A":
            eje.set_yticks([-1000, 0, 1000])
        else:
            eje.set_yticks([-60, 0, 60])

    destino = salida / "ventanas_MAX30102.png"
    figura.savefig(destino, dpi=225)
    plt.close(figura)
    print(f"Figura guardada en {destino}")


def guardar_piloto(datos, salida, letra):
    """Dibuja una sola ventana con los ejes y el trazo azul de las capturas originales."""
    nombre = f"Piloto {letra}"
    tiempo, centrada, _, _ = leer_ventana(datos, nombre)
    inicio = INICIO[nombre]
    fin = inicio + 5
    figura, eje = plt.subplots(figsize=(7, 5.25))
    figura.subplots_adjust(left=0.13, right=0.905, bottom=0.11, top=0.925)
    eje.plot(tiempo, centrada, color="#0072BD", linewidth=0.7)
    eje.set(xlim=(inicio, fin), xticks=np.arange(inicio, fin + 0.01, 0.5),
            xlabel="Tiempo desde el trigger (s)", ylabel="Variación IR respecto a la mediana (cuentas)")
    eje.set_title(f"Piloto_IR28-{letra}", weight="bold")
    eje.grid(True, linewidth=0.5, alpha=0.55)
    destino = salida / f"pulso_MAX30102_{letra}.png"
    figura.savefig(destino, dpi=150)
    plt.close(figura)
    print(f"Figura guardada en {destino}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--datos", type=Path, default=CARPETA, help="Carpeta de los CSV")
    parser.add_argument("--salida", type=Path, default=CARPETA, help="Carpeta de salida")
    parser.add_argument("--piloto", choices=["A", "C"], help="Dibujar solo el piloto seleccionado")
    args = parser.parse_args()
    args.salida.mkdir(parents=True, exist_ok=True)
    if args.piloto:
        guardar_piloto(args.datos, args.salida, args.piloto)
    else:
        crear_figura(args.datos, args.salida)
