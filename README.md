# Calibrated forecasting

Choose the guide for your model family and whether you have historical human responses. Each guide covers study design, model requests, calibration and evaluation in R.

| Model family | With historical human data | Without human data |
| --- | --- | --- |
| Open models via local Ollama | [With human data](docs/Calibrated_forecast_OpenModel_with_human_data-1.md) | [Without human data](docs/Calibrated_forecast_OpenModel_without_human_data.md) |
| Proprietary models via the OpenAI API | [With human data](docs/Calibrated_forecast_ProprietaryModel_with_human_data.md) | [Without human data](docs/Calibrated_forecast_ProprietaryModel_without_human_data.md) |

## Get started

Download and extract the [repository ZIP](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip). Open **Calibrated forecasting.Rproj** in RStudio, or use the extracted folder as your R working directory. If you use Git, the equivalent download is `git clone https://github.com/preiky/calibrated-forecasting.git`.

Install `curl` and `jsonlite` in R. Follow your guide to set up the models, then edit a copy of [study.R](study.R) with your population, materials, rating scale and contrasts. Check the request count and prompts before running. The forecast folder contains predicted distributions, a figure, cell means and SDs, and the planned contrasts.

The [R reference](docs/Survey_and_run_review.md) covers group-specific presentation schedules, images, composite outcomes, survey formats, historical projects, request preview, recovery and evaluation. The with-data method fits on separate earlier projects with matching model forecasts. The new study's observed outcomes are used for evaluation after saving the forecast.

## Try the R workflow with synthetic inputs

```r
install.packages(c("curl", "jsonlite"))
source("practice_factorial.R")
```

The [factorial walkthrough](docs/R_factorial_walkthrough.md) runs a synthetic 2 × 3 × 4 mixed design in both calibration modes, with counterbalancing, an image, a composite outcome and a separate evaluation file. The exercises generate inputs and results under `work/`. For the shorter three-condition example, run `source("practice.R")`.
