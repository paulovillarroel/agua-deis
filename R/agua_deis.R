# Registro de versiones de la base de calidad del agua que publica DEIS.

suppressPackageStartupMessages(library(data.table))

# La página del 30-12-2026 agregó la columna fuente. Las anteriores tienen solo las otras 18.
columnas <- c(
  "institucion", "muestra_id", "punto_id", "region", "comuna", "punto",
  "fecha_muestra", "tipo_agua", "parametro", "fraccion", "estado", "valor",
  "limite", "unidad", "norma", "norma_min", "norma_max", "periodo", "fuente"
)
numericas <- c("valor", "limite", "norma_min", "norma_max")
llave <- c("muestra_id", "parametro", "fraccion")
repositorio <- "https://raw.githubusercontent.com/paulovillarroel/agua-deis"

# Lleva el JSON comprimido, vigente desde el 30-12-2026, a la estructura del original.
# Replica la función decodificar() de la página.
decodificar <- function(json) {
  if (!is.character(json$R)) return(json)

  # Las columnas de P y M se toman por posición. Una más o una menos las dejaría corridas.
  if (!identical(c(ncol(json$P), ncol(json$M)), c(6L, 3L))) {
    stop("Cambió la cantidad de columnas de los puntos o de las muestras.")
  }

  # Cada muestra trae la posición de su punto en P, que cuenta desde 0.
  p <- json$P[as.integer(json$M[, 1]) + 1, ]
  json$M <- cbind(p[, 1], json$M[, 2], p[, 2:5], json$M[, 3], p[, 6])

  # Un grupo por muestra, separado por "|". Si parte con "n:", la cuenta sigue desde n.
  grupos <- strsplit(substring(json$R, 2), "|", fixed = TRUE)[[1]]
  orden <- seq_along(grupos) - 1L
  salto <- as.integer(fifelse(grepl(":", grupos), sub(":.*", "", grupos), NA)) - orden
  salto[1] <- fcoalesce(salto[1], 0L)
  muestra <- orden + nafill(salto, "locf")

  # Cada resultado es serie en base 36, signo del estado, valor y límite: "2~/11".
  resultados <- strsplit(sub("^[0-9]+:", "", grupos), ",", fixed = TRUE)
  muestra <- rep(muestra, lengths(resultados))
  resultados <- unlist(resultados)
  patron <- "^([0-9a-z]+)([=~!@])([^/]*)/?([^/]*)$"
  if (!all(grepl(patron, resultados))) {
    stop("Hay resultados con una codificación desconocida.")
  }
  parte <- function(i) sub(patron, paste0("\\", i), resultados)
  json$R <- cbind(
    muestra, strtoi(parte(1), 36), match(parte(2), c("=", "~", "!", "@")) - 1,
    as.numeric(parte(3)), as.numeric(parte(4))
  )
  json
}

