# Shiny app walkthrough: a 2 × 3 × 4 mixed design

This walkthrough follows a **planned** study of municipal proposals. The study has not been conducted. The app generates the model responses, historical survey responses and evaluation responses for this exercise. You can complete both forecasts without a model installation or API key.

## 1. Open the app and review the design

[Download the repository ZIP](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip), extract it, and open **Calibrated forecasting.Rproj** in RStudio Desktop. Paste these lines into the RStudio Console. You only need the installation line the first time.

```r
install.packages(c("shiny", "jsonlite", "curl"))
source("start_app.R")
```

In the RStudio Viewer, select **Try the 2 x 3 x 4 synthetic walkthrough** under **Study**. The example crosses two factors between participants and varies a third within participants:

| Factor | Levels | Assignment |
| --- | --- | --- |
| Message frame (2) | Plain; benefits-focused | Between participants |
| Source (3) | Council; independent experts; residents' association | Between participants |
| Proposal (4) | Park; bus routes; cycle paths; street trees | Within participants |

A participant would join one of six frame-by-source groups and rate all four proposals. The four cyclic orders give each proposal one turn at each position in every group. The order variants are pooled into one distribution per cell, so the result contains **24 forecast distributions**, even though the app reviews **96 presentations**.

The outcome is a participant's mean of support, worry and acceptability for one proposal. Each item uses a 1–5 scale. The app reverses worry as `6 - worry` and requires at least two answers. For example, support = 4, worry = 2 and acceptability = 3 give a score of `(4 + 4 + 3) / 3 = 3.67`. Questionnaire items define the score; proposals define what gets rated.

![App showing the synthetic mixed design, composite outcome and four order sequences](assets/shiny-walkthrough/01-study.png)

## 2. Forecast without historical responses

1. Select **Without historical human data** and click **Review the synthetic study**. The plan shows 768 simulated requests: 96 presentations × (6 requests + 2 independent generative participant draws). Two draws keep the example short; choose the number for a real study in advance.
2. Under **Study, target and presentation**, inspect the first target (`plain_council_parks`) and its first order. The park image belongs between the instruction to read the card and the line explaining who can use the park. In the Ollama request preview the image is a separate attachment and the text marks its position. Try a later order to see how the preview summarizes earlier proposals. The **Model instruction** menu only changes the preview; the run uses all seven instruction types.
3. Click **Run forecast**. Under **Forecast**, check the planned contrasts, the selected starting distribution and the means and SDs of the 24 distributions. The forecast uses the simulated model outputs and no historical responses.

![App preview showing the image attachment, placement marker and composite scoring rule](assets/shiny-walkthrough/02-preview.png)

![App output without historical human data, showing three contrasts and the starting distribution](assets/shiny-walkthrough/03-without.png)

The first contrast averages the 12 benefits cells and subtracts the average of the 12 plain cells: **+0.32 points**, or **+0.42** after standardization by the marginal SD. The second contrast restricts that comparison to council proposals. The third asks whether the framing difference is larger for experts than for the council, averaging over the four proposals within each source. Its forecast rounds to zero in this example.

## 3. Forecast with historical responses

1. Select **With historical human data** and click **Review the synthetic study** again. The app generates three separate earlier projects: a between-participant study, a within-participant study and a mixed study. Check the number of usable ratings and the target IDs under **Imported historical ratings**. The planned study's responses are not in this table.
2. Click **Run forecast**. The plan has 920 simulated requests: 768 for the same target design and 152 for 19 historical presentations. Historical model forecasts are needed alongside historical survey responses. The calibration uses the three earlier projects to estimate source weights and corrections, giving each project equal total weight.
3. Compare the two runs. The overall framing contrast in this example is now **+0.41 points**, or **+0.51** after standardization. This difference shows how using history can change a forecast; the synthetic numbers are not evidence about municipal proposals or about which method is better in real studies.

![App review of the three imported synthetic historical studies](assets/shiny-walkthrough/04-history.png)

![App output with historical data, showing the same contrasts and the fitted corrections](assets/shiny-walkthrough/05-with.png)

## 4. Save the figure and evaluate the forecast

Select **Save figure** for the full figure and **Save probabilities**, **Save means and SDs** or **Save contrasts** for tables. The figure shows the predicted percentage at each possible composite score, the cell mean and SD, and a summary of the planned contrasts. The standardized effect uses marginal SDs; it is not a paired effect size estimated from within-person covariance.

![Excerpt from the generated forecast figure showing the first two of the 24 distributions](assets/shiny-walkthrough/07-distributions.png)

In either mode, click **Evaluate with held-out synthetic responses** after the forecast is saved. This generates new questionnaire responses for evaluation only. The app applies the composite scoring rule; the example retains 192 participant-proposal scores and excludes 24 that have fewer than two answers. The table reports distribution error (Wasserstein distance) and mean absolute error for the planned contrasts, both expressed relative to the outcome scale span. Lower is better. Evaluation does not refit the forecast.

![App evaluation table comparing the saved forecast with held-out synthetic responses](assets/shiny-walkthrough/06-evaluation.png)

## 5. Set up your own study

- Switch **Study** to **Forecast my study** and choose a model family. For a design like this one, select **Mixed: groups by items**, enter six group IDs (e.g., `plain_council` and `benefits_council`), and enter the four proposals as items. Use **One at a time** and **Cyclic counterbalance** if those are your planned exposure and assignment rules. Use **Custom orders and weights** if different groups use different orders.
- Under **Outcome to forecast**, select **Composite score from several questions** if your outcome combines items. Enter the exact questions, the common item scale, the reverse-scored item IDs, and the minimum number of answers. Add stimulus text and images separately.
- Under **Planned comparisons**, use **Difference of means or averages** for the overall framing contrast and **Custom coefficients / interaction** for the difference between the framing contrasts for experts and council. For this example's interaction, enter `+0.25` for each benefits–experts and plain–council target, and `-0.25` for each plain–experts and benefits–council target. Omit the residents' association targets from this contrast.
- For calibration with historical responses, add each earlier project separately. Reuse its saved forecast or define its materials in the app and supply its own survey export. Check the target IDs and usable counts before running. Keep the new study's survey responses for **Evaluate after collecting responses**.
- Click **Check inputs and request count**. Review the text, images, presentations and model instructions before clicking **Run forecast**. See [survey formats, composite scoring and interrupted runs](Survey_and_run_review.md), and use [the model-specific guides](../README.md) to set up Ollama or the API.
