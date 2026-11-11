# Calibrated forecasting

Use the local tool to forecast how people will respond on an ordered rating scale. Prepare model instructions and spreadsheet templates, combine your model forecasts, and download the predicted distributions and contrasts.

| Model family | With historical human data | Without human data |
| --- | --- | --- |
| Open | [With human data](docs/Calibrated_forecast_OpenModel_with_human_data-1.md) | [Without human data](docs/Calibrated_forecast_OpenModel_without_human_data.md) |
| Proprietary | [With human data](docs/Calibrated_forecast_ProprietaryModel_with_human_data.md) | [Without human data](docs/Calibrated_forecast_ProprietaryModel_without_human_data.md) |

Choose **with human data** if you have observed ratings and corresponding forecasts from relevant historical groups. Otherwise choose **without human data**.

## Get started

1. Open the [project page on GitHub](https://github.com/preiky/calibrated-forecasting). GitHub hosts the instructions and code. Click the green **Code** button, then **Download ZIP**, or use the [direct ZIP download](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip). Sign in with an account that has access to the private project.
2. Extract the ZIP. On Windows, right-click it and choose **Extract All**. On macOS, double-click it. Open the extracted `calibrated-forecasting-main` folder.
3. Install [R](https://cran.r-project.org/) and then [RStudio Desktop](https://posit.co/download/rstudio-desktop/). Both are available free of charge. If they are already installed, use your existing installation.
4. Double-click **Calibrated forecasting.Rproj** in the extracted folder. In RStudio, click **Console**, paste the line below, and press Enter. The first launch installs the Shiny package from CRAN if needed. The tool then opens in your browser and runs on your computer.

```r
source("start.R")
```

Choose **Synthetic example** to try either method. To use your own study, prepare model instructions and input files in the tool, then supply the model outputs from the interfaces in your guide. Calibration and evaluation run locally in R.

If you already use Git, you can download the same code with:

```sh
git clone https://github.com/preiky/calibrated-forecasting.git
```
