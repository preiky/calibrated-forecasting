# Run source("start_app.R") in the RStudio project.
viewer <- getOption("viewer")
if (!identical(Sys.getenv("RSTUDIO"), "1") || !is.function(viewer)) {
  stop("Open the project in RStudio and run source('start_app.R') in its Console.")
}
if (!requireNamespace("shiny", quietly = TRUE)) stop("Install the R package shiny first.")
shiny::runApp(".", host = "127.0.0.1", launch.browser = viewer)
