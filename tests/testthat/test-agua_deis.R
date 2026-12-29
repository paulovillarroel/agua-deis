# muestra.html y muestra.csv contienen 12 muestras reales de la publicación del
# 29-12-2026, con los totales del README ajustados a 215 resultados.
# Ejecución desde la raíz: Rscript -e 'testthat::test_dir("tests/testthat")'

source("../../R/agua_deis.R")

filas <- function(comparacion) sapply(comparacion, nrow)
sin_cambios <- c(agregadas = 0, retiradas = 0, modificadas = 0, identificadores = 0)

test_that("el HTML equivale al CSV oficial", {
  expect_equal(filas(comparar_versiones("muestra.html", "muestra.csv")), sin_cambios)
  expect_equal(
    calcular_huella(leer_version("muestra.html")),
    calcular_huella(leer_version("muestra.csv"))
  )
})

test_that("una versión se recupera desde su etiqueta de Git", {
  git <- function(...) system2("git", c("-C", repositorio, ...), stdout = FALSE)
  repositorio <- tempfile()
  dir.create(file.path(repositorio, "datos"), recursive = TRUE)
  file.copy("muestra.html", file.path(repositorio, "datos", "pagina.html"))
  git("init", "--quiet")
  git("add", ".")
  git("-c user.name=prueba -c user.email=prueba@example.com commit --quiet -m prueba")
  git("tag", "2026-12-29_prueba")

  html <- normalizePath("muestra.html")
  anterior <- setwd(repositorio)
  on.exit(setwd(anterior))
  expect_equal(filas(comparar_versiones(html, "2026-12-29_prueba")), sin_cambios)
  expect_error(leer_version("inexistente"), "No existe un archivo ni una versión")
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

test_that("un HTML ya registrado no genera otra versión", {
  registro <- tempfile(fileext = ".csv")
  version <- suppressMessages(guardar_version("muestra.html", registro))
  expect_match(version, "^2026-12-29_[0-9a-f]{8}$")
  expect_message(guardar_version("muestra.html", registro), "Sin cambios")
  expect_equal(fread(registro)$version, version)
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
