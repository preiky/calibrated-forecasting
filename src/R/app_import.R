# Map a scored survey export to the forecast's condition IDs.
survey_import_ui <- function(id) {
  ns <- NS(id)
  tagList(
    fileInput(ns("file"), "Survey export (CSV)", accept = ".csv"),
    selectInput(ns("format"), "File layout",
                c("One row per rating (long)" = "long",
                  "One row per participant (wide)" = "wide",
                  "Counts already tabulated" = "counts")),
    uiOutput(ns("mapping")),
    conditionalPanel(sprintf("input['%s'] !== 'counts'", ns("format")),
      textInput(ns("prefix"), "Target ID prefix (optional)",
                placeholder = "Example: use study_a for study_a_control"),
      checkboxInput(ns("skip"), "Skip missing ratings", FALSE))
  )
}

survey_import_server <- function(id) {
  moduleServer(id, function(input, output, session) {
    data <- reactive({
      req(input$file)
      response_table(input$file$datapath)
    })
    output$mapping <- renderUI({
      cols <- names(data())
      ns <- session$ns
      if (input$format == "counts") {
        helpText("Use columns condition, rating and count, in that order.")
      } else if (input$format == "wide") {
        tagList(
          selectInput(ns("group"), "Group column (optional)", c("None" = "", cols)),
          selectizeInput(ns("items"), "Rating columns (select in item order)", cols,
                         multiple = TRUE),
          textInput(ns("labels"), "Item IDs in the same order (optional)",
                    placeholder = "e.g. parks, transit, paths"),
          helpText("If blank, column names become the item IDs.")
        )
      } else {
        tagList(
          selectInput(ns("rating"), "Rating column", cols,
                      selected = if ("rating" %in% cols) "rating" else tail(cols, 1)),
          selectizeInput(ns("targets"), "Columns that identify a target (in order)", cols,
                         selected = intersect("condition", cols), multiple = TRUE),
          helpText("For a mixed design, select group first, then item. The codes are joined with an underscore.")
        )
      }
    })
    reactive({
      if (is.null(input$file)) stop("Select a survey CSV.")
      mode <- input$format
      path <- input$file$datapath
      if (identical(mode, "counts")) return(list(path = path, mode = mode))
      prefix <- app_text(input$prefix)
      prefix <- if (nzchar(prefix)) prefix else NULL
      if (identical(mode, "wide")) {
        items <- input$items
        if (!length(items)) stop("Select the rating columns.")
        ids <- app_text(input$labels)
        ids <- if (nzchar(ids)) trimws(strsplit(ids, ",", fixed = TRUE)[[1]]) else items
        if (length(ids) != length(items)) stop("Supply one item ID per rating column.")
        group <- app_optional(input$group)
        return(list(path = path, mode = mode, items = setNames(items, ids), group = group,
                    prefix = prefix, skip = input$skip))
      }
      if (!length(input$targets) || length(input$rating) != 1L) {
        stop("Select the rating column and at least one target ID column.")
      }
      list(path = path, mode = mode, targets = input$targets, rating = input$rating,
           prefix = prefix, skip = input$skip)
    })
  })
}

survey_counts <- function(spec, run = NULL, file, study = NULL) {
  design <- if (is.null(study)) load_design(file.path(run, "target", "inputs")) else {
    ids <- names(study$conditions)
    scales <- setNames(rep(list(study$ratings), length(ids)), ids)
    list(ids = ids, ratings = scales, x = scales)
  }
  if (identical(spec$mode, "counts")) {
    counts <- response_table(spec$path)
    if (!identical(names(counts), c("condition", "rating", "count"))) {
      stop("A counts file needs condition, rating and count columns, in that order.")
    }
    if (isTRUE(attr(counts, "decimal_comma"))) {
      counts$rating <- sub(",", ".", counts$rating, fixed = TRUE)
    }
    counts$rating <- suppressWarnings(as.numeric(counts$rating))
    counts$count <- suppressWarnings(as.numeric(counts$count))
    stage <- tempfile("survey-counts-")
    on.exit(unlink(stage))
    write.csv(counts, stage, row.names = FALSE)
    read_observed(stage, design)
    if (!file.copy(stage, file)) stop("Could not save the validated counts.")
    return(invisible(file))
  }
  if (identical(spec$mode, "wide")) {
    data <- wide_responses(spec$path, spec$items, spec$group)
    return(response_counts(data, file, run = run, study = study, prefix = spec$prefix,
                           targets = c(if (!is.null(spec$group)) "group", "item"),
                           drop_missing = spec$skip))
  }
  response_counts(spec$path, file, run = run, study = study, targets = spec$targets,
                  rating = spec$rating, prefix = spec$prefix, drop_missing = spec$skip)
}
