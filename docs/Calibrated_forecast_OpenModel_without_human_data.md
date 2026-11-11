# Calibrated forecast without human data for open models

Use this guide to forecast responses in a planned study when you have no relevant human responses for calibration. You will obtain a probability for each rating, a predicted mean and standard deviation for each condition, and a predicted mean difference for each planned contrast.

## 1. Prepare the requests for your study

Download the [ZIP from GitHub](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip) and extract it. You can also open the [repository](https://github.com/preiky/calibrated-forecasting) and choose **Code → Download ZIP**. Open **Calibrated forecasting.Rproj** in the extracted folder. If needed, install [R](https://cran.r-project.org/) and [RStudio Desktop](https://posit.co/download/rstudio-desktop/) first. Paste the code blocks below into the RStudio **Console**.

Edit the population, question, rating scale and materials before running the following code. Give each condition a short name. Replace `1:5` with the actual rating values, such as `0:100` for an integer slider. Use the same materials and rating labels that participants will see.

```r
source("src/R/prompts.R")
source("src/R/templates.R")

population <- "<Describe the people who will answer>"
question <- "<Write the question they will rate>"
ratings <- 1:5
anchors <- "1 = <lowest label>; 5 = <highest label>"
materials <- c(control = "<Materials for the control condition>",
               treatment = "<Materials for the treatment condition>")
images <- list()
# If there is a vignette image, add its file path, for example:
# images$treatment <- "work/my_study/vignettes/treatment.png"

for (condition in names(materials)) {
  make_forecast_prompts(
    file.path("work/my_study/prompts", condition),
    population, materials[[condition]], question, ratings, anchors,
    image = images[[condition]]
  )
}
make_study_templates("work/my_study/target", names(materials), ratings)
```

In the RStudio **Files** pane, open `work/my_study/prompts`. There is one folder per condition, containing seven text files. If you supplied an image, R also copies it into that condition's folder.

## 2. Run the model requests

Run **all seven prompts for each condition**. Open each text file, submit its contents to the appropriate model interface in a fresh session, and save the response under that prompt's name. When a condition includes an image, attach its image to every request for that condition. Use the same model settings across conditions and record the model versions, settings, number of repetitions and any missing outputs.

Use **Clef-Flash** for the three decision prompts and **Qwen3.5-9B** for the four generative prompts. Use the model instructions to start a local session or a hosted interface. In Clef-Flash, define a choice with the actual rating values as its options and extract the probability for each option from the result. In Qwen, copy the requested rating, percentages or two summary values from the response. [Clef-Flash decision interface](https://developers.cloudflare.com/workers-ai/models/clef-flash/) · [Qwen3.5-9B setup](https://huggingface.co/Qwen/Qwen3.5-9B)

| Prompt file | What to do | What to save |
| --- | --- | --- |
| `01_D.A.txt` | Ask the decision model to answer as a participant. | The probability of each rating. |
| `02_G.A.txt` | Ask the generative model for one rating. Repeat the same request in independent sessions. | One rating from each usable session. |
| `03_D.R.txt` | Ask the decision model to forecast one randomly selected participant. | The probability of each rating. |
| `04_G.R.txt` | Ask the generative model to forecast one randomly selected participant. | A percentage for each rating. |
| `05_D.P.txt` | Ask the decision model to forecast responses across the target population. | The probability of each rating. |
| `06_G.P.txt` | Ask the generative model to forecast responses across the target population. | A percentage for each rating. |
| `07_mean_SD.txt` | Ask the generative model for the population mean and standard deviation (SD). | Two numbers in the original rating units. |

For decision requests, copy the probabilities associated with the allowed choices in ascending rating order. A selected choice and its confidence alone do not provide the distribution. For generative percentage requests, check that the response includes every rating. For the individual participant request, choose the number of repetitions before forecasting and keep the individual ratings.

## 3. Enter the responses in R

The following code shows how to enter the seven outputs for a five-point scale. The numbers illustrate the input format. Replace them with the actual model responses for one condition, then run the function again with the name and outputs for each remaining condition. If your scale has 101 ratings, the decision and percentage vectors each need 101 values. The `G.A` argument takes individual ratings, so its length is the number of usable sessions.

```r
save_model_outputs(
  "work/my_study/target", "control",
  D.A = c(0.10, 0.20, 0.35, 0.25, 0.10),
  G.A = c(2, 3, 3, 4, 2, 5, 3, 4, 3, 1),
  D.R = c(0.12, 0.18, 0.34, 0.24, 0.12),
  G.R = c(10, 21, 31, 24, 14),
  D.P = c(0.09, 0.18, 0.38, 0.23, 0.12),
  G.P = c(8, 19, 35, 25, 13),
  forecast_mean = 3.2, forecast_sd = 1.0
)
```

R counts the `G.A` ratings, converts percentages to probabilities and writes `direct.csv` and `moments.csv`. If you prefer a spreadsheet, fill these two files in directly. Enter one row per condition, source and rating in `direct.csv` and one mean-and-SD row per condition in `moments.csv`. Use comma-separated CSV and decimal points.

Review `work/my_study/target/contrasts.csv` before running the forecast. A two-condition template starts with the second condition minus the first. For additional comparisons, enter one row per condition and comparison, with coefficients such as +1 and −1 and a common positive weight for each comparison. Keep just the headings if you only need condition-level forecasts.

## 4. Generate and save your forecast

```r
source("src/R/forecast.R")
run_forecast("without", "work/my_study/target", "work/my_study/forecast")
```

Open `work/my_study/forecast` in RStudio's **Files** pane. In `probabilities.csv`, a probability of 0.24 at rating 4 predicts that 24% of participants will choose 4. `conditions.csv` gives predicted means and SDs. `contrasts.csv` gives predicted differences in the original rating units. Save these files, the input files and the model responses before examining your study outcomes.

R uses the separate mean and SD to reconstruct a bounded-normal distribution and a maximum-entropy distribution. Together with the six direct forecasts, these form the eight calibration sources.

R compares the average `G.A` SD with the average `G.P` SD. A ratio below 0.60 selects `G.P`. Otherwise it selects `D.A`. The method requests a 10% larger contrast when at least seven of the eight forecasts agree with the selected direction and a 5% smaller contrast otherwise. R reconciles contrasts that share conditions and combines the adjusted starting and maximum-entropy forecasts with weights of 75% and 25%. Inspect `selection.csv` and `adjustments.csv` for the intermediate results.

When target ratings become available, run `make_counts_template("work/my_study/target_counts.csv", names(materials), ratings)` and enter the observed counts. Then evaluate the saved forecast:

```r
run_forecast("evaluate", "work/my_study/target", "work/my_study/scores",
             "work/my_study/forecast/probabilities.csv",
             "work/my_study/target_counts.csv")
```

The evaluation reports distribution and contrast errors separately and includes the direct forecasts and simple references.

## Worked example

Suppose we plan to ask adults aged 18 to 85 living in Sweden to rate a hiring manager. Participants will see two applicants and the manager's interview decisions. One condition will show the applicant with a university degree being invited and the other will show the applicant without a degree being invited. The study question will be “How moral do you think the hiring manager seems as a person?” Ratings will range from 0 (not at all moral) to 100 (extremely moral). The cards are illustrative and all numerical inputs and outputs below are synthetic.

<details>
<summary>View the vignette images and sample forecast</summary>

**University degree condition**

![The applicant with a university degree is invited to interview.](assets/university-degree.png)

**No university degree condition**

![The applicant without a university degree is invited to interview.](assets/no-university-degree.png)

All eight synthetic sources agree on the direction. The method selects the generative population forecast and adjusts the predicted difference from **+11.09** to **+12.20 points**.

</details>

The [HTML demonstration](Calibrated_forecasting_demo.html) shows the input and output side by side. Download the HTML file from GitHub and open it in a browser. To generate the completed example in R, run:

```r
source("src/R/example.R")
source("src/R/forecast.R")
make_example("work/hiring_example")
run_forecast("without", "work/hiring_example/target", "work/hiring_example/forecast")
```

[All four guides](../README.md)
