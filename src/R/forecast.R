# Source this script in R, or run it with Rscript, from the repository folder.
source("src/R/forecast_inputs.R")
source("src/R/plot.R")
source("src/R/calibrated_forecast.R")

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

equal_weight_forecast <- function(d) {
  lapply(d$bank, colMeans)
}

contrast_estimates <- function(d, values) {
  marginal_sd <- vapply(seq_len(nrow(d$C)), function(i) {
    sqrt(mean(values$sds[d$C[i, ] != 0]^2))
  }, 0.0)
  standardized <- values$effects / marginal_sd
  standardized[marginal_sd == 0] <- NA_real_
  data.frame(forecast = values$effects, marginal_sd = marginal_sd,
             standardized_effect = standardized)
}

save_forecast <- function(d, p, average, out) {
  stopifnot(all(vapply(p, function(x) all(is.finite(x) & x >= 0) &&
                        abs(sum(x) - 1) < 1e-8, TRUE)))
  values <- measure(d, p)
  average_values <- measure(d, average)
  probabilities <- do.call(rbind, lapply(d$ids, function(id) {
    data.frame(condition = id, rating = d$ratings[[id]], probability = p[[id]],
               equal_weight_probability = average[[id]])
  }))
  write_output(probabilities, out, "probabilities")
  conditions <- data.frame(condition = d$ids, mean = values$means, sd = values$sds,
                           equal_weight_mean = average_values$means, equal_weight_sd = average_values$sds)
  average_contrasts <- contrast_estimates(d, average_values)
  names(average_contrasts) <- paste0("equal_weight_", names(average_contrasts))
  contrasts <- data.frame(contrast = as.character(rownames(d$C)),
                          contrast_estimates(d, values), average_contrasts)
  write_output(conditions, out, "conditions")
  write_output(contrasts, out, "contrasts")
  plot_forecast(d, p, average, conditions, contrasts, file.path(out, "forecast.png"))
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

read_prediction <- function(path, d, column = "probability") {
  columns <- c("condition", "rating", "probability")
  if ("equal_weight_probability" %in% names(read.csv(path, nrows = 0L))) {
    columns <- c(columns, "equal_weight_probability")
  }
  forecast <- read_table(path, columns, "condition")
  stopifnot(setequal(forecast$condition, d$ids),
            !anyDuplicated(forecast[c("condition", "rating")]))
  setNames(lapply(d$ids, function(id) {
    rows <- forecast[forecast$condition == id, ]
    probability <- rows[[column]]
    stopifnot(setequal(rows$rating, d$ratings[[id]]), all(probability >= 0),
              abs(sum(probability) - 1) < 1e-8)
    probability[match(d$ratings[[id]], rows$rating)]
  }), d$ids)
}

run_forecast <- function(...) {
  args <- as.character(c(...))
  if (length(args) < 3L) {
    stop(paste("Use one of the following commands:",
               "calibrate TARGET_DIR OUTPUT_DIR",
               "evaluate TARGET_DIR OUTPUT_DIR FORECAST_CSV TARGET_COUNTS_CSV",
               sep = "\n"))
  }
  mode <- args[1]
  d <- load_design(args[2])
  out <- args[3]

  if (mode == "calibrate" && length(args) == 3L) {
    output <- calibrated_forecast_probabilities(d)
    open_output(out)
    save_forecast(d, output, equal_weight_forecast(d), out)
    write_output(data.frame(method = "Calibrated forecast",
                            comparison = "Equal-weight average", inputs = 8L), out, "calibration")
  } else if (mode == "evaluate" && length(args) == 5L) {
    prediction <- read_prediction(args[4], d)
    observed <- read_observed(args[5], d)
    result <- score(d, prediction, observed)
    columns <- names(read.csv(args[4], nrows = 0L))
    average <- if ("equal_weight_probability" %in% columns) {
      read_prediction(args[4], d, "equal_weight_probability")
    } else equal_weight_forecast(d)
    comparison <- score(d, average, observed)
    result$distributions$equal_weight_mean <- comparison$distributions$forecast_mean
    result$distributions$equal_weight_sd <- comparison$distributions$forecast_sd
    result$distributions$equal_weight_w1_percent_span <- comparison$distributions$w1_percent_span
    result$effects$equal_weight_forecast <- comparison$effects$forecast
    result$effects$equal_weight_abs_error_percent_span <- comparison$effects$abs_error_percent_span
    baselines <- lapply(seq_along(direct_sources), function(j) lapply(d$bank, function(p) p[j, ]))
    names(baselines) <- direct_sources
    baselines$uniform <- lapply(d$x, function(x) rep(1 / length(x), length(x)))
    baselines <- c(list("Calibrated forecast" = prediction, "Equal-weight average" = average), baselines)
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
