# Calibrated forecast without human data for proprietary models

Use this guide to forecast the distribution of ratings in a planned study when you have no relevant historical human responses. Fill in one R file with your study details. The script submits the required model requests, calibrates the responses and saves the forecast and a figure.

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
open_study_file("openai", "without")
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

## 3. Run the forecast

Leave `execute <- FALSE` in the study file, save it and run this in the Console:

```r
source("work/my_study.R")
```

The preview checks your inputs and shows the request count. The three image conditions above use 78 requests (9 decision and 69 generative) with the default 20 participant repetitions. Each presentation uses the full set of forecast instructions; the R script handles the individual requests. If you specify several orders, the script runs each presentation and pools the source distributions using the assignment shares before calibration.

Before executing, inspect the targets, presentation weights and prompt text. R prints the image position or attachment path.

```r
head(forecast_presentations(study, history))
preview_forecast_request(study, names(study$conditions)[1], instruction = 1,
                         provider = provider)
```

Use a presentation name from the table to inspect a different order. Inspect instruction numbers 1 through 7 to review all seven model messages. See the [R reference](Survey_and_run_review.md) for custom presentations, survey imports and recovery.

When the plan is correct, set `execute <- TRUE`, save the file, and run the same `source()` command again. The API bills requests to your project. Review the planned count and the current API pricing before running. The script sends one request at a time. It saves the prompts, raw model responses and request log in the run folder. If the run stops after a connection failure, rerun with the same settings and output folder to continue from the saved responses. If a saved response is unusable, inspect the file named in the error. If you decide to retry that request, pass its path and the run folder to `archive_forecast_response()` to preserve it for review, then rerun with the same settings. A timed-out request can still have reached the provider. Keep the saved forecast and its inputs before examining target outcomes.

The fixed rule starts from the generative population forecast when the mean generative participant SD divided by the mean generative population SD is below 0.60. Otherwise it starts from the decision participant forecast. It requests a 10% larger contrast when at least seven of eight sources agree with the selected direction and a 5% smaller contrast otherwise. It reconciles contrasts that share conditions. It then combines the adjusted starting and maximum-entropy forecasts with weights of 75% and 25%. The output includes `selection.csv` and `adjustments.csv`.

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
example_run <- run_practice("without", provider = "openai")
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

The three image conditions use synthetic model responses for the full set of forecast instructions. The R code reconstructs the moment-based forecasts and runs the fixed calibration rule. No human ratings or historical project are supplied.

Open the PNG at the path in `example_results$figure`. The evaluation uses six synthetic responses per target. To repeat the exercise, start again from `run_practice()` to create a new output folder. Open `edit_my_study.R` one folder above the printed `run/` folder to start from the example. Replace the target materials, scale and contrasts. Set your provider and preview with `execute <- FALSE` before running for real. The example figures and synthetic inputs are for practice only.

| Planned comparison | Forecast (points) | Marginal SD | Standardized effect |
| --- | ---: | ---: | ---: |
| Degree − no degree | 9.43 | 17.91 | 0.53 |
| Degree with explanation − no degree | 10.47 | 17.90 | 0.59 |
| Average of the two degree conditions − no degree | 9.95 | 17.89 | 0.56 |

![Synthetic forecast distributions and planned contrasts](assets/practice-without.png)

For a full synthetic 2 × 3 × 4 mixed design with a composite outcome, run `source("practice_factorial.R")`. It runs both calibration modes and evaluates the saved forecasts against a separate synthetic survey. Read [the factorial walkthrough](R_factorial_walkthrough.md) to adapt it.

[All four guides](../README.md)
