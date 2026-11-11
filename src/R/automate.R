# Run this script from the repository folder. Model requests run sequentially.
source("src/R/prompts.R")
source("src/R/templates.R")
source("src/R/forecast.R")
source("src/R/providers.R")

study_spec <- function(study, provider) {
  if (!is.list(study) || !is.list(study$conditions)) stop("Define a study and its named conditions.")
  ids <- names(study$conditions)
  ratings <- study$ratings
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
  checksums <- vapply(study$conditions, function(x) {
    check_text(x$text, "condition materials", empty = !is.null(x$image))
    if (is.null(x$image)) return("")
    if (!is.character(x$image) || length(x$image) != 1L || !file.exists(x$image) ||
        dir.exists(x$image) || !tolower(tools::file_ext(x$image)) %in% c("png", "jpg", "jpeg")) {
      stop("Use an existing PNG or JPEG image, or NULL for a text-only condition.")
    }
    unname(tools::md5sum(x$image))
  }, "")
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
    stop("Response ", path, " could not be used: ", conditionMessage(e), call. = FALSE)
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
  for (id in spec$ids) {
    condition <- study$conditions[[id]]
    packet <- file.path(root, "prompts", id)
    # Use the exact first-run prompts on resume.
    if (!dir.exists(packet)) {
      dir.create(dirname(packet), recursive = TRUE, showWarnings = FALSE)
      staging <- tempfile("packet-", tmpdir = dirname(packet))
      make_forecast_prompts(staging, study$population, condition$text, study$question,
                            study$ratings, spec$anchors, condition$image)
      saved <- sort(list.files(staging, pattern = "^[0-9].*[.]txt$", full.names = TRUE))
      saveRDS(unname(tools::md5sum(saved)), file.path(staging, "prompt_checksums.rds"))
      if (!file.rename(staging, packet)) stop("Could not save the prompts for ", id, ".")
    }
    saved <- sort(list.files(packet, pattern = "^[0-9].*[.]txt$", full.names = TRUE))
    if (!identical(unname(tools::md5sum(saved)), readRDS(file.path(packet, "prompt_checksums.rds")))) {
      stop("The saved prompts for ", id, " have changed. Restore them or use a new output directory.")
    }
    image_path <- if (is.null(condition$image)) NULL else {
      file.path(packet, paste0("vignette.", tolower(tools::file_ext(condition$image))))
    }
    if (!is.null(image_path) && !identical(unname(tools::md5sum(image_path)), spec$images_md5[[id]])) {
      stop("The saved vignette for ", id, " differs from the study plan.")
    }
    attachment <- forecast_image(image_path)
    responses <- file.path(root, "responses", id)
    dir.create(responses, recursive = TRUE, showWarnings = FALSE)
    files <- c(D.A = "01_D.A", G.A = "02_G.A", D.R = "03_D.R", G.R = "04_G.R",
               D.P = "05_D.P", G.P = "06_G.P", moments = "07_mean_SD")
    one <- function(source, kind, repetition = NULL) {
      prompt <- paste(readLines(file.path(packet, paste0(files[[source]], ".txt")),
                                encoding = "UTF-8"), collapse = "\n")
      if (kind != "decision") prompt <- paste(prompt, "Return JSON matching the response schema.", sep = "\n")
      model <- if (kind == "decision") models[["decision"]] else models[["generative"]]
      request <- provider_request(provider, model, kind, prompt, study$ratings, attachment,
                                  temperature, max_output_tokens)
      slot <- files[[source]]
      if (!is.null(repetition)) slot <- paste0(slot, "_", sprintf("%03d", repetition))
      read_request(responses, slot, request, provider, kind, study$ratings, key, transport)
    }
    message("Collecting forecasts for ", id, ".")
    d_a <- one("D.A", "decision")
    g_a <- vapply(seq_len(repetitions), function(i) one("G.A", "rating", i), 0.0)
    d_r <- one("D.R", "decision")
    g_r <- one("G.R", "percentages")
    d_p <- one("D.P", "decision")
    g_p <- one("G.P", "percentages")
    moments <- one("moments", "moments")
    save_model_outputs(inputs, id, d_a, g_a, d_r, g_r, d_p, g_p, moments[1], moments[2])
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
  default <- if (provider == "openai") c("gpt-6-luna", "gpt-6-luna") else
    c("clef-flash:9b", "qwen3.5:9b")
  models <- setNames(c(if (is.null(decision_model)) default[1] else decision_model,
                       if (is.null(generative_model)) default[2] else generative_model),
                     c("decision", "generative"))
  if (!is.character(models) || length(models) != 2L || anyNA(models) ||
      any(!nzchar(trimws(models)))) stop("Use one name for each model.")
  target <- study_spec(study, provider)
  historical <- NULL
  history_files <- character()
  if (calibration == "without" && !is.null(history)) {
    stop("Use history only with the with-data procedure.")
  }
  if (calibration == "with") {
    if (!is.list(history) || !is.character(history$counts) || length(history$counts) != 1L ||
        !file.exists(history$counts) || dir.exists(history$counts) ||
        (is.null(history$study) == is.null(history$directory))) {
      stop("Supply historical counts and exactly one of history$study and history$directory.")
    }
    if (!is.null(history$study)) {
      historical <- study_spec(history$study, provider)
      ids <- historical$ids
      scales <- setNames(rep(list(history$study$ratings), length(ids)), ids)
      h_design <- list(ids = ids, ratings = scales, x = scales)
    } else {
      h_design <- load_design(history$directory)
      reconstruction <- if (file.exists(file.path(history$directory, "moments.csv"))) {
        "moments.csv"
      } else "reconstructed.csv"
      history_files <- file.path(history$directory, c("conditions.csv", "contrasts.csv", "direct.csv", reconstruction))
    }
    if (length(intersect(target$ids, h_design$ids))) stop("Use distinct target and historical condition IDs.")
    read_observed(history$counts, h_design)
  }
  conditions <- length(target$ids) + length(historical$ids)
  n <- (6 + participant_repeats) * conditions
  message("Planned model requests: ", n, " across ", conditions,
          " conditions. ", 3 * conditions, " decision and ",
          (3 + participant_repeats) * conditions, " generative.")
  if (!isTRUE(execute)) return(invisible(n))
  if (!requireNamespace("curl", quietly = TRUE) || !requireNamespace("jsonlite", quietly = TRUE)) {
    stop("Install the R packages curl and jsonlite first.")
  }

  key <- if (provider == "openai") Sys.getenv("OPENAI_API_KEY") else ""
  if (provider == "openai" && !nzchar(key)) stop("Set OPENAI_API_KEY before running the study.")
  plan <- list(format = 1L, target = target, historical = historical, provider = provider,
               calibration = calibration, models = models, participant_repeats = participant_repeats,
               temperature = temperature, max_output_tokens = max_output_tokens, requests = n,
               history_files_md5 = tools::md5sum(c(history_files, history$counts)))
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

  history_inputs <- NULL
  counts_path <- NULL
  if (calibration == "with") {
    counts_path <- file.path(output, "history_counts.csv")
    if (!file.copy(history$counts, counts_path, overwrite = TRUE) ||
        !identical(unname(tools::md5sum(counts_path)), unname(tail(plan$history_files_md5, 1)))) {
      stop("Could not preserve the historical counts recorded in the study plan.")
    }
    if (length(history_files)) {
      history_inputs <- file.path(output, "history", "inputs")
      dir.create(history_inputs, recursive = TRUE, showWarnings = FALSE)
      if (!all(file.copy(history_files, history_inputs, overwrite = TRUE)) ||
          !identical(unname(tools::md5sum(file.path(history_inputs, basename(history_files)))),
                     unname(head(plan$history_files_md5, length(history_files))))) {
        stop("Could not preserve the historical forecasts recorded in the study plan.")
      }
    }
  }
  collect <- function(spec, label) {
    collect_study_forecasts(spec, file.path(output, label), provider, models,
                            participant_repeats, temperature, max_output_tokens, key, transport)
  }
  target_inputs <- collect(target, "target")
  if (!is.null(historical)) history_inputs <- collect(historical, "history")

  stage <- tempfile("forecast-", tmpdir = output)
  on.exit(unlink(stage, recursive = TRUE), add = TRUE)
  if (calibration == "with") {
    run_forecast("with", target_inputs, stage, history_inputs, counts_path)
  } else {
    run_forecast("without", target_inputs, stage)
  }
  if (!file.rename(stage, final)) stop("Could not move the forecast to ", final, ".")
  message("Final forecast saved in ", final, ".")
  invisible(final)
}
