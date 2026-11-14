# Calibrated forecast with human data for proprietary models

Use this guide to forecast the distribution of ratings in a planned study when you have relevant human responses and corresponding model forecasts from separate earlier projects. Fill in one R file with your study details. The script submits the required model requests, calibrates the responses and saves the forecast and a figure.

## 1. Set up R and the models

Download the [ZIP from GitHub](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip) and extract it. You can also open the [repository](https://github.com/preiky/calibrated-forecasting) and choose **Code → Download ZIP**. Access to the private repository is required to download the ZIP. Install [R](https://cran.r-project.org/) and [RStudio Desktop](https://posit.co/download/rstudio-desktop/) if needed, then open **Calibrated forecasting.Rproj** in the extracted folder.

For a first run with synthetic inputs, go straight to [the complete practice run](#try-the-whole-workflow-without-a-model-or-api-key). It starts from this download and needs only the R package `jsonlite`.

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

## 2. Open and fill in your study file

In the RStudio **Console**, run:

```r
source("src/R/automate.R")
open_study_file("openai", "with")
```

In the file that opens, fill in the population, question, allowed ratings and scale labels. Enter the materials participants will see and use the exact rating question. The file already loads the R functions you need. Paste **one** of the design blocks below after `study <- list(...)` and before the history and run settings at the bottom. Each block replaces the default conditions and sets the comparisons.

### Between-participant design: three conditions with images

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

The first two rows compare each degree condition with the reference. The third subtracts the reference mean from the average of the two degree means. If you also want to compare the two degree conditions directly, add `compare_to_reference(c("university_degree", "degree_with_explanation"), reference = "university_degree")` with `rbind()`. Include only comparisons you plan to report: the list also informs calibration. These are forecasts of planned contrasts; the script does not produce an omnibus test or p-values.

The two PNGs are included. To use your own materials, copy PNG or JPEG files into `work/` and set each `image` to its path, for example `image = "work/version_b.jpg"`. View the [degree card](assets/university-degree.png) to see what the example attaches. Omit `image` for a text-only stimulus. For an image-only stimulus, use `stimulus(image = "work/card.png")`. To show several images together, combine them into a single PNG or JPEG in the intended layout.

### Within-participant design: items and order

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

### Mixed design: group by item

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

### Composite outcome: several questions scored together

Use a composite when several questionnaire items define one outcome. For example, a study planned for Swedish adults could measure confidence in a public service by averaging trust, reverse-scored worry and clarity. Use the same scoring rule in every forecast target. Conditions, images and stimulus orders are specified separately, as above.

Define the item questions, common integer scale, reverse scoring and minimum number of answers before calling `run_study()`. Use `method = "sum"` for a total that requires all items. For a mean, omit `minimum` if every item must be answered. The following code derives the allowed outcomes from the scoring rule.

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

For example, raw responses 4, 2 and 3 become 4, 4 and 3 after reversing worry (`6 - 2 = 4`), giving `11 / 3`. With only trust and worry answered, the score is 4; with only one answer, it is missing. The forecast, figure and contrasts describe the distribution of **participant composite scores**, not the distribution of the individual items. Do not construct this distribution by averaging separate item forecasts. Run each separate scale or subscale as its own outcome.

Use `composite_counts()` to score raw survey items in wide or long format. It uses the scoring rule for the study or saved run you pass to it. Earlier projects can use their own item sets and scoring. Import the new study's responses for evaluation after saving the forecast. See [R import examples](Survey_and_run_review.md#composite-scores).

### Add the earlier projects

Keep the new project entirely out of the historical inputs. For each earlier project, prepare **the eight model forecast sources and the observed rating counts for the same targets**. Use the same model family and forecast procedure as for the new study. A final calibrated figure, a table of means and SDs, or a paper reporting only an effect size cannot replace these inputs.

Earlier projects do not have to match the new study or each other. Keep each project's own population, materials, questions, rating scale, orders and planned contrasts. Use one entry in `history` per separate project, with a separate counts file for each. A project with more items or respondents does not receive more total weight in fitting simply because it is larger. Within each project, the fitting retains the relative weights of its targets and contrasts. The guide's template uses equal target weights by default.

| Example earlier project | Forecast targets | Rating scale | How to prepare responses |
| --- | --- | --- | --- |
| `earlier_between` | 2 groups | 1–5 | Use the group and rating columns. |
| `earlier_within` | 3 items, pooled over assigned orders | 1–7 | Name the rating column for each item; keep one response per participant and item. |
| `earlier_mixed` | 2 groups × 2 items, pooled over order within each group | 0–10 | Join the group and item codes; keep one response per participant and item. |

The numbers above are examples. Map as many stimulus IDs as the earlier study used. In a mixed design the targets are the administered group and stimulus pairs. Questionnaire items that form a composite map to one score per participant and target. See the [import examples](Survey_and_run_review.md#import-survey-files) for uneven layouts and all supported formats.

For each project, choose the route below that matches what you have. You can mix routes in a single forecast.

#### A. You already have the model forecasts

Use the **run folder** from the earlier forecast, the one containing `target/inputs/` and `forecast/`. If you have tabulated counts, check and convert them with `import_count_table()` using `condition,rating,count`. Otherwise create it from the earlier project's responses:

```r
# Group and Score are columns in the earlier project's response export.
response_counts(
  "work/earlier_between_responses.csv", "work/earlier_between_counts.csv",
  run = "work/earlier_between_run", targets = "Group", rating = "Score",
  prefix = "hb"
)
```

Use `prefix = "hb"` only if the saved run used IDs such as `hb_control` and the export contains `control`. If the export already uses the exact target IDs, omit `prefix`. To check the saved IDs and make a blank spreadsheet instead, run `forecast_counts("work/earlier_between_run", file = "work/earlier_between_counts.csv")`. Fill in the count for every rating, using zero for ratings nobody selected.

In `work/my_study.R`, register that project with `history_project(run = "work/earlier_between_run", counts = "work/earlier_between_counts.csv")`. This makes no model requests for the saved project. Check that the saved inputs came from the intended model family, model versions and settings; the counts check cannot verify those choices. Use the same response reshaping examples below for saved within and mixed runs; pass `run = "..."` in place of `study = ...`.

#### B. You have the responses and materials, but still need the model forecasts

Paste the study definitions you need **after your new study definition and before `history <- ...`** in `work/my_study.R`. Replace the example text, design IDs, scale and planned contrasts with the ones from each earlier project. In the Console, run each counts command once, using your own response file. To make the earlier study definitions available in the Console, select each definition in the editor and click **Run** before running its counts command. The raw response files and counts stay local; they are used for fitting, never included in model prompts. Recreate the earlier prompts from the study materials without using the observed ratings to change the prompts or choose model settings.

**Earlier between-participant study.** The export has columns `Group` (codes `control` or `message`) and `Score` (numeric ratings). Here the response code `message` maps to the forecast target `hb_message`.

```r
earlier_between <- list(
  project_id = "earlier_between",
  population = "Adults living in Sweden",
  question = "How convincing is this message?",
  ratings = 1:5, anchors = "1 = Not at all; 5 = Very",
  conditions = list(
    hb_control = stimulus("The town is considering a new park."),
    hb_message = stimulus("The town is considering a new park to make walking easier.")
  ),
  contrasts = compare_to_reference(c("hb_control", "hb_message"), "hb_control")
)
```

```r
response_counts(
  "work/earlier_between_responses.csv", "work/earlier_between_counts.csv",
  study = earlier_between, targets = "Group", rating = "Score", prefix = "hb"
)
```

**Earlier within-participant study.** The export has one row per participant, with scores in columns `Q1`, `Q2`, and `Q3` for the same three items regardless of presentation order. If your export uses columns for *positions* rather than item identities, use `position_responses()` to pair each score with the item actually shown. See [the position-column example](Survey_and_run_review.md#ratings-stored-by-position). This example uses three cyclic orders with equal assignment; pass your actual `orders` and `weights` if they differ.

```r
within_items <- list(
  parks = stimulus("Add more parks."),
  transit = stimulus("Add more bus routes."),
  paths = stimulus("Add more cycle paths.")
)
earlier_within <- list(
  project_id = "earlier_within",
  population = "Adults living in Sweden",
  question = "How much do you support this proposal?",
  ratings = 1:7, anchors = "1 = Strongly oppose; 7 = Strongly support",
  conditions = ordered_conditions(within_items, prefix = "hw"),
  contrasts = compare_to_reference(c("hw_parks", "hw_transit", "hw_paths"), "hw_parks")
)
```

```r
within_scores <- wide_responses(
  "work/earlier_within_responses.csv",
  items = c(parks = "Q1", transit = "Q2", paths = "Q3")
)
response_counts(
  within_scores, "work/earlier_within_counts.csv",
  study = earlier_within, targets = "item", prefix = "hw"
)
```

**Earlier mixed study.** The export is already long: it has one scored row per participant and item, with columns `Group` (`plain` or `info`), `Item` (`parks` or `paths`) and `Score`. In this example, the two orders are assigned equally in the plain group and 2:1 in the info group.

```r
mixed_items <- list(
  parks = stimulus("Add more parks."),
  paths = stimulus("Add more cycle paths.")
)
mixed_orders <- list(parks_first = c("parks", "paths"),
                     paths_first = c("paths", "parks"))
earlier_mixed <- list(
  project_id = "earlier_mixed",
  population = "Adults living in Sweden",
  question = "How much do you support this proposal?",
  ratings = 0:10, anchors = "0 = Strongly oppose; 10 = Strongly support",
  conditions = c(
    ordered_conditions(mixed_items, orders = mixed_orders, prefix = "hm_plain"),
    ordered_conditions(mixed_items, orders = mixed_orders, weights = c(2, 1),
                       prefix = "hm_info", introduction = "Consider the expected benefits.")
  ),
  contrasts = average_item_contrast("info_minus_plain", names(mixed_items),
                                   positive = "hm_info", negative = "hm_plain")
)
```

```r
response_counts(
  "work/earlier_mixed_responses.csv", "work/earlier_mixed_counts.csv",
  study = earlier_mixed, targets = c("Group", "Item"), rating = "Score", prefix = "hm"
)
```

For instance, the rows below contribute two ratings to `hm_info_parks` and one to `hm_plain_paths`. The actual file must contain usable ratings for **all four** targets. A mixed export in wide format can first be reshaped with `wide_responses(data, items = c(parks = "Q1", paths = "Q2"), group = "Group")`; then use `targets = c("group", "item")` and leave `rating` at its default.

```text
Group,Item,Score
info,parks,7
info,parks,7
plain,paths,4
```

The count table includes one row per allowed rating and target. For the rows above it includes `hm_info_parks,7,2` and `hm_plain_paths,4,1`. The helper checks that the IDs match and that scores are on the specified scale. It does not reverse-score items, compute composites, remove duplicate participant rows or apply study exclusions. Do those steps first using the original scoring and analysis rules. Blank scores stop the conversion unless you explicitly use `drop_missing = TRUE`. Order is not a target column here: the forecasts already mix orders within each item and group. Pool observed ratings within the matching item and group. If realized order shares differ materially from those used for the forecast, align the historical forecast mixture and observed counts before fitting; the helper does not reweight ratings by order.

**Several experiments or scales in one earlier project.** If they share a scale and can be specified together, use one study definition with distinct target and contrast names. Otherwise, give each part its own study file, choose a different `output` folder for each, and use `calibration <- "without"` to collect the source forecasts. Use the same model family and settings as in the new study. The combination uses those source forecasts, regardless of the calibration applied in the part's saved figure. Make its counts file as above, then combine the runs into **one** historical entry:

```r
combined_history <- combine_history_runs(
  runs = c("work/prior_part_a", "work/prior_part_b"),
  counts = c("work/prior_a_counts.csv", "work/prior_b_counts.csv"),
  output = "work/prior_combined"
)
# Add prior_combined = combined_history inside your history <- list(...) below.
```

Run this once in the Console after making the part files. On later sessions use `history_project(run = "work/prior_combined", counts = "work/prior_combined/target_counts.csv")` in the history list. Use distinct target and contrast names across the parts. Parts have equal relative weight by default; use `weights` if the original analysis specified a different weighting. Each part keeps its scale and its own contrasts. The tool does not compare means across incompatible scales. Keep unadministered group-by-item combinations out of the study definitions and counts.

#### Register the projects and check the preview

After generating the counts files, replace `history <- NULL` in the new study file. Each list name is a project ID. The condition IDs in the historical projects must be distinct from those in the new study. This example reuses the between forecasts and generates the other two sets from their study definitions:

```r
history <- list(
  earlier_between = history_project(
    run = "work/earlier_between_run", counts = "work/earlier_between_counts.csv"
  ),
  earlier_within = history_project(
    study = earlier_within, counts = "work/earlier_within_counts.csv"
  ),
  earlier_mixed = history_project(
    study = earlier_mixed, counts = "work/earlier_mixed_counts.csv"
  )
)
```

If the between forecasts also need generating, replace its `run = ...` with `study = earlier_between`. The preview validates all count files before any requests are sent. For the three-condition new study above, the saved between run adds zero requests. The within project adds nine presentations (three items × three orders) and the mixed project adds eight (two groups × two items × two orders). With the default 20 participant repetitions, the preview reports **520 requests** across 20 presentations, including the new study. After the run, check that `historical_projects` in `corrections.csv` is 3.

If you have no suitable earlier projects, use the [guide without human data](Calibrated_forecast_ProprietaryModel_without_human_data.md).

## 3. Run the forecast

Leave `execute <- FALSE` in the study file, save it and run this in the Console:

```r
source("work/my_study.R")
```

The preview checks your inputs and shows the request count. The three image conditions above use 78 requests (9 decision and 69 generative) with the default 20 participant repetitions. Each presentation uses the full set of forecast instructions; the R script handles the individual requests. If you specify several orders, the script runs each presentation and pools the source distributions using the assignment shares before calibration. The preview includes requests for earlier projects only if you ask the script to generate their forecasts.

Before executing, inspect the targets, presentation weights and prompt text. R prints the image position or attachment path.

```r
head(forecast_presentations(study, history))
preview_forecast_request(study, names(study$conditions)[1], instruction = 1,
                         provider = provider)
```

Use a presentation name from the table to inspect a different order. Inspect instruction numbers 1 through 7 to review all seven model messages. See the [R reference](Survey_and_run_review.md) for custom presentations, survey imports and recovery.

When the plan is correct, set `execute <- TRUE`, save the file, and run the same `source()` command again. The API bills requests to your project. Review the planned count and the current API pricing before running. The script sends one request at a time. It saves the prompts, raw model responses and request log in the run folder. If the run stops after a connection failure, rerun with the same settings and output folder to continue from the saved responses. If a saved response is unusable, inspect the file named in the error. If you decide to retry that request, pass its path and the run folder to `archive_forecast_response()` to preserve it for review, then rerun with the same settings. A timed-out request can still have reached the provider. Keep the saved forecast and its inputs before examining target outcomes.

The method gives more weight to sources with lower historical distribution and contrast errors. It fits the weights and corrections on the earlier projects, then applies the fitted weights and half of each estimated correction to the new forecasts. The output includes `weights.csv` and `corrections.csv`, which also reports the numbers of historical projects and contrast-connected groups.

## 4. Inspect and evaluate the forecast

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

You can also import an existing survey directly. The [R import examples](Survey_and_run_review.md#import-survey-files) cover long or wide ratings, raw composite items and tabulated counts. Use the completed `run` as the reference, then pass its observed counts to `evaluate_forecast()`.

### Try the whole workflow without a model or API key

From the RStudio Console, run:

```r
# Install once if needed.
if (!requireNamespace("jsonlite", quietly = TRUE)) {
  install.packages("jsonlite", repos = "https://cloud.r-project.org")
}
source("src/R/practice.R")
example_run <- run_practice("with", provider = "openai")
example_results <- forecast_results(example_run, show_plot = FALSE)
example_results$figure

# Read the separate synthetic survey created after saving the forecast.
practice_counts <- response_counts(
  file.path(dirname(example_run), "target_responses.csv"),
  file.path(example_run, "target_counts.csv"),
  run = example_run
)
practice_scores <- evaluate_forecast(example_run, practice_counts)
read.csv(file.path(practice_scores, "summary.csv"))
```

The example starts with three synthetic response exports: between (2 groups, 1–5), within (3 items, 1–7) and mixed (2 groups × 2 items, 0–10). The R code converts those exports to counts, runs the eight forecast sources using synthetic model responses, and fits the calibration on the three earlier projects. Only the three earlier projects are used to fit the calibration. In the output, `historical_projects` is 3.

To inspect the three historical exports and their counts, run `list.files(file.path(dirname(example_run), "example_responses"), full.names = TRUE)`. The files named `*_responses.csv` are the raw examples and the files named `*_counts.csv` are the corresponding counts. Open `edit_my_study.R` in the same practice folder to see the three column mappings in one script.

Open the PNG at the path in `example_results$figure`. The evaluation uses six synthetic responses per target. To repeat the exercise, start again from `run_practice()` to create a new output folder. Open `edit_my_study.R` one folder above the printed `run/` folder to start from the example. Replace the target materials, scale and contrasts, then replace the historical study definitions and their response paths. Use new counts filenames so R builds counts from your exports. Set your provider and preview with `execute <- FALSE` before running for real. The example figures and synthetic inputs are for practice only.

| Planned comparison | Forecast (points) | Marginal SD | Standardized effect |
| --- | ---: | ---: | ---: |
| Degree − no degree | 11.58 | 18.38 | 0.63 |
| Degree with explanation − no degree | 13.20 | 18.35 | 0.72 |
| Average of the two degree conditions − no degree | 12.39 | 18.36 | 0.67 |

![Synthetic forecast distributions and planned contrasts](assets/practice-with.png)

For a full synthetic 2 × 3 × 4 mixed design with a composite outcome, run `source("practice_factorial.R")`. It runs both calibration modes and evaluates the saved forecasts against a separate synthetic survey. Read [the factorial walkthrough](R_factorial_walkthrough.md) to adapt it.

[All four guides](../README.md)
