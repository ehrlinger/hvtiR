# A position finder that fails when the anchor is absent: a comparison of two
# regexpr() results passes when both are -1.
anchor_at <- function(x) {
  function(s) {
    pos <- regexpr(s, x, fixed = TRUE)[[1L]]
    testthat::expect_gt(pos, 0L)
    pos
  }
}

test_that("a study declares hvtiR, every member and the extras", {
  pkgs <- declared_packages()
  expect_identical(pkgs[1L], "hvtiR")
  expect_true(all(members()$package %in% pkgs))
  expect_true("arrow" %in% pkgs)
})

test_that("a study declares the team's standard analysis packages", {
  standard <- c(
    "tidyverse", "haven", "gtsummary", "flextable", "survival", "survminer",
    "randomForestSRC", "varPro", "pacman"
  )
  expect_true(all(standard %in% environment_extras()))
  expect_true(all(standard %in% declared_packages()))
  expect_false(anyDuplicated(declared_packages()) > 0L)
  expect_false(any(environment_extras() %in% members()$package))
})

test_that("install_specs passes the standard set through by name", {
  extras <- environment_extras()
  expect_identical(install_specs(extras), extras)
})

test_that("install_specs maps members to GitHub and leaves others alone", {
  specs <- install_specs(c("hvtiR", "hvtiRutilities", "arrow"))
  expect_identical(specs, c(SELF_REPO, "ehrlinger/hvtiRutilities", "arrow"))
})

local_setup <- function(run_status = 0L,
                        run_output = "installing\nHVTIR_LIB=@LIB@\n",
                        restore_status = 0L, restore_output = NULL,
                        pak_error = NULL, restore_outputs = NULL,
                        recorded = "vctrs:0.7.3",
                        renv_present = TRUE,
                        session_lib = "/nonexistent/session/lib",
                        gone = data.frame(
                          package = character(), missing = character()
                        ),
                        locked_r = NA_character_, locked = NULL,
                        credentials = TRUE, lock_repos = NULL,
                        root_error = "study_config(): no _study.yml found.",
                        env = parent.frame()) {
  log <- new.env()
  lib <- withr::local_tempdir(.local_envir = env)
  log$pak <- list()
  log$pak_lib <- list()
  log$steps <- character(0)
  step <- function(x) log$steps <- c(log$steps, x)
  fns <- list(
    study_root = function(...) stop(root_error),
    study_setup = function(...) {
      log$setup_args <- list(...)
      step("study_setup")
      structure(list(), class = "x", cleanup = "known-cleanup")
    },
    study_declare = function(packages, root) {
      log$declared <- packages
      step("declare")
    }
  )
  # testthat helper, not attached when lintr runs.
  # nolint next: object_usage_linter.
  local_mocked_bindings(
    utilities_fn = function(name) fns[[name]],
    # A fresh R that cannot load hvtiR, so no test starts a real one.
    run_outside_project = function(script, capture = FALSE) {
      list(status = 0L, output = "FALSE")
    },
    run_in_study = function(expr, root) {
      if (grepl("HVTIR_LOCKED", expr, fixed = TRUE)) {
        step("read_lock")
        return(list(
          status = 0L,
          output = paste0(
            "HVTIR_LOCKED=", paste(locked, collapse = ","), "\n",
            if (!is.null(lock_repos)) {
              paste0("HVTIR_REPOS=", lock_repos, "\n")
            }
          )
        ))
      }
      if (grepl("HVTIR_LOCKVER", expr, fixed = TRUE)) {
        log$expr1 <- expr
        step("child1")
        out <- restore_output
        queued <- !is.null(restore_outputs) && length(restore_outputs)
        if (queued) {
          out <- restore_outputs[[1L]]
          restore_outputs <<- restore_outputs[-1L]
          if (!identical(out, "ok")) {
            return(list(status = 1L, output = out))
          }
          out <- NULL
        }
        if (is.null(out)) {
          out <- paste0(
            "HVTIR_LIB=@LIB@\nHVTIR_LOCKVER=",
            paste(sprintf("%s:1.0:", locked), collapse = ","), "\n"
          )
        }
        out <- gsub("@LIB@", lib, out, fixed = TRUE)
        return(list(status = restore_status, output = out))
      }
      kind <- c(
        "renv::record(" = "record", "renv::install(" = "install",
        "lockfile_write(" = "drop"
      )
      hit <- names(kind)[vapply(
        names(kind), grepl, NA, x = expr, fixed = TRUE
      )]
      # The final child installs and snapshots; it is the "run" step.
      if (length(hit) && !grepl("renv::snapshot(", expr, fixed = TRUE)) {
        step(kind[[hit[1L]]])
        return(list(
          status = 0L, output = paste0("HVTIR_RECORDED=", recorded, "\n")
        ))
      }
      log$expr <- expr
      step("run")
      out <- gsub("@LIB@", lib, run_output, fixed = TRUE)
      list(status = run_status, output = out)
    },
    # A harfbuzz new enough that nothing is pinned, on any test machine.
    harfbuzz_version = function() NULL,
    pak_install_lib = function(specs, lib, repos = NULL) {
      log$pak_lib <- c(
        log$pak_lib, list(list(specs = specs, lib = lib, repos = repos))
      )
      step("pak_lib")
      if (!is.null(pak_error)) stop(pak_error)
      invisible(NULL)
    },
    write_setup_record = function(...) {
      log$record <- list(...)
      invisible(NULL)
    },
    renv_available = function() renv_present,
    pak_install = function(specs) {
      log$pak <- c(log$pak, list(specs))
      step("pak")
      renv_present <<- TRUE
    },
    session_library = function() session_lib,
    renv_state = function(...) "installed",
    cheap_study_root = function() getwd(),
    github_credentials_available = function() credentials,
    unresolved_imports = function(...) gone,
    lockfile_r_version = function(...) locked_r,
    set_workspace_prefs = function() step("prefs"),
    open_project = function(root) step("open"),
    .env = env
  )
  log
}

test_that("setup runs prefs, study_setup, declare, install, then hands over", {
  root <- withr::local_tempdir()
  log <- local_setup()
  setup("A study", 7L, root = root, workspace_prefs = TRUE)
  expect_identical(
    log$steps,
    c(
      "prefs", "study_setup", "declare", "child1", "pak_lib", "pak_lib", "run",
      "open"
    )
  )
})

test_that("setup turns renv on and leaves cleanup to follow adopt", {
  root <- withr::local_tempdir()
  log <- local_setup()
  setup("A study", 7L, root = root, adopt = TRUE)
  expect_true(log$setup_args$renv)
  expect_true(log$setup_args$adopt)
  expect_false("cleanup" %in% names(log$setup_args))
})

test_that("setup passes cleanup through when given", {
  root <- withr::local_tempdir()
  log <- local_setup()
  setup("A study", 7L, root = root, adopt = TRUE, cleanup = FALSE)
  expect_false(log$setup_args$cleanup)
})

test_that("child 1 restores, child 2 fills LinkingTo gaps then snapshots", {
  root <- withr::local_tempdir()
  log <- local_setup()
  setup("A study", 7L, root = root)
  at1 <- anchor_at(log$expr1)
  expect_true(at1("snapshot.type('explicit'") < at1("renv::restore("))
  expect_true(at1("renv::restore(") < at1("HVTIR_LOCKVER="))
  expect_no_match(log$expr1, "renv::install(", fixed = TRUE)
  expect_no_match(log$expr1, "renv::snapshot(", fixed = TRUE)
  at <- anchor_at(log$expr)
  expect_true(at("LinkingTo") < at("quit(status = 3L"))
  expect_true(at("quit(status = 3L") < at("renv::snapshot("))
  expect_no_match(log$expr, "renv::restore(prompt", fixed = TRUE)
})

test_that("order is child 1, then pak into the project library, then child 2", {
  root <- withr::local_tempdir()
  log <- local_setup()
  setup("A study", 7L, root = root)
  expect_identical(
    log$steps[log$steps %in% c("child1", "pak_lib", "run")],
    c("child1", "pak_lib", "pak_lib", "run")
  )
  expect_length(log$pak_lib, 2L)
  expect_true(dir.exists(log$pak_lib[[1L]]$lib))
  expect_true("ehrlinger/hvtiRutilities" %in% log$pak_lib[[1L]]$specs)
  expect_false("arrow" %in% log$pak_lib[[1L]]$specs)
  expect_true("arrow" %in% log$pak_lib[[2L]]$specs)
  expect_false(SELF_REPO %in% log$pak_lib[[2L]]$specs)
})

test_that("an optional extra that fails to install warns, and setup goes on", {
  root <- withr::local_tempdir()
  log <- local_setup()
  local_mocked_bindings(
    pak_install_lib = function(specs, lib, repos = NULL) {
      log$pak_lib <- c(log$pak_lib, list(list(specs = specs, lib = lib)))
      if ("arrow" %in% specs) {
        dir.create(file.path(lib, "_cache"), showWarnings = FALSE)
        stop("a C++20 compiler is required")
      }
      invisible(NULL)
    }
  )
  status <- NULL
  expect_warning(
    suppressMessages(status <- setup("A study", 7L, root = root)),
    "set up without 1 package"
  )
  expect_identical(attr(status, "missing")$package, "arrow")
  expect_true("run" %in% log$steps)
  expect_true("open" %in% log$steps)
  # pak's staging folder from the failed install would trip renv's snapshot.
  expect_false(dir.exists(file.path(log$pak_lib[[1L]]$lib, "_cache")))
})

test_that("the optional-extra warning carries pak's message", {
  root <- withr::local_tempdir()
  log <- local_setup()
  local_mocked_bindings(
    pak_install_lib = function(specs, lib, repos = NULL) {
      if ("arrow" %in% specs) stop("a C++20 compiler is required\nmore")
      invisible(NULL)
    }
  )
  status <- NULL
  expect_warning(
    suppressMessages(status <- setup("A study", 7L, root = root)),
    "C++20 compiler",
    fixed = TRUE
  )
  expect_identical(
    attr(status, "missing")$reason, "a C++20 compiler is required"
  )
  expect_identical(log$record[[3L]]$package, "arrow")
})

test_that("a failure installing the other packages still stops setup", {
  root <- withr::local_tempdir()
  log <- local_setup()
  local_mocked_bindings(
    pak_install_lib = function(specs, lib, repos = NULL) {
      if (SELF_REPO %in% specs) stop("could not solve")
      invisible(NULL)
    }
  )
  expect_error(setup("A study", 7L, root = root), "could not solve")
  expect_false("run" %in% log$steps)
})

test_that("a healed restore finishes, records the move and opens the project", {
  root <- withr::local_tempdir()
  writeLines(paste0(
    '{"Packages": {"vctrs": {"Package": "vctrs", "Version": "0.7.2", ',
    '"Source": "Repository"}}}'
  ), file.path(root, "renv.lock"))
  log <- local_setup(restore_outputs = list(
    "ERROR: compilation failed for package \u2018vctrs\u2019", "ok"
  ))
  status <- suppressMessages(setup("A study", 7L, root = root))
  expect_true(all(c("record", "open") %in% log$steps))
  expect_identical(attr(status, "healed")$package, "vctrs")
  expect_identical(nrow(attr(status, "missing")), 0L)
})

test_that("an optional package that cannot install warns and still opens", {
  root <- withr::local_tempdir()
  log <- local_setup()
  local_mocked_bindings(
    pak_install_lib = function(specs, lib, repos = NULL) {
      if ("survminer" %in% specs) stop("compile failed")
      invisible(NULL)
    }
  )
  status <- NULL
  expect_warning(
    suppressMessages(status <- setup("A study", 7L, root = root)),
    "set up without 1 package"
  )
  expect_identical(attr(status, "missing")$package, "survminer")
  expect_true("open" %in% log$steps)
})

test_that("a family member that cannot install still stops setup", {
  root <- withr::local_tempdir()
  log <- local_setup(pak_error = "member build failed")
  expect_error(
    setup("A study", 7L, root = root),
    "Installing the study's packages failed"
  )
  expect_false("open" %in% log$steps)
})

test_that("a missing dependency of an optional package leaves it out", {
  root <- withr::local_tempdir()
  log <- local_setup(gone = data.frame(
    package = "forecast", missing = "tseries"
  ))
  status <- NULL
  expect_warning(
    suppressMessages(status <- setup("A study", 7L, root = root)),
    "forecast"
  )
  expect_identical(attr(status, "missing")$because, "tseries")
  expect_identical(
    attr(status, "missing")$reason,
    "installed, but needs tseries, which is not installed"
  )
  expect_true("open" %in% log$steps)
})

test_that("a family member missing a dependency still stops", {
  root <- withr::local_tempdir()
  local_setup(gone = data.frame(
    package = "hvtiRutilities", missing = "yaml"
  ))
  expect_error(
    setup("A study", 7L, root = root), "missing dependencies"
  )
})

test_that("every run writes the setup record, with the cleanup it was given", {
  root <- withr::local_tempdir()
  log <- local_setup()
  suppressMessages(setup("A study", 7L, root = root))
  expect_false(is.null(log$record))
  expect_identical(log$record[[1L]], normalizePath(root, winslash = "/"))
  expect_identical(log$record[[5L]], "known-cleanup")
})

test_that("a finish stage that aborts never writes the setup record", {
  root <- withr::local_tempdir()
  log <- local_setup(run_status = 1L, run_output = "boom\n")
  expect_error(suppressMessages(setup("A study", 7L, root = root)), "boom")
  expect_null(log$record)
})

# What heal_restore() returns when it left `pkgs` out of the lock.
left_out_by_healing <- function(pkgs, lib) {
  force(lib)
  function(root, repos, upgrade, essential, ...) {
    list(
      result = list(
        status = 0L,
        output = paste0("HVTIR_LIB=", lib, "\nHVTIR_LOCKVER=\n")
      ),
      raw = "",
      healed = data.frame(
        package = character(), from = character(), to = character(),
        round = integer()
      ),
      missing = data.frame(
        package = pkgs, reason = "would not build",
        because = NA_character_, log = NA_character_
      ),
      backup = NA_character_
    )
  }
}

test_that("a package healing left out and pak then installs is not missing", {
  root <- withr::local_tempdir()
  log <- local_setup()
  lib <- withr::local_tempdir()
  local_mocked_bindings(
    heal_restore = left_out_by_healing("survminer", lib),
    pak_install_lib = function(specs, lib, repos = NULL) {
      if ("survminer" %in% specs) {
        dir.create(file.path(lib, "survminer"))
        file.create(file.path(lib, "survminer", "DESCRIPTION"))
      }
      invisible(NULL)
    }
  )
  status <- NULL
  expect_no_warning(
    suppressMessages(status <- setup("A study", 7L, root = root))
  )
  expect_identical(nrow(attr(status, "missing")), 0L)
  expect_identical(nrow(log$record[[3L]]), 0L)
})

# A heal_restore() result that reports a locked library, so `others` is
# computed from real lock and library lists.
healed_lock <- function(left_out, locked, lib, libpkgs = character()) {
  force(lib)
  base <- left_out_by_healing(left_out, lib)
  function(root, repos, upgrade, essential, ...) {
    out <- base(root, repos, upgrade, essential)
    out$result$output <- paste0(
      "HVTIR_LIB=", lib, "\nHVTIR_LOCKVER=",
      paste(sprintf("%s:1.0:", locked), collapse = ","),
      "\nHVTIR_LIBPKGS=", paste(libpkgs, collapse = ","), "\n"
    )
    out
  }
}

test_that("upgrade = FALSE never installs a package healing left out", {
  root <- withr::local_tempdir()
  log <- local_setup()
  lib <- withr::local_tempdir()
  seen <- character()
  local_mocked_bindings(
    heal_restore = left_out_by_healing("survminer", lib),
    pak_install_lib = function(specs, lib, repos = NULL) {
      seen <<- c(seen, specs)
      invisible(NULL)
    }
  )
  status <- NULL
  expect_warning(
    suppressMessages(
      status <- setup("A study", 7L, root = root, upgrade = FALSE)
    ),
    "set up without 1 package"
  )
  expect_false("survminer" %in% seen)
  expect_identical(attr(status, "missing")$package, "survminer")
})

test_that("a package healing left out, already installed, is cleared", {
  root <- withr::local_tempdir()
  log <- local_setup()
  lib <- withr::local_tempdir()
  dir.create(file.path(lib, "survminer"))
  file.create(file.path(lib, "survminer", "DESCRIPTION"))
  seen <- character()
  locked <- setdiff(declared_packages(), "survminer")
  local_mocked_bindings(
    heal_restore = healed_lock("survminer", locked, lib, "survminer"),
    pak_install_lib = function(specs, lib, repos = NULL) {
      seen <<- c(seen, specs)
      invisible(NULL)
    }
  )
  status <- suppressMessages(setup("A study", 7L, root = root))
  expect_false("survminer" %in% seen)
  expect_identical(nrow(attr(status, "missing")), 0L)
})

test_that("a GitHub authentication failure adds the token hint", {
  root <- withr::local_tempdir()
  local_setup()
  local_mocked_bindings(
    pak_install_lib = function(specs, lib, repos = NULL) {
      if ("arrow" %in% specs) {
        stop("Bad authentication credentials for GitHub")
      }
      invisible(NULL)
    }
  )
  w <- tryCatch(
    suppressMessages(setup("A study", 7L, root = root)),
    warning = function(w) w
  )
  expect_s3_class(w, "warning")
  expect_match(conditionMessage(w), "create_github_token", fixed = TRUE)
})

test_that("a joint authentication failure also adds the token hint", {
  root <- withr::local_tempdir()
  local_setup()
  local_mocked_bindings(
    pak_install_lib = function(specs, lib, repos = NULL) {
      if ("arrow" %in% specs) {
        stop(if (length(specs) > 1L) {
          "Bad authentication credentials"
        } else {
          "compile failed"
        })
      }
      invisible(NULL)
    }
  )
  w <- tryCatch(
    suppressMessages(setup("A study", 7L, root = root)),
    warning = function(w) w
  )
  expect_s3_class(w, "warning")
  expect_match(conditionMessage(w), "create_github_token", fixed = TRUE)
})

test_that("a left-out package whose retry fails has one row, the first", {
  root <- withr::local_tempdir()
  log <- local_setup()
  lib <- withr::local_tempdir()
  local_mocked_bindings(
    heal_restore = left_out_by_healing("survminer", lib),
    pak_install_lib = function(specs, lib, repos = NULL) {
      if ("survminer" %in% specs) stop("compile failed")
      invisible(NULL)
    }
  )
  status <- NULL
  suppressWarnings(
    suppressMessages(status <- setup("A study", 7L, root = root))
  )
  miss <- attr(status, "missing")
  expect_identical(miss$package, "survminer")
  expect_identical(miss$reason, "would not build")
})

