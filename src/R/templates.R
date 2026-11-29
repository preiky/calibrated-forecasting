# Create blank spreadsheet templates for a study.
source("src/R/forecast_inputs.R", local = TRUE)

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

# Turn a complete set of model responses into aligned probability and moment rows.
model_output_tables <- function(ratings, condition, D.A, G.A, D.R, G.R, D.P, G.P,
                                forecast_mean, forecast_sd) {
  normalize <- function(x, label, upper) {
    if (!is.numeric(x) || length(x) != length(ratings) || any(!is.finite(x)) ||
        any(x < 0 | x > upper) || sum(x) <= 0) {
      stop(label, " needs one value per allowed rating, from 0 to ", upper, ".")
    }
    if (!is.null(names(x))) {
      keys <- suppressWarnings(as.numeric(names(x)))
      if (anyDuplicated(keys) || !setequal(keys, ratings)) {
        stop(label, " must use each allowed rating exactly once.")
      }
      x <- x[match(ratings, keys)]
    }
    total <- sum(x)
    if (abs(total / upper - 1) > 0.02) {
      warning(label, " sums to ", signif(total, 4), " rather than ", upper,
              ". Check the copied values. R will normalize the supplied vector.",
              call. = FALSE)
    }
    x / total
  }
  if (!is.numeric(G.A) || !length(G.A) || any(!G.A %in% ratings)) {
    stop("G.A needs the individual ratings returned by the participant prompt.")
  }
  if (!is.numeric(forecast_mean) || length(forecast_mean) != 1L ||
      !is.finite(forecast_mean) || forecast_mean < min(ratings) || forecast_mean > max(ratings) ||
      !is.numeric(forecast_sd) || length(forecast_sd) != 1L ||
      !is.finite(forecast_sd) || forecast_sd < 0) {
    stop("Enter a mean within the scale and a nonnegative SD in the original rating units.")
  }
  vectors <- list(D.A = normalize(D.A, "D.A", 1),
                  G.A = tabulate(match(G.A, ratings), nbins = length(ratings)) / length(G.A),
                  D.R = normalize(D.R, "D.R", 1), G.R = normalize(G.R, "G.R", 100),
                  D.P = normalize(D.P, "D.P", 1), G.P = normalize(G.P, "G.P", 100))
  list(direct = data.frame(condition = condition, source = rep(names(vectors), each = length(ratings)),
                           rating = ratings, probability = unlist(vectors, use.names = FALSE)),
       moments = data.frame(condition = condition, mean = forecast_mean, sd = forecast_sd, weight = 1))
}

# Enter one condition's model outputs. Direct vectors follow the rating order in the template.
save_model_outputs <- function(directory, condition, D.A, G.A, D.R, G.R,
                               D.P, G.P, forecast_mean, forecast_sd) {
  direct_path <- file.path(directory, "direct.csv")
  moments_path <- file.path(directory, "moments.csv")
  direct <- read.csv(direct_path, colClasses = c("character", "character", "numeric", "numeric"))
  moments <- read.csv(moments_path, colClasses = c("character", "numeric", "numeric", "numeric"))
  rows <- which(direct$condition == condition)
  moment_row <- which(moments$condition == condition)
  if (!length(rows) || length(moment_row) != 1L) {
    stop("Use an exact condition ID from the templates and one moments row per condition.")
  }
  ratings <- sort(unique(direct$rating[rows]))
  tables <- model_output_tables(ratings, condition, D.A, G.A, D.R, G.R, D.P, G.P,
                               forecast_mean, forecast_sd)
  for (source in unique(tables$direct$source)) {
    selected <- rows[direct$source[rows] == source]
    if (length(selected) != length(ratings) || !setequal(direct$rating[selected], ratings)) {
      stop("Missing or duplicated rating in the ", source, " template for ", condition, ".")
    }
    p <- tables$direct$probability[tables$direct$source == source]
    direct$probability[selected] <- p[match(direct$rating[selected], ratings)]
  }
  moments$mean[moment_row] <- forecast_mean
  moments$sd[moment_row] <- forecast_sd
  write.csv(direct, direct_path, row.names = FALSE, na = "")
  write.csv(moments, moments_path, row.names = FALSE, na = "")
  message("Model outputs saved for ", condition, ".")
  invisible(directory)
}
