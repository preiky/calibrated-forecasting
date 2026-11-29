# Source this file from the RStudio project root. Call run_practice() for the
# hiring example or factorial_practice() for the mixed design. Both run offline.
source("src/R/run_study_forecast.R")

practice_study <- function() {
  targets <- c("no_degree", "degree", "degree_reason")
  list(project_id = "hiring", population = "Residents of Sweden aged 18 to 85",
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

run_practice <- function(output = NULL, study = practice_study(),
                         provider = c("ollama", "openai")) {
  provider <- match.arg(provider)
  if (is.null(output)) output <- tempfile("practice-", tmpdir = "work")
  dir.create(dirname(output), recursive = TRUE, showWarnings = FALSE)
  if (file.exists(output)) stop("Choose a new practice folder.")
  dir.create(output)
  if (!requireNamespace("jsonlite", quietly = TRUE)) stop("Install jsonlite before running the example.")
  with_seed <- function() {
    previous <- if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) .GlobalEnv$.Random.seed
    on.exit(if (!is.null(previous)) assign(".Random.seed", previous, envir = .GlobalEnv) else
              if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE))
                rm(".Random.seed", envir = .GlobalEnv))
    set.seed(3812)
    run_study(study, provider = provider,
              output = file.path(output, "run"), participant_repeats = 8L,
              execute = TRUE, transport = practice_transport)
  }
  with_seed()
  writeLines("Synthetic practice run", file.path(output, "run", ".synthetic-example"))
  # A separate synthetic export for evaluation, created after the forecast is saved.
  responses <- do.call(rbind, lapply(names(study$conditions), function(id) {
    data.frame(condition = id, rating = quantile(study$ratings,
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

factorial_practice <- function(provider = c("ollama", "openai"),
                               directory = tempfile("factorial-", tmpdir = "work")) {
  provider <- match.arg(provider)
  if (file.exists(directory)) stop("Use a new practice output directory.")
  dir.create(directory, recursive = TRUE)
  study <- factorial_practice_study()
  run <- file.path(directory, "run")
  seed <- get0(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  on.exit(if (is.null(seed)) rm(".Random.seed", envir = .GlobalEnv) else
            assign(".Random.seed", seed, envir = .GlobalEnv), add = TRUE)
  set.seed(3812)
  run_study(study, provider, run, participant_repeats = 2L, execute = TRUE,
    transport = practice_transport)
  writeLines("Synthetic practice run", file.path(run, ".synthetic-example"))

  # Generate the synthetic evaluation responses after saving both forecasts.
  responses <- do.call(rbind, lapply(names(study$conditions), function(id) {
    support <- pmin(5, c(2, 3, 3, 4, 4, 2) + startsWith(id, "benefits_"))
    data.frame(participant = paste(sub("_[^_]+$", "", id), 1:6, sep = "_"), condition = id,
      support = support, worry = c(6 - support[1:5], NA), accept = c(3, 3, 4, 4, NA, NA))
  }))
  survey <- file.path(directory, "new-study-responses.csv")
  write.csv(responses, survey, row.names = FALSE, na = "")
  counts <- composite_counts(survey, file.path(run, "target_counts.csv"), participant = "participant",
    targets = "condition", run = run, columns = c(support = "support", worry = "worry", accept = "accept"))
  evaluate_forecast(run, counts)
  invisible(run)
}
