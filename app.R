library(shiny)
source("src/R/practice.R")
source("src/R/app_import.R")

ui <- fluidPage(
  titlePanel("Calibrated forecasting"),
  tags$style("body {max-width: 1080px; margin: 24px auto; font-size: 16px;} .well {background: #f7f7f7;} h2,h3 {font-family: Georgia,serif;}"),
  sidebarLayout(
    sidebarPanel(
      selectInput("workflow", "Study", c("Try the synthetic example" = "practice",
                                        "Forecast my study" = "own")),
      selectInput("calibration", "Calibration", c("Without historical human data" = "without",
                                                  "With historical human data" = "with")),
      conditionalPanel("input.workflow === 'own'",
        selectInput("provider", "Model family", c("Open models (Ollama)" = "ollama",
                                                "Proprietary models (OpenAI)" = "openai")),
        helpText("Start Ollama first, or set your OpenAI key in R before opening the app."),
        textInput("project_id", "Project ID", placeholder = "e.g. hiring_study"),
        textInput("population", "Target population"),
        textInput("question", "Rating question"),
        textInput("scale", "Allowed ratings (e.g. 1:5 or 0, 25, 50, 75, 100)", "1:5"),
        textInput("anchors", "Scale labels"),
        numericInput("repeats", "Participant repetitions per target", 20, min = 1, max = 10000),
        conditionalPanel("input.calibration === 'with'",
          numericInput("history_n", "Number of earlier projects", 1, min = 1, max = 20),
          uiOutput("history_projects"),
          helpText("Use a saved forecast run from the same model family for each earlier project. To create one in this app, forecast the earlier study separately and save its run folder.")),
        actionButton("preview", "Check inputs and request count")
      ),
      actionButton("run", "Run forecast"),
      tags$p(textOutput("status"))
    ),
    mainPanel(
      conditionalPanel("input.workflow === 'practice'",
        tags$p("Try a three-condition study with images. With historical data, the example fits on synthetic responses from three earlier projects: between, within and mixed. No provider or API key is used.")),
      conditionalPanel("input.workflow === 'own'",
        h3("Materials"),
        helpText("Enter one row per target. For scheduled orders, use the study script. The results use the same calibration code."),
        numericInput("n", "Number of targets", 3, min = 2, max = 30),
        uiOutput("materials"),
        selectInput("reference", "Reference target", choices = NULL),
        checkboxInput("joint", "Also compare the average of the other targets with the reference")),
      h3("Forecast"),
      tableOutput("conditions"), tableOutput("contrasts"), tableOutput("fit"),
      imageOutput("figure", height = "auto"),
      uiOutput("downloads"),
      uiOutput("evaluation"),
      textOutput("evaluation_status"),
      tableOutput("scores")
    )
  )
)

app_scale <- function(value) {
  value <- trimws(value)
  if (grepl("^-?[0-9]+ *: *-?[0-9]+$", value)) {
    ends <- as.numeric(strsplit(value, ":", fixed = TRUE)[[1]])
    if (diff(ends) < 1 || diff(ends) > 254) stop("Enter 2 to 255 ascending ratings.")
    return(seq(ends[1], ends[2]))
  }
  x <- suppressWarnings(as.numeric(strsplit(value, ",", fixed = TRUE)[[1]]))
  if (length(x) < 2 || length(x) > 255 || any(!is.finite(x)) || any(diff(x) <= 0)) {
    stop("Enter 2 to 255 distinct ratings in ascending order.")
  }
  x
}

