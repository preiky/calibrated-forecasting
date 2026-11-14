# Offline examples use deterministic synthetic model responses.
source("src/R/automate.R")

practice_studies <- function() {
  make <- function(id, question, ratings, anchors, conditions, contrasts) {
    list(project_id = id, population = "Residents of Sweden aged 18 to 85",
         question = question, ratings = ratings, anchors = anchors,
         conditions = conditions, contrasts = contrasts)
  }
  targets <- c("no_degree", "degree", "degree_reason")
  target <- make("hiring", "How moral does the hiring manager seem?", 0:100,
                 "0 = Not at all moral; 100 = Extremely moral",
    list(no_degree = stimulus("Read the applicant profiles and interview decision.",
                              image = "docs/assets/no-university-degree.png"),
         degree = stimulus("Read the applicant profiles. The manager invites the applicant with a university degree.",
                           image = "docs/assets/university-degree.png"),
         degree_reason = stimulus("The manager says the degree is relevant to the work.",
                                  image = "docs/assets/university-degree.png")),
    rbind(compare_to_reference(targets, "no_degree"),
          compare_mean_sets("average_degree_minus_no_degree", targets[2:3], targets[1])))
  between <- make("earlier_between", "How convincing is the proposal?", 1:5,
                  "1 = Not at all; 5 = Very",
    list(hb_control = stimulus("The town is considering a new park."),
         hb_message = stimulus("The town is considering a new park to make walking easier.")),
    compare_to_reference(c("hb_control", "hb_message"), "hb_control"))
  items <- list(parks = stimulus("Add more parks."), transit = stimulus("Add more bus routes."),
                paths = stimulus("Add more cycle paths."))
  within <- make("earlier_within", "How much do you support this proposal?", 1:7,
                 "1 = Strongly oppose; 7 = Strongly support",
    ordered_conditions(items, prefix = "hw"),
    compare_to_reference(c("hw_parks", "hw_transit", "hw_paths"), "hw_parks"))
  items <- items[c("parks", "paths")]
  mixed <- make("earlier_mixed", "How much do you support this proposal?", 0:10,
                "0 = Strongly oppose; 10 = Strongly support",
    c(ordered_conditions(items, prefix = "hm_plain"),
      ordered_conditions(items, prefix = "hm_info", weights = c(2, 1),
                         introduction = "Consider the expected benefits.")),
    average_item_contrast("info_minus_plain", names(items), "hm_info", "hm_plain"))
  list(target = target, earlier_between = between, earlier_within = within, earlier_mixed = mixed)
}

practice_history <- function(studies, directory) {
  # Three response exports as they might appear before making count tables.
  between <- data.frame(Group = rep(c("control", "message"), each = 8),
                        Score = c(1, 2, 2, 3, 3, 3, 4, 4, 2, 3, 3, 4, 4, 4, 5, 5))
  within <- data.frame(Q1 = c(2, 3, 4, 4, 5, 5, 6, 6),
                       Q2 = c(1, 2, 3, 4, 4, 5, 5, 6),
                       Q3 = c(3, 4, 4, 5, 6, 6, 7, 7))
  mixed <- expand.grid(Participant = 1:6, Item = c("parks", "paths"))
  mixed$Group <- rep(rep(c("plain", "info"), each = 3), 2)
  mixed$Score <- c(3, 4, 5, 6, 7, 7, 2, 4, 6, 5, 6, 8)

  dir.create(directory, recursive = TRUE, showWarnings = FALSE)
  counts_file <- function(name) file.path(directory, paste0(name, "_counts.csv"))
  for (name in c("between", "within", "mixed")) {
    write.csv(get(name), file.path(directory, paste0("earlier_", name, "_responses.csv")),
              row.names = FALSE)
  }
  h <- list(earlier_between = response_counts(between, counts_file("earlier_between"),
              study = studies$earlier_between, targets = "Group", rating = "Score", prefix = "hb"),
            earlier_within = response_counts(wide_responses(within,
              c(parks = "Q1", transit = "Q2", paths = "Q3")), counts_file("earlier_within"),
              study = studies$earlier_within, targets = "item", prefix = "hw"),
            earlier_mixed = response_counts(mixed, counts_file("earlier_mixed"),
              study = studies$earlier_mixed, targets = c("Group", "Item"),
              rating = "Score", prefix = "hm"))
  setNames(lapply(names(h), function(id) history_project(counts = h[[id]], study = studies[[id]])),
           names(h))
}

