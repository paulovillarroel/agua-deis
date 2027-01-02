# Versiones de la base de calidad del agua de DEIS

Registro de las versiones publicadas por DEIS en su página de [vigilancia de la calidad del agua](https://repositoriodeis.minsal.cl/Publicaciones/vigilancia_calidad_de_aguas.html), con mediciones de varias instituciones en las regiones Metropolitana y de Valparaíso.

El CSV que ofrece esa página carece de fecha y versión, y las publicaciones anteriores se pierden al actualizarla.

Las actualizaciones agregan datos y también modifican registros, referencias y notas que ya estaban publicados. La página incluye un historial que resume los cambios en los datos, pero no identifica cada resultado modificado ni muestra su valor anterior.

Este repositorio conserva cada versión, la identifica y permite saber qué cambió entre una y otra.

## Origen de los datos y responsabilidad

Los datos se obtienen de forma automatizada desde el sitio de DEIS y se reproducen tal como fueron publicados. El proceso no corrige, completa ni valida las mediciones.

El contenido de los datos es responsabilidad de DEIS, incluidos sus errores, omisiones, cambios e interrupciones. Las consultas sobre las mediciones deben dirigirse a esa institución. DEIS advierte además que los datos son preliminares y pueden cambiar.

Este es un proyecto independiente, sin relación con DEIS ni con el Ministerio de Salud.

## Descarga y uso de los datos

El repositorio guarda la base dentro de la página HTML de DEIS. La función `leer_version()`, disponible en R y en Python, la convierte en una tabla con una fila por muestra, parámetro y fracción. Los registros de versiones y de cambios son archivos CSV y se abren directamente.

| Necesidad | Sección |
| --- | --- |
| Base de una versión en R | [Lectura en R](#lectura-en-r) |
| Base de una versión en Python | [Lectura en Python](#lectura-en-python) |
| Base para Excel u otro programa | [Exportación a CSV](#exportación-a-csv) |
| Diferencias entre actualizaciones de DEIS | [Consulta de los cambios](#consulta-de-los-cambios) |
| Comparación de dos versiones | [Comparación de versiones](#comparación-de-versiones) |
| Todas las versiones sin conexión | [Copia local](#copia-local) |
| Análisis con un agente de IA | [Uso con agentes de IA](#uso-con-agentes-de-ia) |

### Lectura en R

Se necesitan los paquetes `data.table` y `jsonlite`. Con [pak](https://pak.r-lib.org/) se instalan así:

```r
pak::pak(c("data.table", "jsonlite"))
```

Este código carga las funciones y descarga la versión indicada, sin clonar el repositorio:

```r
source(
  "https://raw.githubusercontent.com/paulovillarroel/agua-deis/main/R/agua_deis.R",
  encoding = "UTF-8"
)
datos <- leer_version("2026-12-30_bccceb82")
```

Los nombres de las versiones están en la primera columna de [`datos/versiones.csv`](datos/versiones.csv). La última fila es la más reciente. Para que un análisis sea reproducible conviene usar el nombre de una versión y citarlo en los resultados.

Con `leer_version("main")` se lee la última página descargada, aunque todavía no esté registrada como versión. Esa lectura puede fallar si DEIS cambió el formato de la página.

### Lectura en Python

Se necesita el paquete `pandas`. En un proyecto de [uv](https://docs.astral.sh/uv/) se agrega así:

```bash
uv add pandas
```

Para usarlo sin crear un proyecto, este comando abre una sesión de Python con `pandas` disponible:

```bash
uv run --with pandas python
```

Este código descarga el lector y con él la versión indicada, sin clonar el repositorio ni usar R:

```python
from urllib.request import urlretrieve

urlretrieve(
    "https://raw.githubusercontent.com/paulovillarroel/agua-deis/main/python/agua_deis.py",
    "agua_deis.py",
)
from agua_deis import leer_version

datos = leer_version("2026-12-30_bccceb82")
```

El resultado es un `DataFrame` con las mismas filas y columnas que la lectura en R. La función también acepta `"main"` y la ruta de un HTML ya descargado. A diferencia del lector de R, no comprueba que los totales coincidan con los que declara DEIS, por lo que conviene usarla con versiones registradas. La comparación de versiones y el cálculo de la huella están disponibles solo en R.

### Exportación a CSV

Con [uv](https://docs.astral.sh/uv/) instalado, este comando guarda una versión en CSV sin escribir código:

```bash
uv run https://raw.githubusercontent.com/paulovillarroel/agua-deis/main/python/agua_deis.py 2026-12-30_bccceb82 agua_deis.csv
```

Después de leer una versión, la tabla se puede guardar en CSV con coma como separador y punto decimal. En R:

```r
fwrite(datos, "agua_deis.csv")
```

En Python:

```python
datos.to_csv("agua_deis.csv", index=False)
```

Para Excel en español conviene el punto y coma como separador y la coma decimal. En R:

```r
fwrite(datos, "agua_deis_excel.csv", sep = ";", dec = ",", bom = TRUE)
```

En Python:

```python
datos.to_csv("agua_deis_excel.csv", sep=";", decimal=",", index=False, encoding="utf-8-sig")
```

### Consulta de los cambios

Los registros se leen desde su dirección web, sin las funciones de este repositorio. En R:

```r
library(data.table)
cambios <- fread("https://raw.githubusercontent.com/paulovillarroel/agua-deis/main/datos/cambios.csv")
cambios[version == "2026-12-30_bccceb82" & tipo == "modificado"]
```

En Python:

```python
import pandas as pd

cambios = pd.read_csv("https://raw.githubusercontent.com/paulovillarroel/agua-deis/main/datos/cambios.csv")
cambios[(cambios["version"] == "2026-12-30_bccceb82") & (cambios["tipo"] == "modificado")]
```

Con `versiones.csv` o `cambios_notas.csv` al final de la dirección se obtienen los otros registros. Sus columnas se describen en [Registro de versiones](#registro-de-versiones), [Registro de cambios](#registro-de-cambios) y [Registro de cambios en las notas](#registro-de-cambios-en-las-notas).

### Copia local

Una copia del repositorio incluye todas las versiones:

```bash
git clone https://github.com/paulovillarroel/agua-deis.git
cd agua-deis
```

Desde esa carpeta, cada versión se lee por su nombre y sin conexión:

```r
source("R/agua_deis.R")
datos <- leer_version("2026-12-29_f33382fc")
```

El comando `git tag` muestra las versiones disponibles y `git pull --tags` trae las nuevas. La página original de una versión también se puede extraer con Git:

```bash
git show 2026-12-29_f33382fc:datos/pagina.html > pagina.html
```

### Comparación de versiones

Las funciones de R comparan dos versiones cualesquiera, aunque no sean consecutivas y sin necesidad de una copia local:

```r
cambios <- comparar_versiones("2026-12-29_f33382fc", "2026-12-30_bccceb82")
cambios$agregadas
cambios$retiradas
cambios$modificadas
```

### Identificación de un CSV descargado desde DEIS

El CSV de la página de DEIS no indica a qué versión corresponde. Su huella permite buscarlo en `datos/versiones.csv`:

```r
calcular_huella(leer_version("Vigilancia_calidad_agua_base_completa.csv"))
```

### Uso con agentes de IA

El archivo [`AGENTS.md`](AGENTS.md) le indica a un agente cómo obtener los datos y qué cuidados tener al analizarlos. Con un agente que pueda abrir enlaces basta este texto:

```text
Lee https://raw.githubusercontent.com/paulovillarroel/agua-deis/main/AGENTS.md y sigue sus instrucciones para responder esta pregunta con los datos de DEIS:

[ESCRIBE AQUÍ TU PREGUNTA]
```

Si el agente no puede abrir enlaces, se pega el contenido completo de `AGENTS.md` antes de la pregunta y se adjuntan [`datos/notas.csv`](datos/notas.csv) y [`datos/catalogo.csv`](datos/catalogo.csv). Los resultados son mejores cuando el agente puede ejecutar código.

DEIS reúne mediciones de otras instituciones y no cubre todo lo que existe. [`FUENTES.md`](FUENTES.md) enlaza otras fuentes públicas, para preguntas que la base no alcanza a responder.

Las respuestas de un agente pueden contener errores. Conviene revisar el código y los filtros que declare antes de usar sus resultados.

## Funcionamiento del versionado

DEIS publica una sola página, que reemplaza cada vez que actualiza los datos. La base completa viene dentro de esa página. Este repositorio la descarga cada tres horas y guarda en Git cada estado distinto.

En la carpeta `datos` se ve un solo HTML, el más reciente. Las versiones anteriores están en el historial de Git, y cada una se recupera completa por su etiqueta.

### Enfoque

```mermaid
flowchart LR
  deis["Página<br/>de DEIS"]
  subgraph evidencia["Evidencia"]
    a["HTML<br/>anterior"]
    b["HTML<br/>nuevo"]
  end
  subgraph interpretacion["Interpretación"]
    ta["Tabla<br/>anterior"]
    tb["Tabla<br/>nueva"]
  end
  subgraph significado["Significado"]
    cambios["cambios.csv<br/>agregado<br/>retirado<br/>modificado"]
  end

  deis -->|"cada 3 horas"| b
  a -->|"lectura"| ta
  b -->|"lectura"| tb
  ta -->|"comparación"| cambios
  tb -->|"por llave"| cambios
```

El diseño separa tres capas:

- Evidencia. Se versiona la página tal como DEIS la publicó. Es el único dato que no se puede reconstruir después.
- Interpretación. La tabla de resultados se genera desde la página cada vez que se lee. Si se corrige el extractor, las versiones antiguas se pueden volver a leer con la corrección.
- Significado. Git reconoce qué bytes cambiaron, pero desconoce qué es una muestra o un parámetro. La comparación por llave traduce esa diferencia a resultados agregados, retirados o modificados.

Git trata cada versión como una foto completa. Al empaquetarlas comprime lo que se repite entre ellas, y por eso el repositorio crece poco: en pruebas con actualizaciones simuladas, una página de 7,6 MB sumó unos 4 KB por versión.

La idea se parece a la de [Delta Lake](https://delta.io/), un formato para versionar tablas:

| Delta Lake | Este repositorio |
| --- | --- |
| Tabla en archivos Parquet | Página original en HTML |
| Registro de transacciones | Historial de Git y `datos/versiones.csv` |
| Lectura de una versión pasada (*time travel*) | Lectura por etiqueta |
| Registro de filas cambiadas (*Change Data Feed*) | `datos/cambios.csv` |

Delta Lake conviene con tablas grandes y consultas frecuentes en SQL. Para una página que cambia pocas veces, Git conserva el original y no requiere otra infraestructura.

### Identificación de una versión

Cada versión tiene un nombre formado por dos partes, por ejemplo `2026-12-29_f33382fc`:

- `2026-12-29` es la fecha de actualización que declara la página.
- `f33382fc` es la huella, un código calculado a partir de los datos. Si cambia un solo valor, cambia la huella.

La huella es necesaria porque DEIS puede corregir los datos sin modificar la fecha.

### Proceso de cada revisión

1. GitHub Actions descarga la página.
2. Se leen los datos y se comprueba que los totales coincidan con los que declara DEIS.
3. Se calcula la huella y se compara con la última registrada.
4. Se comparan las notas y el diccionario con los últimos registrados, y se anotan sus diferencias. También se actualiza el catálogo de valores.
5. Se actúa según el resultado:

| Situación | Acción |
| --- | --- |
| La página es idéntica | Ninguna |
| Cambió la página y los datos son los mismos | Se guarda el HTML, sin crear una versión |
| Cambiaron los datos | Se guarda el HTML, se crea una versión y se registran sus cambios |
| La página no se puede leer o los totales no coinciden | Se guarda el HTML y el proceso termina con error, para revisarlo |

### Registro de versiones

`datos/versiones.csv` tiene una fila por versión, con su nombre, fecha, huella, SHA-256 del HTML, Excel de origen y cantidad de resultados, muestras y puntos. El Excel de origen queda vacío desde el 30-12-2026, porque la página dejó de informarlo.

### Registro de cambios

`datos/cambios.csv` acumula las diferencias entre cada versión y la anterior. La primera versión no tiene con qué compararse, de modo que el archivo parte vacío. Este es un ejemplo ficticio de su contenido, con algunas columnas:

| version | tipo | muestra_id | parametro | campo | antes | ahora |
| --- | --- | --- | --- | --- | --- | --- |
| 2027-01-05_a1b2c3d4 | agregado | RM-M100 | Cobre | resultado | | <0.01 |
| 2027-01-05_a1b2c3d4 | retirado | RM-M004 | pH | resultado | 7.2 | |
| 2027-01-05_a1b2c3d4 | modificado | RM-M001 | pH | valor | 6.53 | 6.35 |

- Un resultado agregado o retirado ocupa una fila. Si está bajo o sobre el límite, se escribe con `<` o `>`.
- Un resultado modificado ocupa una fila por cada campo que cambió.
- Una actualización con más de 100.000 cambios se resume en una fila de tipo `masivo`. El detalle se obtiene con `comparar_versiones()`.

### Registro de cambios en las notas

DEIS acompaña la base con notas sobre su contenido, como la cobertura o los resultados excluidos, y con un diccionario de variables. `datos/cambios_notas.csv` acumula sus diferencias, con una fila por cada texto agregado, retirado o modificado:

| Columna | Contenido |
| --- | --- |
| `detectado` | Fecha de la revisión que encontró el cambio |
| `version` | Última versión de los datos en ese momento |
| `tipo` | `agregado`, `retirado` o `modificado` |
| `seccion` | `notas` o `diccionario` |
| `nombre` | Título de la nota o variable del diccionario |
| `fuente` | Institución a la que se refiere la nota |
| `campo` | Parte que cambió, por ejemplo `texto`, `fuente` o `valores` |
| `antes`, `ahora` | Texto anterior y actual |

Las notas pueden cambiar aunque los datos sean los mismos. En ese caso el cambio se registra sin crear una versión. `datos/notas.csv` contiene las notas y el diccionario vigentes, y sirve de base para la comparación siguiente.

### Formatos de la página

DEIS cambió la estructura de la página el 30-12-2026: los resultados vienen comprimidos, se incorporaron las mediciones de la SISS y se agregó la columna `fuente`, que distingue a la empresa sanitaria. Las funciones leen ambos formatos.

La página puede mostrar una institución con un nombre distinto del que escribe en su CSV. Las funciones leen esas equivalencias en la propia página y usan el nombre del CSV.

Las instituciones, los parámetros, las normas y los demás valores se toman de cada página, de modo que DEIS puede agregarlos o renombrarlos sin que haya que ajustar las funciones. Si cambia el nombre de una institución o la redacción de una nota, la lectura en R continúa y deja un aviso. Se detiene si los totales no coinciden, si hay resultados repetidos o si cambian las columnas o la codificación, porque en esos casos los datos podrían quedar mal leídos.

Las versiones anteriores a esa fecha conservan sus 18 columnas y su huella. Al compararlas con una posterior se consideran las columnas comunes, de modo que la aparición de `fuente` no se registra como un cambio en cada resultado.

### Límites

- Si DEIS publica dos cambios entre una revisión y la siguiente, solo se registra el último.
- El registro comienza el 29-12-2026. Las publicaciones anteriores no están disponibles.
- El registro cubre la base de agua. Si la página incluye otras bases, quedan guardadas en el HTML de cada revisión, sin una tabla propia.
- Los cambios se detectan por `muestra_id`. Si DEIS renumerara las muestras, aparecerían como modificadas sin haber cambiado. `comparar_versiones()` advierte cuando hay muestras que cambiaron de punto o fecha.

## Contenido

| Ruta | Contenido |
| --- | --- |
| `datos/pagina.html` | Última página descargada, con la base, las notas y el diccionario de DEIS |
| `datos/versiones.csv` | Registro de versiones |
| `datos/cambios.csv` | Registro de cambios en los resultados |
| `datos/cambios_notas.csv` | Registro de cambios en las notas y el diccionario |
| `datos/notas.csv` | Notas y diccionario vigentes |
| `datos/catalogo.csv` | Valores de las columnas de texto en la última versión, con su cantidad de resultados |
| `AGENTS.md` | Instrucciones para agentes de IA |
| `FUENTES.md` | Otras fuentes públicas relacionadas y criterios para usarlas |
| `R/agua_deis.R` | Funciones de lectura, registro y comparación |
| `python/agua_deis.py` | Función de lectura en Python |
| `scripts/actualizar.sh` | Descarga y registro |

## Consideraciones para el análisis

- La llave de cada resultado es `muestra_id`, `parametro` y `fraccion`.
- Si un resultado quedó bajo el límite de cuantificación, `valor` está vacío y ese límite aparece en `limite`. Un valor vacío no equivale a cero.
- Las fracciones total y disuelta se analizan por separado.
- Los resultados sin `unidad` no se deben comparar con otros, según indica DEIS.
- Las normas de referencia dependen del tipo de agua y no siempre son comparables entre sí. Las notas de DEIS indican a cuál corresponde cada una.

## Fuente y condiciones de uso

Los datos pertenecen a sus autores y fueron publicados por DEIS, que no declara una licencia. Al citarlos conviene indicar DEIS como fuente, la fecha de actualización y la huella de la versión.
