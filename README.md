# Calibrated forecasting

Use these guides to forecast responses on an ordered rating scale. Edit the [study file](study.R) with your population, materials, rating scale and any vignette images. The R script submits the model requests and saves a figure, predicted distributions and planned contrasts.

| Model family | With historical human data | Without human data |
| --- | --- | --- |
| Open with local Ollama | [With human data](docs/Calibrated_forecast_OpenModel_with_human_data-1.md) | [Without human data](docs/Calibrated_forecast_OpenModel_without_human_data.md) |
| Proprietary with the OpenAI API | [With human data](docs/Calibrated_forecast_ProprietaryModel_with_human_data.md) | [Without human data](docs/Calibrated_forecast_ProprietaryModel_without_human_data.md) |

The with-data procedure fits on relevant human responses and matching forecasts from separate earlier projects, with equal total weight per project. Each guide explains model setup, how to run the study and how to interpret the figure and output tables. Each guide includes ready-to-use R commands for image stimuli, contrasts across three or more means, multiple items and counterbalancing. A synthetic example lets you try the workflow and see the resulting figure without making model requests.

## Run a forecast for your study

Download the [ZIP from GitHub](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip) and extract it. You can also open the [repository](https://github.com/preiky/calibrated-forecasting) and choose **Code → Download ZIP**. Install [R](https://cran.r-project.org/) and [RStudio Desktop](https://posit.co/download/rstudio-desktop/) if needed, then open **Calibrated forecasting.Rproj** in the extracted folder.

Follow the guide for your model family and whether you have relevant historical data. Preview the request count before sending model requests. The planned study in the [HTML demonstration](docs/Calibrated_forecasting_demo.html) uses synthetic inputs. Download that file to open it in a browser.

If you use Git, the equivalent download is:

```sh
git clone https://github.com/preiky/calibrated-forecasting.git
```
