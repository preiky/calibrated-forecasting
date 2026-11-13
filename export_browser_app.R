# Build a standalone Shinylive site. Run from the repository folder.
if (!requireNamespace("shinylive", quietly = TRUE)) stop("Install shinylive first.")
args <- commandArgs(trailingOnly = TRUE)
output <- if (length(args)) args[1] else "work/browser-site"
if (file.exists(output)) stop("Choose a new output folder for the Shinylive export.")
stage <- tempfile("forecast-app-")
dir.create(stage)
dir.create(file.path(stage, "src", "R"), recursive = TRUE)
dir.create(file.path(stage, "docs", "assets"), recursive = TRUE)
files <- c("automate", "calibration", "composite", "design", "forecast", "history", "plot", "practice",
           "prompts", "providers", "templates", "workflow")
scripts <- file.path("src", "R", paste0(files, ".R"))
cards <- file.path("docs", "assets", c("no-university-degree.png", "university-degree.png"))
stopifnot(file.copy("browser_app.R", file.path(stage, "app.R")),
          all(file.copy(c(scripts, cards), file.path(stage, c(scripts, cards)))))
tryCatch(shinylive::export(stage, output), finally = unlink(stage, recursive = TRUE))
message("Static site ready in ", output, ". Deploy the contents on an HTTPS static host.")