test_that("a joint pak failure and clean retries leave no _cache behind", {
  root <- withr::local_tempdir()
  local_setup()
  seen <- NULL
  local_mocked_bindings(
    pak_install_lib = function(specs, lib, repos = NULL) {
      seen <<- lib
      if (length(specs) > 1L && "arrow" %in% specs) {
        dir.create(file.path(lib, "_cache"), showWarnings = FALSE)
        stop("joint solve failed")
      }
      invisible(NULL)
    }
  )
  status <- suppressMessages(setup("A study", 7L, root = root))
  expect_identical(nrow(attr(status, "missing")), 0L)
  expect_false(is.null(seen))
  expect_false(dir.exists(file.path(seen, "_cache")))
})

test_that("a left-out reason with braces cannot break the warning", {
  root <- withr::local_tempdir()
  log <- local_setup()
  local_mocked_bindings(
    pak_install_lib = function(specs, lib, repos = NULL) {
      if ("arrow" %in% specs) stop("{boom} {{x}} failed")
      invisible(NULL)
    }
  )
  status <- NULL
  w <- tryCatch(
    suppressMessages(status <- setup("A study", 7L, root = root)),
    warning = function(w) w
  )
  expect_s3_class(w, "warning")
  expect_true(grepl("{boom}", conditionMessage(w), fixed = TRUE))
})

test_that("pak gets only the declared packages the lockfile lacks", {
  root <- withr::local_tempdir()
  writeLines("{}", file.path(root, "renv.lock"))
  log <- local_setup(locked = c("arrow", "hvtiRutilities", "survival"))
  setup("A study", 7L, root = root)
  specs <- log$pak_lib[[1L]]$specs
  expect_false("arrow" %in% specs)
  expect_false("ehrlinger/hvtiRutilities" %in% specs)
  expect_false("survival" %in% specs)
  expect_true(SELF_REPO %in% specs)
})

test_that("with everything locked pak is not called", {
  root <- withr::local_tempdir()
  writeLines("{}", file.path(root, "renv.lock"))
  log <- local_setup(locked = c(declared_packages(), "survival"))
  setup("A study", 7L, root = root)
  expect_length(log$pak_lib, 0L)
  expect_true("run" %in% log$steps)
})

test_that("child 2 receives the locked versions child 1 reported", {
  root <- withr::local_tempdir()
  writeLines("{}", file.path(root, "renv.lock"))
  log <- local_setup(locked = "survival")
  setup("A study", 7L, root = root)
  expect_match(log$expr, "survival", fixed = TRUE)
  expect_match(log$expr, '"1.0"', fixed = TRUE)
})

test_that("a pak failure stops with its message, before child 2", {
  root <- withr::local_tempdir()
  log <- local_setup(pak_error = "could not solve")
  expect_error(setup("A study", 7L, root = root), "could not solve")
  expect_false("run" %in% log$steps)
})

test_that("a failed restore stops before pak", {
  root <- withr::local_tempdir()
  log <- local_setup(restore_status = 1L, restore_output = "restore boom\n")
  expect_error(setup("A study", 7L, root = root), "restore boom")
  expect_length(log$pak_lib, 0L)
})

test_that("a failed install stops with the child's output", {
  root <- withr::local_tempdir()
  local_setup(run_status = 1L)
  expect_error(setup("A study", 7L, root = root), "installing")
})

test_that("a package whose dependency is still missing stops", {
  root <- withr::local_tempdir()
  local_setup(gone = data.frame(package = "hvtiRutilities", missing = "digest"))
  expect_error(setup("A study", 7L, root = root), "digest")
})

test_that("a lockfile made under another R warns before anything runs", {
  root <- withr::local_tempdir()
  local_setup(locked_r = "4.4.1")
  expect_message(setup("A study", 7L, root = root), "4[.]4[.]1")
})

test_that("a child that exits 0 without a library path still stops", {
  root <- withr::local_tempdir()
  local_setup(run_output = "installing, all fine\n")
  expect_error(setup("A study", 7L, root = root), "library")
})

test_that("a library path that does not exist stops", {
  root <- withr::local_tempdir()
  local_setup(run_output = "HVTIR_LIB=/no/such/dir\n")
  expect_error(setup("A study", 7L, root = root), "library")
})

test_that("two library paths stop", {
  root <- withr::local_tempdir()
  local_setup(run_output = "HVTIR_LIB=@LIB@\nHVTIR_LIB=@LIB@\n")
  expect_error(setup("A study", 7L, root = root))
})

test_that("a failed install shows only the last 40 lines", {
  root <- withr::local_tempdir()
  local_setup(
    run_status = 1L,
    run_output = paste(
      c(sprintf("noise%02d", 1:60), "the end"), collapse = "\n"
    )
  )
  err <- tryCatch(setup("A study", 7L, root = root), error = function(e) e)
  expect_match(conditionMessage(err), "the end", fixed = TRUE)
  expect_match(conditionMessage(err), "noise60", fixed = TRUE)
  expect_no_match(conditionMessage(err), "noise01", fixed = TRUE)
})

test_that("a missing renv is installed through pak before study_setup", {
  root <- withr::local_tempdir()
  log <- local_setup(renv_present = FALSE)
  setup("A study", 7L, root = root)
  expect_identical(log$pak, list("renv"))
  expect_identical(
    log$steps,
    c("pak", "study_setup", "declare", "child1", "pak_lib",
      "pak_lib", "run", "open")
  )
})

test_that("a renv that is still missing after the install aborts", {
  root <- withr::local_tempdir()
  log <- local_setup(renv_present = FALSE)
  local_mocked_bindings(
    pak_install = function(specs) invisible(NULL),
    renv_available = function() FALSE
  )
  expect_error(setup("A study", 7L, root = root), "renv")
  expect_false("study_setup" %in% log$steps)
})

test_that("an existing lockfile's packages are declared with the family", {
  root <- withr::local_tempdir()
  writeLines("{}", file.path(root, "renv.lock"))
  log <- local_setup(locked = c("renv", "survival", "arrow"))
  setup("A study", 7L, root = root)
  expect_true(all(c("survival", "arrow", "hvtiR") %in% log$declared))
  expect_false("renv" %in% log$declared)
  expect_identical(anyDuplicated(log$declared), 0L)
  expect_true(match("read_lock", log$steps) < match("study_setup", log$steps))
})

test_that("setup declares quarto and ggiraph, which job rendering uses", {
  # No member imports quarto, so only the declaration puts it in an
  # explicit-mode lockfile; render_job() and submit_job() stop without it.
  # ggiraph is optional in dc-eda, so nothing else pulls it in either.
  root <- withr::local_tempdir()
  log <- local_setup()
  setup("A study", 7L, root = root)
  expect_true(all(c("quarto", "ggiraph") %in% log$declared))
})

test_that("with no lockfile no extra child run happens", {
  root <- withr::local_tempdir()
  log <- local_setup()
  setup("A study", 7L, root = root)
  expect_false("read_lock" %in% log$steps)
})

test_that("a failed lockfile read stops", {
  root <- withr::local_tempdir()
  writeLines("{}", file.path(root, "renv.lock"))
  local_setup(locked = "x")
  local_mocked_bindings(
    run_in_study = function(expr, root) list(status = 1L, output = "boom")
  )
  expect_error(setup("A study", 7L, root = root), "boom")
})

test_that("a failed install reports the real error and keeps the log", {
  root <- withr::local_tempdir()
  local_setup()
  messy <- paste0(
    "Downloading 10%\rDownloading 90%\r\n",
    "\033[32mOK\033[39m installed {curly} braces\n",
    "bad byte ", rawToChar(as.raw(c(0x66, 0xff))), "\n",
    "Error: boom\n"
  )
  local_mocked_bindings(
    run_in_study = function(expr, root) list(status = 1L, output = messy)
  )
  err <- tryCatch(setup("A study", 7L, root = root), error = identity)
  msg <- conditionMessage(err)
  expect_match(msg, "boom", fixed = TRUE)
  expect_match(msg, "curly", fixed = TRUE)
  expect_match(msg, "renv/logs/setup-", fixed = TRUE)
  expect_false(grepl("ansi_strwrap", msg, fixed = TRUE))
  pat <- "renv/logs/setup-[^ '\n]*\\.log"
  log_file <- file.path(root, regmatches(msg, regexpr(pat, msg)))
  expect_true(file.exists(log_file))
  saved <- rawToChar(readBin(log_file, "raw", file.size(log_file)))
  expect_true(grepl("Downloading 10%", saved, fixed = TRUE, useBytes = TRUE))
})

test_that("both children turn renv's pak back end off in code, not env", {
  root <- withr::local_tempdir()
  log <- local_setup()
  setup("A study", 7L, root = root)
  expect_match(log$expr1, "^options\\(renv.config.pak.enabled = FALSE\\); ")
  expect_match(log$expr, "^options\\(renv.config.pak.enabled = FALSE\\); ")
})

test_that("setup refuses to run from inside the study's own library", {
  root <- withr::local_tempdir()
  lib <- file.path(root, "renv", "library")
  dir.create(lib, recursive = TRUE)
  log <- local_setup(session_lib = lib)
  expect_error(setup("A study", 7L, root = root), "root =")
  expect_identical(log$steps, character(0))
})

test_that("renv passed through ... is rejected", {
  root <- withr::local_tempdir()
  log <- local_setup()
  expect_error(setup("A study", 7L, root = root, renv = FALSE), "study_setup")
  expect_identical(log$steps, character(0))
})

test_that("a failure installing hvtiRutilities propagates", {
  local_setup()
  local_mocked_bindings(
    utilities_fn = function(name) stop("install blew up")
  )
  withr::local_dir(withr::local_tempdir())
  writeLines("study: demo", "_study.yml")
  expect_error(setup("A study", 7L), "install blew up")
})

test_that("a lockfile made under another R says the snapshot records this R", {
  root <- withr::local_tempdir()
  local_setup(locked_r = "4.4.1")
  expect_message(setup("A study", 7L, root = root), "snapshot will record")
})

test_that("missing GitHub credentials warn and the install goes ahead", {
  root <- withr::local_tempdir()
  log <- local_setup(credentials = FALSE)
  expect_warning(setup("A study", 7L, root = root), "pak")
  expect_warning(setup("A study", 7L, root = root), "GITHUB_PAT")
  expect_warning(setup("A study", 7L, root = root), "create_github_token")
  suppressWarnings(setup("A study", 7L, root = root))
  expect_true(all(c("child1", "pak_lib", "run") %in% log$steps))
})

test_that("with credentials there is no credentials warning", {
  root <- withr::local_tempdir()
  local_setup(credentials = TRUE)
  expect_no_warning(setup("A study", 7L, root = root))
})

test_that("a gitcreds token reaches the child as GITHUB_PAT, then goes", {
  root <- withr::local_tempdir()
  withr::local_envvar(GITHUB_PAT = NA)
  local_setup(credentials = TRUE)
  seen <- NULL
  seen_pak <- NULL
  local_mocked_bindings(
    gitcreds_token = function() "tok",
    pak_install_lib = function(specs, lib, repos = NULL) {
      seen_pak <<- Sys.getenv("GITHUB_PAT", NA)
    },
    run_in_study = function(expr, root) {
      seen <<- Sys.getenv("GITHUB_PAT", NA)
      list(status = 0L, output = paste0(
        "HVTIR_LIB=", tempdir(), "\nHVTIR_LOCKVER=\n"
      ))
    }
  )
  try(suppressMessages(setup("A study", 7L, root = root)), silent = TRUE)
  expect_identical(seen, "tok")
  expect_identical(seen_pak, "tok")
  expect_identical(Sys.getenv("GITHUB_PAT", NA), NA_character_)
})

test_that("a GITHUB_PAT counts as credentials", {
  withr::local_envvar(GITHUB_PAT = "x")
  expect_true(github_credentials_available())
})

test_that("with no PAT and no gitcreds there are no credentials", {
  withr::local_envvar(GITHUB_PAT = "")
  local_mocked_bindings(gitcreds_token = function() NULL)
  expect_false(github_credentials_available())
})

test_that("a failed install with an authentication error adds the hint", {
  root <- withr::local_tempdir()
  local_setup(
    restore_status = 1L,
    restore_output = "GitHub authentication credentials are not available\n"
  )
  expect_error(setup("A study", 7L, root = root), "create_github_token")
})

test_that("a pak failure with an authentication error adds the hint", {
  root <- withr::local_tempdir()
  local_setup(pak_error = "GitHub authentication credentials are not available")
  expect_error(setup("A study", 7L, root = root), "create_github_token")
})

test_that("a compile failure is named ahead of an authentication error", {
  root <- withr::local_tempdir()
  local_setup(
    restore_status = 1L,
    restore_output = paste(
      "GitHub authentication credentials are not available",
      "ERROR: compilation failed for package ‘vctrs’",
      "ERROR: compilation failed for package 'xts'",
      sep = "\n"
    )
  )
  err <- tryCatch(setup("A study", 7L, root = root), error = conditionMessage)
  expect_match(err, "failed to compile: vctrs and xts")
  expect_no_match(err, "create_github_token")
})

test_that("a first-stage compile failure under upgrade = FALSE moves no pin", {
  root <- withr::local_tempdir()
  local_setup(
    restore_status = 1L,
    restore_output = "ERROR: compilation failed for package 'vctrs'\n"
  )
  err <- tryCatch(
    setup("A study", 7L, root = root, upgrade = FALSE),
    error = conditionMessage
  )
  expect_match(err, "keeps this revision's locked versions", fixed = TRUE)
  expect_no_match(err, "renv::record", fixed = TRUE)
})

test_that("compile_failures() takes valid names only, once each", {
  out <- paste(
    "ERROR: compilation failed for package ‘vctrs’",
    "ERROR: compilation failed for package 'vctrs'",
    "ERROR: compilation failed for package ‘data.table’",
    "ERROR: compilation failed for package 'foo{1+1}bar'",
    "ERROR: compilation failed for package '1bad'",
    "ERROR: lazy loading failed for package ‘foo’",
    sep = "\n"
  )
  expect_identical(compile_failures(out), c("vctrs", "data.table"))
  expect_identical(compile_failures("boom\n"), character())
})

test_that("compiler output is never evaluated as cli markup", {
  withr::defer(
    if (exists("hvtir_pwned", envir = globalenv(), inherits = FALSE)) {
      rm(list = "hvtir_pwned", envir = globalenv())
    }
  )
  out <- paste0(
    "ERROR: compilation failed for package ",
    "'x{assign(\"hvtir_pwned\", TRUE, envir = globalenv())}y'\n",
    "ERROR: compilation failed for package 'vctrs'\n"
  )
  root <- withr::local_tempdir()
  err <- tryCatch(
    abort_stage(list(status = 1L, output = out), out, root),
    error = conditionMessage
  )
  expect_match(err, "failed to compile: vctrs")
  expect_false(exists("hvtir_pwned", envir = globalenv()))
})

write_lock <- function(root, record) {
  writeLines(
    c("{", '  "R": {"Version": "4.5.1"},', '  "Packages": {', record, "  }",
      "}"),
    file.path(root, "renv.lock")
  )
}

repo_record <- function(pkg) {
  paste0('    "', pkg, '": {"Package": "', pkg, '", "Version": "0.1.0", ',
         '"Source": "Repository", "Requirements": ["cli", "rlang"]}')
}

github_record <- paste0(
  '    "ggRandomForests": {"Package": "ggRandomForests", ',
  '"Source": "GitHub", "RemoteType": "github", ',
  '"RemoteUsername": "ehrlinger", "RemoteRepo": "ggRandomForests"}'
)

test_that("record_specs() keeps each locked package's source", {
  root <- withr::local_tempdir()
  write_lock(root, paste(
    repo_record("vctrs"), github_record,
    '    "mine": {"Package": "mine", "Source": "Local"}',
    sep = ",\n"
  ))
  expect_identical(
    record_specs(c("vctrs", "ggRandomForests", "mine", "absent"), root),
    c(vctrs = "vctrs", ggRandomForests = "ehrlinger/ggRandomForests",
      mine = NA, absent = NA)
  )
})

test_that("record_specs() offers nothing without a lockfile", {
  root <- withr::local_tempdir()
  expect_identical(record_specs("vctrs", root), c(vctrs = NA_character_))
})

test_that("record_command() records every spec in one call", {
  root <- withr::local_tempdir()
  call <- str2lang(record_command(
    c(vctrs = "vctrs", ggRandomForests = "ehrlinger/ggRandomForests"), root
  ))
  expect_identical(eval(call[[2L]]), c("vctrs", "ehrlinger/ggRandomForests"))
  expect_identical(call$project, root)
  expect_identical(record_command(character(), root), NA_character_)
})

test_that("record_command() quotes a path with quotes and backslashes", {
  base <- withr::local_tempdir()
  root <- file.path(base, "study\"quoted\\dir")
  dir.create(root)
  call <- str2lang(record_command(c(vctrs = "vctrs"), root))
  expect_identical(call$project, root)
  expect_identical(call[[2L]], "vctrs")
})

test_that("the hint records every failed package and names the rest", {
  root <- withr::local_tempdir()
  write_lock(root, paste(
    repo_record("backports"), repo_record("S7"),
    '    "mine": {"Package": "mine", "Source": "Local"}',
    sep = ",\n"
  ))
  out <- paste(
    "ERROR: compilation failed for package ‘backports’",
    "ERROR: compilation failed for package ‘S7’",
    "ERROR: compilation failed for package ‘mine’",
    sep = "\n"
  )
  err <- tryCatch(
    abort_stage(list(status = 1L, output = out), out, root),
    error = function(e) cli::ansi_strip(conditionMessage(e))
  )
  flat <- gsub("\\s+", " ", err)
  expect_match(flat, "renv::record(c(\"backports\", \"S7\")", fixed = TRUE)
  expect_match(flat, "names for mine.", fixed = TRUE)
})

test_that("restore_failures() reads renv's failed list in both quote styles", {
  out <- paste(
    "noise",
    "Error: failed to install \"Matrix\", \"rpart\"",
    "Error: failed to install “forecast”, “car”",
    sep = "\n"
  )
  expect_identical(
    restore_failures(out), list(pkgs = c("forecast", "car"), complete = TRUE)
  )
  cut <- "Error: failed to install \"Matrix\", \"rvg\","
  expect_false(restore_failures(cut)$complete)
  expect_null(restore_failures("boom\n"))
})

# The tail of a real setup log (2026-11-24): renv failed on a pin the
# repository no longer had, then printed a traceback whose last frame quotes
# the format string. Read from that frame, the failure named no package and
# healing aborted on its first round instead of leaving arrow out.
test_that("restore_failures() reads past renv's traceback to the package", {
  out <- paste(
    paste0(
      "- [arrow]: failed to find source for 'arrow 22.0.0.1' ",
      "in package repositories"
    ),
    "You may need to manually download and install these packages.",
    "\033[?25hError: failed to install \"arrow\"",
    "Traceback (most recent calls last):",
    "4: renv::restore(project = \"/studies/x\",",
    " prompt = FALSE, repos = hvtir_repos)",
    "3: renv_restore_run_actions(project, diff, current, lockfile, rebuild,",
    " strict, descriptions, retry)",
    paste0(
      "2: stopf(\"failed to install %s\", ",
      "paste(dQuote(failed), collapse = \", \"))"
    ),
    "1: stop(sprintf(fmt, ...), call. = call.)",
    "Execution halted",
    sep = "\n"
  )
  expect_identical(
    restore_failures(out), list(pkgs = "arrow", complete = TRUE)
  )
  failures <- classify_failures(out)
  expect_identical(failures$package, "arrow")
  plan <- plan_round(
    failures, c(arrow = NA_character_), character(), character(),
    essential = "hvtiR", upgrade = TRUE, stuck = FALSE
  )
  expect_identical(plan$drop$package, "arrow")
  expect_length(plan$stop, 0L)
  # A traceback alone names no package.
  expect_null(restore_failures(
    "2: stopf(\"failed to install %s\", paste(dQuote(failed)))\n"
  ))
})

