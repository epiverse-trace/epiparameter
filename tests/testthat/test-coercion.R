if (requireNamespace("epireview", quietly = TRUE)) {
  # suppress message about loading data
  ebola_data <- suppressMessages(
    epireview::load_epidata("ebola")
  )
  lassa_data <- suppressMessages(
    epireview::load_epidata("lassa")
  )
  nipah_data <- suppressWarnings(
    suppressMessages(
      epireview::load_epidata("nipah")
    )
  )
  zika_data <- suppressWarnings(
    suppressMessages(
      epireview::load_epidata("zika")
    )
  )
}

test_that("as_epiparameter works for ebola infectious period (issue #327 & #306)", {
  # {epireview} is not a dependency so only run if already on system
  skip_if_not_installed("epireview")
  ebola_params <- ebola_data$params
  ebola_infectiousness <- ebola_params[
    ebola_params$parameter_type == "Human delay - infectious period",
  ]
  ebola_infectiousness <- ebola_infectiousness[
    !is.na(ebola_infectiousness$distribution_type),
  ]
  # suppress warning and message about citation
  ebola_infectiousness_epiparameter <- suppressWarnings(
    suppressMessages(
      as_epiparameter(ebola_infectiousness)
    )
  )
  expect_s3_class(ebola_infectiousness_epiparameter, class = "epiparameter")
  # Lau 2017 has information to parameterise an exponential distribution
  expect_s3_class(
    ebola_infectiousness_epiparameter$prob_distribution,
    class = "distribution"
  )
  # populate mean summary statistics
  expect_true(all(!is.na(ebola_infectiousness_epiparameter$summary_stats[1:3])))
})

test_that("as_epiparameter captures reported intervals (issue #488)", {
  # {epireview} is not a dependency so only run if already on system
  skip_if_not_installed("epireview")
  ebola_params <- ebola_data$params
  # an entry reported as an interval (parameter_*_bound) rather than a point
  # estimate
  interval_row <- ebola_params[
    is.na(ebola_params$parameter_value) &
      !is.na(ebola_params$parameter_lower_bound) &
      !is.na(ebola_params$parameter_upper_bound),
  ][1, , drop = FALSE]
  # suppress warning and message about citation
  ep <- suppressWarnings(
    suppressMessages(
      as_epiparameter(interval_row)
    )
  )
  expect_s3_class(ep, class = "epiparameter")
  expect_identical(
    ep$summary_stats$reported_interval,
    c(interval_row$parameter_lower_bound, interval_row$parameter_upper_bound)
  )
})

test_that("as_epiparameter has no reported interval when bounds are absent", {
  # {epireview} is not a dependency so only run if already on system
  skip_if_not_installed("epireview")
  lassa_params <- lassa_data$params
  lassa_incub <- lassa_params[
    which(lassa_params$article_label == "Akhmetzhanov 2019" &
            lassa_params$parameter_type == "Human delay - incubation period"),
  ]
  ep <- suppressWarnings(
    suppressMessages(
      as_epiparameter(lassa_incub)
    )
  )
  expect_identical(
    ep$summary_stats$reported_interval,
    c(NA_real_, NA_real_)
  )
})

test_that("as_epiparameter works for lassa incubation period (issue #306)", {
  # {epireview} is not a dependency so only run if already on system
  skip_if_not_installed("epireview")
  lassa_params <- lassa_data$params
  lassa_incub <- lassa_params[
    which(lassa_params$article_label == "Akhmetzhanov 2019" &
            lassa_params$parameter_type == "Human delay - incubation period"),
  ]
  # suppress warning and message about citation
  lassa_incub_epiparameter <- suppressWarnings(
    suppressMessages(
      as_epiparameter(lassa_incub)
    )
  )
  expect_s3_class(lassa_incub_epiparameter, class = "epiparameter")
  # Akhmetzhanov 2019 has information to parameterise a gamma distribution
  expect_s3_class(
    lassa_incub_epiparameter$prob_distribution,
    class = "distribution"
  )
  # populate mean and sd summary statistics without uncertainty
  expect_true(all(!is.na(lassa_incub_epiparameter$summary_stats[c("mean", "sd")])))
})

test_that("as_epiparameter works for nipah serial interval (issue #526)", {
  # {epireview} is not a dependency so only run if already on system
  skip_if_not_installed("epireview")
  nipah_params <- nipah_data$params
  nipah_si <- nipah_params[
    which(
      nipah_params$parameter_type == "Human delay - serial interval" &
        nipah_params$distribution_type == "Gamma"
    ),
  ]
  # suppress warning and message about citation
  nipah_si_epiparameter <- suppressWarnings(
    suppressMessages(
      as_epiparameter(nipah_si)
    )
  )
  expect_s3_class(nipah_si_epiparameter, class = "epiparameter")
  expect_identical(nipah_si_epiparameter$disease, "Nipah Virus Infection")
  expect_identical(nipah_si_epiparameter$pathogen, "Nipah virus")
  expect_true(is_parameterised(nipah_si_epiparameter))
  expect_identical(family(nipah_si_epiparameter), "gamma")
})

