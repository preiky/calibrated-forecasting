# Source this script in R, or run it with Rscript, from the repository folder.
source("src/R/calibration.R")
source("src/R/plot.R")

write_output <- function(table, directory, name) {
  write.csv(table, file.path(directory, paste0(name, ".csv")), row.names = FALSE)
}

measure <- function(d, probabilities) {
  mu <- vapply(d$ids, function(id) sum(d$ratings[[id]] * probabilities[[id]]), 0.0)
  sd <- vapply(d$ids, function(id) {
    sqrt(sum(probabilities[[id]] * (d$ratings[[id]] - mu[id])^2))
  }, 0.0)
  list(means = mu, sds = sd, effects = drop(d$C %*% mu))
}

save_forecast <- function(d, p, out) {
  stopifnot(all(vapply(p, function(x) all(is.finite(x) & x >= 0) &&
                        abs(sum(x) - 1) < 1e-8, TRUE)))
  values <- measure(d, p)
  probabilities <- do.call(rbind, lapply(d$ids, function(id) {
    data.frame(condition = id, rating = d$ratings[[id]], probability = p[[id]])
  }))
  write_output(probabilities, out, "probabilities")
  conditions <- data.frame(condition = d$ids, mean = values$means, sd = values$sds)
  marginal_sd <- vapply(seq_len(nrow(d$C)), function(i) {
    sqrt(mean(values$sds[d$C[i, ] != 0]^2))
  }, 0.0)
  standardized <- values$effects / marginal_sd
  standardized[marginal_sd == 0] <- NA_real_
  contrasts <- data.frame(contrast = as.character(rownames(d$C)), forecast = values$effects,
                          marginal_sd = marginal_sd, standardized_effect = standardized)
  write_output(conditions, out, "conditions")
  write_output(contrasts, out, "contrasts")
  plot_forecast(d, p, conditions, contrasts, file.path(out, "forecast.png"))
  invisible(values)
}

open_output <- function(path) {
  if (file.exists(path) || !dir.create(path, recursive = TRUE, showWarnings = FALSE)) {
    stop("Choose a new output directory: ", path)
  }
}

score <- function(d, prediction, observed) {
  actual <- measure(d, observed)
  forecast <- measure(d, prediction)
  w1 <- vapply(d$ids, function(id) wasserstein(d$x[[id]], prediction[[id]], observed[[id]]), 0.0)
  spans <- vapply(seq_len(nrow(d$C)), function(i) {
    id <- d$ids[which(d$C[i, ] != 0)[1]]
    diff(range(d$ratings[[id]]))
  }, 0.0)
  distributions <- data.frame(condition = d$ids, forecast_mean = forecast$means,
                              observed_mean = actual$means, forecast_sd = forecast$sds,
                              observed_sd = actual$sds, w1_percent_span = 100 * w1)
  effects <- data.frame(contrast = as.character(rownames(d$C)), forecast = forecast$effects,
                        observed = actual$effects,
                        abs_error_percent_span = 100 * abs(forecast$effects - actual$effects) / spans)
  zero_error <- if (length(spans)) weighted.mean(100 * abs(actual$effects) / spans,
                                               d$contrast_weights) else NA_real_
  list(distributions = distributions, effects = effects, zero_error = zero_error,
       w1 = weighted.mean(distributions$w1_percent_span, d$target_weights),
       mae = if (length(spans)) weighted.mean(effects$abs_error_percent_span,
                                             d$contrast_weights) else NA_real_)
}

read_prediction <- function(path, d) {
  forecast <- read_table(path, c("condition", "rating", "probability"), "condition")
  stopifnot(setequal(forecast$condition, d$ids),
            !anyDuplicated(forecast[c("condition", "rating")]))
  setNames(lapply(d$ids, function(id) {
    rows <- forecast[forecast$condition == id, ]
    stopifnot(setequal(rows$rating, d$ratings[[id]]), all(rows$probability >= 0),
              abs(sum(rows$probability) - 1) < 1e-8)
    rows$probability[match(d$ratings[[id]], rows$rating)]
  }), d$ids)
}

