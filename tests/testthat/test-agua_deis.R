# muestra.html y muestra.csv contienen 12 muestras reales de la publicación del
# 29-12-2026, con los totales del README ajustados a 215 resultados.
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

test_that("el HTML equivale al CSV oficial", {
  expect_equal(filas(comparar_versiones("muestra.html", "muestra.csv")), sin_cambios)
  expect_equal(
    calcular_huella(leer_version("muestra.html")),
    calcular_huella(leer_version("muestra.csv"))
  )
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

  writeLines(sub('["punto_id",', '["punto",', html, fixed = TRUE), ruta, useBytes = TRUE)
  expect_error(leer_html(ruta), "diccionario")
})
