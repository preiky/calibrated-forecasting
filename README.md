# Calibrated forecasting

Use these guides to forecast responses on an ordered rating scale. Edit the [study file](study.R) with your population, materials, rating scale and any vignette images. The R script submits the model requests and saves a figure, predicted distributions and planned contrasts.

| Model family | With historical human data | Without human data |
| --- | --- | --- |
| Open with local Ollama | [With human data](docs/Calibrated_forecast_OpenModel_with_human_data-1.md) | [Without human data](docs/Calibrated_forecast_OpenModel_without_human_data.md) |
| Proprietary with the OpenAI API | [With human data](docs/Calibrated_forecast_ProprietaryModel_with_human_data.md) | [Without human data](docs/Calibrated_forecast_ProprietaryModel_without_human_data.md) |

The with-data procedure fits on relevant human responses and matching forecasts from separate earlier projects, with equal total weight per project. Each guide explains model setup, how to run the study and how to interpret the figure and output tables. Each guide includes ready-to-use R commands for image stimuli, contrasts across three or more means, multiple items and counterbalancing. A synthetic example lets you try the workflow and see the resulting figure without making model requests.

## Try it without an API key

Follow the [illustrated Shiny app walkthrough](docs/Shiny_app_walkthrough.md) to fill in a blank **Forecast my study** form with a synthetic 2 × 3 × 4 mixed design. The offline practice launcher lets you enter materials, import earlier projects, run both calibration modes and evaluate the saved forecast.

Open the RStudio project from the downloaded ZIP. Install the packages once, then choose the R example or the local app:

```r
install.packages(c("curl", "jsonlite", "shiny"))
source("practice.R")   # Run the example and open the figure.
# Or run this instead to open the app in the RStudio Viewer:
source("start_app.R")
```

The examples run both calibration procedures on synthetic inputs. With human data, the example starts from response exports for three earlier projects (between, within and mixed), each with its own scale. Without human data, it forecasts the three target conditions from synthetic model responses only. Each run writes a figure, tables and an editable R template under `work/`.

The local Shiny app collects model responses and calibrates the forecast. Under **Forecast my study**, enter a project ID, the population, the question and response scale, then enter each condition's text or attach an image. Choose a model family and check the planned request count before running.

- **With historical human data:** For each earlier project, point to its saved forecast run and select the survey CSV. Pick the columns that identify the rating and target, or map one rating column per item. Already tabulated counts also work. If you do not have model forecasts for an earlier study, run that study on its own first and reuse the saved run folder.
- **After the new study:** Under **Evaluate after collecting responses**, select the new study's survey CSV. The app compares the observed responses with the saved forecast without fitting on them.

Under **Design**, choose between, crossed between, within, mixed, or custom presentations. Enter the conditions or items, then add group instructions as needed. For sequential items, choose fixed order, cyclic counterbalancing, or enter your own sequences and assignment weights for each group. For example, `2: item_1, item_2` and `1: item_2, item_1` assign the two orders in a 2:1 ratio. The schedule preview shows the assignment shares. For an earlier image in a sequence, supply a short description; the model receives the current image and that description. For displays with multiple images shown together, combine them into a single image file.

Under **Planned comparisons**, select a reference, compare the averages of two sets of targets, or enter named coefficients for a planned contrast or interaction. The displayed target IDs are also the codes to match in survey imports. The app forecasts marginal distributions, not within-person covariance.

If several questions measure one outcome, choose **Composite score from several questions**. Specify the items, common rating scale, reverse scoring and missing-response rule. The app forecasts the participant-level mean or sum and can apply the same rule when importing [raw questionnaire responses](docs/Survey_and_run_review.md#composite-scores).

Each earlier project can use its own design, items, rating scale and contrasts. Select **Collect forecasts for this earlier study** to enter it directly, **Reuse a saved run** if forecasts already exist, or **Combine saved parts into one project** for several parts, including parts with different scales. Import the matching survey CSV for each project or part. The app opens in the RStudio Viewer. Import UTF-8 survey files with comma, semicolon, or tab separators. Semicolon-separated exports also support decimal commas.

Use [the survey and run guide](docs/Survey_and_run_review.md) to map historical files, preview the model requests and resume an interrupted run. **Open a saved forecast** also lets you load a completed run in a later session for export and evaluation.

The [Shinylive browser version](docs/Browser_demo.md) can be exported to a static HTTPS site for demos and calibration of existing forecasts. A hosted copy does not need a local Shiny port.

## Run a forecast for your study

Download the [ZIP from GitHub](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip) and extract it. You can also open the [repository](https://github.com/preiky/calibrated-forecasting) and choose **Code → Download ZIP**. Install [R](https://cran.r-project.org/) and [RStudio Desktop](https://posit.co/download/rstudio-desktop/) if needed, then open **Calibrated forecasting.Rproj** in the extracted folder.

Follow the guide for your model family and whether you have relevant historical data. Preview the request count before sending model requests. The planned study in the [HTML demonstration](docs/Calibrated_forecasting_demo.html) uses synthetic inputs. Download that file to open it in a browser.

If you use Git, the equivalent download is:

```sh
git clone https://github.com/preiky/calibrated-forecasting.git
```
