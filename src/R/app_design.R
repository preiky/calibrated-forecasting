# Study builder shared by the target and every historical study.
app_scale <- function(value) {
  value <- trimws(value)
  if (grepl("^-?[0-9]+ *: *-?[0-9]+$", value)) {
    ends <- as.numeric(strsplit(value, ":", fixed = TRUE)[[1]])
    if (any(!is.finite(ends)) || diff(ends) < 1 || diff(ends) > 254) stop("Enter 2 to 255 ascending ratings.")
    return(seq(ends[1], ends[2]))
  }
  x <- suppressWarnings(as.numeric(strsplit(value, ",", fixed = TRUE)[[1]]))
  if (length(x) < 2 || length(x) > 255 || any(!is.finite(x)) || any(diff(x) <= 0)) {
    stop("Enter 2 to 255 distinct ratings in ascending order.")
  }
  x
}

app_text <- function(x) if (is.null(x)) "" else trimws(x)
app_optional <- function(x) if (nzchar(app_text(x))) app_text(x) else NULL
app_named_lines <- function(text, example) {
  lines <- trimws(strsplit(app_text(text), "\n", fixed = TRUE)[[1]])
  lines <- lines[nzchar(lines)]
  if (!length(lines) || any(!grepl(":", lines, fixed = TRUE))) stop("Use one entry per line, e.g. ", example, ".")
  out <- setNames(trimws(sub("^[^:]*:", "", lines)), trimws(sub(":.*$", "", lines)))
  if (any(!nzchar(names(out))) || any(!nzchar(out)) || anyDuplicated(names(out))) {
    stop("Give each entry a unique ID and a value.")
  }
  out
}
app_size <- function(x, max, label, min = 1L) {
  if (length(x) != 1L || !is.finite(x) || x != floor(x) || x < min || x > max) {
    stop("Enter ", min, " to ", max, " for ", label, ".")
  }
  as.integer(x)
}
app_upload_image <- function(photo) {
  if (is.null(photo)) return(NULL)
  ext <- tolower(tools::file_ext(photo$name))
  if (length(ext) != 1L || !ext %in% c("png", "jpg", "jpeg")) stop("Choose a PNG or JPEG.")
  path <- paste0(photo$datapath, ".", ext)
  if (!file.exists(path) && !file.copy(photo$datapath, path)) stop("Could not read the image.")
  path
}
app_schedule <- function(ids, mode, custom) {
  if (identical(mode, "cyclic")) return(list(orders = NULL, weights = NULL))
  if (identical(mode, "fixed")) return(list(orders = list(fixed = ids), weights = 1))
  lines <- trimws(strsplit(app_text(custom), "\n", fixed = TRUE)[[1]])
  parts <- strsplit(lines[nzchar(lines)], ":", fixed = TRUE)
  if (!length(parts) || any(lengths(parts) != 2L)) {
    stop("Use one order per line: weight: item_a, item_b, item_c")
  }
  orders <- lapply(parts, function(x) trimws(strsplit(x[2], ",", fixed = TRUE)[[1]]))
  weights <- suppressWarnings(as.numeric(vapply(parts, function(x) trimws(x[1]), "")))
  counterbalance_items(ids, orders, weights)
  list(orders = orders, weights = weights)
}

