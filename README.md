# Calibrated forecasting

Use this R guide to predict how participants will respond in a planned study. For example, if participants will rate a proposal on a scale from 1 to 7, you can forecast the percentage who will choose each rating and how much the average rating will differ between two versions of the proposal.

The R script asks language models to forecast responses to your study materials in several ways. By default, it reports two forecasts for each condition. The **calibrated forecast** combines and adjusts eight model predictions using calibration settings developed on ten research projects. The **equal-weight average** gives each of those same eight predicted distributions one eighth of the weight. Both forecasts use the same model requests.

## Choose your guide

- [Proprietary models accessed through the OpenAI API](docs/Calibrated_forecast_ProprietaryModel.md). The models run remotely, so you only need R, an internet connection and API access with billing enabled.
- [Open models run locally with Ollama](docs/Calibrated_forecast_OpenModel.md). Ollama runs on Windows, macOS and Linux. A supported NVIDIA graphics card can speed things up with CUDA, and Macs with an Apple M-series chip can use their built-in graphics. CPU-only runs are possible with enough memory, but can take substantially longer. Check [Ollama's hardware support](https://docs.ollama.com/gpu) and [installation requirements](https://ollama.com/download).

If terms such as Ollama, CUDA or GPU acceleration are new to you, we recommend starting with the proprietary model guide. Running the models through the API avoids local installation and hardware compatibility issues.

## Make your first forecast

1. Download and extract the [repository ZIP](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip). Open **Calibrated forecasting.Rproj** in RStudio, or set the extracted folder as your working directory in R.
2. Follow your chosen guide to install the R packages `curl` and `jsonlite` and set up the models. In a copy of [study.R](study.R), describe who will participate, what they will see, the question and response scale, and the conditions you plan to compare. Text alone is enough for a text-based study. Include an image when participants will see one.
3. Preview the prompts and the number of model requests, then run the forecast. R saves a figure and tables with both sets of predicted rating probabilities, the mean and standard deviation for each condition, and the differences you specified. If you later collect human responses for this study, you can compare them with the saved forecast.

To try the workflow first, each guide includes a short example and a larger mixed-design example. Both run in R with simulated model responses. [R examples](examples/synthetic_forecast_examples.R)
