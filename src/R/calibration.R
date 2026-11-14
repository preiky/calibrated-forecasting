# Shared calibration calculations for ordered numeric ratings.

direct_sources <- c("G.P", "G.R", "D.A", "G.A", "D.P", "D.R")
sources <- c(direct_sources, "normal", "maximum_entropy")

clip <- function(x, lo = 0, hi = 1) pmax(lo, pmin(hi, x))

read_table <- function(path, columns, text = character()) {
  header <- names(read.csv(path, nrows = 0, check.names = FALSE))
  if (!identical(header, columns)) {
    stop(path, " must have these columns in order: ", paste(columns, collapse = ", "))
  }
  d <- read.csv(path, colClasses = ifelse(columns %in% text, "character", "numeric"),
                check.names = FALSE, na.strings = "", encoding = "UTF-8")
  for (name in columns) {
    values <- d[[name]]
    if (anyNA(values) || (is.numeric(values) && any(!is.finite(values))) ||
        (is.character(values) && any(!nzchar(trimws(values))))) {
      stop("Missing or invalid value in ", path, ": ", name)
    }
  }
  d
}

put_mass <- function(x, p, moved) {
  moved <- clip(moved, x[1], tail(x, 1))
  lower <- findInterval(moved, x, all.inside = TRUE)
  fraction <- (moved - x[lower]) / (x[lower + 1L] - x[lower])
  vapply(seq_along(x), function(i) {
    sum(p[lower == i] * (1 - fraction[lower == i])) +
      sum(p[lower + 1L == i] * fraction[lower + 1L == i])
  }, 0.0)
}

reconstruct <- function(x, mean, sd) {
  if (mean < 0 || mean > 1 || sd < 0) stop("Mean or SD outside the ordered scale")
  bounds <- c(0, (head(x, -1) + tail(x, -1)) / 2, 1)
  if (sd == 0) {
    normal <- as.numeric(seq_along(x) == findInterval(mean, bounds, all.inside = TRUE))
  } else {
    z <- (bounds - mean) / sd
    # Use the nearer tail to retain precision in bins far from the mean.
    a <- head(z, -1)
    b <- tail(z, -1)
    normal <- ifelse(a >= 0, pnorm(a, lower.tail = FALSE) - pnorm(b, lower.tail = FALSE),
                     pnorm(b) - pnorm(a))
    if (sum(normal) == 0) {
      normal <- as.numeric(seq_along(x) == findInterval(mean, bounds, all.inside = TRUE))
    }
    normal <- normal / sum(normal)
  }
  narrow <- put_mass(x, 1, mean)
  wide <- numeric(length(x))
  wide[c(1, length(x))] <- c(1 - mean, mean)
  min_var <- sum(narrow * (x - mean)^2)
  max_var <- mean * (1 - mean)
  variance <- clip(sd^2, min_var, max_var)
  if (variance <= min_var + 1e-12) return(rbind(normal, narrow))
  if (variance >= max_var - 1e-12) return(rbind(normal, wide))

  features <- cbind(x - mean, (x - mean)^2 - variance)
  distribution <- function(theta) {
    eta <- drop(features %*% theta)
    prob <- exp(eta - max(eta))
    prob / sum(prob)
  }
  loss <- function(theta) {
    eta <- drop(features %*% theta)
    max(eta) + log(sum(exp(eta - max(eta))))
  }
  gradient <- function(theta) drop(crossprod(features, distribution(theta)))
  fit <- optim(c(0, 0), loss, gradient, method = "BFGS",
               control = list(reltol = 1e-15, maxit = 5000))
  theta <- fit$par
  # Polish the moment residuals with the covariance Hessian.
  for (iteration in seq_len(12)) {
    p <- distribution(theta)
    residual <- gradient(theta)
    if (max(abs(residual)) < 1e-10) break
    covariance <- crossprod(features, features * p) - tcrossprod(residual)
    step <- tryCatch(drop(solve(covariance, residual)), error = function(e) NULL)
    if (is.null(step)) break
    for (fraction in 2^-(0:20)) {
      candidate <- theta - fraction * step
      if (sum(gradient(candidate)^2) < sum(residual^2)) {
        theta <- candidate
        break
      }
    }
  }
  if (max(abs(gradient(theta))) > 1e-7) stop("Maximum-entropy moment fit did not converge")
  rbind(normal, distribution(theta))
}