study_builder_ui <- function(id, prefix = "") {
  ns <- NS(id)
  tagList(
    textInput(ns("population"), "Target population"),
    selectInput(ns("outcome"), "Outcome to forecast",
      c("Single rating" = "single", "Composite score from several questions" = "composite")),
    textInput(ns("question"), "Rating question or composite instructions"),
    conditionalPanel(sprintf("input['%s'] !== 'composite'", ns("outcome")),
      textInput(ns("scale"), "Allowed ratings", "1:5")),
    conditionalPanel(sprintf("input['%s'] === 'composite'", ns("outcome")),
      helpText("These are questions combined into one score, separate from the conditions or stimuli shown below."),
      textAreaInput(ns("components"), "Item ID and exact question, one per line",
        placeholder = "trust: How much would you trust this service?\nworry: How worried would you be about using it?", rows = 5),
      textInput(ns("component_scale"), "Common item rating scale", "1:5"),
      selectInput(ns("scoring"), "Scoring rule", c("Mean of answered items" = "mean", "Sum of all items" = "sum")),
      textInput(ns("reverse"), "Reverse-scored item IDs (optional, comma-separated)", placeholder = "worry"),
      conditionalPanel(sprintf("input['%s'] === 'mean'", ns("scoring")),
        textInput(ns("minimum"), "Minimum items answered (blank requires all)")),
      textOutput(ns("score_support"))),
    textInput(ns("anchors"), "Scale labels (for the individual items when using a composite)"),
    selectInput(ns("design"), "Design", c("Between: enter each condition" = "between",
      "Between: cross groups with items" = "crossed", "Within participants" = "within",
      "Mixed: groups by items" = "mixed", "Custom: enter each target and its presentations" = "custom")),
    numericInput(ns("n"), "Number of conditions or items", 3, min = 1, max = 40),
    helpText("Write text blocks in display order. Put [[IMAGE]] on its own line to place the attached image between blocks. Leave it out for the usual attachment."),
    helpText("Set the numbers before attaching images. Use one image per display; combine several images into one card if shown together."),
    if (nzchar(prefix)) helpText("Use distinct target IDs for the new study and earlier projects."),
    uiOutput(ns("stimuli")),
    conditionalPanel(sprintf("['crossed','mixed'].includes(input['%s'])", ns("design")),
      numericInput(ns("groups"), "Number of groups", 2, min = 1, max = 20),
      uiOutput(ns("group_fields"))),
    conditionalPanel(sprintf("['within','mixed'].includes(input['%s'])", ns("design")),
      selectInput(ns("exposure"), "How are items shown?", c("One at a time" = "ordered",
                                                         "All together" = "together")),
      uiOutput(ns("order_fields")),
      tableOutput(ns("schedule")),
      conditionalPanel(sprintf("input['%s'] === 'together'", ns("exposure")),
        helpText("Use the full display in each target and specify which item participants rate in the question."))),
    h4("Planned comparisons"),
    selectInput(ns("contrast_type"), "Comparison setup",
      c("Compare with a reference" = "reference", "Enter planned contrasts" = "custom",
        "Distributions only" = "none")),
    uiOutput(ns("comparisons")),
    verbatimTextOutput(ns("target_ids"))
  )
}

