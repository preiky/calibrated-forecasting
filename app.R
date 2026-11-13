library(shiny)
source("src/R/practice.R")
source("src/R/app_import.R")
source("src/R/app_design.R")
source("src/R/app_review.R")
source("src/R/factorial_example.R")

manual_practice <- isTRUE(getOption("forecast.manual_practice"))
app_work <- if (manual_practice) "work/manual-practice" else "work"

ui <- fluidPage(
  titlePanel("Calibrated forecasting"),
  tags$style("body {max-width: 1080px; margin: 24px auto; font-size: 16px;} .well {background: #f7f7f7;} h2,h3 {font-family: Georgia,serif;}"),
  if (manual_practice) tags$p(strong("Offline practice: "), "Use synthetic files only. No external model requests will be made."),
  sidebarLayout(
    sidebarPanel(
      selectInput("workflow", "Study", if (manual_practice) c("Forecast my study" = "own") else c("Try the synthetic example" = "practice",
                                        "Try the 2 x 3 x 4 synthetic walkthrough" = "factorial",
                                        "Forecast my study" = "own")),
      selectInput("calibration", "Calibration", c("Without historical human data" = "without",
                                                  "With historical human data" = "with")),
      conditionalPanel("input.workflow === 'own'",
        selectInput("provider", "Model family", if (manual_practice) c("Simulated open models" = "ollama") else c("Open models (Ollama)" = "ollama",
                                                "Proprietary models (OpenAI)" = "openai")),
        if (!manual_practice) helpText("Start Ollama first, or set your OpenAI key in R before opening the app."),
        textInput("project_id", "Project ID", placeholder = "e.g. hiring_study"),
        numericInput("repeats", "Participant repetitions per target", 20, min = 1, max = 10000),
        actionButton("preview", "Check inputs and request count"),
        tags$details(tags$summary("Open a saved forecast"),
          textInput("saved_forecast", "Saved run folder", placeholder = "work/forecast-..."),
          actionButton("open_saved", "Open forecast"),
          actionButton("resume_saved", "Resume interrupted run")),
        uiOutput("retry_response")
      ),
      conditionalPanel("input.workflow === 'factorial'",
        helpText("This example runs offline. No model provider or API key is used."),
        actionButton("preview_factorial", "Review the synthetic study")),
      actionButton("run", "Run forecast"),
      tags$p(textOutput("status"))
    ),
    mainPanel(
      conditionalPanel("input.workflow === 'practice'",
        tags$p("Try a three-condition study with images. With historical data, the example fits on synthetic responses from three earlier projects: between, within and mixed. No provider or API key is used.")),
      conditionalPanel("input.workflow === 'factorial'",
        h3("A planned study of municipal proposals"),
        tags$p("Adults aged 18 to 85 living in Sweden would be assigned to one of six groups: two message frames crossed with three sources."),
        tags$p("Each person would rate four proposals, shown one at a time in one of four equally likely orders."),
        tags$dl(tags$dt("Message frame"), tags$dd("Plain or benefits-focused"),
                tags$dt("Source"), tags$dd("Council, independent experts or residents' association"),
                tags$dt("Proposal"), tags$dd("Park, bus routes, cycle paths or street trees")),
        tags$p("Outcome: average support, reverse-scored worry and acceptability (1 to 5 per question). At least two answers are required."),
        tableOutput("factorial_orders"),
        conditionalPanel("input.calibration === 'with'",
          tags$p("The calibration uses synthetic responses from three separate earlier projects."))),
      conditionalPanel("input.workflow === 'own'",
        h3("New study"),
        study_builder_ui("new"),
        conditionalPanel("input.calibration === 'with'",
          h3("Earlier projects"),
          numericInput("history_n", "Number of earlier projects", 1, min = 1, max = 20),
          helpText("Define each earlier study independently or reuse a saved run. Historical responses are never sent to the model provider."),
          uiOutput("history_projects"))),
      uiOutput("review"),
      h3("Forecast"),
      tableOutput("contrasts"), tableOutput("fit"), tableOutput("conditions"),
      uiOutput("downloads"),
      uiOutput("evaluation"),
      conditionalPanel("input.workflow === 'factorial'", uiOutput("factorial_evaluation")),
      textOutput("evaluation_status"),
      tableOutput("scores"),
      imageOutput("figure", height = "auto")
    )
  )
)

