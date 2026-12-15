# These tests drive install() and update() past the study-library guard,
# which test-study-library.R covers; for the whole file, as if in a study.
local_mocked_bindings(require_study_library = function(...) invisible(""))

test_that("install_members passes every spec to pak in a single call", {
  calls <- list()
  local_mocked_bindings(
    pak_install = function(specs) {
      calls[[length(calls) + 1L]] <<- specs
      invisible(specs)
    }
  )

  install_members(c("hvtiRutilities", "TemporalHazard"))

  expect_length(calls, 1L)
  expect_identical(
    calls[[1]],
    c("ehrlinger/hvtiRutilities", "ehrlinger/TemporalHazard")
  )
})

test_that("install_members refuses to overwrite a loaded member", {
  local_mocked_bindings(
    pak_install = function(specs) stop("must not install"),
    check_loaded = function(targets, loaded = loadedNamespaces()) "hvtiPlotR"
  )

  expect_error(
    install_members(c("hvtiPlotR", "hvtiRtables")),
    "already loaded"
  )
})

test_that("force overrides the loaded-namespace guard", {
  local_mocked_bindings(
    pak_install = function(specs) invisible(specs),
    check_loaded = function(targets, loaded = loadedNamespaces()) "hvtiPlotR"
  )

  expect_no_error(install_members("hvtiPlotR", force = TRUE))
})

test_that("install_members does nothing when there is nothing to install", {
  local_mocked_bindings(
    pak_install = function(specs) stop("must not install")
  )

  expect_message(install_members(character(0)), "up to date")
})

test_that("install targets every member", {
  captured <- NULL
  local_mocked_bindings(
    pak_install = function(specs) {
      captured <<- specs
      invisible(specs)
    },
    check_loaded = function(targets, loaded = loadedNamespaces()) character(0)
  )

  install()

  expect_identical(captured, members()$repo)
})

test_that("update targets only missing and stale members", {
  captured <- NULL
  local_mocked_bindings(
    installed_version = function(pkg) {
      if (pkg == "hvtiPlotR") return(NA_character_)
      if (pkg == "hvtiRtables") return("0.9.0")
      "1.0.0"
    },
    remote_version = function(repo, ref = "main") "1.0.0",
    pak_install = function(specs) {
      captured <<- specs
      invisible(specs)
    },
    check_loaded = function(targets, loaded = loadedNamespaces()) character(0)
  )

  update()

  expect_setequal(
    captured,
    c("ehrlinger/hvtiPlotR", "ehrlinger/hvtiRtables")
  )
})

test_that("update installs a same-version older commit in one pak call", {
  old_sha <- "1111111111111111111111111111111111111111"
  current_sha <- "2222222222222222222222222222222222222222"
  calls <- list()
  local_mocked_bindings(
    installed_version = function(pkg) {
      if (pkg == "hvtiRtables") {
        return(structure("1.0.0", remote_sha = old_sha))
      }
      "1.0.0"
    },
    remote_version = function(repo, ref = "main") "1.0.0",
    remote_commit = function(repo, ref = "main") current_sha,
    pak_install = function(specs) {
      calls[[length(calls) + 1L]] <<- specs
      invisible(specs)
    },
    check_loaded = function(targets, loaded = loadedNamespaces()) character(0)
  )

  update()

  expect_length(calls, 1L)
  expect_identical(calls[[1L]], "ehrlinger/hvtiRtables")
})

test_that("update installs nothing when everything is current", {
  local_mocked_bindings(
    installed_version = function(pkg) "1.0.0",
    remote_version = function(repo, ref = "main") "1.0.0",
    pak_install = function(specs) stop("must not install")
  )

  expect_message(update(), "up to date")
})

test_that("update warns with blocked metadata when a target is loaded", {
  pak_calls <- list()
  local_mocked_bindings(
    installed_version = function(pkg) {
      if (pkg == "hvtiRutilities") "0.9.0" else "1.0.0"
    },
    remote_version = function(repo, ref = "main") "1.0.0",
    check_loaded = function(targets, loaded = loadedNamespaces()) {
      intersect(targets, "hvtiRutilities")
    },
    pak_install = function(specs) {
      pak_calls[[length(pak_calls) + 1L]] <<- specs
      invisible(specs)
    }
  )

  expect_warning(
    result <- update(force = FALSE),
    "hvtiRutilities.*already loaded.*Restart R.*attaches it.*force = TRUE"
  )
  expect_type(result, "character")
  expect_length(result, 0L)
  expect_identical(attr(result, "blocked"), "hvtiRutilities")
  expect_length(pak_calls, 0L)
})

