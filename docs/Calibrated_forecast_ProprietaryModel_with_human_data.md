# Calibrated forecast with human data for proprietary models

Use this guide when you have human responses from one or more separate earlier projects. R collects model forecasts for the planned study and applies V9 with human history.

| Role | Where you define it | Which design governs this step? |
| --- | --- | --- |
| **Earlier projects used for calibration** | `work/history_setup.R` defines `history`. | Supply observed human ratings or counts together with their scales, condition IDs and planned contrasts. |
| **Planned study being forecast** | `work/my_study.R` defines `study` and loads `history`. | Use the planned design, materials, outcome and contrasts to define the new forecasts. Use responses from the planned study later to evaluate its saved forecast. |

The designs can differ. In this example, three earlier projects supply nine historical targets across a two-group between-participant design, a three-stimulus within-participant design and a 2 × 2 mixed design. The **2 × 3 × 4 mixed design belongs to the planned study**. It defines 24 new forecast targets.

**In this guide**

- [Set up R](#1-set-up-r-and-the-models)
- [Import earlier data](#2-earlier-projects-for-calibration)
- [Define the planned study](#3-define-the-planned-study-to-forecast)
- [Counterbalancing, images and custom presentations](#counterbalancing-images-and-custom-presentations)
- [Composite scores and missing items](#composite-scores-reverse-scoring-and-missing-items)
- [Planned contrasts](#planned-contrasts-across-multiple-targets)
- [Preview and run](#4-preview-and-run-the-forecast)
- [Read results and evaluate](#5-read-and-evaluate-the-results)
- [Run the synthetic example and inspect the results](#run-the-synthetic-example)

## 1. Set up R and the models

Download the [ZIP from GitHub](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip) and extract it. You can also open the [repository](https://github.com/preiky/calibrated-forecasting) and choose **Code → Download ZIP**. Access to the private repository is required to download the ZIP. Install [R](https://cran.r-project.org/) and [RStudio Desktop](https://posit.co/download/rstudio-desktop/) if needed, then open **Calibrated forecasting.Rproj** in the extracted folder.

For a first run with synthetic inputs, go straight to [the complete synthetic example](#run-the-synthetic-example). It starts from this download and needs only the R package `jsonlite`.

1. Sign in to the [OpenAI API platform](https://platform.openai.com/). Select or create a project with access to GPT-6 Luna and the Decisions and Responses endpoints. Set up billing for API usage. [API quickstart](https://developers.openai.com/api/docs/quickstart) · [API pricing](https://developers.openai.com/api/docs/pricing)
2. In the project's [API keys page](https://platform.openai.com/api-keys), create a project key and copy it. The key authenticates R's requests to your project. Keep it out of the study file and any files you share. [Project API keys](https://developers.openai.com/api/docs/guides/api-keys)
3. In the RStudio **Console**, install the packages once. Run the second block at the start of each R session and paste the key into the password dialog. This sets the key for the current session.

```r
install.packages(c("curl", "jsonlite", "rstudioapi"), repos = "https://cloud.r-project.org")
```

```r
source("src/R/automate.R")
use_openai_key()
```

The script calls GPT-6 Luna through the Decisions API for choice probabilities and through the Responses API for generated outputs. With this route, OpenAI receives the study materials and any images specified in the study file. Historical and target human ratings are not sent to the provider. [Decisions API](https://developers.openai.com/api/docs/guides/decisions) · [Responses API](https://developers.openai.com/api/reference/resources/responses/methods/create)

R uses the same frozen **V9** rule for open and proprietary models. For each condition of the planned study, it collects six direct forecasts and a separate population mean and SD, then reconstructs two distributions from those moments. V9 weights the forecasts using their agreement across instructions, estimates condition means and distribution shapes, and derives each effect from the final means. Use consistent IDs for repeated manipulations, for example `park_control`, `park_info`, `bus_control` and `bus_info`. The shared words let V9 recognize analogous contrasts across scenarios.

## 2. Earlier projects for calibration

Prepare a separate design and human dataset for each earlier project. You need the possible ratings, the IDs of the conditions people actually saw, the observed response distribution per condition and the planned contrasts. Individual ratings can be converted to counts in R. Use the original scoring rule for composite outcomes. Means and SDs alone cannot recover the full response distributions.

For example, suppose an earlier project compared a control and a message condition on a 1–7 scale. A counts file has columns `condition,rating,count`. List every **allowed** rating in the design, even if nobody selected it. Omitted count rows on that scale are treated as zero. Save this setup in `work/history_setup.R`, replacing the file path and IDs with your own.

```r
source("src/R/automate.R")
earlier_study <- history_design(
  conditions = c("control", "message"), ratings = 1:7,
  contrasts = planned_contrast("message_minus_control", c(control = -1, message = 1)),
  project_id = "earlier_trial")
history <- list(
  earlier_trial = history_project(study = earlier_study, counts = "work/earlier_counts.csv")
)
review_history(history)
```

If you have individual responses, create the counts file once before sourcing the setup above. For a survey with condition column `group` and scored outcome `score`, run the following after defining `earlier_study`.

```r
response_counts("work/earlier_responses.csv", "work/earlier_counts.csv",
                study = earlier_study, targets = "group", rating = "score")
```

Add one named entry to `history` per independent project. Keep its ID distinct from the planned project's ID. Conditions can have the same names across projects. Condition and contrast weights default to equal weights within their respective sets. Supply condition weights through `history_design(..., weights = ...)` and contrast weights through `planned_contrast(..., weight = ...)` when the design calls for them. Keep the human files local. Only the new study requires model forecasts.

### Match the export to the earlier study

Use UTF-8 CSV or TSV with a header. Comma, semicolon and tab separators are accepted. Semicolon-separated exports can use a decimal comma. Use a separate file for each project or part. Match the condition IDs and rating scale recorded in that historical study.

| Layout | R import |
| --- | --- |
| Long, already scored | `response_counts()`, selecting one or more target columns and the rating column. |
| Wide, already scored | `wide_responses()` maps rating columns to item IDs, then `response_counts()` tabulates them. |
| Aggregated counts | `import_count_table()` validates `condition,rating,count` in that order. |
| Raw composite items, wide | `composite_counts()` with `columns = c(item_id = "CSV_column", ...)`. |
| Raw composite items, long | `composite_counts()` with `item = "item_id", rating = "raw_rating"`. |

Use `study = earlier_study` to import human responses using their historical design. Use `run = "work/earlier_run"` when importing against a saved forecast. For between-participant data, use the group or condition column as the target ID. For within-participant data, use the stimulus column. For mixed data, use `targets = c("group", "stimulus")` to form IDs like `control_park`. Set `prefix` only if it is part of the forecast IDs.

Count targets from the design of each earlier study. The rating columns in the export tell you how to map the responses.

| Earlier study | Example targets | What changes when there are more items? |
| --- | --- | --- |
| Between participants with three conditions | `control`, `brief`, `detailed` | Add each administered condition. Three questionnaire questions scored together still give one outcome per participant. |
| Within participants with four stimuli | `park`, `bus`, `paths`, `shade` | Add each stimulus to the wide mapping or include its ID on each row of the long file. Pool order variants if the forecast pools them. |
| Mixed, two groups by four stimuli | Eight group and stimulus pairs | In long format each row identifies both the group and stimulus. In wide format select the group column and map all four item columns. |
| Mixed, different stimuli per group | `control_park`, `control_bus`, `info_park` | Define only the administered pairs as targets. Use long data and omit unadministered pairs. A missing rating for an administered pair is treated according to the study's exclusion rule. |

```r
# Already scored, long format
response_counts("work/mixed.tsv", "work/mixed_counts.csv",
  study = earlier_study, targets = c("group", "stimulus"), rating = "score")

# Already scored, wide format with one column per stimulus
wide <- wide_responses("work/earlier.csv", items = c(park = "Q1", bus = "Q2"), group = "Group")
response_counts(wide, "work/earlier_counts.csv", study = earlier_study,
  targets = c("group", "item"), rating = "rating")

# Already tabulated, with full target IDs
import_count_table("work/totals.tsv", "work/validated_counts.csv", study = earlier_study)
```

Apply your prespecified exclusions before import. For already scored long or wide files, `drop_missing = TRUE` skips missing ratings. Counts tables have no information about how many responses were excluded. Use `attr(counts, "excluded")` to inspect exclusions returned by the scored or composite imports.

For example, the below file contains a full set of target IDs for an earlier mixed study that did not show the bus proposal to the information group. The names in `earlier_study$conditions` must be `control_park`, `control_bus` and `info_park`.

```text
participant,group,stimulus,score
p01,control,park,4
p01,control,bus,3
p02,info,park,5
```

Use `targets = c("group", "stimulus")` and `rating = "score"`. If different groups received different stimuli and the export is wide, reshape by the stimuli actually administered before counting. A blank in a column corresponding to an unadministered stimulus is not a response.

#### Ratings stored by position

If columns record the first and second ratings regardless of which stimulus was shown, use the corresponding stimulus ID columns. For example, `shown_1 = "bus"` and `score_1 = 4` maps to the bus target even when another person saw the park first.

```r
long <- position_responses("work/positions.csv",
  item_columns = c("shown_1", "shown_2"),
  rating_columns = c("score_1", "score_2"),
  participant = "participant", group = "group")
response_counts(long, "work/position_counts.csv", study = earlier_study,
  targets = c("group", "item"), drop_missing = TRUE)
```

Omit `group` and use `targets = "item"` for a within-only study. Extend both column vectors in the same order for more positions. If you have an assigned-order code but no item ID columns, use the order assignment record to identify the stimulus at each position before importing.

#### Composite scores

For a saved forecast, pass its run directory to `composite_counts()` to reuse its scoring rule. When importing from the historical design, add that study’s original scoring rule to `earlier_study` as shown below, then pass `study = earlier_study` to `composite_counts()` in place of `run`.

```r
earlier_study$composite <- composite_score(
  c(trust = "How much do you trust it?",
    worry = "How worried are you about it?",
    clarity = "How clear is the information?"),
  1:5, reverse = "worry", minimum = 2
)
earlier_study$ratings <- composite_ratings(earlier_study$composite)
```

If your export already has the scored outcome, pass that column to `response_counts()` and check that its values match the forecast’s score scale.

For wide raw data, use one row per participant and forecast target and one column per item. For long raw data, use one row per participant, target and questionnaire item. Use blanks for missing item responses. For an export with separate question columns for every stimulus, reshape it so each participant–stimulus pair has its own row. Use this R import.

```r
counts <- composite_counts("work/earlier_survey.csv", "work/composite_counts.csv",
  study = earlier_study, participant = "participant_id",
  targets = c("group", "stimulus"),
  columns = c(trust = "Q1", worry = "Q2", clarity = "Q3"))
attr(counts, "excluded")
```

For a long file replace `columns` with `item = "item_id", rating = "raw_rating"`. The missing-item rule is applied separately to each participant–target pair.

Set `targets` to the columns that identify the outcome in the earlier study. For one composite per group and stimulus, use `targets = c("group", "stimulus")`. For one composite per participant in a group-level forecast, use the group column alone. Set the item mapping separately for each earlier project so it matches that project’s scoring rule.

#### Check your mapping before fitting

Compare `names(earlier_study$conditions)` with the target IDs in your counts file. For a saved run, inspect `forecast_results("work/earlier_run", show_plot = FALSE)$conditions$condition`. Inspect the number of usable ratings per target and double-check the usable counts against your survey.

```r
review_history(list(earlier_project = history_project(study = earlier_study, counts = counts)))
```

For a saved run, replace `study = earlier_study` with `run = "work/earlier_run"`. Every forecast target needs at least one usable rating. A counts table may omit individual scale points with zero responses. For duplicate records in already scored exports, check the participant and target key before counting. Keep the counts filename when resuming a run with the same inputs. When the survey or mapping changes, write a new counts file and use it in the next forecast.

| Import message | What to check |
| --- | --- |
| Unexpected target IDs or missing targets | Inspect the exact code, column order and prefix. For a mixed design with different stimuli by group, include only the pairs that participants could see. |
| No usable ratings for a target | Confirm that the export contains valid responses for that target and check how blanks and excluded participants were handled. |
| Ratings outside the allowed scale | Match the earlier study scale and the earlier scoring rule. For multiple questionnaire questions, map the original item answers to the earlier composite definition. |
| The counts file already exists | Keep the existing file when resuming with the same inputs. To test a new mapping, write to a new file and update `history_setup.R`. |


You can combine previously saved designs and newly entered designs in the same forecast.

### Using a saved design

If an earlier run is already available, its input folder can supply the design and scale. For example, replace the entry above with `history_project(run = "work/earlier_run", counts = "work/earlier_counts.csv")`. V9 uses the observed responses for historical calibration. You do not need to rerun the old models or use the same provider. For an earlier project with multiple parts, register the parts together as one project so it receives one project's weight. The helper `combine_history_runs()` supports previously saved runs.

## 3. Define the planned study to forecast

In the RStudio **Console**, run:

```r
source("src/R/automate.R")
open_study_file("openai", "with")
```

If `work/my_study.R` already exists, R opens that file with its current settings. Check that `provider <- "openai"` and `calibration <- "with"` match this guide. Use a new `output` folder for a different study, calibration mode or model configuration. Run from the repository root so the relative paths resolve.

In the file that opens, fill in the population, question, allowed ratings and scale labels. Enter the materials participants will see and use the exact rating question. The file already loads the R functions you need. Paste **one** of the design blocks below after `study <- list(...)` and before the history and run settings at the bottom. Replace `history <- NULL` with `source("work/history_setup.R")` to load the earlier projects prepared in step 2. Each block replaces the default conditions and sets the comparisons.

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

Use the same rule to score raw survey items during [evaluation](#5-read-and-evaluate-the-results).

### Worked example: a 2 × 3 × 4 mixed design

The planned study in this example asks adults aged 18 to 85 living in Sweden to rate municipal proposals. This design determines the new forecast targets. The projects from step 2 supply the calibration.

| Factor | Levels | Assignment |
| --- | --- | --- |
| Message frame | Plain, benefits-focused | Between participants |
| Source | Council, independent experts, residents' association | Between participants |
| Proposal | Park, bus routes, cycle paths, street trees | Within participants |

Each participant would join one of six frame-by-source groups and rate all four proposals. The [example script](../examples/forecasts.R) uses four cyclic orders within each group, with equal assignment shares. This gives **24 forecast targets and 96 presentations**. For example, the four orders contribute to a single distribution for `plain_council_parks`.

The park card appears between text blocks using `[[IMAGE]]`. Its `prior_text` describes the card when the park was shown before the current proposal. The outcome averages support, reverse-scored worry and acceptability. Each question uses a 1–5 scale and the score requires at least two answers. Responses 4, 2 and 3 give `(4 + (6 - 2) + 3) / 3 = 3.67`.

The script compares the two frames by averaging the 12 benefits-focused cells and subtracting the average of the 12 plain cells, compares the frames for the council only, and compares the framing difference for experts with the framing difference for the council. To adapt the example, add the two lines below to `work/my_study.R` immediately after the initial study definition. Open `examples/forecasts.R` to see the definitions inside `factorial_practice_study()`, or copy that function into your study file. Change the group instructions, stimuli, scoring and contrasts together so the IDs agree.

```r
source("examples/forecasts.R")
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

## 4. Preview and run the forecast

Leave `execute <- FALSE` in the study file, save it and run this in the Console:

```r
source("work/my_study.R")
```

The preview checks your inputs and shows the request count. The three image conditions above use 78 requests (9 decision and 69 generative) with the default 20 participant repetitions. Each presentation uses the full set of forecast instructions; the R script handles the individual requests. If you specify several orders, the script runs each presentation and pools the source distributions using the assignment shares before calibration. Both calibration modes make model requests only for the planned study.

Before executing, inspect the targets, presentation weights and prompt text. R prints the image position or attachment path.

```r
head(forecast_presentations(study, history))
preview_forecast_request(study, names(study$conditions)[1], instruction = 1,
                         provider = provider)
```

Use a presentation name from the table to inspect a different order. Inspect instruction numbers 1 through 7 to review all seven model messages. The [presentation examples](#counterbalancing-images-and-custom-presentations) cover custom and simultaneous displays.

When the plan is correct, set `execute <- TRUE`, save the file, and run the same `source()` command again. The API bills requests to your project. Review the planned count and the current API pricing before running. The script sends one request at a time. It saves the prompts, raw model responses and request log in the run folder. If the run stops after a connection failure, rerun with the same settings and output folder to continue from the saved responses. If a saved response is unusable, inspect the file named in the error. If you decide to retry that request, pass its path and the run folder to `archive_forecast_response()` to preserve it for review, then rerun with the same settings. A timed-out request can still have reached the provider. Keep the saved forecast and its inputs before examining target outcomes.

If R was forcibly stopped, check that the original process has ended before removing a leftover `.running` lock. Keep the study script, images and historical files at their original paths when resuming.

Historical human outcomes inform distribution shape, typical effect magnitude and between-scenario dispersion. `calibration.csv` records V9, the mode and the number of historical projects.

### Troubleshoot the preview and run

| What you see | What to check |
| --- | --- |
| R cannot open `src/R/automate.R` or the vignette image | Open the extracted project and run from its root. Use `getwd()` and `file.exists("src/R/automate.R")` to check the path. |
| The preview rejects a study field | Replace the angle-bracket placeholders in the study template. Check that the target IDs in the contrasts exactly match `names(study$conditions)` and that all contrast coefficients sum to zero. |
| The request count is larger than expected | Each presentation uses six requests plus the number of participant draws. Check the order-specific rows in `forecast_presentations(study, history)`. |
| An API or local model request fails | Check the model service, model IDs and access. The error identifies the failed request. Resume from the same run folder after resolving the cause. |
| You changed a stimulus, model or scoring rule | Preview again and use a fresh run folder so the earlier responses do not carry over. |


## 5. Read and evaluate the results

```r
results <- forecast_results(output)  # Print the means, SDs and contrasts; open the figure.
```

Open `forecast.png` in the run's `forecast/` folder if the figure does not open automatically. The same folder contains `probabilities.csv` (the predicted share for each rating), `conditions.csv` (means and SDs) and `contrasts.csv`. In the contrast table, `forecast` is in original rating units. `standardized_effect` divides it by the square root of the mean predicted variance across the targets in that contrast. It is undefined if this denominator is zero.

Once the study is complete, run the first line once to make a blank counts file. Fill it in with observed counts for the same targets, then run the second line to compare predicted and observed distributions and contrasts.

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

### Run the synthetic example

Run this in the R Console from the downloaded project.

```r
if (!requireNamespace("jsonlite", quietly = TRUE)) {
  install.packages("jsonlite", repos = "https://cloud.r-project.org")
}
source("examples/forecasts.R")
runs <- factorial_practice(calibration = "with", provider = "openai")
run <- runs[["with"]]

results <- forecast_results(run, show_plot = FALSE)
head(results$conditions)
results$contrasts
results$figure
read.csv(file.path(run, "scores", "summary.csv"))
```

Expect 768 simulated requests for the new study. The three historical projects use local human data. The script generates and imports a between-participant file (2 groups, 1–5), a wide within-participant file (3 stimuli, 1–7) and a long mixed file (2 groups × 2 stimuli, 0–10). Inspect the raw files and corresponding counts in `file.path(dirname(run), "earlier_responses")`. The historical counts printed before the run cover nine targets across the three projects.

The script saves the forecast before generating the synthetic evaluation responses. For each of the 24 targets, the composite rule retains five participant scores and excludes one. Open the PNG at `results$figure` to see the distributions, means, SDs and contrasts. All generated files stay in a new folder inside `work/`.

#### Figure and example output

`conditions.csv` has 24 rows. Here are the two park forecasts for the council. These means and SDs are in composite-score units.

| Target | Mean | SD |
| --- | ---: | ---: |
| `plain_council_parks` | 3.21 | 0.87 |
| `benefits_council_parks` | 3.56 | 0.82 |

`probabilities.csv` has one row per target and possible composite score. For example, `plain_council_parks` has probability **0.0157** at score 1. Each panel shows the full distribution for a target.

| Planned contrast | Difference in points | Marginal SD | Standardized effect |
| --- | ---: | ---: | ---: |
| `benefits_minus_plain` | 0.34 | 0.88 | 0.39 |
| `benefits_minus_plain_council` | 0.35 | 0.89 | 0.39 |
| `framing_by_source_experts_vs_council` | 0.01 | 0.88 | 0.01 |

The standardized effect divides the mean difference by the marginal SD across the targets in that contrast.

![The synthetic forecast figure with 24 score distributions, means, SDs and planned contrasts](assets/factorial-with.png)

In this example, `calibration.csv` records V9 with three historical projects.

In `scores/summary.csv` the calibrated forecast has a distribution error of **10.43%** and a mean absolute contrast error of **6.55%** of the score range. Read `distribution_scores.csv` and `contrast_scores.csv` for the individual forecast and observed values. These results use synthetic responses.

#### Optional three-condition example

For a shorter example, run `source("examples/forecasts.R")` and `short_run <- run_practice("with", provider = "openai")`, then inspect `forecast_results(short_run, show_plot = FALSE)`. This example uses the hiring materials from the between-participant section.

| Planned comparison | Forecast (points) | Marginal SD | Standardized effect |
| --- | ---: | ---: | ---: |
| Degree − no degree | 8.78 | 20.67 | 0.42 |
| Degree with explanation − no degree | 10.97 | 20.56 | 0.53 |
| Average of the two degree conditions − no degree | 9.87 | 20.62 | 0.48 |

![Synthetic forecast distributions and planned contrasts](assets/practice-with.png)

[All four guides](../README.md)
