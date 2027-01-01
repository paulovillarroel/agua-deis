# /// script
# dependencies = ["pandas"]
# ///
"""Lectura en Python de las versiones de la base de calidad del agua que publica DEIS.

Uso directo, para guardar una versión en CSV: uv run agua_deis.py VERSION ARCHIVO.csv
"""

import json
import re
import sys
from pathlib import Path
from urllib.request import urlopen

import pandas as pd

REPOSITORIO = "https://raw.githubusercontent.com/paulovillarroel/agua-deis"
MUESTRAS = [
    "institucion", "muestra_id", "punto_id", "region", "comuna", "punto",
    "fecha_muestra", "fuente",
]
SERIES = [
    "parametro", "fraccion", "unidad", "tipo_agua", "norma", "norma_min", "norma_max",
]
NUMERICAS = ["valor", "limite", "norma_min", "norma_max"]


def decodificar(d):
    """Lleva el JSON comprimido, vigente desde el 30-12-2026, a la estructura del original."""
    if not isinstance(d["R"], str):
        return d

    muestras = []
    for p, muestra_id, fecha in d["M"]:
        institucion, *punto, fuente = d["P"][p]
        muestras.append([institucion, muestra_id, *punto, fecha, fuente])

    # Un grupo por muestra. Si parte con "n:", la cuenta sigue desde n.
    # Cada resultado es serie en base 36, signo del estado, valor y límite: "2~/11".
    resultados, i = [], -1
    for grupo in d["R"][1:].split("|"):
        posicion, _, grupo = grupo.rpartition(":")
        i = int(posicion) if posicion else i + 1
        for texto in grupo.split(","):
            partes = re.fullmatch(r"([0-9a-z]+)([=~!@])([^/]*)/?([^/]*)", texto)
            if not partes:
                raise ValueError("Hay resultados con una codificación desconocida.")
            serie, signo, valor, limite = partes.groups()
            resultados.append(
                [i, int(serie, 36), "=~!@".index(signo), valor or None, limite or None]
            )
    return {**d, "M": muestras, "R": resultados}


def leer_version(version):
    """Devuelve la tabla de resultados desde un archivo HTML o una versión del repositorio."""
    if Path(version).is_file():
        html = Path(version).read_text(encoding="utf-8")
    else:
        with urlopen(f"{REPOSITORIO}/{version}/datos/pagina.html") as respuesta:
            html = respuesta.read().decode("utf-8")

    inicio = re.search(r'event:cut\}=(?=\{)|<script[^>]* id="datos-json"[^>]*>', html)
    if not inicio:
        raise ValueError("No se encontraron los datos. La página pudo cambiar de formato.")
    d = decodificar(json.JSONDecoder().raw_decode(html, inicio.end())[0])

    muestras = pd.DataFrame(d["M"], columns=MUESTRAS[: len(d["M"][0])])
    series = pd.DataFrame(d["S"], columns=SERIES)
    r = pd.DataFrame(d["R"], columns=["muestra", "serie", "estado", "valor", "limite"])
    datos = pd.concat(
        [
            muestras.iloc[r["muestra"]].reset_index(drop=True),
            series.iloc[r["serie"]].reset_index(drop=True),
            r[["valor", "limite"]],
        ],
        axis=1,
    )
    datos["estado"] = r["estado"].map(dict(enumerate(d["E"])))
    datos["periodo"] = (datos["fecha_muestra"] < d["event"]).map(
        {True: "Antes del evento", False: "Desde el evento"}
    )
    datos[NUMERICAS] = datos[NUMERICAS].astype(float)
    # La página puede escribir en su CSV un nombre distinto del que muestra. Su función nomCsv()
    # define esas equivalencias, con la forma f==='nombre en la página'?'nombre en el CSV'.
    definicion = re.search(r"nomCsv=f=>[^;]*", html)
    if definicion:
        nombres = dict(re.findall(r"f==='([^']+)'\?'([^']+)'", definicion[0]))
        columnas = datos.columns.intersection(["institucion", "fuente"])
        datos[columnas] = datos[columnas].replace(nombres)
    # El diccionario de la página define las columnas y su orden.
    return datos[[variable for variable, *_ in d["dic"]]]


if __name__ == "__main__":
    version, archivo = sys.argv[1:]
    leer_version(version).to_csv(archivo, index=False)