run_forecast <- function(..., observed_sd = NULL) {
  args <- as.character(c(...))
  if (length(args) < 3L) {
    stop(paste("Use one of the following commands:",
               "without TARGET_DIR OUTPUT_DIR",
               "with TARGET_DIR OUTPUT_DIR [PROJECT_DIR COUNTS_CSV ...]",
               "evaluate TARGET_DIR OUTPUT_DIR FORECAST_CSV TARGET_COUNTS_CSV",
               sep = "\n"))
  }
  mode <- args[1]
  d <- load_design(args[2])
  out <- args[3]

  if (mode == "without" && length(args) == 3L) {
    result <- without_history(d)
    open_output(out)
    values <- save_forecast(d, result$probabilities, out)
    write_output(data.frame(start = result$start, sd_ratio = result$ratio), out, "selection")
    spans <- vapply(seq_len(nrow(d$C)), function(i) {
      diff(range(d$ratings[[d$ids[which(d$C[i, ] != 0)[1]]]]))
    }, 0.0)
    write_output(data.frame(contrast = as.character(rownames(d$C)), votes = result$agrees,
                            baseline = drop(d$C %*% result$anchor) * spans,
                            requested = result$requested * spans, achieved = values$effects),
                 out, "adjustments")
  } else if (mode == "with" && length(args) %% 2L == 1L) {
    directories <- args[seq_len((length(args) - 3L) / 2L) * 2L + 2L]
    count_files <- args[seq_len((length(args) - 3L) / 2L) * 2L + 3L]
    if (!is.null(observed_sd) && (!is.list(observed_sd) || length(observed_sd) != length(directories))) {
      stop("Supply one observed SD entry per historical project, using NULL for defaults.")
    }
    if (anyDuplicated(normalizePath(c(args[2], directories), mustWork = TRUE)) ||
        anyDuplicated(normalizePath(count_files, mustWork = TRUE))) {
      stop("Supply separate input directories and counts for each historical project.")
    }
    projects <- Map(function(directory, counts) {
      h <- load_design(directory)
      if (length(intersect(d$ids, h$ids))) stop("Target and historical condition IDs overlap.")
      list(design = h, observed = read_observed(counts, h))
    }, directories, count_files)
    if (!is.null(observed_sd)) {
      for (i in seq_along(projects)) {
        projects[[i]]$observed_sd <- normalize_observed_sd(observed_sd[[i]], projects[[i]]$design)
      }
    }
    fitted <- fit_external_history(projects)
    p <- with_history(d, fitted)
    open_output(out)
    save_forecast(d, p, out)
    weights <- data.frame(source = sources, weight = fitted$weights)
    if (fitted$groups) weights$historical_loss_percent_span <- fitted$loss
    write_output(weights, out, "weights")
    write_output(data.frame(historical_projects = fitted$projects, historical_groups = fitted$groups,
                            mean_bias = fitted$bias,
                            sd_ratio = fitted$ratio, contrast_gain = fitted$gain),
                 out, "corrections")
  } else if (mode == "evaluate" && length(args) == 5L) {
    prediction <- read_prediction(args[4], d)
    observed <- read_observed(args[5], d)
    result <- score(d, prediction, observed)
    baselines <- lapply(seq_along(direct_sources), function(j) lapply(d$bank, function(p) p[j, ]))
    names(baselines) <- direct_sources
    baselines$uniform <- lapply(d$x, function(x) rep(1 / length(x), length(x)))
    baselines <- c(list(calibrated = prediction), baselines)
    summary <- do.call(rbind, lapply(names(baselines), function(method) {
      scores <- score(d, baselines[[method]], observed)
      data.frame(method = method, w1_percent_span = scores$w1, mae_percent_span = scores$mae)
    }))
    summary <- rbind(summary, data.frame(method = "zero contrast", w1_percent_span = NA_real_,
                                         mae_percent_span = result$zero_error))
    open_output(out)
    write_output(result$distributions, out, "distribution_scores")
    write_output(result$effects, out, "contrast_scores")
    write_output(summary, out, "summary")
  } else {
    stop("Unknown command or wrong number of arguments")
  }
  message("Results saved in ", out, ".")
  invisible(out)
}

if (sys.nframe() == 0L) {
  do.call(run_forecast, as.list(commandArgs(trailingOnly = TRUE)))
}