test_that("update says it installed nothing even when warnings are lost", {
  local_mocked_bindings(
    installed_version = function(pkg) {
      if (pkg == "hvtiRutilities") "0.9.0" else "1.0.0"
    },
    remote_version = function(repo, ref = "main") "1.0.0",
    check_loaded = function(targets, loaded = loadedNamespaces()) {
      intersect(targets, "hvtiRutilities")
    },
    pak_install = function(specs) stop("must not install")
  )

  msgs <- character(0)
  withCallingHandlers(
    suppressWarnings(update(force = FALSE)),
    message = function(m) {
      msgs <<- c(msgs, conditionMessage(m))
      invokeRestart("muffleMessage")
    }
  )

  expect_true(any(grepl("Nothing installed.*hvtiRutilities.*loaded", msgs)))
})

test_that("update can be forced through its loaded-member guard", {
  calls <- list()
  local_mocked_bindings(
    installed_version = function(pkg) {
      if (pkg == "hvtiRutilities") "0.9.0" else "1.0.0"
    },
    remote_version = function(repo, ref = "main") "1.0.0",
    check_loaded = function(targets, loaded = loadedNamespaces()) {
      intersect(targets, "hvtiRutilities")
    },
    pak_install = function(specs) {
      calls[[length(calls) + 1L]] <<- specs
      invisible(specs)
    }
  )

  update(force = TRUE)

  expect_length(calls, 1L)
  expect_identical(calls[[1L]], "ehrlinger/hvtiRutilities")
})

test_that("update forces past the guard by default except on Windows", {
  expect_identical(
    formals(update)$force,
    quote(.Platform$OS.type != "windows")
  )
})

test_that("update installs over a loaded member by default off Windows", {
  skip_on_os("windows")
  calls <- list()
  local_mocked_bindings(
    installed_version = function(pkg) {
      if (pkg == "hvtiRutilities") "0.9.0" else "1.0.0"
    },
    remote_version = function(repo, ref = "main") "1.0.0",
    check_loaded = function(targets, loaded = loadedNamespaces()) {
      intersect(targets, "hvtiRutilities")
    },
    pak_install = function(specs) {
      calls[[length(calls) + 1L]] <<- specs
      invisible(specs)
    }
  )

  expect_message(update(), "Restart R.*hvtiRutilities")
  expect_length(calls, 1L)
})

test_that("a forced install over a loaded member says to restart R", {
  local_mocked_bindings(
    pak_install = function(specs) invisible(specs),
    check_loaded = function(targets, loaded = loadedNamespaces()) "hvtiPlotR"
  )

  expect_message(
    install_members("hvtiPlotR", force = TRUE),
    "Restart R.*hvtiPlotR.*old version"
  )
})

test_that("a loaded co-resolved dependency is reported as required", {
  local_mocked_bindings(
    installed_version = function(pkg) {
      if (pkg == "hvtiRlifetables") "0.9.0" else "1.0.0"
    },
    remote_version = function(repo, ref = "main") "1.0.0",
    check_loaded = function(targets, loaded = loadedNamespaces()) {
      intersect(targets, "TemporalHazard")
    },
    pak_install = function(specs) stop("must not install")
  )

  expect_warning(
    result <- update(force = FALSE),
    "Cannot install required TemporalHazard.*already loaded"
  )
  expect_identical(attr(result, "blocked"), "TemporalHazard")
})

test_that("update does not call members current when GitHub is unreachable", {
  local_mocked_bindings(
    installed_version = function(pkg) "1.0.0",
    remote_version = function(repo, ref = "main") NA_character_,
    pak_install = function(specs) stop("must not install")
  )

  msgs <- character(0)
  withCallingHandlers(
    suppressWarnings(update()),
    message = function(m) {
      msgs <<- c(msgs, conditionMessage(m))
      invokeRestart("muffleMessage")
    }
  )

  expect_true(any(grepl("could not be checked", msgs)))
  expect_false(any(grepl("up to date", msgs)))
})