practice_transport <- function(url, body, key) {
  decision <- !is.null(body$questions)
  api <- startsWith(url, "https://")
  prompt <- if (api) body$input else if (decision) body$state else body$messages[[1]]$content
  image <- if (decision) body$images[[1]] else body$messages[[1]]$images[[1]]
  if (api && is.list(prompt)) {
    blocks <- prompt[[1]]$content
    image <- Filter(function(x) x$type == "input_image", blocks)[[1]]$image_url
    image <- sub("^data:[^,]+,", "", image)
    prompt <- paste(vapply(Filter(function(x) x$type == "input_text", blocks),
                           function(x) x$text, ""), collapse = "\n")
  }
  scale <- sub("(?s)^.*?\nAllowed ratings: ([^\n]+).*$", "\\1", prompt, perl = TRUE)
  x <- as.numeric(strsplit(scale, ", ", fixed = TRUE)[[1]])
  span <- diff(range(x))
  # Vary synthetic distributions with the vignette, not with observed responses.
  features <- c("walking easier", "bus routes", "cycle paths", "expected benefits",
                "degree is relevant", "position 2", "position 3", "invites the applicant with a university degree")
  shifts <- c(.17, -.07, .12, .08, .10, -.04, -.08, .09)
  center <- min(x) + span * (.51 + sum(shifts[vapply(features, grepl, TRUE, x = prompt, fixed = TRUE)]))
  if (!is.null(image)) {
    center <- center + span * if (nchar(image) %% 8 == 0) .05 else -.04
  }
  if (grepl("uniformly selected participant", prompt, fixed = TRUE)) center <- center - .02 * span
  p <- dnorm(x, center, .18 * span)
  p <- p / sum(p)
  if (decision) {
    if (api) {
      keys <- vapply(body$questions[[1]]$choices, function(x) x$value, "")
      out <- list(answers = list(list(type = "choice",
        probabilities = Map(function(key, prob) list(value = key, probability = prob), keys, p))))
    } else {
      keys <- names(body$questions$rating$criteria)
      out <- list(answers = list(rating = list(type = "choice",
                  probabilities = as.list(setNames(p, keys)))))
    }
  } else {
    fields <- names(if (api) body$text$format$schema$properties else body$format$properties)
    # Draw participant ratings from the synthetic distribution.
    if ("rating" %in% fields) {
      v <- list(rating = sample(x, 1, prob = p))
    } else if ("percentages" %in% fields) {
      v <- list(percentages = 100 * p)
    } else {
      v <- list(mean = center, sd = .19 * span)
    }
    raw <- as.character(jsonlite::toJSON(v, auto_unbox = TRUE, digits = NA))
    out <- if (api) list(status = "completed", output = list(list(type = "message",
      content = list(list(type = "output_text", text = raw))))) else
      list(done = TRUE, message = list(content = raw))
  }
  as.character(jsonlite::toJSON(out, auto_unbox = TRUE, digits = 12))
}

run_practice <- function(calibration = c("without", "with"), output = NULL,
                         studies = practice_studies(), provider = c("ollama", "openai")) {
  calibration <- match.arg(calibration)
  provider <- match.arg(provider)
  if (is.null(output)) output <- tempfile(paste0("practice-", calibration, "-"), tmpdir = "work")
  dir.create(dirname(output), recursive = TRUE, showWarnings = FALSE)
  if (file.exists(output)) stop("Choose a new practice folder.")
  # Keep the editable definitions and response exports beside the run.
  dir.create(output)
  dput(studies$target, file.path(output, "target_study.txt"))
  export_practice_template(studies, calibration, output, provider)
  if (calibration == "with") for (id in setdiff(names(studies), "target")) {
    dput(studies[[id]], file.path(output, paste0(id, "_study.txt")))
  }
  history <- if (calibration == "with") practice_history(studies, file.path(output, "example_responses"))
  if (!requireNamespace("jsonlite", quietly = TRUE)) stop("Install jsonlite before running the example.")
  with_seed <- function() {
    previous <- if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) .GlobalEnv$.Random.seed
    on.exit(if (!is.null(previous)) assign(".Random.seed", previous, envir = .GlobalEnv) else
              if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE))
                rm(".Random.seed", envir = .GlobalEnv))
    set.seed(3812)
    run_study(studies$target, provider = provider, calibration = calibration,
              output = file.path(output, "run"), participant_repeats = 8L,
              history = history, execute = TRUE, transport = practice_transport)
  }
  with_seed()
  writeLines("Synthetic practice run", file.path(output, "run", ".synthetic-example"))
  # A separate synthetic export for evaluation, created after the forecast is saved.
  responses <- do.call(rbind, lapply(names(studies$target$conditions), function(id) {
    data.frame(condition = id, rating = quantile(studies$target$ratings,
      probs = c(.2, .35, .5, .5, .65, .8), type = 1, names = FALSE))
  }))
  write.csv(responses, file.path(output, "target_responses.csv"), row.names = FALSE)
  invisible(file.path(output, "run"))
}

