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

# The collector archives invalid responses, retries the same request once and reports the outcome.
source("src/R/run_study_forecast.R")

check_recovery <- function(provider, valid_response) {
  key <- "test-key"
  request <- list(url = "https://example.invalid", body = list(prompt = "same prompt"), keys = NULL)
  slot <- "02_G.A_001"
  invalid_response <- '{"invalid":true}'

  collect <- function(root, answers, call_again = FALSE) {
    calls <- 0L
    transport <- function(url, body, supplied_key) {
      stopifnot(identical(url, request$url), identical(body, request$body),
                identical(supplied_key, key))
      calls <<- calls + 1L
      answer <- answers[[calls]]
      if (inherits(answer, "error")) stop(answer)
      answer
    }
    messages <- character()
    result <- withCallingHandlers(
      tryCatch({
        value <- read_request(root, slot, request, provider, "rating", 1:7, key, transport)
        if (call_again) stopifnot(identical(value,
          read_request(root, slot, request, provider, "rating", 1:7, key, transport)))
        value
      }, error = identity),
      message = function(event) {
        messages <<- c(messages, conditionMessage(event))
        invokeRestart("muffleMessage")
      }
    )
    list(value = result, calls = calls, messages = messages,
         archived = list.files(root, pattern = "-invalid-", full.names = TRUE),
         log = read.delim(file.path(root, "requests.tsv"), header = FALSE)$V3)
  }

  root <- tempfile()
  dir.create(root)
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  success <- collect(root, list(invalid_response, valid_response), call_again = TRUE)
  stopifnot(identical(success$value, 4L), success$calls == 2L,
            length(success$archived) == 1L,
            identical(readLines(success$archived), invalid_response),
            identical(readLines(file.path(root, paste0(slot, ".json"))), valid_response),
            any(grepl("Retrying once", success$messages)),
            any(grepl("retry succeeded", success$messages)),
            all(c("response_archived", "retry_started", "retry_succeeded") %in% success$log))

  failure_root <- file.path(root, "failure")
  dir.create(failure_root)
  failure <- collect(failure_root, list(invalid_response, invalid_response))
  stopifnot(inherits(failure$value, "invalid_forecast_response"), failure$calls == 2L,
            length(failure$archived) == 2L,
            normalizePath(failure$value$response_file) %in% normalizePath(failure$archived),
            !file.exists(file.path(failure_root, paste0(slot, ".json"))),
            "retry_failed" %in% failure$log)

  transport_root <- file.path(root, "transport")
  dir.create(transport_root)
  interrupted <- collect(transport_root, list(simpleError("connection failed")))
  stopifnot(inherits(interrupted$value, "error"), interrupted$calls == 1L,
            !length(interrupted$archived), identical(interrupted$log, c("started", "request_error")))
}

check_recovery("openai",
  '{"status":"completed","output":[{"type":"message","content":[{"type":"output_text","text":"{\\"rating\\":4}"}]}]}')
check_recovery("ollama", '{"done":true,"message":{"content":"{\\"rating\\":4}"}}')
message("Automatic recovery, archiving, notifications and bounded retry checks passed.")
