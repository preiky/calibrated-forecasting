# A synthetic mixed factorial example for the Shiny walkthrough.
factorial_study <- function() {
  proposals <- c(parks = "Add more parks to make walking easier.",
                 transit = "Add more bus routes.",
                 paths = "Add more cycle paths.",
                 shade = "Plant street trees to provide shade.")
  items <- lapply(proposals, stimulus)
  items$parks <- stimulus(
    "Read the proposal card.\n\n[[IMAGE]]\n\nThe new park would be open to everyone.",
    "docs/assets/factorial-park-card.png",
    prior_text = "The proposal card described adding a public park to make walking easier.")
  sources <- c(council = "the local council", experts = "an independent expert panel",
               residents = "a residents' association")
  cells <- do.call(c, lapply(c("plain", "benefits"), function(frame) {
    do.call(c, lapply(names(sources), function(source) {
      introduction <- paste0("The proposal comes from ", sources[[source]], ".",
        if (frame == "benefits") " Consider the expected benefits for residents.")
      ordered_conditions(items, prefix = paste(frame, source, sep = "_"), introduction = introduction)
    }))
  }))
  labels <- names(cells)
  positive <- startsWith(labels, "benefits_")
  means <- function(label, keep) compare_mean_sets(label, labels[keep & positive], labels[keep & !positive])
  interaction <- setNames(c(rep(1/4, 4), rep(-1/4, 4), rep(-1/4, 4), rep(1/4, 4)),
    unlist(lapply(c("benefits_experts", "plain_experts", "benefits_council", "plain_council"),
      function(prefix) paste(prefix, names(items), sep = "_")), use.names = FALSE))
  scoring <- composite_score(
    c(support = "How much do you support this proposal?",
      worry = "How worried are you about this proposal?",
      accept = "How acceptable do you find this proposal?"),
    1:5, reverse = "worry", minimum = 2)
  list(project_id = "municipal_proposals",
    population = "Adults aged 18 to 85 living in Sweden",
    question = "Rate the proposal you have just seen.",
    anchors = "1 = Not at all; 5 = Very much",
    ratings = composite_ratings(scoring), composite = scoring, conditions = cells,
    contrasts = rbind(means("benefits_minus_plain", rep(TRUE, length(labels))),
      means("benefits_minus_plain_council", grepl("_council_", labels, fixed = TRUE)),
      planned_contrast("framing_by_source_experts_vs_council", interaction)))
}

factorial_example_args <- function(calibration, directory) {
  list(study = factorial_study(), provider = "ollama", calibration = calibration,
    participant_repeats = 2L,
    history = if (calibration == "with") practice_history(practice_studies(), directory))
}

# Share the real forecast engine, replacing only the external model responses.
run_factorial_example <- function(args, run) {
  withr_seed <- if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) .GlobalEnv$.Random.seed
  on.exit(if (!is.null(withr_seed)) assign(".Random.seed", withr_seed, envir = .GlobalEnv) else
    if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) rm(".Random.seed", envir = .GlobalEnv))
  set.seed(3812)
  do.call(run_study, c(args, list(output = run, execute = TRUE, transport = practice_transport)))
  writeLines("Synthetic factorial practice run", file.path(run, ".synthetic-example"))
  invisible(run)
}

# Generate held-out item responses only after completing the synthetic forecast.
evaluate_factorial_example <- function(run) {
  study <- readRDS(file.path(run, "study_plan.rds"))$target$study
  targets <- names(study$conditions)
  responses <- do.call(rbind, lapply(seq_along(targets), function(i) {
    code <- targets[i]
    score <- pmin(5, c(1, 2, 2, 3, 3, 3, 4, 4, 5) + startsWith(code, "benefits_"))
    data.frame(participant = paste(sub("_[^_]+$", "", code), seq_along(score), sep = "_"),
      target = code, support = score, worry = 6 - score,
      accept = c(2, 2, 3, 3, 4, 4, 5, NA, NA))
  }))
  responses$worry[seq(9, nrow(responses), by = 9)] <- NA
  folder <- tempfile("synthetic-evaluation-", tmpdir = run)
  counts <- composite_counts(responses, file.path(folder, "observed_counts.csv"),
    "participant", "target", run = run, columns = c(support = "support", worry = "worry", accept = "accept"))
  results <- evaluate_forecast(run, counts, output = file.path(folder, "scores"))
  list(summary = read.csv(file.path(results, "summary.csv")), excluded = sum(attr(counts, "excluded")))
}

factorial_orders <- function() {
  ids <- c("parks", "transit", "paths", "shade")
  d <- counterbalance_items(ids)
  data.frame(Order = unique(d$order), Sequence = vapply(split(d$item, d$order), paste, "", collapse = " > "),
             Share = paste0(100 * d$weight[!duplicated(d$order)], "%"), row.names = NULL)
}
