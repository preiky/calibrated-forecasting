# Run this script from the repository folder. Model requests run sequentially.
source("src/R/prompts.R")
source("src/R/templates.R")
source("src/R/forecast.R")
source("src/R/providers.R")
source("src/R/design.R")
source("src/R/workflow.R")
source("src/R/history.R")
source("src/R/composite.R")
source("src/R/review.R")

forecast_model_request <- function(path, provider, kind, ratings, attachment, model = NULL,
                                   temperature = 1, max_output_tokens = 4096L) {
  prompt <- paste(readLines(path, encoding = "UTF-8"), collapse = "\n")
  if (kind != "decision") prompt <- paste(prompt, "Return JSON matching the response schema.", sep = "\n")
  if (is.null(model)) {
    model <- default_forecast_models(provider)[[if (kind == "decision") "decision" else "generative"]]
  }
  provider_request(provider, model, kind, prompt, ratings, attachment, temperature, max_output_tokens)
}

study_spec <- function(study, provider) {
  if (!is.list(study) || !is.list(study$conditions)) stop("Define a study and its named conditions.")
  ids <- names(study$conditions)
  ratings <- study$ratings
  if (!is.null(study$composite)) {
    scoring <- do.call(composite_score, study$composite)
    if (!identical(as.numeric(ratings), as.numeric(composite_ratings(scoring)))) {
      stop("Set ratings to composite_ratings(study$composite).")
    }
  }
  validate_scale(ids, ratings)
  if (any(diff(ratings) <= 0)) stop("List the ratings in ascending order.")
  if (provider == "openai" && length(ratings) > 255L) stop("OpenAI Decisions supports at most 255 choices.")
  if (any(!grepl("^[A-Za-z0-9][A-Za-z0-9_-]*$", ids))) {
    stop("Use letters, numbers, underscores or hyphens for condition IDs.")
  }
  anchors <- if (is.null(study$anchors)) "" else study$anchors
  check_text <- function(text, label, empty = FALSE) {
    if (!is.character(text) || length(text) != 1L || is.na(text) ||
        (!empty && !nzchar(trimws(text))) || grepl("<[^>]+>", text)) {
      stop("Fill in the study's ", label, ".")
    }
  }
  check_text(study$population, "population")
  check_text(study$question, "rating question")
  check_text(anchors, "scale labels", empty = TRUE)
  check_material <- function(x) {
    if (!is.list(x)) stop("Define materials as list(text = ..., image = NULL).")
    check_text(x$text, "condition materials", empty = !is.null(x$image))
    marker <- gregexpr("[[IMAGE]]", x$text, fixed = TRUE)[[1]]
    if (marker[1] > 0L && (is.null(x$image) || length(marker) != 1L)) {
      stop("Use [[IMAGE]] exactly once, with an attached image.")
    }
    if (is.null(x$image)) return("")
    if (!is.character(x$image) || length(x$image) != 1L || !file.exists(x$image) ||
        dir.exists(x$image) || !tolower(tools::file_ext(x$image)) %in% c("png", "jpg", "jpeg")) {
      stop("Use an existing PNG or JPEG image, or NULL for a text-only condition.")
    }
    unname(tools::md5sum(x$image))
  }
  checksums <- lapply(study$conditions, function(x) {
    if (!is.list(x)) stop("Each condition must be a list.")
    if (!is.null(x$question)) check_text(x$question, "item rating question")
    if (is.null(x$presentations)) return(check_material(x))
    if (!is.null(x$text) || !is.null(x$image) || !is.list(x$presentations)) {
      stop("Use either text and image or a list of presentations for each condition.")
    }
    design_ids(names(x$presentations), "presentations")
    hashes <- vapply(x$presentations, check_material, "")
    weights <- vapply(x$presentations, function(y) {
      w <- y$weight
      if (!is.numeric(w) || length(w) != 1L || !is.finite(w) || w <= 0) {
        stop("Give each presentation a positive weight.")
      }
      w
    }, 0.0)
    if (!is.finite(sum(weights))) stop("Presentation weights have an invalid sum.")
    hashes
  })
  # Preserve the stored plan structure for studies using the original single presentation format.
  if (all(vapply(study$conditions, function(x) is.null(x$presentations), TRUE))) {
    checksums <- vapply(checksums, identity, "")
  }
  c <- study$contrasts
  if (!is.null(c)) {
    if (!is.data.frame(c) || !identical(names(c), c("contrast", "condition", "coefficient", "weight")) ||
        anyNA(c) || !is.character(c$contrast) || any(!nzchar(c$contrast)) ||
        !all(c$condition %in% ids) || anyDuplicated(c[c("contrast", "condition")]) ||
        !is.numeric(c$weight) || any(!is.finite(c$weight) | c$weight <= 0) ||
        !is.numeric(c$coefficient) || any(!is.finite(c$coefficient))) {
      stop("Contrasts need valid contrast, condition, coefficient and weight columns.")
    }
    for (label in unique(c$contrast)) {
      rows <- c[c$contrast == label & c$coefficient != 0, ]
      if (nrow(rows) < 2L || abs(sum(rows$coefficient)) > 1e-10 || length(unique(rows$weight)) != 1L) {
        stop("Contrast ", label, " needs at least two nonzero coefficients that sum to zero, and one weight.")
      }
    }
  }
  list(study = study, anchors = anchors, images_md5 = checksums, ids = ids)
}

