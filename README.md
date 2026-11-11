# Calibrated forecasting

Four practical guides to predicting how people distribute their responses over an ordered rating scale. Each guide works through the same police study and shows how to substitute your own study materials and forecasts.

| Model family | With human data | Without human data |
| --- | --- | --- |
| Open models | [With human data](docs/Calibrated_forecast_OpenModel_with_human_data-1.md) | [Without human data](docs/Calibrated_forecast_OpenModel_without_human_data.md) |
| Proprietary models | [With human data](docs/Calibrated_forecast_ProprietaryModel_with_human_data.md) | [Without human data](docs/Calibrated_forecast_ProprietaryModel_without_human_data.md) |

Use the with-data guide when you have observed responses and corresponding forecasts from relevant historical groups. Use the fixed rule when that history is unavailable. Both return a probability distribution per condition and derive experimental contrasts from its means.

Run the commands from the repository root. Python 3.10 or newer downloads the original study data using its standard library. R 4.2 or newer prepares the observations, reconstructs rating distributions, applies calibration, and evaluates the forecasts using base R. The R scripts are tutorial implementations of the manuscript's procedures. The model interfaces run separately, and both model families use the same local CSV inputs.

[Police-study materials](https://doi.org/10.1007/s11292-026-09759-z) · [Authors' public data](https://osf.io/wrbg5/)
