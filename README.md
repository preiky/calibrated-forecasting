# Calibrated forecasting

This repository accompanies our article and provides two forecasting guides, one for the open models and one for the proprietary models used in the study.

## Choose your guide

- [Proprietary models accessed through the OpenAI API](docs/Calibrated_forecast_ProprietaryModel.md). The models run remotely, so you only need R, an internet connection and API access.
- [Open models run locally with Ollama](docs/Calibrated_forecast_OpenModel.md). Ollama runs on Windows, macOS and Linux. A supported NVIDIA graphics card can speed things up with CUDA, and Macs with an Apple M-series chip generally runs smoothly. CPU-only runs are possible with enough memory, but can take substantially longer. Check [Ollama's hardware support](https://docs.ollama.com/gpu) and [installation requirements](https://ollama.com/download), before proceeding with the local model gudie.

For a simpler setup, we recommend starting with the proprietary model guide. The models run remotely through the API, so there are fewer local installation and hardware compatibility issues to troubleshoot.

## Citation

If you use this guide or its code in your research, please cite the accompanying preprint.

Bauer, O., de León Olsson, O., Erlandsson, A., & Västfjäll, D. (2026). *Combined language-model forecasts outperform the best single method for predicting moral judgment experiments*. PsyArXiv. [https://doi.org/10.31234/kcape](https://doi.org/10.31234/kcape)
