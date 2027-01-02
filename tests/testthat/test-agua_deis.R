# muestra.html y muestra.csv contienen 12 muestras reales de la publicación del
# 29-12-2026, con los totales del README ajustados a 215 resultados. muestra_siss.html y
# muestra_siss.csv contienen las mismas 12 y otras 4 de la SISS, una por cada fuente, en el
# formato del 30-12-2026.
# Ejecución desde la raíz: Rscript -e 'testthat::test_dir("tests/testthat")'

source("../../R/agua_deis.R")

# Crea un repositorio temporal con la muestra registrada y etiquetada, y se ubica en él.
usar_repositorio <- function(entorno = parent.frame()) {
  repositorio <- tempfile()
  dir.create(file.path(repositorio, "datos"), recursive = TRUE)
  file.copy("muestra.html", file.path(repositorio, "datos", "pagina.html"))
  original <- setwd(repositorio)
  withr::defer(setwd(original), envir = entorno)
  version <- suppressMessages(guardar_version())
  git <- function(...) system2("git", c(...), stdout = FALSE)
  git("init", "--quiet")
  git("add", ".")
  git("-c user.name=prueba -c user.email=prueba@example.com commit --quiet -m prueba")
  git("tag", version)
  version
}

filas <- function(comparacion) sapply(comparacion, nrow)
sin_cambios <- c(agregadas = 0, retiradas = 0, modificadas = 0, identificadores = 0)

test_that("el HTML equivale al CSV oficial en ambos formatos", {
  # Otra huella indica que cambió el cálculo y rompe la continuidad del registro.
  huellas <- c(muestra = "581e5304", muestra_siss = "e808361d")
  for (i in names(huellas)) {
    html <- paste0(i, ".html")
    csv <- paste0(i, ".csv")
    expect_equal(filas(comparar_versiones(html, csv)), sin_cambios)
    expect_equal(calcular_huella(leer_version(html)), huellas[[i]])
    expect_equal(calcular_huella(leer_version(csv)), huellas[[i]])
  }
})

# Copia muestra_siss.html con otros nombres para dos instituciones y, como hace la página desde
# el 31-12-2026, con la función que recupera los originales al escribir el CSV.
renombrar_instituciones <- function() {
  html <- readLines("muestra_siss.html", encoding = "UTF-8")
  html <- gsub('"SEREMI"', '"Nombre A"', html, fixed = TRUE)
  html <- gsub('"DGA"', '"Nombre B"', html, fixed = TRUE)
  ruta <- tempfile(fileext = ".html")
  nombres <- "const nomCsv=f=>f==='Nombre A'?'SEREMI':f==='Nombre B'?'DGA':f;"
  writeLines(c(html, nombres), ruta, useBytes = TRUE)
  ruta
}

test_that("las instituciones se leen con el nombre del CSV oficial", {
  ruta <- renombrar_instituciones()
  expect_setequal(
    leer_html(ruta)$readme[titulo == "Cobertura", fuente], c("Nombre A", "Nombre B", "SISS")
  )
  expect_equal(calcular_huella(leer_version(ruta)), "e808361d")
})

test_that("los cambios de nombre o de redacción no detienen la lectura", {
  html <- readLines("muestra_siss.html", encoding = "UTF-8")
  ruta <- tempfile(fileext = ".html")
  cambios <- list(
    c('"DGA"', '"Otra"', "no describe estos valores de institucion: Otra"),
    c('"Cobertura","SISS"', '"Cobertura","Otra"', "Las instituciones de los datos"),
    c("243 resultados de", "243 mediciones de", "No se encontraron los totales")
  )
  for (i in cambios) {
    writeLines(gsub(i[1], i[2], html, fixed = TRUE), ruta, useBytes = TRUE)
    avisos <- capture_warnings(datos <- leer_html(ruta)$datos)
    expect_match(avisos, i[3], all = FALSE)
    expect_equal(nrow(datos), nrow(leer_version("muestra_siss.html")))
  }
})