auth_out <- function(failed) {
  paste(
    "- GitHub authentication credentials are not available.",
    paste0("Error: failed to install ", failed),
    sep = "\n"
  )
}

auth_err <- function(out, root) {
  tryCatch(
    abort_stage(list(status = 1L, output = out), out, root),
    error = function(e) cli::ansi_strip(conditionMessage(e))
  )
}

test_that("no token hint when every failed package is from a repository", {
  root <- withr::local_tempdir()
  write_lock(root, paste(repo_record("forecast"), repo_record("car"),
                         sep = ",\n"))
  err <- auth_err(auth_out("\"forecast\", \"car\""), root)
  expect_no_match(err, "create_github_token")
})

test_that("the token hint names a failed GitHub-locked package", {
  root <- withr::local_tempdir()
  write_lock(root, paste(repo_record("car"), github_record, sep = ",\n"))
  err <- auth_err(auth_out("\"car\", \"ggRandomForests\""), root)
  expect_match(err, "create_github_token")
  expect_match(gsub("\\s+", " ", err), "to restore ggRandomForests")
})

test_that("a truncated failed list keeps the token hint", {
  root <- withr::local_tempdir()
  write_lock(root, repo_record("car"))
  err <- auth_err(auth_out("\"car\","), root)
  expect_match(err, "create_github_token")
})

test_that("a failed install without that error carries no hint", {
  root <- withr::local_tempdir()
  local_setup(run_status = 1L, run_output = "boom\n")
  expect_error(
    setup("A study", 7L, root = root), "boom"
  )
  err <- tryCatch(setup("A study", 7L, root = root), error = conditionMessage)
  expect_no_match(err, "create_github_token")
})

test_that("child 2 fills LinkingTo gaps, guards the lock, then snapshots", {
  expr <- finish_expr("/tmp", c(pkgA = "1.0"))
  at <- anchor_at(expr)
  expect_true(at("before <- ") < at("LinkingTo"))
  # The fill installs through renv, which can move a locked package, so the
  # guard follows it.
  expect_true(at("LinkingTo") < at("changed <- "))
  expect_true(at("changed <- ") < at("packages = changed"))
  expect_true(at("packages = changed") < at("HVTIR_CHANGED="))
  expect_true(at("HVTIR_CHANGED=") < at("quit(status = 3L"))
  expect_true(at("quit(status = 3L") < at("renv::snapshot("))
  expect_true(at("renv::snapshot(") < at("HVTIR_LIB="))
  expect_match(expr, "pkgA", fixed = TRUE)
})

# The LinkingTo fill, run against a temporary library.

run_fill <- function(lib) {
  env <- new.env()
  env$lib <- lib
  env$out <- character()
  env$installed <- NULL
  env$fake_install <- function(x, ...) assign("installed", x, envir = env)
  # Defined in setup.R; lintr cannot resolve it across source files.
  # nolint next: object_usage_linter.
  eval(parse(text = linking_expr("lib", "/tmp", "fake_install")), env)
  env$installed
}

fake_pkg <- function(lib, name, ...) {
  dir.create(file.path(lib, name))
  writeLines(
    c(paste("Package:", name), "Version: 1.0", "Title: x", ...),
    file.path(lib, name, "DESCRIPTION")
  )
}

test_that("the LinkingTo fill selects the missing build-time package", {
  lib <- withr::local_tempdir()
  fake_pkg(lib, "fakeUser", "LinkingTo: fakeLinkDep (>= 0.2.0), fakeHere")
  fake_pkg(lib, "fakeHere")
  expect_identical(run_fill(lib), "fakeLinkDep")
})

test_that("the LinkingTo fill installs nothing when all are present", {
  lib <- withr::local_tempdir()
  fake_pkg(lib, "fakeUser", "LinkingTo: fakeLinkDep")
  fake_pkg(lib, "fakeLinkDep")
  expect_null(run_fill(lib))
  empty <- withr::local_tempdir()
  expect_null(run_fill(empty))
})

test_that("a locked package moved by the install stops, lockfile unchanged", {
  root <- withr::local_tempdir()
  local_setup(
    run_status = 3L,
    run_output = "HVTIR_CHANGED=pkgA:1.0->2.0,pkgC:0.1->0.2\n"
  )
  expect_error(setup("A study", 7L, root = root), "pkgA")
  err <- tryCatch(setup("A study", 7L, root = root), error = conditionMessage)
  expect_match(err, "1.0", fixed = TRUE)
  expect_match(err, "2.0", fixed = TRUE)
  expect_match(err, "pkgC", fixed = TRUE)
  expect_match(err, "unchanged", fixed = TRUE)
  expect_match(err, "upgrade = TRUE", fixed = TRUE)
  expect_match(err, "the default", fixed = TRUE)
  expect_match(err, "upgrade = FALSE", fixed = TRUE)
  expect_no_match(err, "update", fixed = TRUE)
})

test_that("the LinkingTo fill defaults to renv::install, with no test hook", {
  code <- linking_expr("lib", "/tmp")
  expect_match(code, "renv::install(need", fixed = TRUE)
  expect_no_match(code, "link_install", fixed = TRUE)
})

# The guard and its cleanup, run against a temporary library.

run_guard <- function(lib, before, sha, libpkgs, restore_error = NULL,
                      upgrade = FALSE) {
  env <- new.env()
  env$upgrade <- upgrade
  env$lib <- lib
  env$before <- before
  env$sha <- sha
  env$libpkgs <- libpkgs
  env$restored <- NULL
  env$fake_restore <- function(project, packages, prompt) {
    if (!is.null(restore_error)) stop(restore_error)
    assign("restored", packages, envir = env)
  }
  # Defined in setup.R; lintr cannot resolve it across source files.
  # nolint next: object_usage_linter.
  code <- guard_expr(deparse1("/tmp"))
  code <- sub("renv::restore(", "fake_restore(", code, fixed = TRUE)
  code <- sub("quit(status = 3L, save = 'no')", "cat('QUIT\\n')", code,
              fixed = TRUE)
  out <- paste(capture.output(eval(parse(text = code), env)), collapse = "\n")
  list(out = out, restored = env$restored)
}

sha_pkg <- function(lib, name, sha) {
  fake_pkg(lib, name, paste("RemoteSha:", sha))
}

test_that("the guard trips when RemoteSha moved and Version did not", {
  lib <- withr::local_tempdir()
  sha_pkg(lib, "pkgA", "bbb")
  res <- run_guard(lib, c(pkgA = "1.0"), c(pkgA = "aaa"), "pkgA")
  expect_match(res$out, "QUIT", fixed = TRUE)
  expect_match(res$out, "HVTIR_CHANGED=pkgA", fixed = TRUE)
  expect_identical(res$restored, "pkgA")
})

test_that("the guard passes when Version and RemoteSha both match", {
  lib <- withr::local_tempdir()
  sha_pkg(lib, "pkgA", "aaa")
  fake_pkg(lib, "pkgB")
  res <- run_guard(
    lib, c(pkgA = "1.0", pkgB = "1.0"), c(pkgA = "aaa", pkgB = ""),
    c("pkgA", "pkgB")
  )
  expect_identical(res$out, "")
  expect_null(res$restored)
})

test_that("a guard trip removes what this run added and keeps the rest", {
  lib <- withr::local_tempdir()
  sha_pkg(lib, "pkgA", "bbb")
  fake_pkg(lib, "kept")
  fake_pkg(lib, "pakAdded")
  res <- run_guard(lib, c(pkgA = "1.0"), c(pkgA = "aaa"), c("pkgA", "kept"))
  expect_false(dir.exists(file.path(lib, "pakAdded")))
  expect_true(dir.exists(file.path(lib, "kept")))
  expect_true(dir.exists(file.path(lib, "pkgA")))
  expect_identical(res$restored, "pkgA")
  expect_no_match(res$out, "RESTOREFAIL", fixed = TRUE)
})

test_that("a failed rollback restore is named and the guard still exits 3", {
  lib <- withr::local_tempdir()
  sha_pkg(lib, "pkgA", "bbb")
  res <- run_guard(
    lib, c(pkgA = "1.0"), c(pkgA = "aaa"), "pkgA", restore_error = "no token"
  )
  expect_match(res$out, "HVTIR_RESTOREFAIL=pkgA", fixed = TRUE)
  expect_match(res$out, "no token", fixed = TRUE)
  expect_match(res$out, "HVTIR_CHANGED=pkgA", fixed = TRUE)
  expect_match(res$out, "QUIT", fixed = TRUE)
})

test_that("the guard compares versions as versions, not strings", {
  lib <- withr::local_tempdir()
  fake_pkg(lib, "pkgA")
  writeLines(c("Package: pkgA", "Version: 1.2-5", "Title: x"),
             file.path(lib, "pkgA", "DESCRIPTION"))
  res <- run_guard(lib, c(pkgA = "1.2-5"), c(pkgA = ""), "pkgA")
  expect_identical(res$out, "")
  expect_null(res$restored)
  res <- run_guard(lib, c(pkgA = "1.2-6"), c(pkgA = ""), "pkgA")
  expect_match(res$out, "HVTIR_CHANGED=pkgA", fixed = TRUE)
})

test_that("the guard finds a recommended package in the system library", {
  lib <- withr::local_tempdir()
  sys <- withr::local_tempdir()
  fake_pkg(sys, "mgcv")
  withr::local_libpaths(sys, action = "prefix")
  res <- run_guard(lib, c(mgcv = "1.0"), c(mgcv = ""), character(0))
  expect_identical(res$out, "")
  expect_null(res$restored)
  res <- run_guard(lib, c(nowhere = "1.0"), c(nowhere = ""), character(0))
  expect_match(res$out, "HVTIR_CHANGED=nowhere:1.0->NA", fixed = TRUE)
})

test_that("with upgrade the guard reports the moves and does not roll back", {
  lib <- withr::local_tempdir()
  sha_pkg(lib, "pkgA", "bbb")
  fake_pkg(lib, "pakAdded")
  res <- run_guard(
    lib, c(pkgA = "0.9"), c(pkgA = "aaa"), "pkgA", upgrade = TRUE
  )
  expect_match(res$out, "HVTIR_MOVED=pkgA:0.9->1.0", fixed = TRUE)
  expect_match(res$out, "RemoteSha aaa->bbb", fixed = TRUE)
  expect_no_match(res$out, "QUIT", fixed = TRUE)
  expect_no_match(res$out, "HVTIR_CHANGED", fixed = TRUE)
  expect_null(res$restored)
  expect_true(dir.exists(file.path(lib, "pakAdded")))
})

test_that("child 2 carries the upgrade flag", {
  expect_match(finish_expr("/tmp", c(pkgA = "1.0")),
               "upgrade <- TRUE", fixed = TRUE)
  expect_match(finish_expr("/tmp", c(pkgA = "1.0"), upgrade = FALSE),
               "upgrade <- FALSE", fixed = TRUE)
})

test_that("setup() by default reports the moves and carries on", {
  root <- withr::local_tempdir()
  log <- local_setup(
    run_output = paste0(
      "HVTIR_MOVED=pkgA:0.9->1.0,pkgB:1.0->2.0 (RemoteSha aaa->bbb)\n",
      "HVTIR_LIB=@LIB@\n"
    )
  )
  expect_message(
    setup("A study", 7L, root = root), "pkgB"
  )
  expect_match(log$expr, "upgrade <- TRUE", fixed = TRUE)
  expect_identical(utils::tail(log$steps, 1L), "open")
  expect_false("upgrade" %in% names(log$setup_args))
  log <- local_setup()
  setup("A study", 7L, root = root, upgrade = FALSE)
  expect_match(log$expr, "upgrade <- FALSE", fixed = TRUE)
})

test_that("moves are grouped: the family, then the dependencies it needs", {
  mixed <- grouped_moves(c(
    "hvtiRutilities:0.3.0->1.5.8 (RemoteSha 5585df8->eedc575)",
    "officer:0.7.4->0.7.7"
  ))
  expect_identical(
    unname(mixed),
    c("Family packages",
      "hvtiRutilities 0.3.0 -> 1.5.8 (RemoteSha 5585df8 -> eedc575)",
      "Dependencies the family needs", "officer 0.7.4 -> 0.7.7")
  )
  fam <- grouped_moves(c("hvtiR:1.0->1.1", "hvtiRutilities:1->2"))
  expect_identical(sum(names(fam) == "i"), 1L)
  expect_identical(unname(fam)[1L], "Family packages")
  deps <- grouped_moves("officer:0.7.4->0.7.7")
  expect_identical(unname(deps)[1L], "Dependencies the family needs")
  expect_length(deps, 2L)
})

test_that("the abort lists a guard trip in the same two groups", {
  root <- withr::local_tempdir()
  local_setup(
    run_status = 3L,
    run_output = paste0(
      "HVTIR_CHANGED=hvtiRutilities:0.3.0->1.5.8,officer:0.7.4->0.7.7\n"
    )
  )
  err <- tryCatch(
    setup("A study", 7L, root = root, upgrade = FALSE),
    error = conditionMessage
  )
  expect_match(err, "Family packages", fixed = TRUE)
  expect_match(err, "Dependencies the family needs", fixed = TRUE)
  expect_match(err, "officer 0.7.4 -> 0.7.7", fixed = TRUE)
})

test_that("child 1 reports RemoteSha and the library's packages", {
  expr <- restore_expr("/tmp")
  at <- anchor_at(expr)
  expect_match(expr, "RemoteSha", fixed = TRUE)
  expect_true(at("renv::restore(") < at("HVTIR_LIBPKGS="))
})

test_that("the lockfile read reports repos, else the session's", {
  expr <- locked_expr("/tmp")
  expect_match(expr, "HVTIR_REPOS=", fixed = TRUE)
  expect_match(expr, "$R$Repositories", fixed = TRUE)
  expect_match(expr, "getOption('repos')", fixed = TRUE)
})

test_that("child 2 is given the library's packages and the locked SHAs", {
  expr <- finish_expr(
    "/tmp", c(pkgA = "1.0"), c(pkgA = "abc"), libpkgs = c("pkgA", "kept")
  )
  expect_match(expr, "abc", fixed = TRUE)
  expect_match(expr, "kept", fixed = TRUE)
})

test_that("setup parses sha, library packages and repos from child 1", {
  root <- withr::local_tempdir()
  writeLines("{}", file.path(root, "renv.lock"))
  log <- local_setup(
    locked = c("pkgA", "pkgB"),
    lock_repos = "CRAN=https://cran.example;P=https://p.example",
    restore_output = paste0(
      "HVTIR_LIB=@LIB@\nHVTIR_LOCKVER=pkgA:1.0:abc,pkgB:2.0:\n",
      "HVTIR_LIBPKGS=pkgA,pkgB\n"
    )
  )
  setup("A study", 7L, root = root)
  expect_identical(
    log$pak_lib[[1L]]$repos,
    c(CRAN = "https://cran.example", P = "https://p.example")
  )
  expect_match(log$expr, "pkgA", fixed = TRUE)
  expect_match(log$expr, "abc", fixed = TRUE)
  expect_match(log$expr, "pkgB", fixed = TRUE)
})

test_that("setup names an installed extra to pak only when it is missing", {
  # pak upgrades any package it is named, so an unlocked arrow already in the
  # library went to the newest release, which this server could not build.
  root <- withr::local_tempdir()
  log <- local_setup(
    restore_output = paste0(
      "HVTIR_LIB=@LIB@\nHVTIR_LOCKVER=\n",
      "HVTIR_LIBPKGS=arrow,hvtiPlotR\n"
    )
  )
  setup("A study", 7L, root = root)
  specs <- unlist(lapply(log$pak_lib, `[[`, "specs"))
  expect_false("arrow" %in% specs)
  expect_true("quarto" %in% specs)
  expect_true(install_specs("hvtiPlotR") %in% specs)
})

test_that("pak_install_lib sets the study's repos around the install", {
  seen <- NULL
  skip_if_not_installed("pak")
  local_mocked_bindings(
    pkg_install = function(...) {
      seen <<- getOption("repos")
      invisible(NULL)
    },
    .package = "pak"
  )
  before <- getOption("repos")
  pak_install_lib("x", "/tmp", repos = c(CRAN = "https://cran.example"))
  expect_identical(seen, c(CRAN = "https://cran.example"))
  expect_identical(getOption("repos"), before)
})

test_that("a guard trip names the outcome: restored, or not restorable", {
  root <- withr::local_tempdir()
  local_setup(
    run_status = 3L,
    run_output = "HVTIR_CHANGED=pkgA:1.0->2.0\n"
  )
  err <- tryCatch(setup("A study", 7L, root = root), error = conditionMessage)
  expect_match(err, "unchanged", fixed = TRUE)
  expect_match(err, "added", fixed = TRUE)
  expect_match(err, "removed", fixed = TRUE)
  expect_match(err, "restored", fixed = TRUE)
  local_setup(
    run_status = 3L,
    run_output = paste0(
      "HVTIR_RESTOREFAIL=pkgA\nHVTIR_RESTOREERR=no token\n",
      "HVTIR_CHANGED=pkgA:1.0->2.0\n"
    )
  )
  err <- tryCatch(setup("A study", 7L, root = root), error = conditionMessage)
  expect_match(err, "could not be restored", fixed = TRUE)
  expect_match(err, "pkgA", fixed = TRUE)
  expect_match(err, "token", fixed = TRUE)
  expect_match(err, "create_github_token", fixed = TRUE)
  expect_match(err, "unchanged", fixed = TRUE)
})

test_that("a malformed _study.yml is not mistaken for no study", {
  local_setup(root_error = "malformed YAML in _study.yml")
  withr::local_dir(withr::local_tempdir())
  writeLines("study: [", "_study.yml")
  expect_error(setup("A study", 7L), "malformed YAML")
})

test_that("no _study.yml stops and asks for root, writing nothing", {
  log <- local_setup()
  withr::local_dir(withr::local_tempdir())
  expect_error(setup("A study", 7L), "root")
  expect_identical(log$steps, character(0))
  expect_length(list.files(getwd(), all.files = TRUE, no.. = TRUE), 0L)
})