test_that("as_epiparameter works for zika incubation period (issue #526)", {
  # {epireview} is not a dependency so only run if already on system
  skip_if_not_installed("epireview")
  zika_params <- zika_data$params
  zika_articles <- zika_data$articles
  # {epireview} Zika parameters have no pathogen column, take it from articles
  zika_params$pathogen <- zika_articles$pathogen[
    match(zika_params$id, zika_articles$id)
  ]
  zika_incub <- zika_params[
    which(
      zika_params$parameter_type == "Human delay - incubation period" &
        zika_params$article_label == "Sharma 2019 (1)"
    ),
  ]
  # suppress warning and message about citation
  zika_incub_epiparameter <- suppressWarnings(
    suppressMessages(
      as_epiparameter(zika_incub)
    )
  )
  expect_s3_class(zika_incub_epiparameter, class = "epiparameter")
  expect_identical(zika_incub_epiparameter$disease, "Zika Virus Disease")
  expect_identical(zika_incub_epiparameter$pathogen, "Zika virus")
  expect_identical(
    zika_incub_epiparameter$summary_stats$mean,
    zika_incub$parameter_value
  )
})

test_that("as_epiparameter works for ebola serial interval (issue #303)", {
  # {epireview} is not a dependency so only run if already on system
  skip_if_not_installed("epireview")
  ebola_params <- ebola_data$params
  ebola_serial <- ebola_params[
    which(ebola_params$parameter_type == "Human delay - serial interval" &
            ebola_params$distribution_type == "Gamma" &
            ebola_params$article_label == "Chan 2020"),
  ]
  # suppress warning and message about citation
  ebola_serial_epiparameter <- suppressWarnings(
    suppressMessages(
      as_epiparameter(ebola_serial)
    )
  )
  expect_s3_class(ebola_serial_epiparameter, class = "epiparameter")
  # Chan 2020 has information to parameterise a gamma distribution
  expect_s3_class(
    ebola_serial_epiparameter$prob_distribution,
    class = "distribution"
  )
  # populate mean and sd summary statistics without uncertainty
  expect_true(all(!is.na(ebola_serial_epiparameter$summary_stats[c("mean", "sd")])))
})

test_that("as_epiparameter works for ebola SI assumed prob_dist (issue #310)", {
  # {epireview} is not a dependency so only run if already on system
  skip_if_not_installed("epireview")
  ebola_params <- ebola_data$params
  ebola_serial <- ebola_params[
    which(
      grepl(pattern = "Faye", x = ebola_params$article_label) &
        grepl(pattern = "serial", ebola_params$parameter_type)
    ),
  ]
  # suppress warning and message about citation
  ebola_serial_epiparameter <- suppressWarnings(
    suppressMessages(
      as_epiparameter(ebola_serial, prob_distribution = "gamma")
    )
  )
  expect_s3_class(ebola_serial_epiparameter, class = "epiparameter")
  # Faye 2015 parameterise an assumed gamma distribution
  expect_s3_class(
    ebola_serial_epiparameter$prob_distribution,
    class = "distribution"
  )
  # populate mean and sd summary statistics without uncertainty
  expect_true(all(!is.na(ebola_serial_epiparameter$summary_stats[c("mean", "sd")])))
})

test_that("as_epiparameter works for lassa incubation overwritten prob_dist", {
  # {epireview} is not a dependency so only run if already on system
  skip_if_not_installed("epireview")
  lassa_params <- lassa_data$params
  lassa_incub <- lassa_params[
    which(lassa_params$article_label == "Akhmetzhanov 2019" &
            lassa_params$parameter_type == "Human delay - incubation period"),
  ]
  # suppress warning and message about citation
  lassa_incub_epiparameter <- suppressWarnings(
    suppressMessages(
      as_epiparameter(lassa_incub, prob_distribution = "lnorm")
    )
  )
  expect_s3_class(lassa_incub_epiparameter, class = "epiparameter")
  # Akhmetzhanov 2019 has information to parameterise a gamma distribution
  expect_s3_class(
    lassa_incub_epiparameter$prob_distribution,
    class = "distribution"
  )
  expect_identical(family(lassa_incub_epiparameter), "lnorm")
  expect_true(is_parameterised(lassa_incub_epiparameter))
  # populate mean and sd summary statistics without uncertainty
  expect_true(all(!is.na(lassa_incub_epiparameter$summary_stats[c("mean", "sd")])))
})

test_that("as_epiparameter works for overwritten prob_dist with same parameters", {
  # {epireview} is not a dependency so only run if already on system
  skip_if_not_installed("epireview")
  ebola_params <- ebola_data$params
  ebola_si <- ebola_params[
    which(
      ebola_params$distribution_par1_type == "Shape" &
        ebola_params$article_label == "Fallah 2015 (1)"
    ),
  ]
  # suppress warning and message about citation
  ebola_si_gamma <- suppressWarnings(
    suppressMessages(
      as_epiparameter(ebola_si)
    )
  )
  ebola_si_weibull <- suppressWarnings(
    suppressMessages(
      as_epiparameter(ebola_si, prob_distribution = "weibull")
    )
  )
  expect_s3_class(ebola_si_gamma, class = "epiparameter")
  expect_s3_class(ebola_si_weibull, class = "epiparameter")
  expect_true(is_parameterised(ebola_si_gamma))
  expect_true(is_parameterised(ebola_si_weibull))
  expect_identical(family(ebola_si_gamma), "gamma")
  expect_identical(family(ebola_si_weibull), "weibull")
})

test_that("as_epiparameter fails as expected with overwritten prob_dist", {
  # {epireview} is not a dependency so only run if already on system
  skip_if_not_installed("epireview")
  ebola_params <- ebola_data$params
  ebola_si <- ebola_params[
    which(
      ebola_params$distribution_par1_type == "Shape" &
        ebola_params$article_label == "Fallah 2015 (1)"
    ),
  ]
  expect_error(
    suppressWarnings(
      suppressMessages(
         as_epiparameter(ebola_si, prob_distribution = "lnorm")
      )
    ),
    regexp = "Incorrect parameters provided for probability distribution."
  )
})
