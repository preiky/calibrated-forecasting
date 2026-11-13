# Map a scored survey export to the forecast's condition IDs.
survey_import_ui <- function(id, describe_design = FALSE) {
  ns <- NS(id)
  tagList(
    if (describe_design) selectInput(ns("design"), "Design in this dataset",
      c("Use the study or saved forecast design" = "auto", "Between participants" = "between",
        "Within participants" = "within", "Mixed design" = "mixed")),
    helpText("Use a UTF-8 CSV or TSV. Include a header and numeric ratings. Use the IDs from the forecast."),
    fileInput(ns("file"), "Survey export (CSV or TSV)", accept = c(".csv", ".tsv")),
    uiOutput(ns("example")),
    downloadButton(ns("sample"), "Download example CSV"),
    selectInput(ns("format"), "File layout",
                c("One row per rating (long)" = "long",
                  "One row per participant (wide)" = "wide",
                  "Unscored composite items in separate columns" = "composite_wide",
                  "Unscored composite items in separate rows" = "composite_long",
                  "Counts already tabulated" = "counts")),
    uiOutput(ns("mapping")),
    conditionalPanel(sprintf("input['%s'] !== 'counts'", ns("format")),
      textInput(ns("prefix"), "Target ID prefix (optional)",
                placeholder = "Example: use study_a for study_a_control")),
    conditionalPanel(sprintf("['long','wide'].includes(input['%s'])", ns("format")),
      checkboxInput(ns("skip"), "Skip missing ratings", FALSE))
  )
}

survey_import_server <- function(id) {
  moduleServer(id, function(input, output, session) {
    data <- reactive({
      req(input$file)
      response_table(input$file$datapath)
    })
    output$example <- renderUI({
      design <- input$design
      if (is.null(design)) design <- "auto"
      if (identical(input$format, "counts")) {
        return(helpText("Counts layout: condition,rating,count. Use one row per target and rating."))
      }
      if (input$format %in% c("composite_wide", "composite_long")) {
        return(helpText(
          if (input$format == "composite_wide") "One row per participant and forecast target; put each questionnaire item in its own column."
          else "One row per participant, forecast target and questionnaire item. Use the item IDs from the scoring rule.",
          "Enter raw responses, before reversing any items. For mixed designs, map group first and then the stimulus ID. The app applies this study's saved scoring rule."))
      }
      text <- if (identical(input$format, "wide")) {
        if (design == "mixed") "One row per participant. Include a group column and one rating column per item."
        else "One row per participant. Map each rating column to the corresponding item ID."
      } else switch(design,
        between = "One row per rating. Example columns: group,rating. The group code is the target ID.",
        within = "One row per item rating. Example columns: item,rating. The item code is the target ID.",
        mixed = "One row per item rating. Example columns: group,item,rating. Select group before item.",
        "One row per rating. Use a target ID column or select columns that together identify the target.")
      helpText(text)
    })
    output$sample <- downloadHandler(function() "survey-layout-example.csv", function(file) {
      design <- input$design
      if (is.null(design)) design <- "auto"
      sample <- if (identical(input$format, "counts")) {
        data.frame(condition = c("control", "control"), rating = c(1, 2), count = c(3, 2))
      } else if (identical(input$format, "composite_wide")) {
        data.frame(participant = c("p01", "p01", "p02"), group = c("control", "control", "treatment"),
                   stimulus = c("park", "transit", "park"), Q1 = c(4, 2, 5), Q2 = c(2, 4, NA))
      } else if (identical(input$format, "composite_long")) {
        data.frame(participant = rep(c("p01", "p02"), each = 2), group = rep(c("control", "treatment"), each = 2),
                   stimulus = "park", item = rep(c("trust", "worry"), 2), rating = c(4, 2, 5, NA))
      } else if (identical(input$format, "wide")) {
        items <- data.frame(item_1 = c(2, 4), item_2 = c(3, 5))
        if (design == "mixed") cbind(group = c("control", "treatment"), items) else items
      } else switch(design,
        between = data.frame(group = c("control", "treatment"), rating = c(2, 4)),
        within = data.frame(item = c("item_1", "item_2"), rating = c(2, 4)),
        mixed = data.frame(group = c("control", "treatment"), item = c("item_1", "item_1"), rating = c(2, 4)),
        data.frame(condition = c("condition_1", "condition_2"), rating = c(2, 4)))
      write.csv(sample, file, row.names = FALSE)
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
      } else if (input$format %in% c("composite_wide", "composite_long")) {
        tagList(
          selectInput(ns("participant"), "Participant ID column", cols,
                      selected = intersect("participant", cols)),
          selectizeInput(ns("targets"), "Columns that identify a forecast target (in order)", cols,
                         selected = intersect("condition", cols), multiple = TRUE),
          if (input$format == "composite_wide")
            textAreaInput(ns("component_columns"), "Composite item ID and CSV column, one per line",
                          placeholder = "trust: Q1\nworry: Q2", rows = 4)
          else tagList(selectInput(ns("item"), "Composite item ID column", cols, selected = intersect("item", cols)),
                       selectInput(ns("rating"), "Raw item rating column", cols, selected = intersect("rating", cols))))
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
      if (mode %in% c("composite_wide", "composite_long")) {
        if (!length(input$targets) || length(input$participant) != 1L) {
          stop("Select a participant ID column and at least one forecast target column.")
        }
        return(list(path = path, mode = mode, targets = input$targets, participant = input$participant,
          prefix = prefix, columns = if (mode == "composite_wide") app_named_lines(input$component_columns, "trust: Q1"),
          item = input$item, rating = input$rating))
      }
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
  if (spec$mode %in% c("composite_wide", "composite_long")) {
    return(composite_counts(spec$path, file, spec$participant, spec$targets, study, run,
      columns = spec$columns, item = spec$item, rating = spec$rating, prefix = spec$prefix))
  }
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
