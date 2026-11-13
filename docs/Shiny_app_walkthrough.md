# Shiny app: enter, run and evaluate a forecast

In this walkthrough you start with an empty **Forecast my study** form. You will enter a planned 2 × 3 × 4 study, run it with and without historical responses, and evaluate a saved forecast. The model responses and the survey files are synthetic. The study has not been conducted.

## 1. Open the app

[Download the ZIP](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip), extract it, and open **Calibrated forecasting.Rproj** in RStudio Desktop. In the Console, install the packages once:

```r
install.packages(c("shiny", "jsonlite", "curl"))
source("start_manual_practice.R")
```

The RStudio Viewer opens to the empty **Forecast my study** form. The practice launcher generates example survey files and three small saved runs under `work/manual-practice/`. It simulates every model response. There is nothing to download separately or paste from a model. Use the practice launcher for the files and screenshots below.

For your own study, stop the practice app and run `source("start_app.R")` instead. Then choose **Forecast my study** and one of these model families:

- **Open models (Ollama):** install and start the local model server, then check the required decision and generative models in the [open model setup guide](Calibrated_forecast_OpenModel_without_human_data.md#1-set-up-r-and-the-models).
- **Proprietary models (OpenAI):** follow the [API setup guide](Calibrated_forecast_ProprietaryModel_without_human_data.md#1-set-up-r-and-the-models) and enter your own project key in R before opening the app. Keep the key out of the study form and files.

![Empty forecast form in offline practice](assets/shiny-manual/01-empty.png)

## 2. Enter the planned study and outcome

1. Set **Calibration** to **Without historical human data**. Set **Project ID** to `municipal_manual` and **Participant repetitions per target** to `2` for this exercise. Those are independent generative participant draws *per presentation*, in addition to six other requests. Choose the repetition count in advance for a real study.
2. Enter `Adults aged 18 to 85 living in Sweden` as the **Target population** and `Rate the proposal you have just seen.` as the **Rating question or composite instructions**.
3. Set **Outcome to forecast** to **Composite score from several questions**. Paste:

```text
support: How much do you support this proposal?
worry: How worried are you about this proposal?
accept: How acceptable do you find this proposal?
```

4. Set **Common item rating scale** to `1:5`; **Scoring rule** to **Mean of answered items**; **Reverse-scored item IDs** to `worry`; **Minimum items answered** to `2`; and **Scale labels** to `1 = Not at all; 5 = Very much`. For responses 4, 2 and 3, reversing worry gives `(4 + (6 - 2) + 3) / 3 = 3.67`. The forecast is for the distribution of participant-level scores, with 17 possible values.
5. For a single outcome use **Single rating** and enter `1:5` or a list such as `0, 1, 3, 5`. For a sum select **Sum of all items**; all items must be answered. For a complete-case mean leave the minimum blank. Separate scales or subscales require separate forecasts.

![Composite questions, reverse scoring, minimum answers and support shown in the form](assets/shiny-manual/02-composite.png)

## 3. Build the design and preview the order

| Factor | Levels | Assignment |
| --- | --- | --- |
| Message frame (2) | Plain; benefits-focused | Between participants |
| Source (3) | Council; independent experts; residents' association | Between participants |
| Proposal (4) | Park; bus routes; cycle paths; street trees | Within participants |

Choose **Mixed: groups by items**. Set **Number of conditions or items** to `4` and **Number of groups** to `6` before adding images. Each of the six frame-by-source groups sees all four proposals. These are the 24 forecast targets.

| Item ID | Stimulus text |
| --- | --- |
| `parks` | Use the three blocks below and attach the park card. |
| `transit` | Add more bus routes. |
| `paths` | Add more cycle paths. |
| `shade` | Plant street trees to provide shade. |

For `parks`, enter:

```text
Read the proposal card.

[[IMAGE]]

The new park would be open to everyone.
```

Under **Image (optional)**, select [factorial-park-card.png](assets/factorial-park-card.png) from `docs/assets/`. For **Description of this image for later items**, enter `The card described a public park to make walking easier.` Leave **Question for this target (optional)** blank to reuse the study question. An override is useful if a target needs a different reference, such as “Rate the bus proposal on the left.” With a composite the same scoring rule still applies.

![The park stimulus field with text before and after the image marker](assets/shiny-manual/03-stimulus.png)

Enter these six **Group IDs** and instructions:

| Group ID | Instructions for this group |
| --- | --- |
| `plain_council` | The proposal comes from the local council. |
| `plain_experts` | The proposal comes from an independent expert panel. |
| `plain_residents` | The proposal comes from a residents' association. |
| `benefits_council` | The proposal comes from the local council. Consider the expected benefits for residents. |
| `benefits_experts` | The proposal comes from an independent expert panel. Consider the expected benefits for residents. |
| `benefits_residents` | The proposal comes from a residents' association. Consider the expected benefits for residents. |

Select **One at a time** and **Cyclic counterbalance** for all six groups. Each proposal is in each position once per group, with share 0.25. The app pools the order variants into one distribution per target. Check the generated target IDs (such as `plain_council_parks`) and order table.

![Order controls and counterbalanced schedules](assets/shiny-manual/04-orders.png)

Other design and exposure choices:

| Choose | Enter |
| --- | --- |
| **Between: enter each condition** | One target and its material per condition. |
| **Between: cross groups with items** | Group instructions and item materials. The app combines them into separate targets, with no prior-item sequence. |
| **Within participants** | The item targets and a shared order schedule if shown one at a time. |
| **Mixed: groups by items** | Both group and item IDs; for one-at-a-time exposures, set the schedule separately per group. |
| **Custom: enter each target and its presentations** | Enter each target, the number of presentations, and their text, images and relative weights. Put shared text first or enter the complete text in each presentation for maximum control. Weights are normalized within a target. |
| **All together** | Put the full display in each target's material and use the target question to identify what is rated. Use a single combined card if several images appear together. |
| **Fixed: use item list order** | Enter the items in the intended order. |
| **Custom orders and weights** | Enter every item exactly once per line, e.g. `2: parks, transit, paths, shade` and `1: shade, paths, transit, parks`. This gives those orders shares 2/3 and 1/3 for that group. |

## 4. Enter the planned comparisons

Choose **Enter planned contrasts** and set the number to **3**. Leave **Weight in calibration** at `1` for each. For the first two choose **Difference of means or averages** and select target IDs for both sides:

| Name | Positive side | Negative side |
| --- | --- | --- |
| `benefits_minus_plain` | All 12 `benefits_` targets | All 12 `plain_` targets |
| `benefits_minus_plain_council` | The four `benefits_council_` targets | The four `plain_council_` targets |

For the third use **Custom coefficients / interaction**, name it `framing_by_source_experts_vs_council`, and paste:

```text
benefits_experts_parks: 0.25
benefits_experts_transit: 0.25
benefits_experts_paths: 0.25
benefits_experts_shade: 0.25
plain_council_parks: 0.25
plain_council_transit: 0.25
plain_council_paths: 0.25
plain_council_shade: 0.25
plain_experts_parks: -0.25
plain_experts_transit: -0.25
plain_experts_paths: -0.25
plain_experts_shade: -0.25
benefits_council_parks: -0.25
benefits_council_transit: -0.25
benefits_council_paths: -0.25
benefits_council_shade: -0.25
```

This compares the framing difference for experts with that for the council, averaging over the four proposals. The coefficients sum to zero. Unlisted targets have zero weight in this contrast. **Compare with a reference** instead creates comparisons against a selected target; the checkbox adds a comparison with the average of the other targets. Use **Distributions only** if you do not need contrasts.

![Custom interaction coefficients and calibration weight in the form](assets/shiny-manual/05-comparisons.png)

## 5. Check and run without historical responses

1. Click **Check inputs and request count**. Expect **768 simulated requests**: 24 targets × four orders × (6 + 2). The real app shows the number of requests before sending any.
2. Under **Review before sending**, choose `plain_council_parks` and its first presentation. Check the target population, group instruction, image and scoring rule. Select a later presentation to see the previous materials. For OpenAI the image is in the ordered content; for Ollama it is a separate attachment and the text marks its intended location. **Model instruction** changes the preview only; the forecast uses all seven instruction types.
3. Click **Run forecast**. If you edit the form, click **Check inputs and request count** again. Keep the run path shown under the button.

![Review of the actual planned prompt, scoring rule and park image](assets/shiny-manual/06-review.png)

![Contrast and starting forecast tables without historical data](assets/shiny-manual/07-without.png)

Under **Forecast**, inspect the cell means, SDs and planned contrasts. The first contrast is the average of the benefits cells minus the average of the plain cells; the interaction compares two such differences. The standardized effect uses marginal SDs and does not estimate paired effects from participant covariance. Use **Save figure**, **Save probabilities**, **Save means and SDs**, and **Save contrasts** for the full result.

The figure contains one panel per target. The vertical lines show the forecast percentages at the possible scores, and the dashed line marks the mean. Here are the first two panels from a synthetic forecast for this design:

![Forecast distributions for the first two council targets](assets/shiny-walkthrough/07-distributions.png)

## 6. Add historical studies and rerun

Keep the new study form unchanged. Select **With historical human data**, then set **Number of earlier projects** to `3`. Historical survey files must match their own study's targets and scoring. The app uses each earlier project's responses and matching model forecasts to fit weights and corrections; the new study's outcomes are held out.

### Earlier project 1: enter a between-participant study

- Enter `earlier_between` as the project ID and select **Collect forecasts for this earlier study**. Enter population `Swedish adults`, question `How convincing is the proposal?`, scale `1:5` and labels `1 = Not at all; 5 = Very`. Use **Between: enter each condition**, two conditions, and **Distributions only**. Enter `hb_control` with “The town is considering a new park.” and `hb_message` with “The town is considering a new park to make walking easier.”
- In **Design in this dataset** choose **Between participants**. Upload `work/manual-practice/surveys/earlier-between.csv`. Choose **One row per rating (long)**; map **Rating column** to `rating` and **Columns that identify a target** to `group`. Enter prefix `hb` to turn `control` into `hb_control`. Leave **Skip missing ratings** off here.

![Earlier project form showing the option to collect model forecasts](assets/shiny-manual/08-history-collect.png)

![Long survey mapping showing rating column, group column and target prefix](assets/shiny-manual/09-history-map.png)

### Earlier project 2: reuse a within-participant run

- Enter `earlier_within`, select **Reuse a saved run**, and enter `work/manual-practice/earlier-within-run` (the run folder, not its `forecast` subfolder). Choose **Within participants** in the survey section and upload `work/manual-practice/surveys/earlier-within.csv`.
- Choose **One row per participant (wide)**. Leave **Group column** at **None**. Select `Q1`, `Q2`, `Q3` in that order. Enter `parks, transit, paths` as the item IDs and prefix `hw`. This run uses its own 1–7 scale.

![Saved within-study run and its wide survey mapping](assets/shiny-manual/10-history-reuse.png)

### Earlier project 3: combine saved parts

- Enter `earlier_two_parts`, choose **Combine saved parts into one project**, and set the number of parts to `2`. Leave both relative weights at `1`. Parts belong to one project; the ratio controls their influence *within* that project. Unrelated projects should be entered separately.
- In part 1 enter `work/manual-practice/part-a-run`. Upload `work/manual-practice/surveys/part-a-counts.csv` and choose **Counts already tabulated**. The file has `condition,rating,count` and already contains full target IDs.
- In part 2 enter `work/manual-practice/part-b-run`. Upload `work/manual-practice/surveys/part-b-composite-long.csv` and choose **Unscored composite items in separate rows**. Map participant ID to `participant`, target to `condition`, composite item ID to `item` and raw rating to `rating`. Leave prefix blank. The app uses part 2's own saved composite scoring rule.

![Combined earlier project with a saved part and raw long composite mapping](assets/shiny-manual/11-history-parts.png)

### Verify what will be fitted

Click **Check inputs and request count** again. Expect **784 simulated requests**: 768 for the target and 16 to generate the two presentations for the first historical study. The other model forecasts are reused. The review should list nine historical targets across three projects. Check usable ratings and exclusions before clicking **Run forecast**. Read the fitted corrections below the contrasts and keep this run path separately.

![Imported historical targets in the review panel](assets/shiny-manual/12-history-review.png)

![Forecast contrasts and fitted corrections with historical data](assets/shiny-manual/13-with.png)

The **Design in this dataset** menu changes the layout hints and example download. The mapping and saved forecast determine which records go into each target. In mixed data, select the group column before the stimulus column if the forecast uses joined IDs. In wide scored data choose a group column when applicable. **Skip missing ratings** applies to already scored wide or long files; raw composite imports apply the minimum answer rule saved for that study. Use **Download example CSV** to see the selected layout. See [survey files and composite scoring](Survey_and_run_review.md) for separators, special missing codes and scores calculated outside the app.

## 7. Reopen, recover and evaluate

To reopen either forecast, expand **Open a saved forecast**, paste its run path, and choose **Open forecast**. If a request failed in the same session, correct the issue and click **Run forecast** again. In a new session, enter the interrupted run path and click **Resume interrupted run**. The app reuses valid responses already saved. If the app reports an unusable response, click **Archive response and allow retry**, then resume; the unusable response is retained and the missing request can be sent again. Keep the run folder and its matching `-inputs` folder. See [recovery details](Survey_and_run_review.md) for interrupted R processes and timeouts.

![Controls to open a completed forecast or resume an interrupted run](assets/shiny-manual/16-reopen.png)

In this exercise, the new study's synthetic survey is already on disk. In an actual forecast, keep the new study's outcomes separate until you evaluate.

1. Under **Evaluate after collecting responses**, upload `work/manual-practice/surveys/new-study-after-forecast.csv` and choose **Unscored composite items in separate columns**.
2. Map participant ID to `participant` and target to `condition`. Enter:

```text
support: Q_support
worry: Q_worry
accept: Q_accept
```

3. Click **Compare observed and forecast responses**. The app retains five scores and excludes one per target for insufficient answers. The evaluation reports distribution error (Wasserstein distance) and mean absolute error for the planned contrasts, both relative to the outcome scale span. Lower is better. The comparison leaves the saved forecast unchanged. Open the other run to repeat the comparison.

![Mapping the new study's raw composite survey responses for evaluation](assets/shiny-manual/14-evaluation-map.png)

![Separate evaluation table for the saved forecast](assets/shiny-manual/15-evaluation.png)

For a shorter, prefilled tour, the main app also offers **Try the 2 x 3 x 4 synthetic walkthrough**. Use **Forecast my study** for your own materials and consult [the four model-specific guides](../README.md) for setup and interpretation.
