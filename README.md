# unPopData

GitHub: https://github.com/wbEPL/unPopData

UN World Population Prospects (WPP2024) data, cleaned into per-country
Stata files for use in macro-micro modeling.

Source: [UN WPP downloads](https://population.un.org/wpp/downloads?folder=Standard%20Projections&group=CSV%20format)
([Medium](https://population.un.org/wpp/assets/Excel%20Files/1_Indicator%20(Standard)/CSV_FILES/WPP2024_Population1JanuaryByAge5GroupSex_Medium.csv.gz),
[Other scenarios](https://population.un.org/wpp/assets/Excel%20Files/1_Indicator%20(Standard)/CSV_FILES/WPP2024_Population1JanuaryByAge5GroupSex_OtherVariants.csv.gz))

## Usage

```
Rscript clean_wpp_population_data.R
```

If `raw/` is empty, the script downloads and unzips the source files
automatically. It then writes to `clean/`:

- `<ISO3>.dta` - one file per country: `locid, varid, time, agegrpstart,
  agegrpspan, sex, pop`, combining historical estimates (1950-2023) with
  the selected projection scenario(s) (2024-2100+), long by sex (labelled
  1 = Male, 2 = Female);
- `lookup_countries.csv`/`.dta` - `locid` -> iso3/iso2/location;
- `lookup_scenarios.csv`/`.dta` - `varid` -> scenario name (`0` =
  Historical, `2` = Medium, ...).

`clean/` also contains a fake country, `EXP.dta` ("Example", locid 999,
iso2 `EX`). It is an exact copy of Guinea-Bissau (`GNB`) with only the
identifiers replaced, for use in examples and tests.

Which scenario(s) to include is set via `selected_scenarios` near the top
of the script (currently `"Medium"` only; add more names from
`ALL_SCENARIOS` to pull in High, Low, Constant fertility, etc.).

`raw/` and `clean/` are regenerated from scratch each run and are not
tracked in git.

## License

This project is licensed under the MIT License together with the [World Bank IGO Rider](WB-IGO-RIDER.md). The Rider is purely procedural: it reserves all privileges and immunities enjoyed by the World Bank, without adding restrictions to the MIT permissions. Please review both files before using, distributing or contributing.
