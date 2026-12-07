
<!-- README.md is generated from README.Rmd. Please edit that file -->
<!-- After editing, regenerate README.md with devtools::build_readme() -->

<!-- badges: start -->

[![R-CMD-check](https://github.com/rahulsh97/asuse/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/rahulsh97/asuse/actions/workflows/R-CMD-check.yaml)
<!-- badges: end -->

# asuse

asuse is an R package that turns India’s Annual Survey of
Unincorporated Sector Enterprises (ASUSE) microdata into a single,
tidy, queryable database, so you do not have to clean and merge
multiple years of survey files yourself before you can start
analysing them.

## Who this is for

Researchers, students, and analysts working in R who need ASUSE
enterprise-level data on India’s unincorporated (informal)
non-agricultural sector joined into one place and queryable with
ordinary dplyr or SQL code.

## What data this supports

The package currently covers the ASUSE survey years listed in
`available_datasets`: 2021-22 through 2023-24. Each year’s
enterprise-level blocks are included once added to the underlying
database.

## What the package does and does not download or redistribute

- The package ships **no ASUSE microdata**. It ships R code, the list of supported survey years, the official download links, synthetic example files and a small amount of public reference material.
- You download the official files yourself from the MoSPI microdata portal and the package builds a DuckDB database on your own computer. Nothing is uploaded anywhere.
- MoSPI's microdata [terms of use](https://microdata.gov.in/NADA/index.php/terms-of-use) say the data "shall not be redistributed or sold" without the Microdata Library's prior written agreement. No open licence covers the microdata, and the terms make no exception for processed or derived unit-level files (checked 7 December 2026). For that reason no database is published on GitHub, and you should not commit or share your local database.
- `asuse_download()` is kept for a future maintainer release made with written permission from MoSPI. No such release exists, so the function stops with a message pointing to the local workflow.
- No function requires a login, API key or other credential. The MoSPI portal itself needs a free account.

## Get the official files

Register at <https://microdata.gov.in>, open the "Get microdata" page for each year, accept the terms and download the full data. Supported years are 2021-22 to 2023-24:

| Year | Catalogue | Download |
|---|---|---|
| 2021-22 | [221](https://microdata.gov.in/NADA/index.php/catalog/221) | [Get microdata](https://microdata.gov.in/NADA/index.php/catalog/221/get-microdata) |
| 2022-23 | [222](https://microdata.gov.in/NADA/index.php/catalog/222) | [Get microdata](https://microdata.gov.in/NADA/index.php/catalog/222/get-microdata) |
| 2023-24 | [238](https://microdata.gov.in/NADA/index.php/catalog/238) | [Get microdata](https://microdata.gov.in/NADA/index.php/catalog/238/get-microdata) |

The package reads SPSS (`.sav`), Stata (`.dta`) and CSV files, plus any DDI metadata (`.xml`) in the same folder. If a year is supplied only as a `.Nesstar` file, open it in Nesstar Explorer (included in the MoSPI download), export the datasets to SPSS with "Export Datasets" and the metadata with "Export DDI". Put each year in its own folder, or keep the `.zip` file, with the year in the name:

```
raw/
  202122/        or  raw/2021-22.zip
  202324/
```

## Installation

```r
# install.packages("pak")
pak::pak("rahulsh97/asuse")
```

## Quick start

```r
library(asuse)

asuse_sources()                 # official catalogue and download links
asuse_build("path/to/raw")      # import every year found, then validate
res <- asuse_validate()         # observations, identifiers, weights, missing values, consistency
res[res$status != "pass", ]

con <- asuse_connect()          # read-only DBI connection
DBI::dbListTables(con)
DBI::dbGetQuery(con, "SELECT * FROM _files")       # tables, record counts, DDI counts
DBI::dbGetQuery(con, "SELECT * FROM _variables")   # variable labels
DBI::dbDisconnect(con, shutdown = TRUE)
```

The database is stored under your R user data directory, or under the `asuse_PATH` environment variable if you set one. `asuse_validate()` also takes `ids`, a named list of identifier columns per table, to check that records are unique. Identifier names differ between rounds, so take them from the round's DDI metadata or data layout file.

## Try it without microdata

Synthetic files with the same structure as an official download (an SPSS file, a CSV file and DDI metadata) are generated at random. They are not derived from any real respondent.

```r
library(asuse)
db <- asuse_example_db()                       # two synthetic years in a temporary folder
asuse_validate(db, ids = asuse_example_ids())
asuse_delete_dir(db)
```

## Principal functions

| Function | What it does |
|---|---|
| `asuse_sources()` | Official catalogue and download links for every supported year. |
| `asuse_build(raw_dir)` | Imports every year found in `raw_dir` and validates the result. Lists missing years with their download link. |
| `asuse_import(path, year)` | Imports one year from a folder or `.zip` file. Keeps variable and value labels and DDI record counts. |
| `asuse_validate()` | Checks observations against DDI counts, duplicate records and identifiers, survey weights, empty columns and column changes across years. |
| `asuse_connect()` | Opens a read-only connection to the local database. |
| `asuse_read_ddi(file)` | Reads a DDI metadata file into a tidy nested list. |
| `asuse_example_files()`, `asuse_example_db()` | Synthetic demonstration data. |
| `asuse_file_path()`, `asuse_delete()` | Path to, and removal of, the local database. |
| `available_datasets` | Supported survey years. |

## Example: querying the database

Once the database is built, it is a normal DuckDB file
you can query with `DBI` or `dplyr`. This example checks the
proportion of rural and urban enterprises in the survey (see the
[NADA data
dictionary](<https://microdata.gov.in/NADA/index.php/catalog/238/data-dictionary/F17?file_name=LEVEL%20-%2001(Block%201%20&%20item%201503,%201508%20of%20Block%2015>))
for variable codes):

``` r
library(dplyr)
library(duckdb)

con <- asuse_connect()

dbListTables(con)

tbl(con, "2023-24-level01") %>%
  count(sector) %>%
  mutate(
    sector = case_when(
      sector == 1L ~ "Rural",
      sector == 2L ~ "Urban",
      TRUE ~ NA_character_
    ),
    pct = n / sum(n)
  ) %>%
  collect()

dbDisconnect(con, shutdown = TRUE)
```

A second example, mapping the proportion of rural enterprises by
region, uses the boundary file in `region-codes/`.

## Map geometry

The package includes a boundary layer for India’s states and union
territories, used for mapping survey results geographically.
`region-codes/build_india_map.R` documents how it is built, and
`region-codes/MAP_SOURCE.md` has the full source and licence details.

``` r
library(sf)
library(ggplot2)

india_states <- readRDS("region-codes/india_states_map.rds")

ggplot(india_states) +
  geom_sf(fill = "grey85", colour = "grey40", linewidth = 0.2) +
  theme_minimal(base_size = 13) +
  theme(
    axis.text = element_blank(),
    axis.ticks = element_blank(),
    panel.grid = element_blank(),
    plot.title = element_text(hjust = 0.5, face = "bold")
  ) +
  labs(title = "States and union territories covered by this package")
```

<img src="man/figures/README-india_map-1.png" width="100%" />

Map geometry: SimpleMaps, used under CC BY 4.0; package-specific data
and visualisation by Rahul Shukla. This is a geometry preview, not a
statistical indicator: it confirms the boundary layer loads and spans
the full country, including the complete northern outline and the
island territories.

## Data coverage

<img src="man/figures/README-data_coverage-1.png" width="100%" />

This chart shows which ASUSE survey years (2021-22 through 2023-24)
are currently included in the tidied database, taken directly from the
package’s own `available_datasets`. It is a coverage inventory, not a
computed enterprise indicator: state-level measures such as workers
per establishment, enterprise productivity, or the female-owned
establishment share require the downloaded survey database via
`asuse_download()`, and at the time of writing this repository has no
published GitHub Release for that function to fetch. To reproduce or
extend this chart once real data is available, adapt
`build_data_coverage_chart.R` to compute and map a genuine state-level
aggregate instead of a coverage inventory.

## Adding older or newer years

1. Add the year and its catalogue number to `asuse_sources()` in `R/sources.R`, and the year to `R/available_datasets.R`.
2. Download the files from the portal into `data-raw/<year>` (git-ignored) and run `00-tidy-data.r`, which calls `asuse_build("data-raw")`.
3. Review `asuse_validate()` and add the round's identifier columns to the README if they differ.
4. Never commit the files or the database: `.gitignore` excludes them, and CI fails if a microdata file is tracked.

## Relationship to the wider India data ecosystem

asuse is one of a small family of R packages that tidy major Indian
government surveys into queryable DuckDB databases using the same
design: [asi](https://github.com/rahulsh97/asi) (Annual Survey of
Industries, formal manufacturing) and
[plfs](https://github.com/rahulsh97/plfs) (Periodic Labour Force
Survey, employment and labour). For an overview of these and other
public Indian datasets used in economic research, see
[india-research-stack](https://github.com/rahulsh97/india-research-stack).

## Contributing and issues

Bug reports and questions are welcome at
<https://github.com/rahulsh97/asuse/issues>.

## Citation and licence

Code and the tidying pipeline are released under CC0 1.0 Universal;
see [LICENSE.md](LICENSE.md). The underlying ASUSE microdata remains
subject to MoSPI’s own terms of use.