test_that("no _study.yml stops before hvtiRutilities can be installed", {
  local_mocked_bindings(
    installed_version = function(...) NA_character_,
    install_members = function(...) stop("must not be reached"),
    session_library = function() "/nonexistent/session/lib",
    renv_state = function(...) "installed"
  )
  withr::local_dir(withr::local_tempdir())
  expect_error(setup("A study", 7L), "[Pp]ass .*root")
})

test_that("by default setup() leaves RStudio's preferences alone", {
  root <- withr::local_tempdir()
  log <- local_setup()
  setup("A study", 7L, root = root)
  expect_false("prefs" %in% log$steps)
  expect_true("study_setup" %in% log$steps)
})

test_that("workspace_prefs = FALSE leaves RStudio's preferences alone", {
  root <- withr::local_tempdir()
  log <- local_setup()
  setup("A study", 7L, root = root, workspace_prefs = FALSE)
  expect_false("prefs" %in% log$steps)
  expect_true("study_setup" %in% log$steps)
})

test_that("a workspace_prefs that is not a flag stops before any step", {
  root <- withr::local_tempdir()
  log <- local_setup()
  for (bad in list(NA, "no", c(TRUE, FALSE), NULL)) {
    expect_error(
      setup("A study", 7L, root = root, workspace_prefs = bad),
      "workspace_prefs"
    )
  }
  expect_identical(log$steps, character(0))
})

# A fresh R outside any project that cannot load hvtiR: setup() then refuses,
# as it did before it could start that session itself.
no_fresh_r <- function(script, capture = FALSE) {
  list(status = 0L, output = "HVTIR_VERSION=FALSE")
}

test_that("the guard's offered command keeps workspace_prefs either way", {
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = no_fresh_r
  )
  withr::local_envvar(RENV_PROJECT = "/studies/demo")
  err <- tryCatch(
    setup("A study", 7L, workspace_prefs = TRUE),
    error = conditionMessage
  )
  expect_match(err, "workspace_prefs = TRUE", fixed = TRUE)
  # The command may run under an hvtiR whose default was TRUE, so an explicit
  # FALSE is quoted too.
  err <- tryCatch(
    setup("A study", 7L, workspace_prefs = FALSE),
    error = conditionMessage
  )
  expect_match(err, "workspace_prefs = FALSE", fixed = TRUE)
})

test_that("the guard's offered command keeps upgrade = FALSE", {
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = no_fresh_r
  )
  withr::local_envvar(RENV_PROJECT = "/studies/demo")
  err <- tryCatch(
    setup("A study", 7L, upgrade = FALSE),
    error = conditionMessage
  )
  # Copied without it, a study in revision moves its locked versions.
  expect_match(
    gsub("\\s+", " ", err), "7L, workspace_prefs = FALSE, upgrade = FALSE)",
    fixed = TRUE
  )
})

test_that("the guard's offered command binds ... as setup() bound it", {
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = no_fresh_r
  )
  withr::local_envvar(RENV_PROJECT = "/studies/demo")
  offered <- function(...) {
    err <- gsub("\\s+", " ", tryCatch(setup(...), error = conditionMessage))
    cmd <- regmatches(err, regexpr("hvtiR::setup\\([^`]*\\)", err))
    as.list(match.call(setup, parse(text = cmd)[[1L]]))
  }
  # Left off the command, these formals would take the argument instead: an
  # unnamed one by position, and `a` by partial matching.
  unnamed <- offered(
    "A study", 7L, root = "/studies/demo",
    adopt = FALSE, upgrade = TRUE, workspace_prefs = TRUE, "kept"
  )
  expect_false(unnamed$adopt)
  expect_true(unnamed$upgrade)
  expect_true(unnamed$workspace_prefs)
  expect_identical(unname(unnamed[names(unnamed) == ""][-1L]), list("kept"))

  partial <- offered("A study", 7L, adopt = FALSE, a = "kept")
  expect_false(partial$adopt)
  expect_identical(partial$a, "kept")
})

test_that("the guard's offered command keeps what ... carries", {
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = no_fresh_r
  )
  withr::local_envvar(RENV_PROJECT = "/studies/demo")
  err <- tryCatch(
    setup("A study", 7L, cleanup = FALSE, identity_source = "manual"),
    error = conditionMessage
  )
  # Copied without these, a typed identity reads as verified and adopting
  # deletes every tp.* file, so they must sit inside the call itself.
  expect_match(
    gsub("\\s+", " ", err),
    'upgrade = TRUE, cleanup = FALSE, identity_source = "manual")',
    fixed = TRUE
  )
})
# setup() from inside the study: the guard comes before anything installs.

test_that("setup aborts with renv active, before anything can install", {
  seen <- character(0)
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = no_fresh_r,
    utilities_fn = function(name) {
      seen <<- c(seen, "utilities_fn")
      stop("must not be reached")
    },
    pak_install = function(specs) {
      seen <<- c(seen, "pak_install")
      stop("must not be reached")
    },
    install_members = function(...) {
      seen <<- c(seen, "install_members")
      stop("must not be reached")
    },
    session_library = function() "/nonexistent/session/lib"
  )
  withr::local_envvar(RENV_PROJECT = "/studies/demo")
  err <- tryCatch(setup("A study", 7L), error = conditionMessage)
  expect_match(err, "/studies/demo", fixed = TRUE)
  expect_match(err, "root =", fixed = TRUE)
  expect_match(err, "outside", fixed = TRUE)
  expect_match(err, "A study", fixed = TRUE)
  expect_match(err, "study_tracker_id = 7L", fixed = TRUE)
  expect_match(err, "Close Project", fixed = TRUE)
  expect_identical(seen, character(0))
})

test_that("an explicit root is named in the message when renv is active", {
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = no_fresh_r,
    utilities_fn = function(name) stop("must not be reached")
  )
  withr::local_envvar(RENV_PROJECT = "/studies/demo")
  err <- tryCatch(
    setup("A study", 7L, root = "/studies/other"), error = conditionMessage
  )
  expect_match(err, "/studies/other", fixed = TRUE)
  expect_match(err, "Close Project", fixed = TRUE)
  err <- tryCatch(
    setup("A study", 7L, root = "/studies/other", adopt = TRUE),
    error = conditionMessage
  )
  expect_match(err, "adopt = TRUE", fixed = TRUE)
})

test_that("a session in another project names that project, not loaded ones", {
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = no_fresh_r,
    utilities_fn = function(name) stop("must not be reached")
  )
  withr::local_envvar(RENV_PROJECT = "/studies/demo")
  err <- tryCatch(
    setup("A study", 7L, root = "/studies/other"), error = conditionMessage
  )
  expect_match(err, "another project", fixed = TRUE)
  expect_match(err, "/studies/demo", fixed = TRUE)
  expect_no_match(err, "this session has loaded", fixed = TRUE)
  # The study's own project keeps the original reason.
  err <- tryCatch(
    setup("A study", 7L, root = "/studies/demo"), error = conditionMessage
  )
  expect_match(err, "this session has loaded", fixed = TRUE)
  expect_no_match(err, "another project", fixed = TRUE)
})

test_that("an old hvtiRutilities and root NULL install nothing first", {
  installed <- FALSE
  root <- withr::local_tempdir()
  dir.create(file.path(root, "renv", "library"), recursive = TRUE)
  local_mocked_bindings(
    renv_state = function(...) "installed",
    run_outside_project = no_fresh_r,
    installed_version = function(pkg) "0.3.0",
    cheap_study_root = function() root,
    install_members = function(...) installed <<- TRUE,
    pak_install = function(...) installed <<- TRUE,
    session_library = function() file.path(root, "renv", "library")
  )
  expect_error(setup("A study", 7L), "outside")
  expect_false(installed)
})

# setup() from inside a project starts a fresh R outside any project itself.

# An absolute root as setup() passes it to the fresh R: on Windows
# "/studies/demo" gains the drive of the working directory.
passed_root <- function(path) {
  normalizePath(path, winslash = "/", mustWork = FALSE)
}

# Stands in for run_outside_project(): records each script, answers the
# check for hvtiR with `found` (the version the fresh R loads, or "FALSE"),
# and saves `result` where the run asks.
fresh_r <- function(log, found = format(utils::packageVersion("hvtiR")),
                    status = 0L) {
  function(script, capture = FALSE) {
    code <- readLines(script)
    log$scripts <- c(log$scripts, list(code))
    if (capture) {
      return(list(status = 0L, output = paste0("HVTIR_VERSION=", found)))
    }
    save_line <- grep("^saveRDS\\(", code, value = TRUE)
    if (status == 0L) saveRDS(log$result, parse(text = save_line)[[1L]]$file)
    list(status = status, output = "")
  }
}

test_that("setup inside the study's project reruns itself outside it", {
  log <- new.env()
  log$result <- structure(list(n = 1L), healed = data.frame())
  opened <- NULL
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = fresh_r(log),
    utilities_fn = function(name) stop("must not be reached"),
    pak_install = function(specs) stop("must not be reached"),
    open_project = function(root) opened <<- root,
    set_workspace_prefs = function() log$prefs <- TRUE
  )
  withr::local_envvar(RENV_PROJECT = "/studies/demo", HVTIR_SETUP_CHILD = NA)
  out <- setup(
    "A study", 7L, adopt = TRUE, cleanup = FALSE, workspace_prefs = TRUE
  )
  expect_identical(out, log$result)
  # The check for hvtiR, then the run.
  expect_length(log$scripts, 2L)
  run <- gsub("\\s+", " ", paste(log$scripts[[2L]], collapse = " "))
  expect_match(
    run, paste0('hvtiR::setup(root = "', passed_root("/studies/demo"), '"'),
    fixed = TRUE
  )
  expect_match(run, "adopt = TRUE", fixed = TRUE)
  expect_match(run, "cleanup = FALSE", fixed = TRUE)
  # RStudio's preferences belong to this session; the child has no RStudio.
  expect_match(run, "workspace_prefs = FALSE", fixed = TRUE)
  expect_true(isTRUE(log$prefs))
  expect_identical(opened, passed_root("/studies/demo"))
})

test_that("a session in another project reruns setup for the named root", {
  log <- new.env()
  log$result <- list()
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = fresh_r(log),
    open_project = function(root) NULL,
    set_workspace_prefs = function() NULL
  )
  withr::local_envvar(RENV_PROJECT = "/studies/demo", HVTIR_SETUP_CHILD = NA)
  setup("A study", 7L, root = "/studies/other")
  run <- paste(log$scripts[[2L]], collapse = " ")
  expect_match(
    run, paste0('root = "', passed_root("/studies/other"), '"'), fixed = TRUE
  )
})

test_that("the adopt question the fresh R cannot ask is asked here", {
  root <- withr::local_tempdir()
  writeLines("study: x", file.path(root, "_study.yml"))
  log <- new.env()
  log$result <- list()
  asked <- NULL
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = fresh_r(log),
    is_interactive = function() TRUE,
    ask_adopt_project = function(question) {
      asked <<- question
      TRUE
    },
    open_project = function(root) NULL,
    set_workspace_prefs = function() NULL
  )
  withr::local_envvar(RENV_PROJECT = root, HVTIR_SETUP_CHILD = NA)
  setup("A study", 7L)
  expect_match(asked, "already has a _study.yml", fixed = TRUE)
  # Adopting cleans by default, so the question says what it deletes.
  expect_match(asked, "deletes the tp.* files", fixed = TRUE)
  expect_match(asked, "config.fixtemplates", fixed = TRUE)
  expect_match(
    paste(log$scripts[[2L]], collapse = " "), "adopt = TRUE", fixed = TRUE
  )
})

test_that("cleanup = FALSE reaches the fresh R and leaves the question", {
  root <- withr::local_tempdir()
  writeLines("study: x", file.path(root, "_study.yml"))
  log <- new.env()
  log$result <- list()
  asked <- NULL
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = fresh_r(log),
    is_interactive = function() TRUE,
    ask_adopt_project = function(question) {
      asked <<- question
      TRUE
    },
    open_project = function(root) NULL,
    set_workspace_prefs = function() NULL
  )
  withr::local_envvar(RENV_PROJECT = root, HVTIR_SETUP_CHILD = NA)
  setup("A study", 7L, cleanup = FALSE)
  expect_false(grepl("deletes", asked, fixed = TRUE))
  run <- paste(log$scripts[[2L]], collapse = " ")
  expect_match(run, "adopt = TRUE", fixed = TRUE)
  expect_match(run, "cleanup = FALSE", fixed = TRUE)
})

test_that("declining to adopt before the rerun runs nothing", {
  root <- withr::local_tempdir()
  writeLines("study: x", file.path(root, "_study.yml"))
  log <- new.env()
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = fresh_r(log),
    is_interactive = function() TRUE,
    ask_adopt_project = function(question) FALSE
  )
  withr::local_envvar(RENV_PROJECT = root, HVTIR_SETUP_CHILD = NA)
  expect_error(setup("A study", 7L), class = "hvtiR_adopt_declined")
  # Only the check for hvtiR ran.
  expect_length(log$scripts, 1L)
})

test_that("the adopt question defaults to Yes, so Enter alone adopts", {
  asked <- NULL
  local_mocked_bindings(
    askYesNo = function(msg, default = TRUE, ...) {
      asked <<- default
      default
    },
    .package = "utils"
  )
  expect_true(ask_adopt_project("Adopt it?"))
  expect_true(asked)
})

test_that("setup refuses when a fresh R cannot load hvtiR", {
  log <- new.env()
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = fresh_r(log, found = "FALSE"),
    utilities_fn = function(name) stop("must not be reached")
  )
  withr::local_envvar(RENV_PROJECT = "/studies/demo", HVTIR_SETUP_CHILD = NA)
  err <- tryCatch(setup("A study", 7L), error = conditionMessage)
  expect_match(err, "cannot load", fixed = TRUE)
  expect_match(err, "Close Project", fixed = TRUE)
  expect_match(
    err, paste0('hvtiR::setup(root = "', passed_root("/studies/demo"), '"'),
    fixed = TRUE
  )
  # Only the check ran.
  expect_length(log$scripts, 1L)
})

# A fresh R whose hvtiR is `versions[[1]]` until the update runs, then
# `versions[[2]]`. The update script returns `update_status`; the relaunch
# saves `log$result`.
stale_fresh_r <- function(log, versions, update_status = 0L,
                          installed = versions[[2L]]) {
  updated <- FALSE
  function(script, capture = FALSE) {
    code <- readLines(script)
    log$scripts <- c(log$scripts, list(code))
    if (capture) {
      found <- versions[[if (updated) 2L else 1L]]
      return(list(status = 0L, output = paste0("HVTIR_VERSION=", found)))
    }
    if (any(grepl("pak::pak(", code, fixed = TRUE))) {
      updated <<- update_status == 0L
      if (updated) {
        out <- parse(text = code[[1L]])[[1L]][[3L]]
        writeLines(c("/home/u/R/library", installed), out)
      }
      return(list(status = update_status, output = ""))
    }
    save_line <- grep("^saveRDS\\(", code, value = TRUE)
    saveRDS(log$result, parse(text = save_line)[[1L]]$file)
    list(status = 0L, output = "")
  }
}

test_that("setup updates a fresh R's older hvtiR, then reruns", {
  log <- new.env()
  log$result <- list()
  mine <- format(utils::packageVersion("hvtiR"))
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = stale_fresh_r(log, list("1.0.0", mine)),
    open_project = function(root) NULL,
    set_workspace_prefs = function() NULL
  )
  withr::local_envvar(RENV_PROJECT = "/studies/demo", HVTIR_SETUP_CHILD = NA)
  expect_identical(setup("A study", 7L), list())
  # Check, update, check again, rerun.
  expect_length(log$scripts, 4L)
  expect_true(any(grepl(
    "pak::pak(\"ehrlinger/hvtiR\", lib = lib", log$scripts[[2L]], fixed = TRUE
  )))
  # A site, system or unwritable first library sends it to the user library.
  expect_true(any(grepl("R_LIBS_USER", log$scripts[[2L]], fixed = TRUE)))
})

test_that("setup says main is older when the update worked but fell short", {
  log <- new.env()
  mine <- utils::packageVersion("hvtiR")
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = stale_fresh_r(log, list("1.0.0", "1.0.1")),
    open_project = function(root) stop("must not be reached")
  )
  withr::local_envvar(RENV_PROJECT = "/studies/demo", HVTIR_SETUP_CHILD = NA)
  err <- tryCatch(setup("A study", 7L), error = conditionMessage)
  expect_match(err, "1.0.1", fixed = TRUE)
  expect_match(err, "development build", fixed = TRUE)
  expect_no_match(err, "Updating it there failed", fixed = TRUE)
  # Check, update, check again; no rerun.
  expect_length(log$scripts, 3L)
})

test_that("setup names a library that shadows the updated hvtiR", {
  log <- new.env()
  mine <- format(utils::packageVersion("hvtiR"))
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = stale_fresh_r(
      log, list("1.0.0", "1.0.0"), installed = mine
    ),
    open_project = function(root) stop("must not be reached")
  )
  withr::local_envvar(RENV_PROJECT = "/studies/demo", HVTIR_SETUP_CHILD = NA)
  err <- tryCatch(setup("A study", 7L), error = conditionMessage)
  expect_match(err, "/home/u/R/library", fixed = TRUE)
  expect_match(err, "ahead of it", fixed = TRUE)
  expect_no_match(err, "development build", fixed = TRUE)
})

# Evaluate update_lib_lines() with .libPaths() and the shared libraries
# replaced, and return the library it picks.
pick_update_lib <- function(paths, site) {
  env <- new.env()
  env$.libPaths <- function() paths
  env$.Library.site <- site
  env$.Library <- site
  eval(parse(text = update_lib_lines()), env)
  env$lib
}

test_that("the hvtiR update picks the user library over a shared one", {
  tmp <- withr::local_tempdir()
  user <- file.path(tmp, "user")
  site <- file.path(tmp, "site")
  dir.create(user)
  dir.create(site)
  # A writable first library that is not shared is used as it is.
  expect_identical(pick_update_lib(c(user, site), site), user)
  # A site library first, as when the user library was never created.
  fresh <- file.path(tmp, "fresh-user")
  withr::local_envvar(R_LIBS_USER = fresh)
  expect_identical(pick_update_lib(site, site), fresh)
  expect_true(dir.exists(fresh))
  # A first library that cannot be written to, such as a missing one.
  expect_identical(
    pick_update_lib(c(file.path(tmp, "absent"), site), site), fresh
  )
})

test_that("the hvtiR update stops when R_LIBS_USER names no library", {
  site <- withr::local_tempdir()
  for (value in c("NULL", "")) {
    withr::local_envvar(R_LIBS_USER = value)
    expect_error(pick_update_lib(site, site), "R_LIBS_USER", fixed = TRUE)
  }
})

