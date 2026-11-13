# Calibrated forecasting in a browser

The Shinylive version runs R in the browser. Visitors open an HTTPS link; they do not need RStudio, a local Shiny server, Ollama, or an API key to run the demonstration or calibrate existing forecasts.

- **Try the synthetic example:** Select calibration with or without historical human data. The with-data example starts with three synthetic response exports from between-, within- and mixed-design projects.
- **Calibrate my own forecasts:** Select the four model forecast input files for the new study. For calibration with human data, select the forecast files and observed count table for each separate earlier project. The browser uses the same R calibration code as the study scripts. Download the figure, probabilities and contrasts.

To collect fresh forecasts from text or image stimuli, use the R study script described in the [four guides](../README.md). The script can collect model responses and calibrate them in the same run. It does not start Shiny or require a browser. Ollama still needs to run on your computer if you use local models. The browser demo does not connect to Ollama or ask for provider credentials.

## Export for an HTTPS host

From the repository folder, install `shinylive` in R once and then run:

```r
install.packages("shinylive")
source("export_browser_app.R")
```

Upload the contents of the resulting `work/browser-site/` folder to a static HTTPS host. The export copies only the browser app, its R code and the two example cards. It does not copy local runs, response files or project settings. Keep the full repository private if only the demonstration is intended for public access.

See the [Shinylive export documentation](https://posit-dev.github.io/r-shinylive/) for hosting and browser requirements.
