# Convert scored responses into the rating counts used to evaluate a saved forecast.
response_table <- function(data) {
  if (is.character(data) && length(data) == 1L) {
    header <- readLines(data, n = 1L, encoding = "UTF-8", warn = FALSE)
    if (!length(header)) stop("The survey export is empty.")
    # Ignore quoted text when identifying the separator in the header.
    unquoted <- gsub('"([^"]|"")*"', "", header)
    separator <- if (grepl("\t", unquoted, fixed = TRUE)) "\t" else
      if (grepl(";", unquoted, fixed = TRUE)) ";" else ","
    data <- read.table(data, header = TRUE, sep = separator, quote = "\"",
                       encoding = "UTF-8", colClasses = "character",
                       row.names = NULL, check.names = FALSE, comment.char = "",
                       na.strings = c("", "NA"))
    names(data) <- sub(paste0("^", intToUtf8(65279L)), "", names(data), perl = TRUE)
    if (separator == ";") attr(data, "decimal_comma") <- TRUE
  }
  if (!is.data.frame(data) || !nrow(data) || anyDuplicated(names(data))) {
    stop("Supply a nonempty CSV or data frame with unique column names.")
  }
  data
}

response_columns <- function(data, columns) {
  if (!is.character(columns) || !length(columns) || anyNA(columns) ||
      anyDuplicated(columns) || !all(columns %in% names(data))) {
    stop("Check the response column names: ", paste(columns, collapse = ", "), ".")
  }
}

# For data with one row per participant: name each rating column by its item ID.
wide_responses <- function(data, items, group = NULL) {
  data <- response_table(data)
  design_ids(names(items), "item IDs in the column mapping")
  if (!is.null(group) && length(group) != 1L) stop("Supply one group column.")
  response_columns(data, c(group, unname(items)))
  long <- do.call(rbind, lapply(seq_along(items), function(i) {
    out <- data.frame(item = names(items)[i], rating = as.character(data[[items[i]]]))
    if (!is.null(group)) out$group <- as.character(data[[group]])
    out
  }))
  attr(long, "decimal_comma") <- attr(data, "decimal_comma")
  long
}

# Use paired identity and score columns when columns describe display positions.
position_responses <- function(data, item_columns, rating_columns, participant, group = NULL) {
  data <- response_table(data)
  if (length(participant) != 1L || length(group) > 1L ||
      !length(item_columns) || length(item_columns) != length(rating_columns)) {
    stop("Supply a participant column and one item-ID column per rating column.")
  }
  response_columns(data, c(participant, group, item_columns, rating_columns))
  rows <- do.call(rbind, lapply(seq_along(item_columns), function(i) {
    out <- data.frame(participant = trimws(as.character(data[[participant]])),
      item = trimws(as.character(data[[item_columns[i]]])),
      rating = as.character(data[[rating_columns[i]]]))
    if (!is.null(group)) out$group <- trimws(as.character(data[[group]]))
    out
  }))
  no_item <- is.na(rows$item) | !nzchar(rows$item)
  if (any(no_item & !is.na(rows$rating) & nzchar(trimws(rows$rating)))) {
    stop("A scored position has no item ID.")
  }
  rows <- rows[!no_item, , drop = FALSE]
  keys <- rows[setdiff(names(rows), "rating")]
  if (anyNA(keys) || any(vapply(keys, function(x) any(!nzchar(x)), TRUE)) || anyDuplicated(keys)) {
    stop("Check participant and group IDs and remove duplicate participant-item responses.")
  }
  attr(rows, "decimal_comma") <- attr(data, "decimal_comma")
  rows
}

