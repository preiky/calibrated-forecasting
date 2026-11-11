# Calibrated forecast without human data — Proprietary models

Use this workflow to forecast an ordered rating distribution when you have no human responses available for calibration. It returns a probability for every allowed rating in each condition, plus condition means, SDs and planned contrasts.

## 1. Set up the study

Install [R](https://cran.r-project.org/) and [Python](https://www.python.org/downloads/). The tutorial uses base R for preparation, calibration, and evaluation, and Python's standard library for the public data download. From the repository root, check your installation:

```sh
Rscript --version
python --version
```

**Police example.** Goldrosen and Jones asked U.S. adults how strongly they agreed that someone should shoot a fleeing suspect. Use the personal-judgment question in Appendix 1 and the full vignette for each condition. Start with the officer facing an imminent threat or no imminent threat, then include the parallel two conditions with a nearby resident. Use all seven ordered responses, from 1 (strongly disagree) to 7 (strongly agree). [Article and Appendix 1](https://link.springer.com/article/10.1007/s11292-026-09759-z#App1)

**Your study.** Record `<TARGET_POPULATION>`, `<VIGNETTE_PER_CONDITION>`, `<EXACT_QUESTION>`, `<ORDERED_OPTIONS>` and the contrasts you plan to report. A contrast of `+1` on `<CONDITION_B>` and `-1` on `<CONDITION_A>` predicts B minus A. Conditions in the same contrast need the same numeric rating scale.

## 2. Obtain the forecasts

The manuscript requested `gpt-6-luna` through two proprietary interfaces. The decision interface took the seven allowed answers and returned their probabilities. The generative interface returned ratings, percentages, or moments. Use your provider's decision and generative interfaces and export the results in the format below. Access to the historical decision interface and exact served model version depends on the provider. Ordinary next-token log probabilities are a different forecast construction. Record any substituted interface or model when reporting a new application. [Decisions documentation](https://developers.openai.com/api/docs/guides/decisions)

**Police example.** Supply the eligibility criteria, condition's vignette, exact question, and all rating labels to each interface. For example, under *predict a population*, ask what percentage of eligible respondents would select each option when judging whether the officer should shoot in the no-threat condition. Use separate requests for each instruction and for the mean and SD.

| Instruction | Decision output | Generative output |
| --- | --- | --- |
| Answer as a participant | `D.A`: probability for each rating option | `G.A`: one rating per independent session, pooled as proportions |
| Predict a random person's response | `D.R`: probability for each option for one uniformly sampled eligible person | `G.R`: written probabilities for that person's possible responses |
| Predict a population | `D.P`: probability for each option under the population framing | `G.P`: written percentages for eligible respondents as a population |
| Predict mean and SD | — | One mean and one SD on the original rating scale, in a separate session |

**Your study.** Use the same requests with `<TARGET_POPULATION>`, `<VIGNETTE_PER_CONDITION>`, `<EXACT_QUESTION>` and `<ORDERED_OPTIONS>`. For participant ratings, count responses in each category and divide by the number of usable responses. Convert written percentages to probabilities and normalize usable vectors to sum to one. Keep missing or malformed outputs separate. When using repetitions or different presentation orders, specify their weights and average the usable probability vectors in canonical rating order. Retain the same weights and comparable usable forecast blocks across sources. The manuscript pooled the two response-option display orders for this example.

## 3. Prepare the local CSV files

**Police example.** Create a directory named `work/police-proprietary` and add these files. The design files show how the five comparisons share conditions. The interaction is the officer's threat effect minus the resident's threat effect.

`conditions.csv`

```csv
condition,weight
officer_no_threat,0.25
officer_threat,0.25
resident_no_threat,0.25
resident_threat,0.25
```

`contrasts.csv`

```csv
contrast,condition,coefficient,weight
officer_threat_effect,officer_no_threat,-1,0.2
officer_threat_effect,officer_threat,1,0.2
resident_threat_effect,resident_no_threat,-1,0.2
resident_threat_effect,resident_threat,1,0.2
actor_no_threat,officer_no_threat,1,0.2
actor_no_threat,resident_no_threat,-1,0.2
actor_threat,officer_threat,1,0.2
actor_threat,resident_threat,-1,0.2
interaction,officer_no_threat,-1,0.2
interaction,officer_threat,1,0.2
interaction,resident_no_threat,1,0.2
interaction,resident_threat,-1,0.2
```

In `direct.csv`, use header `condition,source,rating,probability`. A row has the form `officer_no_threat,D.A,1,<PROBABILITY>`. Include a row for every rating of every direct source in every condition, including zeros. In `moments.csv`, use header `condition,mean,sd,weight`. A row has the form `officer_no_threat,<MEAN>,<SD>,1`. The code reconstructs each moment forecast before averaging repeated reconstructions by weight.

The bounded normal takes the predicted mean and SD as curve parameters, truncates the curve at the scale endpoints and bins it at the rating midpoints. The maximum-entropy reconstruction matches the two moments when feasible. For an infeasible SD, the guide's implementation projects the variance to the feasible range at the stated mean, which is determined by the adjacent ratings and the scale endpoints. If you already have averaged reconstructions from your forecasting workflow, supply `reconstructed.csv` in place of `moments.csv`. Use the direct CSV header and source labels `normal` and `maximum_entropy`.

**Your study.** Replace the condition IDs, ratings, weights, and contrast rows with your design. Use the same six direct source labels. Equal weights are a starting choice when your analysis assigns equal importance to each condition or contrast. List a contrast's weight identically on every row that defines it. For a study without planned contrasts, supply a header-only `contrasts.csv`. The input forecasts for the four police-study conditions need to be generated or supplied locally. The rounded output below comes from the saved benchmark forecasts, so independent model runs can give different numbers.

## 4. Calibrate in R

### Apply the fixed calibration rule

1. Compute the mean SD across conditions under the generative participant and generative population instructions on the 0–1 scale. Select the generative population forecast if the ratio is below 0.60 and the decision participant forecast otherwise.
2. Calculate each planned contrast for all eight sources. If at least seven signs match the selected forecast's sign, request a 10% increase in its contrast magnitude. Otherwise request a 5% decrease.
3. Reconcile the requested contrasts by weighted least squares. Preserve the mean of each connected group's condition means and keep them inside the rating scale. Shift the selected and maximum-entropy probabilities to the same reconciled mean in each condition, then average them with weights of 75% and 25%.

**Police example.** The saved forecasts gave an SD ratio of **0.198**, selecting generative population (`G.P`). For the officer's threat contrast, **8 of 8** signs agreed. The starting difference was **3.11 points**, the requested difference **3.42**, and the achieved difference **3.40** after reconciling all five contrasts. These numbers use the fixed application rule. The manuscript's cross-validated analysis selected settings with each evaluated project excluded.

```sh
Rscript src/R/forecast.R without work/police-proprietary work/prop-without
```

**Your study.** Run one batch per project and model family. Inspect `selection.csv` to see which starting forecast was used. In `adjustments.csv`, compare the baseline, requested and achieved differences. For linked contrasts, all achieved differences use the same set of condition means.

```sh
Rscript src/R/forecast.R without "<TARGET_DIR>" "<FORECAST_DIR>"
```

The output directory must be new. Inspect `probabilities.csv`, `conditions.csv` and `contrasts.csv` for the calibrated distribution, condition summaries and predicted effects.

## 5. Evaluate against observed responses

**Police example.** After saving the forecast, use Python to download the authors' public response file and R to produce rating counts. The R script selects approved responses, applies the source study's invariant legal-answer exclusion, maps each response to its assigned condition and codes the rating from 1 to 7. The reference release yields 1,183 retained responses. You can also obtain `Merged_ForPublic.csv` directly from the authors' repository and start at the second command. [Original data on OSF](https://osf.io/wrbg5/)

```sh
python src/python/fetch_police.py work/police-source
Rscript src/R/prepare_police.R work/police-source/Merged_ForPublic.csv work/police-source/counts.csv
Rscript src/R/forecast.R evaluate work/police-proprietary work/prop-without-scores work/prop-without/probabilities.csv work/police-source/counts.csv
```

**Your study.** Export the target observations with header `condition,rating,count`, using the same condition IDs and scale as your forecasts. Keep the file local.

```sh
Rscript src/R/forecast.R evaluate "<TARGET_DIR>" "<SCORES_DIR>" "<FORECAST_DIR>/probabilities.csv" "<TARGET_COUNTS_CSV>"
```

Read `distribution_scores.csv` and `contrast_scores.csv` separately. Wasserstein-1 measures how far probability mass must move along the ordered scale. Absolute contrast error compares the forecast and observed mean difference. Both are reported as percentages of scale span, while the means and contrasts are in original rating units. `summary.csv` also gives the direct forecasts, uniform probabilities and a zero-contrast reference.

[All guides](../README.md)
