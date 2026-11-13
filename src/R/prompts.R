# Prepare all model instructions for one condition, with an optional vignette image.
make_forecast_prompts <- function(directory, population, materials, question,
                                  ratings, anchors = "", image = NULL) {
  text_fields <- list(population, materials, question, anchors)
  if (!all(vapply(text_fields, function(x) is.character(x) && length(x) == 1L &&
                  !is.na(x), TRUE))) {
    stop("Enter the population, materials, question and anchors as text.")
  }
  if (!is.numeric(ratings) || length(ratings) < 2L || any(!is.finite(ratings)) ||
      any(diff(ratings) <= 0)) stop("Enter distinct rating values in ascending order.")
  image_marker <- "[[IMAGE]]"
  markers <- gregexpr(image_marker, materials, fixed = TRUE)[[1]]
  if (markers[1] > 0L && (is.null(image) || length(markers) != 1L)) {
    stop("Use [[IMAGE]] exactly once, with an attached image.")
  }
  extension <- NULL
  if (!is.null(image)) {
    if (length(image) != 1L || !file.exists(image) || dir.exists(image)) {
      stop("Choose an existing PNG or JPEG vignette image.")
    }
    extension <- tolower(tools::file_ext(image))
    if (!extension %in% c("png", "jpg", "jpeg")) stop("Use a PNG or JPEG vignette image.")
  }
  if (file.exists(directory) || !dir.create(directory, recursive = TRUE)) {
    stop("Choose a new folder for the prompt packet: ", directory)
  }

  framing <- c(participant = "Answer as one participant from this population.",
               random = "Predict the response of one uniformly selected participant from this population.",
               population = "Predict the distribution of responses across this population.")
  percent <- paste("Return one percentage for each allowed rating, in order.",
                   "The percentages must add up to 100.")
  base <- c(paste("Target population:", population), paste("Materials:", materials),
            if (!is.null(extension) && markers[1] < 0L) "Use the attached vignette image as part of the study materials.",
            paste("Rating question:", question),
            paste("Allowed ratings:", paste(ratings, collapse = ", ")),
            if (nzchar(anchors)) paste("Scale labels:", anchors))
  write_prompt <- function(name, instruction, format = NULL) {
    writeLines(enc2utf8(c(base, "", instruction, format)), file.path(directory, name),
               useBytes = TRUE)
  }
  write_prompt("01_D.A.txt", framing[["participant"]])
  write_prompt("02_G.A.txt", framing[["participant"]], "Return one allowed rating.")
  write_prompt("03_D.R.txt", framing[["random"]])
  write_prompt("04_G.R.txt", framing[["random"]], percent)
  write_prompt("05_D.P.txt", framing[["population"]])
  write_prompt("06_G.P.txt", framing[["population"]], percent)
  write_prompt("07_mean_SD.txt", "Predict the population mean and standard deviation on the rating scale.",
               "Return two numbers: the mean and the standard deviation, in original rating units.")

  attachment <- character()
  if (!is.null(extension)) {
    image_name <- paste0("vignette.", extension)
    if (!file.copy(image, file.path(directory, image_name))) stop("Could not copy the vignette image.")
    attachment <- paste("Attach", image_name, "to every model request in this packet.")
  }
  writeLines(c("Run all seven requests. Use a separate session for each request.",
               "For D.A, D.R and D.P, configure one decision choice per allowed rating.",
               "For G.A, repeat the same request independently and convert the ratings to proportions.",
               attachment), file.path(directory, "README.txt"))
  message("All seven prompts saved in ", directory, ".")
  invisible(directory)
}