# For long data, targets names one ID column, or columns joined with "_".
# Use a prefix when the saved target IDs start with a common prefix.
response_counts <- function(data, file, study = NULL, run = NULL, rating = "rating",
                            targets = "condition", prefix = NULL, drop_missing = FALSE) {
  if (is.null(study) == is.null(run)) stop("Supply exactly one of study and run.")
  if (file.exists(file)) stop("The counts file already exists: ", file)
  data <- response_table(data)
  if (length(rating) != 1L) stop("Supply one rating column.")
  response_columns(data, c(targets, rating))
  if (!length(targets)) stop("Supply at least one target ID column.")
  if (!is.null(prefix)) {
    if (length(prefix) != 1L) stop("Supply one prefix.")
    design_ids(prefix, "prefix")
  }
  if (is.null(run)) {
    ids <- names(study$conditions)
    validate_scale(ids, study$ratings)
    design_ids(ids, "study targets")
    scales <- setNames(rep(list(sort(study$ratings)), length(ids)), ids)
  } else {
    design <- load_design(file.path(run, "target", "inputs"))
    ids <- design$ids
    scales <- design$ratings
  }
  columns <- lapply(data[targets], function(x) trimws(as.character(x)))
  if (any(vapply(columns, function(x) anyNA(x) || any(!nzchar(x)), TRUE))) {
    stop("Target ID columns cannot contain blank or missing values.")
  }
  id <- do.call(paste, c(if (!is.null(prefix)) list(prefix), unname(columns), sep = "_"))
  unknown <- setdiff(id, ids)
  if (length(unknown)) stop("Unexpected target IDs: ", paste(unknown, collapse = ", "), ".")
  values <- trimws(as.character(data[[rating]]))
  missing <- is.na(values) | !nzchar(values)
  if (any(missing) && !isTRUE(drop_missing)) {
    stop("Found ", sum(missing), " missing ratings. Apply your exclusion rule or use drop_missing = TRUE.")
  }
  if (isTRUE(attr(data, "decimal_comma"))) values <- sub(",", ".", values, fixed = TRUE)
  numeric_values <- suppressWarnings(as.numeric(values))
  rows <- lapply(ids, function(target) {
    scale <- scales[[target]]
    selected <- numeric_values[id == target & !missing]
    if (!length(selected)) stop("No usable ratings for ", target, ".")
    if (any(!selected %in% scale)) stop("Ratings outside the allowed scale for ", target, ".")
    data.frame(condition = target, rating = scale,
               count = tabulate(match(selected, scale), nbins = length(scale)))
  })
  dir.create(dirname(file), recursive = TRUE, showWarnings = FALSE)
  write.csv(do.call(rbind, rows), file, row.names = FALSE)
  message("Saved ", sum(!missing), " ratings across ", length(ids), " targets to ", file,
          if (any(missing)) paste0(" (", sum(missing), " missing ratings skipped).") else ".")
  invisible(structure(file, excluded = setNames(
    tabulate(match(id[missing], ids), nbins = length(ids)), ids)))
}

# Check counts exported by another program, then save a standard counts file.
import_count_table <- function(data, file, study = NULL, run = NULL) {
  if (is.null(study) == is.null(run)) stop("Supply exactly one of study and run.")
  if (file.exists(file)) stop("The counts file already exists: ", file)
  counts <- response_table(data)
  if (!identical(names(counts), c("condition", "rating", "count"))) {
    stop("Use columns condition, rating and count in that order.")
  }
  if (isTRUE(attr(counts, "decimal_comma"))) counts$rating <- sub(",", ".", counts$rating, fixed = TRUE)
  counts$rating <- suppressWarnings(as.numeric(counts$rating))
  counts$count <- suppressWarnings(as.numeric(counts$count))
  if (any(!is.finite(counts$rating)) || any(!is.finite(counts$count))) {
    stop("Use finite numeric rating and count values.")
  }
  design <- if (is.null(study)) load_design(file.path(run, "target", "inputs")) else {
    ids <- names(study$conditions)
    scales <- setNames(rep(list(study$ratings), length(ids)), ids)
    list(ids = ids, ratings = scales, x = scales)
  }
  dir.create(dirname(file), recursive = TRUE, showWarnings = FALSE)
  stage <- tempfile("counts-", tmpdir = dirname(file))
  on.exit(unlink(stage))
  write.csv(counts, stage, row.names = FALSE)
  read_observed(stage, design)
  if (!file.rename(stage, file)) stop("Could not save the checked counts.")
  invisible(file)
}