load_design <- function(directory) {
  read <- function(name, columns, chars) read_table(file.path(directory, name), columns, chars)
  conditions <- read("conditions.csv", c("condition", "weight"), "condition")
  stopifnot(nrow(conditions) > 0, !anyDuplicated(conditions$condition), all(conditions$weight > 0))
  ids <- conditions$condition
  d <- read("direct.csv", c("condition", "source", "rating", "probability"),
            c("condition", "source"))
  stopifnot(setequal(d$condition, ids), setequal(d$source, direct_sources),
            !anyDuplicated(d[c("condition", "source", "rating")]), all(d$probability >= 0))
  moment_file <- file.path(directory, "moments.csv")
  reconstruction_file <- file.path(directory, "reconstructed.csv")
  if (file.exists(moment_file) == file.exists(reconstruction_file)) {
    stop("Supply exactly one of moments.csv and reconstructed.csv")
  }
  if (file.exists(moment_file)) {
    m <- read("moments.csv", c("condition", "mean", "sd", "weight"), "condition")
    stopifnot(setequal(m$condition, ids), all(m$sd >= 0), all(m$weight > 0))
  } else {
    r <- read("reconstructed.csv", c("condition", "source", "rating", "probability"),
              c("condition", "source"))
    stopifnot(setequal(r$condition, ids), setequal(r$source, tail(sources, 2)),
              !anyDuplicated(r[c("condition", "source", "rating")]), all(r$probability >= 0))
    d <- rbind(d, r)
  }

  ratings <- x <- bank <- setNames(vector("list", length(ids)), ids)
  for (id in ids) {
    target <- d[d$condition == id, ]
    ratings[[id]] <- values <- sort(unique(target$rating))
    stopifnot(length(values) >= 2, is.finite(diff(range(values))))
    span <- diff(range(values))
    x[[id]] <- (values - min(values)) / span
    probabilities <- function(source) {
      rows <- target[target$source == source, ]
      if (!setequal(rows$rating, values) || abs(sum(rows$probability) - 1) > 1e-8) {
        stop("Expected one normalized vector for ", id, " / ", source)
      }
      p <- rows$probability[match(values, rows$rating)]
      p / sum(p)
    }
    if (file.exists(moment_file)) {
      bank[[id]] <- t(vapply(direct_sources, probabilities, numeric(length(values))))
      moments <- m[m$condition == id, ]
      reconstructions <- lapply(seq_len(nrow(moments)), function(i) {
        reconstruct(x[[id]], (moments$mean[i] - min(values)) / span, moments$sd[i] / span)
      })
      weights <- moments$weight / sum(moments$weight)
      bank[[id]] <- rbind(bank[[id]], Reduce(`+`, Map(`*`, reconstructions, weights)))
      rownames(bank[[id]]) <- sources
    } else {
      bank[[id]] <- t(vapply(sources, probabilities, numeric(length(values))))
    }
  }

  comparisons <- read("contrasts.csv", c("contrast", "condition", "coefficient", "weight"),
                      c("contrast", "condition"))
  labels <- unique(comparisons$contrast)
  C <- matrix(0, length(labels), length(ids), dimnames = list(labels, ids))
  contrast_weights <- setNames(numeric(length(labels)), labels)
  groups <- setNames(seq_along(ids), ids)
  stopifnot(all(comparisons$condition %in% ids), all(comparisons$weight > 0),
            !anyDuplicated(comparisons[c("contrast", "condition")]))
  for (label in labels) {
    rows <- comparisons[comparisons$contrast == label & comparisons$coefficient != 0, ]
    stopifnot(nrow(rows) >= 2, abs(sum(rows$coefficient)) < 1e-10,
              length(unique(rows$weight)) == 1L)
    contrast_ids <- rows$condition
    if (!all(vapply(ratings[contrast_ids], identical, TRUE, ratings[[contrast_ids[1]]]))) {
      stop("Conditions in contrast ", label, " need the same ordered scale")
    }
    C[label, contrast_ids] <- rows$coefficient
    contrast_weights[label] <- rows$weight[1]
    groups[groups %in% groups[contrast_ids]] <- groups[contrast_ids[1]]
  }
  list(ids = ids, x = x, ratings = ratings, bank = bank, C = C, groups = groups,
       target_weights = conditions$weight, contrast_weights = contrast_weights)
}

source_means <- function(d) {
  t(vapply(d$ids, function(id) drop(d$bank[[id]] %*% d$x[[id]]), numeric(8)))
}

group_center <- function(values, groups) ave(values, groups, FUN = mean)

transport <- function(x, p, goal) {
  if (abs(sum(x * p) - goal) < 1e-12) return(p)
  lo <- -1
  hi <- 1
  for (iteration in seq_len(44)) {
    mid <- (lo + hi) / 2
    if (sum(p * clip(x + mid)) < goal) lo <- mid else hi <- mid
  }
  put_mass(x, p, x + (lo + hi) / 2)
}

