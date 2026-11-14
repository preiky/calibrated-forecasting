# Inspect prespecified survey counts before fitting.
review_history <- function(history) {
  if (!length(history)) return(NULL)
  do.call(rbind, lapply(names(history), function(id) {
    entry <- history[[id]]
    counts <- read_table(entry$counts, c("condition", "rating", "count"), "condition")
    groups <- split(counts$count, counts$condition)
    excluded <- attr(entry$counts, "excluded")
    if (is.null(excluded)) excluded <- entry$excluded
    data.frame(project = id, target = names(groups),
      usable = vapply(groups, sum, 0.0),
      excluded = if (length(excluded)) unname(excluded[names(groups)]) else NA_integer_,
      distinct_ratings = vapply(groups, function(x) sum(x > 0), 0L), row.names = NULL)
  }))
}

# List the new requests, including presentation weights and local image paths.
forecast_presentations <- function(study, history = NULL) {
  projects <- c(list(target = study),
    lapply(Filter(function(x) !is.null(x$study), history), function(x) x$study))
  projects <- setNames(projects, c("New study", names(projects)[-1]))
  rows <- lapply(seq_along(projects), function(i) {
    conditions <- projects[[i]]$conditions
    do.call(rbind, lapply(names(conditions), function(id) {
      variants <- conditions[[id]]$presentations
      if (is.null(variants)) variants <- list(default = c(conditions[[id]], list(weight = 1)))
      weights <- vapply(variants, function(x) x$weight, 0.0)
      data.frame(project = names(projects)[i], target = id, presentation = names(variants),
        share = weights / sum(weights), image = vapply(variants, function(x) {
          if (is.null(x$image)) "" else x$image
        }, ""), row.names = NULL)
    }))
  })
  do.call(rbind, rows)
}

# Return the request body for a single presentation, with no provider call.
preview_forecast_request <- function(study, target, presentation = NULL, instruction = 1L,
                                      provider = c("ollama", "openai"), model = NULL,
                                      temperature = 1, max_output_tokens = 4096L) {
  provider <- match.arg(provider)
  study_spec(study, provider)
  if (length(target) != 1L || !target %in% names(study$conditions)) stop("Choose a forecast target.")
  condition <- study$conditions[[target]]
  variants <- condition$presentations
  material <- if (is.null(variants)) condition else {
    if (is.null(presentation)) presentation <- names(variants)[1]
    if (length(presentation) != 1L || !presentation %in% names(variants)) stop("Choose a presentation for this target.")
    variants[[presentation]]
  }
  if (length(instruction) != 1L || !instruction %in% 1:7) stop("Choose an instruction number from 1 through 7.")
  folder <- tempfile("preview-prompt-")
  on.exit(unlink(folder, recursive = TRUE))
  make_forecast_prompts(folder, study$population, material$text, study_question(study, condition),
    study$ratings, study_anchors(study, composite = TRUE), material$image)
  path <- sort(list.files(folder, pattern = "^[0-9].*[.]txt$", full.names = TRUE))[instruction]
  kinds <- c("decision", "rating", "decision", "percentages", "decision", "percentages", "moments")
  request <- forecast_model_request(path, provider, kind = kinds[instruction], ratings = study$ratings,
    attachment = forecast_image(material$image), model = model, temperature = temperature,
    max_output_tokens = max_output_tokens)
  text <- if (provider == "openai") {
    if (is.null(material$image)) request$body$input else request$body$input[[1]]$content
  } else if (kinds[instruction] == "decision") request$body$state else request$body$messages[[1]]$content
  if (is.list(text)) {
    # Show the image path in place of its encoded bytes.
    text <- vapply(text, function(block) if (block$type == "input_image")
      paste0("[Image: ", material$image, "]") else block$text, "")
  } else if (!is.null(material$image)) text <- c(text, paste0("[Attached image: ", material$image, "]"))
  cat(paste(text, collapse = "\n\n"), "\n", sep = "")
  invisible(request)
}

# Archive the response named by the engine so that a retry can replace that slot.
archive_forecast_response <- function(file, run) {
  root <- normalizePath(run, winslash = "/", mustWork = TRUE)
  path <- normalizePath(file, winslash = "/", mustWork = TRUE)
  relative <- substring(path, nchar(root) + 2L)
  if (!startsWith(path, paste0(root, "/")) ||
      !grepl("^(target|history/[^/]+)/responses/(.*/)?0[1-7]_[^/]+[.]json$", relative)) {
    stop("Use the JSON response file named in the error, inside this run.")
  }
  if (dir.exists(file.path(root, ".running"))) stop("Wait until the original run has stopped.")
  archive <- tempfile(paste0(basename(path), "-invalid-"), tmpdir = dirname(path))
  if (!file.rename(path, archive)) stop("Could not archive the invalid response.")
  invisible(archive)
}
