#' Reads in parameter library from ***grEPI*** and formats data to
#' <epiparameter>
#'
#' @inheritParams epiparameter_db
#'
#' @return `<multi_epiparameter>` object (i.e. a list of `<epiparameter>` with
#' nicer printing)
#' @keywords internal
#' @noRd
.read_grepi <- function(disease, # nolint: cyclocomp_linter.
                        pathogen,
                        epi_name,
                        author,
                        subset,
                        single_epiparameter,
                        verbose,
                        base_url = "https://collaboratory.who.int/grepi/api/EpiParameterEstimates") { # nolint: line_length_linter.

  if (!is.null(author)) {
    warning(
      "Subsetting the grEPI database by `author` is not yet implemented. \n",
      "Returning all studies that match disease/pathogen and epidemiological ", # nolint: nonportable_path_linter, line_length_linter.
      "parameter",
      call. = FALSE
    )
  }
  if (!is.null(subset)) {
    warning(
      "Subsetting the grEPI database using `subset` is not yet implemented. \n",
      "Returning all studies that match disease/pathogen and epidemiological ", # nolint: nonportable_path_linter, line_length_linter.
      "parameter",
      call. = FALSE
    )
  }
  if (single_epiparameter) {
    warning(
      "`single_epiparameter` is not yet implemented for the grEPI database. \n",
      "Returning all studies that match disease/pathogen and epidemiological ", # nolint: nonportable_path_linter, line_length_linter.
      "parameter",
      call. = FALSE
    )
  }

  req <- httr2::request(base_url)
  if (!identical(disease, "all")) {
    req <- httr2::req_url_query(req, disease = disease)
  }
  if (!identical(pathogen, "all")) {
    req <- httr2::req_url_query(req, pathogen_species = pathogen)
  }

  if (verbose) {
    message("Loading epidemiological parameters from grEPI...")
  }
  resp <- tryCatch(
    httr2::req_perform(req),
    error = function(cnd) {
      warning(
        "Could not reach the grEPI API: ", conditionMessage(cnd),
        call. = FALSE
      )
      NULL
    }
  )
  if (is.null(resp)) {
    stop(
      "No grEPI entries could be converted to <epiparameter> objects.",
      call. = FALSE
    )
  }
  grepi_params <- httr2::resp_body_json(resp, simplifyVector = TRUE)
  if (!is.data.frame(grepi_params) || nrow(grepi_params) == 0L) {
    stop(
      "No grEPI entries could be converted to <epiparameter> objects.",
      call. = FALSE
    )
  }

  # epi_name is filtered locally: the grEPI API ignores the
  # parameter_type query parameter
  # matched case-insensitively against either the
  # broad Estimate_Type category (e.g. "Human Delay") or the specific Subtype
  # (e.g. "Incubation period").
  if (!identical(epi_name, "all")) {
    en <- .clean_string(epi_name)
    grepi_types <- c(
      tolower(grepi_params$parameter_type),
      tolower(grepi_params$parameter_subtype)
    )
    tryCatch(
      {
        en <- match.arg(
          arg = en,
          choices = unique(grepi_types),
          several.ok = FALSE
        )
      },
      error = function(cnd) {
        msg <- character(0)
        if (disease  != "all") msg <- c(msg, cli::style_bold(disease))
        if (pathogen != "all") msg <- c(msg, cli::style_bold(pathogen))
        msg_str <- paste(msg, collapse = " & ")

        if (epi_name != "all" && length(msg) > 0L) {
          stop(
            cli::style_bold(epi_name), " not available for ",
            msg_str, " in the grEPI database. \n Please check the spelling of ",
            "the disease/pathogen and epiparameter name.", # nolint: nonportable_path_linter, line_length_linter.
            "\n", cli::symbol$info, " If the epidemiological parameter name ",
            "partially matches multiple \n parameter types in the grEPI ",
            "database please specify the full name.",
            call. = FALSE
          )
        } else if (epi_name != "all") {
          stop(
            cli::style_bold(epi_name),
            " not available in the database grEPI. \n Please ",
            "check the spelling of the epiparameter name.",
            "\n", cli::symbol$info, " If the epidemiological parameter name ",
            "partially matches multiple \n parameter types in the grEPI ",
            "database please specify the full name.",
            call. = FALSE
          )
        } else {
          stop(
            msg_str, " not found as a disease/pathogen in the grEPI database. ", # nolint: nonportable_path_linter, line_length_linter.
            "\n Please check the spelling of the disease/pathogen name.",
            call. = FALSE
          )
        }
      }
    )
    keep <- tolower(grepi_params$parameter_type) == en |
            tolower(grepi_params$parameter_subtype) == en
    keep[is.na(keep)] <- FALSE
    grepi_params <- grepi_params[keep, , drop = FALSE]
    if (nrow(grepi_params) == 0L) {
      stop(
        "No grEPI entries could be converted to <epiparameter> objects.",
        call. = FALSE
      )
    }
  }
  ep_list <- lapply(
    seq_len(nrow(grepi_params)),
    function(i) .grepi_to_epiparameter(grepi_params[i, , drop = FALSE])
  )
  ep_list <- Filter(Negate(is.null), ep_list)
  if (length(ep_list) == 0L) {
    stop(
      "No grEPI entries could be converted to <epiparameter> objects.",
      call. = FALSE
    )
  }
  structure(ep_list, class = "multi_epiparameter")
}

