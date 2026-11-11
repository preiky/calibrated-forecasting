# Copy this file to work/my_study.R and edit the settings below.
# Run source("work/my_study.R") from the RStudio project folder.

provider <- "ollama"        # "ollama" for the open models or "openai" for the API
calibration <- "without"    # "without" or "with" historical human data
output <- "work/my_forecast"
participant_repeats <- 20L
execute <- FALSE            # Preview first. Set TRUE to send the requests.

study <- list(
  population = "<Who will participate?>",
  question = "<Exact question participants will rate>",
  ratings = 1:5,
  anchors = "1 = <lowest label>; 5 = <highest label>",
  conditions = list(
    control = list(text = "<Control materials>", image = NULL),
    treatment = list(text = "<Treatment materials>", image = NULL)
    # To use an image, replace NULL with a path such as "work/treatment.png".
  )
  # With exactly two conditions, the default contrast is the second minus the first.
  # Add contrasts = data.frame(contrast, condition, coefficient, weight) to customize it.
)

history <- NULL
# For calibration = "with", supply ONE of:
# history <- list(directory = "work/historical_inputs", counts = "work/historical_counts.csv")
# history <- list(study = historical_study, counts = "work/historical_counts.csv")
# Define historical_study using the same structure as study, with distinct condition IDs.

source("src/R/automate.R")
run_study(study, provider, calibration, output, participant_repeats, history, execute)