test_that("el catálogo cuenta los resultados de cada valor", {
  destino <- tempfile(fileext = ".csv")
  guardar_catalogo("muestra_siss.html", destino)
  catalogo <- fread(destino, na.strings = "")
  datos <- leer_version("muestra_siss.html")
  expect_true(all(catalogo[, sum(resultados), by = columna]$V1 == nrow(datos)))
  expect_setequal(catalogo$columna, setdiff(names(datos), numericas))
  expect_equal(
    catalogo[columna == "institucion" & valor == "SISS", resultados],
    datos[institucion == "SISS", .N]
  )
})

# Se omite si el Python de la variable de entorno PYTHON, o python3, no tiene pandas.
test_that("el lector en Python entrega la misma tabla que el de R", {
  python <- Sys.getenv("PYTHON", "python3")
  ejecutar <- function(codigo, ...) {
    suppressWarnings(system2(python, c("-B", "-c", shQuote(codigo), ...), stderr = FALSE))
  }
  skip_if(ejecutar("import pandas") != 0, "Python sin pandas")
  codigo <- paste(
    "import sys; sys.path.insert(0, '../../python')",
    "from agua_deis import leer_version",
    "leer_version(sys.argv[1]).to_csv(sys.argv[2], sep=';', decimal=',', index=False)",
    sep = "; "
  )
  for (html in c("muestra.html", "muestra_siss.html", renombrar_instituciones())) {
    csv <- tempfile(fileext = ".csv")
    expect_equal(ejecutar(codigo, html, csv), 0)
    expect_equal(calcular_huella(leer_version(csv)), calcular_huella(leer_version(html)))
  }
})

test_that("la columna fuente aparece solo en las versiones que la publican", {
  expect_equal(names(leer_version("muestra.html")), setdiff(columnas, "fuente"))
  nueva <- leer_version("muestra_siss.html")
  expect_equal(names(nueva), columnas)
  expect_setequal(
    nueva[institucion == "SISS", fuente],
    c("SISS", "SISS - Aguas Andinas", "SISS - Coopagua", "SISS - ESVAL")
  )
})

test_that("el formato comprimido admite grupos con posición explícita", {
  html <- readLines("muestra_siss.html", encoding = "UTF-8")
  html <- sub('"R":"\\|([^|]*)\\|([^|]*)\\|', '"R":"|1:\\2|0:\\1|2:', html)
  expect_true(any(grepl('"R":"|1:', html, fixed = TRUE)))
  ruta <- tempfile(fileext = ".html")
  writeLines(html, ruta, useBytes = TRUE)
  expect_equal(calcular_huella(leer_version(ruta)), "e808361d")
})

test_that("la comparación detecta filas agregadas, retiradas y modificadas", {
  anterior <- leer_version("muestra.html")
  nueva <- copy(anterior)

  # Cinco valores, un estado con su límite y la comuna de una muestra completa.
  valores <- nueva[, which(muestra_id == "RM-M001" & !is.na(valor))[1:5]]
  nueva[valores, valor := valor + 1]
  estado <- nueva[, which(muestra_id == "RM-M002" & estado == "cuantificado")[1]]
  nueva[estado, `:=`(estado = "bajo el límite", limite = valor, valor = NA)]
  nueva[muestra_id == "DGA-M04180", comuna := "Otra"]
  # Dos muestras nuevas con dos resultados cada una y tres resultados menos.
  extra <- nueva[muestra_id == "RM-M003"][1:4]
  extra[, muestra_id := rep(c("RM-M998", "RM-M999"), each = 2)]
  nueva <- rbind(nueva[-nueva[, which(muestra_id == "RM-M004")[1:3]]], extra)

  comparacion <- comparar_versiones(anterior, nueva)
  comuna <- anterior[muestra_id == "DGA-M04180", .N]
  expect_equal(
    filas(comparacion),
    c(agregadas = 4, retiradas = 3, modificadas = 6 + comuna, identificadores = 0)
  )
  expect_equal(
    comparacion$modificadas[muestra_id == "RM-M002", campos], "estado, valor, limite"
  )
})

