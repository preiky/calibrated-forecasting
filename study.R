# Copy this file to work/my_study.R and edit the settings below.
# Run source("work/my_study.R") from the RStudio project folder.
source("src/R/automate.R")  # Also loads the design helpers used below.

provider <- "ollama"        # "ollama" for the open models or "openai" for the API
calibration <- "without"    # "without" or "with" historical human data
output <- "work/my_forecast"
participant_repeats <- 20L   # G.A draws per presentation, in addition to six other requests.
execute <- FALSE            # Preview first. Set TRUE to send the requests.

study <- list(
  project_id = "new_study",
  population = "<Who will participate?>",
  question = "<Exact question participants will rate>",
  ratings = 1:5,             # Every allowed response; use c(...) for uneven scale points.
  anchors = "1 = <lowest label>; 5 = <highest label>",
  conditions = list(
    control = stimulus("<Control materials>"),
    treatment = stimulus("<Treatment materials>")
    # To attach an image, add image = "work/treatment.png" inside stimulus().
  )
  # With exactly two conditions, the default contrast is the second minus the first.
  # Define study$contrasts with planned_contrast() to customize it.
)

# For multiple conditions, images or item orders, see the planned-study
# section of your guide. Paste the chosen block here before running.
# ordered_conditions() creates one target per item, with presentations for each order.
# For a questionnaire composite, set study$composite with composite_score()
# and set study$ratings <- composite_ratings(study$composite).

history <- NULL
# For calibration = "with", register separate human projects locally.
# earlier <- history_design(c("control","message"), ratings=1:7,
#                          project_id="earlier_trial")
# history <- list(earlier_trial = history_project(study=earlier,
#                         counts="work/earlier_counts.csv"))
# Counts columns: condition, rating, count. With two conditions the default
# contrast is the second minus the first. A historical model run is optional.

# Preview checks your setup; execute = TRUE also sends requests and saves the forecast.
run_study(study, provider, calibration, output, participant_repeats, history, execute)