read_request <- function(root, slot, request, provider, kind, ratings, key, transport) {
  path <- file.path(root, paste0(slot, ".json"))
  log <- file.path(root, "requests.tsv")
  record <- function(status) {
    cat(format(Sys.time(), tz = "UTC", usetz = TRUE), slot, status, sep = "\t",
        file = log, append = TRUE)
    cat("\n", file = log, append = TRUE)
  }
  if (!file.exists(path)) {
    record("started")
    text <- tryCatch(transport(request$url, request$body, key), error = function(e) {
      record("request_error")
      stop("Request ", slot, " failed: ", conditionMessage(e), call. = FALSE)
    })
    temporary <- tempfile("response-", tmpdir = root)
    on.exit(unlink(temporary))
    writeLines(enc2utf8(text), temporary, useBytes = TRUE)
    if (!file.rename(temporary, path)) stop("Could not save the response for ", slot, ".")
    record("response_saved")
  }
  tryCatch({
    response <- jsonlite::fromJSON(path, simplifyVector = FALSE)
    parse_provider_output(response, provider, kind, request$keys, ratings)
  }, error = function(e) {
    record("response_invalid")
    stop(structure(list(message = paste0("Response ", slot, " could not be used: ", conditionMessage(e)),
                        call = NULL, response_file = path),
                   class = c("invalid_forecast_response", "error", "condition")))
  })
}

