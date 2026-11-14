# A 2 × 3 × 4 mixed design in R

Suppose we plan a study of support for municipal proposals among adults aged 18 to 85 living in Sweden. The study is hypothetical and the exercise uses simulated model and survey responses. The code runs locally using R.

## Define the study

| Factor | Levels | Assignment |
| --- | --- | --- |
| Message frame | Plain, benefits-focused | Between participants |
| Source | Council, experts, residents' association | Between participants |
| Proposal | Park, bus routes, cycle paths, street trees | Within participants |

Open [practice_factorial.R](../practice_factorial.R) to see the complete study definition. Each person belongs to one of six frame-by-source groups and rates all four proposals. The script uses `ordered_conditions()` once per group with four cyclic orders. That produces 24 target IDs and 96 presentations. Use the [design reference](Survey_and_run_review.md#study-designs-and-presentations) to specify different schedules across groups, fixed orders, simultaneous stimuli or custom presentations.

The park stimulus uses `[[IMAGE]]` between two text blocks. Its `prior_text` describes the image for later proposals. The rating outcome is the mean of support, reverse-scored worry and acceptability, requiring at least two responses. For responses 4, 2 and 3, reversing worry yields 4, 4 and 3, giving 3.67. The script constructs three planned contrasts. It compares the two frames across all sources, compares the frames for the council and compares the framing difference for experts against the council.

## Run both forecasts

From the project folder:

```r
install.packages("jsonlite")  # Once
source("practice_factorial.R")
```

The script runs the same study twice, previews both request counts and saves each result. The no-history run uses 768 synthetic requests, with six single requests and two generative participant draws per presentation. The with-history run additionally generates matching model responses for separate earlier between, within and mixed projects. Each earlier project has its own scale and CSV layout. The script prints the usable historical counts.

For your own study, copy `study.R` to `work/my_study.R` and adapt the design and outcome from the practice script. Use the main guide for your model family to set the provider and prepare it for real model calls. Keep `execute <- FALSE` until you check the output of `forecast_presentations()` and use `preview_forecast_request()` to inspect the scenarios and image placement. If you have historical responses, use the [history setup examples](Survey_and_run_review.md#assemble-historical-projects) to define a previous study, reuse a saved model run or combine several saved parts.

## Inspect and evaluate

```r
results <- forecast_results(practice_runs[["with"]], show_plot = FALSE)
head(results$conditions)
results$contrasts
results$figure
read.csv(file.path(practice_runs[["with"]], "scores", "summary.csv"))
```

Replace `"with"` with `"without"` to read the other forecast. Each PNG contains the 24 distributions, their means and SDs and a summary of the planned contrasts. A standardized contrast divides the predicted mean difference by a marginal SD. The figure uses the same scale across targets.

After saving both forecasts, the script generates a new raw survey file and scores it with the saved composite rule. It retains five participants per target and excludes one with too few answers. The evaluation compares these held-out outcomes with the saved distributions and contrasts. See the [R reference](Survey_and_run_review.md#open-saved-results-and-evaluate) for importing your own survey, reopening results and recovering an interrupted forecast.
