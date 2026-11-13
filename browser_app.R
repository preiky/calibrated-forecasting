# Shinylive entry point. The export script renames this file to app.R.
library(shiny)
source("src/R/practice.R")

ui <- fluidPage(
  titlePanel("Calibrated forecasting"),
  tags$style("body {max-width: 1100px; margin: 24px auto; font-size: 16px;} .well {background: #f7f7f7;} h2,h3 {font-family: Georgia,serif;}"),
  sidebarLayout(
    sidebarPanel(
      selectInput("workflow", "Study", c("Try the synthetic example" = "practice",
                                        "Calibrate my own forecasts" = "own")),
      selectInput("calibration", "Calibration", c("Without historical human data" = "without",
                                                  "With historical human data" = "with")),
      conditionalPanel("input.workflow === 'own'",
        fileInput("target", "New study: model forecast input files", multiple = TRUE, accept = ".csv"),
        conditionalPanel("input.calibration === 'with'",
          numericInput("projects", "Number of earlier projects", 1, min = 1, max = 20),
          uiOutput("history_inputs"))
      ),
      actionButton("run", "Run calibration"),
      textOutput("status")
    ),
    mainPanel(
      conditionalPanel("input.workflow === 'practice'",
        p("Try a planned three-condition hiring study with images. The with-data example uses synthetic ratings from three separate projects: between, within and mixed. No model service is called.")),
      conditionalPanel("input.workflow === 'own'",
        p("This app calibrates forecasts you already have. To collect new model forecasts from study materials and images, use the R study script. It runs without opening a browser or a Shiny port."),
        p("For the new study and each earlier project, select all four files from its model forecast inputs folder: conditions.csv, contrasts.csv, direct.csv and either moments.csv or reconstructed.csv."),
        p("For each earlier project also select its observed counts CSV. Do not supply observed ratings for the new study. Files selected here are read by R inside this browser.")),
      h3("Forecast"),
      tableOutput("conditions"),
      tableOutput("contrasts"),
      tableOutput("fit"),
      imageOutput("figure", height = "auto"),
      uiOutput("downloads")
    )
  )
)

stage_browser_inputs <- function(upload, destination) {
  required <- c("conditions.csv", "contrasts.csv", "direct.csv")
  reconstructions <- c("moments.csv", "reconstructed.csv")
  filenames <- upload$name
  if (length(filenames) != 4L || anyDuplicated(filenames) ||
      !all(required %in% filenames) || sum(filenames %in% reconstructions) != 1L) {
    stop("Select conditions.csv, contrasts.csv, direct.csv and exactly one of moments.csv and reconstructed.csv.")
  }
  dir.create(destination, recursive = TRUE)
  if (!all(file.copy(upload$datapath, file.path(destination, filenames)))) {
    stop("Could not read all forecast input files.")
  }
  invisible(destination)
}

run_browser_calibration <- function(calibration, target, earlier, output) {
  calibration <- match.arg(calibration, c("with", "without"))
  target_path <- stage_browser_inputs(target, file.path(output, "target", "inputs"))
  if (calibration == "with" && !length(earlier)) stop("Select at least one earlier project.")
  history <- if (calibration == "with") unlist(lapply(seq_along(earlier), function(i) {
    entry <- earlier[[i]]
    if (is.null(entry$counts) || nrow(entry$counts) != 1L) {
      stop("Select one observed counts file for earlier project ", i, ".")
    }
    dir <- stage_browser_inputs(entry$forecasts, file.path(output, "history", paste0("project_", i)))
    c(dir, entry$counts$datapath)
  }), use.names = FALSE)
  do.call(run_forecast, as.list(c(calibration, target_path, file.path(output, "forecast"), history)))
  invisible(output)
}

server <- function(input, output, session) {
  run <- reactiveVal(NULL)
  status <- reactiveVal("Ready.")
  output$status <- renderText(status())
  project_count <- reactive({
    n <- input$projects
    validate(need(length(n) == 1L && is.finite(n) && n >= 1 && n <= 20 && n == floor(n),
                  "Enter 1 to 20 earlier projects."))
    as.integer(n)
  })
  output$history_inputs <- renderUI({
    lapply(seq_len(project_count()), function(i) {
      tagList(tags$strong(paste("Earlier project", i)),
              fileInput(paste0("source", i), "Model forecast input files", multiple = TRUE, accept = ".csv"),
              fileInput(paste0("counts", i), "Observed counts CSV", accept = ".csv"))
    })
  })
  observeEvent(input$run, {
    run(NULL)
    status("Running calibration...")
    tryCatch({
      path <- withProgress(message = "Running calibration", value = .5, {
        out <- tempfile("forecast-")
        if (input$workflow == "practice") {
          run_practice(input$calibration, output = out)
        } else {
          earlier <- if (input$calibration == "with") lapply(seq_len(project_count()), function(i) {
            list(forecasts = input[[paste0("source", i)]], counts = input[[paste0("counts", i)]])
          })
          run_browser_calibration(input$calibration, input$target, earlier, output = out)
        }
      })
      run(path)
      status(if (input$workflow == "practice") "Synthetic example complete." else "Calibration complete.")
    }, error = function(e) status(conditionMessage(e)))
  })
  table <- function(name) {
    req(run())
    path <- file.path(run(), "forecast", paste0(name, ".csv"))
    if (file.exists(path)) read.csv(path)
  }
  output$conditions <- renderTable(table("conditions"), digits = 2)
  output$contrasts <- renderTable(table("contrasts"), digits = 2)
  output$fit <- renderTable({
    fitted <- table("corrections")
    if (is.null(fitted)) table("selection") else fitted
  }, digits = 3)
  output$figure <- renderImage({
    req(run())
    list(src = file.path(run(), "forecast", "forecast.png"), width = "100%",
         alt = "Forecast distributions and contrasts")
  }, deleteFile = FALSE)
  output$downloads <- renderUI({
    req(run())
    tagList(downloadButton("png", "Save figure"), downloadButton("csv", "Save probabilities"),
            downloadButton("contrast_csv", "Save contrasts"))
  })
  add_download <- function(id, name) {
    output[[id]] <- downloadHandler(function() name, function(path) {
      req(run())
      if (!file.copy(file.path(run(), "forecast", name), path, overwrite = TRUE)) {
        stop("Could not prepare the download.")
      }
    })
  }
  add_download("png", "forecast.png")
  add_download("csv", "probabilities.csv")
  add_download("contrast_csv", "contrasts.csv")
}

shinyApp(ui, server)
