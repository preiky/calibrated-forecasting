# Source this file from the project folder, then call factorial_practice().
# Responses and forecast outputs are generated under work/.
source("src/R/practice.R")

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