study_builder_server <- function(id, project_id) {
  moduleServer(id, function(input, output, session) {
    ns <- session$ns
    value <- function(key, i) input[[paste0(key, i)]]
    scoring <- reactive({
      if (!identical(input$outcome, "composite")) return(NULL)
      items <- app_named_lines(input$components, "trust: How much would you trust this service?")
      reversed <- app_optional(input$reverse)
      reverse <- if (is.null(reversed)) character() else trimws(strsplit(reversed, ",", fixed = TRUE)[[1]])
      minimum <- app_optional(input$minimum)
      minimum <- if (is.null(minimum) || identical(input$scoring, "sum")) length(items) else
        suppressWarnings(as.numeric(minimum))
      composite_score(items, app_scale(input$component_scale), input$scoring, reverse, minimum)
    })
    output$score_support <- renderText({
      req(identical(input$outcome, "composite"))
      x <- composite_ratings(scoring())
      paste0("Forecast score: ", length(x), " possible values from ", min(x), " to ", max(x), ".")
    })
    count <- reactive(app_size(input$n, 40L, "conditions or items"))
    grouped <- reactive(input$design %in% c("crossed", "mixed"))
    ordered <- reactive(input$design %in% c("within", "mixed") && identical(input$exposure, "ordered"))
    groups_n <- reactive(if (grouped()) app_size(input$groups, 20L, "groups") else 1L)
    item_ids <- reactive(vapply(seq_len(count()), function(i) {
      v <- value("item", i)
      if (is.null(v)) paste0(if (input$design %in% c("between", "custom")) "condition_" else "item_", i) else trimws(v)
    }, ""))
    group_ids <- reactive(vapply(seq_len(groups_n()), function(i) {
      v <- value("group", i)
      if (is.null(v)) paste0("group_", i) else trimws(v)
    }, ""))
    output$stimuli <- renderUI({
      lapply(seq_len(count()), function(i) {
        tagList(h5(paste("Condition or item", i)),
          textInput(ns(paste0("item", i)), "ID", isolate(item_ids()[i])),
          textAreaInput(ns(paste0("text", i)), "Stimulus text", isolate(app_text(value("text", i))), rows = 2),
          textInput(ns(paste0("question", i)), "Question for this target (optional)",
                    isolate(app_text(value("question", i)))),
          if (!identical(input$design, "custom")) {
            tagList(fileInput(ns(paste0("image", i)), "Image (optional)", accept = c(".png", ".jpg", ".jpeg")),
                    if (input$design %in% c("within", "mixed")) textAreaInput(ns(paste0("prior", i)),
                      "Description of this image for later items", isolate(app_text(value("prior", i))), rows = 2))
          } else {
            tagList(numericInput(ns(paste0("variants", i)), "Number of presentations", 1, min = 1, max = 40),
                    uiOutput(ns(paste0("variant_fields", i))))
          })
      })
    })
    for (i in seq_len(40L)) local({
      j <- i
      output[[paste0("variant_fields", j)]] <- renderUI({
        req(identical(input$design, "custom"), j <= count())
        n <- app_size(value("variants", j), 40L, "presentations")
        lapply(seq_len(n), function(k) {
          suffix <- paste(j, k, sep = "_")
          tags$fieldset(tags$legend(paste("Presentation", k)),
            textAreaInput(ns(paste0("variant_text", suffix)), "Presentation-specific material", rows = 2),
            fileInput(ns(paste0("variant_image", suffix)), "Presentation image", accept = c(".png", ".jpg", ".jpeg")),
            numericInput(ns(paste0("variant_weight", suffix)), "Relative assignment weight", 1, min = .0001))
        })
      })
    })
    output$group_fields <- renderUI({
      req(grouped())
      lapply(seq_len(groups_n()), function(i) tagList(
        textInput(ns(paste0("group", i)), "Group ID", isolate(group_ids()[i])),
        textAreaInput(ns(paste0("intro", i)), "Instructions for this group", isolate(app_text(value("intro", i))), rows = 2)))
    })
    output$order_fields <- renderUI({
      req(ordered())
      lapply(seq_len(groups_n()), function(i) tagList(
        selectInput(ns(paste0("order", i)), paste("Item orders", if (grouped()) paste("for group", i) else ""),
          c("Cyclic counterbalance" = "cyclic", "Fixed: use item list order" = "fixed", "Custom orders and weights" = "custom")),
        conditionalPanel(sprintf("input['%s'] === 'custom'", ns(paste0("order", i))),
          textAreaInput(ns(paste0("custom", i)), "One weighted order per line",
                        placeholder = "2: item_1, item_2, item_3\n1: item_3, item_2, item_1", rows = 3))))
    })
    schedules <- reactive({
      req(ordered())
      lapply(seq_len(groups_n()), function(i) {
        mode <- value("order", i)
        if (is.null(mode)) mode <- "cyclic"
        app_schedule(item_ids(), mode, value("custom", i))
      })
    })
    output$schedule <- renderTable({
      req(ordered())
      rows <- lapply(seq_along(schedules()), function(i) {
        plan <- schedules()[[i]]
        z <- counterbalance_items(item_ids(), plan$orders, plan$weights)
        split_rows <- split(z, z$order)
        data.frame(group = if (grouped()) group_ids()[i] else "All",
                   sequence = vapply(split_rows, function(x) paste(x$item, collapse = " > "), ""),
                   share = vapply(split_rows, function(x) x$weight[1], 0.0))
      })
      do.call(rbind, rows)
    }, digits = 3, rownames = FALSE)
    targets <- reactive({
      ids <- item_ids()
      design_ids(ids, "conditions or items")
      if (grouped()) {
        design_ids(group_ids(), "groups")
        ids <- unlist(lapply(group_ids(), function(g) paste(g, ids, sep = "_")), use.names = FALSE)
        design_ids(ids, "group-by-item targets")
        if (length(ids) > 120L) stop("Use no more than 120 group-by-item targets in one run.")
      }
      ids
    })
    output$target_ids <- renderText(paste("Forecast targets:", paste(targets(), collapse = ", ")))
    output$comparisons <- renderUI({
      ids <- targets()
      if (identical(input$contrast_type, "none") || length(ids) < 2L) return(NULL)
      if (identical(input$contrast_type, "reference")) {
        return(tagList(selectInput(ns("reference"), "Reference target", ids,
          selected = isolate(input$reference)),
          checkboxInput(ns("joint"), "Also compare the average of the other targets with the reference")))
      }
      tagList(numericInput(ns("contrasts_n"), "Number of planned contrasts", 1, min = 1, max = 40),
              uiOutput(ns("contrast_fields")))
    })
    output$contrast_fields <- renderUI({
      req(identical(input$contrast_type, "custom"))
      ids <- targets()
      lapply(seq_len(app_size(input$contrasts_n, 40L, "planned contrasts")), function(i) {
        kind <- ns(paste0("kind", i))
        tags$fieldset(tags$legend(paste("Contrast", i)),
          textInput(ns(paste0("label", i)), "Name", paste0("contrast_", i)),
          selectInput(kind, "Type", c("Difference of means or averages" = "average",
                                      "Custom coefficients / interaction" = "coefficients")),
          conditionalPanel(sprintf("input['%s'] === 'average'", kind),
            selectizeInput(ns(paste0("positive", i)), "Positive side", ids, multiple = TRUE),
            selectizeInput(ns(paste0("negative", i)), "Negative side", ids, multiple = TRUE)),
          conditionalPanel(sprintf("input['%s'] === 'coefficients'", kind),
            textAreaInput(ns(paste0("coefficients", i)), "Target ID and coefficient, one pair per line",
                          placeholder = paste(paste0(ids[seq_len(min(2L, length(ids)))], c(": -1", ": 1")[seq_len(min(2L,length(ids)))]),
                                              collapse = "\n"), rows = 4)),
          numericInput(ns(paste0("contrast_weight", i)), "Weight in calibration", 1, min = .0001))
      })
    })
    contrasts <- function(ids) {
      if (identical(input$contrast_type, "none") || length(ids) < 2L) {
        return(data.frame(contrast = character(), condition = character(),
                          coefficient = numeric(), weight = numeric()))
      }
      if (identical(input$contrast_type, "reference")) {
        ref <- input$reference
        if (is.null(ref) || !ref %in% ids) stop("Choose the reference target.")
        rows <- compare_to_reference(ids, ref)
        if (length(ids) > 2L && isTRUE(input$joint)) {
          rows <- rbind(rows, compare_mean_sets("average_minus_reference", setdiff(ids, ref), ref))
        }
        return(rows)
      }
      rows <- lapply(seq_len(app_size(input$contrasts_n, 40L, "planned contrasts")), function(i) {
        label <- app_text(value("label", i))
        weight <- value("contrast_weight", i)
        if (!identical(value("kind", i), "coefficients")) {
          return(compare_mean_sets(label, value("positive", i), value("negative", i), weight))
        }
        lines <- trimws(strsplit(app_text(value("coefficients", i)), "\n", fixed = TRUE)[[1]])
        pairs <- strsplit(lines[nzchar(lines)], ":", fixed = TRUE)
        if (!length(pairs) || any(lengths(pairs) != 2L)) stop("Enter one target ID and coefficient per line.")
        ids <- vapply(pairs, function(x) trimws(x[1]), "")
        coef <- suppressWarnings(as.numeric(vapply(pairs, function(x) trimws(x[2]), "")))
        planned_contrast(label, setNames(coef, ids), weight)
      })
      if (anyDuplicated(vapply(rows, function(x) x$contrast[1], ""))) stop("Give each contrast a unique name.")
      do.call(rbind, rows)
    }
    reactive({
      ids <- item_ids()
      design_ids(ids, "conditions or items")
      items <- setNames(lapply(seq_along(ids), function(i) {
        text <- app_text(value("text", i))
        question <- app_optional(value("question", i))
        if (!identical(input$design, "custom")) {
          image <- app_upload_image(value("image", i))
          if (!nzchar(text) && is.null(image)) stop("Add text or an image for ", ids[i], ".")
          return(stimulus(text, image, question, app_optional(value("prior", i))))
        }
        n <- app_size(value("variants", i), 40L, "presentations")
        variants <- setNames(lapply(seq_len(n), function(k) {
          suffix <- paste(i, k, sep = "_")
          material <- trimws(paste(c(text, app_text(value("variant_text", suffix))), collapse = "\n"))
          image <- app_upload_image(value("variant_image", suffix))
          if (!nzchar(material) && is.null(image)) stop("Add text or an image for ", ids[i], " presentation ", k, ".")
          list(text = material, image = image, weight = value("variant_weight", suffix))
        }), paste0("presentation_", seq_len(n)))
        list(question = question, presentations = variants)
      }), ids)
      conditions <- items
      if (ordered()) {
        sets <- lapply(seq_along(schedules()), function(i) {
          schedule <- schedules()[[i]]
          ordered_conditions(items, schedule$orders, schedule$weights,
                             prefix = if (grouped()) group_ids()[i] else NULL,
                             introduction = if (grouped()) app_text(value("intro", i)) else "")
        })
        conditions <- do.call(c, sets)
      } else if (grouped()) {
        intros <- vapply(seq_len(groups_n()), function(i) app_text(value("intro", i)), "")
        conditions <- cross_conditions(setNames(intros, group_ids()), items)
      }
      score <- scoring()
      study <- list(project_id = project_id(), population = app_text(input$population),
                    question = app_text(input$question), anchors = app_text(input$anchors),
                    ratings = if (is.null(score)) app_scale(input$scale) else composite_ratings(score), conditions = conditions,
                    contrasts = contrasts(names(conditions)))
      if (!is.null(score)) study$composite <- score
      if (!all(study$contrasts$condition %in% names(conditions))) stop("Use existing target IDs in the contrasts.")
      study
    })
  })
}
