# Create blank spreadsheet templates for a study.
source("src/R/calibration.R", local = TRUE)

validate_scale <- function(conditions, ratings) {
  if (!is.character(conditions) || !length(conditions) || anyNA(conditions) ||
      any(!nzchar(trimws(conditions))) || anyDuplicated(conditions)) {
    stop("Enter unique condition IDs, such as c('control', 'treatment').")
  }
  if (!is.numeric(ratings) || length(ratings) < 2L || any(!is.finite(ratings)) ||
      anyDuplicated(ratings)) {
    stop("Enter at least two distinct numeric ratings, such as 1:5.")
  }
}

make_study_templates <- function(directory, conditions, ratings) {
  validate_scale(conditions, ratings)
  if (file.exists(directory) || !dir.create(directory, recursive = TRUE)) {
    stop("Choose a new folder for your templates: ", directory)
  }
  n <- length(conditions)
  design <- data.frame(condition = conditions, weight = rep(1 / n, n))
  contrasts <- if (n == 2L) {
    data.frame(contrast = "second_minus_first", condition = conditions,
               coefficient = c(-1, 1), weight = 1)
  } else {
    data.frame(contrast = character(), condition = character(),
               coefficient = numeric(), weight = numeric())
  }
  direct <- expand.grid(rating = sort(ratings), source = direct_sources,
                        condition = conditions, stringsAsFactors = FALSE)
  direct$probability <- NA_real_
  moments <- data.frame(condition = conditions, mean = NA_real_, sd = NA_real_, weight = 1)
  tables <- list(conditions = design, contrasts = contrasts,
                 direct = direct[c("condition", "source", "rating", "probability")],
                 moments = moments)
  for (name in names(tables)) {
    write.csv(tables[[name]], file.path(directory, paste0(name, ".csv")),
              row.names = FALSE, na = "")
  }
  message("Templates saved in ", directory, ".")
  invisible(directory)
}

make_counts_template <- function(path, conditions, ratings) {
  validate_scale(conditions, ratings)
  if (file.exists(path)) stop("Choose a new file for the counts template: ", path)
  counts <- data.frame(condition = rep(conditions, each = length(ratings)),
                       rating = rep(sort(ratings), length(conditions)), count = NA_integer_)
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  write.csv(counts, path, row.names = FALSE, na = "")
  message("Counts template saved to ", path, ".")
  invisible(path)
}
