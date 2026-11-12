# Prospective hiring example. All probabilities and counts are synthetic.
source("src/R/calibration.R", local = TRUE)
source("src/R/prompts.R", local = TRUE)

make_example <- function(directory = "work/hiring_example") {
  if (file.exists(directory)) stop("Choose a new example folder: ", directory)
  target <- file.path(directory, "target")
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

  write_design <- function(folder, ids, centers, labels) {
    write.csv(data.frame(condition = ids, weight = rep(1 / length(ids), length(ids))),
              file.path(folder, "conditions.csv"), row.names = FALSE)
    write.csv(data.frame(contrast = rep(labels, each = 2), condition = ids,
                         coefficient = rep(c(-1, 1), length(labels)),
                         weight = rep(1 / length(labels), length(ids))),
              file.path(folder, "contrasts.csv"), row.names = FALSE)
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
  write_design(target, target_ids, c(49, 61), "degree_minus_no_degree")
  for (i in 1:2) {
    rows <- 2 * (i - 1) + 1:2
    project <- file.path(history, paste0("earlier_project_", i))
    inputs <- file.path(project, "inputs")
    dir.create(inputs, recursive = TRUE)
    write_design(inputs, history_ids[rows], c(43, 55, 54, 67)[rows], paste0("pilot", i, "_degree"))
    write_counts(file.path("history", paste0("earlier_project_", i), "counts.csv"),
                 history_ids[rows], c(45, 56, 57, 65)[rows])
  }
  write_counts("target_counts.csv", target_ids, c(50, 62))
  for (i in seq_along(target_ids)) {
    image <- file.path("docs/assets", paste0(gsub("_", "-", target_ids[i]), ".png"))
    make_forecast_prompts(
      file.path(directory, "prompts", target_ids[i]),
      population = "Adults aged 18 to 85 living in Sweden",
      materials = paste("Participants will see two applicant profiles and a hiring manager's interview decisions.",
                        "Use the image to see which applicant the manager invites."),
      question = "How moral do you think the hiring manager seems as a person?",
      ratings = ratings,
      anchors = "0 = Not at all moral; 100 = Extremely moral",
      image = image
    )
  }

  message("Example files created in ", directory, ".")
  invisible(directory)
}