collect_study_forecasts <- function(spec, root, provider, models, repetitions, temperature,
                                    max_output_tokens, key, transport) {
  study <- spec$study
  dir.create(root, recursive = TRUE, showWarnings = FALSE)
  inputs <- file.path(root, "inputs")
  if (!dir.exists(inputs)) make_study_templates(inputs, spec$ids, study$ratings)
  if (!is.null(study$contrasts)) {
    write.csv(study$contrasts, file.path(inputs, "contrasts.csv"), row.names = FALSE)
  }
  collect_presentation <- function(id, slot_id, materials, question, image_md5) {
    packet <- file.path(root, "prompts", slot_id)
    # Use the exact first-run prompts on resume.
    if (!dir.exists(packet)) {
      dir.create(dirname(packet), recursive = TRUE, showWarnings = FALSE)
      staging <- tempfile("packet-", tmpdir = dirname(packet))
      make_forecast_prompts(staging, study$population, materials$text, question,
                            study$ratings, study_anchors(study, composite = TRUE), materials$image)
      saved <- sort(list.files(staging, pattern = "^[0-9].*[.]txt$", full.names = TRUE))
      saveRDS(unname(tools::md5sum(saved)), file.path(staging, "prompt_checksums.rds"))
      if (!file.rename(staging, packet)) stop("Could not save the prompts for ", id, ".")
    }
    saved <- sort(list.files(packet, pattern = "^[0-9].*[.]txt$", full.names = TRUE))
    if (!identical(unname(tools::md5sum(saved)), readRDS(file.path(packet, "prompt_checksums.rds")))) {
      stop("The saved prompts for ", id, " have changed. Restore them or use a new output directory.")
    }
    image_path <- if (is.null(materials$image)) NULL else {
      file.path(packet, paste0("vignette.", tolower(tools::file_ext(materials$image))))
    }
    if (!is.null(image_path) && !identical(unname(tools::md5sum(image_path)), image_md5)) {
      stop("The saved vignette for ", id, " differs from the study plan.")
    }
    attachment <- forecast_image(image_path)
    responses <- file.path(root, "responses", slot_id)
    dir.create(responses, recursive = TRUE, showWarnings = FALSE)
    files <- c(D.A = "01_D.A", G.A = "02_G.A", D.R = "03_D.R", G.R = "04_G.R",
               D.P = "05_D.P", G.P = "06_G.P", moments = "07_mean_SD")
    one <- function(source, kind, repetition = NULL) {
      model <- if (kind == "decision") models[["decision"]] else models[["generative"]]
      request <- forecast_model_request(file.path(packet, paste0(files[[source]], ".txt")),
        provider, kind, study$ratings, attachment, model, temperature, max_output_tokens)
      slot <- files[[source]]
      if (!is.null(repetition)) slot <- paste0(slot, "_", sprintf("%03d", repetition))
      read_request(responses, slot, request, provider, kind, study$ratings, key, transport)
    }
    message("Collecting forecasts for ", slot_id, ".")
    d_a <- one("D.A", "decision")
    g_a <- vapply(seq_len(repetitions), function(i) one("G.A", "rating", i), 0.0)
    d_r <- one("D.R", "decision")
    g_r <- one("G.R", "percentages")
    d_p <- one("D.P", "decision")
    g_p <- one("G.P", "percentages")
    moments <- one("moments", "moments")
    model_output_tables(study$ratings, id, d_a, g_a, d_r, g_r, d_p, g_p, moments[1], moments[2])
  }
  tables <- lapply(spec$ids, function(id) {
    condition <- study$conditions[[id]]
    question <- study_question(study, condition)
    checksums <- spec$images_md5[[id]]
    variants <- condition$presentations
    if (is.null(variants)) return(collect_presentation(id, id, condition, question, checksums))

    pieces <- lapply(names(variants), function(order) {
      collect_presentation(id, file.path(id, order), variants[[order]], question, checksums[[order]])
    })
    weights <- vapply(variants, function(x) x$weight, 0.0)
    weights <- weights / sum(weights)
    # Mix distributions by assignment probability. Keep one target, not one target per order.
    direct <- pieces[[1]]$direct
    direct$probability <- Reduce(`+`, Map(function(piece, w) piece$direct$probability * w, pieces, weights))
    # load_design() reconstructs each presentation before mixing the two reconstructed sources.
    moments <- do.call(rbind, Map(function(piece, w) transform(piece$moments, weight = w), pieces, weights))
    list(direct = direct, moments = moments)
  })
  for (name in c("direct", "moments")) {
    rows <- do.call(rbind, lapply(tables, `[[`, name))
    write.csv(rows, file.path(inputs, paste0(name, ".csv")), row.names = FALSE)
  }
  inputs
}

