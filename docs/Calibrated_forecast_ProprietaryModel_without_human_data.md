# Calibrated forecast without human data for proprietary models

Use this fixed calibration rule when you have no relevant human responses to fit the calibration. The result is a predicted response distribution per condition and a predicted difference per planned contrast.

## See a completed example

The Swedish Norstat study asked respondents to evaluate a hiring manager who selected candidates for an interview. In this teaching example, one manager invites candidates with a university degree and the other invites candidates without one. The question and scale anchors are translated from Swedish. The cards simplify the original materials. The probabilities and counts are synthetic.

| Field | Example input |
| --- | --- |
| Target population | Swedish adults recruited through Norstat |
| Materials | A hiring manager evaluated male candidates. The vignette image shows simplified candidate profiles and the manager's interview decisions. |
| Rating question | How moral do you think the hiring manager seems as a person? |
| Numeric ratings | All integer values from 0 to 100 |
| Scale anchors | 0 = Not at all moral; 100 = Extremely moral |
| Planned comparison | `university_degree` minus `no_university_degree` |

<details>
<summary>See both vignette images and the forecast output</summary>

**University degree condition**

![Illustrative candidate cards. The candidate with a university degree is invited.](assets/university-degree.png)

**No university degree condition**

![Illustrative candidate cards. The candidate without a university degree is invited.](assets/no-university-degree.png)

The synthetic generative-participant SD is **0.495** times the generative-population SD, so the method starts from `G.P`. All **8** sources agree on the direction of the contrast. The forecast changes from **+11.09** to **+12.20** points for university degree minus no university degree.

</details>

For a browser walkthrough, open [the demonstration file](Calibrated_forecasting_demo.html), click its download icon and open the saved HTML file. It includes both calibration methods, the vignette images and the full set of model instructions. It opens without starting R or a server.

## 1. Download and open the R project