#' Convert `<data.frame>` from \pkg{grEPI} to `<epiparameter>`
#'
#' @param x A `<data.frame>`.
#' @param ... [dots] Extra arguments to pass to [epiparameter()].
#'
#' @inherit epiparameter return
#' @keywords internal
#' @noRd
.grepi_to_epiparameter <- function(x, ...) { # nolint: cyclocomp_linter.

  # parameterised-distribution support for 2-parameter families. To add a new
  # family, extend dist_lookup; the rest of the branch is family-agnostic.
  dist_lookup <- c(Weibull = "weibull", Gamma = "gamma",
                   "Log-normal" = "lnorm", Normal = "norm",
                   "Negative binomial" = "nbinom", Poisson = "pois")
  dist_raw <- x$distribution_type
  has_dist <- !is.null(dist_raw) && !is.na(dist_raw) &&
              dist_raw %in% names(dist_lookup)
  dist <- if (has_dist) unname(dist_lookup[[dist_raw]]) else NA_character_
  # nolint start: commented_code_linter.
  # availability is determined from the parameter values,
  # length is checked as the fields are absent for most records
  # `[[` is used rather than `$` to avoid partial matching `*_Value` to
  # `*_Value_Type`
  # nolint end
  param1 <- x[["epiParameter_Distribution_Parameter1_Value"]]
  param2 <- x[["epiParameter_Distribution_Parameter2_Value"]]
  params_available <-
    length(param1) == 1L && is.numeric(param1) && !is.na(param1) &&
    length(param2) == 1L && is.numeric(param2) && !is.na(param2)
  # a range-only record has both bounds but no point value
  range_bounds <- .grepi_bounds(x, "estimate_value")
  has_range <- !anyNA(range_bounds)
  # extra text appended to the <epiparameter> notes
  value_type_note <- ""
  if (has_dist && params_available) {
    prob_distribution_params <- stats::setNames(
      c(param1, param2),
      tolower(c(x$epiParameter_Distribution_Parameter1_Value_Type,
                x$epiParameter_Distribution_Parameter2_Value_Type))
    )
    # lnorm in grEPI is sometimes parameterised as (mean, variance);
    # convert to the canonical (meanlog, sdlog) via the package's converter.
    if (dist == "lnorm" &&
        setequal(names(prob_distribution_params), c("mean", "variance"))) {
      prob_distribution_params <- unlist(convert_summary_stats_to_params(
        "lnorm",
        mean = prob_distribution_params[["mean"]],
        var = prob_distribution_params[["variance"]]
      ))
    }
    # Some entries (e.g. Lassa Gamma) declare a parametric family but report
    # the values as summary statistics (mean + SD) rather than the
    # distribution's canonical parameters. Carry the values forward as
    # summary stats and keep `prob_distribution` as the family name only.
    # grEPI labels the standard deviation paired with a mean as "Mean sd"
    sd_alias <- c("sd", "standard deviation (sd)", "mean sd")
    pp_names <- names(prob_distribution_params)
    # the mean and standard deviation are the canonical parameters of the
    # normal distribution, so they are kept as parameters rather than being
    # carried forward as summary statistics
    if (identical(dist, "norm")) {
      names(prob_distribution_params)[pp_names %in% sd_alias] <- "sd"
      pp_names <- names(prob_distribution_params)
    }
    is_mean_sd <- !identical(dist, "norm") &&
      length(pp_names) == 2L &&
      "mean" %in% pp_names &&
      any(sd_alias %in% pp_names)
    if (is_mean_sd) {
      mean_val <- unname(prob_distribution_params[["mean"]])
      sd_val <- unname(
        prob_distribution_params[pp_names %in% sd_alias][[1]]
      )
      prob_distribution <- create_prob_distribution(prob_distribution = dist)
      uncertainty <- list(uncertainty = create_uncertainty())
      summary_stats <- create_summary_stats(mean = mean_val, sd = sd_val)
    } else {
      prob_distribution <- create_prob_distribution(
        prob_distribution = dist,
        prob_distribution_params = prob_distribution_params,
        discretise = isTRUE(x$epi_Parameter_Method_Inference_DataIsDiscretised)
      )
      uncertainty <- stats::setNames(
        lapply(seq_along(prob_distribution_params),
               function(.) create_uncertainty()),
        names(prob_distribution_params)
      )
      summary_stats <- create_summary_stats()
    }
  } else if (isTRUE(!is.na(.grepi_field(x, "estimate_value_point")))) {
    # Entry without canonical distribution parameters: encode the typed point
    # value as a summary stat rather than fabricating a degenerate distribution.
    # If the family was declared (e.g. Mpox Log-normal with no shape/scale)
    # carry its name forward so the prob_distribution slot still records it.
    # A point estimate is identified by the presence of a point value, as the
    # `epiParameter_Estimate_IsPoint` flag was removed in grEPI v3.0.7.
    prob_distribution <- create_prob_distribution(prob_distribution = dist)
    uncertainty <- list(uncertainty = create_uncertainty())
    # grEPI flags values stored as the reciprocal of the quantity they describe
    # with `*_is_inverse`, these are inverted back (1 / value)
    pv <- .grepi_invert(
      .grepi_field(x, "estimate_value_point"),
      .grepi_field(x, "estimate_value_point_is_inverse")
    )
    # Since grEPI v3.0.4 interval types (e.g. CI, IQR) are held apart from the
    # single value types (e.g. SD, SE), which carry no bounds.
    interval <- .grepi_interval(
      .grepi_field(x, "uncertainty_value_type_range"),
      .grepi_bounds(x, "uncertainty_value")
    )
    # a limit is only carried when both bounds are present
    is_ci <- identical(interval$type, "ci") && !anyNA(interval$limits)
    ci <- if (is_ci) interval$limits else c(NA_real_, NA_real_)
    ci_level <- if (is_ci) interval$level else NA_real_
    # IQR bounds are the 25th and 75th percentiles
    quantiles <- if (identical(interval$type, "iqr") && !anyNA(interval$limits))
      stats::setNames(interval$limits, c("0.25", "0.75"))
    else NA_real_
    # Range comes from either uncertainty_value_* (when the interval type is
    # Range) or from the parallel estimate_value_* bounds grEPI also carries.
    is_range <- identical(interval$type, "range") && !anyNA(interval$limits)
    range_src <- if (is_range) interval$limits
    else .grepi_bounds(x, "estimate_value")
    summary_stats <- switch(
      as.character(.grepi_field(x, "estimate_value_type")),
      Mean = create_summary_stats(
        mean = pv, mean_ci_limits = ci, mean_ci = ci_level
      ),
      Median = create_summary_stats(
        median = pv, median_ci_limits = ci, median_ci = ci_level
      ),
      "Standard deviation (SD)" = create_summary_stats(
        sd = pv, sd_ci_limits = ci, sd_ci = ci_level
      ),
      create_summary_stats()
    )
    summary_stats$quantiles <- quantiles
    summary_stats$range <- range_src
  } else if (has_range) {
    # Entry with a range but no point value: store the range as a reported
    # interval, which is kept as data only and not used for inference. As with
    # the point estimate above, the family is carried forward if declared.
    prob_distribution <- create_prob_distribution(prob_distribution = dist)
    uncertainty <- list(uncertainty = create_uncertainty())
    summary_stats <- create_summary_stats(reported_interval = range_bounds)
    # A reported interval does not record what it describes, so keep the
    # estimate value type in the notes when grEPI gives one.
    value_type <- as.character(.grepi_field(x, "estimate_value_type"))
    known_value_types <- c("Mean", "Median", "Standard deviation (SD)")
    if (isTRUE(value_type %in% known_value_types)) {
      value_type_note <- paste0(". Estimate value type: ", value_type, ".")
    }
  } else {
    warning("Skipping grEPI record ", x$grEPI_ID,
            ": unsupported distribution and neither a point estimate nor a ",
            "range",
            call. = FALSE)
    return(NULL)
  }

  # Drop empty (all-NA) summary_stats slots so format.epiparameter() doesn't
  # print uninformative "NA" lines, matching the epiparameterDB convention.
  summary_stats <- Filter(function(x) !all(is.na(x)), summary_stats)

  # format citation
  citation <- suppressMessages(
    create_citation(
      author = utils::as.person(x$article_Authors[[1]]),
      year = x$article_Publication_Year,
      title = x$article_Title,
      journal = x$literature_Source_Name,
      doi = if (identical(x$article_Unique_Identifier_Type,
                          "Digital Object Identifier (DOI)")) {
        x$article_Unique_Identifier
      } else {
        NA_character_
      }
    )
  )

  # format epi_name
  subtype <- x$parameter_subtype
  subtype[is.na(subtype)] <- ""
  if (subtype == "Other") {
    subtype <- paste(x$delay_event_start, "to", x$delay_event_end)
  }
  epi_name <- trimws(paste(subtype, x$parameter_type))

  # handle entries missing Country info
  areas <- .grepi_field(x, "population_country_territory_area")
  region <- if (length(areas) > 0L) {
    areas[[1]][["population_country_territory_area_name"]] %||%
      areas[[1]][["country_Name"]]
  }
  # a record can list several countries, all of which are kept
  if (length(region) == 0L) {
    region <- NA_character_
  }

  # grEPI mixes numeric sample sizes with the sentinel string "Unspecified"
  # in this field, which coerces the whole API response column to character
  # on ingestion. Recover the numeric value here, treating non-numeric text
  # (e.g. "Unspecified") as unspecified (NA) rather than failing to parse.
  sample_size <- .grepi_field(x, "population_sample_size")
  if (!is.null(sample_size)) {
    sample_size <- suppressWarnings(as.numeric(sample_size))
  }

  # grEPI now reports censoring/truncation as separate Left/Right/Interval
  # flags rather than a single boolean. epiparameter only tracks whether
  # data was censored at all (any of the three), and truncation on the
  # right specifically, so left-truncation has no home in method_assess.
  censored_flags <- c(
    x$epi_Parameter_Method_Inference_DataIsCensored_Left %||% NA,
    x$epi_Parameter_Method_Inference_DataIsCensored_Right %||% NA,
    x$epi_Parameter_Method_Inference_DataIsCensored_Interval %||% NA
  )
  censored <- if (all(is.na(censored_flags))) {
    NA
  } else {
    any(censored_flags, na.rm = TRUE)
  }

  # return <epiparameter>
  epiparameter(
    disease = x$disease,
    pathogen = x$pathogen_species,
    epi_name = epi_name,
    prob_distribution = prob_distribution,
    uncertainty = uncertainty,
    summary_stats = summary_stats,
    citation = citation,
    metadata = create_metadata(
      units = x$estimate_unit,
      sample_size = sample_size,
      inference_method = x$inference_method,
      region = region
    ),
    method_assess = create_method_assess(
      censored = censored,
      right_truncated = x$epi_Parameter_Method_Inference_DataIsTruncated_Right %||% NA, # nolint: line_length_linter.
      phase_bias_adjusted = x$epi_Parameter_Method_Inference_DataIsBiasAdjusted
    ),
    notes = paste0(
      "Loaded from the ", x$epi_Parameter_DataSource_Name, " (",
      x$epi_Parameter_DataSource_Location, "). ",
      "The data was extracted by",
      x$epi_Parameter_Data_ExtractedBy_OrganizationGroup_Name, ". ",
      x$epi_Parameter_DataSource_Primary_Import_Comment, ": ",
      x$epi_Parameter_DataSource_Primary_ImportedFrom_Project,
      value_type_note
    ),
    auto_calc_params = FALSE
  )
}

