## inspect_country.R
##
## Quick look at a single country's cleaned WPP data.
## Run with:  Rscript inspect_country.R  (or source interactively)

suppressPackageStartupMessages({
  library(haven)
  library(data.table)
})

clean_dir <- "clean"
iso3 <- "COL" ## <- change to inspect a different country

dt <- as.data.table(read_dta(file.path(clean_dir, paste0(iso3, ".dta"))))
scenarios <- as.data.table(read_dta(file.path(
  clean_dir,
  "lookup_scenarios.dta"
)))
countries <- as.data.table(read_dta(file.path(
  clean_dir,
  "lookup_countries.dta"
)))

dt <- scenarios[dt, on = "varid"]
dt <- countries[dt, on = "locid"]

## sex is a labelled column (haven_labelled); as_factor() turns it into
## readable "Male"/"Female" levels for viewing/plotting without permanently
## converting the stored .dta column.
dt[, sex := as_factor(sex)]

str(dt)
summary(dt)
print(dt[order(variant, time, agegrpstart, sex)][1:10])

## Total population by year/scenario (sum across age groups and sex)
totals <- dt[, .(pop = sum(pop)), by = .(variant, time)]
print(totals[order(variant, time)])
