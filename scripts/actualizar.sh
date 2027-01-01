#!/usr/bin/env bash
# Descarga la página de DEIS, registra una versión nueva si los datos cambiaron, anota los
# cambios en las notas y el diccionario, y actualiza el catálogo de valores.
set -euo pipefail
cd "$(dirname "$0")/.."

url="https://repositoriodeis.minsal.cl/Publicaciones/vigilancia_calidad_de_aguas.html"
temporal=$(mktemp)
trap 'rm -f "$temporal"' EXIT

curl --fail --silent --show-error --location --compressed --retry 3 \
  "$url" --output "$temporal"
cat "$temporal" > datos/pagina.html
Rscript -e 'source("R/agua_deis.R"); guardar_version(); guardar_notas(); guardar_catalogo()'
