# Conveniences for setting up a study and reviewing its results.
open_study_file <- function(provider = c("ollama", "openai"),
                            calibration = c("without", "with"),
                            path = "work/my_study.R") {
  provider <- match.arg(provider)
  calibration <- match.arg(calibration)
  if (!file.exists(path)) {
    dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
    lines <- readLines("study.R", encoding = "UTF-8")
    lines <- sub('^provider <- "[^"]+"', paste0('provider <- "', provider, '"'), lines)
    lines <- sub('^calibration <- "[^"]+"', paste0('calibration <- "', calibration, '"'), lines)
    writeLines(enc2utf8(lines), path, useBytes = TRUE)
  } else {
    message("Opening the existing study file. Check its provider and calibration settings.")
  }
  file.edit(path)
  invisible(path)
}

use_openai_key <- function() {
  if (nzchar(Sys.getenv("OPENAI_API_KEY"))) return(invisible(TRUE))
  if (!requireNamespace("rstudioapi", quietly = TRUE) || !rstudioapi::isAvailable()) {
    stop("Open RStudio to enter a key, or set OPENAI_API_KEY before starting R.")
  }
  key <- rstudioapi::askForPassword("OpenAI API key")
  if (is.null(key) || !nzchar(key)) stop("Enter a project API key.")
  Sys.setenv(OPENAI_API_KEY = key)
  invisible(TRUE)
}

history_project <- function(counts, run = NULL, study = NULL, observed_sd = NULL) {
  if (is.null(run) == is.null(study)) stop("Supply a saved run folder or an earlier study, not both.")
  project <- if (is.null(study)) {
    list(directory = file.path(run, "target", "inputs"), counts = counts, runs = run)
  } else {
    list(study = study, counts = counts)
  }
  if (!is.null(observed_sd)) project$observed_sd <- observed_sd
  project
}

read_forecast_table <- function(path) {
  labels <- intersect(c("condition", "contrast"), names(read.csv(path, nrows = 0L)))
  read.csv(path, colClasses = setNames(rep("character", length(labels)), labels))
}

forecast_results <- function(run = "work/my_forecast", show_plot = interactive()) {
  directory <- file.path(run, "forecast")
  paths <- list.files(directory, pattern = "[.]csv$", full.names = TRUE)
  if (!length(paths)) stop("No forecast found. Run the study first or check the run folder.")
  tables <- setNames(lapply(paths, read_forecast_table), tools::file_path_sans_ext(basename(paths)))
  figure <- file.path(directory, "forecast.png")
  print(tables$conditions, row.names = FALSE)
  if (nrow(tables$contrasts)) print(tables$contrasts, row.names = FALSE)
  if (isTRUE(show_plot)) utils::browseURL(normalizePath(figure, winslash = "/"))
  invisible(c(tables, list(figure = figure)))
}

forecast_counts <- function(run = "work/my_forecast", file = file.path(run, "target_counts.csv")) {
  design <- v9_saved_design(file.path(run, "target", "inputs"))
  if (file.exists(file)) stop("The counts file already exists: ", file)
  rows <- lapply(design$ids, function(id) {
    data.frame(condition = id, rating = design$ratings[[id]], count = NA_integer_)
  })
  dir.create(dirname(file), recursive = TRUE, showWarnings = FALSE)
  write.csv(do.call(rbind, rows), file, row.names = FALSE, na = "")
  message("Fill in the count column in ", file, ".")
  invisible(file)
}

evaluate_forecast <- function(run = "work/my_forecast",
                              counts = file.path(run, "target_counts.csv"),
                              output = file.path(run, "scores")) {
  run_forecast("evaluate", file.path(run, "target", "inputs"), output,
               file.path(run, "forecast", "probabilities.csv"), counts)
}
