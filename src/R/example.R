# Create a small synthetic study locally. Run from the repository folder in R.
make_example <- function(directory = "work/demo") {
  if (file.exists(directory)) {
    stop("This folder already exists. Choose a new name, for example work/demo2.")
  }

  target <- file.path(directory, "target")
  history <- file.path(directory, "history")
  dir.create(target, recursive = TRUE)
  dir.create(history)
  ratings <- 1:5
  sources <- c("G.P", "G.R", "D.A", "G.A", "D.P", "D.R")
  source_shift <- setNames(c(0.03, -0.10, 0.09, -0.16, -0.04, 0.13), sources)

  write_design <- function(folder, ids, centers, labels) {
    write.csv(data.frame(condition = ids, weight = rep(1 / length(ids), length(ids))),
              file.path(folder, "conditions.csv"), row.names = FALSE)
    write.csv(data.frame(contrast = rep(labels, each = 2), condition = ids,
                         coefficient = rep(c(-1, 1), length(labels)),
                         weight = rep(1 / length(labels), length(ids))),
              file.path(folder, "contrasts.csv"), row.names = FALSE)
    direct <- expand.grid(rating = ratings, source = sources, condition = ids,
                          stringsAsFactors = FALSE)
    center <- centers[match(direct$condition, ids)]
    probability <- (center - 1) / 4 + source_shift[direct$source]
    direct$probability <- dbinom(direct$rating - 1, 4, probability)
    write.csv(direct[c("condition", "source", "rating", "probability")],
              file.path(folder, "direct.csv"), row.names = FALSE)
    write.csv(data.frame(condition = ids, mean = centers + 0.10, sd = 1,
                         weight = 1), file.path(folder, "moments.csv"), row.names = FALSE)
  }

  write_counts <- function(path, ids, counts) {
    write.csv(data.frame(condition = rep(ids, each = length(ratings)),
                         rating = rep(ratings, length(ids)), count = counts),
              path, row.names = FALSE)
  }

  target_ids <- c("brief", "detailed")
  history_ids <- c("task1_brief", "task1_detailed", "task2_brief", "task2_detailed")
  write_design(target, target_ids, c(2.5, 3.4), "detailed_minus_brief")
  write_design(history, history_ids, c(2.4, 3.3, 2.6, 3.5),
               c("task1_detailed_minus_brief", "task2_detailed_minus_brief"))
  write_counts(file.path(directory, "history_counts.csv"), history_ids,
               c(14, 30, 32, 18, 6, 3, 11, 28, 39, 19,
                 8, 26, 36, 24, 6, 2, 8, 23, 42, 25))
  write_counts(file.path(directory, "target_counts.csv"), target_ids,
               c(12, 28, 34, 20, 6, 2, 9, 23, 40, 26))

  message("Synthetic example created in ", directory, ".")
  invisible(directory)
}