test_that("update reports unchecked members alongside a real install", {
  captured <- NULL
  local_mocked_bindings(
    installed_version = function(pkg) {
      if (pkg == "hvtiRtables") return("0.9.0")
      "1.0.0"
    },
    remote_version = function(repo, ref = "main") {
      if (repo %in% c("ehrlinger/hvtiPlotR", "ehrlinger/hvtiRlifetables")) {
        return(NA_character_)
      }
      "1.0.0"
    },
    pak_install = function(specs) {
      captured <<- specs
      invisible(specs)
    },
    check_loaded = function(targets, loaded = loadedNamespaces()) character(0)
  )

  msgs <- character(0)
  withCallingHandlers(
    suppressWarnings(update()),
    message = function(m) {
      msgs <<- c(msgs, conditionMessage(m))
      invokeRestart("muffleMessage")
    }
  )

  # hvtiRtables is stale and gets installed...
  expect_identical(captured, "ehrlinger/hvtiRtables")
  # ...and the two members GitHub could not be reached for are still
  # reported, not silently dropped just because there was work to do.
  expect_true(any(grepl("2 members could not be checked", msgs)))
})

test_that("expand_targets pulls in an in-family dependency", {
  expect_identical(
    expand_targets("hvtiRlifetables"),
    c("hvtiRlifetables", "TemporalHazard")
  )
  expect_identical(
    expand_targets("hvtiRdatabuild"),
    c("hvtiRutilities", "hvtiRdatabuild")
  )
  expect_identical(
    expand_targets("hvtiRtemplates"),
    c("hvtiRutilities", "hvtiRtemplates", "TemporalHazard")
  )
})

test_that("expand_targets leaves a target set with no in-family deps alone", {
  expect_identical(expand_targets("hvtiPlotR"), "hvtiPlotR")
  expect_identical(expand_targets(character(0)), character(0))
})

test_that("expand_targets does not duplicate a dependency already targeted", {
  out <- expand_targets(c("hvtiRlifetables", "TemporalHazard"))
  expect_identical(anyDuplicated(out), 0L)
  expect_setequal(out, c("hvtiRlifetables", "TemporalHazard"))
})

test_that("expand_targets returns registry order regardless of input order", {
  expect_identical(
    expand_targets(c("ggRandomForests", "hvtiRutilities")),
    c("hvtiRutilities", "ggRandomForests")
  )
})

test_that("update sends a stale member's in-family dependency too", {
  captured <- NULL
  local_mocked_bindings(
    installed_version = function(pkg) {
      if (pkg == "hvtiRlifetables") "0.0.1" else "1.0.0"
    },
    remote_version = function(repo, ref = "main") "1.0.0",
    pak_install = function(specs) {
      captured <<- specs
      invisible(specs)
    },
    check_loaded = function(targets, loaded = loadedNamespaces()) character(0)
  )

  update()

  expect_true("ehrlinger/TemporalHazard" %in% captured)
  expect_true("ehrlinger/hvtiRlifetables" %in% captured)
})

test_that("self_check classifies hvtiR against its own repository", {
  expect_equal(self_check(installed = "1.0.0", latest = "1.1.0")$state, "stale")
  expect_equal(self_check(installed = "1.1.0", latest = "1.1.0")$state, "ok")
  expect_equal(self_check(installed = "1.2.0", latest = "1.1.0")$state, "ahead")
  expect_equal(
    self_check(installed = "1.1.0", latest = NA_character_)$state, "unknown"
  )
  expect_equal(
    self_check(installed = NA_character_, latest = "1.1.0")$state, "missing"
  )
})

test_that("update reports the installed hvtiR version", {
  local_mocked_bindings(
    installed_version = function(pkg) "1.0.0",
    remote_version = function(repo, ref = "main") "1.0.0",
    pak_install = function(specs) stop("must not install")
  )

  expect_message(update(), "hvtiR 1\\.0\\.0")
})