# Extrae la base, el README y el diccionario desde el HTML.
leer_html <- function(ruta) {
  lineas <- readLines(ruta, encoding = "UTF-8", warn = FALSE)
  # El JSON sigue a la declaración de variables o, desde el 30-12-2026, viene en un bloque propio.
  inicio <- "^.*?(event:cut\\}=(?=\\{)|<script[^>]* id=\"datos-json\"[^>]*>)"
  linea <- grep(inicio, lineas, perl = TRUE, value = TRUE)
  if (length(linea) != 1) {
    stop("No se encontraron los datos en ", ruta, ". La página pudo cambiar de formato.")
  }
  json <- sub("(;|</script>)\\s*$", "", sub(inicio, "", linea, perl = TRUE))
  json <- decodificar(jsonlite::fromJSON(json))

  readme <- setNames(as.data.table(json$readme), c("titulo", "fuente", "texto"))
  diccionario <- setNames(
    as.data.table(json$dic),
    c("variable", "descripcion", "tipo", "valores")
  )
  if (!identical(union(diccionario$variable, "fuente"), columnas)) {
    stop("El diccionario ya no describe las columnas conocidas.")
  }

  muestras <- setNames(as.data.table(json$M), c(columnas[1:7], "fuente")[seq_len(ncol(json$M))])
  series <- setNames(
    as.data.table(json$S),
    c("parametro", "fraccion", "unidad", "tipo_agua", "norma", "norma_min", "norma_max")
  )
  # Las posiciones del JSON cuentan desde 0.
  r <- json$R
  datos <- cbind(
    muestras[r[, 1] + 1],
    series[r[, 2] + 1],
    data.table(estado = json$E[r[, 3] + 1], valor = r[, 4], limite = r[, 5])
  )
  datos[, (numericas) := lapply(.SD, as.numeric), .SDcols = numericas]
  datos[, periodo := fifelse(
    fecha_muestra < json$event, "Antes del evento", "Desde el evento"
  )]
  datos <- datos[, diccionario$variable, with = FALSE]

  validar(datos, readme)
  # La página puede escribir en su CSV un nombre distinto del que muestra. Su función nomCsv()
  # define esas equivalencias, con la forma f==='nombre en la página'?'nombre en el CSV'.
  nombres <- regmatches(lineas, regexpr("nomCsv=f=>[^;]*", lineas))
  nombres <- regmatches(nombres, gregexpr("f==='[^']+'\\?'[^']+'", nombres))
  for (i in intersect(c("institucion", "fuente"), names(datos))) {
    for (par in strsplit(as.character(unlist(nombres)), "'")) {
      datos[get(i) == par[2], (i) := par[4]]
    }
    descritos <- strsplit(diccionario[variable == i, valores], " | ", fixed = TRUE)[[1]]
    otros <- setdiff(datos[[i]], descritos)
    if (length(otros)) {
      warning("El diccionario no describe estos valores de ", i, ": ", toString(otros))
    }
  }
  actualizacion <- as.Date(readme[titulo == "Última actualización", texto], "%d-%m-%Y")
  if (length(actualizacion) != 1 || is.na(actualizacion)) {
    stop("La página no informa su fecha de actualización.")
  }
  list(
    datos = datos[],
    actualizacion = actualizacion,
    # La página dejó de informar el Excel de origen el 30-12-2026.
    origen = if (is.null(json$file)) NA_character_ else json$file,
    readme = readme,
    diccionario = diccionario
  )
}

# Detiene la lectura si los datos no calzan con lo que declara el README.
validar <- function(datos, readme) {
  if (anyDuplicated(datos, by = llave)) {
    stop("La llave muestra_id + parametro + fraccion tiene duplicados.")
  }
  if (anyNA(as.Date(datos$fecha_muestra, "%Y-%m-%d"))) {
    stop("Hay fechas de muestra vacías o con otro formato.")
  }
  patron <- "([0-9.]+) resultados (?:de|en) ([0-9.]+) muestras en ([0-9.]+) puntos"
  comparar <- function(texto, d) {
    declarado <- regmatches(texto, regexec(patron, texto, perl = TRUE))[[1]][-1]
    if (!length(declarado)) {
      warning("No se encontraron los totales en la nota: ", texto)
      return()
    }
    declarado <- as.integer(gsub(".", "", declarado, fixed = TRUE))
    leido <- c(nrow(d), uniqueN(d$muestra_id), uniqueN(d$punto_id))
    if (!identical(declarado, leido)) {
      stop(
        "El README declara ", paste(declarado, collapse = ", "),
        " resultados, muestras y puntos, y se leyeron ", paste(leido, collapse = ", "), "."
      )
    }
  }
  comparar(readme[titulo == "Contenido", texto], datos)
  cobertura <- readme[titulo == "Cobertura"]
  if (!setequal(cobertura$fuente, datos$institucion)) {
    warning("Las instituciones de los datos no son las que declara el README.")
  }
  for (i in intersect(cobertura$fuente, datos$institucion)) {
    comparar(cobertura[fuente == i, texto], datos[institucion == i])
  }
}

