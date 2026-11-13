# A composite is scored within each participant and forecast target.
composite_score <- function(items, scale, method = c("mean", "sum"),
                            reverse = character(), minimum = length(items)) {
  method <- match.arg(method)
  design_ids(names(items), "composite item IDs")
  if (!is.character(items) || length(items) < 2L || anyNA(items) ||
      any(!nzchar(trimws(items))) || any(grepl("<[^>]+>|\\[\\[IMAGE\\]\\]", items))) {
    stop("Enter at least two named item questions without placeholders or image markers.")
  }
  if (!is.numeric(scale) || length(scale) < 2L || any(!is.finite(scale)) ||
      any(scale != floor(scale)) || any(diff(scale) != 1)) {
    stop("Use a common consecutive integer item scale, such as 1:5.")
  }
  if (anyNA(reverse) || anyDuplicated(reverse) || !all(reverse %in% names(items))) {
    stop("Reverse-keyed IDs must match the composite item IDs.")
  }
  if (!is.numeric(minimum) || length(minimum) != 1L || !is.finite(minimum) ||
      minimum != floor(minimum) || minimum < 1L || minimum > length(items)) {
    stop("Minimum answered must be between one and the number of items.")
  }
  if (method == "sum" && minimum != length(items)) {
    stop("A sum score requires all items. Use a mean for partially answered forms.")
  }
  list(items = items, scale = scale, method = method, reverse = reverse,
       minimum = as.integer(minimum))
}

composite_ratings <- function(spec) {
  n <- length(spec$items)
  lo <- min(spec$scale)
  hi <- max(spec$scale)
  # Even the complete-case score alone needs this many options.
  if (n * (hi - lo) + 1 > 10000 || max(abs(c(lo, hi))) * n > 1e12) {
    stop("This composite requires too many or overly large score values. Check the item scale and scoring rule.")
  }
  if (spec$method == "sum") return(seq(n * lo, n * hi))
  out <- numeric()
  for (k in seq.int(n, spec$minimum)) {
    out <- unique(c(out, signif(seq(k * lo, k * hi) / k, 15L)))
    if (length(out) > 10000L) stop("This composite requires too many distinct score values.")
  }
  sort(out)
}

study_question <- function(study, condition) {
  question <- if (is.null(condition$question)) study$question else condition$question
  composite_question(question, study$composite, study_anchors(study))
}

study_anchors <- function(study, composite = FALSE) {
  if (is.null(study$anchors) || (composite && !is.null(study$composite))) "" else study$anchors
}

composite_question <- function(question, spec, anchors = "") {
  if (is.null(spec)) return(question)
  lo <- min(spec$scale)
  hi <- max(spec$scale)
  lines <- paste0(names(spec$items), ": ", spec$items)
  scoring <- c(
    paste0("Rate each of these items on the integer scale ", lo, " to ", hi, "."),
    if (nzchar(anchors)) paste("Individual item scale labels:", anchors),
    lines,
    if (length(spec$reverse)) paste0("Reverse-score ", paste(spec$reverse, collapse = ", "),
                                    " using ", lo + hi, " minus the item rating."),
    if (spec$method == "sum") "Add the item ratings after scoring. Require every item."
    else paste0("Average the answered item ratings after scoring. Require at least ", spec$minimum,
                " of ", length(spec$items), " answers. Condition on meeting that requirement."),
    "Forecast the resulting score for a person, using the allowed composite values below."
  )
  paste(c(question, scoring), collapse = "\n")
}