test_that("update says how to upgrade hvtiR when the installer is behind", {
  local_mocked_bindings(
    installed_version = function(pkg) "1.0.0",
    remote_version = function(repo, ref = "main") "1.0.0",
    pak_install = function(specs) stop("must not install"),
    self_check = function(...) {
      list(installed = "1.0.0", latest = "1.1.0", state = "stale")
    }
  )

  err <- expect_error(update(), "hvtiR 1.0.0 is behind 1.1.0", fixed = TRUE)
  expect_match(conditionMessage(err), "ehrlinger/hvtiR", fixed = TRUE)
  expect_match(conditionMessage(err), "no members were updated", fixed = TRUE)
  expect_match(conditionMessage(err), "stale_installer = TRUE", fixed = TRUE)
})

test_that("update stops before installing anything when hvtiR is behind", {
  local_mocked_bindings(
    status = function(remote = TRUE) {
      st <- data.frame(
        package = "hvtiRutilities", repo = "ehrlinger/hvtiRutilities",
        installed = "1.0.0", latest = "1.1.0", status = "stale",
        stringsAsFactors = FALSE
      )
      class(st) <- c("hvtiR_status", "data.frame")
      attr(st, "self") <- list(
        installed = "1.0.0", latest = "1.1.0", state = "stale"
      )
      st
    },
    pak_install = function(specs) stop("must not install")
  )

  expect_error(update(), "no members were updated", fixed = TRUE)
})

test_that("update stops when hvtiR is newer on disk than the running copy", {
  local_mocked_bindings(
    status = function(remote = TRUE) {
      st <- data.frame(
        package = "hvtiRutilities", repo = "ehrlinger/hvtiRutilities",
        installed = "1.0.0", latest = "1.1.0", status = "stale",
        stringsAsFactors = FALSE
      )
      class(st) <- c("hvtiR_status", "data.frame")
      # pak has replaced hvtiR on disk, so the disk copy reads current.
      attr(st, "self") <- list(
        installed = "1.1.0", latest = "1.1.0", state = "ok"
      )
      st
    },
    running_version = function() "1.0.0",
    pak_install = function(specs) stop("must not install")
  )

  err <- expect_error(update(), "runs hvtiR 1.0.0", fixed = TRUE)
  expect_match(conditionMessage(err), "1.1.0 is installed", fixed = TRUE)
  expect_match(conditionMessage(err), "Restart R", fixed = TRUE)
})

test_that("running_version reads the loaded namespace, not the disk", {
  expect_identical(
    running_version(),
    unname(getNamespaceVersion("hvtiR"))
  )
})

test_that("update can update members with a stale installer when asked", {
  calls <- list()
  local_mocked_bindings(
    status = function(remote = TRUE) {
      st <- data.frame(
        package = "hvtiRutilities", repo = "ehrlinger/hvtiRutilities",
        installed = "1.0.0", latest = "1.1.0", status = "stale",
        stringsAsFactors = FALSE
      )
      class(st) <- c("hvtiR_status", "data.frame")
      attr(st, "self") <- list(
        installed = "1.0.0", latest = "1.1.0", state = "stale"
      )
      st
    },
    expand_targets = function(targets) targets,
    check_loaded = function(targets, loaded = loadedNamespaces()) character(0),
    pak_install = function(specs) {
      calls[[length(calls) + 1L]] <<- specs
      invisible(specs)
    }
  )

  expect_message(
    update(stale_installer = TRUE),
    "hvtiR 1.0.0 is behind 1.1.0"
  )
  expect_length(calls, 1L)
  expect_identical(calls[[1]], "ehrlinger/hvtiRutilities")
})

test_that("update reuses the hvtiR check performed by status", {
  st <- data.frame(
    package = "hvtiRutilities",
    repo = "ehrlinger/hvtiRutilities",
    installed = "1.0.0",
    latest = "1.0.0",
    status = "ok",
    stringsAsFactors = FALSE
  )
  class(st) <- c("hvtiR_status", "data.frame")
  attr(st, "self") <- list(
    installed = "1.0.0", latest = "1.1.0", state = "stale"
  )

  local_mocked_bindings(
    status = function(remote = TRUE) st,
    self_check = function(...) stop("must reuse status self-check"),
    pak_install = function(specs) stop("must not install")
  )

  expect_error(update(), "hvtiR 1.0.0 is behind 1.1.0", fixed = TRUE)
})

