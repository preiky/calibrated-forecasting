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
    control = list(text = "<Control materials>", image = NULL),
    treatment = list(text = "<Treatment materials>", image = NULL)
    # To use an image, replace NULL with a path such as "work/treatment.png".
  )
  # With exactly two conditions, the default contrast is the second minus the first.
  # Define study$contrasts with planned_contrast() to customize it.
)

# For multiple items or a mixed design, see "Choose the design for your study"
# in your guide. Paste the chosen block here, before the forecast runs.
# ordered_conditions() creates one target per item, with presentations for each order.

history <- NULL
# For calibration = "with", supply one entry per separate earlier project.
# history <- list(
#   earlier_project_a = list(directory = "work/project_a/target/inputs",
#                            counts = "work/project_a_counts.csv"),
#   earlier_project_b = list(study = historical_study,
#                            counts = "work/project_b_counts.csv")
# )
# Define historical_study using the same structure as study, with matching
# project_id and condition IDs distinct from the target study.

# Preview checks your setup; execute = TRUE also sends requests and saves the forecast.
run_study(study, provider, calibration, output, participant_repeats, history, execute)