test_that("setup refuses when the fresh R's older hvtiR cannot be updated", {
  log <- new.env()
  mine <- utils::packageVersion("hvtiR")
  older <- package_version("1.0.0")
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = stale_fresh_r(
      log, list(format(older), format(older)), update_status = 1L
    ),
    utilities_fn = function(name) stop("must not be reached"),
    open_project = function(root) stop("must not be reached")
  )
  withr::local_envvar(RENV_PROJECT = "/studies/demo", HVTIR_SETUP_CHILD = NA)
  err <- tryCatch(setup("A study", 7L), error = conditionMessage)
  # Both versions, the failed update, and the two ways out.
  expect_match(err, format(older), fixed = TRUE)
  expect_match(err, format(mine), fixed = TRUE)
  expect_match(err, "Updating it there failed", fixed = TRUE)
  expect_match(err, "hvtiR:::run_outside_project(f)", fixed = TRUE)
  expect_match(
    err, paste0('hvtiR::setup(root = "', passed_root("/studies/demo"), '"'),
    fixed = TRUE
  )
  # The check and the update ran; the older setup() never did.
  expect_length(log$scripts, 2L)
})

test_that("a fresh R with a newer hvtiR still reruns setup", {
  log <- new.env()
  log$result <- list()
  newer <- utils::packageVersion("hvtiR")
  newer <- package_version(paste0(newer$major + 1L, ".0.0"))
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = fresh_r(log, found = format(newer)),
    open_project = function(root) NULL,
    set_workspace_prefs = function() NULL
  )
  withr::local_envvar(RENV_PROJECT = "/studies/demo", HVTIR_SETUP_CHILD = NA)
  expect_identical(setup("A study", 7L), list())
  expect_length(log$scripts, 2L)
})

test_that("fresh_r_hvtir_version reads the version the fresh R prints", {
  answer <- function(output, status = 0L) {
    function(script, capture = FALSE) list(status = status, output = output)
  }
  local_mocked_bindings(run_outside_project = answer("HVTIR_VERSION=1.3.12\n"))
  expect_identical(fresh_r_hvtir_version(), package_version("1.3.12"))
  local_mocked_bindings(run_outside_project = answer("HVTIR_VERSION=FALSE\n"))
  expect_null(fresh_r_hvtir_version())
  # A profile's output around the answer, a date included, is ignored.
  local_mocked_bindings(run_outside_project = answer(
    "hello\nHVTIR_VERSION=1.4.0 \n2026-12-01"
  ))
  expect_identical(fresh_r_hvtir_version(), package_version("1.4.0"))
  local_mocked_bindings(
    run_outside_project = answer("HVTIR_VERSION=1.3.12", status = 1L)
  )
  expect_null(fresh_r_hvtir_version())
})

test_that("a failed run in the fresh R stops and opens nothing", {
  log <- new.env()
  opened <- FALSE
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = fresh_r(log, status = 1L),
    open_project = function(root) opened <<- TRUE,
    set_workspace_prefs = function() NULL
  )
  withr::local_envvar(RENV_PROJECT = "/studies/demo", HVTIR_SETUP_CHILD = NA)
  err <- tryCatch(setup("A study", 7L), error = conditionMessage)
  expect_match(err, "exit status 1", fixed = TRUE)
  expect_match(
    err, paste0('hvtiR::setup(root = "', passed_root("/studies/demo"), '"'),
    fixed = TRUE
  )
  expect_false(opened)
})

test_that("the fresh R itself never starts another", {
  started <- FALSE
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = function(...) {
      started <<- TRUE
      list(status = 0L, output = "TRUE")
    }
  )
  withr::local_envvar(RENV_PROJECT = "/studies/demo", HVTIR_SETUP_CHILD = "1")
  expect_error(setup("A study", 7L), "outside")
  expect_false(started)
})

test_that("relative paths reach the fresh R as this session's", {
  here <- withr::local_tempdir()
  withr::local_dir(here)
  log <- new.env()
  log$result <- list()
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = fresh_r(log),
    open_project = function(root) NULL,
    set_workspace_prefs = function() NULL
  )
  withr::local_envvar(RENV_PROJECT = "/studies/demo", HVTIR_SETUP_CHILD = NA)
  setup("A study", 7L, root = "new-study", adopt = TRUE, template_dir = "tpl")
  run <- paste(log$scripts[[2L]], collapse = " ")
  # Check where each path points, not how it is spelled: on Windows a folder
  # that does not exist yet keeps the working directory's 8.3 short form.
  wanted <- c(root = "new-study", template_dir = "tpl")
  for (name in names(wanted)) {
    p <- sub(paste0(".*", name, ' = "([^"]*)".*'), "\\1", run)
    expect_match(p, "^(/|[A-Za-z]:/)")
    expect_identical(basename(p), wanted[[name]])
    expect_identical(
      normalizePath(dirname(p), winslash = "/"),
      normalizePath(here, winslash = "/")
    )
  }
})

test_that("on Windows a session holding the study's DLLs is not rerun", {
  log <- new.env()
  local_mocked_bindings(
    renv_state = function(...) "active",
    run_outside_project = fresh_r(log),
    holds_study_dlls = function(target) TRUE
  )
  withr::local_envvar(RENV_PROJECT = "/studies/demo", HVTIR_SETUP_CHILD = NA)
  err <- tryCatch(setup("A study", 7L), error = conditionMessage)
  expect_match(err, "On Windows", fixed = TRUE)
  expect_match(err, "Close Project", fixed = TRUE)
  expect_length(log$scripts, 0L)
})

test_that("holds_study_dlls looks at Windows only, and at DLLs in the study", {
  local_mocked_bindings(os_type = function() "unix")
  expect_false(holds_study_dlls(R.home()))
  local_mocked_bindings(os_type = function() "windows")
  expect_false(holds_study_dlls(withr::local_tempdir()))
  # base R's own DLLs sit under R.home().
  expect_true(holds_study_dlls(R.home()))
})

test_that("the fresh R gets the variables renv saved, not the project's", {
  withr::local_envvar(
    RENV_PROJECT = "/studies/demo",
    R_LIBS_USER = "/studies/demo/renv/library",
    RENV_DEFAULT_R_LIBS_USER = "/home/me/R/library",
    R_PROFILE_USER = "/studies/demo/profile",
    RENV_DEFAULT_R_PROFILE_USER = "<NA>",
    RENV_DEFAULT_R_LIBS = NA, RENV_DEFAULT_R_LIBS_SITE = NA,
    RENV_DEFAULT_R_PROFILE = NA, RENV_DEFAULT_R_ENVIRON = NA,
    RENV_DEFAULT_R_ENVIRON_USER = NA
  )
  env <- outside_project_env()
  expect_identical(env[["R_LIBS_USER"]], "/home/me/R/library")
  # renv's "<NA>": the variable was unset before it activated.
  expect_true(is.na(env[["R_PROFILE_USER"]]))
  expect_true(is.na(env[["RENV_PROJECT"]]))
  expect_true(is.na(env[["RENV_DEFAULT_R_LIBS_USER"]]))
  expect_identical(env[["HVTIR_SETUP_CHILD"]], "1")
})

test_that("without renv's saved variables the session's own are kept", {
  withr::local_envvar(
    RENV_PROJECT = NA, R_LIBS_USER = "/home/me/R/library",
    RENV_DEFAULT_R_LIBS_USER = NA, RENV_DEFAULT_R_LIBS = NA,
    RENV_DEFAULT_R_LIBS_SITE = NA, RENV_DEFAULT_R_PROFILE = NA,
    RENV_DEFAULT_R_PROFILE_USER = NA, RENV_DEFAULT_R_ENVIRON = NA,
    RENV_DEFAULT_R_ENVIRON_USER = NA
  )
  env <- outside_project_env()
  expect_false("R_LIBS_USER" %in% names(env))
  expect_identical(env[["HVTIR_SETUP_CHILD"]], "1")
})

test_that("run_outside_project runs R in an empty folder without the project", {
  skip_on_cran()
  withr::local_envvar(
    RENV_PROJECT = "/studies/demo", RENV_DEFAULT_R_LIBS_USER = NA
  )
  script <- withr::local_tempfile(fileext = ".R")
  writeLines(c(
    'cat("WD=", basename(getwd()), "\\n", sep = "")',
    'cat("PROJECT=", Sys.getenv("RENV_PROJECT"), "\\n", sep = "")',
    'cat("CHILD=", Sys.getenv("HVTIR_SETUP_CHILD"), "\\n", sep = "")'
  ), script)
  here <- getwd()
  res <- run_outside_project(script, capture = TRUE)
  expect_identical(res$status, 0L)
  expect_match(res$output, "PROJECT=\n", fixed = TRUE)
  expect_match(res$output, "CHILD=1", fixed = TRUE)
  expect_match(res$output, "WD=hvtiR-setup-", fixed = TRUE)
  # This session's directory and variables are left as they were.
  expect_identical(getwd(), here)
  expect_identical(Sys.getenv("RENV_PROJECT"), "/studies/demo")
  expect_identical(Sys.getenv("HVTIR_SETUP_CHILD"), "")
})

test_that("cheap_study_root prefers RENV_PROJECT and installs nothing", {
  withr::local_envvar(RENV_PROJECT = "/studies/demo")
  expect_identical(cheap_study_root(), "/studies/demo")
})

test_that("cheap_study_root walks up to _study.yml without loading anything", {
  withr::local_envvar(RENV_PROJECT = "")
  top <- normalizePath(withr::local_tempdir(), winslash = "/")
  deep <- file.path(top, "a", "b")
  dir.create(deep, recursive = TRUE)
  writeLines("study: x", file.path(top, "_study.yml"))
  withr::local_dir(deep)
  loaded <- loadedNamespaces()
  local_mocked_bindings(installed_version = function(pkg) "1.5.5")
  expect_identical(cheap_study_root(), top)
  expect_identical(loadedNamespaces(), loaded)
  expect_false(isNamespaceLoaded("hvtiRutilities") &&
                 !"hvtiRutilities" %in% loaded)
})

test_that("cheap_study_root falls back to the working directory", {
  withr::local_envvar(RENV_PROJECT = "")
  wd <- withr::local_tempdir()
  withr::local_dir(wd)
  expect_identical(cheap_study_root(), getwd())
})

# The child's library cleanup.

lib_fixture <- function(env = parent.frame()) {
  # testthat helper, not attached when lintr runs.
  # nolint next: object_usage_linter.
  skip_on_os("windows")
  base <- withr::local_tempdir(.local_envir = env)
  lib <- file.path(base, "lib")
  dir.create(lib)
  targets <- file.path(base, "targets")
  dir.create(targets)
  dir.create(file.path(targets, "good"))
  dir.create(file.path(targets, "locked"))
  writeLines("x", file.path(targets, "locked", "f"))
  dir.create(file.path(lib, "real"))
  file.symlink(file.path(targets, "gone"), file.path(lib, "dangling"))
  file.symlink(file.path(targets, "locked"), file.path(lib, "unreadable"))
  file.symlink(file.path(targets, "good"), file.path(lib, "readable"))
  Sys.chmod(file.path(targets, "locked"), "000")
  withr::defer(Sys.chmod(file.path(targets, "locked"), "755"), envir = env)
  list(lib = lib, targets = targets)
}

run_unlink <- function(lib) {
  env <- new.env()
  env$lib <- lib
  # Defined in setup.R; lintr cannot resolve it across source files.
  # nolint next: object_usage_linter.
  code <- unlink_expr("lib")
  out <- capture.output(eval(parse(text = code), env))
  paste(out, collapse = "\n")
}

test_that("unlink_expr removes unreadable links and nothing else", {
  skip_if(identical(Sys.info()[["user"]], "root"), "root reads everything")
  fx <- lib_fixture()
  out <- run_unlink(fx$lib)
  expect_false(file.exists(file.path(fx$lib, "dangling")))
  expect_false("unreadable" %in% list.files(fx$lib))
  expect_true(nzchar(Sys.readlink(file.path(fx$lib, "readable"))))
  expect_true(dir.exists(file.path(fx$lib, "real")))
  # targets untouched
  expect_true(dir.exists(file.path(fx$targets, "locked")))
  Sys.chmod(file.path(fx$targets, "locked"), "755")
  expect_true(file.exists(file.path(fx$targets, "locked", "f")))
  expect_match(out, "HVTIR_UNLINKED=", fixed = TRUE)
  expect_match(out, "dangling", fixed = TRUE)
  expect_match(out, "unreadable", fixed = TRUE)
  expect_no_match(out, "readable,|,readable$|=readable")
})

test_that("a link to an unsearchable directory is removed, target kept", {
  skip_on_os("windows")
  skip_if(identical(Sys.info()[["user"]], "root"), "root reads everything")
  fx <- lib_fixture()
  tgt <- file.path(fx$targets, "noexec")
  dir.create(tgt)
  file.symlink(tgt, file.path(fx$lib, "noexec"))
  Sys.chmod(tgt, "444")
  withr::defer(Sys.chmod(tgt, "755"))
  run_unlink(fx$lib)
  expect_false("noexec" %in% list.files(fx$lib))
  expect_true(dir.exists(tgt))
})

test_that("unlink_expr prints nothing when the library is clean", {
  skip_on_os("windows")
  lib <- withr::local_tempdir()
  dir.create(file.path(lib, "real"))
  expect_identical(run_unlink(lib), "")
})

test_that("unlink_expr removes pak's staging _cache directory", {
  skip_on_os("windows")
  lib <- withr::local_tempdir()
  dir.create(file.path(lib, "_cache", "tmp"), recursive = TRUE)
  writeLines("x", file.path(lib, "_cache", "tmp", "f"))
  out <- run_unlink(lib)
  expect_false(dir.exists(file.path(lib, "_cache")))
  expect_match(out, "HVTIR_UNLINKED=_cache", fixed = TRUE)
})

test_that("unlink_expr takes a library path literally, never as a glob", {
  skip_on_os("windows")
  base <- withr::local_tempdir()
  for (study in c("study[12]", "study1", "study2")) {
    dir.create(file.path(base, study, "lib", "_cache"), recursive = TRUE)
  }
  run_unlink(file.path(base, "study[12]", "lib"))
  expect_false(dir.exists(file.path(base, "study[12]", "lib", "_cache")))
  expect_true(dir.exists(file.path(base, "study1", "lib", "_cache")))
  expect_true(dir.exists(file.path(base, "study2", "lib", "_cache")))
})

test_that("unlink_expr keeps a _cache package and never follows a link", {
  skip_on_os("windows")
  lib <- withr::local_tempdir()
  dir.create(file.path(lib, "_cache"))
  writeLines("Package: x", file.path(lib, "_cache", "DESCRIPTION"))
  run_unlink(lib)
  expect_true(dir.exists(file.path(lib, "_cache")))

  lib2 <- withr::local_tempdir()
  target <- withr::local_tempdir()
  writeLines("x", file.path(target, "f"))
  file.symlink(target, file.path(lib2, "_cache"))
  out <- run_unlink(lib2)
  expect_true(file.exists(file.path(target, "f")))
  expect_true(nzchar(Sys.readlink(file.path(lib2, "_cache"))))
  expect_identical(out, "")
})

test_that("a link whose DESCRIPTION is unreadable is removed, target kept", {
  skip_on_os("windows")
  skip_if(identical(Sys.info()[["user"]], "root"), "root reads everything")
  fx <- lib_fixture()
  tgt <- file.path(fx$targets, "nodesc")
  dir.create(tgt)
  writeLines("Package: nodesc", file.path(tgt, "DESCRIPTION"))
  file.symlink(tgt, file.path(fx$lib, "nodesc"))
  Sys.chmod(file.path(tgt, "DESCRIPTION"), "000")
  withr::defer(Sys.chmod(file.path(tgt, "DESCRIPTION"), "644"))
  expect_true("nodesc" %in% library_debris(fx$lib))
  run_unlink(fx$lib)
  expect_false("nodesc" %in% list.files(fx$lib))
  expect_true(file.exists(file.path(tgt, "DESCRIPTION")))
})

run_unreadable <- function(lib) {
  env <- new.env()
  env$lib <- lib
  # Defined in setup.R; lintr cannot resolve it across source files.
  # nolint next: object_usage_linter.
  code <- unreadable_expr("lib")
  code <- sub("quit(status = 4L, save = 'no')", "cat('QUIT')", code,
              fixed = TRUE)
  paste(capture.output(eval(parse(text = code), env)), collapse = "\n")
}

test_that("a real package with an unreadable DESCRIPTION is kept and named", {
  skip_on_os("windows")
  skip_if(identical(Sys.info()[["user"]], "root"), "root reads everything")
  lib <- withr::local_tempdir()
  dir.create(file.path(lib, "theirs"))
  dir.create(file.path(lib, "fine"))
  writeLines("Package: theirs", file.path(lib, "theirs", "DESCRIPTION"))
  writeLines("Package: fine", file.path(lib, "fine", "DESCRIPTION"))
  Sys.chmod(file.path(lib, "theirs", "DESCRIPTION"), "000")
  withr::defer(Sys.chmod(file.path(lib, "theirs", "DESCRIPTION"), "644"))
  expect_identical(library_unreadable(lib), "theirs")
  expect_false("theirs" %in% library_debris(lib))
  out <- run_unreadable(lib)
  expect_match(out, "HVTIR_UNREADABLE=theirs", fixed = TRUE)
  expect_match(out, "QUIT", fixed = TRUE)
  expect_true(dir.exists(file.path(lib, "theirs")))
  expect_identical(run_unreadable(withr::local_tempdir()), "")
})

test_that("child 1 stops on unreadable packages before changing anything", {
  expr <- restore_expr("/tmp")
  at <- anchor_at(expr)
  expect_true(at("HVTIR_UNREADABLE=") < at("HVTIR_UNLINKED="))
  expect_true(at("quit(status = 4L") < at("use.cache(FALSE"))
})

test_that("setup names unreadable packages and says who fixes them", {
  root <- withr::local_tempdir()
  log <- local_setup(
    restore_status = 4L,
    restore_output = "HVTIR_UNREADABLE=theirs,other\n"
  )
  err <- tryCatch(setup("A study", 7L, root = root), error = conditionMessage)
  expect_match(err, "theirs", fixed = TRUE)
  expect_match(err, "other", fixed = TRUE)
  expect_match(err, "chmod -R g+rX", fixed = TRUE)
  expect_match(err, "administrator", fixed = TRUE)
  expect_length(log$pak_lib, 0L)
})

test_that("child 1 cleans, drops the cache, isolates, then restores", {
  expr <- restore_expr("/tmp")
  at <- anchor_at(expr)
  expect_true(at("renv::load(") < at("HVTIR_UNLINKED="))
  # The cleanup comes first: a leftover _cache makes renv's own scan fail.
  expect_true(at("HVTIR_UNLINKED=") < at("use.cache(FALSE"))
  expect_true(at("use.cache(FALSE") < at("renv::isolate("))
  expect_true(at("renv::isolate(") < at("renv::restore("))
  expect_match(expr, "options(renv.config.pak.enabled = FALSE)", fixed = TRUE)
  expect_match(expr, "snapshot.type('explicit'", fixed = TRUE)
})

