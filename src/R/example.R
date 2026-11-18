# Prospective hiring example. All probabilities and counts are synthetic.
source("src/R/forecast.R", local = TRUE)
source("src/R/prompts.R", local = TRUE)
source("src/R/design.R", local = TRUE)

make_example <- function(directory = "work/hiring_example", three_conditions = FALSE) {
  if (file.exists(directory)) stop("Choose a new example folder: ", directory)
  target <- file.path(directory, "target")
  if (three_conditions) target <- file.path(target, "inputs")
  history <- file.path(directory, "history")
  dir.create(target, recursive = TRUE)
  dir.create(history)
  ratings <- 0:100
  offsets <- setNames(c(0, -3, 4, -5, -1, 3), direct_sources)
  spreads <- setNames(c(19, 17, 17, 9, 20, 18), direct_sources)

  distribution <- function(center, spread) {
    probability <- dnorm(ratings, center, spread)
    probability / sum(probability)
  }

  write_design <- function(folder, ids, centers, comparisons) {
    write.csv(data.frame(condition = ids, weight = rep(1 / length(ids), length(ids))),
              file.path(folder, "conditions.csv"), row.names = FALSE)
    write.csv(comparisons, file.path(folder, "contrasts.csv"), row.names = FALSE)
    direct <- do.call(rbind, lapply(seq_along(ids), function(i) {
      do.call(rbind, lapply(direct_sources, function(method) {
        data.frame(condition = ids[i], source = method, rating = ratings,
                   probability = distribution(centers[i] + offsets[method], spreads[method]))
      }))
    }))
    write.csv(direct, file.path(folder, "direct.csv"), row.names = FALSE)
    write.csv(data.frame(condition = ids, mean = centers + 2, sd = 18, weight = 1),
              file.path(folder, "moments.csv"), row.names = FALSE)
  }

  write_counts <- function(name, ids, centers) {
    counts <- do.call(rbind, lapply(seq_along(ids), function(i) {
      data.frame(condition = ids[i], rating = ratings,
                 count = round(500 * distribution(centers[i], 19)))
    }))
    write.csv(counts, file.path(directory, name), row.names = FALSE)
  }

  target_ids <- c("no_university_degree", "university_degree")
  history_ids <- c("pilot1_no_degree", "pilot1_degree", "pilot2_no_degree", "pilot2_degree")
  centers <- c(49, 61)
  comparisons <- planned_contrast("degree_minus_no_degree",
                                  setNames(c(-1, 1), target_ids))
  if (three_conditions) {
    target_ids <- c(target_ids, "degree_with_explanation")
    centers <- c(centers, 67)
    comparisons <- hiring_comparisons(target_ids)
  }
  write_design(target, target_ids, centers, comparisons)
  for (i in 1:2) {
    rows <- 2 * (i - 1) + 1:2
    project <- file.path(history, paste0("earlier_project_", i))
    inputs <- file.path(project, "inputs")
    dir.create(inputs, recursive = TRUE)
    prior <- history_design(history_ids[rows], ratings,
      planned_contrast(paste0("pilot", i, "_degree"), setNames(c(-1, 1), history_ids[rows])))
    saveRDS(v9_history_design(prior), file.path(inputs, "history_design.rds"))
    write_counts(file.path("history", paste0("earlier_project_", i), "counts.csv"),
                 history_ids[rows], c(45, 56, 57, 65)[rows])
  }
  write_counts("target_counts.csv", target_ids, centers + 1)
  for (i in seq_along(target_ids)) {
    image_id <- if (i == 3L) "university_degree" else target_ids[i]
    image <- file.path("docs/assets", paste0(gsub("_", "-", image_id), ".png"))
    explanation <- if (i == 3L) "The manager says that a university degree is relevant to the work." else ""
    make_forecast_prompts(
      file.path(directory, "prompts", target_ids[i]),
      population = "Adults aged 18 to 85 living in Sweden",
      materials = paste("Participants will see two applicant profiles and a hiring manager's interview decisions.",
                        "Use the image to see which applicant the manager invites.", explanation),
      question = "How moral do you think the hiring manager seems as a person?",
      ratings = ratings,
      anchors = "0 = Not at all moral; 100 = Extremely moral",
      image = image
    )
  }

  message("Example files created in ", directory, ".")
  invisible(directory)
}

hiring_comparisons <- function(ids) {
  rbind(compare_to_reference(ids, reference = ids[1]),
        compare_mean_sets("average_degree_minus_no_degree", positive = ids[2:3], negative = ids[1]))
}

# Reproduce a three-condition forecast without a provider or API key.
run_hiring_example <- function(calibration = c("without", "with"),
                               output = file.path("work", paste0("hiring_", match.arg(calibration)))) {
  calibration <- match.arg(calibration)
  make_example(output, three_conditions = TRUE)
  previous <- if (calibration == "with") unlist(lapply(1:2, function(i) {
    file.path(output, "history", paste0("earlier_project_", i), c("inputs", "counts.csv"))
  }), use.names = FALSE) else character()
  do.call(run_forecast, as.list(c(calibration, file.path(output, "target", "inputs"),
                                file.path(output, "forecast"), previous)))
  invisible(output)
}
