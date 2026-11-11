if (!requireNamespace("shiny", quietly = TRUE)) {
  install.packages("shiny", repos = "https://cloud.r-project.org")
}
shiny::runApp(".", host = "127.0.0.1", launch.browser = TRUE)
