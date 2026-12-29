# Versiones de la base de calidad del agua de DEIS

Registro de las versiones publicadas por DEIS en su página de [vigilancia de la calidad del agua](https://repositoriodeis.minsal.cl/Publicaciones/vigilancia_calidad_de_aguas.html), con mediciones de las SEREMI de Salud y la DGA en las regiones Metropolitana y de Valparaíso.

El CSV que ofrece esa página carece de fecha y versión, y las publicaciones anteriores se pierden al actualizarla. Este repositorio conserva cada versión, la identifica y permite saber qué cambió entre una y otra.

## Origen de los datos y responsabilidad

Los datos se obtienen de forma automatizada desde el sitio de DEIS y se reproducen tal como fueron publicados. El proceso no corrige, completa ni valida las mediciones.

El contenido de los datos es responsabilidad de DEIS, incluidos sus errores, omisiones, cambios e interrupciones. Las consultas sobre las mediciones deben dirigirse a esa institución. DEIS advierte además que los datos son preliminares y pueden cambiar.

Este es un proyecto independiente, sin relación con DEIS ni con el Ministerio de Salud.

## Contenido

| Ruta | Contenido |
| --- | --- |
| `datos/pagina.html` | Última página descargada, que incluye la base, las notas y el diccionario de DEIS |
| `datos/versiones.csv` | Lista de versiones, con fecha declarada, huella, SHA-256 del HTML y totales |
| `R/agua_deis.R` | Funciones de lectura, registro y comparación |
| `scripts/actualizar.sh` | Descarga y registro, que GitHub Actions ejecuta cada tres horas |

Cada versión tiene una etiqueta de Git con su fecha y su huella, por ejemplo `2026-12-29_f33382fc`. La huella identifica el contenido de la base. Dos páginas con la misma huella tienen los mismos datos, aunque haya cambiado su diseño.

## Lectura de una versión

Las funciones se usan desde una copia local del repositorio y requieren los paquetes `data.table` y `jsonlite`.

```r
source("R/agua_deis.R")
actual <- leer_version("datos/pagina.html")
anterior <- leer_version("2026-12-29_f33382fc")
```

La página original de una versión también se puede extraer con Git:

```bash
git show 2026-12-29_f33382fc:datos/pagina.html > pagina.html
```

## Comparación de versiones

```r
cambios <- comparar_versiones("2026-12-29_f33382fc", "datos/pagina.html")
cambios$agregadas
cambios$retiradas
cambios$modificadas
```

Las funciones también aceptan el CSV descargado desde la página de DEIS, lo que permite saber a qué versión corresponde:

```r
calcular_huella(leer_version("Vigilancia_calidad_agua_base_completa.csv"))
```

## Uso de los datos

- La llave de cada resultado es `muestra_id`, `parametro` y `fraccion`.
- Si `estado` es «bajo el límite», `valor` está vacío y el límite de cuantificación aparece en `limite`. Un valor vacío no equivale a cero.
- Las fracciones total y disuelta se analizan por separado.
- Los resultados sin `unidad` no se deben comparar con otros, según indica DEIS.
- La NCh 1333 rige para agua de riego y el DS 735 para agua potable.

## Fuente y condiciones de uso

Los datos pertenecen a sus autores y fueron publicados por DEIS, que no declara una licencia. Al citarlos conviene indicar DEIS como fuente, la fecha de actualización y la huella de la versión.