# Devuelve la tabla de resultados desde un HTML, el CSV oficial o el nombre de una versión.
# Una versión se busca en la copia local de Git y, si no está ahí, se descarga.
leer_version <- function(version) {
  if (!file.exists(version)) {
    html <- tempfile(fileext = ".html")
    on.exit(unlink(html))
    objeto <- shQuote(paste0(version, ":datos/pagina.html"))
    direccion <- paste0(repositorio, "/", version, "/datos/pagina.html")
    suppressWarnings(
      if (system2("git", c("show", objeto), stdout = html, stderr = FALSE) != 0) tryCatch(
        download.file(direccion, html, mode = "wb", quiet = TRUE),
        error = function(e) stop(
          "No existe un archivo ni una versión registrada con el nombre ", version,
          ", o no se pudo descargar.", call. = FALSE
        )
      )
    )
    version <- html
  }
  if (!grepl("\\.csv$", version)) return(leer_html(version)$datos)
  presentes <- names(fread(version, sep = ";", nrows = 0))
  fread(
    version, sep = ";", dec = ",", na.strings = "", encoding = "UTF-8",
    colClasses = list(character = setdiff(presentes, numericas), numeric = numericas)
  )
}

# Identifica el contenido de la base, sin depender del diseño de la página.
calcular_huella <- function(datos) {
  temporal <- tempfile(fileext = ".csv")
  on.exit(unlink(temporal))
  fwrite(setorderv(copy(datos), llave), temporal)
  substr(tools::md5sum(temporal), 1, 8)[[1]]
}

# Agrega una fila al registro si la huella difiere de la última, y escribe en cambios.csv
# las diferencias con la versión anterior. Git conserva el HTML.
guardar_version <- function(ruta = "datos/pagina.html", registro = "datos/versiones.csv") {
  version <- leer_html(ruta)
  huella <- calcular_huella(version$datos)
  etiqueta <- paste0(version$actualizacion, "_", huella)
  anterior <- version$datos
  etiqueta_anterior <- NA_character_
  if (file.exists(registro)) {
    ultima <- tail(fread(registro), 1)
    if (ultima$huella == huella) {
      message("Sin cambios: la huella ", huella, " ya es la última registrada.")
      return(invisible(NULL))
    }
    etiqueta_anterior <- ultima$version
    anterior <- leer_version(etiqueta_anterior)
  }

  cambios <- listar_cambios(anterior, version$datos)
  # Un archivo de más de 100 MB impediría enviar la versión a GitHub.
  if (nrow(cambios) > 1e5) {
    resumen <- data.table(tipo = "masivo", ahora = paste(nrow(cambios), "cambios sin detallar"))
    cambios <- rbind(cambios[0], resumen, fill = TRUE)
  }
  cambios[, `:=`(version_anterior = etiqueta_anterior, version = etiqueta)]
  setcolorder(cambios, c("version_anterior", "version"))
  archivo_cambios <- file.path(dirname(registro), "cambios.csv")
  fwrite(cambios, archivo_cambios, append = file.exists(archivo_cambios))
  fwrite(
    data.table(
      version = etiqueta,
      actualizacion = version$actualizacion,
      huella = huella,
      sha256_html = tools::sha256sum(ruta),
      origen = version$origen,
      resultados = nrow(version$datos),
      muestras = uniqueN(version$datos$muestra_id),
      puntos = uniqueN(version$datos$punto_id)
    ),
    registro, append = file.exists(registro)
  )
  message("Versión registrada: ", etiqueta, ", con ", nrow(cambios), " filas en cambios.csv.")
  invisible(etiqueta)
}

# Escribe los números con hasta 15 cifras, sin notación científica ni el relleno de formatC().
como_texto <- function(x) {
  if (!is.numeric(x)) return(x)
  fifelse(is.na(x), NA_character_, trimws(formatC(x, digits = 15, format = "fg")))
}

