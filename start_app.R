# Run source("start_app.R") from the RStudio project folder.
if (!requireNamespace("shiny", quietly = TRUE)) stop("Install the R package shiny first.")
shiny::runApp(".", host = "127.0.0.1", launch.browser = TRUE)
