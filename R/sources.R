#' Official MoSPI sources for each supported survey year
#'
#' The unit-level data are published by the Ministry of Statistics and Programme
#' Implementation (MoSPI) on its microdata portal. Downloading needs a free account on
#' <https://microdata.gov.in> and acceptance of MoSPI's terms of use. The package does not
#' download or redistribute the data.
#'
#' @return A data frame with the survey year, the portal catalogue number, the catalogue page
#'   and the page from which the data files are downloaded.
#' @export
#' @examples
#' asuse_sources()
asuse_sources <- function() {
  ids <- c("2021-22" = 221, "2022-23" = 222, "2023-24" = 238)
  data.frame(
    year = names(ids),
    catalog_id = unname(ids),
    title = paste("Annual Survey of Unincorporated Sector Enterprises (ASUSE)", names(ids)),
    catalog_url = paste0("https://microdata.gov.in/NADA/index.php/catalog/", unname(ids)),
    download_url = paste0("https://microdata.gov.in/NADA/index.php/catalog/", unname(ids), "/get-microdata"),
    stringsAsFactors = FALSE
  )
}

#' Write synthetic files that mimic an official download
#'
#' Creates a small folder that looks like one survey year downloaded from the MoSPI portal:
#' one SPSS (`.sav`) file, one CSV file and a DDI metadata file. All values are randomly
#' generated. They are not derived from, and do not resemble, any real respondent. Use them to
#' try [asuse_import()], [asuse_build()] and [asuse_validate()] without downloading microdata.
#'
#' @param path Folder to create.
#' @param year Survey year to label the files with.
#' @param n Number of synthetic enterprises.
#' @param seed Random seed.
#' @return `path`, invisibly.
#' @export
#' @examples
#' p <- asuse_example_files(tempfile("asuse-raw-"))
#' list.files(p)
asuse_example_files <- function(path = tempfile("asuse-raw-"), year = asuse::available_datasets[1], n = 200, seed = 1) {
  year <- match.arg(year, asuse::available_datasets)
  dir.create(path, recursive = TRUE, showWarnings = FALSE)
  set.seed(seed)

  spec <- list(
    example_enterprise = list(fsu = "First-stage sampling unit", ent_no = "Enterprise number in the FSU",
      state = "State or UT code", sector = "Sector", nic_code = "Activity (NIC-2008, 5-digit)",
      ownership = "Type of ownership", gva = "Gross value added (Rs)", mlt = "Multiplier"),
    example_workers = list(fsu = "First-stage sampling unit", ent_no = "Enterprise number in the FSU",
      worker_type = "Type of worker", male = "Male workers", female = "Female workers", mlt = "Multiplier"))
  f1 <- data.frame(fsu = 20000 + seq_len(n) %/% 6, ent_no = seq_len(n) %% 6 + 1,
    state = sprintf("%02d", sample(1:36, n, TRUE)),
    sector = haven::labelled(sample(1:2, n, TRUE), c(rural = 1, urban = 2), label = "Sector"),
    nic_code = sprintf("%05d", sample(c(10712, 14101, 47211, 56101, 96020), n, TRUE)),
    ownership = sample(1:4, n, TRUE), gva = round(stats::rlnorm(n, 11, 1)), mlt = round(stats::runif(n, 20, 3000), 2))
  f2 <- data.frame(fsu = rep(f1$fsu, each = 2), ent_no = rep(f1$ent_no, each = 2), worker_type = rep(1:2, n))
  f2$male <- sample(0:4, 2 * n, TRUE); f2$female <- sample(0:4, 2 * n, TRUE); f2$mlt <- rep(f1$mlt, each = 2)
  haven::write_sav(f1, file.path(path, paste0(names(spec)[1], ".sav")))
  utils::write.csv(f2, file.path(path, paste0(names(spec)[2], ".csv")), row.names = FALSE)
  var_xml <- function(d, fid) paste0(vapply(names(d), function(v) sprintf(
    "<var ID=\"%s_%s\" name=\"%s\" files=\"%s\"><labl>%s</labl></var>", fid, v, v, fid,
    if (is.null(spec[[fid]][[v]])) v else spec[[fid]][[v]]), ""), collapse = "\n")
  xml <- sprintf(paste0(
    "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<codeBook xmlns=\"ddi:codebook:2_5\">\n",
    "<stdyDscr><citation><titlStmt><titl>Synthetic example, Annual Survey of Unincorporated Sector Enterprises (ASUSE) %s</titl></titlStmt></citation></stdyDscr>\n",
    "<fileDscr ID=\"%s\"><fileTxt><fileName>%s</fileName><dimensns><caseQnty>%d</caseQnty></dimensns></fileTxt></fileDscr>\n",
    "<fileDscr ID=\"%s\"><fileTxt><fileName>%s</fileName><dimensns><caseQnty>%d</caseQnty></dimensns></fileTxt></fileDscr>\n",
    "<dataDscr>\n%s\n%s\n</dataDscr>\n</codeBook>\n"),
    year, names(spec)[1], names(spec)[1], nrow(f1), names(spec)[2], names(spec)[2], nrow(f2),
    var_xml(f1, names(spec)[1]), var_xml(f2, names(spec)[2]))
  writeLines(xml, file.path(path, "ddi.xml"))
  invisible(path)
}

#' Identifier columns of the synthetic example files
#'
#' For use with [asuse_validate()] on a database built from [asuse_example_files()].
#' @return A named list of identifier columns.
#' @export
#' @examples
#' asuse_example_ids()
asuse_example_ids <- function() list("example_enterprise" = c("fsu", "ent_no"), "example_workers" = c("fsu", "ent_no", "worker_type"))

#' Build a small synthetic database for demonstrations and tests
#'
#' Writes synthetic files for the first two supported survey years with
#' [asuse_example_files()] and imports them into a new database in a temporary directory.
#'
#' @param dir Database directory. Defaults to a new temporary directory.
#' @return `dir`, invisibly.
#' @export
#' @examples
#' db <- asuse_example_db()
#' con <- asuse_connect(db)
#' DBI::dbGetQuery(con, "SELECT year, \"table\", rows FROM _files")
#' DBI::dbDisconnect(con, shutdown = TRUE)
#' asuse_delete_dir(db)
asuse_example_db <- function(dir = tempfile("asuse-db-")) {
  raw <- tempfile("asuse-raw-")
  on.exit(unlink(raw, recursive = TRUE), add = TRUE)
  yrs <- utils::head(asuse::available_datasets, 2)
  for (i in seq_along(yrs)) asuse_example_files(file.path(raw, gsub("-", "", yrs[i])), year = yrs[i], seed = i)
  suppressMessages(asuse_build(raw, years = yrs, dir = dir, validate = FALSE))
  invisible(dir)
}