#' Invert a \pkg{grEPI} value flagged as an inverse value
#'
#' grEPI stores some values (e.g. a rate reported for a delay) as the
#' reciprocal of the quantity they describe and flags them with a
#' `*_is_inverse` property. The units (`estimate_unit`) are not adjusted.
#'
#' @param value A `numeric` value.
#' @param is_inverse A `logical` flag, `TRUE` if `value` is an inverse value.
#' Missing or absent (`NULL`) flags are treated as `FALSE`.
#'
#' @return A `numeric`, `1 / value` if `is_inverse` is `TRUE`, otherwise
#' `value`. A value that cannot be inverted (zero) is returned as `NA`.
#' @keywords internal
#' @noRd
.grepi_invert <- function(value, is_inverse) {
  if (!isTRUE(is_inverse)) {
    return(value)
  }
  inverted <- 1 / value
  inverted[!is.finite(inverted)] <- NA_real_
  inverted
}

#' Read a property from a \pkg{grEPI} record, by its v3.0.8 name
#'
#' grEPI v3.0.8 renamed the properties listed in `.grepi_legacy_names`, and
#' removed the old names. Production serves the old names until the v3.0.8
#' release, so a property absent under its new name is read under its old name.
#' Remove the fallback, and `.grepi_legacy_names`, once v3.0.8 is in production.
#'
#' @param x A single-row `<data.frame>` or `list` from \pkg{grEPI}.
#' @param name A `character` string, the v3.0.8 property name.
#'
#' @return The value of the property, or `NULL` if absent under both names.
#' `[[` is used rather than `$` to avoid partial matching.
#' @keywords internal
#' @noRd
.grepi_field <- function(x, name) {
  x[[name]] %||% x[[unname(.grepi_legacy_names[name])]]
}