test_that("una versión se recupera desde su etiqueta de Git", {
  html <- normalizePath("muestra.html")
  version <- usar_repositorio()
  expect_match(version, "^2026-12-29_[0-9a-f]{8}$")
  expect_equal(filas(comparar_versiones(html, version)), sin_cambios)
})

test_that("una versión ausente en Git se descarga por su nombre", {
  # Una carpeta temporal hace de sitio web, para que la prueba no dependa de la conexión.
  sitio <- tempfile()
  dir.create(file.path(sitio, "publicada", "datos"), recursive = TRUE)
  file.copy("muestra_siss.html", file.path(sitio, "publicada", "datos", "pagina.html"))
  original <- repositorio
  assign("repositorio", paste0("file://", sitio), envir = globalenv())
  withr::defer(assign("repositorio", original, envir = globalenv()))

  expect_equal(calcular_huella(leer_version("publicada")), "e808361d")
  expect_error(leer_version("inexistente"), "No existe un archivo ni una versión")
})

test_that("un HTML ya registrado no genera otra versión", {
  version <- usar_repositorio()
  expect_message(guardar_version(), "Sin cambios")
  expect_equal(fread("datos/versiones.csv")$version, version)
  expect_equal(nrow(fread("datos/cambios.csv")), 0)
})

test_that("una versión nueva escribe sus cambios", {
  version <- usar_repositorio()
  retirados <- leer_version(version)[muestra_id == "RM-M004", .N]
  html <- readLines("datos/pagina.html", encoding = "UTF-8")
  html <- sub("29-12-2026", "30-12-2026", html, fixed = TRUE)
  html <- sub("[0,0,0,6.53,null]", "[0,0,0,100000,null]", html, fixed = TRUE)
  html <- sub('"RM-M004"', '"RM-M100"', html, fixed = TRUE)
  writeLines(html, "datos/pagina.html", useBytes = TRUE)

  nueva <- suppressMessages(guardar_version())
  expect_equal(fread("datos/versiones.csv")$version, c(version, nueva))
  cambios <- fread("datos/cambios.csv", colClasses = "character", na.strings = "")
  expect_equal(unique(cambios$version_anterior), version)
  expect_equal(unique(cambios$version), nueva)
  expect_equal(
    cambios[, .N, by = tipo],
    data.table(tipo = c("agregado", "retirado", "modificado"), N = c(retirados, retirados, 1L))
  )
  modificado <- cambios[tipo == "modificado"]
  expect_equal(
    unlist(modificado[, .(muestra_id, parametro, campo, antes, ahora)], use.names = FALSE),
    c("RM-M001", "pH", "valor", "6.53", "100000")
  )
  expect_true(all(is.na(cambios[tipo == "agregado", antes])))
  expect_true(any(startsWith(cambios[tipo == "retirado", antes], "<")))
})

test_that("el paso al formato con la SISS registra solo los resultados agregados", {
  pagina <- normalizePath("muestra_siss.html")
  version <- usar_repositorio()
  file.copy(pagina, "datos/pagina.html", overwrite = TRUE)

  nueva <- suppressMessages(guardar_version())
  versiones <- fread("datos/versiones.csv", na.strings = "")
  expect_equal(versiones$version, c(version, nueva))
  expect_equal(is.na(versiones$origen), c(FALSE, TRUE))
  expect_equal(versiones$resultados, c(215, 243))
  cambios <- fread("datos/cambios.csv")
  expect_equal(cambios[, .N, by = tipo], data.table(tipo = "agregado", N = 28L))
  expect_true(all(startsWith(cambios$muestra_id, "SISS-")))
})