test_that("setup does not claim a reinstall when the install failed", {
  root <- withr::local_tempdir()
  local_setup(
    restore_output = "HVTIR_UNLINKED=dplyr\nHVTIR_LIB=@LIB@\nHVTIR_LOCKVER=\n",
    run_status = 1L
  )
  msgs <- character(0)
  tryCatch(
    withCallingHandlers(
      setup("A study", 7L, root = root),
      message = function(m) {
        msgs <<- c(msgs, conditionMessage(m))
        invokeRestart("muffleMessage")
      }
    ),
    error = function(e) NULL
  )
  expect_false(any(grepl("reinstalled", msgs, fixed = TRUE)))
})

test_that("setup reports the links the child removed", {
  root <- withr::local_tempdir()
  local_setup(restore_output = paste0(
    "HVTIR_UNLINKED=dplyr,_cache\nHVTIR_LIB=@LIB@\nHVTIR_LOCKVER=\n"
  ))
  expect_message(setup("A study", 7L, root = root), "dplyr")
})

test_that("setup reports a removed _cache apart from the links", {
  setup_messages <- function(unlinked) {
    root <- withr::local_tempdir()
    local_setup(restore_output = paste0(
      "HVTIR_UNLINKED=", unlinked, "\nHVTIR_LIB=@LIB@\nHVTIR_LOCKVER=\n"
    ))
    msgs <- character(0)
    withCallingHandlers(
      setup("A study", 7L, root = root),
      message = function(m) {
        msgs <<- c(msgs, conditionMessage(m))
        invokeRestart("muffleMessage")
      }
    )
    msgs
  }
  msgs <- setup_messages("dplyr,_cache")
  link <- grep("link", msgs, value = TRUE)
  expect_length(link, 1L)
  expect_match(link, "1 unreadable cache link ", fixed = TRUE)
  expect_no_match(link, "_cache", fixed = TRUE)
  expect_true(any(grepl("_cache.*staging", msgs)))

  msgs <- setup_messages("_cache")
  expect_false(any(grepl("link|reinstalled", msgs)))
  expect_true(any(grepl("_cache.*staging", msgs)))
})

# install() and update() warn about a shared library full of dead links.

test_that("library_debris finds unreadable links and a leftover _cache", {
  skip_if(identical(Sys.info()[["user"]], "root"), "root reads everything")
  fx <- lib_fixture()
  dir.create(file.path(fx$lib, "_cache"))
  expect_setequal(
    library_debris(fx$lib), c("_cache", "dangling", "unreadable")
  )
})

# The warning install_members() raises for the given debris, from the study.
debris_warning <- function(debris, lib = "/study/renv/library") {
  testthat::local_mocked_bindings(
    pak_install = function(specs) invisible(specs),
    renv_state = function(...) "active",
    session_library = function() lib,
    library_debris = function(lib) debris,
    .env = parent.frame()
  )
  withr::local_envvar(RENV_PROJECT = "/study")
  msg <- NULL
  withCallingHandlers(
    install_members("hvtiPlotR"),
    warning = function(w) {
      msg <<- conditionMessage(w)
      invokeRestart("muffleWarning")
    }
  )
  msg
}

test_that("install_members warns about debris, repair steps in order", {
  msg <- debris_warning(c("_cache", "dplyr", "ggplot2"))
  expect_match(msg, "dplyr", fixed = TRUE)
  # The commands carry the real paths, so they paste as they are.
  expect_no_match(msg, "<(library|path|link|study)>")
  flat <- gsub("\\s+", " ", msg)
  cache <- "\"/study/renv/library/_cache\""
  expect_match(flat, paste0("Sys.readlink(", cache, ")"), fixed = TRUE)
  expect_match(
    flat, paste0("unlink(", cache, ", recursive = TRUE, expand = FALSE)"),
    fixed = TRUE
  )
  expect_match(
    flat,
    paste0(
      "file.remove(c(\"/study/renv/library/dplyr\", ",
      "\"/study/renv/library/ggplot2\"))"
    ),
    fixed = TRUE
  )
  expect_match(flat, "root = \"/study\"", fixed = TRUE)
  # Only the links are what pak cannot replace.
  expect_no_match(msg, "cannot replace: \"_cache\"", fixed = TRUE)
  # renv's own commands fail on a leftover _cache, so it goes first.
  expect_match(flat, "fail until", fixed = TRUE)
  # A bare restore() undoes what install() and update() just installed, and
  # restore(packages =) still downgrades their installed dependencies, so
  # everything already installed is excluded.
  restore <- paste0(
    "renv::restore(packages = c(\"dplyr\", \"ggplot2\"), exclude = ",
    "setdiff(rownames(installed.packages(\"/study/renv/library\", ",
    "noCache = TRUE)), c(\"dplyr\", \"ggplot2\")))"
  )
  expect_match(flat, restore, fixed = TRUE)
  expect_match(flat, "`renv::restore()` would", fixed = TRUE)
  at <- anchor_at(flat)
  steps <- c("unlink(", "file.remove", "use.cache(FALSE)", "isolate()",
             restore)
  pos <- vapply(steps, at, 1L)
  expect_identical(order(pos), seq_along(steps))
  # Numbered steps are indented bullets, not flush-left text.
  expect_match(msg, "\n +1\\. ")
  expect_match(msg, "\n +5\\. ")
})

test_that("the printed _cache removal deletes only that _cache", {
  # unlink() expands globs by default: "study[12]" would match "study1".
  root <- withr::local_tempdir()
  lib <- file.path(root, "study[12]", "lib")
  sibling <- file.path(root, "study1", "lib", "_cache")
  dir.create(file.path(lib, "_cache"), recursive = TRUE)
  dir.create(sibling, recursive = TRUE)
  for (debris in list("_cache", c("_cache", "dplyr"))) {
    dir.create(file.path(lib, "_cache"), showWarnings = FALSE)
    flat <- gsub("\\s+", " ", debris_warning(debris, lib))
    cmd <- regmatches(flat, regexpr("if \\(!nzchar[^`]*", flat))
    eval(parse(text = cmd))
    expect_false(dir.exists(file.path(lib, "_cache")))
    expect_true(dir.exists(sibling))
  }
})

test_that("a leftover _cache alone needs only its removal", {
  msg <- debris_warning("_cache")
  expect_no_match(msg, "<(library|path|link|study)>")
  expect_no_match(msg, "cannot replace", fixed = TRUE)
  expect_match(msg, "staging", fixed = TRUE)
  expect_match(msg, "renv", fixed = TRUE)
  expect_match(
    gsub("\\s+", " ", msg),
    "unlink(\"/study/renv/library/_cache\", recursive = TRUE, expand = FALSE)",
    fixed = TRUE
  )
  for (step in c("file.remove", "use.cache", "isolate", "restore")) {
    expect_no_match(msg, step, fixed = TRUE)
  }
})

test_that("install_members is quiet about debris without an active project", {
  local_mocked_bindings(
    pak_install = function(specs) invisible(specs),
    renv_state = function(...) "installed",
    library_debris = function(lib) stop("must not be asked")
  )
  expect_no_warning(install_members("hvtiPlotR"))
})

test_that("run_in_study runs code too long for an -e argument", {
  skip_on_cran()
  root <- withr::local_tempdir()
  vec <- paste0("'pkg", seq_len(3000L), "'", collapse = ", ")
  expr <- paste0("x <- c(", vec, "); cat('N=', length(x), '\\n', sep = '')")
  expect_gt(nchar(expr), 20000L)
  res <- run_in_study(expr, root)
  expect_identical(res$status, 0L)
  expect_match(res$output, "N=3000", fixed = TRUE)
})

src <- "https://ppm.example:4242/cran/latest"
bin <- "https://ppm.example:4242/cran/__linux__/centos8/latest"

test_that("binary_repos swaps a source URL for the session's binary form", {
  expect_identical(binary_repos(c(CRAN = src), c(CRAN = bin)), c(CRAN = bin))
  expect_identical(
    binary_repos(c(CRAN = paste0(src, "/")), c(CRAN = bin)), c(CRAN = bin)
  )
})

test_that("binary_repos keeps the study URL when the session's differs", {
  other_host <- sub("ppm.example", "other.example", bin, fixed = TRUE)
  other_port <- sub("4242", "4243", bin, fixed = TRUE)
  other_path <- sub("/cran/", "/bioc/", bin, fixed = TRUE)
  dated <- sub("latest", "2026-10-01", bin, fixed = TRUE)
  for (session in c(other_host, other_port, other_path, dated, src)) {
    expect_identical(binary_repos(c(CRAN = src), c(CRAN = session)),
                     c(CRAN = src))
  }
  expect_identical(
    binary_repos(c(CRAN = sub("latest", "2026-10-01", src)), c(CRAN = bin)),
    c(CRAN = sub("latest", "2026-10-01", src))
  )
})

test_that("binary_repos leaves a binary or non-PPM study URL alone", {
  expect_identical(binary_repos(c(CRAN = bin), c(CRAN = bin)), c(CRAN = bin))
  expect_identical(
    binary_repos(c(CRAN = "https://cran.r-project.org/"), c(CRAN = bin)),
    c(CRAN = "https://cran.r-project.org/")
  )
  expect_null(binary_repos(NULL, c(CRAN = bin)))
})

test_that("binary_repos swaps default CRAN for the session's latest binary", {
  # A child started with --vanilla never sees the site profile, so R's default
  # CRAN is what renv recorded; it serves Linux source only.
  cloud <- "https://cloud.r-project.org"
  expect_identical(binary_repos(c(CRAN = cloud), c(CRAN = bin)), c(CRAN = bin))
  expect_identical(binary_repos(c(CRAN = paste0(cloud, "/")), c(CRAN = bin)),
                   c(CRAN = bin))
  expect_identical(binary_repos(c(CRAN = "@CRAN@"), c(CRAN = bin)),
                   c(CRAN = bin))
  # Only a "latest" binary carries what cloud does; a dated one could lack
  # the versions the lock records.
  dated <- sub("latest", "2026-10-01", bin, fixed = TRUE)
  expect_identical(binary_repos(c(CRAN = cloud), c(CRAN = dated)),
                   c(CRAN = cloud))
  # Nothing to swap to, or under another name.
  expect_identical(binary_repos(c(CRAN = cloud), c(CRAN = src)),
                   c(CRAN = cloud))
  expect_identical(binary_repos(c(CRAN = cloud), c(PPM = bin)),
                   c(CRAN = cloud))
  # A mirror someone chose is theirs.
  expect_identical(
    binary_repos(c(CRAN = "https://cran.r-project.org"), c(CRAN = bin)),
    c(CRAN = "https://cran.r-project.org")
  )
})

test_that("session_repos drops R's unset placeholder", {
  withr::local_options(repos = c(CRAN = bin))
  expect_identical(session_repos(), c(CRAN = bin))
  withr::local_options(repos = c(CRAN = "@CRAN@"))
  expect_null(session_repos())
  withr::local_options(repos = NULL)
  expect_null(session_repos())
})

test_that("binary_repos handles several named repos independently", {
  p <- "https://ppm.example:4242/bioc/latest"
  got <- binary_repos(
    c(CRAN = src, BIOC = p, X = "https://x.example/r"),
    c(CRAN = bin,
      other = "https://ppm.example:4242/bioc/__linux__/rhel9/latest")
  )
  expect_identical(
    unname(got),
    c(bin, "https://ppm.example:4242/bioc/__linux__/rhel9/latest",
      "https://x.example/r")
  )
  expect_named(got, c("CRAN", "BIOC", "X"))
})

test_that("setup installs, restores and records the binary URL", {
  root <- withr::local_tempdir()
  writeLines("{}", file.path(root, "renv.lock"))
  withr::local_options(repos = c(CRAN = bin))
  log <- local_setup(
    locked = "pkgA", lock_repos = paste0("CRAN=", src),
    restore_output = "HVTIR_LIB=@LIB@\nHVTIR_LOCKVER=pkgA:1.0:\n"
  )
  msgs <- testthat::capture_messages(setup("A study", 7L, root = root))
  expect_identical(log$pak_lib[[1L]]$repos, c(CRAN = bin))
  expect_match(log$expr1, bin, fixed = TRUE)
  expect_match(log$expr1, "repos = hvtir_repos", fixed = TRUE)
  expect_match(log$expr, bin, fixed = TRUE)
  expect_match(log$expr, "lockfile_write", fixed = TRUE)
  expect_false(grepl(src, log$expr, fixed = TRUE))
  expect_match(paste(msgs, collapse = ""), "recording it in renv.lock",
               fixed = TRUE)
})

test_that("setup keeps the study URL when the session has no binary form", {
  root <- withr::local_tempdir()
  writeLines("{}", file.path(root, "renv.lock"))
  withr::local_options(repos = c(CRAN = "https://elsewhere.example/cran"))
  log <- local_setup(
    locked = "pkgA", lock_repos = paste0("CRAN=", src),
    restore_output = "HVTIR_LIB=@LIB@\nHVTIR_LOCKVER=pkgA:1.0:\n"
  )
  msgs <- testthat::capture_messages(setup("A study", 7L, root = root))
  expect_identical(log$pak_lib[[1L]]$repos, c(CRAN = src))
  expect_match(log$expr1, src, fixed = TRUE)
  expect_match(log$expr, src, fixed = TRUE)
  expect_false(grepl("lockfile_write", log$expr, fixed = TRUE))
  expect_false(grepl("recording it", paste(msgs, collapse = ""), fixed = TRUE))
})

test_that("a study with no lockfile installs from the session's repos", {
  # Its children run --vanilla and would otherwise fall back to R's default
  # CRAN, which the first snapshot then records.
  root <- withr::local_tempdir()
  withr::local_options(repos = c(CRAN = bin))
  log <- local_setup()
  msgs <- testthat::capture_messages(setup("A study", 7L, root = root))
  expect_identical(log$pak_lib[[1L]]$repos, c(CRAN = bin))
  expect_match(log$expr1, bin, fixed = TRUE)
  expect_match(log$expr1, "repos = hvtir_repos", fixed = TRUE)
  expect_match(log$expr, bin, fixed = TRUE)
  expect_false(grepl("recording it", paste(msgs, collapse = ""), fixed = TRUE))
})

test_that("a study locked to R's default CRAN moves to the binary URL", {
  root <- withr::local_tempdir()
  writeLines("{}", file.path(root, "renv.lock"))
  withr::local_options(repos = c(CRAN = bin))
  log <- local_setup(
    locked = "pkgA", lock_repos = "CRAN=https://cloud.r-project.org",
    restore_output = "HVTIR_LIB=@LIB@\nHVTIR_LOCKVER=pkgA:1.0:\n"
  )
  msgs <- paste(testthat::capture_messages(setup("A study", 7L, root = root)),
                collapse = "")
  expect_identical(log$pak_lib[[1L]]$repos, c(CRAN = bin))
  expect_match(log$expr, "lockfile_write", fixed = TRUE)
  expect_match(msgs, "in place of", fixed = TRUE)
  expect_match(msgs, "cloud.r-project.org", fixed = TRUE)
  expect_match(msgs, "recording it in renv.lock", fixed = TRUE)
})

# The version-floor step, run against temporary libraries.

dep_pkg <- function(lib, name, version, ...) {
  dir.create(file.path(lib, name))
  writeLines(
    c(paste("Package:", name), paste("Version:", version), "Title: x", ...),
    file.path(lib, name, "DESCRIPTION")
  )
}

test_that("a dependency below its floor is selected; a met one is not", {
  lib <- withr::local_tempdir()
  dep_pkg(lib, "pkgA", "1.0", "Imports: pkgB (>= 2.0), stats")
  dep_pkg(lib, "pkgB", "1.0")
  # Defined in setup.R; lintr cannot resolve it across source files.
  # nolint next: object_usage_linter.
  got <- unmet_requirements(lib, lib)
  expect_identical(got$dep, "pkgB")
  expect_identical(got$has, "1.0")
  dep_pkg(lib, "pkgC", "1.0", "Depends: R (>= 4.0), pkgB (> 1.0)",
          "LinkingTo: pkgD (== 3.0)")
  got <- unmet_requirements(lib, lib)
  expect_setequal(got$dep, c("pkgB", "pkgD"))
  expect_true(is.na(got$has[got$dep == "pkgD"]))
  unlink(file.path(lib, "pkgB"), recursive = TRUE)
  dep_pkg(lib, "pkgB", "2.0")
  dep_pkg(lib, "pkgD", "3.0")
  expect_identical(nrow(unmet_requirements(lib, lib)), 0L)
})

test_that("dash and dot versions are equal in the floor check", {
  lib <- withr::local_tempdir()
  dep_pkg(lib, "pkgA", "1.0", "Imports: pkgB (>= 1.2.5)")
  dep_pkg(lib, "pkgB", "1.2-5")
  expect_identical(nrow(unmet_requirements(lib, lib)), 0L)
  dep_pkg(lib, "pkgE", "1.0", "Imports: pkgF (>= 1.2-5)")
  dep_pkg(lib, "pkgF", "1.2.5")
  expect_identical(nrow(unmet_requirements(lib, lib)), 0L)
})

test_that("a dependency found only in a second library path is installed", {
  lib <- withr::local_tempdir()
  sys <- withr::local_tempdir()
  dep_pkg(lib, "pkgA", "1.0", "Imports: mgcv (>= 1.8)")
  dep_pkg(sys, "mgcv", "1.9")
  expect_identical(nrow(unmet_requirements(lib, c(lib, sys))), 0L)
  expect_identical(unmet_requirements(lib, lib)$dep, "mgcv")
})

# Run the child step for real, with fakes for install and quit.
run_floors <- function(lib, upgrade, fix = NULL, repos = NULL) {
  env <- new.env()
  env$lib <- lib
  env$upgrade <- upgrade
  env$essential <- "pkgA"
  env$out <- character()
  env$hvtir_repos <- repos
  env$installed <- NULL
  env$fake_install <- function(x, ...) {
    assign("installed", x, envir = env)
    if (!is.null(fix)) fix()
  }
  code <- floors_expr("/tmp", "fake_install", repos)
  code <- sub("quit(status = 5L, save = 'no')", "cat('QUIT5\\n')", code,
              fixed = TRUE)
  out <- paste(capture.output(eval(parse(text = code), env)), collapse = "\n")
  list(out = out, installed = env$installed)
}

test_that("with upgrade the floor step installs, rechecks, and reports", {
  lib <- withr::local_tempdir()
  dep_pkg(lib, "pkgA", "1.0", "Imports: pkgB (>= 2.0)")
  dep_pkg(lib, "pkgB", "1.0")
  fix <- function() {
    unlink(file.path(lib, "pkgB"), recursive = TRUE)
    dep_pkg(lib, "pkgB", "2.1")
  }
  res <- run_floors(lib, TRUE, fix)
  expect_identical(res$installed, "pkgB")
  expect_match(res$out, "HVTIR_RAISED=pkgB", fixed = TRUE)
  expect_no_match(res$out, "HVTIR_UNMET", fixed = TRUE)
  expect_no_match(res$out, "QUIT5", fixed = TRUE)
  res <- run_floors(lib, TRUE, repos = c(CRAN = "https://x"))
  expect_null(res$installed)
  expect_identical(res$out, "")
})