server <- function(input, output, session) {
  status <- reactiveVal("Ready.")
  result <- reactiveVal(NULL)
  approved <- reactiveVal(NULL)
  template <- reactiveVal(NULL)
  completed <- reactiveVal(NULL)
  scores <- reactiveVal(NULL)
  evaluation_status <- reactiveVal("")
  evaluation_import <- survey_import_server("target_survey")
  imports <- lapply(seq_len(20), function(i) survey_import_server(paste0("prior", i)))
  output$history_projects <- renderUI({
    n <- input$history_n
    req(length(n) == 1L, is.finite(n), n >= 1, n <= 20, n == floor(n))
    lapply(seq_len(n), function(i) {
      tags$details(open = NA,
        tags$summary(paste("Earlier project", i)),
        textInput(paste0("prior_id", i), "Project ID", paste0("earlier_", i)),
        textInput(paste0("prior_run", i), "Saved forecast run folder",
                  placeholder = "work/forecast-example"),
        survey_import_ui(paste0("prior", i)))
    })
  })
  output$evaluation <- renderUI({
    req(completed(), !completed()$synthetic)
    tagList(h3("Evaluate after collecting responses"),
            helpText("These responses are compared with the saved forecast. They do not change the calibration."),
            survey_import_ui("target_survey"),
            actionButton("evaluate", "Compare observed and forecast responses"))
  })
  output$evaluation_status <- renderText(evaluation_status())
  output$scores <- renderTable(scores(), digits = 3)
  output$status <- renderText(status())
  count <- reactive({
    req(input$n, input$n >= 2, input$n <= 30, input$n == floor(input$n))
    as.integer(input$n)
  })
  output$materials <- renderUI({
    lapply(seq_len(count()), function(i) {
      fluidRow(column(3, textInput(paste0("id", i), "Target ID", paste0("target_", i))),
               column(5, textAreaInput(paste0("text", i), "Text", rows = 2)),
               column(4, fileInput(paste0("image", i), "Image (optional)",
                                   accept = c("image/png", "image/jpeg"))))
    })
  })
  ids <- reactive(vapply(seq_len(count()), function(i) {
    value <- input[[paste0("id", i)]]
    if (is.null(value)) paste0("target_", i) else trimws(value)
  }, ""))
  observe({
    options <- ids()
    selected <- isolate(input$reference)
    updateSelectInput(session, "reference", choices = options,
                      selected = if (length(selected) && selected %in% options) selected else options[1])
  })
  run_arguments <- function() {
    names <- ids()
    design_ids(names, "target IDs")
    project_id <- trimws(input$project_id)
    design_ids(project_id, "new project ID")
    study <- list(project_id = project_id, population = input$population, question = input$question,
                  anchors = input$anchors, ratings = app_scale(input$scale))
    study$conditions <- setNames(lapply(seq_along(names), function(i) {
      photo <- input[[paste0("image", i)]]
      path <- if (!is.null(photo)) {
        ext <- tolower(tools::file_ext(photo$name))
        if (!ext %in% c("png", "jpg", "jpeg")) stop("Use a PNG or JPEG.")
        target <- paste0(photo$datapath, ".", ext)
        if (!file.exists(target) && !file.copy(photo$datapath, target)) stop("Could not read image.")
        target
      }
      stimulus(input[[paste0("text", i)]], image = path)
    }), names)
    study$contrasts <- compare_to_reference(names, input$reference)
    if (isTRUE(input$joint) && length(names) > 2L) {
      study$contrasts <- rbind(study$contrasts, compare_mean_sets("average_minus_reference",
        setdiff(names, input$reference), input$reference))
    }
    history <- NULL
    if (input$calibration == "with") {
      n <- input$history_n
      if (length(n) != 1L || !is.finite(n) || n < 1 || n > 20 || n != floor(n)) {
        stop("Choose 1 to 20 earlier projects.")
      }
      ids <- vapply(seq_len(n), function(i) trimws(input[[paste0("prior_id", i)]]), "")
      design_ids(ids, "earlier project IDs")
      history <- setNames(lapply(seq_len(n), function(i) {
        run <- trimws(input[[paste0("prior_run", i)]])
        if (!dir.exists(file.path(run, "target", "inputs")) || !nzchar(run)) {
          stop("Enter the saved forecast run folder for ", ids[i], ".")
        }
        if (file.exists(file.path(run, ".synthetic-example"))) {
          stop("Use a real forecast run for ", ids[i], ", rather than a synthetic example.")
        }
        list(run = run, survey = imports[[i]]())
      }), ids)
    }
    list(study = study, provider = input$provider, calibration = input$calibration,
         participant_repeats = input$repeats, history = history)
  }
  prepare <- function(args, folder) {
    if (is.null(args$history)) return(args)
    dir.create(folder, recursive = TRUE, showWarnings = FALSE)
    args$history <- setNames(lapply(names(args$history), function(id) {
      entry <- args$history[[id]]
      counts <- file.path(folder, paste0(id, ".csv"))
      survey_counts(entry$survey, entry$run, counts)
      history_project(run = entry$run, counts = counts)
    }), names(args$history))
    args
  }
  observeEvent(input$preview, {
    approved(NULL)
    tryCatch({
      args <- run_arguments()
      stage <- tempfile("check-counts-")
      on.exit(unlink(stage, recursive = TRUE))
      n <- do.call(run_study, prepare(args, stage))
      approved(args)
      status(paste(n, "model requests planned. Click Run forecast to send them."))
    }, error = function(e) status(conditionMessage(e)))
  })
  observeEvent(input$run, {
    tryCatch({
      result(NULL)
      template(NULL)
      completed(NULL)
      scores(NULL)
      evaluation_status("")
      run <- withProgress(message = "Running forecast", value = 0.5, {
        if (input$workflow == "practice") {
          run_practice(input$calibration)
        } else {
          args <- run_arguments()
          if (is.null(approved()) || !identical(args, approved())) stop("Check the current inputs first.")
          dir.create("work", showWarnings = FALSE)
          out <- tempfile("forecast-", tmpdir = "work")
          stage <- tempfile("history-counts-")
          on.exit(unlink(stage, recursive = TRUE))
          do.call(run_study, c(prepare(args, stage), list(output = out, execute = TRUE)))
          out
        }
      })
      result(forecast_results(run, show_plot = FALSE))
      if (input$workflow == "practice") template(file.path(dirname(run), "edit_my_study.R"))
      completed(list(path = run, synthetic = input$workflow == "practice"))
      status(paste("Saved in", run))
    }, error = function(e) status(conditionMessage(e)))
  })
  observeEvent(input$evaluate, {
    scores(NULL)
    tryCatch({
      finished <- completed()
      if (is.null(finished) || finished$synthetic) stop("Complete a forecast for your study first.")
      directory <- tempfile("evaluation-", tmpdir = finished$path)
      dir.create(directory)
      counts <- file.path(directory, "observed_counts.csv")
      survey_counts(evaluation_import(), finished$path, counts)
      results <- evaluate_forecast(finished$path, counts, output = file.path(directory, "scores"))
      scores(read.csv(file.path(results, "summary.csv")))
      evaluation_status(paste("Evaluation saved in", results))
    }, error = function(e) evaluation_status(conditionMessage(e)))
  })
  output$conditions <- renderTable({ req(result()); result()$conditions }, digits = 2)
  output$contrasts <- renderTable({ req(result()); result()$contrasts }, digits = 2)
  output$fit <- renderTable({
    req(result())
    if (!is.null(result()$corrections)) result()$corrections else result()$selection
  }, digits = 3)
  output$figure <- renderImage({
    req(result())
    list(src = normalizePath(result()$figure), width = "100%", alt = "Forecast distributions and contrasts")
  }, deleteFile = FALSE)
  output$downloads <- renderUI({
    req(result())
    tagList(downloadButton("png", "Save figure"), downloadButton("csv", "Save probabilities"),
            if (!is.null(template())) downloadButton("template_file", "Save editable R template"))
  })
  output$template_file <- downloadHandler(function() "edit_my_study.R", function(file) {
    req(template())
    file.copy(template(), file, overwrite = TRUE)
  })
  output$png <- downloadHandler(function() "forecast.png", function(file) {
    file.copy(result()$figure, file, overwrite = TRUE)
  })
  output$csv <- downloadHandler(function() "probabilities.csv", function(file) {
    write.csv(result()$probabilities, file, row.names = FALSE)
  })
}

shinyApp(ui, server)
