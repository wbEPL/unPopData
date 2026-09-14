## clean_wpp_population_data.R
##
## Self-contained script (base R + data.table + haven, no project/renv needed).
## Run with:  Rscript clean_wpp_population_data.R
##
## Transforms the raw UN WPP2024 "Population on 1 January by 5-year age group
## and sex" files in raw/ into one Stata .dta file per country in clean/,
## combining historical estimates (1950-2023) with the selected projection
## scenario(s) (2024-2100+) into a single long-format dataset:
##
##   clean/<ISO3>.dta          - one file per country, columns:
##                                locid, varid, time, agegrpstart,
##                                sex (labelled 1 = Male, 2 = Female), pop
##   clean/lookup_scenarios.*  - varid -> simulation version name (0 =
##                                Historical, 2 = Medium, ...); merge on
##                                varid to recover the scenario name
##   clean/lookup_countries.*  - locid -> iso3/iso2/location; merge on
##                                locid to recover country identifiers
##
## The data is long by sex (one row per age group per sex) rather than wide
## with separate male/female/total columns, and PopTotal is dropped since it
## can always be recovered by summing across sex. `sex` is stored as a
## labelled integer (haven::labelled) instead of a "male"/"female" character
## column. Country identifiers (iso3/iso2/location) and the scenario name
## are looked up from lookup_countries/lookup_scenarios rather than repeated
## on every row, to keep the per-country .dta files small - Stata's .dta
## format has no built-in compression, so cutting redundant columns is the
## only lever.
##
## Regions, income groups and other aggregates are dropped throughout; only
## individual countries/areas are kept.
##
## A fake country "Example" (ISO3 EXP, locid 999) is added as an exact copy
## of Guinea-Bissau (GNB) with only locid/iso3/iso2/location replaced - see
## EXAMPLE_COUNTRY below.

suppressPackageStartupMessages({
  library(data.table)
  library(haven)
})

## ---------------------------------------------------------------------
## User config: which projection scenario(s) to include.
##
## Historical estimates (1950-2023) are always included regardless of this
## selection, since they are identical across every scenario. Add more
## names from ALL_SCENARIOS to also pull in alternative projections (High,
## Low, Constant fertility, ...) alongside Medium. For now, only the Medium
## scenario has data to combine, so only "Medium" is selected.
## ---------------------------------------------------------------------
ALL_SCENARIOS <- c(
  "Medium"                              = 2,
  "High"                                = 3,
  "Low"                                 = 4,
  "Constant fertility"                  = 5,
  "Instant replacement"                 = 6,
  "Zero migration"                      = 7,
  "Constant mortality"                  = 8,
  "No change"                           = 9,
  "Momentum"                            = 10,
  "Instant replacement zero migration"  = 16,
  "No fertility below age 18"           = 17,
  "Accelerated ABR decline"             = 18,
  "Accelarated ABR decline w/rec."      = 19
)

selected_scenarios <- c("Medium")

stopifnot(all(selected_scenarios %in% names(ALL_SCENARIOS)))

raw_dir   <- "raw"
clean_dir <- "clean"
if (!dir.exists(raw_dir))   dir.create(raw_dir, recursive = TRUE)
if (!dir.exists(clean_dir)) dir.create(clean_dir, recursive = TRUE)

medium_file <- file.path(raw_dir, "WPP2024_Population1JanuaryByAge5GroupSex_Medium.csv")
other_file  <- file.path(raw_dir, "WPP2024_Population1JanuaryByAge5GroupSex_OtherVariants.csv")

RAW_URLS <- c(
  "WPP2024_Population1JanuaryByAge5GroupSex_Medium.csv" =
    "https://population.un.org/wpp/assets/Excel%20Files/1_Indicator%20(Standard)/CSV_FILES/WPP2024_Population1JanuaryByAge5GroupSex_Medium.csv.gz",
  "WPP2024_Population1JanuaryByAge5GroupSex_OtherVariants.csv" =
    "https://population.un.org/wpp/assets/Excel%20Files/1_Indicator%20(Standard)/CSV_FILES/WPP2024_Population1JanuaryByAge5GroupSex_OtherVariants.csv.gz"
)

## Downloads the .gz for csv_path if neither the .csv nor its .gz already
## exist in raw/, then unzips it (base R only, via gzfile connections - no
## R.utils dependency needed).
download_and_unzip_raw <- function(csv_path) {
  if (file.exists(csv_path)) return(invisible())
  gz_path <- paste0(csv_path, ".gz")
  if (!file.exists(gz_path)) {
    url <- RAW_URLS[[basename(csv_path)]]
    message("Downloading ", basename(csv_path), ".gz ...")
    download.file(url, gz_path, mode = "wb")
  }
  message("Unzipping ", basename(gz_path), " ...")
  con_in  <- gzfile(gz_path, "rb")
  con_out <- file(csv_path, "wb")
  on.exit({ close(con_in); close(con_out) })
  repeat {
    buf <- readBin(con_in, what = "raw", n = 64L * 1024L * 1024L)
    if (length(buf) == 0L) break
    writeBin(buf, con_out)
  }
  invisible()
}

download_and_unzip_raw(medium_file)
download_and_unzip_raw(other_file)

stopifnot(file.exists(medium_file), file.exists(other_file))

## Only the columns we actually need; drops SortOrder, Notes, SDMX_code,
## LocTypeName, ParentID, MidPeriod, AgeGrp and AgeGrpSpan (redundant with
## AgeGrpStart, which alone identifies the age group) and PopTotal
## (redundant once the data is long by sex).
select_cols <- c("LocID", "ISO3_code", "ISO2_code", "LocTypeID", "Location",
                  "VarID", "Variant", "Time",
                  "AgeGrpStart",
                  "PopMale", "PopFemale")

