# Source this file from the RStudio project root. Call run_practice() for the
# hiring example or factorial_practice() for the mixed design. Both run offline.
source("src/R/automate.R")

practice_studies <- function() {
  targets <- c("no_degree", "degree", "degree_reason")
  target <- list(project_id = "hiring", population = "Residents of Sweden aged 18 to 85",
    question = "How moral does the hiring manager seem?", ratings = 0:100,
    anchors = "0 = Not at all moral; 100 = Extremely moral",
    conditions = list(no_degree = stimulus("Read the applicant profiles and interview decision.",
                              image = "docs/assets/no-university-degree.png"),
         degree = stimulus("Read the applicant profiles. The manager invites the applicant with a university degree.",
                           image = "docs/assets/university-degree.png"),
         degree_reason = stimulus("The manager says the degree is relevant to the work.",
                                  image = "docs/assets/university-degree.png")),
    contrasts = rbind(compare_to_reference(targets, "no_degree"),
          compare_mean_sets("average_degree_minus_no_degree", targets[2:3], targets[1])))
  between_ids <- c("hb_control", "hb_message")
  between <- history_design(between_ids, 1:5,
    compare_to_reference(between_ids, "hb_control"), project_id = "earlier_between")
  within_ids <- c("hw_parks", "hw_transit", "hw_paths")
  within <- history_design(within_ids, 1:7,
    compare_to_reference(within_ids, "hw_parks"), project_id = "earlier_within")
  items <- c("parks", "paths")
  mixed_ids <- c(paste0("hm_plain_", items), paste0("hm_info_", items))
  mixed <- history_design(mixed_ids, 0:10,
    average_item_contrast("info_minus_plain", items, "hm_info", "hm_plain"),
    project_id = "earlier_mixed")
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
  dir.create(output)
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

factorial_practice_study <- function() {
  proposals <- list(
    parks = stimulus("Read the proposal card.\n\n[[IMAGE]]\n\nThe park would be open to everyone.",
      image = "docs/assets/factorial-park-card.png",
      prior_text = "The card described a public park to make walking easier."),
    transit = stimulus("Add more bus routes."),
    paths = stimulus("Add more cycle paths."),
    shade = stimulus("Plant street trees to provide shade."))
  sources <- c(council = "the local council", experts = "an independent expert panel",
    residents = "a residents' association")
  groups <- c(paste0("plain_", names(sources)), paste0("benefits_", names(sources)))
  conditions <- do.call(c, lapply(seq_along(groups), function(i) {
    ordered_conditions(proposals, prefix = groups[i],
      introduction = paste0("The proposal comes from ", sources[(i - 1L) %% 3L + 1L], ".",
        if (i > 3L) " Consider the expected benefits for residents."))
  }))
  cells <- function(group) as.vector(outer(group, names(proposals), paste, sep = "_"))
  contrast <- rbind(
    compare_mean_sets("benefits_minus_plain", cells(groups[4:6]), cells(groups[1:3])),
    average_item_contrast("benefits_minus_plain_council", names(proposals), "benefits_council", "plain_council"),
    planned_contrast("framing_by_source_experts_vs_council",
      setNames(rep(c(1/4, -1/4), each = 8L), c(
        cells(c("benefits_experts", "plain_council")), cells(c("plain_experts", "benefits_council"))))))
  score <- composite_score(c(support = "How much do you support this proposal?",
    worry = "How worried are you about this proposal?",
    accept = "How acceptable do you find this proposal?"), 1:5, reverse = "worry", minimum = 2)
  list(project_id = "municipal_proposals",
    population = "Adults aged 18 to 85 living in Sweden", question = "Rate the proposal you have just seen.",
    anchors = "1 = Not at all; 5 = Very much", composite = score, ratings = composite_ratings(score),
    conditions = conditions, contrasts = contrast)
}

factorial_practice <- function(calibration = c("without", "with"),
                               provider = c("ollama", "openai"),
                               directory = tempfile("factorial-", tmpdir = "work")) {
  calibration <- match.arg(calibration, several.ok = TRUE)
  provider <- match.arg(provider)
  if (file.exists(directory)) stop("Use a new practice output directory.")
  dir.create(directory, recursive = TRUE)
  study <- factorial_practice_study()
  # Three separate earlier projects use their own designs and scoring.
  history <- NULL
  if ("with" %in% calibration) {
    history <- practice_history(practice_studies(), file.path(directory, "earlier_responses"))
    print(review_history(history), row.names = FALSE)
  }
  runs <- setNames(file.path(directory, calibration), calibration)
  for (mode in names(runs)) {
    earlier <- if (mode == "with") history else NULL
    run_study(study, provider, mode, runs[[mode]], 2L, history = earlier, execute = FALSE)
    set.seed(3812)
    run_study(study, provider, mode, runs[[mode]], 2L, history = earlier, execute = TRUE,
      transport = practice_transport)
    writeLines("Synthetic practice run", file.path(runs[[mode]], ".synthetic-example"))
  }

  # Generate the new study's synthetic questionnaire export after both forecasts are saved.
  responses <- do.call(rbind, lapply(names(study$conditions), function(id) {
    support <- pmin(5, c(2, 3, 3, 4, 4, 2) + startsWith(id, "benefits_"))
    data.frame(participant = paste(sub("_[^_]+$", "", id), 1:6, sep = "_"), condition = id,
      support = support, worry = c(6 - support[1:5], NA), accept = c(3, 3, 4, 4, NA, NA))
  }))
  survey <- file.path(directory, "new-study-responses.csv")
  write.csv(responses, survey, row.names = FALSE, na = "")
  for (run in runs) {
    counts <- composite_counts(survey, file.path(run, "target_counts.csv"), participant = "participant",
      targets = "condition", run = run, columns = c(support = "support", worry = "worry", accept = "accept"))
    evaluate_forecast(run, counts)
  }
  invisible(runs)
}