run_study <- function(study, provider = c("ollama", "openai"),
                      calibration = c("without", "with"), output = "work/my_forecast",
                      participant_repeats = 20L, history = NULL, execute = FALSE,
                      decision_model = NULL, generative_model = NULL,
                      temperature = 1, max_output_tokens = 4096L, transport = forecast_http) {
  provider <- match.arg(provider)
  calibration <- match.arg(calibration)
  if (!is.numeric(participant_repeats) || length(participant_repeats) != 1L ||
      !is.finite(participant_repeats) || participant_repeats != floor(participant_repeats) ||
      participant_repeats < 1 || participant_repeats > 10000) {
    stop("Choose an integer number of independent participant repetitions from 1 to 10000.")
  }
  if (!is.numeric(max_output_tokens) || length(max_output_tokens) != 1L ||
      !is.finite(max_output_tokens) || max_output_tokens < 1 ||
      max_output_tokens != floor(max_output_tokens) ||
      !is.numeric(temperature) || length(temperature) != 1L ||
      !is.finite(temperature) || temperature < 0 || temperature > 2) {
    stop("Use a positive integer output limit and an Ollama temperature between 0 and 2.")
  }
  default <- default_forecast_models(provider)
  models <- setNames(c(if (is.null(decision_model)) default[1] else decision_model,
                       if (is.null(generative_model)) default[2] else generative_model),
                     c("decision", "generative"))
  if (!is.character(models) || length(models) != 2L || anyNA(models) ||
      any(!nzchar(trimws(models)))) stop("Use one name for each model.")
  target <- study_spec(study, provider)
  historical <- NULL
  if (calibration == "without" && !is.null(history)) {
    stop("Use history only with the with-data procedure.")
  }
  if (calibration == "with") {
    valid_ids <- function(ids) {
      is.character(ids) && length(ids) > 0L && !anyNA(ids) && !anyDuplicated(ids) &&
        all(grepl("^[A-Za-z0-9][A-Za-z0-9_-]*$", ids))
    }
    if (length(study$project_id) != 1L || !valid_ids(study$project_id)) {
      stop("Give the new study a project_id using letters, numbers, underscores or hyphens.")
    }
    ids <- names(history)
    if (!is.list(history) || !valid_ids(ids) || !all(vapply(history, is.list, TRUE))) {
      stop("Supply history as a named list with one entry per separate earlier project.")
    }
    if (study$project_id %in% ids) stop("The target project cannot be used as history.")
    historical <- setNames(lapply(ids, function(id) {
      entry <- history[[id]]
      counts <- entry$counts
      if (!is.character(counts) || length(counts) != 1L ||
          !file.exists(counts) || dir.exists(counts) ||
          (is.null(entry$study) == is.null(entry$directory))) {
        stop("Supply counts and exactly one of study and directory for ", id, ".")
      }
      spec <- NULL
      files <- character()
      if (!is.null(entry$study)) {
        declared <- entry$study$project_id
        if (!is.null(declared) && !identical(declared, id)) {
          stop("The historical study's project_id must match its name in history: ", id, ".")
        }
        spec <- study_spec(entry$study, provider)
        scales <- setNames(rep(list(spec$study$ratings), length(spec$ids)), spec$ids)
        design <- list(ids = spec$ids, ratings = scales, x = scales)
      } else {
        for (run in entry$runs) {
          if (isTRUE(execute) && identical(transport, forecast_http) &&
              (file.exists(file.path(run, ".synthetic-example")) ||
               file.exists(file.path(run, ".manual-practice")))) {
            stop("Use a real forecast run for historical project ", id, ".")
          }
          plan_file <- file.path(run, "study_plan.rds")
          if (!file.exists(plan_file)) next
          saved <- readRDS(plan_file)
          if (identical(saved$target$study$project_id, study$project_id)) {
            stop("The target project cannot be used as history: ", id, ".")
          }
          if (!identical(saved$provider, provider) || !identical(saved$models, models)) {
            stop("Match the provider and model IDs of the saved historical run: ", id, ".")
          }
        }
        design <- load_design(entry$directory)
        reconstruction <- if (file.exists(file.path(entry$directory, "moments.csv"))) {
          "moments.csv"
        } else "reconstructed.csv"
        files <- file.path(entry$directory, c("conditions.csv", "contrasts.csv", "direct.csv", reconstruction))
      }
      if (length(intersect(target$ids, design$ids))) {
        stop("Use distinct target and historical condition IDs for ", id, ".")
      }
      read_observed(counts, design)
      normalize_observed_sd(entry$observed_sd, design)
      project <- list(spec = spec, files = files, counts = counts, checksums = tools::md5sum(c(files, counts)))
      if (!is.null(entry$observed_sd)) project$observed_sd <- entry$observed_sd
      project
    }), ids)
    input_paths <- unlist(lapply(historical, function(project) c(project$files, project$counts)),
                          use.names = FALSE)
    if (anyDuplicated(normalizePath(input_paths, mustWork = TRUE))) {
      stop("Use separate input files for each historical project.")
    }
  }
  conditions <- length(target$ids) + sum(vapply(historical, function(project) {
    length(project$spec$ids)
  }, 0L))
  count_presentations <- function(spec) {
    sum(vapply(spec$study$conditions, function(x) max(1L, length(x$presentations)), 0L))
  }
  presentations <- count_presentations(target) + sum(vapply(historical, function(project) {
    count_presentations(project$spec)
  }, 0L))
  n <- (6 + participant_repeats) * presentations
  message("Planned model requests: ", n, " across ", conditions,
          " targets and ", presentations, " presentations. ", 3 * presentations, " decision and ",
          (3 + participant_repeats) * presentations, " generative.")
  if (!isTRUE(execute)) return(invisible(n))
  if (!requireNamespace("jsonlite", quietly = TRUE) ||
      (identical(transport, forecast_http) && !requireNamespace("curl", quietly = TRUE))) {
    stop("Install the R packages curl and jsonlite first.")
  }

  uses_openai_api <- provider == "openai" && identical(transport, forecast_http)
  key <- if (uses_openai_api) Sys.getenv("OPENAI_API_KEY") else ""
  if (uses_openai_api && !nzchar(key)) stop("Set OPENAI_API_KEY before running the study.")
  plan <- list(format = if (calibration == "with") 2L else 1L, target = target, historical = historical, provider = provider,
               calibration = calibration, models = models, participant_repeats = participant_repeats,
               temperature = temperature, max_output_tokens = max_output_tokens, requests = n,
               history_files_md5 = tools::md5sum(character()))
  dir.create(output, recursive = TRUE, showWarnings = FALSE)
  plan_path <- file.path(output, "study_plan.rds")
  if (!file.exists(plan_path) && length(list.files(output, all.files = TRUE, no.. = TRUE))) {
    stop("Choose an empty output directory or a directory containing this study's saved plan.")
  }
  lock <- file.path(output, ".running")
  if (!dir.create(lock, showWarnings = FALSE)) stop("This output directory is already locked by a run.")
  on.exit(unlink(lock, recursive = TRUE), add = TRUE)
  if (file.exists(plan_path)) {
    if (!identical(plan, readRDS(plan_path))) {
      stop("The study, images, history or settings changed. Choose a new output directory.")
    }
  } else {
    saveRDS(plan, plan_path)
  }
  final <- file.path(output, "forecast")
  if (dir.exists(final)) {
    message("Forecast already saved in ", final, ".")
    return(invisible(final))
  }

  preserve <- function(from, to, checksums) {
    if (!all(file.copy(from, to, overwrite = TRUE)) ||
        !identical(unname(tools::md5sum(to)), unname(checksums))) {
      stop("Could not preserve the historical files recorded in the study plan.")
    }
  }
  history_runs <- lapply(names(historical), function(id) {
    project <- historical[[id]]
    folder <- file.path(output, "history", id)
    dir.create(folder, recursive = TRUE, showWarnings = FALSE)
    counts <- file.path(folder, "counts.csv")
    preserve(project$counts, counts, tail(project$checksums, 1))
    inputs <- file.path(folder, "inputs")
    if (length(project$files)) {
      dir.create(inputs, recursive = TRUE, showWarnings = FALSE)
      preserve(project$files, file.path(inputs, basename(project$files)),
               head(project$checksums, length(project$files)))
    }
    list(spec = project$spec, folder = folder, inputs = inputs, counts = counts)
  })
  collect <- function(spec, directory) {
    collect_study_forecasts(spec, directory, provider, models,
                            participant_repeats, temperature, max_output_tokens, key, transport)
  }
  target_inputs <- collect(target, file.path(output, "target"))
  history_args <- unlist(lapply(history_runs, function(project) {
    inputs <- if (is.null(project$spec)) project$inputs else collect(project$spec, project$folder)
    c(inputs, project$counts)
  }), use.names = FALSE)

  stage <- tempfile("forecast-", tmpdir = output)
  on.exit(unlink(stage, recursive = TRUE), add = TRUE)
  do.call(run_forecast, c(as.list(c(calibration, target_inputs, stage, history_args)),
    list(observed_sd = lapply(historical, function(project) project$observed_sd))))
  if (!file.rename(stage, final)) stop("Could not move the forecast to ", final, ".")
  message("Final forecast saved in ", final, ".")
  invisible(final)
}