id_cols <- c("locid", "varid", "time", "agegrpstart")

## Country/Area == LocTypeID 4; everything else (World, geographic regions,
## subregions, income/development groups, SDG regions, ad hoc groups, ...)
## is an aggregate and gets dropped.
COUNTRY_LOCTYPEID <- 4L

## Fake "Example" country: an exact copy of Guinea-Bissau's data with only
## the identifiers replaced. It gets its own locid (outside the real UN
## range, 4-894) so merges on locid against lookup_countries stay 1:1.
EXAMPLE_SOURCE_ISO3 <- "GNB"
EXAMPLE_COUNTRY <- list(locid = 999L, iso3_code = "EXP", iso2_code = "EX",
                        location = "Example")

add_example_country <- function(dt) {
  example <- dt[iso3_code == EXAMPLE_SOURCE_ISO3]
  stopifnot(nrow(example) > 0L, !EXAMPLE_COUNTRY$locid %in% dt$locid)
  example[, names(EXAMPLE_COUNTRY) := EXAMPLE_COUNTRY]
  rbindlist(list(dt, example), use.names = TRUE)
}

read_countries_only <- function(path, variants = NULL) {
  message("Reading ", path, " ...")
  dt <- fread(path, select = select_cols, encoding = "UTF-8", showProgress = TRUE)
  dt <- dt[LocTypeID == COUNTRY_LOCTYPEID]
  dt[, LocTypeID := NULL]
  setnames(dt, tolower(names(dt)))
  if (!is.null(variants)) dt <- dt[variant %in% variants]
  add_example_country(dt)
}

## ---------------------------------------------------------------------
## 1. Medium variant file: full history (1950-2023) + medium projection.
##    Historical rows are always kept; the medium projection is kept only
##    if "Medium" is one of the selected scenarios.
## ---------------------------------------------------------------------
medium <- read_countries_only(medium_file)

countries <- unique(medium[, .(locid, iso3_code, iso2_code, location)])
setorder(countries, location)
fwrite(countries, file.path(clean_dir, "lookup_countries.csv"))
write_dta(countries, file.path(clean_dir, "lookup_countries.dta"))
message("Wrote lookup_countries.csv/.dta (", nrow(countries), " countries)")

## Historical estimates get a sentinel varid of 0 (there's no real VarID for
## "estimates" shared across scenarios); variant/varid pairs actually used
## are recorded in scenario_lookup for clean/lookup_scenarios.*.
HISTORICAL_VARID <- 0L

historical <- medium[time < 2024]
historical[, `:=`(varid = HISTORICAL_VARID, variant = NULL)]
scenario_lookup <- list(data.table(varid = HISTORICAL_VARID, variant = "Historical"))

projection_parts <- list()
if ("Medium" %in% selected_scenarios) {
  medium_proj <- medium[time >= 2024]
  scenario_lookup[["Medium"]] <- unique(medium_proj[, .(varid, variant)])
  medium_proj[, variant := NULL]
  projection_parts[["Medium"]] <- medium_proj
}
rm(medium)
invisible(gc())

## ---------------------------------------------------------------------
## 2. OtherVariants file: only read/filter if scenarios besides Medium were
##    selected (the file has no Medium rows and no historical rows).
## ---------------------------------------------------------------------
other_needed <- setdiff(selected_scenarios, "Medium")
if (length(other_needed)) {
  other <- read_countries_only(other_file, variants = other_needed)
  for (v in other_needed) {
    other_proj <- other[variant == v]
    scenario_lookup[[v]] <- unique(other_proj[, .(varid, variant)])
    other_proj[, variant := NULL]
    projection_parts[[v]] <- other_proj
  }
  rm(other)
  invisible(gc())
}

scenario_lookup <- rbindlist(scenario_lookup, use.names = TRUE)
setorder(scenario_lookup, varid)
fwrite(scenario_lookup, file.path(clean_dir, "lookup_scenarios.csv"))
write_dta(scenario_lookup, file.path(clean_dir, "lookup_scenarios.dta"))
message("Wrote lookup_scenarios.csv/.dta (", nrow(scenario_lookup), " scenarios)")

combined <- rbindlist(c(list(historical), projection_parts), use.names = TRUE)
setorder(combined, locid, varid, time, agegrpstart)
rm(historical, projection_parts)
invisible(gc())

## ---------------------------------------------------------------------
## 3. Reshape wide (popmale/popfemale) to long by sex, with sex stored as a
##    labelled integer (1 = Male, 2 = Female) rather than a character column.
## ---------------------------------------------------------------------
long <- melt(combined, id.vars = id_cols,
             measure.vars = c("popmale", "popfemale"),
             variable.name = "sex", value.name = "pop")
long[, sex := fifelse(sex == "popmale", 1L, 2L)]
long[, sex := haven::labelled(sex, labels = c(Male = 1, Female = 2))]
setorder(long, locid, varid, time, agegrpstart, sex)
rm(combined)
invisible(gc())

## ---------------------------------------------------------------------
## 4. Write one Stata .dta file per country, combining historical data and
##    the selected projection scenario(s).
## ---------------------------------------------------------------------
message("Writing per-country .dta files ...")
loc_iso3 <- countries[, .(locid, iso3_code)]
for (i in seq_len(nrow(loc_iso3))) {
  loc  <- loc_iso3$locid[i]
  iso3 <- loc_iso3$iso3_code[i]
  write_dta(long[locid == loc], file.path(clean_dir, paste0(iso3, ".dta")))
}
message("Wrote ", nrow(loc_iso3), " country .dta files to: ", normalizePath(clean_dir))
