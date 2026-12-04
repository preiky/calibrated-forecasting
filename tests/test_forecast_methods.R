# Run from the repository root with Rscript --vanilla tests/test_forecast_methods.R.
# Reference probabilities come from the frozen calibration procedure for new projects.
source("src/R/forecast.R")
ids <- c(paste0(rep(c("v1_", "v2_"), each = 3), c("high", "medium", "low")),
         paste0(rep(paste0("s", 1:4, "_"), each = 2), c("info", "control")))
pairs <- rbind(c(1,2), c(2,3), c(1,3), c(4,5), c(5,6), c(4,6),
               c(7,8), c(9,10), c(11,12), c(13,14))
C <- matrix(0, nrow = nrow(pairs), ncol = length(ids),
            dimnames = list(paste0("c", seq_len(nrow(pairs))), ids))
C[cbind(seq_len(nrow(pairs)), pairs[, 1])] <- 1
C[cbind(seq_len(nrow(pairs)), pairs[, 2])] <- -1
d <- list(ids = ids, x = setNames(rep(list(seq(0, 1, length.out = 7)), length(ids)), ids),
          C = C, groups = setNames(rep(1:6, c(3,3,2,2,2,2)), ids))
d$bank <- setNames(lapply(seq_along(ids), function(i) {
  l <- 1:7
  p <- t(vapply(1:8, function(j) (17*i + 23*j + 3*l*l + 7*i*j*l + i*l*l) %% 73 + 1, numeric(7)))
  p / rowSums(p)
}), ids)

ref <- read.csv("tests/expected_calibrated_probabilities.csv")
stopifnot(identical(ref$condition, rep(ids, each = 7)))
p <- calibrated_forecast_probabilities(d)
stopifnot(max(abs(unlist(p, use.names = FALSE) - ref$calibrated)) < 1e-7)
average <- equal_weight_forecast(d)
for (id in ids) {
  expected <- Reduce(`+`, lapply(seq_len(8), function(i) d$bank[[id]][i, ])) / 8
  stopifnot(isTRUE(all.equal(average[[id]], expected)), abs(sum(average[[id]]) - 1) < 1e-10)
}

# A distribution-only study can have a single condition and no contrasts.
one <- list(ids = "single", x = list(single = d$x[[1]]), ratings = list(single = 1:7),
            C = matrix(0, 0, 1, dimnames = list(NULL, "single")), groups = c(single = 1L), bank = list(single = d$bank[[1]]))
p <- calibrated_forecast_probabilities(one)$single
stopifnot(length(p) == 7, all(is.finite(p)), min(p) >= 0, abs(sum(p) - 1) < 1e-10)
out <- tempfile()
dir.create(out)
save_forecast(one, list(single = p), equal_weight_forecast(one), out)
stopifnot(nrow(read.csv(file.path(out, "contrasts.csv"))) == 0,
          "equal_weight_probability" %in% names(read.csv(file.path(out, "probabilities.csv"))))
unlink(out, recursive = TRUE)
message("Frozen calibration, equal-weight averaging and distribution-only output checks passed.")
