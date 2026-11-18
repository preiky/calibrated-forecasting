# Calibrated forecasting

Use this R guide to predict how participants will respond in a planned study. For example, if participants will rate a proposal on a scale from 1 to 7, you can forecast the percentage who will choose each rating and how much the average rating will differ between two versions of the proposal.

The R script asks language models to forecast responses to your study materials in several ways. Calibration combines those forecasts into one predicted response distribution for each condition. The same procedure works with open and proprietary models.

## Choose your guide

Both routes collect model forecasts for the **new study**. The choice depends on what you have from **earlier studies**.

- **Without access to human data.** You only need the design of your planned study. The script uses calibration settings developed on ten research projects.
- **With access to human data.** You also provide responses from at least one earlier study. For each study, supply the individual ratings or the number of people who chose each rating in each condition, along with the rating scale, condition labels and planned comparisons. These data help calibrate the shape of the predicted distributions and the size of differences between conditions. You do not need model forecasts or stimulus images from the earlier studies.

Choose the row for the models you want to use and the column for the data you have.

| Models | Without access to human data | With access to human data |
| --- | --- | --- |
| Open models run locally with Ollama | [Open models without human data](docs/Calibrated_forecast_OpenModel_without_human_data.md) | [Open models with human data](docs/Calibrated_forecast_OpenModel_with_human_data.md) |
| Proprietary models accessed through the OpenAI API | [Proprietary models without human data](docs/Calibrated_forecast_ProprietaryModel_without_human_data.md) | [Proprietary models with human data](docs/Calibrated_forecast_ProprietaryModel_with_human_data.md) |

## Make your first forecast

1. Download and extract the [repository ZIP](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip). Open **Calibrated forecasting.Rproj** in RStudio, or set the extracted folder as your working directory in R.
2. Follow your chosen guide to install the R packages `curl` and `jsonlite` and set up the models. In a copy of [study.R](study.R), describe who will participate, what they will see, the question and response scale, and the conditions you plan to compare. Text alone is enough for a text-based study. Include an image when participants will see one.
3. Preview the prompts and the number of model requests, then run the forecast. R saves a figure and tables with the predicted ratings, the mean and standard deviation for each condition, and the differences you specified. If you later collect human responses for this study, you can compare them with the saved forecast.

To try the workflow first, each guide includes a short hiring example and a larger mixed-design example. Both run in R with simulated model responses. [R examples](examples/forecasts.R)

<details>
<summary>Already collected model forecasts for your planned study?</summary>

You can reuse model outputs saved by these guides. For a forecast without historical human data, run the following from the repository folder and choose a new output folder. The guides with human data also show how to reuse a saved study design alongside its human response counts.

```r
source("src/R/forecast.R")
run_forecast("without", "work/my_forecast/target/inputs", "work/recalibrated_forecast")
```

</details>
