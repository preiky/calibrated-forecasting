# Calibrated forecast with human data for proprietary models

This guide forecasts ratings for a planned study using calibration fitted on separate earlier projects.

| Role | Where you define it | Which design governs this step? |
| --- | --- | --- |
| **Earlier projects used for calibration** | `work/history_setup.R` creates `history`. Each entry points to a saved run or a definition such as `earlier_within`. | Use each earlier project's actual groups, stimuli, presentation orders, questionnaire, scoring and scale to prepare its matching model forecasts and import its observed responses. |
| **Planned study being forecast** | `work/my_study.R` defines `study` and loads `history`. | Use the planned design, materials, outcome and contrasts to define the new forecasts. Use responses from the planned study later to evaluate its saved forecast. |

The designs can differ. In the exercise, three earlier projects supply nine historical targets across a two-group between-participant design, a three-stimulus within-participant design and a 2 × 2 mixed design. The **2 × 3 × 4 mixed design belongs to the planned study**. It defines 24 new forecast targets.

**In this guide**

- [Set up R](#1-set-up-r-and-the-models)
- [Import earlier data](#2-earlier-projects-for-calibration)
- [Define the planned study](#3-define-the-planned-study-to-forecast)
- [Counterbalancing, images and custom presentations](#counterbalancing-images-and-custom-presentations)
- [Composite scores and missing items](#composite-scores-reverse-scoring-and-missing-items)
- [Planned contrasts](#planned-contrasts-across-multiple-targets)
- [Preview and run](#4-preview-and-run-the-forecast)
- [Read results and evaluate](#5-read-and-evaluate-the-results)
- [Run the synthetic exercise and see example output](#run-the-synthetic-exercise)

## 1. Set up R and the models

Download the [ZIP from GitHub](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip) and extract it. You can also open the [repository](https://github.com/preiky/calibrated-forecasting) and choose **Code → Download ZIP**. Access to the private repository is required to download the ZIP. Install [R](https://cran.r-project.org/) and [RStudio Desktop](https://posit.co/download/rstudio-desktop/) if needed, then open **Calibrated forecasting.Rproj** in the extracted folder.

For a first run with synthetic inputs, go straight to [the complete practice run](#run-the-synthetic-exercise). It starts from this download and needs only the R package `jsonlite`.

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

This prospective R workflow uses the final settings for calibration with access to human data in the manuscript (Methods and Supplementary Information §3.3 and Table 10). Each model family is calibrated separately. Figure 2 also reports a project-excluded benchmark with fold-specific settings.

## 2. Earlier projects for calibration

Start with one file per earlier project or part. For each file, identify the participant, condition or group, stimulus, and scored response or raw question columns. Compare those columns with the targets in the saved forecast or in your definition of that earlier study. Load the helpers and create your local working folder:

```r
source("src/R/automate.R")
dir.create("work", showWarnings = FALSE)
```

Calibration uses the **errors of eight matching model forecasts on earlier projects**. Each earlier project supplies both its human response distributions and the model predictions for the same outcomes.

| What you have for an earlier project | What to do |
| --- | --- |
| Survey export or rating counts and a matching saved model run | Link them below. The saved run supplies the scale, targets, contrasts and model predictions. |
| Survey export and original materials, with forecasts still to collect | Define the earlier study once so that the models can forecast what participants saw and rated. Use [route B](#b-define-an-earlier-study-and-collect-its-model-forecasts). |
| Survey export alone, with neither matching forecasts nor the materials to generate them | Follow the without-human-data guide for the new forecast. |

#### Connect a dataset and a matching saved run

Use the folder that contains the earlier run's `target/inputs/`. For a CSV or TSV with one scored row per response, specify the target and score columns.

```r
history <- list(
  earlier_between = history_from_responses(
    run = "work/earlier_between_run",
    data = "work/earlier_between_responses.csv",
    file = "work/earlier_between_counts.csv",
    targets = "Group", rating = "Score", prefix = "hb"
  )
)
review_history(history)
```

Here `control` and `message` map to `hb_control` and `hb_message`. Omit the prefix if the codes already match. For a mixed-design file with two ID columns, use `targets = c("Group", "Item")` in that order. For a table with `condition,rating,count`, use `format = "counts"` and omit the column mapping. The saved inputs include the six direct forecasts plus the two reconstructions or the predicted moments used to compute them. Published means, SDs, an effect size or one final calibrated forecast alone do not supply the eight source-specific errors.

Run the import once. In `work/history_setup.R`, use `history_project(run = "work/earlier_between_run", counts = "work/earlier_between_counts.csv")` as the list entry in later sessions. Use one entry per independent project. Define the study you want to forecast separately in step 3.

Earlier projects can differ in design and measurement. When matching model forecasts are saved, use the earlier design to map the response columns to the saved targets. Re-enter study materials and presentation orders only if you need to collect the earlier model forecasts. Use one entry in `history` per separate project, with a separate counts file for each. A project with more items or respondents does not receive more total weight in fitting simply because it is larger. Within each project, the fitting retains the relative weights of its targets and contrasts. The guide's template uses equal target weights by default.

| Example earlier project | Forecast targets | Rating scale | How to prepare responses |
| --- | --- | --- | --- |
| `earlier_between` | 2 groups | 1–5 | Use the group and rating columns. |
| `earlier_within` | 3 items, pooled over assigned orders | 1–7 | Name the rating column for each item; keep one response per participant and item. |
| `earlier_mixed` | 2 groups × 2 items, pooled over order within each group | 0–10 | Join the group and item codes; keep one response per participant and item. |

The numbers above are examples. Map as many stimulus IDs as the earlier study used. In a mixed design the targets are the administered group and stimulus pairs. Questionnaire items that form a composite map to one score per participant and target. See the [import examples below](#match-the-export-to-the-earlier-study) for uneven layouts and all supported formats.

#### Preserve recorded SDs when reusing published results

R computes the observed SD from the rating frequencies by default. If an earlier project recorded SDs using its own convention, pass those values in original rating units as `observed_sd`, named by saved target ID. The benchmark uses the recorded SD for each earlier target. For example:

```r
earlier_project <- history_project(
  run = "work/earlier_between_run",
  counts = "work/earlier_between_counts.csv",
  observed_sd = c(hb_control = 0.96, hb_message = 1.08)
)
```

Replace these illustrative numbers with SDs calculated on the same cases and scores as the counts. Add this entry to `history`. You can also pass `observed_sd` to `history_from_responses()`. For a combined project, attach the named SDs for all applicable parts to the combined entry, for example `combined_history$observed_sd <- c(part1_control = 0.96, part2_control = 1.08)`. Retain this setting in the study script when resuming. Counts are still needed to calculate distribution errors, even when means and SDs are available.


### Match the export to the earlier study

Use UTF-8 CSV or TSV with a header. Comma, semicolon and tab separators are accepted. Semicolon-separated exports can use a decimal comma. Use a separate file for each project or part. Match that study's forecast target IDs and rating scale.

| Layout | R import |
| --- | --- |
| Long, already scored | `response_counts()`, selecting one or more target columns and the rating column. |
| Wide, already scored | `wide_responses()` maps rating columns to item IDs, then `response_counts()` tabulates them. |
| Aggregated counts | `import_count_table()` validates `condition,rating,count` in that order. |
| Raw composite items, wide | `composite_counts()` with `columns = c(item_id = "CSV_column", ...)`. |
| Raw composite items, long | `composite_counts()` with `item = "item_id", rating = "raw_rating"`. |

Use `study = earlier_study` when the study definitions exist and model forecasts still need collecting. Use `run = "work/earlier_run"` when importing against a saved forecast. For between-participant data, use the group or condition column as the target ID. For within-participant data, use the stimulus column. For mixed data, use `targets = c("group", "stimulus")` to form IDs like `control_park`. Set `prefix` only if it is part of the forecast IDs.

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
  run = "work/mixed", targets = c("group", "stimulus"), rating = "score")

# Already scored, wide format with one column per stimulus
wide <- wide_responses("work/earlier.csv", items = c(park = "Q1", bus = "Q2"), group = "Group")
response_counts(wide, "work/earlier_counts.csv", study = earlier_study,
  targets = c("group", "item"), rating = "rating")

# Already tabulated, with full target IDs
import_count_table("work/totals.tsv", "work/validated_counts.csv", run = "work/earlier")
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

For an earlier project with raw questionnaire items, set the scoring rule on that project's own definition. This example uses three 1–5 questions with reverse-scored worry and requires two answers.

```r
earlier_study$composite <- composite_score(
  c(trust = "How much do you trust it?",
    worry = "How worried are you about it?",
    clarity = "How clear is the information?"),
  1:5, reverse = "worry", minimum = 2
)
earlier_study$ratings <- composite_ratings(earlier_study$composite)
```

Use the questions and scoring rule from that earlier project. A sum requires complete responses. Pass `study = earlier_study` when its forecasts still need to be collected, or use the corresponding `run` to load an already saved scoring rule. For externally computed scores, use a scored rating column and match the earlier forecast's outcome and score scale.

For wide raw data, use one row per participant and forecast target and one column per item. For long raw data, use one row per participant, target and questionnaire item. Use blanks for missing item responses. For an export with separate question columns for every stimulus, reshape it so each participant–stimulus pair has its own row. Use this R import.

```r
counts <- composite_counts("work/earlier_survey.csv", "work/composite_counts.csv",
  run = "work/earlier_forecast", participant = "participant_id",
  targets = c("group", "stimulus"),
  columns = c(trust = "Q1", worry = "Q2", clarity = "Q3"))
attr(counts, "excluded")
```

For a long file replace `columns` with `item = "item_id", rating = "raw_rating"`. The missing-item rule is applied separately to each participant–target pair.

For example, a participant can contribute three questionnaire rows (`trust`, `worry`, `clarity`) for each of four stimuli. The 12 rows become four composite scores. With another earlier project that uses two questions per stimulus, define its own two-item composite and map only those questions. For a composite measured once per participant, use only the corresponding condition as the target.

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
| Ratings outside the allowed scale | Match the earlier forecast scale and the earlier scoring rule. For multiple questionnaire questions, map the original item answers to the earlier composite definition. |
| The counts file already exists | Keep the existing file when resuming with the same inputs. To test a new mapping, write to a new file and update `history_setup.R`. |


For each project, choose the route below that matches what you have. You can mix routes in a single forecast.

### A. Reuse saved model forecasts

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

In `work/history_setup.R`, register that project with `history_project(run = "work/earlier_between_run", counts = "work/earlier_between_counts.csv")`. This makes no model requests for the saved project. Check that the saved inputs came from the intended model family, model versions and settings; the counts check cannot verify those choices. Use the same response reshaping examples below for saved within and mixed runs; pass `run = "..."` in place of `study = ...`.

### B. Define an earlier study and collect its model forecasts

Create `work/history_setup.R` and put the earlier study definitions in it. Use the original materials, design IDs, scale and contrasts of each earlier project. In the Console, run `source("src/R/automate.R")` and `source("work/history_setup.R")`. Run each import command once with the corresponding survey export. Add the final `history` list to the script after the counts files exist. Keeping the imports separate lets you source the script again without trying to recreate the counts. Use names such as `earlier_between`, `earlier_within` and `earlier_mixed` for these definitions. In step 3, `study` will refer to the planned study. R uses the local survey files and counts for calibration. Model requests contain the earlier study materials and questions. Recreate the earlier prompts from the study materials without using the observed ratings to change the prompts or choose model settings.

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

**Earlier within-participant study.** The export has one row per participant, with scores in columns `Q1`, `Q2`, and `Q3` for the same three items regardless of presentation order. If your export uses columns for *positions* rather than item identities, use `position_responses()` to pair each score with the item actually shown. See [ratings stored by position](#ratings-stored-by-position). This example uses three cyclic orders with equal assignment; pass your actual `orders` and `weights` if they differ.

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

### Register the earlier projects

After generating the counts files, add this list to the end of `work/history_setup.R`. Each list name is a project ID. Load this file with `source("work/history_setup.R")` in the planned study script in place of `history <- NULL`. The condition IDs in the historical projects must be distinct from those in the new study. This example reuses the between forecasts and generates the other two sets from their study definitions:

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

Check the list with `review_history(history)`. If the between forecasts also need generating, replace its `run = ...` with `study = earlier_between`. The preview validates all count files before sending requests. In this setup, reusing the saved between run adds zero requests. The within project adds nine presentations and the mixed project adds eight. With the 2 × 3 × 4 planned design and 20 participant draws per presentation, the preview would report (96 + 9 + 8) × (6 + 20) = 2,938 requests.

If you have no suitable earlier projects, use the [guide without human data](Calibrated_forecast_ProprietaryModel_without_human_data.md).

## 3. Define the planned study to forecast

In the RStudio **Console**, run:

```r
source("src/R/automate.R")
open_study_file("openai", "with")
```

If `work/my_study.R` already exists, R opens that file with its current settings. Check that `provider <- "openai"` and `calibration <- "with"` match this guide. Use a new `output` folder for a different study, calibration mode or model configuration. Run from the repository root so the relative paths resolve.

In the file that opens, fill in the population, question, allowed ratings and scale labels. Enter the materials participants will see and use the exact rating question. The file already loads the R functions you need. Paste **one** of the design blocks below after `study <- list(...)` and before the history and run settings at the bottom. Replace `history <- NULL` with `source("work/history_setup.R")` to load the earlier projects prepared in step 2. Each block replaces the default conditions and sets the comparisons.

### Between-participant design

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

Use the same rule to score raw survey items during [evaluation](#5-read-and-evaluate-the-results).

### Worked example: a 2 × 3 × 4 mixed design

The planned study in this exercise asks adults aged 18 to 85 living in Sweden to rate municipal proposals. This design determines the new forecast targets. The projects from step 2 supply the calibration.

| Factor | Levels | Assignment |
| --- | --- | --- |
| Message frame | Plain, benefits-focused | Between participants |
| Source | Council, independent experts, residents' association | Between participants |
| Proposal | Park, bus routes, cycle paths, street trees | Within participants |

Each participant would join one of six frame-by-source groups and rate all four proposals. The [example script](../practice_factorial.R) uses four cyclic orders within each group, with equal assignment shares. This gives **24 forecast targets and 96 presentations**. For example, the four orders contribute to a single distribution for `plain_council_parks`.

The park card appears between text blocks using `[[IMAGE]]`. Its `prior_text` describes the card when the park was shown before the current proposal. The outcome averages support, reverse-scored worry and acceptability. Each question uses a 1–5 scale and the score requires at least two answers. Responses 4, 2 and 3 give `(4 + (6 - 2) + 3) / 3 = 3.67`.

The script compares the two frames by averaging the 12 benefits-focused cells and subtracting the average of the 12 plain cells, compares the frames for the council only, and compares the framing difference for experts with the framing difference for the council. To adapt the example, add the two lines below to `work/my_study.R` immediately after the initial study definition. Open `practice_factorial.R` to see the definitions inside `factorial_practice_study()`, or copy that function into your study file. Change the group instructions, stimuli, scoring and contrasts together so the IDs agree.

```r
source("practice_factorial.R")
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

The preview checks your inputs and shows the request count. The three image conditions above use 78 requests (9 decision and 69 generative) with the default 20 participant repetitions. Each presentation uses the full set of forecast instructions; the R script handles the individual requests. If you specify several orders, the script runs each presentation and pools the source distributions using the assignment shares before calibration. The preview includes requests for earlier projects only if you ask the script to generate their forecasts.

Before executing, inspect the targets, presentation weights and prompt text. R prints the image position or attachment path.

```r
head(forecast_presentations(study, history))
preview_forecast_request(study, names(study$conditions)[1], instruction = 1,
                         provider = provider)
```

Use a presentation name from the table to inspect a different order. Inspect instruction numbers 1 through 7 to review all seven model messages. The [presentation examples](#counterbalancing-images-and-custom-presentations) cover custom and simultaneous displays.

When the plan is correct, set `execute <- TRUE`, save the file, and run the same `source()` command again. The API bills requests to your project. Review the planned count and the current API pricing before running. The script sends one request at a time. It saves the prompts, raw model responses and request log in the run folder. If the run stops after a connection failure, rerun with the same settings and output folder to continue from the saved responses. If a saved response is unusable, inspect the file named in the error. If you decide to retry that request, pass its path and the run folder to `archive_forecast_response()` to preserve it for review, then rerun with the same settings. A timed-out request can still have reached the provider. Keep the saved forecast and its inputs before examining target outcomes.

If R was forcibly stopped, check that the original process has ended before removing a leftover `.running` lock. Keep the study script, images and historical files at their original paths when resuming.

The method gives more weight to sources with lower historical distribution and contrast errors. It fits the weights and corrections on the earlier projects, then applies the fitted weights and half of each estimated correction to the new forecasts. The output includes `weights.csv` and `corrections.csv`, which also reports the numbers of historical projects and contrast-connected groups.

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

You can also convert a survey export directly. Use `response_counts()` for scores in long format or `composite_counts()` for raw questionnaire items. For example, if each row contains a participant, a forecast target and three question columns, the following code applies the saved scoring rule.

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

### Run the synthetic exercise

Run this in the R Console from the downloaded project.

```r
if (!requireNamespace("jsonlite", quietly = TRUE)) {
  install.packages("jsonlite", repos = "https://cloud.r-project.org")
}
source("practice_factorial.R")
runs <- factorial_practice(calibration = "with", provider = "openai")
run <- runs[["with"]]

results <- forecast_results(run, show_plot = FALSE)
head(results$conditions)
results$contrasts
results$figure
read.csv(file.path(run, "scores", "summary.csv"))
```

Expect 920 simulated requests. This includes 768 for the new study and 152 for 19 presentations across three earlier projects. The script generates and imports a between-participant file (2 groups, 1–5), a wide within-participant file (3 stimuli, 1–7) and a long mixed file (2 groups × 2 stimuli, 0–10). Inspect the raw files and corresponding counts in `file.path(dirname(run), "earlier_responses")`. The historical counts printed before the run cover nine targets across the three projects.

The script saves the forecast before generating the synthetic evaluation responses. For each of the 24 targets, the composite rule retains five participant scores and excludes one. Open the PNG at `results$figure` to see the distributions, means, SDs and contrasts. All generated files stay in a new folder inside `work/`.

#### Figure and example output

`conditions.csv` has 24 rows. Here are the two park forecasts for the council. These means and SDs are in composite-score units.

| Target | Mean | SD |
| --- | ---: | ---: |
| `plain_council_parks` | 2.71 | 0.76 |
| `benefits_council_parks` | 3.15 | 0.76 |

`probabilities.csv` has one row per target and possible composite score. For example, `plain_council_parks` has probability **0.0206** at score 1. Each panel shows the full distribution for a target.

| Planned contrast | Difference in points | Marginal SD | Standardized effect |
| --- | ---: | ---: | ---: |
| `benefits_minus_plain` | 0.41 | 0.79 | 0.51 |
| `benefits_minus_plain_council` | 0.41 | 0.79 | 0.51 |
| `framing_by_source_experts_vs_council` | 0.00 | 0.79 | 0.00 |

The standardized effect divides the mean difference by the marginal SD across the targets in that contrast.

![The synthetic forecast figure with 24 score distributions, means, SDs and planned contrasts](assets/factorial-with.png)

The historical counts above include eight usable ratings for `hb_control`, eight for `hw_parks` and three for `hm_info_parks`. In `weights.csv`, the maximum-entropy source has weight **0.156** and the decision participant source **0.146**. The row in `corrections.csv` reports three earlier projects, mean bias **−0.009**, SD ratio **1.060** and contrast gain **1.779**.

In `scores/summary.csv` the calibrated forecast has a distribution error of **11.21%** and a mean absolute contrast error of **5.46%** of the score range. Read `distribution_scores.csv` and `contrast_scores.csv` for the individual forecast and observed values. These results use synthetic responses.

#### Optional three-condition example

For a shorter example, run `source("src/R/practice.R")` and `short_run <- run_practice("with", provider = "openai")`, then inspect `forecast_results(short_run, show_plot = FALSE)`. This example uses the hiring materials from the between-participant section.

| Planned comparison | Forecast (points) | Marginal SD | Standardized effect |
| --- | ---: | ---: | ---: |
| Degree − no degree | 11.58 | 18.38 | 0.63 |
| Degree with explanation − no degree | 13.20 | 18.35 | 0.72 |
| Average of the two degree conditions − no degree | 12.39 | 18.36 | 0.67 |

![Synthetic forecast distributions and planned contrasts](assets/practice-with.png)

[All four guides](../README.md)
