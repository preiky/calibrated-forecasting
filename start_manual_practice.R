# Run source("start_manual_practice.R") from the RStudio project.
source("src/R/practice.R")
source("src/R/factorial_example.R")
source("src/R/manual_practice.R")
prepare_manual_practice()
local({
  old <- options(forecast.manual_practice = TRUE)
  on.exit(options(old))
  source("start_app.R")
})
