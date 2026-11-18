# Calibrated forecasting

All four R guides use **V9**, a common calibration for open and proprietary models. Choose the provider for collecting forecasts for your **planned study**, then choose the data you can supply.

| What to prepare | Without historical human data | With historical human data |
| --- | --- | --- |
| New study | Population, materials, rating scale, condition IDs and planned contrasts | Same |
| New model forecasts | R collects six direct forecasts and a separate population mean/SD forecast | Same |
| Earlier projects | No files required | At least one other project's human responses or counts, scale, condition IDs and planned contrasts |
| Historical model forecasts | None required | None required |

V9 ships with settings estimated on ten development projects. “Without human data” means the researcher supplies no human outcomes at prediction time. The historical option uses previous human responses to inform distribution shape, differences between scenarios and typical effect size. Reserve the new study's human responses for evaluation after saving the forecast.

| Model family | With historical human data | Without human data |
| --- | --- | --- |
| Open models via local Ollama | [With human data](docs/Calibrated_forecast_OpenModel_with_human_data.md) | [Without human data](docs/Calibrated_forecast_OpenModel_without_human_data.md) |
| Proprietary models via the OpenAI API | [With human data](docs/Calibrated_forecast_ProprietaryModel_with_human_data.md) | [Without human data](docs/Calibrated_forecast_ProprietaryModel_without_human_data.md) |

## Get started

Download and extract the [repository ZIP](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip). Open **Calibrated forecasting.Rproj** in RStudio, or use the extracted folder as your R working directory. If you use Git, the equivalent download is `git clone https://github.com/preiky/calibrated-forecasting.git`.

Install `curl` and `jsonlite` in R. Follow your guide to set up the models, then edit a copy of [study.R](study.R) with your population, materials, rating scale and contrasts. Check the request count and prompts before running. The forecast folder contains predicted distributions, a figure, cell means and SDs, and the planned contrasts.

For a text-only study, enter the text participants will see in each condition. Attach an image only when the study uses one. Historical projects can be supplied through their design and human ratings alone.

To try V9 offline, the [R examples](examples/forecasts.R) include a short hiring study and a full mixed-design study. Each guide shows how to run both and interpret their outputs.

## Reuse a completed forecast

If you already collected the planned study's model outputs with an earlier guide, you can apply V9 to the saved inputs in R. Choose a new output folder for each calibration.

```r
source("src/R/forecast.R")
run_forecast("without", "work/my_forecast/target/inputs", "work/my_forecast_v9")
```

For historical calibration, the with-data guides show how to register each earlier project using its design and human response counts. Existing study scripts can still use a saved run to recover its design. V9 derives distribution shape and effect information from the counts and does not use an observed SD override.
