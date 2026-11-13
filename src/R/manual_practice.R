# Generate small local survey exports and reusable model runs for the walkthrough.
prepare_manual_practice <- function(directory = "work/manual-practice") {
  dir.create(directory, recursive = TRUE, showWarnings = FALSE)
  surveys <- file.path(directory, "surveys")
  dir.create(surveys, showWarnings = FALSE)
  write <- function(data, name) write.csv(data, file.path(surveys, name), row.names = FALSE, na = "")
  write(data.frame(group = rep(c("control", "message"), each = 6),
    rating = c(1, 2, 3, 3, 4, 4, 2, 3, 3, 4, 4, 5)), "earlier-between.csv")
  write(data.frame(Q1 = c(2, 3, 4, 5, 6), Q2 = c(1, 2, 4, 4, 6),
    Q3 = c(3, 4, 5, 5, 7)), "earlier-within.csv")
  write(data.frame(condition = rep(c("part_a_plain", "part_a_benefits"), each = 3),
    rating = c(2, 3, 4, 3, 4, 5), count = c(2, 3, 1, 1, 3, 2)), "part-a-counts.csv")
  part_b <- data.frame(participant = rep(paste0("p", 1:8), each = 2),
    condition = rep(rep(c("part_b_plain", "part_b_benefits"), each = 4), each = 2),
    item = rep(c("support", "accept"), 8), rating = c(2,3,3,3,4,3,4,4,3,3,4,3,4,4,5,4))
  write(part_b, "part-b-composite-long.csv")
  targets <- names(factorial_study()$conditions)
  held_out <- do.call(rbind, lapply(targets, function(id) {
    support <- pmin(5, c(2, 3, 3, 4, 4, 2) + startsWith(id, "benefits_"))
    data.frame(participant = paste(sub("_[^_]+$", "", id), 1:6, sep = "_"),
      condition = id, Q_support = support, Q_worry = c(6 - support[1:5], NA),
      Q_accept = c(3, 3, 4, 4, NA, NA))
  }))
  write(held_out, "new-study-after-forecast.csv")

  historical <- practice_studies()$earlier_within
  part <- function(id, a, b, composite = NULL) {
    conditions <- setNames(list(stimulus(a), stimulus(b)), paste0(id, c("_plain", "_benefits")))
    list(project_id = id, population = "Swedish adults",
      question = "Rate the municipal proposal.",
      ratings = if (is.null(composite)) 1:5 else composite_ratings(composite),
      anchors = "1 = Not at all; 5 = Very much",
      conditions = conditions, contrasts = compare_to_reference(names(conditions), names(conditions)[1]),
      composite = composite)
  }
  definitions <- list(
    "earlier-within-run" = historical,
    "part-a-run" = part("part_a", "Extend the public library hours.",
                       "Extend the public library hours. Consider the expected benefits."),
    "part-b-run" = part("part_b", "Add more bus routes.",
                       "Add more bus routes. Consider the expected benefits.",
                       composite_score(c(support = "How much do you support it?",
                                         accept = "How acceptable is it?"), 1:5)))
  local({
    previous <- if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) .GlobalEnv$.Random.seed
    on.exit(if (!is.null(previous)) assign(".Random.seed", previous, envir = .GlobalEnv) else
      if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) rm(".Random.seed", envir = .GlobalEnv))
    for (name in names(definitions)) {
      folder <- file.path(directory, name)
      if (file.exists(file.path(folder, "forecast", "probabilities.csv")) &&
          file.exists(file.path(folder, ".manual-practice"))) next
      if (dir.exists(folder)) stop("Move the incomplete practice folder aside and rerun: ", folder)
      set.seed(720)
      run_study(definitions[[name]], provider = "ollama", output = folder,
        participant_repeats = 2L, execute = TRUE, transport = practice_transport)
      writeLines("Offline practice", file.path(folder, ".manual-practice"))
    }
  })
  invisible(directory)
}