# Una fila por cada campo que cambió en los resultados presentes en ambas tablas.
# Una columna que está en una sola de ellas no cuenta como cambio.
campos_modificados <- function(anterior, nueva) {
  ambas <- merge(anterior, nueva, by = llave, suffixes = c("_antes", "_ahora"))
  campos <- setdiff(intersect(names(anterior), names(nueva)), llave)
  rbindlist(lapply(campos, function(campo) {
    antes <- ambas[[paste0(campo, "_antes")]]
    ahora <- ambas[[paste0(campo, "_ahora")]]
    # fread() redondea los números del CSV oficial con más de 15 cifras, de ahí la tolerancia.
    distinto <- is.na(antes) != is.na(ahora) | fcoalesce(
      if (campo %in% numericas) abs(antes - ahora) > 1e-12 * abs(antes) else antes != ahora,
      FALSE
    )
    ambas[distinto, .(
      muestra_id, parametro, fraccion,
      punto_id = punto_id_ahora, fecha_muestra = fecha_muestra_ahora,
      campo = rep(campo, .N),
      antes = como_texto(antes[distinto]), ahora = como_texto(ahora[distinto])
    )]
  }))
}

# Reúne en una sola tabla los resultados agregados, retirados y modificados.
listar_cambios <- function(anterior, nueva) {
  # Los resultados bajo o sobre el límite se escriben como "<11" o ">500".
  completos <- function(d, tipo) {
    resultado <- d[, fcase(
      estado == "bajo el límite", paste0("<", como_texto(limite)),
      estado == "sobre el límite", paste0(">", como_texto(limite)),
      default = como_texto(valor)
    )]
    vacio <- rep(NA_character_, nrow(d))
    d[, .(
      tipo = rep(tipo, .N), muestra_id, parametro, fraccion, punto_id, fecha_muestra,
      campo = rep("resultado", .N),
      antes = if (tipo == "retirado") resultado else vacio,
      ahora = if (tipo == "agregado") resultado else vacio
    )]
  }
  modificados <- campos_modificados(anterior, nueva)
  rbind(
    completos(nueva[!anterior, on = llave], "agregado"),
    completos(anterior[!nueva, on = llave], "retirado"),
    cbind(tipo = rep("modificado", nrow(modificados)), modificados)
  )
}

# Reúne las notas y el diccionario de leer_html() en una tabla, con una fila por texto.
tabular_notas <- function(version) {
  notas <- version$readme[, .(
    seccion = "notas",
    # Un título vacío continúa la nota anterior.
    nombre = titulo[cummax(fifelse(titulo == "", 0L, seq_len(.N)))],
    fuente, campo = "texto", texto
  )]
  diccionario <- melt(
    version$diccionario, id.vars = "variable",
    variable.name = "campo", value.name = "texto", variable.factor = FALSE
  )
  diccionario <- diccionario[, .(
    seccion = "diccionario", nombre = variable, fuente = NA_character_, campo, texto
  )]
  rbind(notas, diccionario)[texto == "", texto := NA][]
}

# Una fila por cada texto agregado, retirado o modificado entre dos tablas de tabular_notas().
comparar_notas <- function(anterior, nueva) {
  anterior <- copy(anterior)[, `:=`(fila = .I, n = rowid(seccion, nombre, campo, fuente))]
  nueva <- copy(nueva)[, `:=`(fila = .I, n = rowid(seccion, nombre, campo, fuente))]
  emparejar <- function(a, b, por) {
    b[a, on = por, .(antes = i.fila, ahora = x.fila), nomatch = NULL]
  }

  # Primero se emparejan los textos de igual título y fuente. Los restantes, por su orden en el
  # título: DEIS renombra la fuente de casi todas las notas al incorporar una institución.
  pares <- emparejar(anterior, nueva, c("seccion", "nombre", "campo", "fuente", "n"))
  resto <- lapply(
    list(anterior[!fila %in% pares$antes], nueva[!fila %in% pares$ahora]),
    function(d) d[, n := rowid(seccion, nombre, campo)]
  )
  pares <- rbind(pares, emparejar(resto[[1]], resto[[2]], c("seccion", "nombre", "campo", "n")))

  a <- anterior[pares$antes]
  b <- nueva[pares$ahora]
  distinto <- function(x, y) fcoalesce(x, "") != fcoalesce(y, "")
  rbind(
    nueva[!fila %in% pares$ahora, .(
      tipo = rep("agregado", .N), seccion, nombre, fuente, campo,
      antes = rep(NA_character_, .N), ahora = texto
    )],
    anterior[!fila %in% pares$antes, .(
      tipo = rep("retirado", .N), seccion, nombre, fuente, campo,
      antes = texto, ahora = rep(NA_character_, .N)
    )],
    b[, .(
      tipo = "modificado", seccion, nombre, fuente, campo, antes = a$texto, ahora = texto
    )][distinto(antes, ahora)],
    b[, .(
      tipo = "modificado", seccion, nombre, fuente, campo = "fuente",
      antes = a$fuente, ahora = fuente
    )][distinto(antes, ahora)]
  )
}