export_practice_template <- function(studies, calibration, directory, provider = "ollama") {
  format <- function(name, value) {
    expr <- capture.output(dput(value))
    c(paste(name, "<-", expr[1]), expr[-1], "")
  }
  path <- function(name) encodeString(file.path(directory, "example_responses", name), quote = '"')
  lines <- c('# Run this file from the RStudio project folder.',
             '# Replace the example materials, scales and response paths with your own.',
             '# Delete the example history entries you are not using.',
             '# Leave execute set to FALSE until you have checked the request count.',
             'source("src/R/automate.R")',
             paste0('provider <- "', provider, '"'),
             paste0('calibration <- "', calibration, '"'),
             'execute <- FALSE',
             'output <- "work/my_forecast"',
             '', format("study", studies$target), 'history <- NULL')
  if (calibration == "with") {
    for (id in setdiff(names(studies), "target")) lines <- c(lines, format(id, studies[[id]]))
    lines <- c(lines,
      '# Point these to your own response files. Keep the same target IDs in the definitions and counts.',
      paste0('between_file <- ', path("earlier_between_responses.csv")),
      paste0('within_file <- ', path("earlier_within_responses.csv")),
      paste0('mixed_file <- ', path("earlier_mixed_responses.csv")),
      '',
      '# Recreate counts once after replacing the input files and definitions.',
      paste0('between_counts <- ', path("earlier_between_counts.csv")),
      paste0('within_counts <- ', path("earlier_within_counts.csv")),
      paste0('mixed_counts <- ', path("earlier_mixed_counts.csv")),
      'if (!file.exists(between_counts)) response_counts(between_file, between_counts,',
      '    study = earlier_between, targets = "Group", rating = "Score", prefix = "hb")',
      'if (!file.exists(within_counts)) response_counts(wide_responses(within_file,',
      '    c(parks = "Q1", transit = "Q2", paths = "Q3")), within_counts,',
      '    study = earlier_within, targets = "item", prefix = "hw")',
      'if (!file.exists(mixed_counts)) response_counts(mixed_file, mixed_counts,',
      '    study = earlier_mixed, targets = c("Group", "Item"), rating = "Score", prefix = "hm")',
      'history <- list(',
      '    earlier_between = history_project(study = earlier_between, counts = between_counts),',
      '    earlier_within = history_project(study = earlier_within, counts = within_counts),',
      '    earlier_mixed = history_project(study = earlier_mixed, counts = mixed_counts))',
      '# If you change the input responses, choose new counts filenames before previewing again.',
      'if (execute && any(c(between_file, within_file, mixed_file, between_counts, within_counts, mixed_counts) %in% c(',
      paste0('    ', paste(vapply(c(paste0("earlier_", c("between","within","mixed"), "_responses.csv"),
                                      paste0("earlier_", c("between","within","mixed"), "_counts.csv")),
                                  path, ""), collapse = ", "), '))) {'),
      '  stop("Replace the synthetic response paths and use new count filenames before executing.")',
      '}')
  }
  lines <- c(lines, '', 'run_study(study, provider, calibration, output, history = history, execute = execute)',
             'if (execute) forecast_results(output)')
  writeLines(enc2utf8(lines), file.path(directory, "edit_my_study.R"), useBytes = TRUE)
}
