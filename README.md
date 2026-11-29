# Calibrated forecasting

Use this R guide to predict how participants will respond in a planned study. For example, if participants will rate a proposal on a scale from 1 to 7, you can forecast the percentage who will choose each rating and how much the average rating will differ between two versions of the proposal.

The R script asks language models to forecast responses to your study materials in several ways. By default, it reports two forecasts for each condition. The **calibrated forecast** combines and adjusts eight model predictions using calibration settings developed on ten research projects. The **equal-weight average** gives each of those same eight predicted distributions one eighth of the weight. Both forecasts use the same model requests.

## Choose your guide

- [Proprietary models accessed through the OpenAI API](docs/Calibrated_forecast_ProprietaryModel.md). The models run remotely, so you only need R, an internet connection and API access.
- [Open models run locally with Ollama](docs/Calibrated_forecast_OpenModel.md). Ollama runs on Windows, macOS and Linux. A supported NVIDIA graphics card can speed things up with CUDA, and Macs with an Apple M-series chip generally runs smoothly. CPU-only runs are possible with enough memory, but can take substantially longer. Check [Ollama's hardware support](https://docs.ollama.com/gpu) and [installation requirements](https://ollama.com/download), before proceeding with the local model gudie.

For a simpler setup, we recommend starting with the proprietary model guide. The models run remotely through the API, so there are fewer local installation and hardware compatibility issues to troubleshoot.
