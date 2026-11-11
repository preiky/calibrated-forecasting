# Calibrated forecast with human data for open models

Use this workflow when you have human ratings and matching model forecasts from other, relevant groups of conditions. The method uses that history to adjust predictions for your new conditions. The result gives a probability for each rating, a predicted mean and standard deviation (SD) for each condition, and a predicted difference for each planned comparison.

## 1. Download and open the tool

1. Open the [project page on GitHub](https://github.com/preiky/calibrated-forecasting). GitHub hosts the instructions and code. Click the green **Code** button, then **Download ZIP**, or use the [direct ZIP download](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip). Sign in with an account that has access to the private project.
2. Extract the ZIP. On Windows, right-click it and choose **Extract All**. On macOS, double-click it. Open the extracted `calibrated-forecasting-main` folder.
3. Install [R](https://cran.r-project.org/) and then [RStudio Desktop](https://posit.co/download/rstudio-desktop/). Both are available free of charge. If they are already installed, use your existing installation.
4. Double-click **Calibrated forecasting.Rproj** in the extracted folder. In RStudio, click **Console**, paste the line below, and press Enter. The first launch installs the Shiny package from CRAN if needed. The tool then opens in your browser and runs on your computer.

```r
source("start.R")
```

If R reports that it cannot open `start.R`, reopen **Calibrated forecasting.Rproj** from the extracted folder and try again.

## 2. Try the synthetic example

Choose **With historical human data** and **Synthetic example**, then click **Run forecast**. The example predicts clarity ratings from 1 to 5 for brief and detailed instructions. It uses made-up numbers, so you can run it before setting up the models.

In `weights.csv`, the participant decision forecast (`D.A`) gets about **31.6%** of the weight based on two synthetic historical groups. The final predicted mean is **2.78** for brief instructions and **3.65** for detailed instructions.

## 3. Collect model forecasts for your study

In **Prepare inputs**, enter your condition IDs and numeric ratings. Fill in the target population, materials for one condition, exact rating question, and each rating's label. Copy the prepared instruction to the model interface and repeat for each condition. Use the materials participants would see.

Use **Qwen3.5-9B** for generative answers and **Clef-Flash** for decision probabilities, or record the open models you substitute. Run Qwen locally or through a provider that serves it. In Clef-Flash, submit a choice with one option for each rating and save its per-option probabilities. [Qwen setup](https://huggingface.co/Qwen/Qwen3.5-9B) · [Clef-Flash decision interface](https://developers.cloudflare.com/workers-ai/models/clef-flash/)

| Instruction | Decision interface | Generative interface |
| --- | --- | --- |
| Answer as a participant | `D.A`. Save the per-option probabilities for the participant's answer. | `G.A`. Request one rating in each of several independent sessions. Divide the count for each rating by the number of usable responses. |
| Predict a random person's response | `D.R`. Save the per-option probabilities for one uniformly selected eligible person. | `G.R`. Ask for one percentage for each possible rating from that person. |
| Predict a population | `D.P`. Save the per-option probabilities under the population framing. | `G.P`. Ask what percentage of eligible people would select each rating. |
| Predict mean and SD | — | In a separate session, ask for the population mean and SD in original rating units. The tool reconstructs two distributions from these numbers. |

A selected answer or confidence value gives you only part of the decision forecast. Use the full probability vector. Convert percentages into proportions, such as 20% to 0.20. If rounding puts the total slightly above or below 100%, divide each value by the sum of the reported percentages. Record missing or malformed responses. Each condition needs six complete probability vectors and a mean and SD forecast.

The tool prepares the prompts and calibrates the outputs you supply. Submit the model requests separately through the chosen interfaces.

## 4. Fill in the templates

In **Prepare inputs**, choose a template and click **Download template**. Open it in Excel, LibreOffice Calc, or another spreadsheet program. Save the completed file in **comma-separated CSV** format and keep its original filename and headings. Use a decimal point for numbers such as `0.20`. The templates and results are created on your computer.

| File | What to enter |
| --- | --- |
| `conditions.csv` | One row per condition. Use the suggested equal weights unless your analysis assigns different relative weights. |
| `contrasts.csv` | One row per condition in each planned comparison. For treatment minus control, give treatment coefficient `1` and control coefficient `-1`. Use the same comparison name and positive weight on both rows. The template pre-fills a comparison when you enter two conditions. For a design without contrasts, keep only the headings. |
| `direct.csv` | Fill the probability column. The probabilities must sum to 1 across the ratings for each condition and source. Enter 0 when the forecast assigns zero probability to a rating. |
| `moments.csv` | Fill in the mean and SD. Give a single estimate weight 1. With several estimates, add a row per estimate and specify their relative weights. The tool reconstructs each estimate before averaging. |

The two reconstructions are a bounded normal and a maximum-entropy distribution. The bounded normal truncates the curve to the response scale and bins it at the rating midpoints. Maximum entropy matches the predicted mean and spread when feasible. If the variance is infeasible at the stated mean, the tool moves it to the nearest feasible value.

### Prepare the historical files

A group consists of conditions linked by planned contrasts. For example, the brief and detailed versions of an earlier task are one group if you compare them. Use other relevant groups with both observed ratings and model forecasts. Keep every condition in the target group out of historical fitting.

Fill in a separate set of the four forecast files for the historical groups. Give their conditions different IDs from those in your target study. Use the same model interfaces and instructions. Download an **Observed rating counts** template using the historical IDs. Enter the number of responses per rating and condition and name it `history_counts.csv`. If you have no relevant history, use the [guide without human data](Calibrated_forecast_OpenModel_without_human_data.md).

## 5. Run and save your forecast

Go to **Run forecast** and select **With historical human data** and **My study**. In the target file selector, choose all four completed forecast files together. Hold Ctrl on Windows or Command on macOS to select more than one file. In the historical selector, choose the four historical forecast files together, then upload the historical rating counts separately. Click **Run forecast**.

The tool gives more weight to sources with smaller distribution and contrast errors on the historical groups. It also estimates bias in the means, the observed-to-forecast SD ratio, and the contrast gain. It applies half of each correction, then redistributes probability within the rating scale.

In **Results**, select a file to download.

- `probabilities.csv` gives the full forecast. A value of 0.24 at rating 4 means that the forecast puts 24% of responses at that rating.
- `conditions.csv` gives the predicted means and SDs. `contrasts.csv` gives the predicted differences in rating points.
- `weights.csv` and `corrections.csv` show what the historical data contributed.

Download the results before closing the browser. Save the forecast and keep a copy of its inputs before examining your new outcomes. When the target ratings are available, fill in an **Observed rating counts** template for the target conditions. In **Results**, select that file and click **Evaluate forecast**. If you closed the tool, reopen it and run the same method on your saved inputs to restore the forecast before evaluating. The distribution error measures how far probability needs to move to match the observed ratings. The contrast error measures the absolute difference between the forecast and observed contrasts. The evaluation reports both as percentages of the rating-scale span and includes direct forecasts and simple reference predictions.

<details>
<summary>Run the same analysis directly in R</summary>

In the RStudio Console, use the commands below. Replace the example paths with the paths to your inputs and a new folder for results.

```r
source("src/R/forecast.R")
run_forecast("with", "work/my_study/target", "work/my_study/forecast",
             "work/my_study/history", "work/my_study/history_counts.csv")
```

</details>

[All four guides](../README.md)
