# Registro de versiones de la base de calidad del agua que publica DEIS.

suppressPackageStartupMessages(library(data.table))

columnas <- c(
  "institucion", "muestra_id", "punto_id", "region", "comuna", "punto",
  "fecha_muestra", "tipo_agua", "parametro", "fraccion", "estado", "valor",
  "limite", "unidad", "norma", "norma_min", "norma_max", "periodo"
)
numericas <- c("valor", "limite", "norma_min", "norma_max")
llave <- c("muestra_id", "parametro", "fraccion")

# Extrae la base, el README y el diccionario desde el HTML.
leer_html <- function(ruta) {
  lineas <- readLines(ruta, encoding = "UTF-8", warn = FALSE)
  linea <- grep("event:cut}=", lineas, fixed = TRUE, value = TRUE)
  if (length(linea) != 1) {
    stop("No se encontraron los datos en ", ruta, ". La página pudo cambiar de formato.")
  }
  json <- sub(";\\s*$", "", sub("^.*?event:cut\\}=", "", linea, perl = TRUE))
  json <- jsonlite::fromJSON(json)

  readme <- setNames(as.data.table(json$readme), c("titulo", "fuente", "texto"))
  diccionario <- setNames(
    as.data.table(json$dic),
    c("variable", "descripcion", "tipo", "valores")
  )
  if (!identical(diccionario$variable, columnas)) {
    stop("El diccionario ya no describe las 18 columnas conocidas.")
  }

  muestras <- setNames(as.data.table(json$M), columnas[1:7])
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
  setcolorder(datos, columnas)

  validar(datos, readme)
  list(
    datos = datos[],
    actualizacion = as.Date(
      readme[titulo == "Última actualización", texto], "%d-%m-%Y"
    ),
    origen = json$file,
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
  for (i in c("SEREMI", "DGA")) {
    comparar(readme[titulo == "Cobertura" & fuente == i, texto], datos[institucion == i])
  }
}

# Devuelve la tabla de 18 columnas desde un HTML, el CSV oficial o una etiqueta de Git.
leer_version <- function(version) {
  if (!file.exists(version)) {
    html <- tempfile(fileext = ".html")
    on.exit(unlink(html))
    objeto <- shQuote(paste0(version, ":datos/pagina.html"))
    if (system2("git", c("show", objeto), stdout = html, stderr = FALSE) != 0) {
      stop("No existe un archivo ni una versión registrada con el nombre ", version, ".")
    }
    version <- html
  }
  if (!grepl("\\.csv$", version)) return(leer_html(version)$datos)
  fread(
    version, sep = ";", dec = ",", na.strings = "", encoding = "UTF-8",
    colClasses = list(character = setdiff(columnas, numericas), numeric = numericas)
  )
}

# Identifica el contenido de la base, sin depender del diseño de la página.
calcular_huella <- function(datos) {
  temporal <- tempfile(fileext = ".csv")
  on.exit(unlink(temporal))
  fwrite(setorderv(copy(datos), llave), temporal)
  substr(tools::md5sum(temporal), 1, 8)[[1]]
}

# Agrega una fila al registro si la huella difiere de la última. Git conserva el HTML.
guardar_version <- function(ruta = "datos/pagina.html", registro = "datos/versiones.csv") {
  version <- leer_html(ruta)
  huella <- calcular_huella(version$datos)
  if (file.exists(registro) && tail(fread(registro)$huella, 1) == huella) {
    message("Sin cambios: la huella ", huella, " ya es la última registrada.")
    return(invisible(NULL))
  }

  etiqueta <- paste0(version$actualizacion, "_", huella)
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
  message("Versión registrada: ", etiqueta)
  invisible(etiqueta)
}

# Compara dos tablas o dos versiones en cualquiera de los formatos de leer_version().
comparar_versiones <- function(anterior, nueva) {
  if (is.character(anterior)) anterior <- leer_version(anterior)
  if (is.character(nueva)) nueva <- leer_version(nueva)

  ambas <- merge(anterior, nueva, by = llave, suffixes = c("_antes", "_ahora"))
  cambios <- rbindlist(lapply(setdiff(columnas, llave), function(campo) {
    antes <- ambas[[paste0(campo, "_antes")]]
    ahora <- ambas[[paste0(campo, "_ahora")]]
    distinto <- is.na(antes) != is.na(ahora)
    # fread() redondea los números del CSV oficial con más de 15 cifras, de ahí la tolerancia.
    distinto <- distinto | fcoalesce(
      if (campo %in% numericas) abs(antes - ahora) > 1e-12 * abs(antes) else antes != ahora,
      FALSE
    )
    ambas[distinto, c(.SD, list(
      campo = campo, antes = as.character(antes[distinto]), ahora = as.character(ahora[distinto])
    )), .SDcols = llave]
  }))
  modificadas <- cambios[, .(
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