# Agrega a cambios_notas.csv las diferencias con notas.csv, que guarda las últimas notas leídas,
# y lo actualiza. Las notas pueden cambiar aunque los datos sean los mismos.
guardar_notas <- function(ruta = "datos/pagina.html", registro = "datos/versiones.csv",
                          fecha = as.Date(Sys.time(), tz = "America/Santiago")) {
  nueva <- tabular_notas(leer_html(ruta))
  archivo_notas <- file.path(dirname(registro), "notas.csv")
  archivo_cambios <- file.path(dirname(registro), "cambios_notas.csv")
  # fread() deja duplicadas las comillas internas de un texto, de ahí read.csv().
  anterior <- if (!file.exists(archivo_notas)) nueva else {
    as.data.table(read.csv(
      archivo_notas, colClasses = "character", na.strings = "", encoding = "UTF-8"
    ))
  }

  cambios <- comparar_notas(anterior, nueva)
  cambios[, `:=`(detectado = fecha, version = tail(fread(registro)$version, 1))]
  setcolorder(cambios, c("detectado", "version"))
  fwrite(cambios, archivo_cambios, append = file.exists(archivo_cambios))
  fwrite(nueva, archivo_notas)
  message("Notas y diccionario: ", nrow(cambios), " filas en cambios_notas.csv.")
  invisible(cambios)
}

# Escribe los valores de las columnas de texto, con la cantidad de resultados de cada uno. Si una
# columna tiene más de 200 valores, escribe solo cuántos son.
guardar_catalogo <- function(ruta = "datos/pagina.html", destino = "datos/catalogo.csv") {
  datos <- leer_html(ruta)$datos
  catalogo <- rbindlist(lapply(setdiff(names(datos), numericas), function(i) {
    cantidad <- uniqueN(datos[[i]])
    if (cantidad > 200) {
      return(data.table(
        valor = paste0("(", cantidad, " valores distintos)"), columna = i, resultados = nrow(datos)
      ))
    }
    datos[, .(columna = i, resultados = .N), keyby = .(valor = get(i))]
  }))
  fwrite(setcolorder(catalogo, "columna"), destino)
}

# Compara dos tablas o dos versiones en cualquiera de los formatos de leer_version().
comparar_versiones <- function(anterior, nueva) {
  if (is.character(anterior)) anterior <- leer_version(anterior)
  if (is.character(nueva)) nueva <- leer_version(nueva)

  modificadas <- campos_modificados(anterior, nueva)[, .(
    campos = paste(campo, collapse = ", "),
    detalle = paste0(
      campo, ": ", fcoalesce(antes, "vacío"), " > ", fcoalesce(ahora, "vacío"),
      collapse = "; "
    )
  ), by = llave]

  # Una muestra que cambia de punto o fecha sugiere que los identificadores se renumeraron.
  lugar <- c("muestra_id", "punto_id", "fecha_muestra")
  identificadores <- merge(
    unique(anterior[, ..lugar]), unique(nueva[, ..lugar]),
    by = "muestra_id", suffixes = c("_antes", "_ahora")
  )[punto_id_antes != punto_id_ahora | fecha_muestra_antes != fecha_muestra_ahora]
  if (nrow(identificadores)) {
    warning(
      nrow(identificadores), " muestras cambiaron de punto o fecha. ",
      "Revisar si DEIS renumeró muestra_id antes de usar la comparación."
    )
  }

  list(
    agregadas = nueva[!anterior, on = llave],
    retiradas = anterior[!nueva, on = llave],
    modificadas = modificadas,
    identificadores = identificadores
  )
}
