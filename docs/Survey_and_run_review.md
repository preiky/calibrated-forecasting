# Design, survey files and forecast review in R

Run the commands from the repository folder after `source("src/R/automate.R")`. Keep your study script and inputs under `work/`. See the [four main guides](../README.md) for the setup of each model family.

## Study designs and presentations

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

Use `compare_to_reference()` to create comparisons against one reference, `compare_mean_sets()` for a difference between averages and `planned_contrast()` for coefficients such as a difference of differences. A contrast's coefficients must sum to zero. Specify the relative importance of a contrast with `weight`. For distributions alone, use `study$contrasts <- data.frame(contrast = character(), condition = character(), coefficient = numeric(), weight = numeric())`. Leaving `study$contrasts` unset allows the default comparison for a two-target study.

## Import survey files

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

### Ratings stored by position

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

### Composite scores

Define the mean or sum, reverse scoring and minimum number of answers with `composite_score()`, and set `study$ratings <- composite_ratings(study$composite)`. A sum uses complete responses. The same definition is used when importing raw responses against that study or its saved run. Different historical studies may use different questionnaire items and scoring. Use a separate forecast for each outcome. For externally scored measures, use a rating column and make sure the prompt and rating support represent the same score.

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

### Check your mapping before fitting

Compare `names(earlier_study$conditions)` with the target IDs in your counts file. For a saved run, inspect `forecast_results("work/earlier_run", show_plot = FALSE)$conditions$condition`. Inspect the number of usable ratings per target and double-check the usable counts against your survey.

```r
review_history(list(earlier_project = history_project(study = earlier_study, counts = counts)))
```

For a saved run, replace `study = earlier_study` with `run = "work/earlier_run"`. Every forecast target needs at least one usable rating. For duplicate records in already scored exports, check the participant and target key before counting. Keep the counts filename when resuming a run with the same inputs. When the survey or mapping changes, write a new counts file and use it in the next forecast.

## Assemble historical projects

Use one named entry for each independent project. A project can define an earlier study whose model responses still need collecting, reuse a saved run, or combine saved parts of the same project. Reused model forecasts must match the models used for the new study.

```r
history <- list(
  project_a = history_project(study = earlier_study, counts = "work/a_counts.csv"),
  project_b = history_project(run = "work/earlier_b", counts = "work/b_counts.csv"),
  project_c = combine_history_runs(
    runs = c("work/c_part1", "work/c_part2"),
    counts = c("work/c_part1_counts.csv", "work/c_part2_counts.csv"),
    output = "work/combined_project_c", weights = c(1, 2))
)
review_history(history)
```

Here `earlier_study$project_id` is `"project_a"`. Use different target IDs for the new study and historical records. Within a combined project, give each part distinct target and contrast IDs. Parts can have different scales. Their weights change their relative influence within the project. Use a new combined directory the first time, then reuse it by calling `history_project(run = "work/combined_project_c", counts = "work/combined_project_c/target_counts.csv")` if needed. The new study's human responses are used only in evaluation.

## Review, run and recover

```r
# Validate the setup and count requests before calling models.
run_study(study, provider, calibration, output, participant_repeats, history, execute = FALSE)
head(forecast_presentations(study, history))
# Replace with a target ID from that table and choose a presentation if needed.
preview_forecast_request(study, names(study$conditions)[1], instruction = 1, provider = provider)
```

The preview prints the chosen prompt with the image position or attachment path. Use instruction numbers 1 through 7 to inspect the seven messages and use the presentation name from the table to check different orders. To inspect a newly defined historical study, pass it as the first argument. The actual run uses all seven instruction types. The number of requests is the number of new presentations multiplied by (6 + the number of participant draws per presentation).

Set `execute = TRUE` and rerun the saved study script to begin. If a request fails, rerun the **same script with the same inputs and output directory**. The engine reuses saved responses. If a saved response is unusable, copy its exact filename from the error and archive it before retrying:

```r
archive_forecast_response("work/my_forecast/target/responses/control/01_D.A.json",
                          run = "work/my_forecast")
```

If R was forcibly stopped, check that the original process has ended before removing a leftover `.running` lock. Keep the study script, images and historical files at their original paths when resuming. A timed-out attempt may have reached the provider.

## Open saved results and evaluate

```r
results <- forecast_results("work/my_forecast", show_plot = FALSE)
results$figure
results$conditions
results$contrasts
# Depending on the method, inspect results$selection or results$weights and results$corrections.
```

The results folder contains the PNG figure and all CSV output tables. Open the PNG from the file manager if desired. Once the survey is collected, convert it with one of the imports above using the completed `run` as the reference. Then compare those observed counts with the saved forecast:

```r
scores <- evaluate_forecast("work/my_forecast", counts = "work/new_study_counts.csv",
                            output = "work/my_forecast/evaluation")
read.csv(file.path(scores, "summary.csv"))
```

Use a new evaluation output folder for each evaluation. The output compares predicted and observed distributions and contrasts, including Wasserstein distance and contrast mean absolute error as percentages of the rating span.
