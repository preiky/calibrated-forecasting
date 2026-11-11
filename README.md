# Calibrated forecasting

Use these guides to forecast responses on an ordered rating scale before collecting or examining the outcomes of your study. For each condition, prepare the study materials, obtain six direct forecasts and a separate mean-and-SD forecast, and combine them in R.

| Model family | With historical human data | Without human data |
| --- | --- | --- |
| Open | [With human data](docs/Calibrated_forecast_OpenModel_with_human_data-1.md) | [Without human data](docs/Calibrated_forecast_OpenModel_without_human_data.md) |
| Proprietary | [With human data](docs/Calibrated_forecast_ProprietaryModel_with_human_data.md) | [Without human data](docs/Calibrated_forecast_ProprietaryModel_without_human_data.md) |

## Run a forecast for your study

Download the [ZIP from GitHub](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip) and extract it. You can also open the [repository](https://github.com/preiky/calibrated-forecasting) and choose **Code → Download ZIP**. Open **Calibrated forecasting.Rproj** in the extracted folder. If needed, install [R](https://cran.r-project.org/) and [RStudio Desktop](https://posit.co/download/rstudio-desktop/) first. Paste the code blocks below into the RStudio **Console**.

Follow the guide for your model family. Choose the with-data procedure if you have relevant historical human responses and corresponding forecasts. The R code prepares all the required prompts, including any vignette images, and combines the model outputs you enter. Submit the model requests in the interfaces specified in your guide.

## Worked example

The guides also show a planned study of hiring judgments among adults aged 18 to 85 living in Sweden. The example numbers are synthetic. Download [the HTML demonstration](docs/Calibrated_forecasting_demo.html) and open it in a browser to read the inputs and results.

If you use Git, the equivalent download is:

```sh
git clone https://github.com/preiky/calibrated-forecasting.git
```
