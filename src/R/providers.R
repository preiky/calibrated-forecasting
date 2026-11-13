# Request and response formats for OpenAI and local Ollama.
forecast_http <- function(url, body, key = "") {
  handle <- curl::new_handle(postfields = jsonlite::toJSON(body, auto_unbox = TRUE,
                                                          null = "null", digits = NA),
                            connecttimeout = 15, timeout = 300, followlocation = FALSE)
  headers <- c("Content-Type" = "application/json")
  if (nzchar(key)) headers <- c(headers, Authorization = paste("Bearer", key))
  curl::handle_setheaders(handle, .list = as.list(headers))
  response <- curl::curl_fetch_memory(url, handle = handle)
  if (response$status_code < 200 || response$status_code >= 300) {
    stop("HTTP ", response$status_code, " from ", url, call. = FALSE)
  }
  rawToChar(response$content)
}

default_forecast_models <- function(provider) {
  if (identical(provider, "openai")) {
    c(decision = "gpt-6-luna", generative = "gpt-6-luna")
  } else {
    c(decision = "clef-flash:9b", generative = "qwen3.5:9b")
  }
}

forecast_schema <- function(kind) {
  number <- list(type = "number")
  fields <- switch(kind,
    rating = list(rating = number),
    percentages = list(percentages = list(type = "array", items = number)),
    moments = list(mean = number, sd = number))
  list(type = "object", properties = fields, required = as.list(names(fields)),
       additionalProperties = FALSE)
}

forecast_image <- function(path) {
  if (is.null(path)) return(NULL)
  type <- if (tolower(tools::file_ext(path)) == "png") "image/png" else "image/jpeg"
  encoded <- jsonlite::base64_enc(readBin(path, "raw", n = file.info(path)$size))
  list(base64 = encoded, url = paste0("data:", type, ";base64,", encoded))
}

provider_request <- function(provider, model, kind, prompt, ratings, image,
                             temperature, max_output_tokens) {
  decision <- kind == "decision"
  keys <- sprintf("rating_%03d", seq_along(ratings))
  rating_labels <- format(ratings, trim = TRUE, scientific = FALSE)
  if (any(as.numeric(rating_labels) != ratings)) rating_labels <- vapply(ratings, as.character, "")
  labels <- paste("Rating", rating_labels)
  marker <- "[[IMAGE]]"
  placement <- regexpr(marker, prompt, fixed = TRUE)[1]
  if (provider == "openai") {
    input <- prompt
    if (!is.null(image)) {
      picture <- list(type = "input_image", image_url = image$url)
      content <- if (placement > 0L) {
        before <- substr(prompt, 1L, placement - 1L)
        after <- substring(prompt, placement + nchar(marker))
        c(if (nzchar(before)) list(list(type = "input_text", text = before)),
          list(picture), if (nzchar(after)) list(list(type = "input_text", text = after)))
      } else list(list(type = "input_text", text = prompt), picture)
      input <- list(list(role = "user", content = content))
    }
    if (decision) {
      choices <- unname(Map(function(key, label) list(value = key, description = label), keys, labels))
      body <- list(model = model, input = input, questions = list(list(
        type = "choice", name = "rating", instructions = "Use the rating requested in the study instructions.",
        choices = choices)))
      url <- "https://api.openai.com/v1/decisions"
    } else {
      body <- list(model = model, input = input, store = FALSE,
                   max_output_tokens = max_output_tokens, reasoning = list(effort = "medium"),
                   text = list(format = list(type = "json_schema", name = "forecast",
                                             schema = forecast_schema(kind), strict = TRUE)))
      url <- "https://api.openai.com/v1/responses"
    }
  } else if (decision) {
    prompt <- sub(marker, "[See the attached vignette image here.]", prompt, fixed = TRUE)
    body <- list(model = model, state = prompt, questions = list(rating = list(
      type = "choice", instructions = "Use the rating requested in the study instructions.",
      criteria = as.list(setNames(labels, keys)))))
    if (!is.null(image)) body$images <- list(image$base64)
    url <- "http://127.0.0.1:11434/v1/systemone"
  } else {
    prompt <- sub(marker, "[See the attached vignette image here.]", prompt, fixed = TRUE)
    message <- list(role = "user", content = prompt)
    if (!is.null(image)) message$images <- list(image$base64)
    body <- list(model = model, messages = list(message), stream = FALSE, think = FALSE,
                 format = forecast_schema(kind),
                 options = list(temperature = temperature, top_p = 1, top_k = 0,
                                min_p = 0, repeat_penalty = 1, num_predict = max_output_tokens))
    url <- "http://127.0.0.1:11434/api/chat"
  }
  list(url = url, body = body, keys = keys)
}

parse_provider_output <- function(response, provider, kind, keys, ratings) {
  if (kind == "decision") {
    if (provider == "openai") {
      if (length(response$answers) != 1L || !identical(response$answers[[1]]$type, "choice")) {
        stop("The decision request did not return a choice probability vector.")
      }
      entries <- response$answers[[1]]$probabilities
      labels <- vapply(entries, function(x) x$value, "")
      probabilities <- vapply(entries, function(x) x$probability, 0.0)
    } else {
      answer <- response$answers$rating
      if (!identical(answer$type, "choice")) stop("Ollama did not return a choice probability vector.")
      labels <- names(answer$probabilities)
      probabilities <- vapply(answer$probabilities, identity, 0.0)
    }
    if (anyDuplicated(labels) || !setequal(labels, keys) || any(!is.finite(probabilities)) ||
        any(probabilities < 0 | probabilities > 1) || sum(probabilities) <= 0) {
      stop("The response needs one probability for every supplied rating.")
    }
    return(unname(probabilities[match(keys, labels)]))
  }

  if (provider == "openai") {
    if (!identical(response$status, "completed")) {
      stop("The generative response was incomplete.")
    }
    parts <- unlist(lapply(response$output, function(item) {
      if (identical(item$type, "message")) item$content else NULL
    }), recursive = FALSE)
    text <- paste(vapply(Filter(function(part) identical(part$type, "output_text"), parts),
                         function(part) part$text, ""), collapse = "\n")
  } else {
    if (!isTRUE(response$done) || identical(response$done_reason, "length")) {
      stop("The Ollama response was incomplete.")
    }
    text <- response$message$content
  }
  if (!is.character(text) || length(text) != 1L || !nzchar(text)) {
    stop("The generative response contained no structured output.")
  }
  out <- jsonlite::fromJSON(text)
  if (kind == "rating" && is.numeric(out$rating) && length(out$rating) == 1L &&
      out$rating %in% ratings) return(out$rating)
  if (kind == "percentages") {
    x <- out$percentages
    if (is.numeric(x) && length(x) == length(ratings) && all(is.finite(x)) &&
        all(x >= 0 & x <= 100) && sum(x) > 0) return(x)
  }
  if (kind == "moments") {
    x <- c(out$mean, out$sd)
    if (is.numeric(x) && length(x) == 2L && all(is.finite(x)) &&
        x[1] >= min(ratings) && x[1] <= max(ratings) && x[2] >= 0) return(x)
  }
  stop("The generative output did not match the requested scale or format.")
}