test_that("with upgrade, what stays unmet exits 5 before the snapshot", {
  lib <- withr::local_tempdir()
  dep_pkg(lib, "pkgA", "1.0", "Imports: pkgB (>= 2.0), pkgC (> 1.0)")
  dep_pkg(lib, "pkgB", "1.0")
  res <- run_floors(lib, TRUE)
  expect_identical(res$installed, c("pkgB", "pkgC"))
  expect_match(res$out, "HVTIR_UNMET=pkgA needs pkgB (>= 2.0), has 1.0;",
               fixed = TRUE)
  expect_match(res$out, "pkgA needs pkgC (> 1.0), has none", fixed = TRUE)
  expect_match(res$out, "QUIT5", fixed = TRUE)
})

test_that("without upgrade the floor step installs nothing and exits 5", {
  lib <- withr::local_tempdir()
  dep_pkg(lib, "pkgA", "1.0", "Imports: pkgB (>= 2.0)")
  dep_pkg(lib, "pkgB", "1.0")
  res <- run_floors(lib, FALSE)
  expect_null(res$installed)
  expect_match(res$out, "HVTIR_UNMET=pkgA needs pkgB (>= 2.0), has 1.0",
               fixed = TRUE)
  expect_match(res$out, "QUIT5", fixed = TRUE)
})

test_that("child 2 meets floors after the LinkingTo fill, before the guard", {
  at <- anchor_at(finish_expr("/tmp", c(pkgA = "1.0"), repos = c(CRAN = "u")))
  expect_true(at("LinkingTo") < at("unmet <- unmet_requirements(lib)"))
  expect_true(at("unmet <- unmet_requirements(lib)") < at("quit(status = 5L"))
  expect_true(at("quit(status = 5L") < at("changed <- "))
  expect_match(finish_expr("/tmp", c(pkgA = "1.0"), repos = c(CRAN = "u")),
               "unique(unmet$dep), project = ", fixed = TRUE)
  expect_match(finish_expr("/tmp", c(pkgA = "1.0"), repos = c(CRAN = "u")),
               "prompt = FALSE, repos = hvtir_repos); TRUE }",
               fixed = TRUE)
})

test_that("setup() aborts on unmet requirements, lockfile unchanged", {
  root <- withr::local_tempdir()
  local_setup(
    run_status = 5L,
    run_output = paste0(
      "HVTIR_UNMET=readxl needs cpp11 (>= 0.5.5), has 0.5.4;",
      "devtools needs pak (>= 0.9.3), has 0.9.2\n"
    )
  )
  err <- tryCatch(
    setup("A study", 7L, root = root, upgrade = FALSE),
    error = conditionMessage
  )
  expect_match(err, "readxl needs cpp11 (>= 0.5.5), has 0.5.4", fixed = TRUE)
  expect_match(err, "devtools needs pak", fixed = TRUE)
  expect_match(err, "renv.lock", fixed = TRUE)
  expect_match(err, "unchanged", fixed = TRUE)
  expect_match(err, "upgrade = TRUE", fixed = TRUE)
  expect_match(err, "installing the required versions", fixed = TRUE)
  err <- tryCatch(setup("A study", 7L, root = root), error = conditionMessage)
  expect_match(err, "still unmet", fixed = TRUE)
  expect_no_match(err, "(the default) resolves", fixed = TRUE)
})

test_that("the unmet abort says why the install failed and where the log is", {
  root <- withr::local_tempdir()
  local_setup(
    run_status = 5L,
    run_output = paste0(
      "HVTIR_RAISEERR=ragg: configuration failed, {freetype2} not found\n",
      "HVTIR_UNMET=hvtiPlotR needs ragg (>= 1.2.1), has none\n"
    )
  )
  err <- tryCatch(setup("A study", 7L, root = root), error = conditionMessage)
  expect_match(err, "hvtiPlotR needs ragg", fixed = TRUE)
  # The reason, braces and all, rather than only "still unmet".
  expect_match(err, "ragg: configuration failed, {freetype2} not found",
               fixed = TRUE)
  expect_match(err, "renv/logs/setup-", fixed = TRUE)
  expect_length(list.files(file.path(root, "renv", "logs")), 1L)
})

test_that("source_repos_notice warns on Linux without a binary repository", {
  local_mocked_bindings(sys_name = function() "Linux")
  expect_message(
    source_repos_notice(c(CRAN = "https://cloud.r-project.org")),
    "compile from source"
  )
  expect_message(
    source_repos_notice(c(CRAN = "https://ppm.example.org/cran/latest")),
    "__linux__"
  )
  # Names what it checked, and that the lockfile's repository wins.
  expect_message(
    source_repos_notice(c(CRAN = "https://ppm.example.org/cran/latest")),
    "ppm.example.org/cran/latest", fixed = TRUE
  )
  expect_message(source_repos_notice(c(CRAN = "u")), "renv.lock",
                 fixed = TRUE)
  expect_true(suppressMessages(source_repos_notice(c(CRAN = "u"))))
  expect_silent(source_repos_notice(
    c(CRAN = "https://ppm.example.org/cran/__linux__/rhel9/latest")
  ))
  expect_false(source_repos_notice(
    c(CRAN = "https://ppm.example.org/cran/__linux__/rhel9/latest")
  ))
})

test_that("source_repos_notice is quiet off Linux", {
  local_mocked_bindings(sys_name = function() "Darwin")
  expect_silent(source_repos_notice(c(CRAN = "https://cloud.r-project.org")))
})

test_that("setup warns before installing from source repositories on Linux", {
  root <- withr::local_tempdir()
  local_setup()
  local_mocked_bindings(sys_name = function() "Linux")
  withr::local_options(repos = c(CRAN = "https://cloud.r-project.org"))
  msgs <- character()
  withCallingHandlers(
    setup("A study", 7L, root = root),
    message = function(m) {
      msgs <<- c(msgs, conditionMessage(m))
      invokeRestart("muffleMessage")
    }
  )
  expect_true(any(grepl("compile from source", msgs, fixed = TRUE)))
})

test_that("raised packages that moved get their own group in the report", {
  got <- grouped_moves(
    c("hvtiR:1.0->1.1", "officer:0.7.4->0.7.7", "cpp11:0.5.4->0.5.5"),
    raised = "cpp11"
  )
  expect_identical(
    unname(got),
    c("Family packages", "hvtiR 1.0 -> 1.1",
      "Dependencies the family needs", "officer 0.7.4 -> 0.7.7",
      "Other unmet requirements resolved", "cpp11 0.5.4 -> 0.5.5")
  )
  root <- withr::local_tempdir()
  local_setup(
    run_output = paste0(
      "HVTIR_RAISED=cpp11\nHVTIR_MOVED=cpp11:0.5.4->0.5.5\nHVTIR_LIB=@LIB@\n"
    )
  )
  expect_message(setup("A study", 7L, root = root),
                 "Other unmet requirements resolved")
})

test_that("a folder holding a .Rproj is a project candidate", {
  dir <- withr::local_tempdir()
  file.create(file.path(dir, "study.Rproj"))
  expect_identical(
    project_candidate(dir), normalizePath(dir, winslash = "/")
  )
})

test_that("RStudio's active project is a candidate without a .Rproj", {
  dir <- withr::local_tempdir()
  local_mocked_bindings(active_project = function() dir)
  expect_identical(
    project_candidate(dir), normalizePath(dir, winslash = "/")
  )
})

test_that("a plain folder, or one below the project, is no candidate", {
  dir <- withr::local_tempdir()
  sub <- file.path(dir, "sub")
  dir.create(sub)
  file.create(file.path(dir, "study.Rproj"))
  local_mocked_bindings(active_project = function() dir)
  expect_null(project_candidate(sub))
})

test_that("a study subfolder is refused, numbered or bare", {
  for (name in c("30_analyses", "analyses")) {
    dir <- file.path(withr::local_tempdir(), name)
    dir.create(dir)
    expect_error(refuse_candidate(dir), class = "hvtiR_adopt_refused")
  }
})

test_that("a study subfolder is refused whatever its case", {
  dir <- file.path(withr::local_tempdir(), "30_Analyses")
  dir.create(dir)
  expect_error(refuse_candidate(dir), class = "hvtiR_adopt_refused")
})

test_that("a package DESCRIPTION is refused, a study's is not", {
  dir <- withr::local_tempdir()
  desc <- file.path(dir, "DESCRIPTION")
  writeLines(c("Package: x", "Version: 1.0.0"), desc)
  expect_error(refuse_candidate(dir), class = "hvtiR_adopt_refused")
  writeLines(c("Type: Project", "Depends: hvtiR"), desc)
  expect_identical(refuse_candidate(dir), dir)
})

test_that("the study folder list matches hvtiRutilities", {
  skip_if_not_installed("hvtiRutilities")
  # An hvtiRutilities older than the numbered layout has no list to compare.
  skip_if_not(
    exists(
      ".study_folders",
      envir = asNamespace("hvtiRutilities"), inherits = FALSE
    ),
    "the installed hvtiRutilities predates .study_folders()"
  )
  expect_identical(
    STUDY_FOLDERS,
    getFromNamespace(".study_folders", "hvtiRutilities")()
  )
})

test_that("setup_command names every formal once dots carry anything", {
  expect_identical(
    setup_command("/s", "A", 7L),
    paste0('hvtiR::setup(root = "/s", study = "A", study_tracker_id = 7L, ',
           "workspace_prefs = FALSE)")
  )
  expect_identical(
    setup_command("/s", "A", 7L, adopt = TRUE),
    paste0('hvtiR::setup(root = "/s", study = "A", study_tracker_id = 7L, ',
           "adopt = TRUE, workspace_prefs = FALSE)")
  )
  expect_match(
    setup_command("/s", "A", 7L, dots = list(cleanup = FALSE)),
    "adopt = FALSE, workspace_prefs = FALSE, upgrade = TRUE, cleanup = FALSE",
    fixed = TRUE
  )
})

local_project <- function(env = parent.frame()) {
  dir <- withr::local_tempdir(.local_envir = env)
  file.create(file.path(dir, "study.Rproj"))
  withr::local_dir(dir, .local_envir = env)
  normalizePath(dir, winslash = "/")
}

test_that("in a project with no study, Yes adopts the project folder", {
  dir <- local_project()
  log <- local_setup()
  asked <- NULL
  local_mocked_bindings(
    is_interactive = function() TRUE,
    ask_adopt_project = function(question) {
      asked <<- question
      TRUE
    }
  )
  setup("A study", 7L)
  expect_identical(
    normalizePath(log$setup_args$root, winslash = "/"), dir
  )
  expect_true(log$setup_args$adopt)
  expect_match(asked, "tp.*", fixed = TRUE)
  expect_match(asked, "config.fixtemplates", fixed = TRUE)
  expect_match(asked, "Study Tracker 7", fixed = TRUE)
})

test_that("No leaves everything as it was, RStudio preferences too", {
  local_project()
  log <- local_setup()
  local_mocked_bindings(
    is_interactive = function() TRUE,
    ask_adopt_project = function(question) FALSE
  )
  expect_error(setup("A study", 7L), class = "hvtiR_adopt_declined")
  expect_identical(log$steps, character(0))
})

test_that("a cancelled prompt counts as No", {
  local_project()
  log <- local_setup()
  local_mocked_bindings(
    is_interactive = function() TRUE,
    ask_adopt_project = function(question) NA
  )
  expect_error(setup("A study", 7L), class = "hvtiR_adopt_declined")
})

test_that("cleanup = FALSE drops the deletion warning from the prompt", {
  local_project()
  local_setup()
  asked <- NULL
  local_mocked_bindings(
    is_interactive = function() TRUE,
    ask_adopt_project = function(question) {
      asked <<- question
      TRUE
    }
  )
  setup("A study", 7L, cleanup = FALSE)
  expect_no_match(asked, "tp.*", fixed = TRUE)
})

test_that("adopt = TRUE adopts the project folder without asking", {
  dir <- local_project()
  log <- local_setup()
  local_mocked_bindings(
    is_interactive = function() TRUE,
    ask_adopt_project = function(question) stop("asked")
  )
  expect_message(setup("A study", 7L, adopt = TRUE), "adopting")
  expect_identical(
    normalizePath(log$setup_args$root, winslash = "/"), dir
  )
})

test_that("non-interactive, it stops and quotes the adopt call", {
  dir <- local_project()
  log <- local_setup()
  local_mocked_bindings(is_interactive = function() FALSE)
  err <- expect_error(
    setup("A study", 7L), class = "hvtiR_adopt_unconfirmed"
  )
  expect_identical(
    err$command,
    setup_command(dir, "A study", 7L, adopt = TRUE)
  )
  expect_identical(log$steps, character(0))
})

test_that("a refused folder stops before the prompt", {
  dir <- file.path(withr::local_tempdir(), "30_analyses")
  dir.create(dir)
  file.create(file.path(dir, "study.Rproj"))
  withr::local_dir(dir)
  local_setup()
  local_mocked_bindings(
    is_interactive = function() TRUE,
    ask_adopt_project = function(question) stop("asked")
  )
  expect_error(setup("A study", 7L), class = "hvtiR_adopt_refused")
})

test_that("a Yes in a session inside the study still meets the guard", {
  withr::local_options(cli.width = Inf)
  dir <- local_project()
  lib <- file.path(dir, "renv", "library")
  dir.create(lib, recursive = TRUE)
  log <- local_setup(session_lib = lib)
  local_mocked_bindings(
    is_interactive = function() TRUE,
    ask_adopt_project = function(question) TRUE
  )
  err <- expect_error(setup("A study", 7L))
  msg <- conditionMessage(err)
  expect_true(grepl(dir, msg, fixed = TRUE))
  expect_true(grepl("adopt = TRUE", msg, fixed = TRUE))
  expect_identical(log$steps, character(0))
})

test_that("an enclosing study wins over a project inside it", {
  parent <- withr::local_tempdir()
  file.create(file.path(parent, "_study.yml"))
  child <- file.path(parent, "inner")
  dir.create(child)
  file.create(file.path(child, "inner.Rproj"))
  withr::local_dir(child)
  local_setup(root_error = "took the study branch")
  local_mocked_bindings(
    is_interactive = function() TRUE,
    ask_adopt_project = function(question) stop("asked")
  )
  expect_error(setup("A study", 7L), "took the study branch")
})

test_that("no project and no study still stops with no target", {
  withr::local_dir(withr::local_tempdir())
  local_setup()
  expect_error(setup("A study", 7L), "New Project")
})

# A heal_restore() result whose drop left a pin: `pkg` was locked at
# `version` and healing removed its record.
dropped_pin <- function(pkg, version, lib) {
  base <- healed_lock(pkg, setdiff(declared_packages(), pkg), lib, pkg)
  function(root, repos, upgrade, essential, ...) {
    out <- base(root, repos, upgrade, essential)
    out$pins <- data.frame(package = pkg, version = version,
                           sha = NA_character_)
    out
  }
}

test_that("upgrade = FALSE keeps a dropped pin's other copy out of the lock", {
  root <- withr::local_tempdir()
  log <- local_setup()
  lib <- withr::local_tempdir()
  dep_pkg(lib, "survminer", "2.0")
  local_mocked_bindings(
    heal_restore = dropped_pin("survminer", "1.0", lib),
    pak_install_lib = function(specs, lib, repos = NULL) invisible(NULL)
  )
  status <- NULL
  expect_warning(
    suppressMessages(
      status <- setup("A study", 7L, root = root, upgrade = FALSE)
    ),
    "set up without 1 package"
  )
  m <- attr(status, "missing")
  expect_identical(m$package, "survminer")
  expect_match(m$reason, "the library has 2.0 but renv.lock pinned 1.0",
               fixed = TRUE)
  # The final child leaves it out of the snapshot.
  expect_match(log$expr, "out <- c(survminer = ", fixed = TRUE)
  expect_match(log$expr, "exclude = if (length(out)) names(out)",
               fixed = TRUE)
})

test_that("upgrade = FALSE clears a dropped pin whose copy is that pin", {
  root <- withr::local_tempdir()
  log <- local_setup()
  lib <- withr::local_tempdir()
  dep_pkg(lib, "survminer", "1.0")
  local_mocked_bindings(
    heal_restore = dropped_pin("survminer", "1.0", lib),
    pak_install_lib = function(specs, lib, repos = NULL) invisible(NULL)
  )
  status <- suppressMessages(
    setup("A study", 7L, root = root, upgrade = FALSE)
  )
  expect_identical(nrow(attr(status, "missing")), 0L)
  expect_match(log$expr, "out <- character(0)", fixed = TRUE)
})

test_that("with upgrade a dropped pin's other version is guarded as a move", {
  root <- withr::local_tempdir()
  log <- local_setup()
  lib <- withr::local_tempdir()
  dep_pkg(lib, "survminer", "2.0")
  local_mocked_bindings(
    heal_restore = dropped_pin("survminer", "1.0", lib),
    pak_install_lib = function(specs, lib, repos = NULL) invisible(NULL)
  )
  status <- suppressMessages(setup("A study", 7L, root = root))
  expect_identical(nrow(attr(status, "missing")), 0L)
  # The pin joins the guard's `before`, which reports the move.
  before <- regmatches(log$expr, regexpr("before <- [^;]*;", log$expr))
  expect_match(before, 'survminer = "1.0"', fixed = TRUE)
})

# The LinkingTo fill with an installer that fails.
run_fill_failing <- function(lib) {
  env <- new.env()
  env$lib <- lib
  env$out <- character()
  env$fake_install <- function(x, ...) stop("no binary for ", x[1L])
  # Defined in setup.R; lintr cannot resolve it across source files.
  # nolint next: object_usage_linter.
  code <- linking_expr("lib", "/tmp", "fake_install")
  printed <- capture.output(eval(parse(text = code), env))
  list(out = env$out, printed = paste(printed, collapse = "\n"))
}

test_that("a failed LinkingTo fill leaves out its user, not the run", {
  lib <- withr::local_tempdir()
  fake_pkg(lib, "fakeUser", "LinkingTo: fakeLinkDep (>= 0.2.0)")
  fake_pkg(lib, "fakeOther")
  res <- run_fill_failing(lib)
  expect_identical(names(res$out), "fakeUser")
  expect_match(res$out[["fakeUser"]], "needs fakeLinkDep to build",
               fixed = TRUE)
  expect_match(res$printed, "HVTIR_FILLERR=no binary for fakeLinkDep",
               fixed = TRUE)
})

run_floors_failing <- function(lib, essential = character()) {
  env <- new.env()
  env$lib <- lib
  env$upgrade <- TRUE
  env$essential <- essential
  env$out <- character()
  env$fake_install <- function(x, ...) stop("cannot install ", x[1L])
  code <- floors_expr("/tmp", "fake_install")
  code <- sub("quit(status = 5L, save = 'no')", "cat('QUIT5\\n')", code,
              fixed = TRUE)
  out <- paste(capture.output(eval(parse(text = code), env)), collapse = "\n")
  list(out = out, left = env$out)
}