#' grEPI v3.0.8 property names and the v3.0.7 names they replace
#' @keywords internal
#' @noRd
.grepi_legacy_names <- c(
  estimate_value_type = "epiParameter_Estimate_Value_Type",
  estimate_value_point = "epiParameter_Estimate_Point_Value",
  estimate_value_point_is_inverse =
    "epiParameter_Estimate_PointIsInverseValue",
  estimate_value_lower_bound =
    "epiParameter_Estimate_Range_Lower_Bound_Value",
  estimate_value_lower_bound_is_inverse =
    "epiParameter_Estimate_Range_Lower_Bound_IsInverseValue",
  estimate_value_upper_bound =
    "epiParameter_Estimate_Range_Upper_Bound_Value",
  estimate_value_upper_bound_is_inverse =
    "epiParameter_Estimate_Range_Upper_Bound_IsInverseValue",
  uncertainty_value_type_single = "epiParameter_Uncertainty_Value_Type",
  uncertainty_value_type_range = "epiParameter_Uncertainty_Value_Type_Range",
  uncertainty_value_lower_bound =
    "epiParameter_Uncertainty_Range_Lower_Bound_Value",
  uncertainty_value_lower_bound_is_inverse =
    "epiParameter_Uncertainty_Range_Lower_Bound_IsInverseValue",
  uncertainty_value_upper_bound =
    "epiParameter_Uncertainty_Range_Upper_Bound_Value",
  uncertainty_value_upper_bound_is_inverse =
    "epiParameter_Uncertainty_Range_Upper_Bound_IsInverseValue",
  population_sample_size = "epi_Parameter_Population_Sample_Size",
  population_country_territory_area = "epi_Parameter_Population_Country_list"
)

