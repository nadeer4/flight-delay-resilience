# 01 · Sample and clean the 2025 BTS on-time data
#
# Input:  12 monthly files from the Bureau of Transportation Statistics (BTS),
#         "Marketing Carrier On-Time Performance (Beginning January 2018)", Jan-Dec 2025,
#         saved in data/raw/ (see the README for the download steps).
# Output: data/flights_2025_sample_clean.csv.gz (599,953 flights), used by analysis/flight_delays.Rmd
#
# Run from the repository root:  Rscript R/01_sample_and_clean.R

# The full year has about 7.7 million flights. A random 50,000 per month (600,000 in total) keeps
# the models fast while giving every month equal weight. set.seed() makes the sample reproducible.
set.seed(123)

months <- c("Jan", "Feb", "March", "April", "May", "June", "July", "Aug", "Sept", "Oct", "Nov", "Dec")
files  <- file.path("data", "raw", paste0("T_ONTIME_MARKETING_2025_", months, ".csv"))

missing <- files[!file.exists(files)]
if (length(missing) > 0) stop("Download these BTS files into data/raw/ first:\n  ", paste(missing, collapse = "\n  "))

# Clock times are read as text so "0659" keeps its leading zero; empty cells become NA.
times <- c(CRS_DEP_TIME = "character", CRS_ARR_TIME = "character", ARR_TIME = "character")

samples <- lapply(files, function(f) {
  month <- read.csv(f, na.strings = "", colClasses = times)
  month[sample(nrow(month), 50000), ]
})

# All twelve files must have the same 45 columns before they can be stacked.
stopifnot(all(sapply(samples, function(m) identical(names(m), names(samples[[1]])))))
flights <- do.call(rbind, samples)
stopifnot(nrow(flights) == 600000)

## Cleaning ##

# 1. Duplicate rows
cat("Duplicate rows:", sum(duplicated(flights)), "\n")
flights <- flights[!duplicated(flights), ]

# 2. Dates arrive as text ("1/6/2025 12:00:00 AM"); the time part is always midnight.
flights$FL_DATE <- as.Date(flights$FL_DATE, format = "%m/%d/%Y")
stopifnot(!anyNA(flights$FL_DATE), min(flights$FL_DATE) >= as.Date("2025-01-01"), max(flights$FL_DATE) <= as.Date("2025-12-31"))

# 3. Impossible values. The shortest real flights are scheduled at about 30 minutes, so anything
#    under 15 is a data error (one Delta flight was scheduled at 1 minute for a 147-mile trip).
#    Distance must be positive. subset() also drops rows where either value is missing.
flights <- subset(flights, CRS_ELAPSED_TIME >= 15 & DISTANCE > 0)

# 4. Extreme records. Flights more than 24 hours late were effectively rescheduled, not delayed,
#    and a scheduled time over 800 minutes is a data error. Missing arrival delays are kept:
#    they mark cancelled and diverted flights.
flights <- subset(flights, (is.na(ARR_DELAY) | ARR_DELAY <= 1440) & CRS_ELAPSED_TIME <= 800)

# Most remaining NAs are expected: cancelled/diverted flights have no arrival data, and the
# delay-cause columns are only filled in for flights 15+ minutes late.
print(colSums(is.na(flights))[colSums(is.na(flights)) > 0])

cat("Clean sample:", format(nrow(flights), big.mark = ","), "flights\n")   # 599,953
write.csv(flights, gzfile("data/flights_2025_sample_clean.csv.gz"), row.names = FALSE)