test_that("los cambios en las notas y el diccionario se registran una sola vez", {
  pagina <- normalizePath("muestra_siss.html")
  usar_repositorio()
  suppressMessages(guardar_notas())
  expect_equal(nrow(fread("datos/cambios_notas.csv")), 0)

  file.copy(pagina, "datos/pagina.html", overwrite = TRUE)
  nueva <- suppressMessages(guardar_version())
  suppressMessages(guardar_notas(fecha = "2026-12-30"))
  cambios <- fread("datos/cambios_notas.csv", colClasses = "character", na.strings = "")
  expect_equal(unique(cambios$version), nueva)
  expect_equal(unique(cambios$detectado), "2026-12-30")
  # Con el cambio de nombre de la fuente, las notas generales siguen emparejadas.
  expect_equal(
    cambios[nombre == "Última actualización" & campo == "texto", c(antes, ahora)],
    c("29-12-2026", "30-12-2026")
  )
  expect_equal(cambios[tipo == "retirado", .N], 0)
  expect_setequal(cambios[tipo == "agregado" & seccion == "notas", fuente], "SISS")
  expect_setequal(cambios[tipo == "agregado" & seccion == "diccionario", nombre], "fuente")

  suppressMessages(guardar_notas())
  expect_equal(nrow(fread("datos/cambios_notas.csv")), nrow(cambios))
})

test_that("un cambio solo en las notas se registra sin crear una versión", {
  version <- usar_repositorio()
  suppressMessages(guardar_notas())
  html <- readLines("datos/pagina.html", encoding = "UTF-8")
  html <- sub("se omiten 12 resultados de olor", "se omiten 20 resultados de olor", html)
  writeLines(html, "datos/pagina.html", useBytes = TRUE)

  expect_message(guardar_version(), "Sin cambios")
  cambios <- suppressMessages(guardar_notas())
  expect_equal(nrow(fread("datos/versiones.csv")), 1)
  expect_equal(cambios[, .(tipo, nombre, fuente, campo, version)], data.table(
    tipo = "modificado", nombre = "Resultados excluidos", fuente = "SEREMI",
    campo = "texto", version = version
  ))
})

test_that("los números se escriben sin espacios ni notación científica", {
  expect_equal(
    como_texto(c(0.019, 6.53, 1e-7, 1234567, NA)),
    c("0.019", "6.53", "0.0000001", "1234567", NA)
  )
})

test_that("los identificadores desplazados generan una advertencia", {
  anterior <- leer_version("muestra.html")
  ids <- unique(anterior$muestra_id)
  nueva <- copy(anterior)[, muestra_id := c(ids[-1], "DGA-M99999")[match(muestra_id, ids)]]
  expect_warning(comparar_versiones(anterior, nueva), "renumer")
})

test_that("un HTML sin datos o con totales distintos detiene la lectura", {
  html <- readLines("muestra.html", encoding = "UTF-8")
  ruta <- tempfile(fileext = ".html")

  writeLines("<html></html>", ruta)
  expect_error(leer_html(ruta), "No se encontraron los datos")

  writeLines(sub("215 resultados", "216 resultados", html), ruta, useBytes = TRUE)
  expect_error(leer_html(ruta), "El README declara 216")

  writeLines(sub("Última actualización", "Otro título", html), ruta, useBytes = TRUE)
  expect_error(leer_html(ruta), "fecha de actualización")

  writeLines(sub('["punto_id",', '["punto",', html, fixed = TRUE), ruta, useBytes = TRUE)
  expect_error(leer_html(ruta), "diccionario")
})

test_that("un HTML comprimido con contenido desconocido detiene la lectura", {
  html <- readLines("muestra_siss.html", encoding = "UTF-8")
  ruta <- tempfile(fileext = ".html")

  writeLines(sub('"R":"|0=', '"R":"|0?', html, fixed = TRUE), ruta, useBytes = TRUE)
  expect_error(leer_html(ruta), "codificación desconocida")

  # Una columna nueva después del identificador, en todos los puntos o en todas las muestras.
  for (id in c('("[A-Z]+-P[0-9]+",)', '("[A-Z]+-M[0-9]+",)')) {
    writeLines(gsub(id, '\\1"Nueva",', html), ruta, useBytes = TRUE)
    expect_error(leer_html(ruta), "cantidad de columnas")
  }
})