# A failed solve on an unmet floor --------------------------------------------

solve_error <- function(specs) {
  stop(paste(
    "Could not solve package dependencies:",
    "ehrlinger/ggRandomForests: Can't install dependency varPro (>= 3.3.0)"
  ))
}

varpro_floor <- function(repo, ...) {
  if (repo != "ehrlinger/ggRandomForests") {
    return(NULL)
  }
  cbind(Package = "ggRandomForests", Imports = "varPro (>= 3.3.0)")
}

test_that("latest_repos moves a dated snapshot to latest", {
  repos <- c(
    CRAN = "https://ppm.example.org/cran/__linux__/jammy/2026-09-01",
    OLD = "https://ppm.example.org/all/__linux__/focal/4526215/",
    LOCAL = "https://cran.example.org"
  )

  expect_identical(
    unname(latest_repos(repos)),
    c(
      "https://ppm.example.org/cran/__linux__/jammy/latest",
      "https://ppm.example.org/all/__linux__/focal/latest",
      "https://cran.example.org"
    )
  )
  expect_named(latest_repos(repos), names(repos))
})

test_that("repos_override writes one line that keeps every repository", {
  code <- repos_override(c(
    CRAN = "https://ppm.example.org/cran/latest",
    LOCAL = "https://cran.example.org"
  ))

  expect_identical(
    code,
    paste0(
      'options(repos = c(CRAN = "https://ppm.example.org/cran/latest", ',
      'LOCAL = "https://cran.example.org"))'
    )
  )
  expect_identical(
    eval(parse(text = sub("options\\(repos = ", "(", code))),
    c(CRAN = "https://ppm.example.org/cran/latest",
      LOCAL = "https://cran.example.org")
  )
})

test_that("install prints the override when a snapshot misses a floor", {
  old <- options(repos = c(
    CRAN = "https://ppm.example.org/cran/__linux__/jammy/2026-09-01"
  ))
  on.exit(options(old))
  local_mocked_bindings(
    pak_install = solve_error,
    check_loaded = function(targets, loaded = loadedNamespaces()) character(0),
    fetch_description = varpro_floor,
    repo_versions = function(...) c(varPro = "3.2.0")
  )

  err <- expect_error(install(), class = "hvtiR_unmet_floor")
  msg <- cli::ansi_strip(conditionMessage(err))
  expect_match(msg, "ggRandomForests needs varPro >= 3.3.0", fixed = TRUE)
  expect_match(msg, "offer 3.2.0", fixed = TRUE)
  expect_match(
    msg,
    paste0(
      "options(repos = c(CRAN = ",
      "\"https://ppm.example.org/cran/__linux__/jammy/latest\"))"
    ),
    fixed = TRUE
  )
  expect_match(conditionMessage(err$parent), "Could not solve")
})

test_that("an unmet floor without a snapshot names the floor only", {
  old <- options(repos = c(CRAN = "https://cran.example.org"))
  on.exit(options(old))
  local_mocked_bindings(
    pak_install = solve_error,
    check_loaded = function(targets, loaded = loadedNamespaces()) character(0),
    fetch_description = varpro_floor,
    repo_versions = function(...) c(varPro = "3.2.0")
  )

  err <- expect_error(install(), class = "hvtiR_unmet_floor")
  msg <- cli::ansi_strip(conditionMessage(err))
  expect_match(msg, "needs varPro >= 3.3.0", fixed = TRUE)
  expect_no_match(msg, "options(repos", fixed = TRUE)
})

test_that("a solve failure with every floor met keeps pak's error", {
  local_mocked_bindings(
    pak_install = solve_error,
    check_loaded = function(targets, loaded = loadedNamespaces()) character(0),
    fetch_description = varpro_floor,
    repo_versions = function(...) c(varPro = "3.3.0")
  )

  expect_error(install(), "Could not solve package dependencies")
})

