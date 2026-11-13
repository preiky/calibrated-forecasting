# Survey files, stimulus order and recovery

Use one survey export per earlier project, or one per saved part when combining parts of the same project. Choose the design and layout separately for each file. The design menu suggests columns and offers a downloadable example. The matching forecast defines the valid target IDs and rating values.

| Design | Long format | Wide format |
| --- | --- | --- |
| Between participants | One row per response, with a group or target ID and a numeric rating | Use long format when each person gives one rating |
| Within participants | One row per item rating, with the item ID and rating | One row per participant, with one numeric column per item |
| Mixed | One row per item rating, with group, item and rating | One row per participant, with a group column and one rating column per item |

Use UTF-8 CSV or TSV with a single header row. Comma, semicolon and tab separators are supported, including decimal commas in semicolon exports. For aggregated counts use the columns `condition,rating,count` in that order, with one row per target and observed rating. Match the target IDs shown by the app. If a mixed design generates `control_item_1`, choose the group column before the item column. Use the optional prefix only when the actual forecast IDs contain it.

Export scored responses after applying the original scoring and exclusion rules. Remove metadata rows and resolve duplicate participant rows before import. If presentation order was pooled in the forecast, pool observed ratings for the same item and group. Check the usable rating counts per historical target under **Review before sending**. The forecast uses the new study's survey responses only in the separate evaluation step.

Use blank lines to separate text blocks and enter them in the intended order. Attach a PNG or JPEG and place `[[IMAGE]]` once on its own line to position the image between blocks. In OpenAI requests the image is an ordered content block. Ollama receives the image as an attachment and the text marks where it belongs. For sequential designs, the preview includes what participants have already seen and the image for the current item. Give earlier images a text description. For several images shown together, use a single card.

Select **Check inputs and request count** and review the intended presentation, target and model instruction under **Review before sending**. This step saves a copy of the checked study, images and historical inputs under `work/`. Changes to the form require a new check.

If a request fails, the app displays the run folder. In the same session select **Run forecast** again. After reopening RStudio, enter that folder under **Open a saved forecast** and select **Resume interrupted run**. The app reuses saved valid responses. If a saved response is malformed or incomplete, select **Archive response and allow retry**, then continue the run. The unusable response is retained for inspection and only the missing request is repeated. A provider may charge for an attempt that timed out before the app received its response.

If R is forcibly terminated during a run, the run may retain its `.running` lock. Verify that the original R process is no longer running before removing that lock. Keep both the run folder and its matching `-inputs` folder in place while resuming.

## Composite scores

Define the scoring rule separately for the planned study and for each earlier study when building its forecast. For an existing run, the app reads the rule saved with that run. If the earlier forecast predates this feature, calculate the scores externally and import the scored values. Each earlier dataset must match the outcome and scale of its own forecasts.

For **Unscored composite items in separate columns**, use one row per participant and forecast target and one column per questionnaire item. Map each item ID to the matching column, for example `trust: Q1`. For **Unscored composite items in separate rows**, use one row per participant, target and questionnaire item; map the item ID and rating columns. Leave missing responses blank. If an export uses special missing-value codes, convert them to blanks first. Remove unrelated questionnaire items from the long file.

| Design | ID columns to map as the forecast target | Example key for one participant |
| --- | --- | --- |
| Between participants | Group or condition | `p01, control` |
| Within participants | Stimulus or repeated condition | `p01, park` and `p01, transit` |
| Mixed | Group, then stimulus | `p01, control, park` and `p01, control, transit` |

In an export with one row per participant and all repeated stimuli spread across separate columns, reshape to one row per participant and stimulus before importing raw composite items. Each stimulus gets its own score. Download an example from the app after selecting a layout. Check how many scores were retained or excluded for each target under **Review before sending**. This checks rows present in the file; participants with no rows are not counted. If you use weights, different item scales or another scoring rule, the built-in scorer does not implement that rule; use a custom workflow that aligns the forecast prompts, allowed values and evaluation scoring.

In R, use the same helper for either format. This example assumes an earlier mixed study whose saved design uses the IDs `control_park`, `control_transit`, and so on:

```r
counts <- composite_counts(
  "work/earlier_survey.csv", "work/earlier_counts.csv",
  run = "work/earlier_forecast", participant = "participant_id",
  targets = c("group", "stimulus"),
  columns = c(trust = "Q1", worry = "Q2", clarity = "Q3")
)
attr(counts, "excluded")  # number of participant-target rows excluded per target
```

For a long file, replace the `columns` argument with `item = "item_id", rating = "raw_rating"`. Use `study = earlier_study` instead of `run` when you have defined the earlier study but have not yet run it. For evaluation of the planned study, use its completed run folder, then pass the counts file to `evaluate_forecast()`. Keep these exports and outputs in your local `work/` folder.
