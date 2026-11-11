library(shiny)
source("src/R/forecast.R")
source("src/R/example.R")

ui <- navbarPage(
  "Calibrated forecasting", id = "page",
  header = tags$head(tags$style(HTML("
    body { font-family: Inter, system-ui, sans-serif; color: #182a35; }
    h2 { margin: 12px 0 16px; }
    h3 { font-size: 20px; margin-top: 22px; }
    .navbar-default { background: #eef5f7; border-color: #dce8ee; }
    .well { background: #f5f8fa; border-color: #dce8ee; box-shadow: none; }
    .btn-primary { background: #145c72; border-color: #145c72; }
    .readable { max-width: 720px; }
    .form-control[readonly] { background: white; }
  "))),
  tabPanel("Run forecast",
    h2("Run a calibrated forecast"),
    sidebarLayout(
      sidebarPanel(
        radioButtons("route", "Calibration method", c("Without human data" = "without",
                     "With historical human data" = "with")),
        radioButtons("source", "Inputs", c("Synthetic example" = "example", "My study" = "own")),
        conditionalPanel("input.source === 'own'",
          fileInput("target_files", "Target study forecast files", multiple = TRUE, accept = ".csv"),
          conditionalPanel("input.route === 'with'",
            fileInput("history_files", "Historical forecast files", multiple = TRUE, accept = ".csv"),
            fileInput("history_counts", "Historical rating counts", accept = ".csv")
          )
        ),
        actionButton("run", "Run forecast", class = "btn-primary")
      ),
      mainPanel(class = "readable",
        h3("Try the example"),
        p("The example forecasts a 1 to 5 clarity rating for brief and detailed instructions. Choose a method and click Run forecast. Every value in the example is synthetic."),
        h3("Apply the method to your study"),
        p("Use Prepare inputs to create prompts and download blank spreadsheet templates. Then upload your completed files here. Select all the files for each set together."),
        p("Use the with-data method when you have observed rating counts and matching model forecasts from other, relevant groups of conditions. Keep the observations for the study being forecast for the later evaluation step.")
      )
    )
  ),
  tabPanel("Prepare inputs",
    h2("Prepare study files"),
    fluidRow(
      column(5,
        h3("Spreadsheet templates"),
        textInput("conditions", "Condition IDs, separated by commas", "brief, detailed"),
        textInput("ratings", "Numeric ratings, separated by commas", "1, 2, 3, 4, 5"),
        selectInput("template_type", "File", c("Conditions" = "conditions", "Contrasts" = "contrasts",
                    "Direct forecasts" = "direct", "Mean and SD forecasts" = "moments",
                    "Observed rating counts" = "counts")),
        textOutput("template_status"),
        downloadButton("template", "Download template"),
        p("Use the same condition IDs and rating values across the files. Templates are blank where you enter forecasts or counts. With two conditions, the contrasts template starts with the second condition minus the first.")
      ),
      column(7,
        h3("Model instructions"),
        selectInput("family", "Model family", c("Open" = "open", "Proprietary" = "proprietary")),
        uiOutput("model_help"),
        textInput("population", "Target population", ""),
        textAreaInput("scenario", "Materials shown in one condition", "", rows = 3),
        textInput("question", "Exact rating question", ""),
        textInput("labels", "Rating values and their labels", "", placeholder = "1 = not at all clear, ..."),
        selectInput("instruction", "Instruction", c("Answer as a participant" = "participant",
                    "Predict a random person's response" = "random",
                    "Predict a population" = "population", "Predict mean and SD" = "moments")),
        radioButtons("interface", "Model interface", c("Generative" = "generative", "Decision" = "decision"), inline = TRUE),
        uiOutput("prompt")
      )
    )
  ),
  tabPanel("Results",
    h2("Forecast results"),
    uiOutput("result_view"),
    uiOutput("evaluation_view")
  )
)

template_data <- function(conditions, ratings, type) {
  ids <- trimws(strsplit(conditions, ",", fixed = TRUE)[[1]])
  x <- suppressWarnings(as.numeric(trimws(strsplit(ratings, ",", fixed = TRUE)[[1]])))
  if (!length(ids) || any(!nzchar(ids)) || anyDuplicated(ids)) {
    stop("Enter at least one condition ID. Each ID must be unique.")
  }
  if (length(x) < 2L || any(!is.finite(x)) || anyDuplicated(x)) {
    stop("Enter at least two distinct numeric ratings.")
  }
  x <- sort(x)
  switch(type,
    conditions = data.frame(condition = ids, weight = rep(1 / length(ids), length(ids))),
    contrasts = if (length(ids) == 2L) {
      data.frame(contrast = "second_minus_first", condition = ids,
                 coefficient = c(-1, 1), weight = 1)
    } else data.frame(contrast = character(), condition = character(),
                      coefficient = numeric(), weight = numeric()),
    direct = {
      d <- expand.grid(rating = x, source = direct_sources, condition = ids,
                       stringsAsFactors = FALSE)
      d$probability <- NA_real_
      d[c("condition", "source", "rating", "probability")]
    },
    moments = data.frame(condition = ids, mean = NA_real_, sd = NA_real_, weight = 1),
    counts = data.frame(condition = rep(ids, each = length(x)), rating = rep(x, length(ids)),
                        count = NA_real_)
  )
}

save_inputs <- function(files, path) {
  if (is.null(files)) stop("Select the required forecast files together.")
  required <- c("conditions.csv", "direct.csv", "contrasts.csv")
  alternatives <- c("moments.csv", "reconstructed.csv")
  names <- files$name
  if (anyDuplicated(names) || !all(required %in% names) ||
      sum(names %in% alternatives) != 1L || any(!names %in% c(required, alternatives))) {
    stop(paste("Select conditions.csv, contrasts.csv, direct.csv and exactly one of",
               "moments.csv and reconstructed.csv. Upload rating counts separately."))
  }
  dir.create(path)
  if (!all(file.copy(files$datapath, file.path(path, names)))) stop("Could not read the selected files.")
}

server <- function(input, output, session) {
  scratch <- tempfile("forecast-ui-")
  dir.create(scratch)
  onSessionEnded(function() unlink(scratch, recursive = TRUE))
  forecast <- reactiveVal(NULL)
  evaluation <- reactiveVal(NULL)

  template <- reactive(template_data(input$conditions, input$ratings, input$template_type))
  output$template_status <- renderText(tryCatch({
    table <- template()
    paste(nrow(table), "rows in the template.")
  }, error = conditionMessage))
  output$template <- downloadHandler(
    filename = function() paste0(input$template_type, ".csv"),
    content = function(file) write.csv(template(), file, row.names = FALSE, na = "")
  )

  output$model_help <- renderUI({
    if (input$family == "open") {
      p("Use a generative model such as Qwen and a decision model such as Clef-Flash.",
        a("Qwen setup", href = "https://huggingface.co/Qwen/Qwen3.5-9B", target = "_blank"), " | ",
        a("Clef-Flash setup", href = "https://developers.cloudflare.com/workers-ai/models/clef-flash/",
          target = "_blank"))
    } else {
      p("Use a generative interface and a decision interface with per-option probabilities.",
        a("Decisions setup", href = "https://developers.openai.com/api/docs/guides/decisions",
          target = "_blank"))
    }
  })

  output$prompt <- renderUI({
    if (input$interface == "decision" && input$instruction == "moments") {
      return(p("Use the generative interface for this instruction."))
    }
    participant <- "Answer the question as one participant from this population."
    random <- "Predict the response of one person selected uniformly at random from this population."
    population <- "Predict the distribution of responses across participants from this population."
    moments <- paste("Predict the population mean and standard deviation on the rating scale.",
                     "Return just two numbers, mean and SD.")
    framing <- switch(input$instruction, participant = participant, random = random,
                      population = population, moments = moments)
    format <- if (input$instruction == "moments") {
      ""
    } else if (input$interface == "decision") {
      "Supply every allowed rating as a separate choice in your decision interface and save its probabilities."
    } else if (input$instruction == "participant") {
      "Return just one rating."
    } else {
      "Return one percentage for each allowed rating in order. The percentages must sum to 100."
    }
    if (input$interface == "decision") {
      # The sentence about the interface is an instruction to the researcher.
      hint <- p(format)
      format <- ""
    } else {
      hint <- NULL
    }
    value <- paste(
      paste("Target population:", if (nzchar(input$population)) input$population else "<target population>"),
      paste("Materials:", if (nzchar(input$scenario)) input$scenario else "<condition materials>"),
      paste("Rating question:", if (nzchar(input$question)) input$question else "<exact rating question>"),
      paste("Allowed responses:", if (nzchar(input$labels)) input$labels else "<rating values and labels>"),
      framing, format, sep = "\n\n")
    tagList(hint, tags$label("Copy this instruction to your model", `for` = "copy_prompt"),
            tags$textarea(id = "copy_prompt", class = "form-control", rows = 9, readonly = "readonly", value))
  })

  observeEvent(input$run, {
    run_dir <- tempfile("run-", tmpdir = scratch)
    dir.create(run_dir)
    tryCatch({
      if (input$source == "example") {
        example <- file.path(run_dir, "example")
        make_example(example)
        target <- file.path(example, "target")
        history <- file.path(example, "history")
        counts <- file.path(example, "history_counts.csv")
        target_counts <- file.path(example, "target_counts.csv")
      } else {
        target <- file.path(run_dir, "target")
        save_inputs(input$target_files, target)
        history <- file.path(run_dir, "history")
        counts <- NULL
        target_counts <- NULL
        if (input$route == "with") {
          save_inputs(input$history_files, history)
          if (is.null(input$history_counts)) stop("Select the historical rating counts.")
          counts <- input$history_counts$datapath
        }
      }
      results <- file.path(run_dir, "forecast")
      if (input$route == "with") {
        run_forecast("with", target, results, history, counts)
      } else {
        run_forecast("without", target, results)
      }
      previous <- forecast()
      if (!is.null(previous)) unlink(previous$directory, recursive = TRUE)
      forecast(list(directory = run_dir, target = target, path = results,
                    counts = target_counts, example = input$source == "example"))
      evaluation(NULL)
      updateTabsetPanel(session, "page", selected = "Results")
    }, error = function(error) {
      unlink(run_dir, recursive = TRUE)
      showNotification(conditionMessage(error), type = "error", duration = 12)
    })
  })

  output$result_view <- renderUI({
    current <- forecast()
    if (is.null(current)) return(p("Run a forecast to see its results here."))
    tagList(
      if (current$example) p(strong("Synthetic example."), "These results use made-up model forecasts."),
      h3("Predicted response distribution"),
      uiOutput("condition_picker"), plotOutput("probability_plot", height = "250px"),
      h3("Predicted means and standard deviations"), tableOutput("condition_table"),
      h3("Predicted contrasts"), tableOutput("contrast_table"),
      uiOutput("download_options"),
      h3("Evaluate against target observations"),
      if (!current$example) fileInput("target_counts", "Target rating counts", accept = ".csv"),
      actionButton("evaluate", "Evaluate forecast"),
      p("This compares an already saved forecast with the observed ratings.")
    )
  })

  probability_table <- reactive({
    read.csv(file.path(req(forecast())$path, "probabilities.csv"),
             colClasses = c("character", "numeric", "numeric"))
  })
  output$condition_picker <- renderUI({
    selectInput("show_condition", "Condition to display", unique(probability_table()$condition))
  })
  output$probability_plot <- renderPlot({
    probabilities <- probability_table()
    rows <- probabilities[probabilities$condition == req(input$show_condition), ]
    req(nrow(rows) > 0)
    par(mar = c(4, 4, 1, 1), las = 1)
    barplot(100 * rows$probability, names.arg = rows$rating, ylim = c(0, 100),
            col = "#145c72", border = NA, xlab = "Rating", ylab = "Predicted responses (%)")
  }, res = 96)

  output$condition_table <- renderTable({
    read.csv(file.path(req(forecast())$path, "conditions.csv"))
  }, digits = 3)
  output$contrast_table <- renderTable({
    read.csv(file.path(req(forecast())$path, "contrasts.csv"))
  }, digits = 3)

  result_files <- reactive({
    current <- req(forecast())
    file <- list.files(current$path, pattern = "[.]csv$", full.names = TRUE)
    scored <- evaluation()
    if (!is.null(scored)) file <- c(file, list.files(scored, pattern = "[.]csv$", full.names = TRUE))
    setNames(file, basename(file))
  })
  output$download_options <- renderUI({
    tagList(selectInput("result_file", "Results file", names(result_files()), selected = "probabilities.csv"),
            downloadButton("download_results", "Download selected file"))
  })
  output$download_results <- downloadHandler(
    filename = function() req(input$result_file),
    content = function(file) {
      if (!file.copy(result_files()[[req(input$result_file)]], file, overwrite = TRUE)) {
        stop("Could not download the selected result.")
      }
    }
  )

  observeEvent(input$evaluate, {
    current <- req(forecast())
    tryCatch({
      counts <- current$counts
      if (!current$example) {
        if (is.null(input$target_counts)) stop("Select the target rating counts.")
        counts <- input$target_counts$datapath
      }
      scores <- tempfile("scores-", tmpdir = current$directory)
      run_forecast("evaluate", current$target, scores, file.path(current$path, "probabilities.csv"), counts)
      if (!is.null(evaluation())) unlink(evaluation(), recursive = TRUE)
      evaluation(scores)
    }, error = function(error) showNotification(conditionMessage(error), type = "error", duration = 12))
  })
  output$evaluation_view <- renderUI({
    if (is.null(evaluation())) return(NULL)
    tagList(h3("Calibration and reference errors"), tableOutput("score_table"),
            p("Errors are percentages of the rating-scale span. Lower values indicate closer forecasts."))
  })
  output$score_table <- renderTable({
    scores <- read.csv(file.path(req(evaluation()), "summary.csv"))
    names(scores) <- c("Method", "Distribution error", "Contrast error")
    scores
  }, digits = 2)
}

shinyApp(ui, server)
