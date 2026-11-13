# Calibrated forecasting

Use these guides to forecast responses on an ordered rating scale. Edit the [study file](study.R) with your population, materials, rating scale and any vignette images. The R script submits the model requests and saves a figure, predicted distributions and planned contrasts.

| Model family | With historical human data | Without human data |
| --- | --- | --- |
| Open with local Ollama | [With human data](docs/Calibrated_forecast_OpenModel_with_human_data-1.md) | [Without human data](docs/Calibrated_forecast_OpenModel_without_human_data.md) |
| Proprietary with the OpenAI API | [With human data](docs/Calibrated_forecast_ProprietaryModel_with_human_data.md) | [Without human data](docs/Calibrated_forecast_ProprietaryModel_without_human_data.md) |

The with-data procedure fits on relevant human responses and matching forecasts from separate earlier projects, with equal total weight per project. Each guide explains model setup, how to run the study and how to interpret the figure and output tables. Each guide includes ready-to-use R commands for image stimuli, contrasts across three or more means, multiple items and counterbalancing. A synthetic example lets you try the workflow and see the resulting figure without making model requests.

## Try it without an API key

Open the RStudio project from the downloaded ZIP. Install the packages once, then choose the R example or the local app:

```r
install.packages(c("curl", "jsonlite", "shiny"))
source("practice.R")   # Run the example and open the figure.
# Or run this instead to choose the method in the browser:
source("start_app.R")
```

The examples run both calibration procedures on synthetic inputs. With human data, the example starts from response exports for three earlier projects (between, within and mixed), each with its own scale. Without human data, it forecasts the three target conditions from synthetic model responses only. Each run writes a figure, tables and an editable R template under `work/`.

The local app runs both examples and accepts study text, images and contrasts for a real forecast with Ollama or OpenAI. For with-data runs in the app, supply prepared historical run folders and counts. Use the R template for custom order schedules, interactions and generating missing historical forecasts. The app opens in your browser and uses a loopback connection on your own computer. It is not a hosted service.

The [Shinylive browser version](docs/Browser_demo.md) can be exported to a static HTTPS site for demos and calibration of existing forecasts. A hosted copy does not need a local Shiny port.

## Run a forecast for your study

Download the [ZIP from GitHub](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip) and extract it. You can also open the [repository](https://github.com/preiky/calibrated-forecasting) and choose **Code → Download ZIP**. Install [R](https://cran.r-project.org/) and [RStudio Desktop](https://posit.co/download/rstudio-desktop/) if needed, then open **Calibrated forecasting.Rproj** in the extracted folder.

Follow the guide for your model family and whether you have relevant historical data. Preview the request count before sending model requests. The planned study in the [HTML demonstration](docs/Calibrated_forecasting_demo.html) uses synthetic inputs. Download that file to open it in a browser.

If you use Git, the equivalent download is:

```sh
git clone https://github.com/preiky/calibrated-forecasting.git
```
