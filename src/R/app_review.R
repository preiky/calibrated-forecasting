# Build the same request that the engine sends, without calling a provider.
review_presentations <- function(args) {
  studies <- c(list("New study" = args$study),
               lapply(Filter(function(entry) !is.null(entry$study), args$history), function(entry) entry$study))
  entries <- list()
  for (project in names(studies)) {
    study <- studies[[project]]
    for (id in names(study$conditions)) {
      condition <- study$conditions[[id]]
      variants <- if (is.null(condition$presentations)) list(default = condition) else condition$presentations
      for (order in names(variants)) {
        entries[[length(entries) + 1L]] <- list(project = project, id = id, order = order,
          study = study, question = study_question(study, condition),
          materials = variants[[order]])
      }
    }
  }
  entries
}

review_request <- function(entry, provider, index) {
  folder <- tempfile("preview-prompt-")
  on.exit(unlink(folder, recursive = TRUE))
  study <- entry$study
  material <- entry$materials
  make_forecast_prompts(folder, study$population, material$text, entry$question,
                        study$ratings, study_anchors(study, composite = TRUE), material$image)
  files <- sort(list.files(folder, pattern = "^[0-9].*[.]txt$", full.names = TRUE))
  kinds <- c("decision", "rating", "decision", "percentages", "decision", "percentages", "moments")
  kind <- kinds[index]
  prompt <- paste(readLines(files[index], encoding = "UTF-8"), collapse = "\n")
  if (kind != "decision") prompt <- paste(prompt, "Return JSON matching the response schema.", sep = "\n")
  model <- default_forecast_models(provider)[if (kind == "decision") "decision" else "generative"]
  image <- forecast_image(material$image)
  request <- provider_request(provider, unname(model), kind, prompt, study$ratings, image, 1, 4096L)
  if (provider == "openai") {
    if (is.null(image)) return(list(list(type = "input_text", text = request$body$input)))
    return(request$body$input[[1]]$content)
  }
  text <- if (kind == "decision") request$body$state else request$body$messages[[1]]$content
  c(list(list(type = "input_text", text = text)),
    if (!is.null(image)) list(list(type = "input_image", image_url = image$url)))
}

review_history <- function(history) {
  if (!length(history)) return(NULL)
  rows <- lapply(names(history), function(id) {
    entry <- history[[id]]
    counts <- read_table(entry$counts, c("condition", "rating", "count"), "condition")
    totals <- aggregate(count ~ condition, counts, sum)
    excluded <- entry$excluded
    data.frame(project = id, target = totals$condition, ratings = totals$count,
               excluded = if (length(excluded)) unname(excluded[totals$condition]) else NA_integer_,
               distinct_ratings = vapply(totals$condition, function(condition) {
                 sum(counts$condition == condition & counts$count > 0)
               }, 0L))
  })
  do.call(rbind, rows)
}

# Keep a private snapshot outside the engine's run folder so it survives RStudio closing.
save_app_run <- function(args, path) {
  if (!dir.create(path, recursive = TRUE, showWarnings = FALSE)) stop("Could not create the saved run inputs.")
  committed <- FALSE
  on.exit(if (!committed) unlink(path, recursive = TRUE))
  index <- 0L
  copy_input <- function(file) {
    if (is.null(file)) return(NULL)
    index <<- index + 1L
    out <- file.path(path, paste0(index, ".", tools::file_ext(file)))
    if (!file.copy(file, out)) stop("Could not preserve a run input.")
    normalizePath(out, winslash = "/")
  }
  copy_study <- function(study) {
    copy_material <- function(x) {
      if (!is.null(x$image)) x$image <- copy_input(x$image)
      x
    }
    study$conditions <- lapply(study$conditions, function(x) {
      if (!is.null(x$presentations)) x$presentations <- lapply(x$presentations, copy_material)
      copy_material(x)
    })
    study
  }
  args$study <- copy_study(args$study)
  if (length(args$history)) args$history <- lapply(args$history, function(entry) {
    entry$counts <- copy_input(entry$counts)
    if (!is.null(entry$study)) entry$study <- copy_study(entry$study)
    if (!is.null(entry$directory)) {
      out <- file.path(path, paste0("inputs-", index))
      dir.create(out)
      inputs <- c("conditions.csv", "contrasts.csv", "direct.csv",
                  if (file.exists(file.path(entry$directory, "moments.csv"))) "moments.csv" else "reconstructed.csv")
      if (!all(file.copy(file.path(entry$directory, inputs), out))) stop("Could not preserve earlier model inputs.")
      entry$directory <- normalizePath(out, winslash = "/")
    }
    entry
  })
  saveRDS(args, file.path(path, "settings.rds"))
  committed <- TRUE
  args
}

archive_invalid_response <- function(file, run) {
  responses <- normalizePath(run, winslash = "/", mustWork = TRUE)
  source <- normalizePath(file, winslash = "/", mustWork = TRUE)
  if (!startsWith(source, paste0(responses, "/")) || !endsWith(source, ".json")) {
    stop("The failed response is outside this run.")
  }
  archive <- tempfile(paste0(basename(source), "-invalid-"), tmpdir = dirname(source))
  if (!file.rename(source, archive)) stop("Could not archive the invalid response.")
  invisible(archive)
}