without_history <- function(d) {
  mu <- source_means(d)
  sd <- t(vapply(d$ids, function(id) {
    p <- d$bank[[id]]
    x <- d$x[[id]]
    center <- drop(p %*% x)
    sqrt(pmax(0, drop(p %*% x^2) - center^2))
  }, numeric(8)))
  ratio <- mean(sd[, 4]) / max(mean(sd[, 1]), 1e-12)
  start <- if (ratio < 0.60) 1L else 3L
  effects <- d$C %*% mu
  baseline <- effects[, start]
  agrees <- rowSums(sign(effects) == sign(baseline))
  change <- baseline * ifelse(agrees >= 7, 0.10, -0.05)

  shift <- numeric(length(d$ids))
  if (length(change)) {
    weight <- sqrt(d$contrast_weights / sum(d$contrast_weights))
    decomposition <- svd(d$C * weight)
    keep <- decomposition$d > max(decomposition$d) * 1e-10
    shift <- drop(decomposition$v[, keep, drop = FALSE] %*%
                    (crossprod(decomposition$u[, keep, drop = FALSE], weight * change) /
                       decomposition$d[keep]))
  }
  shift <- shift - group_center(shift, d$groups)
  anchor <- mu[, start]
  center <- group_center(anchor, d$groups)
  delta <- anchor - center + shift
  limit <- rep(1, length(delta))
  limit[delta > 0] <- pmin(1, (1 - center[delta > 0]) / delta[delta > 0])
  limit[delta < 0] <- pmin(1, center[delta < 0] / -delta[delta < 0])
  goal <- clip(center + ave(limit, d$groups, FUN = min) * delta)
  probabilities <- setNames(lapply(seq_along(d$ids), function(i) {
    id <- d$ids[i]
    0.75 * transport(d$x[[id]], d$bank[[id]][start, ], goal[i]) +
      0.25 * transport(d$x[[id]], d$bank[[id]][8, ], goal[i])
  }), d$ids)
  list(probabilities = probabilities, ratio = ratio, start = sources[start],
       agrees = agrees, anchor = anchor, requested = baseline + change, goal = goal)
}

read_observed <- function(path, d) {
  observed <- read_table(path, c("condition", "rating", "count"), "condition")
  missing <- setdiff(d$ids, observed$condition)
  unexpected <- setdiff(observed$condition, d$ids)
  if (length(missing) || length(unexpected)) {
    stop("The observed counts must match the forecast targets.",
         if (length(missing)) paste0(" Missing: ", paste(missing, collapse = ", "), "."),
         if (length(unexpected)) paste0(" Unexpected: ", paste(unexpected, collapse = ", "), "."))
  }
  if (any(observed$count < 0 | observed$count != floor(observed$count))) {
    stop("Observed counts must be nonnegative whole numbers.")
  }
  if (anyDuplicated(observed[c("condition", "rating")])) {
    stop("Supply at most one count per forecast target and rating.")
  }
  setNames(lapply(d$ids, function(id) {
    rows <- observed[observed$condition == id, ]
    if (!all(rows$rating %in% d$ratings[[id]]) || sum(rows$count) <= 0) {
      stop("Check the rating scale and supply at least one observed response for ", id, ".")
    }
    count <- numeric(length(d$x[[id]]))
    count[match(rows$rating, d$ratings[[id]])] <- rows$count
    count / sum(count)
  }), d$ids)
}

wasserstein <- function(x, a, b) sum(diff(x) * abs(head(cumsum(a - b), -1)))

normalize_observed_sd <- function(sd, design) {
  if (is.null(sd)) return(NULL)
  if (!is.numeric(sd) || !length(sd) || is.null(names(sd)) || anyDuplicated(names(sd)) ||
      !all(names(sd) %in% design$ids) || any(!is.finite(sd) | sd < 0)) {
    stop("Supply observed SDs as nonnegative finite values named by historical target ID.")
  }
  spans <- vapply(design$ratings[design$ids], function(x) diff(range(x)), 0.0)
  sd / unname(spans[match(names(sd), design$ids)])
}

