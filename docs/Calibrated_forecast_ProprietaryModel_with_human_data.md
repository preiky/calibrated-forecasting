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

With two conditions, the default contrast is the second minus the first. For other designs, supply `contrasts` in the study list as a data frame with columns `contrast`, `condition`, `coefficient`, and `weight`. Use one row per condition and contrast, for example −1 for control and +1 for treatment, and use the same positive weight on both rows. With more than two conditions and no contrasts supplied, the script reports the distributions only.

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

Each historical project receives equal total weight. The condition and contrast weights within each project keep their original proportions. The manuscript's Figure 2 used nine other projects in each evaluation fold. For a new forecast, use the separate projects relevant to your study.

If you have no relevant earlier projects, use the [guide without human data](Calibrated_forecast_ProprietaryModel_without_human_data.md).

## 3. Run the forecast

Leave `execute <- FALSE` in the study file, save it and run this in the Console:

```r
source("work/my_study.R")
```

This validates the study and prints the number of planned requests. Each condition uses both a decision and a generative forecast for three framings: answer as a participant, predict a random participant and predict the target population. A separate generative request forecasts the mean and standard deviation (SD). The generative participant forecast pools individual ratings from independent requests. With `participant_repeats <- 20L`, the total is 26 requests per condition. Set the repetition count before running the study. R reconstructs two distributions from the mean and SD, giving eight sources for calibration.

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
read.csv("work/my_forecast/forecast/conditions.csv")
read.csv("work/my_forecast/forecast/contrasts.csv")
```

### Evaluate once outcomes are available

Create an observed-counts file with the target condition IDs and one count for each rating. The following uses the population and conditions defined in your study file. Fill in the counts before running the evaluation.

```r
make_counts_template("work/target_counts.csv", names(study$conditions), study$ratings)
# Fill in work/target_counts.csv before running the next command.
run_forecast("evaluate", "work/my_forecast/target/inputs", "work/my_forecast/scores",
             "work/my_forecast/forecast/probabilities.csv", "work/target_counts.csv")
```

Compare distribution and contrast errors separately in `scores/summary.csv`.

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

![Synthetic forecast distributions for the two hiring conditions, with means, SDs, and the raw and standardized contrast.](assets/forecast-with.png)

*The forecast assigns the university-degree condition a mean +9.97 points higher than the no-degree condition. The marginal standardizer is 17.73 points, giving a standardized effect of +0.56. The dashed line marks each condition's predicted mean. The historical inputs come from two separate synthetic projects. The numbers are illustrative.*

[All four guides](../README.md)