test_that("a failed floor install leaves out an optional package", {
  lib <- withr::local_tempdir()
  dep_pkg(lib, "pkgA", "1.0", "Imports: pkgB (>= 2.0)")
  dep_pkg(lib, "pkgB", "1.0")
  res <- run_floors_failing(lib)
  expect_identical(names(res$left), "pkgA")
  expect_match(res$left[["pkgA"]], "needs pkgB (>= 2.0), has 1.0",
               fixed = TRUE)
  expect_match(res$out, "HVTIR_RAISEERR=cannot install pkgB", fixed = TRUE)
  expect_no_match(res$out, "HVTIR_RAISED=", fixed = TRUE)
  expect_no_match(res$out, "QUIT5", fixed = TRUE)
})

test_that("a failed floor install still stops for a family member", {
  lib <- withr::local_tempdir()
  dep_pkg(lib, "hvtiPlotR", "1.0", "Imports: pkgB (>= 2.0)")
  dep_pkg(lib, "pkgB", "1.0")
  res <- run_floors_failing(lib, essential = "hvtiPlotR")
  expect_length(res$left, 0L)
  expect_match(res$out, "HVTIR_UNMET=hvtiPlotR needs pkgB (>= 2.0)",
               fixed = TRUE)
  expect_match(res$out, "QUIT5", fixed = TRUE)
})

test_that("left_out_closure adds every dependent, transitively", {
  lib <- withr::local_tempdir()
  dep_pkg(lib, "pkgB", "1.0")
  dep_pkg(lib, "pkgC", "1.0", "Imports: pkgB")
  dep_pkg(lib, "pkgD", "1.0", "Depends: pkgC (>= 0.5)")
  dep_pkg(lib, "pkgE", "1.0", "Imports: stats")
  out <- left_out_closure(lib, c(pkgB = "needs x"))
  expect_setequal(names(out), c("pkgB", "pkgC", "pkgD"))
  expect_identical(out[["pkgC"]], "needs pkgB, which is left out")
  expect_identical(out[["pkgD"]], "needs pkgC, which is left out")
  expect_identical(left_out_closure(lib, character()), character())
})

test_that("child 2 widens the left-out list before the guard and snapshot", {
  expr <- finish_expr("/tmp", c(pkgA = "1.0"), essential = "hvtiR")
  at <- anchor_at(expr)
  expect_true(at("unmet <- unmet_requirements(lib)") <
                at("out <- left_out_closure(lib, out)"))
  expect_true(at("out <- left_out_closure(lib, out)") < at("HVTIR_BLOCKED="))
  expect_true(at("HVTIR_BLOCKED=") < at("HVTIR_LEFTOUT="))
  expect_true(at("HVTIR_LEFTOUT=") < at("changed <- "))
  expect_true(at("changed <- ") < at("exclude = if (length(out))"))
  expect_match(expr, 'essential <- "hvtiR"', fixed = TRUE)
})

test_that("a real snapshot keeps a failed fill and its dependents out", {
  skip_on_cran()
  skip_if_not_installed("renv")
  proj <- withr::local_tempdir()
  lib <- file.path(proj, "lib")
  dir.create(lib)
  cran <- c("Repository: CRAN", "Built: R 4.5.0; ; 2026-01-01; unix")
  dep_pkg(lib, "fakeA", "1.0", cran)
  dep_pkg(lib, "fakeB", "1.0", cran, "LinkingTo: fakeMissing")
  dep_pkg(lib, "fakeC", "1.0", cran, "Imports: fakeB")
  writeLines(c("Package: s", "Version: 0.1", "Imports: fakeA, fakeB, fakeC"),
             file.path(proj, "DESCRIPTION"))
  env <- new.env()
  env$lib <- lib
  env$out <- character()
  env$fake_install <- function(x, ...) stop("no binary")
  capture.output(eval(parse(text = linking_expr("lib", proj, "fake_install")),
                      env))
  out <- left_out_closure(lib, env$out)
  expect_setequal(names(out), c("fakeB", "fakeC"))
  withr::local_options(renv.consent = TRUE)
  suppressMessages(capture.output(renv::snapshot(
    proj, library = lib, type = "explicit", prompt = FALSE,
    exclude = names(out)
  )))
  locked <- names(renv::lockfile_read(file.path(proj, "renv.lock"))$Packages)
  expect_identical(locked, "fakeA")
})

test_that("setup() records what the final child left out", {
  root <- withr::local_tempdir()
  local_setup(run_output = paste0(
    "HVTIR_LEFTOUT=fakeB=needs fakeMissing to build, which could not be ",
    "installed;fakeC=needs fakeB, which is left out\nHVTIR_LIB=@LIB@\n"
  ))
  status <- NULL
  expect_warning(
    suppressMessages(status <- setup("A study", 7L, root = root)),
    "set up without 2 packages"
  )
  m <- attr(status, "missing")
  expect_identical(m$package, c("fakeB", "fakeC"))
  expect_identical(m$reason[2L], "needs fakeB, which is left out")
})

test_that("a blocked family member stops setup, naming it", {
  root <- withr::local_tempdir()
  local_setup(
    run_status = 5L,
    run_output = paste0("HVTIR_BLOCKED=hvtiPlotR needs fakeMissing to ",
                        "build, which could not be installed\n")
  )
  err <- tryCatch(setup("A study", 7L, root = root), error = conditionMessage)
  expect_match(err, "hvtiPlotR needs fakeMissing", fixed = TRUE)
  expect_match(err, "cannot", fixed = TRUE)
})

test_that("setup passes derived_from to study_setup and no tracker ID", {
  root <- withr::local_tempdir()
  log <- local_setup()
  setup("An exploration", root = root, derived_from = 12L)
  expect_identical(log$setup_args$derived_from, 12L)
  expect_null(log$setup_args$study_tracker_id)
})

test_that("setup needs exactly one ID, before anything runs", {
  root <- withr::local_tempdir()
  log <- local_setup()
  msg <- "exactly one of"
  expect_error(setup("S", root = root), msg)
  expect_error(setup("S", 7L, root = root, derived_from = 12L), msg)
  expect_identical(log$steps, character(0))
})

test_that("an exploration installs the whole family in one pak call", {
  root <- withr::local_tempdir()
  log <- local_setup()
  setup("S", root = root, derived_from = 12L)
  expect_length(log$pak_lib, 2L)
  family <- install_specs(c("hvtiR", members()$package))
  expect_true(all(family %in% log$pak_lib[[1L]]$specs))
})

test_that("the quoted command names derived_from and drops the NULL ID", {
  cmd <- setup_command("/s", "A", NULL, dots = list(derived_from = 12L))
  expect_match(cmd, "derived_from = 12L", fixed = TRUE)
  expect_no_match(cmd, "study_tracker_id")
  expect_identical(
    setup_command("/s", "A", 7L),
    paste0('hvtiR::setup(root = "/s", study = "A", study_tracker_id = 7L, ',
           "workspace_prefs = FALSE)")
  )
})

test_that("derived_from takes no positional argument", {
  root <- withr::local_tempdir()
  log <- local_setup()
  expect_error(setup("S", 7L, root, FALSE, TRUE, TRUE, 12L), NA)
  expect_null(log$setup_args$derived_from)
  expect_identical(log$setup_args$study_tracker_id, 7L)
})

recording_pak <- function(env) {
  function(specs, lib, repos = NULL) {
    env$calls <- c(env$calls, list(specs))
    invisible(NULL)
  }
}

test_that("pin_textshaping installs the pair when the study has neither", {
  lib <- withr::local_tempdir()
  env <- new.env()
  local_mocked_bindings(
    harfbuzz_version = function() package_version("1.7.5"),
    pak_install_lib = recording_pak(env)
  )
  expect_true(suppressMessages(pin_textshaping(lib, locked = "cli")))
  expect_identical(env$calls, list(c("ragg@1.3.3", "textshaping@0.4.1")))
})

test_that("pin_textshaping leaves new or unknown harfbuzz alone", {
  lib <- withr::local_tempdir()
  local_mocked_bindings(
    pak_install_lib = function(...) stop("must not be reached")
  )
  local_mocked_bindings(harfbuzz_version = function() package_version("8.3.0"))
  expect_false(pin_textshaping(lib))
  local_mocked_bindings(harfbuzz_version = function() NULL)
  expect_false(pin_textshaping(lib))
})

test_that("pin_textshaping leaves an installed or locked pair alone", {
  local_mocked_bindings(
    harfbuzz_version = function() package_version("1.7.5"),
    pak_install_lib = function(...) stop("must not be reached")
  )
  for (pkg in c("ragg", "textshaping")) {
    lib <- withr::local_tempdir()
    dir.create(file.path(lib, pkg))
    msg <- capture.output(res <- pin_textshaping(lib), type = "message")
    expect_false(res)
    expect_match(paste(msg, collapse = " "), "textshaping@0.4.1", fixed = TRUE)
    # Locked but absent, as after a failed restore: still not pinned.
    lib <- withr::local_tempdir()
    expect_false(suppressMessages(pin_textshaping(lib, locked = pkg)))
  }
})

test_that("pin_textshaping reports a failed install and carries on", {
  lib <- withr::local_tempdir()
  local_mocked_bindings(
    harfbuzz_version = function() package_version("1.7.5"),
    pak_install_lib = function(...) stop("no compiler")
  )
  msgs <- character()
  ok <- withCallingHandlers(
    pin_textshaping(lib),
    message = function(m) {
      msgs <<- c(msgs, conditionMessage(m))
      invokeRestart("muffleMessage")
    }
  )
  expect_false(ok)
  expect_true(any(grepl("no compiler", msgs, fixed = TRUE)))
})

test_that("setup pins ragg and textshaping before the family install", {
  root <- withr::local_tempdir()
  log <- local_setup()
  local_mocked_bindings(harfbuzz_version = function() package_version("1.7.5"))
  suppressMessages(setup("A study", 7L, root = root))
  expect_length(log$pak_lib, 3L)
  expect_identical(
    log$pak_lib[[1L]]$specs, c("ragg@1.3.3", "textshaping@0.4.1")
  )
  expect_true("ehrlinger/hvtiRutilities" %in% log$pak_lib[[2L]]$specs)
})

test_that("setup passes the locked packages to pin_textshaping", {
  root <- withr::local_tempdir()
  log <- local_setup()
  locked <- NULL
  local_mocked_bindings(
    pin_textshaping = function(lib, repos = NULL, locked = character()) {
      locked <<- locked
      invisible(FALSE)
    }
  )
  suppressMessages(setup("A study", 7L, root = root, upgrade = FALSE))
  expect_type(locked, "character")
})

fake_pkg_version <- function(lib, pkg, version) {
  f <- file.path(lib, pkg, "DESCRIPTION")
  d <- read.dcf(f)
  d[, "Version"] <- version
  write.dcf(d, f)
}

fake_pkg <- function(lib, pkg, version, ...) {
  dir.create(file.path(lib, pkg))
  write.dcf(
    data.frame(Package = pkg, Version = version, ..., check.names = FALSE),
    file.path(lib, pkg, "DESCRIPTION")
  )
}

test_that("raise_suggested_floors raises a copy below a member's floor", {
  lib <- withr::local_tempdir()
  fake_pkg(lib, "hvtiRtemplates", "1.7.3",
           Suggests = "boostmtree (>= 2.0.13), arrow, ggplot2 (>= 3.5.0)",
           Remotes = "ehrlinger/ggBoostedTrees, boostmtree=ehrlinger/b/b@v2")
  fake_pkg(lib, "boostmtree", "2.0.2")
  fake_pkg(lib, "someother", "1.0.0", Suggests = "arrow (>= 99)")
  env <- new.env()
  local_mocked_bindings(pak_install_lib = recording_pak(env))
  specs <- suppressMessages(
    raise_suggested_floors(lib, c("hvtiR", "hvtiRtemplates"))
  )
  # ggplot2 is absent and stays absent; someother is not a member.
  expect_identical(specs, "boostmtree=ehrlinger/b/b@v2")
  expect_identical(env$calls, list("boostmtree=ehrlinger/b/b@v2"))
})

test_that("raise_suggested_floors under upgrade = FALSE installs nothing", {
  lib <- withr::local_tempdir()
  fake_pkg(lib, "hvtiRtemplates", "1.7.3", Suggests = "boostmtree (>= 2.0.13)")
  fake_pkg(lib, "boostmtree", "2.0.2")
  local_mocked_bindings(
    pak_install_lib = function(...) stop("must not be reached")
  )
  msg <- capture.output(
    specs <- raise_suggested_floors(lib, "hvtiRtemplates", upgrade = FALSE),
    type = "message"
  )
  expect_identical(specs, "boostmtree")
  expect_match(paste(msg, collapse = " "), "renv::install", fixed = TRUE)
})

test_that("raise_suggested_floors is quiet when floors are met", {
  lib <- withr::local_tempdir()
  fake_pkg(lib, "hvtiRtemplates", "1.7.3", Suggests = "boostmtree (>= 2.0.13)")
  fake_pkg(lib, "boostmtree", "2.0.15")
  local_mocked_bindings(
    pak_install_lib = function(...) stop("must not be reached")
  )
  expect_silent(specs <- raise_suggested_floors(lib, "hvtiRtemplates"))
  expect_identical(specs, character())
})

test_that("setup raises suggested floors after the family install", {
  root <- withr::local_tempdir()
  log <- local_setup()
  seen <- NULL
  local_mocked_bindings(
    raise_suggested_floors = function(lib, family, repos = NULL,
                                      upgrade = TRUE) {
      seen <<- list(family = family, upgrade = upgrade)
      invisible(character())
    }
  )
  suppressMessages(setup("A study", 7L, root = root, upgrade = FALSE))
  expect_true("hvtiRtemplates" %in% seen$family)
  expect_false(seen$upgrade)
})

test_that("raise_suggested_floors takes the strictest floor and its remote", {
  lib <- withr::local_tempdir()
  fake_pkg(lib, "hvtiRa", "1.0.0", Suggests = "foo (>= 1.0)",
           Remotes = "foo=me/foo@v1")
  fake_pkg(lib, "hvtiRb", "1.0.0", Suggests = "foo (>= 2.0)",
           Remotes = "foo=me/foo@v2")
  fake_pkg(lib, "foo", "0.5")
  env <- new.env()
  local_mocked_bindings(pak_install_lib = recording_pak(env))
  suppressMessages(raise_suggested_floors(lib, c("hvtiRa", "hvtiRb")))
  expect_identical(env$calls, list("foo=me/foo@v2"))
})

test_that("raise_suggested_floors uses another member's remote if needed", {
  lib <- withr::local_tempdir()
  fake_pkg(lib, "hvtiRa", "1.0.0", Suggests = "foo (>= 1.0)",
           Remotes = "foo=me/foo@v2")
  fake_pkg(lib, "hvtiRb", "1.0.0", Suggests = "foo (>= 2.0)")
  fake_pkg(lib, "foo", "0.5")
  env <- new.env()
  local_mocked_bindings(pak_install_lib = recording_pak(env))
  suppressMessages(raise_suggested_floors(lib, c("hvtiRa", "hvtiRb")))
  expect_identical(env$calls, list("foo=me/foo@v2"))
})

test_that("raise_suggested_floors raises each alone, clears pak's staging", {
  lib <- withr::local_tempdir()
  fake_pkg(lib, "hvtiRa", "1.0.0", Suggests = "bad (>= 2.0), good (>= 2.0)")
  fake_pkg(lib, "bad", "1.0")
  fake_pkg(lib, "good", "1.0")
  tried <- character()
  local_mocked_bindings(
    pak_install_lib = function(specs, lib, repos = NULL) {
      tried <<- c(tried, specs)
      if (identical(specs, "bad")) {
        dir.create(file.path(lib, "_cache"))
        stop("no compiler")
      }
      fake_pkg_version(lib, specs, "2.0")
    }
  )
  msg <- capture.output(raise_suggested_floors(lib, "hvtiRa"),
                        type = "message")
  expect_setequal(tried, c("bad", "good"))
  expect_false(dir.exists(file.path(lib, "_cache")))
  msg <- paste(msg, collapse = " ")
  expect_match(msg, "no compiler", fixed = TRUE)
  # Only bad is still low.
  expect_match(msg, "Still below the version the family suggests: bad 1.0",
               fixed = TRUE)
  expect_no_match(msg, "Still below[^.]*good", perl = TRUE)
})

test_that("raise_suggested_floors reports a raise that missed the floor", {
  lib <- withr::local_tempdir()
  fake_pkg(lib, "hvtiRa", "1.0.0", Suggests = "foo (>= 2.0)")
  fake_pkg(lib, "foo", "1.0")
  local_mocked_bindings(pak_install_lib = function(...) invisible(NULL))
  msg <- capture.output(raise_suggested_floors(lib, "hvtiRa"),
                        type = "message")
  expect_match(paste(msg, collapse = " "), "Still below", fixed = TRUE)
})

test_that("raise_suggested_floors leaves == and < requirements alone", {
  lib <- withr::local_tempdir()
  fake_pkg(lib, "hvtiRa", "1.0.0", Suggests = "foo (== 1.0)")
  fake_pkg(lib, "foo", "1.2")
  local_mocked_bindings(
    pak_install_lib = function(...) stop("must not be reached")
  )
  expect_identical(raise_suggested_floors(lib, "hvtiRa"), character())
})

test_that("pin_textshaping clears pak's staging after a failed install", {
  lib <- withr::local_tempdir()
  local_mocked_bindings(
    harfbuzz_version = function() package_version("1.7.5"),
    pak_install_lib = function(specs, lib, repos = NULL) {
      dir.create(file.path(lib, "_cache"))
      stop("no compiler")
    }
  )
  expect_false(suppressMessages(pin_textshaping(lib)))
  expect_false(dir.exists(file.path(lib, "_cache")))
})

test_that("pin_textshaping is quiet once the study holds the pinned pair", {
  lib <- withr::local_tempdir()
  fake_pkg(lib, "ragg", "1.3.3")
  fake_pkg(lib, "textshaping", "0.4.1")
  local_mocked_bindings(
    harfbuzz_version = function() package_version("1.7.5"),
    pak_install_lib = function(...) stop("must not be reached")
  )
  expect_silent(res <- pin_textshaping(lib, locked = c("ragg", "textshaping")))
  expect_false(res)
})

test_that("harfbuzz_version is NULL off Linux", {
  local_mocked_bindings(sys_name = function() "Darwin")
  expect_null(harfbuzz_version())
})

test_that("clear_pak_staging leaves a _cache that is a package", {
  lib <- withr::local_tempdir()
  fake_pkg(lib, "_cache", "1.0")
  clear_pak_staging(lib)
  expect_true(dir.exists(file.path(lib, "_cache")))
  unlink(file.path(lib, "_cache"), recursive = TRUE)
  dir.create(file.path(lib, "_cache"))
  clear_pak_staging(lib)
  expect_false(dir.exists(file.path(lib, "_cache")))
})