#' Classify the interval type of a \pkg{grEPI} record
#'
#' Labels are matched on the leading abbreviation (or the spelled-out name),
#' case-insensitively, as casing and spacing in the labels are inconsistent
#' (e.g. `"CI 95% (Confidence interval)"`, `"HPDI  95% (...)"`). The level is
#' parsed from the label, e.g. `95` from `"CRI 95% (Credible interval)"`.
#'
#' @param label A `character` string, `uncertainty_value_type_range`.
#' @param limits A `numeric` vector of length two, the interval bounds.
#'
#' @return A `list` with the interval `type` (`"ci"` for confidence, credible
#' and highest posterior density intervals, `"iqr"`, `"range"` or `"unknown"`),
#' the `level` (percent, `NA` if not given) and the `limits`.
#' @keywords internal
#' @noRd
.grepi_interval <- function(label, limits) {
  label <- if (length(label) == 1L && !is.na(label)) {
    trimws(as.character(label))
  } else {
    ""
  }
  lower <- tolower(label)
  type <- if (grepl("^(ci|cri|hpdi)\\b|confidence|credible|highest posterior",
                    lower)) {
    "ci"
  } else if (grepl("^iqr\\b|interquartile", lower)) {
    "iqr"
  } else if (grepl("^range\\b", lower)) {
    "range"
  } else {
    "unknown"
  }
  level <- NA_real_
  if (identical(type, "ci")) {
    pct <- regmatches(label, regexpr("[0-9]+(\\.[0-9]+)?\\s*%", label))
    if (length(pct) == 1L) {
      level <- as.numeric(sub("\\s*%", "", pct))
    }
  }
  list(type = type, level = level, limits = limits)
}

