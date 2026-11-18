# Run from the repository root with Rscript --vanilla tests/v9.R.
# Reference probabilities come from the frozen V9 implementation for new projects.
source("src/R/forecast.R")
ids <- c(paste0(rep(c("v1_", "v2_"), each = 3), c("high", "medium", "low")),
         paste0(rep(paste0("s", 1:4, "_"), each = 2), c("info", "control")))
pairs <- rbind(c(1,2), c(2,3), c(1,3), c(4,5), c(5,6), c(4,6),
               c(7,8), c(9,10), c(11,12), c(13,14))
contrasts <- do.call(rbind, lapply(seq_len(nrow(pairs)), function(i) {
  data.frame(contrast = paste0("c", i), condition = ids[pairs[i, ]],
             coefficient = c(1, -1), weight = 1)
}))
d <- v9_history_design(history_design(ids, 1:7, contrasts))
d$groups <- setNames(rep(1:6, c(3,3,2,2,2,2)), ids)
d$bank <- setNames(lapply(seq_along(ids), function(i) {
  l <- 1:7
  p <- t(vapply(1:8, function(j) (17*i + 23*j + 3*l*l + 7*i*j*l + i*l*l) %% 73 + 1, numeric(7)))
  p / rowSums(p)
}), ids)

earlier <- v9_history_design(history_design(c("info", "control"), 1:5))
counts <- list(info = c(0,2,5,6,2), control = c(3,4,0,2,1))
history <- v9_history_summary(earlier, lapply(counts, function(n) n / sum(n)))
ref <- read.csv("tests/v9_expected.csv")
stopifnot(identical(ref$condition, rep(ids, each = 7)))
for (mode in c("without", "with")) {
  p <- v9_probabilities(d, if (mode == "with") list(history) else list())
  stopifnot(max(abs(unlist(p, use.names = FALSE) - ref[[mode]])) < 1e-7)
}

# A distribution-only study can have a single condition and no contrasts.
one <- v9_history_design(history_design("single", 1:7))
one$groups <- c(single = 1L)
one$bank <- list(single = d$bank[[1]])
for (past in list(list(), list(history))) {
  p <- v9_probabilities(one, past)$single
  stopifnot(length(p) == 7, all(is.finite(p)), min(p) >= 0, abs(sum(p) - 1) < 1e-10)
}
message("V9 reference and distribution-only checks passed.")