server <- function(input, output, session) {
  status <- reactiveVal("Ready.")
  result <- reactiveVal(NULL)
  approved <- reactiveVal(NULL)
  prepared <- reactiveVal(NULL)
  recovery <- reactiveVal(NULL)
  invalid_response <- reactiveVal(NULL)
  output$retry_response <- renderUI({
    req(invalid_response())
    tagList(helpText("The provider returned an unusable response. Save it for inspection and retry that request."),
            actionButton("archive_response", "Archive response and allow retry"))
  })
  preview_directory <- tempfile("forecast-session-")
  session$onSessionEnded(function() unlink(preview_directory, recursive = TRUE))
  template <- reactiveVal(NULL)
  completed <- reactiveVal(NULL)
  factorial_plan <- reactiveVal(NULL)
  output$factorial_orders <- renderTable(factorial_orders())
  previous_workflow <- reactiveVal(NULL)
  observeEvent(list(input$workflow, input$calibration), {
    if (identical(input$workflow, "factorial") || identical(previous_workflow(), "factorial")) {
      factorial_plan(NULL)
      completed(NULL)
      result(NULL)
      template(NULL)
      scores(NULL)
      evaluation_status("")
      status("Ready.")
    }
    previous_workflow(input$workflow)
  }, ignoreInit = TRUE)
  scores <- reactiveVal(NULL)
  evaluation_status <- reactiveVal("")
  evaluation_import <- survey_import_server("target_survey")
  imports <- lapply(seq_len(20), function(i) survey_import_server(paste0("prior", i)))
  builder <- study_builder_server("new", reactive(app_text(input$project_id)))
  prior_builders <- lapply(seq_len(20), function(i) {
    study_builder_server(paste0("prior_design", i),
                         reactive(app_text(input[[paste0("prior_id", i)]])))
  })
  part_imports <- lapply(seq_len(20), function(i) {
    lapply(seq_len(8), function(j) survey_import_server(paste0("part_", i, "_", j)))
  })
  output$history_projects <- renderUI({
    n <- input$history_n
    req(length(n) == 1L, is.finite(n), n >= 1, n <= 20, n == floor(n))
    lapply(seq_len(n), function(i) {
      tags$details(open = NA,
        tags$summary(paste("Earlier project", i)),
        textInput(paste0("prior_id", i), "Project ID", paste0("earlier_", i)),
        selectInput(paste0("prior_mode", i), "Model forecasts",
                    c("Reuse a saved run" = "saved", "Collect forecasts for this earlier study" = "collect",
                      "Combine saved parts into one project" = "combine")),
        conditionalPanel(sprintf("input.prior_mode%d === 'saved'", i),
          textInput(paste0("prior_run", i), "Saved forecast run folder",
                    placeholder = "work/forecast-example")),
        conditionalPanel(sprintf("input.prior_mode%d === 'collect'", i),
          study_builder_ui(paste0("prior_design", i), prefix = "prior")),
        conditionalPanel(sprintf("input.prior_mode%d !== 'combine'", i),
          survey_import_ui(paste0("prior", i), describe_design = TRUE)),
        conditionalPanel(sprintf("input.prior_mode%d === 'combine'", i),
          numericInput(paste0("part_n", i), "Number of saved parts", 2, min = 2, max = 8),
          uiOutput(paste0("part_fields", i))))
    })
  })
  for (index in seq_len(20)) local({
    i <- index
    output[[paste0("part_fields", i)]] <- renderUI({
      req(identical(input[[paste0("prior_mode", i)]], "combine"))
      n <- app_size(input[[paste0("part_n", i)]], 8L, "saved parts", 2L)
      lapply(seq_len(n), function(j) {
        id <- paste0("part_", i, "_", j)
        tagList(h5(paste("Part", j)), textInput(paste0(id, "_run"), "Saved forecast run folder"),
                numericInput(paste0(id, "_weight"), "Relative weight of this part", 1, min = .0001),
                survey_import_ui(id, describe_design = TRUE))
      })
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
  practice_path <- function(path) {
    root <- normalizePath(app_work, winslash = "/", mustWork = FALSE)
    full <- normalizePath(path, winslash = "/", mustWork = FALSE)
    startsWith(full, paste0(root, "/"))
  }
  check_run_mode <- function(path) {
    marked <- file.exists(file.path(path, ".manual-practice")) ||
      file.exists(file.path(paste0(path, "-inputs"), ".manual-practice"))
    if (marked != manual_practice || (manual_practice && !practice_path(path))) {
      stop("Open this run in the same practice or live app in which it was created.")
    }
  }
  run_arguments <- function() {
    study <- builder()
    design_ids(study$project_id, "new project ID")
    history <- NULL
    if (input$calibration == "with") {
      n <- input$history_n
      if (length(n) != 1L || !is.finite(n) || n < 1 || n > 20 || n != floor(n)) {
        stop("Choose 1 to 20 earlier projects.")
      }
      ids <- vapply(seq_len(n), function(i) trimws(input[[paste0("prior_id", i)]]), "")
      design_ids(ids, "earlier project IDs")
      saved_run <- function(path, label) {
        run <- app_text(path)
        if (!nzchar(run) || !dir.exists(file.path(run, "target", "inputs"))) {
          stop("Enter the saved forecast run folder for ", label, ".")
        }
        if (file.exists(file.path(run, ".synthetic-example"))) {
          stop("Use a real forecast run for ", label, ", rather than a synthetic example.")
        }
        check_run_mode(run)
        plan_file <- file.path(run, "study_plan.rds")
        if (file.exists(plan_file)) {
          plan <- readRDS(plan_file)
          if (identical(plan$target$study$project_id, study$project_id)) {
            stop("The new study cannot also be used as an earlier project.")
          }
          if (!identical(plan$provider, input$provider)) {
            stop("Choose a saved run from the same model family for ", label, ".")
          }
          models <- default_forecast_models(input$provider)
          if (!is.null(plan$models) && !identical(plan$models, models)) {
            stop("Saved model IDs differ for ", label, ". Use matching models for the new and earlier study.")
          }
        }
        normalizePath(run, winslash = "/")
      }
      history <- setNames(lapply(seq_len(n), function(i) {
        if (identical(input[[paste0("prior_mode", i)]], "combine")) {
          parts_n <- app_size(input[[paste0("part_n", i)]], 8L, "saved parts", 2L)
          parts <- lapply(seq_len(parts_n), function(j) {
            id <- paste0("part_", i, "_", j)
            list(run = saved_run(input[[paste0(id, "_run")]], paste(ids[i], "part", j)),
                 survey = part_imports[[i]][[j]](), weight = input[[paste0(id, "_weight")]])
          })
          return(list(parts = parts))
        }
        survey <- imports[[i]]()
        if (identical(input[[paste0("prior_mode", i)]], "collect")) {
          return(list(study = prior_builders[[i]](), survey = survey))
        }
        run <- saved_run(input[[paste0("prior_run", i)]], ids[i])
        list(run = run, survey = survey)
      }), ids)
      saved <- unlist(lapply(history, function(x) {
        if (is.null(x$parts)) x$run else vapply(x$parts, function(y) y$run, "")
      }), use.names = FALSE)
      if (anyDuplicated(saved)) stop("Use each saved run only once in the calibration.")
    }
    list(study = study, provider = input$provider, calibration = input$calibration,
         participant_repeats = input$repeats, history = history)
  }
  prepare <- function(args, folder) {
    if (is.null(args$history)) return(args)
    dir.create(folder, recursive = TRUE, showWarnings = FALSE)
    args$history <- setNames(lapply(names(args$history), function(id) {
      entry <- args$history[[id]]
      if (!is.null(entry$parts)) {
        paths <- lapply(seq_along(entry$parts), function(i) {
          part <- entry$parts[[i]]
          survey_counts(part$survey, part$run, file.path(folder, paste0(id, "_part_", i, ".csv")))
        })
        combined <- combine_history_runs(vapply(entry$parts, function(x) x$run, ""),
                                    vapply(paths, as.character, ""),
                                    file.path(folder, id),
                                    vapply(entry$parts, function(x) x$weight, 0.0))
        combined$excluded <- unlist(lapply(paths, attr, which = "excluded"))
        return(combined)
      }
      counts <- file.path(folder, paste0(id, ".csv"))
      imported <- survey_counts(entry$survey, entry$run, counts, study = entry$study)
      project <- history_project(run = entry$run, study = entry$study, counts = counts)
      project$excluded <- attr(imported, "excluded")
      project
    }), names(args$history))
    args
  }
  show_run <- function(run, synthetic = FALSE, factorial = FALSE) {
    values <- forecast_results(run, show_plot = FALSE)
    template(if (synthetic && !factorial) file.path(dirname(run), "edit_my_study.R") else NULL)
    scores(NULL)
    evaluation_status("")
    result(values)
    completed(list(path = run, synthetic = synthetic, factorial = factorial))
    status(paste(if (factorial) "Synthetic forecast saved in" else "Saved in", run))
  }
  observeEvent(input$preview_factorial, {
    tryCatch({
      folder <- tempfile("factorial-", tmpdir = "work")
      dir.create(folder, recursive = TRUE)
      args <- factorial_example_args(input$calibration, file.path(folder, "history"))
      n <- do.call(run_study, args)
      factorial_plan(list(args = args, n = n, output = file.path(folder, "run")))
      status(paste(n, "synthetic requests planned across the presentations. No external calls."))
    }, error = function(e) status(conditionMessage(e)))
  })
  active_review <- reactive({
    if (identical(input$workflow, "factorial")) {
      plan <- factorial_plan()
      req(plan, identical(plan$args$calibration, input$calibration))
      return(plan$args)
    }
    req(identical(input$workflow, "own"), prepared())
    prepared()$args
  })
  output$review <- renderUI({
    args <- active_review()
    entries <- review_presentations(args)
    choices <- vapply(entries, function(entry) {
      paste(entry$project, entry$id, entry$order, sep = " / ")
    }, "")
    tagList(h3(if (input$workflow == "factorial") "Review the synthetic study" else "Review before sending"),
            if (length(args$history)) tagList(
              h4("Imported historical ratings"),
              helpText("Check usable ratings and excluded rows per target. NA means exclusions are unknown (for example, for pre-tabulated counts)."),
              tableOutput("history_review")),
            selectInput("review_entry", "Study, target and presentation",
                        setNames(seq_along(choices), choices)),
            selectInput("review_kind", "Model instruction", setNames(seq_len(7), c("Decision as participant", "Generative as participant",
              "Decision for a random participant", "Generative for a random participant",
              "Decision for the population", "Generative for the population", "Population mean and SD"))),
            uiOutput("request_review"))
  })
  output$history_review <- renderTable({
    review_history(active_review()$history)
  })
  output$request_review <- renderUI({
    req(input$review_entry, input$review_kind)
    args <- active_review()
    entry <- review_presentations(args)[[as.integer(input$review_entry)]]
    parts <- review_request(entry, args$provider, as.integer(input$review_kind))
    tagList(
      if (identical(args$provider, "ollama") && !is.null(entry$materials$image)) {
        helpText("Ollama receives the image as a separate attachment. The text can mark its intended position.")
      },
      lapply(parts, function(part) {
        if (identical(part$type, "input_image")) {
          tags$img(src = part$image_url, alt = "Attached stimulus", style = "max-width:100%; max-height:400px;")
        } else tags$pre(style = "white-space:pre-wrap;", part$text)
      }))
  })
  execute_checked <- function(current) {
    run <- current$output
    check_run_mode(run)
    if (file.exists(file.path(run, "forecast", "probabilities.csv"))) return(run)
    settings <- paste0(run, "-inputs")
    args <- readRDS(file.path(settings, "settings.rds"))
    recovery(list(args = args, output = run))
    invalid_response(NULL)
    tryCatch(
      if (manual_practice) {
        do.call(run_study, c(args, list(output = run, execute = TRUE, transport = practice_transport)))
        writeLines("Offline practice", file.path(run, ".manual-practice"))
      } else do.call(run_study, c(args, list(output = run, execute = TRUE))),
      invalid_forecast_response = function(e) {
        invalid_response(e$response_file)
        stop(conditionMessage(e), " Use Archive response and allow retry, then run the forecast again. Saved run: ",
             run, call. = FALSE)
      },
      error = function(e) {
        stop(conditionMessage(e), " Saved run: ", run,
             ". Run forecast again or use Resume interrupted run after reopening RStudio.", call. = FALSE)
      })
    run
  }
  observeEvent(input$archive_response, {
    tryCatch({
      current <- recovery()
      req(current, invalid_response())
      archive_invalid_response(invalid_response(), current$output)
      invalid_response(NULL)
      status("The unusable response was archived. Use Run forecast or Resume interrupted run to request its replacement.")
    }, error = function(e) status(conditionMessage(e)))
  })
  observeEvent(input$resume_saved, {
    tryCatch({
      path <- app_text(input$saved_forecast)
      settings <- file.path(paste0(path, "-inputs"), "settings.rds")
      if (!nzchar(path) || !file.exists(settings)) {
        stop("Enter the run folder shown when the forecast stopped.")
      }
      show_run(withProgress(message = "Resuming forecast", value = 0.5,
                            execute_checked(list(output = path))))
    }, error = function(e) status(conditionMessage(e)))
  })
  observeEvent(input$preview, {
    tryCatch({
      args <- run_arguments()
      # Keep paths stable across attempts so the engine can reuse its saved responses.
      if (identical(args, approved()) && !is.null(prepared())) {
        status(paste(prepared()$n, "requests in this plan. Run forecast continues from saved responses."))
      } else {
        approved(NULL)
        prepared(NULL)
        dir.create(preview_directory, showWarnings = FALSE)
        stage <- tempfile("counts-", tmpdir = preview_directory)
        ready <- prepare(args, stage)
        n <- do.call(run_study, ready)
        dir.create(app_work, recursive = TRUE, showWarnings = FALSE)
        run <- tempfile("forecast-", tmpdir = app_work)
        snapshot <- save_app_run(ready, paste0(run, "-inputs"))
        if (manual_practice) writeLines("Offline practice", file.path(paste0(run, "-inputs"), ".manual-practice"))
        prepared(list(args = snapshot, n = n, output = run))
        approved(args)
        status(paste(n, if (manual_practice) "simulated requests planned. Click Run forecast." else
          "model requests planned. Click Run forecast to send them."))
      }
    }, error = function(e) status(conditionMessage(e)))
  })
  observeEvent(input$run, {
    tryCatch({
      run <- withProgress(message = "Running forecast", value = 0.5, {
        if (input$workflow == "practice") {
          run_practice(input$calibration)
        } else if (input$workflow == "factorial") {
          plan <- factorial_plan()
          if (is.null(plan) || !identical(plan$args$calibration, input$calibration)) {
            stop("Review the synthetic study in this calibration mode first.")
          }
          run_factorial_example(plan$args, plan$output)
        } else {
          args <- run_arguments()
          current <- prepared()
          if (is.null(current) || !identical(args, approved())) stop("Check the current inputs first.")
          execute_checked(current)
        }
      })
      show_run(run, synthetic = input$workflow %in% c("practice", "factorial"),
               factorial = input$workflow == "factorial")
    }, error = function(e) status(conditionMessage(e)))
  })
  output$factorial_evaluation <- renderUI({
    req(completed(), isTRUE(completed()$factorial))
    tagList(h3("Evaluate the synthetic forecast"),
            helpText("This generates new synthetic questionnaire responses and compares them with the saved forecast."),
            actionButton("evaluate_factorial", "Evaluate with held-out synthetic responses"))
  })
  observeEvent(input$evaluate_factorial, {
    tryCatch({
      req(completed(), isTRUE(completed()$factorial))
      evaluation <- evaluate_factorial_example(completed()$path)
      scores(evaluation$summary)
      evaluation_status(paste(evaluation$excluded, "participant-proposal scores excluded.",
                              "The saved forecast was not refitted."))
    }, error = function(e) evaluation_status(conditionMessage(e)))
  })
  observeEvent(input$open_saved, {
    tryCatch({
      path <- app_text(input$saved_forecast)
      if (!nzchar(path) || !file.exists(file.path(path, "forecast", "probabilities.csv")) ||
          !dir.exists(file.path(path, "target", "inputs"))) {
        stop("Enter the saved run folder containing forecast and target.")
      }
      check_run_mode(path)
      show_run(path, synthetic = file.exists(file.path(path, ".synthetic-example")))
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
      imported <- survey_counts(evaluation_import(), finished$path, counts)
      results <- evaluate_forecast(finished$path, counts, output = file.path(directory, "scores"))
      scores(read.csv(file.path(results, "summary.csv")))
      excluded <- attr(imported, "excluded")
      evaluation_status(paste0("Evaluation saved in ", results, ".",
        if (length(excluded)) paste0(" Excluded responses by target: ",
          paste(paste(names(excluded), excluded, sep = ": "), collapse = ", "), ".")))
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
            downloadButton("contrast_csv", "Save contrasts"), downloadButton("condition_csv", "Save means and SDs"),
            if (!is.null(template())) downloadButton("template_file", "Save editable R template"))
  })
  output$template_file <- downloadHandler(function() "edit_my_study.R", function(file) {
    req(template())
    file.copy(template(), file, overwrite = TRUE)
  })
  output$png <- downloadHandler(function() "forecast.png", function(file) {
    file.copy(result()$figure, file, overwrite = TRUE)
  })
  for (table_name in c("contrast", "condition")) local({
    name <- table_name
    filename <- paste0(name, "s.csv")
    output[[paste0(name, "_csv")]] <- downloadHandler(function() filename, function(file) {
      req(completed())
      if (!file.copy(file.path(completed()$path, "forecast", filename), file, overwrite = TRUE)) {
        stop("Could not prepare the download.")
      }
    })
  })
  output$csv <- downloadHandler(function() "probabilities.csv", function(file) {
    write.csv(result()$probabilities, file, row.names = FALSE)
  })
}

shinyApp(ui, server)