# wide: one row per participant and forecast target (group, condition, or both).
score_composite_export <- function(data, spec, columns, participant, targets) {
  data <- response_table(data)
  if (anyDuplicated(names(columns)) || !setequal(names(columns), names(spec$items))) {
    stop("Map every composite item to one rating column using its item ID.")
  }
  columns <- columns[names(spec$items)]
  if (length(participant) != 1L || !length(targets)) stop("Select the participant and target columns.")
  response_columns(data, c(participant, targets, unname(columns)))
  keys <- as.data.frame(lapply(data[c(participant, targets)], function(x) trimws(as.character(x))))
  if (anyNA(keys) || any(vapply(keys, function(x) any(!nzchar(x)), TRUE))) {
    stop("Participant and target IDs cannot be empty.")
  }
  if (anyDuplicated(keys)) stop("Use one row per participant and forecast target.")
  values <- vapply(unname(columns), function(column) {
    x <- trimws(as.character(data[[column]]))
    missing <- is.na(x) | !nzchar(x)
    if (isTRUE(attr(data, "decimal_comma"))) x <- sub(",", ".", x, fixed = TRUE)
    numeric <- suppressWarnings(as.numeric(x))
    if (any(!missing & !numeric %in% spec$scale)) {
      stop("Invalid item rating in ", column, ". Expected ", min(spec$scale), " to ", max(spec$scale), ".")
    }
    numeric[missing] <- NA_real_
    numeric
  }, numeric(nrow(data)))
  values <- matrix(values, nrow = nrow(data), dimnames = list(NULL, names(columns)))
  if (length(spec$reverse)) {
    values[, spec$reverse] <- min(spec$scale) + max(spec$scale) - values[, spec$reverse]
  }
  answered <- rowSums(!is.na(values))
  result <- if (spec$method == "sum") rowSums(values) else rowMeans(values, na.rm = TRUE)
  result[answered < spec$minimum] <- NA_real_
  out <- keys[targets]
  rating_column <- make.unique(c(names(out), "composite_rating"))[ncol(out) + 1L]
  # Use the same decimal representation as the support written to CSV.
  out[[rating_column]] <- signif(result, 15L)
  attr(out, "rating_column") <- rating_column
  out
}

# Long exports may list one item response per participant and forecast target.
score_long_composite <- function(data, spec, item, rating, participant, targets) {
  data <- response_table(data)
  response_columns(data, c(participant, targets, item, rating))
  item_id <- trimws(as.character(data[[item]]))
  if (any(!item_id %in% names(spec$items))) stop("Use only item IDs defined in this composite.")
  keys <- data[c(participant, targets)]
  keys[] <- lapply(keys, function(x) trimws(as.character(x)))
  if (anyNA(keys) || any(vapply(keys, function(x) any(!nzchar(x)), TRUE))) {
    stop("Participant and target IDs cannot be empty.")
  }
  if (anyDuplicated(cbind(keys, .item = item_id))) {
    stop("Use one response per participant, forecast target and composite item.")
  }
  rows <- unique(keys)
  # Encode each column separately so text containing separators cannot create key collisions.
  key <- function(x) do.call(paste, c(lapply(seq_along(keys), function(i) {
    match(x[[i]], unique(keys[[i]]))
  }), sep = ":"))
  row_index <- match(key(keys), key(rows))
  columns <- tail(make.unique(c(names(keys), names(spec$items))), length(spec$items))
  for (i in seq_along(columns)) {
    use <- item_id == names(spec$items)[i]
    values <- rep(NA_character_, nrow(rows))
    values[row_index[use]] <- as.character(data[[rating]][use])
    rows[[columns[i]]] <- values
  }
  attr(rows, "decimal_comma") <- attr(data, "decimal_comma")
  score_composite_export(rows, spec, setNames(columns, names(spec$items)), participant, targets)
}

# Convert raw item responses using the scoring rule in the study or saved run.
composite_counts <- function(data, file, participant, targets, study = NULL, run = NULL,
                             columns = NULL, item = NULL, rating = NULL, prefix = NULL) {
  if (is.null(study) == is.null(run)) stop("Supply exactly one of study and run.")
  saved <- if (is.null(study)) file.path(run, "study_plan.rds") else NULL
  scoring <- if (!is.null(study)) study$composite else if (length(saved) && file.exists(saved))
    readRDS(saved)$target$study$composite
  if (is.null(scoring)) stop("Define a composite scoring rule in this study, or import scores calculated separately.")
  scored <- if (!is.null(columns))
    score_composite_export(data, scoring, columns, participant, targets) else
    score_long_composite(data, scoring, item, rating, participant, targets)
  response_counts(scored, file, run = run, study = study, targets = targets,
    rating = attr(scored, "rating_column"), prefix = prefix, drop_missing = TRUE)
}