1. Open the [project page on GitHub](https://github.com/preiky/calibrated-forecasting). Click **Code → Download ZIP** or use the [direct ZIP link](https://github.com/preiky/calibrated-forecasting/archive/refs/heads/main.zip). Sign in with an account that has access to the private repository.
2. Extract the ZIP. On Windows, right-click it and choose **Extract All**. On macOS, double-click it.
3. Install [R](https://cran.r-project.org/) and then [RStudio Desktop](https://posit.co/download/rstudio-desktop/) if needed. Open **Calibrated forecasting.Rproj** in the extracted folder. Paste the R commands below into the **Console** and press Enter.

**Try the complete example first.** These commands create all input files, the fourteen model prompts with their two images, and the calibrated forecast. Open the folders under `work/norstat_example` in the RStudio **Files** pane. Use a new folder if you run the example again.

```r
source("src/R/example.R")
source("src/R/forecast.R")
make_example("work/norstat_example")
run_forecast("without", "work/norstat_example/target", "work/norstat_example/forecast")
```

## 2. Prepare all model requests for your study

Create a prompt packet for each condition. Replace the values in this example with the population, material, question and response scale from your study. `1:5` means the five integer ratings from 1 to 5. For unequal steps, list the exact allowed values with `c(...)`.

```r
source("src/R/prompts.R")
make_forecast_prompts(
  "work/my_study/prompts/treatment",
  population = "<Who will answer your study?>",
  materials = "<Text shown to participants in this condition>",
  question = "<Exact rating question>",
  ratings = 1:5,
  anchors = "1 = <lowest label>; 5 = <highest label>",
  image = "work/my_study/vignettes/treatment.png"
)
```

For a text-only vignette, remove the `image` argument and the preceding comma. For an image vignette, use the PNG or JPEG for that condition. Open each numbered text file in the generated folder and attach the included vignette image to **each** of the seven requests. Use the other condition's image only in its own packet. Keep the study material and rating values consistent across interfaces.

Use your proprietary decision interface for probabilities and your generative interface for written outputs. The manuscript requested `gpt-6-luna` in both roles. For a decision request, use one choice per rating and save the full probability array. With the OpenAI Decisions API, send the image as an image input along with the text. [Decisions guide](https://developers.openai.com/api/docs/guides/decisions) · [Decisions reference](https://developers.openai.com/api/reference/resources/decisions/methods/create)

| Run every row for each condition | Decision interface | Generative interface |
| --- | --- | --- |
| Answer as a participant | `D.A`: save the probabilities across all ratings. | `G.A`: collect one rating per independent session, then turn the ratings into proportions. |
| Predict a random person's response | `D.R`: save the probabilities for the response of one uniformly selected participant. | `G.R`: request a percentage for each possible rating from that person. |
| Predict a population | `D.P`: save the probabilities across ratings under the population instruction. | `G.P`: request the percentage of the population choosing each rating. |
| Predict mean and standard deviation (SD) | | `mean_SD`: request the mean and SD on the original scale in a separate session. |

Every condition needs **all six direct forecasts and the separate mean and SD request**. R reconstructs the bounded-normal and maximum-entropy forecasts from that last request, giving eight sources. Use fresh sessions, convert percentages to proportions and normalize each full vector to sum to one. For decision forecasts, save one probability per rating from the model response. For the participant generative forecast, use the proportion of usable repeated ratings at each level.

## 3. Enter the forecast values in the R templates

```r
source("src/R/templates.R")
conditions <- c("control", "treatment")
ratings <- 1:5
make_study_templates("work/my_study/target", conditions, ratings)
```

Open the four files in Excel or another spreadsheet editor and save each as comma-separated CSV with the same name and headings.

| File | What to enter |
| --- | --- |
| `conditions.csv` | One row for each condition with a positive weight. The example uses equal weights. |
| `contrasts.csv` | One row per condition and contrast. For degree minus no degree, the degree condition has coefficient +1 and the no-degree condition has coefficient −1. Enter the same positive weight on both rows. Keep just the headings for a study without contrasts. |
| `direct.csv` | Fill the probability column for each condition, source and rating. Use a decimal point and enter zero for ratings with no probability. |
| `moments.csv` | Enter the separately forecast mean and SD in the original rating units. Use weight 1 for one prediction. R reconstructs each row before averaging repeated predictions by weight. |

Two example rows show the shape of the input files. The actual example's `direct.csv` includes every rating for every direct source.

| File | condition | Source or moment fields | Value |
| --- | --- | --- | --- |
| `direct.csv` | university_degree | source = G.P, rating = 50 | probability = 0.0181 |
| `moments.csv` | university_degree | mean = 63, sd = 18 | weight = 1 |

## 4. Run the calibrated forecast in R

```r
source("src/R/forecast.R")
run_forecast("without", "work/my_study/target", "work/my_study/forecast")
```

R compares the average `G.A` SD with the average `G.P` SD. A ratio below 0.60 selects `G.P`; otherwise it selects `D.A`. The rule requests a 10% increase when at least seven of eight forecast contrasts agree with the selected sign, and a 5% reduction otherwise. R reconciles shared conditions, shifts the selected and maximum-entropy distributions to the resulting means, then combines them with weights of 75% and 25%. Open `selection.csv` and `adjustments.csv` to inspect the intermediate results. In the output folder, `probabilities.csv` gives the full predicted distribution, `conditions.csv` gives predicted means and SDs, and `contrasts.csv` gives predicted differences on the original scale.

Save the forecast before opening the target outcomes. When you have those outcomes, create a counts template with the target condition IDs and fill in the observed counts. Run:

```r
make_counts_template("work/my_study/target_counts.csv", conditions, ratings)
# Fill in target_counts.csv before running the next line.
run_forecast("evaluate", "work/my_study/target", "work/my_study/scores",
             "work/my_study/forecast/probabilities.csv", "work/my_study/target_counts.csv")
```

The evaluation reports distribution error and contrast error separately, both as percentages of the scale span. Compare the calibrated forecast with the six direct forecasts and the simple references in `summary.csv`.

[All four guides](../README.md)
