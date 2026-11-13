# Helpers for defining forecast targets. Run from the RStudio project folder.
design_ids <- function(ids, label) {
  if (!is.character(ids) || !length(ids) || anyNA(ids) || anyDuplicated(ids) ||
      any(!grepl("^[A-Za-z0-9][A-Za-z0-9_-]*$", ids))) {
    stop("Use unique IDs with letters, numbers, underscores or hyphens for ", label, ".")
  }
}

design_items <- function(items) {
  design_ids(names(items), "items")
  text_ok <- function(x) is.character(x) && length(x) == 1L && !is.na(x)
  if (!is.list(items) || !all(vapply(items, function(item) {
    is.list(item) && text_ok(item$text) &&
      (is.null(item$prior_text) || text_ok(item$prior_text))
  }, TRUE))) stop("Define each item as list(text = ..., image = NULL).")
}

# Cross the named between-person groups with the items they each see.
cross_conditions <- function(groups, items) {
  design_ids(names(groups), "groups")
  if (!is.character(groups) || anyNA(groups)) stop("Supply named text for the groups.")
  design_items(items)
  cells <- unlist(lapply(names(groups), function(group) {
    setNames(lapply(items, function(item) {
      list(text = paste(c(groups[[group]], item$text), collapse = "\n\n"),
           image = item$image, question = item$question)
    }), paste(group, names(items), sep = "_"))
  }), recursive = FALSE, use.names = TRUE)
  design_ids(names(cells), "group-by-item targets")
  cells
}

# Default: cyclic rotations give each item one turn at each position.
# Supply the actual planned orders and assignment weights if these differ.
counterbalance_items <- function(items, orders = NULL, weights = NULL) {
  design_ids(items, "items")
  n <- length(items)
  if (is.null(orders)) {
    orders <- lapply(seq_len(n), function(i) items[(seq_len(n) + i - 2L) %% n + 1L])
  }
  if (!is.list(orders) || !length(orders) ||
      !all(vapply(orders, function(order) {
        is.character(order) && length(order) == n && setequal(order, items)
      }, TRUE))) stop("Each order must list every item exactly once.")
  if (is.null(names(orders))) names(orders) <- paste0("order", seq_along(orders))
  design_ids(names(orders), "orders")
  if (is.null(weights)) weights <- rep(1, length(orders))
  if (!is.numeric(weights) || length(weights) != length(orders) ||
      any(!is.finite(weights) | weights <= 0) || !is.finite(sum(weights))) {
    stop("Supply one positive assignment weight per order.")
  }
  if (!is.null(names(weights))) {
    if (anyDuplicated(names(weights)) || !setequal(names(weights), names(orders))) {
      stop("Named weights must match the order names.")
    }
    weights <- weights[names(orders)]
  }
  weights <- weights / sum(weights)
  do.call(rbind, lapply(seq_along(orders), function(i) {
    data.frame(order = names(orders)[i], position = seq_len(n),
               item = orders[[i]], weight = unname(weights[i]), row.names = NULL)
  }))
}

# Keep one target per item. Each order supplies one possible exposure for it.
# Assumes items are presented and rated one at a time.
ordered_conditions <- function(items, orders = NULL, weights = NULL,
                               prefix = NULL, introduction = "") {
  design_items(items)
  ids <- names(items)
  if (!is.null(prefix) && length(prefix) != 1L) stop("Use one group prefix.")
  targets <- if (is.null(prefix)) ids else paste(prefix, ids, sep = "_")
  design_ids(targets, "ordered targets")
  schedule <- counterbalance_items(ids, orders, weights)
  setNames(lapply(ids, function(id) {
    focal <- items[[id]]
    rows <- schedule[schedule$item == id, , drop = FALSE]
    variants <- lapply(seq_len(nrow(rows)), function(i) {
      row <- rows[i, ]
      earlier <- schedule$item[schedule$order == row$order & schedule$position < row$position]
      seen <- vapply(earlier, function(previous) {
        item <- items[[previous]]
        if (!is.null(item$image) && (is.null(item$prior_text) || !nzchar(trimws(item$prior_text)))) {
          stop("Give item ", previous, " a prior_text description of what was shown in its image.")
        }
        if (is.null(item$prior_text)) item$text else item$prior_text
      }, "")
      history <- if (length(seen)) {
        paste(c("Materials shown and rated earlier (in order):",
                paste0(seq_along(seen), ". ", seen)), collapse = "\n")
      }
      text <- paste(c(if (nzchar(introduction)) introduction, history,
                      paste0("Current item (position ", row$position, " of ", length(ids), "). Rate this item only:"),
                      focal$text), collapse = "\n\n")
      list(text = text, image = focal$image, weight = row$weight)
    })
    list(question = focal$question, presentations = setNames(variants, rows$order))
  }), targets)
}

# A contrast is a weighted sum of cell means, e.g. c(control = -1, treatment = 1).
# weight controls the contrast's role in calibration; coefficients define its units.
planned_contrast <- function(label, coefficients, weight = 1) {
  design_ids(names(coefficients), "contrast targets")
  if (!is.character(label) || length(label) != 1L || is.na(label) || !nzchar(label) ||
      !is.numeric(coefficients) || any(!is.finite(coefficients)) ||
      sum(coefficients != 0) < 2L || abs(sum(coefficients)) > 1e-10 ||
      !is.numeric(weight) || length(weight) != 1L || !is.finite(weight) || weight <= 0) {
    stop("Give the contrast a label, named coefficients summing to zero, and a positive weight.")
  }
  data.frame(contrast = label, condition = names(coefficients),
             coefficient = unname(coefficients), weight = weight)
}

# Average treatment-minus-control differences across matched items.
# Equal weights by default. Item weights are separate from calibration weights.
average_item_contrast <- function(label, items, positive, negative,
                                  item_weights = rep(1, length(items)), weight = 1) {
  design_ids(items, "items in the contrast")
  design_ids(c(positive, negative), "comparison groups")
  if (length(positive) != 1L || length(negative) != 1L ||
      !is.numeric(item_weights) || length(item_weights) != length(items) ||
      any(!is.finite(item_weights) | item_weights <= 0) || !is.finite(sum(item_weights))) {
    stop("Supply two group IDs and one positive weight per item, in item order.")
  }
  w <- item_weights / sum(item_weights)
  planned_contrast(label, setNames(c(-w, w), c(paste(negative, items, sep = "_"),
                                             paste(positive, items, sep = "_"))), weight)
}

# A vignette can be text, a PNG or JPEG, or both.
stimulus <- function(text = "", image = NULL, question = NULL, prior_text = NULL) {
  list(text = text, image = image, question = question, prior_text = prior_text)
}

# Return one comparison per non-reference target, all in the same direction.
compare_to_reference <- function(targets, reference, weight = 1) {
  design_ids(targets, "comparison targets")
  if (length(targets) < 2L || length(reference) != 1L || !reference %in% targets) {
    stop("Supply two or more targets and one reference from that set.")
  }
  do.call(rbind, lapply(setdiff(targets, reference), function(id) {
    planned_contrast(paste0(id, "_minus_", reference),
                     setNames(c(-1, 1), c(reference, id)), weight)
  }))
}

# Compare the average of one set of means with the average of another set.
compare_mean_sets <- function(label, positive, negative, weight = 1) {
  design_ids(c(positive, negative), "distinct comparison targets")
  if (!length(positive) || !length(negative)) stop("Supply at least one target on each side.")
  planned_contrast(label, setNames(c(rep(1 / length(positive), length(positive)),
                                     rep(-1 / length(negative), length(negative))),
                                   c(positive, negative)), weight)
}
