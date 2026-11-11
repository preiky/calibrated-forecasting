# Calibrated forecasting

Use this project to predict how people will respond on an ordered rating scale. Each guide covers the full set of model requests and shows how to combine their results in R. The worked example uses an English adaptation of the Swedish Norstat hiring vignette and synthetic forecast values.

| Model family | With historical human data | Without human data |
| --- | --- | --- |
| Open | [With human data](docs/Calibrated_forecast_OpenModel_with_human_data-1.md) | [Without human data](docs/Calibrated_forecast_OpenModel_without_human_data.md) |
| Proprietary | [With human data](docs/Calibrated_forecast_ProprietaryModel_with_human_data.md) | [Without human data](docs/Calibrated_forecast_ProprietaryModel_without_human_data.md) |

## View the demonstration

Read the filled example directly in a guide, or open [the browser demonstration file](docs/Calibrated_forecasting_demo.html), click its download icon and open the saved HTML file. The demo uses synthetic values and runs without a local server.

## Run your own study

1. Open the [project page on GitHub](https://github.com/preiky/calibrated-forecasting). Click **Code → Download ZIP** or use the [direct ZIP link](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip). Sign in with an account that has access to the private repository.
2. Extract the ZIP. On Windows, right-click it and choose **Extract All**. On macOS, double-click it.
3. Install [R](https://cran.r-project.org/) and then [RStudio Desktop](https://posit.co/download/rstudio-desktop/) if needed. Open **Calibrated forecasting.Rproj** in the extracted folder. Paste the R commands below into the **Console** and press Enter.

Choose the guide that matches your model family and whether you have relevant historical human responses. Run all six direct forecasts and one separate mean-and-SD request for each condition. Each request can include a vignette image. R reads the resulting numerical forecasts and runs the calibration.

If you already use Git, you can download the same code with:

```sh
git clone https://github.com/preiky/calibrated-forecasting.git
```
