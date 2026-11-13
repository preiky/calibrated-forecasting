# Calibrated forecast with human data for proprietary models

Use this guide to forecast the distribution of ratings in a planned study when you have relevant human responses and corresponding model forecasts from separate earlier projects. Fill in one R file with your study details. The script submits the required model requests, calibrates the responses and saves the forecast and a figure.

## 1. Set up R and the models

Download the [ZIP from GitHub](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip) and extract it. You can also open the [repository](https://github.com/preiky/calibrated-forecasting) and choose **Code → Download ZIP**. Install [R](https://cran.r-project.org/) and [RStudio Desktop](https://posit.co/download/rstudio-desktop/) if needed, then open **Calibrated forecasting.Rproj** in the extracted folder.

1. Sign in to the [OpenAI API platform](https://platform.openai.com/). Select or create a project with access to GPT-6 Luna and the Decisions and Responses endpoints. Set up billing for API usage. [API quickstart](https://developers.openai.com/api/docs/quickstart) · [API pricing](https://developers.openai.com/api/docs/pricing)
2. In the project's [API keys page](https://platform.openai.com/api-keys), create a project key and copy it. The key authenticates R's requests to your project. Keep it out of the study file and any files you share. [Project API keys](https://developers.openai.com/api/docs/guides/api-keys)
3. In the RStudio **Console**, install the packages once. Run the second block at the start of each R session and paste the key into the password dialog. This sets the key for the current session.

```r
install.packages(c("curl", "jsonlite", "rstudioapi"), repos = "https://cloud.r-project.org")
```

```r
local({
  value <- rstudioapi::askForPassword("OpenAI API key")
  if (is.null(value) || !nzchar(value)) stop("Enter a project API key.")
  Sys.setenv(OPENAI_API_KEY = value)
})
```

The script calls GPT-6 Luna through the Decisions API for choice probabilities and through the Responses API for generated outputs. With this route, OpenAI receives the study materials and any images specified in the study file. Historical and target human ratings are not sent to the provider. [Decisions API](https://developers.openai.com/api/docs/guides/decisions) · [Responses API](https://developers.openai.com/api/reference/resources/responses/methods/create)

## 2. Fill in the study file

In the RStudio **Console**, make a local copy of the study form and open it:

```r
dir.create("work", showWarnings = FALSE)
file.copy("study.R", "work/my_study.R")
file.edit("work/my_study.R")
```

Set `provider <- "openai"` and `calibration <- "with"`. Fill in the target population, the question, every allowed numeric rating and the scale labels. For example, `1:5` gives the integers 1 through 5. Enter the text for each condition. Add or rename conditions as needed. For an image, replace `image = NULL` with a path such as `image = "work/treatment.png"`. Use PNG or JPEG. The script includes that condition's image in every model request.

### Choose the design for your study

A **target** is one response distribution: the rating of a particular item in a particular group, averaged over the presentations assigned to that group. A **contrast** specifies which target means to compare. First write down what each participant will see, what they will rate, and which comparison you plan to report. The examples below use a planned study of Swedish residents aged 18–85. Replace the example text with your actual materials.

Use **one** of the following examples. In `work/my_study.R`, fill in the main `study <- list(...)` first. Paste the chosen block **after** that list and **before** the history and `run_study()` lines. The block replaces the default conditions. The template loads the helper functions at the top. If you are reusing an older copy of the template, move `source("src/R/automate.R")` to the top first.

For these examples, set `population = "Residents of Sweden aged 18 to 85"`, `question = "How fair is the manager's decision in this vignette?"`, `ratings = 1:5`, and `anchors = "1 = very unfair; 5 = very fair"` in the main list. For your study, use the exact wording and the allowed ratings.

#### Between participants: each participant sees only one version

The group names below become the IDs in the results. Include only the materials shown to that group. If you have two targets and omit `study$contrasts`, R compares the second with the first; naming the contrast explicitly makes its direction easier to check.

```r
study$conditions <- list(
  control = list(text = "The manager interviews only applicants with degrees."),
  treatment = list(text = "The manager interviews applicants based on work samples.")
)
# Positive values mean a higher fairness rating in the treatment group.
study$contrasts <- planned_contrast(
  "treatment_minus_control", c(control = -1, treatment = 1)
)
```

If each participant sees only one item from a larger pool, make one target per version and item you want to forecast. For matched items shown in both groups, the following block replaces the preceding example. It creates four targets: `control_degree`, `control_sample`, `treatment_degree` and `treatment_sample`. No earlier items appear in the prompts.

```r
items <- list(
  degree = list(text = "The manager selects the applicant with a degree."),
  sample = list(text = "The manager selects the applicant with the stronger work sample.")
)
study$conditions <- cross_conditions(
  c(control = "Read and rate the single vignette below.",
    treatment = "Consider fairness when rating the single vignette below."),
  items
)
# Average the two group differences; add a named item above for each new vignette.
study$contrasts <- average_item_contrast(
  "treatment_minus_control", names(items), positive = "treatment", negative = "control"
)
```

With equal item weights the comparison averages two differences with weight 0.5 each. Use `item_weights` to represent a different prespecified mix of items.

#### Within participants: each participant sees and rates several items

Add one named list entry per item. Use the same IDs in the contrasts and, if you specify orders by hand, in those orders. For instance, a participant will see one hiring vignette, rate it, then see and rate the next. The order helper includes what has already been shown when predicting each current rating. It leaves out later items and any earlier ratings.

```r
items <- list(
  degree = list(text = "The manager selects the applicant with a degree."),
  sample = list(text = "The manager selects the applicant with the stronger work sample."),
  experience = list(text = "The manager selects the more experienced applicant.")
)

# Match the order groups you plan to assign. By default each is equally likely.
counterbalance_items(names(items))
study$conditions <- ordered_conditions(items)

# Add comparisons with rbind() if your analysis has more than one.
study$contrasts <- planned_contrast(
  "sample_minus_degree", c(degree = -1, sample = 1)
)
```

The schedule below is the default. Each item appears once at each position. Cyclic rotation does not balance every possible pair of consecutive items; choose the sequences to match your design.

| Order | Position 1 | Position 2 | Position 3 | Assignment share |
| --- | --- | --- | --- | ---: |
| order1 | degree | sample | experience | 1/3 |
| order2 | sample | experience | degree | 1/3 |
| order3 | experience | degree | sample | 1/3 |

For a different scheme, pass the actual orders and planned assignment shares to both helpers. This example uses two items, one in each order, with a 2:1 assignment ratio. Use equal weights if that is what your design uses.

```r
two_items <- items[c("degree", "sample")]
orders <- list(
  degree_first = c("degree", "sample"),
  sample_first = c("sample", "degree")
)
shares <- c(degree_first = 2, sample_first = 1)

counterbalance_items(names(two_items), orders, shares)  # Check the schedule.
study$conditions <- ordered_conditions(two_items, orders, shares)
```

For fixed order, pass one sequence in `orders`. If you randomize among all permutations, pass the orders and their probabilities. With many items the number of permutations and requests can grow quickly. If you use a subset to approximate a larger randomization scheme, choose it before seeing outcomes and record that approximation. When participants see all items together before rating, define each target with the full display and a question identifying the focal item. The sequential helper assumes that items are revealed and rated one at a time.

To attach an image, add `image = "work/your_item.png"` to that item's list. In the sequential helper, also add `prior_text = "Description of the full item as previously shown"` so later items have the appropriate earlier context. The helper attaches the current image; earlier images are represented by their text descriptions. If the task requires an exact display with multiple images visible together, supply one composite PNG or JPEG for each relevant presentation.

#### Mixed designs: groups differ between participants; items vary within participants

Suppose participants will be randomized to receive or not receive a fairness reminder. In both groups they will see and rate the same two items. Give each group its own prefix so each combination has a unique ID. This block defines its own two items and can be pasted on its own.

```r
items <- list(
  degree = list(text = "The manager selects the applicant with a degree."),
  sample = list(text = "The manager selects the applicant with the stronger work sample.")
)

# Each group gets both orders with equal probability.
study$conditions <- c(
  ordered_conditions(items, prefix = "control",
                     introduction = "Read each vignette and rate the decision."),
  ordered_conditions(items, prefix = "reminder",
                     introduction = "Consider fairness when rating each decision.")
)
study$contrasts <- rbind(
  # Compare the groups, averaging the two item-specific differences equally.
  average_item_contrast("reminder_minus_control", names(items),
                        positive = "reminder", negative = "control"),
  # Is the sample-minus-degree difference larger with the reminder?
  planned_contrast("reminder_by_item",
    c(control_degree = 1, control_sample = -1,
      reminder_degree = -1, reminder_sample = 1))
)
print(study$contrasts, row.names = FALSE)  # Check the signs before running.
```

The interaction above is `(reminder_sample - reminder_degree) - (control_sample - control_degree)`. For example, if the sample is forecast to score 0.7 points higher than the degree item with the reminder and 0.4 points higher without it, the `forecast` column will show +0.3 for this interaction. Use `item_weights` in `average_item_contrast()` if the items should contribute unequally to the average. These weights define the comparison. The separate `weight` argument sets the contrast's relative role in calibration when you include multiple contrasts. Add extra items by adding entries to `items`; decide separately whether to add or change any planned contrasts. If a target has other presentation variants, such as randomized layouts, you can supply them directly. Define that target with `list(presentations = list(layout_a = list(text = "Materials for layout A", weight = 0.5), layout_b = list(text = "Materials for layout B", weight = 0.5)))`. Each entry can also have its own `image` path. All variants must represent the same response on the same scale.

Each item can override the common question with `question = "Your exact wording"`. The study file uses one ordered scale and one set of scale labels per run. Run outcomes with different scales or labels separately. The forecast estimates marginal distributions and their mean differences. Even in a within-participant or mixed design, it does not estimate the correlation of a person's ratings, the SD of paired differences, or a paired effect such as Cohen's dz. An average of item mean differences is available as a contrast; the distribution of each participant's average score requires its own target and a forecast of that score.

### Supply forecasts and responses from earlier projects

Fit the calibration on relevant **separate projects**. Keep the entire project you plan to forecast out of the historical inputs. Use the same eight forecast sources for the earlier projects and the new project. Earlier projects may use different rating scales. The script normalizes each scale to its own span for fitting.

Give the new study a unique `project_id`. In the study file, replace `history <- NULL` with a named list. Use one entry per earlier project, even if it includes several experiments. If you already generated the eight forecasts, point to the saved inputs and the corresponding observed counts:

```r
history <- list(
  earlier_project_a = list(
    directory = "work/project_a/target/inputs",
    counts = "work/project_a_counts.csv"
  ),
  earlier_project_b = list(
    directory = "work/project_b/target/inputs",
    counts = "work/project_b_counts.csv"
  )
)
```

If you need to generate forecasts for an earlier project, define `historical_study` in the same format as `study`, with the project ID used in the list and its own materials, population, rating scale and contrasts. Replace that entry's `directory` argument with `study = historical_study`. The script then runs the seven forecast types for those conditions. Use distinct condition IDs for the new project and its history.

For each earlier project, prepare a counts file with one row per condition and rating. Use your historical condition IDs and scale in the template command below, then fill in the observed counts.

```r
source("src/R/templates.R")
make_counts_template("work/project_a_counts.csv",
                     c("earlier_a_control", "earlier_a_treatment"), 1:5)
```

For a historical within or mixed design, use a separate count table for each project's target IDs. If your saved forecasts pool orders, the historical counts must also be pooled across orders for each item and group. Compare forecasts and observations for the same exposure scheme and scoring rule. Keep the new study's outcomes out of history.

Each historical project receives equal total weight. The condition and contrast weights within each project keep their original proportions. The manuscript's Figure 2 used nine other projects in each evaluation fold. For a new forecast, use the separate projects relevant to your study.

If you have no relevant earlier projects, use the [guide without human data](Calibrated_forecast_ProprietaryModel_without_human_data.md).

## 3. Run the forecast

Leave `execute <- FALSE` in the study file, save it and run this in the Console:

```r
source("work/my_study.R")
```

This validates the study and prints the number of planned requests. Each presentation of a target uses both a decision and a generative forecast for three framings: answer as a participant, predict a random participant and predict the target population. A separate generative request forecasts the mean and standard deviation (SD). The generative participant forecast pools individual ratings from independent requests. With `participant_repeats <- 20L`, the total is 26 requests per presentation. For the mixed example above, there are four targets and eight presentations (two orders per target). The preview for the target alone is:

```text
Planned model requests: 208 across 4 targets and 8 presentations. 24 decision and 184 generative.
```

If you also generate new forecasts for any earlier project, its presentations are added to this count. Saved historical inputs require no model requests. For a target with multiple orders, R first mixes each of its six direct probability distributions using the assignment shares. It reconstructs the two moment-based distributions separately for each order before mixing them. The eight resulting distributions enter calibration once per target. Set the repetition count before running the study.

When the plan is correct, set `execute <- TRUE`, save the file, and run the same `source()` command again. The API bills requests to your project. Review the planned count and the current API pricing before running. The script sends one request at a time. It saves the prompts, raw model responses and request log in the run folder. If the run stops after a connection failure, rerun with the same settings and output folder to continue from the saved responses. If a saved response is unusable, inspect the file named in the error. If you decide to retry that request, move the JSON file to a different filename to keep it for review, then rerun with the same settings. A timed-out request can still have reached the provider. Keep the saved forecast and its inputs before examining target outcomes.

The method gives more weight to sources with lower historical distribution and contrast errors. It fits the weights and corrections on the earlier projects, then applies the fitted weights and half of each estimated correction to the new forecasts. The output includes `weights.csv` and `corrections.csv`, which also reports the numbers of historical projects and contrast-connected groups.

## 4. Inspect the forecast

Open `work/my_forecast/forecast` in RStudio's **Files** pane. The files you will use are:

| File | What it shows |
| --- | --- |
| `forecast.png` | Predicted response distribution for each condition, with its mean and SD and a table of planned contrasts. |
| `probabilities.csv` | A probability for every allowed rating in each condition. A probability of 0.24 at rating 4 predicts that 24% of participants will select 4. |
| `conditions.csv` | Predicted means and SDs in the original rating units. |
| `contrasts.csv` | Predicted mean differences and standardized effects. The standardized effect divides the contrast by the square root of the mean predicted variance across the included conditions. It is undefined when that denominator is zero. |

You can inspect the tables directly in R:

```r
# Each row in conditions is a group-by-item target, pooled over orders if specified.
results <- file.path(output, "forecast")
read.csv(file.path(results, "conditions.csv"))
# The sign follows the coefficients you supplied.
read.csv(file.path(results, "contrasts.csv"))
```

### Evaluate once outcomes are available

Create an observed-counts file with the target condition IDs and one count for each rating. The following uses the population and conditions defined in your study file. Fill in the counts before running the evaluation.

```r
# Run this line once to make a blank table with your target IDs and ratings.
make_counts_template("work/target_counts.csv", names(study$conditions), study$ratings)
# Fill in work/target_counts.csv with observed counts, then run the next command.
run_forecast("evaluate", file.path(output, "target", "inputs"), file.path(output, "scores"),
             file.path(results, "probabilities.csv"), "work/target_counts.csv")
```

Pool ratings across orders for the same target if that is how you forecast it. For a repeated item design, a participant can contribute one rating to each relevant item target. Counts contain no participant links. Compare distribution and contrast errors separately in `scores/summary.csv`.

### Worked example

Suppose we plan to ask adults aged 18 to 85 living in Sweden how moral a hiring manager seems. Participants will see two applicant profiles and the manager's interview decisions. One condition will show the applicant with a university degree being invited. The other will show the applicant without a degree being invited. Ratings will range from 0 (not at all moral) to 100 (extremely moral). The [vignette cards and synthetic inputs](Calibrated_forecasting_demo.html) illustrate the materials and output formats.

Run the following to reproduce the figure below using synthetic forecasts, without any model requests:

```r
source("src/R/example.R")
source("src/R/forecast.R")
make_example("work/hiring_example")
run_forecast("with", "work/hiring_example/target", "work/hiring_example/forecast",
             "work/hiring_example/history/earlier_project_1/inputs",
             "work/hiring_example/history/earlier_project_1/counts.csv",
             "work/hiring_example/history/earlier_project_2/inputs",
             "work/hiring_example/history/earlier_project_2/counts.csv")
```

Open the result folder for this example to compare your output with these rounded rows from `conditions.csv`:

| condition | mean | sd |
| --- | ---: | ---: |
| no_university_degree | 50.62 | 17.93 |
| university_degree | 60.59 | 17.54 |

In `corrections.csv`, `historical_projects` is 2 and `historical_groups` is 2. `weights.csv` gives `G.P` (generative population) a weight of 0.154 and `G.R` (generative random participant) a weight of 0.100. These weights come from the synthetic history.

![Synthetic forecast distributions for the two hiring conditions, with means, SDs, and the raw and standardized contrast.](assets/forecast-with.png)

*The forecast assigns the university-degree condition a mean +9.97 points higher than the no-degree condition. The marginal standardizer is 17.73 points, giving a standardized effect of +0.56. The dashed line marks each condition's predicted mean. The historical inputs come from two separate synthetic projects. The numbers are illustrative.*

[All four guides](../README.md)
