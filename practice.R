# Open the RStudio project, then run source("practice.R") in the Console.
source("src/R/practice.R")

calibration <- "with"  # Change to "without" to omit the earlier human responses.
studies <- practice_studies()
# Inspect studies$target and the three studies$earlier_* entries in RStudio.
# For real inputs use study.R; never use synthetic forecasts to calibrate a real study.
example_run <- run_practice(calibration, studies = studies)
forecast_results(example_run)