# Pool whole historical projects while retaining relative weights inside each project.
fit_external_history <- function(projects) {
  if (!length(projects)) return(fit_history())
  designs <- lapply(projects, function(project) project$design)
  names_in_project <- lapply(seq_along(designs), function(i) {
    paste0(i, ":", designs[[i]]$ids)
  })
  ids <- unlist(names_in_project, use.names = FALSE)
  pool <- function(field) {
    setNames(unlist(lapply(designs, function(d) unname(d[[field]])),
                    recursive = FALSE), ids)
  }
  observed <- setNames(unlist(lapply(projects, function(p) unname(p$observed)),
                              recursive = FALSE), ids)
  sd_overrides <- unlist(lapply(seq_along(projects), function(i) {
    sd <- projects[[i]]$observed_sd
    if (!is.null(sd)) setNames(sd, paste0(i, ":", names(sd)))
  }))
  groups <- unlist(lapply(seq_along(designs), function(i) {
    paste0(i, ":", designs[[i]]$groups)
  }), use.names = FALSE)
  unit_weights <- function(field) unlist(lapply(designs, function(d) {
    w <- d[[field]]
    w / sum(w)
  }), use.names = FALSE)

  n_contrasts <- vapply(designs, function(d) nrow(d$C), 0L)
  C <- matrix(0, nrow = sum(n_contrasts), ncol = length(ids),
              dimnames = list(NULL, ids))
  offset <- cumsum(c(0, n_contrasts))
  for (i in seq_along(designs)) {
    C[offset[i] + seq_len(n_contrasts[i]), names_in_project[[i]]] <- designs[[i]]$C
  }
  fitted <- fit_history(list(ids = ids, x = pool("x"), bank = pool("bank"),
                             groups = groups, C = C,
                             target_weights = unit_weights("target_weights"),
                             contrast_weights = unit_weights("contrast_weights")),
                        observed, sd_overrides)
  fitted$projects <- length(projects)
  fitted
}

fit_history <- function(h = NULL, observed = NULL, observed_sd = NULL) {
  weights <- setNames(rep(1 / 8, 8), sources)
  if (is.null(h)) return(list(weights = weights, bias = 0, ratio = 1, gain = 1, groups = 0L, projects = 0L))
  group_count <- length(unique(h$groups))
  means <- source_means(h)
  human_mean <- vapply(h$ids, function(id) sum(observed[[id]] * h$x[[id]]), 0.0)
  human_sd <- vapply(seq_along(h$ids), function(i) {
    id <- h$ids[i]
    sqrt(sum(observed[[id]] * (h$x[[id]] - human_mean[i])^2))
  }, 0.0)
  if (length(observed_sd)) human_sd[match(names(observed_sd), h$ids)] <- observed_sd
  w1 <- vapply(seq_along(sources), function(j) {
    target <- vapply(h$ids, function(id) {
      wasserstein(h$x[[id]], h$bank[[id]][j, ], observed[[id]])
    }, 0.0)
    100 * weighted.mean(target, h$target_weights)
  }, 0.0)
  raw_human <- drop(h$C %*% human_mean)
  raw <- h$C %*% means
  loss <- w1
  if (length(raw_human)) {
    mae <- apply(abs(raw - raw_human), 2, weighted.mean, w = h$contrast_weights) * 100
    loss <- (w1 + mae) / 2
  }
  logits <- -(group_count / (group_count + 10)) * loss / 0.5
  weights[] <- exp(logits - max(logits)) / sum(exp(logits - max(logits)))
  mixture_mean <- drop(means %*% weights)
  mixture_sd <- vapply(seq_along(h$ids), function(i) {
    id <- h$ids[i]
    p <- drop(weights %*% h$bank[[id]])
    sqrt(sum(p * (h$x[[id]] - mixture_mean[i])^2))
  }, 0.0)
  bias <- clip(weighted.mean(human_mean - mixture_mean, h$target_weights), -0.2, 0.2)
  ratio <- clip(weighted.mean(human_sd, h$target_weights) /
                  max(weighted.mean(mixture_sd, h$target_weights), 0.025), 0.5, 2)
  raw_mixture <- drop(raw %*% weights)
  contrast_weights <- 100 * h$contrast_weights
  denominator <- sum(contrast_weights * raw_mixture^2)
  gain <- if (denominator > 1e-5) {
    clip(sum(contrast_weights * raw_mixture * raw_human) / denominator, 0.5, 2)
  } else 1
  list(weights = weights, bias = bias, ratio = ratio, gain = gain, groups = group_count,
       loss = loss)
}

with_history <- function(d, fit) {
  mixture <- lapply(d$bank, function(p) drop(fit$weights %*% p))
  mu <- vapply(d$ids, function(id) sum(mixture[[id]] * d$x[[id]]), 0.0)
  location <- mu + 0.5 * fit$bias + 0.5 * (fit$gain - 1) * (mu - group_center(mu, d$groups))
  factor <- 1 + 0.5 * (fit$ratio - 1)
  setNames(lapply(seq_along(d$ids), function(i) {
    id <- d$ids[i]
    put_mass(d$x[[id]], mixture[[id]], location[i] + factor * (d$x[[id]] - mu[i]))
  }), d$ids)
}
