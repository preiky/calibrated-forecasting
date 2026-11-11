# Read the authors' public survey export and write aggregate rating counts.
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 2L) stop("Usage: Rscript src/R/prepare_police.R SOURCE_CSV COUNTS_CSV")
if (file.exists(args[2])) stop("Choose a new output file: ", args[2])

response_fields <- c("OfficerNoResponse", "OfficerYesResponse",
                     "CivilianNoResponse", "CivilianYesResponse")
conditions <- c("officer_no_threat", "officer_threat",
                "resident_no_threat", "resident_threat")
legal_fields <- paste0("LegalKnowledgeMatrix_", 1:10)
ratings <- c("Strongly disagree", "Disagree", "Somewhat disagree", "Neutral",
             "Somewhat agree", "Agree", "Strongly agree")
needed <- c("Status.y", response_fields, legal_fields)
header <- names(read.csv(args[1], nrows = 0, check.names = FALSE))
stopifnot(!anyDuplicated(header), all(needed %in% header))
columns <- ifelse(header %in% needed, "character", "NULL")
data <- read.csv(args[1], colClasses = columns, check.names = FALSE, na.strings = c("", "NA"),
                 fileEncoding = "UTF-8")
approved <- data[which(data$Status.y == "APPROVED"), ]
legal <- as.matrix(approved[legal_fields])
stopifnot(all(legal %in% c("TRUE", "FALSE")), nrow(approved) > 0)
retained <- approved[rowSums(legal == "TRUE") %in% 1:9, ]
responses <- as.matrix(retained[response_fields])
stopifnot(all(rowSums(!is.na(responses)) == 1L))
assignment <- max.col(!is.na(responses), ties.method = "first")
rating <- match(responses[cbind(seq_len(nrow(responses)), assignment)], ratings)
stopifnot(!anyNA(rating))
counts <- as.data.frame(table(condition = factor(conditions[assignment], levels = conditions),
                             rating = factor(rating, levels = 1:7)), responseName = "count")
counts$rating <- as.integer(as.character(counts$rating))
write.csv(counts, args[2], row.names = FALSE)
message(nrow(retained), " retained ratings from ", nrow(approved), " approved records.")
