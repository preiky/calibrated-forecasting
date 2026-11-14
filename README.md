# Calibrated forecasting

Choose the guide for your model family and whether you have earlier human responses paired with matching model forecasts. Each guide covers study design, model requests, calibration and evaluation in R.

| Model family | With historical human data | Without human data |
| --- | --- | --- |
| Open models via local Ollama | [With human data](docs/Calibrated_forecast_OpenModel_with_human_data-1.md) | [Without human data](docs/Calibrated_forecast_OpenModel_without_human_data.md) |
| Proprietary models via the OpenAI API | [With human data](docs/Calibrated_forecast_ProprietaryModel_with_human_data.md) | [Without human data](docs/Calibrated_forecast_ProprietaryModel_without_human_data.md) |

## Get started

Download and extract the [repository ZIP](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip). Open **Calibrated forecasting.Rproj** in RStudio, or use the extracted folder as your R working directory. If you use Git, the equivalent download is `git clone https://github.com/preiky/calibrated-forecasting.git`.

Install `curl` and `jsonlite` in R. Follow your guide to set up the models, then edit a copy of [study.R](study.R) with your population, materials, rating scale and contrasts. Check the request count and prompts before running. The forecast folder contains predicted distributions, a figure, cell means and SDs, and the planned contrasts.

Each guide includes a complete synthetic 2 × 3 × 4 mixed-design exercise that runs in R and saves a forecast figure and evaluation results. The two guides with historical data also show how to prepare and check earlier survey files for different designs and response layouts.