#' Read the lower and upper bounds of a \pkg{grEPI} range
#'
#' Each bound is inverted if flagged as an inverse value by grEPI. The bounds
#' are then ordered, as inverting reverses their order and grEPI does not
#' always enter the lower bound first.
#'
#' @param x A single-row `<data.frame>` from \pkg{grEPI}.
#' @param prefix A `character` string of the property name up to the bound
#' side, `"estimate_value"` or `"uncertainty_value"`, e.g.
#' `"estimate_value"` reads `estimate_value_lower_bound` and its
#' `estimate_value_lower_bound_is_inverse` flag.
#'
#' @return A `numeric` vector of length two, the lower and upper bounds
#' (`NA` for bounds that are absent).
#' @keywords internal
#' @noRd
.grepi_bounds <- function(x, prefix) {
  bounds <- vapply(
    c("lower", "upper"),
    function(side) {
      name <- paste0(prefix, "_", side, "_bound")
      value <- .grepi_field(x, name) %||% NA_real_
      is_inverse <- .grepi_field(x, paste0(name, "_is_inverse"))
      .grepi_invert(value, is_inverse)
    },
    FUN.VALUE = numeric(1)
  )
  if (!anyNA(bounds)) {
    bounds <- range(bounds)
  }
  unname(bounds)
}
