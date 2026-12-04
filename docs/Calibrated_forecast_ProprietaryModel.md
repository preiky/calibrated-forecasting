# Calibrated forecasting with proprietary models

Use this guide to forecast the distribution of ratings in a planned study. Fill in one R file with your study details. The script submits the required model requests and saves the calibrated forecast and equal-weight average in the same tables and figure.

**In this guide**

- [Set up R](#1-set-up-r-and-the-models)
- [Define the planned study](#2-define-the-planned-study)
- [Counterbalancing, images and custom presentations](#counterbalancing-images-and-custom-presentations)
- [Composite scores and missing items](#composite-scores-reverse-scoring-and-missing-items)
- [Planned contrasts](#planned-contrasts-across-multiple-targets)
- [Preview and run](#3-preview-and-run-the-forecast)
- [Read results and evaluate](#4-read-and-evaluate-the-results)
- [Try the three-condition synthetic example](#test-the-workflow-with-a-synthetic-example)

## 1. Set up R and the models

Download the [ZIP from GitHub](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip) and extract it. You can also open the [repository](https://github.com/preiky/calibrated-forecasting) and choose **Code → Download ZIP**. Install [R](https://cran.r-project.org/) and [RStudio Desktop](https://posit.co/download/rstudio-desktop/) if needed, then open **Calibrated forecasting.Rproj** in the extracted folder.

Before forecasting your own study, [try the three-condition synthetic example](#test-the-workflow-with-a-synthetic-example). It needs only the R package `jsonlite`.

1. Sign in to the [OpenAI API platform](https://platform.openai.com/). Select or create a project with access to GPT-6 Luna and the Decisions and Responses endpoints. Set up billing for API usage. [API quickstart](https://developers.openai.com/api/docs/quickstart) and [API pricing](https://developers.openai.com/api/docs/pricing)
2. In the project's [API keys page](https://platform.openai.com/api-keys), create a project key and copy it. The key authenticates R's requests to your project. Keep it out of the study file and any files you share. [Project API keys](https://developers.openai.com/api/docs/guides/api-keys)
3. In the RStudio **Console**, install the packages once. Run the second block at the start of each R session and paste the key into the password dialog. This sets the key for the current session.

```r
install.packages(c("curl", "jsonlite", "rstudioapi"), repos = "https://cloud.r-project.org")
```

```r
source("src/R/run_study_forecast.R")
use_openai_key()
```

The script calls GPT-6 Luna through the Decisions API for choice probabilities and through the Responses API for generated outputs. OpenAI receives the study materials and any images specified in the study file. [Decisions API](https://developers.openai.com/api/docs/guides/decisions) and [Responses API](https://developers.openai.com/api/reference/resources/responses/methods/create)

R uses the same calibration procedure for the **calibrated forecast** in both model families. For each condition of the planned study, it collects six direct forecasts and a separate population mean and SD, then reconstructs two distributions from those moments. The calibration weights the forecasts using their agreement across instructions, estimates condition means and distribution shapes, and derives each effect from the final means. Use consistent IDs for repeated manipulations, for example `park_control`, `park_info`, `bus_control` and `bus_info`. The shared words let the calibration recognize analogous contrasts across scenarios.

## 2. Define the planned study

In the RStudio **Console**, run:

```r
source("src/R/run_study_forecast.R")
open_study_file("openai")
```

If `work/my_study.R` already exists, R opens that file with its current settings. Check that `provider <- "openai"` matches this guide. Use a new `output` folder for a different study or model configuration. If the file came from an older guide, copy your study definition into the current `study.R` template so it loads the updated scripts. Run from the repository root so the relative paths resolve.

In the file that opens, fill in the population, question, allowed ratings and scale labels. Enter the materials participants will see and use the exact rating question. The file already loads the R functions you need. Paste **one** of the design blocks below after `study <- list(...)` and before the run settings at the bottom. Each block replaces the default conditions and sets the comparisons.

### Between-participant design

For text-only conditions, use `stimulus("Your text")`. Add an image only when it is part of the material participants see.

For this planned example, set the population to residents of Sweden aged 18–85, the question to “How moral do you think the hiring manager seems as a person?”, the ratings to `0:100`, and the anchors to “0 = Not at all moral; 100 = Extremely moral”.

```r
study$conditions <- list(
  no_university_degree = stimulus(
    "Read the two applicant profiles and the manager's decision.",
    image = "docs/assets/no-university-degree.png"
  ),
  university_degree = stimulus(
    "Read the two applicant profiles and the manager's decision.",
    image = "docs/assets/university-degree.png"
  ),
  degree_with_explanation = stimulus(
    "The manager says a university degree is relevant to the work.",
    image = "docs/assets/university-degree.png"
  )
)

# Two separate comparisons against the same reference.
study$contrasts <- compare_to_reference(
  names(study$conditions), reference = "no_university_degree"
)

# One planned comparison that uses all three means.
study$contrasts <- rbind(study$contrasts, compare_mean_sets(
  "average_degree_minus_no_degree",
  positive = c("university_degree", "degree_with_explanation"),
  negative = "no_university_degree"
))
```

The first two contrasts compare each degree condition with the reference. The third subtracts the reference mean from the average of the two degree means. If you also want to compare the two degree conditions directly, add `compare_to_reference(c("university_degree", "degree_with_explanation"), reference = "university_degree")` with `rbind()`. Include only comparisons you plan to report: the list also informs calibration. These are forecasts of planned contrasts; the script does not produce an omnibus test or p-values.

The two PNGs are included. To use your own materials, copy PNG or JPEG files into `work/` and set each `image` to its path, for example `image = "work/version_b.jpg"`. View the [degree card](assets/university-degree.png) to see what the example attaches. Omit `image` for a text-only stimulus. For an image-only stimulus, use `stimulus(image = "work/card.png")`. To show several images together, combine them into a single PNG or JPEG in the intended layout.

### Within-participant design and multiple stimuli

For sequential presentation, list the items and choose the orders you will assign. Here we use text items; add `image` to any `stimulus()` the same way as above. Keep the same question and rating scale in this example.

```r
items <- list(
  degree = stimulus("The manager invites the applicant with a degree."),
  sample = stimulus("The manager invites the applicant with the stronger work sample."),
  experience = stimulus("The manager invites the more experienced applicant.")
)
study$conditions <- ordered_conditions(items)
study$contrasts <- compare_to_reference(names(items), reference = "degree")

counterbalance_items(names(items))  # Preview the planned assignment.
```

The default rotates the three items: degree → sample → experience; sample → experience → degree; experience → degree → sample. Each order receives one third of the assignments. Add another named `stimulus()` to `items` to include another item. The default balances position. To use the exact orders and shares in your own protocol, pass them explicitly:

```r
orders <- list(
  forward = c("degree", "sample", "experience"),
  reverse = c("experience", "sample", "degree")
)
shares <- c(forward = 2, reverse = 1)
study$conditions <- ordered_conditions(items, orders = orders, weights = shares)
```

Use a single sequence for fixed order. Add `prior_text = "Describe the whole card as shown earlier"` to an item with an image so later items include its prior context. The current item gets its own image; earlier images are represented by their descriptions. For a simultaneous display, use one stimulus per rating target, with the full display and `question = "Your exact question about this item"`. Use separate runs for outcomes with different scales or scale labels.

### Mixed design and group-specific counterbalancing

Use the same `items` list above. Here the group instructions differ, and each group uses the default rotations. Pass `orders` and `weights` to either call if its schedule differs.

```r
study$conditions <- c(
  ordered_conditions(items, prefix = "control",
                     introduction = "Read and rate each decision."),
  ordered_conditions(items, prefix = "reminder",
                     introduction = "Consider fairness when rating each decision.")
)
study$contrasts <- rbind(
  # Average the reminder-minus-control difference across all items.
  average_item_contrast("reminder_minus_control", names(items),
                        positive = "reminder", negative = "control"),
  # Compare the sample-minus-degree difference between groups.
  planned_contrast("reminder_by_item",
    c(control_degree = 1, control_sample = -1,
      reminder_degree = -1, reminder_sample = 1))
)
```

For a between-participant study that crosses group instructions with separately assigned items, use `cross_conditions(c(control = "Group instructions", reminder = "Other instructions"), items)` to make the target IDs, then `average_item_contrast()` to average across matched items. The forecast gives marginal distributions and contrasts of their means. For repeated ratings it does not estimate within-person covariance, the SD of paired differences, or paired standardized effects. If your outcome is a participant-level composite, forecast that composite directly using its scoring rule and allowed values.

### Composite scores, reverse scoring and missing items

Add the scoring rule to your study script after defining `study` and before calling `run_study()`. In `composite_score()`, use the item IDs and exact question wording from your questionnaire, set the common consecutive integer response scale, and pass any reverse-scored item IDs to `reverse`. Omit `minimum` to require complete responses. Use `method = "sum"` for a complete-case total. The example below forecasts a mean with at least two of three items answered. `composite_ratings()` sets the possible forecast values from that rule.

```r
study$question <- "Rate your confidence in the service you were just shown."
study$anchors <- "1 = Not at all; 5 = Very much"
study$composite <- composite_score(
  items = c(trust = "How much do you trust the service?",
            worry = "How worried are you about using it?",
            clarity = "How clear is the information?"),
  scale = 1:5, method = "mean", reverse = "worry", minimum = 2
)
study$ratings <- composite_ratings(study$composite)
```

Use a separate study run for each scale or subscale you want to forecast. The resulting probability table, figure and contrasts use the participant composite as the outcome for each target.

Use the same rule to score raw survey items during [evaluation](#4-read-and-evaluate-the-results).

### Example: a 2 × 3 × 4 mixed design

Suppose the planned study asks adults aged 18 to 85 living in Sweden to rate municipal proposals.

| Factor | Levels | Assignment |
| --- | --- | --- |
| Message frame | Plain, benefits-focused | Between participants |
| Source | Council, independent experts, residents' association | Between participants |
| Proposal | Park, bus routes, cycle paths, street trees | Within participants |

Each participant would join one of six frame-by-source groups and rate all four proposals. The [example script](../examples/synthetic_forecast_examples.R) uses four cyclic orders within each group, with equal assignment shares. This gives **24 forecast targets and 96 presentations**. For example, the four orders contribute to a single distribution for `plain_council_parks`.

The park card appears between text blocks using `[[IMAGE]]`. Its `prior_text` describes the card when the park was shown before the current proposal. The outcome averages support, reverse-scored worry and acceptability. Each question uses a 1–5 scale and the score requires at least two answers. Responses 4, 2 and 3 give `(4 + (6 - 2) + 3) / 3 = 3.67`.

The script compares the two frames by averaging the 12 benefits-focused cells and subtracting the average of the 12 plain cells, compares the frames for the council only, and compares the framing difference for experts with the framing difference for the council. To adapt the example, add the two lines below to `work/my_study.R` immediately after the initial study definition. Open `examples/synthetic_forecast_examples.R` to see the definitions inside `factorial_practice_study()`, or copy that function into your study file. Change the group instructions, stimuli, scoring and contrasts together so the IDs agree.

```r
source("examples/synthetic_forecast_examples.R")
study <- factorial_practice_study()
```

### Counterbalancing, images and custom presentations

| Design or display | R setup |
| --- | --- |
| Between participants | Supply a named `list()` of conditions, each defined with `stimulus()`. |
| Between participants with crossed factors | Use `cross_conditions(groups, items)` to cross group instructions with item materials into separate targets. |
| Within participants, one at a time | Use `ordered_conditions(items)`. Its default cycles each item through each position. |
| Within participants, fixed order | Use `ordered_conditions(items, orders = list(fixed = names(items)))`. |
| Mixed, one at a time | Join one `ordered_conditions()` result per group. Give each a different `prefix`, and set `introduction`, `orders` and `weights` per group. |
| Within or mixed, all stimuli shown together | Put the full display in each relevant target. Set its `question` to specify which stimulus is rated. Use `cross_conditions()` to add group instructions if needed. |
| Custom presentations | Set each target's `presentations` to a named list. Each presentation has its own text, image and positive assignment weight. |

For example, two weighted sequences within a group:

```r
items <- list(park = stimulus("Add a park."), bus = stimulus("Add a bus route."))
orders <- list(park_first = c("park", "bus"), bus_first = c("bus", "park"))
counterbalance_items(names(items), orders, weights = c(2, 1))
ordered_conditions(items, orders, weights = c(2, 1), prefix = "control",
                   introduction = "Consider the proposal for your town.")
```

Each order lists all items once. Here the assignment shares are 2/3 and 1/3. For a custom presentation, put the full material in each variant:

```r
custom_target <- list(
  question = "How much do you support the proposal?",
  presentations = list(
    short = list(text = "Add a neighbourhood park.", weight = 2),
    long = list(text = "Read the card.\n\n[[IMAGE]]\n\nThe park would be open to everyone.",
                image = "docs/assets/factorial-park-card.png", weight = 1)
  )
)
```

Use one PNG or JPEG per presentation. Combine multiple images into a card if presented together. Use blank lines between text blocks. Put `[[IMAGE]]` once where the image belongs. OpenAI receives an image content block in that position. Ollama receives a separate attachment and the prompt marks its intended position. In sequential studies, give every earlier image a `prior_text` description via `stimulus()`. The forecast pools the order or presentation variants into a distribution for each target.

### Planned contrasts across multiple targets

Use `compare_to_reference()` to create comparisons against one reference, `compare_mean_sets()` for a difference between averages and `planned_contrast()` for coefficients such as a difference of differences. A contrast's coefficients must sum to zero. Specify the relative importance of a contrast with `weight`.

For distributions alone, supply an empty contrast table. This also turns off the default second-minus-first contrast for two targets.

```r
study$contrasts <- data.frame(
  contrast = character(), condition = character(),
  coefficient = numeric(), weight = numeric()
)
```

## 3. Preview and run the forecast

Leave `execute <- FALSE` in the study file, save it and run this in the Console:

```r
source("work/my_study.R")
```

The preview checks your inputs and shows the request count. The three image conditions above use 78 requests (9 decision and 69 generative) with the default 20 participant repetitions. Each presentation uses the full set of forecast instructions; the R script handles the individual requests. If you specify several orders, the script runs each presentation and pools the source distributions using the assignment shares before calibration.

Before executing, inspect the targets, presentation weights and prompt text. R prints the image position or attachment path.

```r
head(forecast_presentations(study))
preview_forecast_request(study, names(study$conditions)[1], instruction = 1,
                         provider = provider)
```

Use a presentation name from the table to inspect a different order. Inspect instruction numbers 1 through 7 to review all seven model messages. The [presentation examples](#counterbalancing-images-and-custom-presentations) cover custom and simultaneous displays.

When the plan is correct, set `execute <- TRUE`, save the file, and run the same `source()` command again. The API bills requests to your project. Review the planned count and the current API pricing before running. The script sends one request at a time. It saves the prompts, raw model responses and request log in the run folder. If the run stops after a connection failure, rerun with the same settings and output folder to continue from the saved responses. A timed-out request can still have reached the provider. Keep the saved forecast and its inputs before examining target outcomes.

If a model returns an unusable response, the script archives it and retries that request once with the same prompt and settings. The R console tells you which request was retried, where the original response was saved, and whether the retry succeeded. The request log records the retry as well. If the second response is also unusable, the script saves it and stops. Review the archived responses before deciding whether to rerun. The additional API request can be billed.

If R was forcibly stopped, check that the original process has ended before removing a leftover `.running` lock. Keep the study script and images at their original paths when resuming.

The calibrated forecast uses the bundled calibration settings. The equal-weight average assigns the same weight to each of the eight input distributions, including the two reconstructed from predicted moments. The same model requests produce both forecasts. `calibration.csv` records the method, its comparison and the number of inputs.

### Troubleshoot the preview and run

| What you see | What to check |
| --- | --- |
| R cannot open `src/R/run_study_forecast.R` or the vignette image | Open the extracted project and run from its root. Use `getwd()` and `file.exists("src/R/run_study_forecast.R")` to check the path. |
| The preview rejects a study field | Replace the angle-bracket placeholders in the study template. Check that the target IDs in the contrasts exactly match `names(study$conditions)` and that all contrast coefficients sum to zero. |
| The request count is larger than expected | Each presentation uses six requests plus the number of participant draws. Check the order-specific rows in `forecast_presentations(study)`. |
| An API or local model request fails | Check the model service, model IDs and access. The error identifies the failed request. Resume from the same run folder after resolving the cause. |
| You changed a stimulus, model or scoring rule | Preview again and use a fresh run folder so the earlier responses do not carry over. |


## 4. Read and evaluate the results

```r
results <- forecast_results(output)  # Print the means, SDs and contrasts; open the figure.
```

Open `forecast.png` in the run's `forecast/` folder if the figure does not open automatically. Both methods appear in `probabilities.csv` (the predicted share for each rating), `conditions.csv` (means and SDs) and `contrasts.csv`. Columns prefixed with `equal_weight_` contain the equal-weight average. In the contrast table, the difference is in original rating units. For each method, the standardized effect divides that difference by the square root of the mean predicted variance across the targets in the contrast. It is undefined if this denominator is zero.

Once the study is complete, run the first line once to make a blank counts file. Fill it in with observed counts for the same targets, then run the second line to compare both forecasts with the observed distributions and contrasts.

```r
forecast_counts(output)
# Fill in target_counts.csv in the run folder before continuing.
evaluate_forecast(output)
```

For an export with raw item responses, pass the forecast directory as `run` to `composite_counts()` to reuse its saved scoring rule. In `columns`, map the R item IDs to the survey column names. This example uses the item IDs from the 2 × 3 × 4 study and assumes one row per participant and target. If the export already contains the scored outcome, use `response_counts()` with that score column.

```r
observed <- composite_counts(
  "work/new_study_responses.csv", "work/new_study_counts.csv",
  run = output, participant = "participant", targets = "condition",
  columns = c(support = "Q1", worry = "Q2", accept = "Q3")
)
scores <- evaluate_forecast(output, counts = observed, output = file.path(output, "evaluation"))
read.csv(file.path(scores, "summary.csv"))
```

If the export has separate group and stimulus columns, use `targets = c("group", "stimulus")` to join them in that order. The joined codes must match the forecast. If raw answers are in long format with one row per participant, target and questionnaire item, use `item = "item_id", rating = "raw_rating"` instead of `columns`. For a table with `condition,rating,count` columns, use `import_count_table()`. To evaluate again, reuse the validated counts and pass a different evaluation directory to `evaluate_forecast()`. To import revised responses, write a new counts file as well.

### Test the workflow with a synthetic example

Before running a forecast for your own study, try this three-condition hiring example to check that your R setup can produce the expected tables and figure. It uses simulated model responses and runs without model calls. To check your connection to OpenAI, follow the setup steps in this guide.

Run this in the R Console from the downloaded project.

```r
if (!requireNamespace("jsonlite", quietly = TRUE)) {
  install.packages("jsonlite", repos = "https://cloud.r-project.org")
}
source("examples/synthetic_forecast_examples.R")
short_run <- run_practice(provider = "openai")

results <- forecast_results(short_run, show_plot = FALSE)
results$conditions
results$contrasts
results$figure
```

You should see three conditions and three planned contrasts. Open the PNG at `results$figure` to see the forecast distributions. The example saves its files in a new folder inside `work/`.

| Planned comparison | Calibrated points (standardized effect) | Equal-weight points (standardized effect) |
| --- | ---: | ---: |
| Degree − no degree | 8.78 (0.43) | 7.53 (0.42) |
| Degree with explanation − no degree | 10.97 (0.53) | 9.43 (0.53) |
| Average of the two degree conditions − no degree | 9.87 (0.48) | 8.48 (0.48) |

![Synthetic forecast distributions and planned contrasts](assets/hiring_forecast_comparison.png)

#### Advanced example: a 2 × 3 × 4 mixed design

This example shows a mixed design with counterbalancing, composite scoring and evaluation against simulated participant responses. Run it in the R Console from the downloaded project.

```r
if (!requireNamespace("jsonlite", quietly = TRUE)) {
  install.packages("jsonlite", repos = "https://cloud.r-project.org")
}
source("examples/synthetic_forecast_examples.R")
run <- factorial_practice(provider = "openai")

results <- forecast_results(run, show_plot = FALSE)
head(results$conditions)
results$contrasts
results$figure
read.csv(file.path(run, "scores", "summary.csv"))
```

Expect 768 simulated requests across the 96 presentations. Each presentation needs six individual requests and two generative participant draws in this example.

The script saves the forecast before generating the synthetic evaluation responses. For each of the 24 targets, the composite rule retains five participant scores and excludes one. Open the PNG at `results$figure` to see the distributions, means, SDs and contrasts. All generated files stay in a new folder inside `work/`.

##### Figure and example output

`conditions.csv` has 24 rows. Here are the two park forecasts for the council. These means and SDs are in composite-score units.

| Target | Calibrated mean (SD) | Equal-weight mean (SD) |
| --- | ---: | ---: |
| `plain_council_parks` | 3.21 (0.87) | 2.88 (0.72) |
| `benefits_council_parks` | 3.56 (0.84) | 3.26 (0.72) |

`probabilities.csv` has one row per target and possible composite score. For example, the calibrated forecast for `plain_council_parks` has probability **0.0160** at score 1. Each panel shows the full distribution for a target.

| Planned contrast | Calibrated difference (standardized effect) | Equal-weight difference (standardized effect) |
| --- | ---: | ---: |
| `benefits_minus_plain` | 0.34 (0.38) | 0.29 (0.39) |
| `benefits_minus_plain_council` | 0.35 (0.39) | 0.30 (0.39) |
| `framing_by_source_experts_vs_council` | 0.01 (0.01) | 0.01 (0.01) |

The standardized effect divides the mean difference by the marginal SD across the targets in that contrast.

![The synthetic forecast figure with 24 score distributions, means, SDs and planned contrasts](assets/municipal_policy_forecast_comparison.png)

In `scores/summary.csv` the calibrated forecast has a distribution error of **10.56%** and a mean absolute contrast error of **6.55%** of the score range. The equal-weight average has errors of **10.61%** and **7.35%**, respectively. Read `distribution_scores.csv` and `contrast_scores.csv` for the individual forecast and observed values. These results use synthetic responses.

[Both guides](../README.md)