test_that("an error other than a failed solve is not diagnosed", {
  local_mocked_bindings(
    pak_install = function(specs) stop("network down"),
    check_loaded = function(targets, loaded = loadedNamespaces()) character(0),
    fetch_description = function(...) stop("must not diagnose"),
    repo_versions = function(...) stop("must not diagnose")
  )

  expect_error(install(), "network down")
})

test_that("latest_repos rewrites a snapshot with no names", {
  expect_identical(
    latest_repos("https://ppm.example.org/cran/__linux__/jammy/2026-09-01"),
    "https://ppm.example.org/cran/__linux__/jammy/latest"
  )
})

test_that("repos_override parses for any names, and drops other attributes", {
  repos <- structure(
    c(
      "https://ppm.example.org/cran/latest",
      "Local CRAN" = "https://cran.example.org",
      CRAN = "https://cloud.r-project.org"
    ),
    RStudio = TRUE
  )

  code <- repos_override(repos)
  expect_no_match(code, "structure", fixed = TRUE)
  expect_identical(
    eval(parse(text = sub("^options\\(repos = (.*)\\)$", "\\1", code))),
    c(repos)
  )
})

test_that("a failed update diagnoses only the members sent to pak", {
  old <- options(repos = c(
    CRAN = "https://ppm.example.org/cran/__linux__/jammy/2026-09-01"
  ))
  on.exit(options(old))
  local_mocked_bindings(
    pak_install = solve_error,
    check_loaded = function(targets, loaded = loadedNamespaces()) character(0),
    fetch_description = varpro_floor,
    repo_versions = function(...) c(varPro = "3.2.0")
  )

  # ggRandomForests has the unmet floor but is not among the targets, so
  # pak's own error comes through rather than a diagnosis of it.
  err <- expect_error(install_members("hvtiRutilities"), "Could not solve")
  expect_false(inherits(err, "hvtiR_unmet_floor"))
  expect_error(
    install_members(c("hvtiRutilities", "ggRandomForests")),
    class = "hvtiR_unmet_floor"
  )
})

test_that("install_members pins ragg and textshaping first, as locked", {
  project <- withr::local_tempdir()
  writeLines(c(
    "{", '  "Packages": {', '    "ragg": {', '      "Package": "ragg",',
    '      "Version": "1.2.0"', "    }", "  }", "}"
  ), file.path(project, "renv.lock"))
  withr::local_envvar(RENV_PROJECT = project)
  seen <- list()
  local_mocked_bindings(
    pin_textshaping = function(lib, repos = NULL, locked = character(),
                               command = "setup()") {
      seen[[length(seen) + 1L]] <<- list(step = "pin", lib = lib,
                                         locked = locked, command = command)
      invisible(FALSE)
    },
    pak_install = function(specs) {
      seen[[length(seen) + 1L]] <<- list(step = "pak")
      invisible(specs)
    }
  )
  suppressMessages(install_members("hvtiRutilities"))
  expect_identical(vapply(seen, `[[`, "", "step"), c("pin", "pak"))
  expect_identical(seen[[1L]]$lib, .libPaths()[1L])
  expect_identical(seen[[1L]]$locked, "ragg")
  expect_identical(seen[[1L]]$command, "hvtiR::install()")
})

test_that("install_members skips the pin when told to, or when it refuses", {
  local_mocked_bindings(
    pin_textshaping = function(...) stop("must not be reached"),
    pak_install = function(specs) invisible(specs)
  )
  expect_no_error(
    suppressMessages(install_members("hvtiRutilities", pin = FALSE))
  )
  local_mocked_bindings(
    check_loaded = function(targets, loaded = loadedNamespaces()) {
      "hvtiRutilities"
    }
  )
  expect_error(install_members("hvtiRutilities"), "already loaded")
})

test_that("pin_textshaping's hand-pin message names the command to rerun", {
  lib <- withr::local_tempdir()
  dir.create(file.path(lib, "ragg"))
  local_mocked_bindings(harfbuzz_version = function() package_version("1.7.5"))
  msg <- capture.output(
    pin_textshaping(lib, command = "hvtiR::update()"),
    type = "message"
  )
  expect_match(paste(msg, collapse = " "), "hvtiR::update\\(\\)`? again")
})
