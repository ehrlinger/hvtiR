#' Which install targets are already loaded
#'
#' Pure: `loaded` is a parameter rather than a call to
#' [base::loadedNamespaces()] inside the body, so the guard can be tested
#' without loading anything.
#'
#' @param targets Character vector of package names about to be installed.
#' @param loaded Character vector of loaded namespace names.
#' @return The subset of `targets` present in `loaded`, possibly empty.
#' @noRd
check_loaded <- function(targets, loaded = loadedNamespaces()) {
  intersect(targets, loaded)
}

#' Map member package names to their GitHub specs
#'
#' @param registry The registry, as returned by [hvtiR::members()].
#' @param packages Character vector of member package names.
#' @return A character vector of `"owner/repo"` strings, in the order of
#'   `packages`.
#' @noRd
build_specs <- function(registry, packages) {
  index <- match(packages, registry$package)

  if (anyNA(index)) {
    # Used in the glue string below; lintr cannot parse cli's {}
    # interpolation and so reports it as assigned-but-unused.
    # nolint next: object_usage_linter.
    unknown <- packages[is.na(index)]
    cli::cli_abort("{.pkg {unknown}} {?is/are} not an hvtiR member.")
  }

  registry$repo[index]
}

#' Install specs with pak
#'
#' The seam that performs the actual installation, isolated so that tests can
#' replace it and never install anything.
#'
#' The library is named rather than left to pak, which would otherwise honor
#' a `pkg.library` option and could install somewhere other than the library
#' `require_study_library()` checked.
#'
#' @param specs Character vector of `"owner/repo"` strings.
#' @param lib The library to install into.
#' @return The value returned by [pak::pak()], invisibly.
#' @noRd
pak_install <- function(specs, lib = session_library()) {
  if (!requireNamespace("pak", quietly = TRUE)) {
    cli::cli_abort(c(
      "The {.pkg pak} package is required to install hvtiR members.",
      i = 'Install it with {.code install.packages("pak")}, then try again.'
    ))
  }

  invisible(pak::pak(specs, lib = lib, ask = FALSE))
}

#' Point dated snapshots at the latest view of the same repository
#'
#' Posit Package Manager serves its current index at `latest` in place of the
#' date or transaction id, so the swap keeps the server, the distribution and
#' the binary path the site chose. Other repositories are returned unchanged.
#'
#' @param repos A named character vector, as `getOption("repos")` returns.
#' @return `repos`, with every element `snapshot_repos()` flags rewritten.
#' @noRd
latest_repos <- function(repos) {
  # By URL, not by name: a repository vector need not be named.
  dated <- repos %in% snapshot_repos(repos)
  repos[dated] <- sub(
    "/([0-9]{4}-[0-9]{2}-[0-9]{2}|[0-9]{5,})/?$", "/latest", repos[dated]
  )
  repos
}

#' The one line that sets `repos`
#'
#' Spells out every repository rather than only the changed one, so pasting
#' it does not drop a site's other repositories. [base::deparse1()] quotes a
#' name that is not syntactic and omits one that is absent; [base::c()] drops
#' attributes other than names, such as the `RStudio` flag RStudio sets.
#'
#' @param repos A character vector, named or not.
#' @return A length-1 character string of R code.
#' @noRd
repos_override <- function(repos) {
  paste0(
    "options(repos = ",
    deparse1(c(repos), collapse = "", width.cutoff = 500L),
    ")"
  )
}

#' Explain a failed install, when the cause is an unmet dependency floor
#'
#' pak reports a floor the repositories cannot meet as "Could not solve
#' package dependencies", which names the package but not the remedy. When
#' the solve failed and a member's floor is unmet, this aborts with the floor
#' and, when a repository is a dated snapshot, the `repos` line that works.
#' Any other error is rethrown untouched, as is a failed solve this does not
#' explain.
#'
#' Only the members sent to pak are examined: a floor some other member
#' declares cannot be why this solve failed.
#'
#' @param err The condition `pak_install()` signalled.
#' @param packages Character vector of the member package names sent to pak.
#' @return Does not return.
#' @noRd
explain_install_failure <- function(err, packages) {
  if (!grepl("Could not solve", conditionMessage(err), fixed = TRUE)) {
    stop(err)
  }

  repos <- getOption("repos")
  unmet <- member_unmet_floors(repos, packages)
  if (inherits(unmet, "condition") || is.null(unmet) || nrow(unmet) == 0L) {
    stop(err)
  }

  lines <- unmet_floor_lines(unmet)
  names(lines) <- rep("x", length(lines))
  bullets <- c(
    "The package repositories cannot meet a member's dependency floor.",
    lines
  )

  if (length(snapshot_repos(repos)) > 0L) {
    bullets <- c(
      bullets,
      i = "A repository is a dated snapshot. For this session, run:",
      " " = "{.code {repos_override(latest_repos(repos))}}",
      i = "then {.code hvtiR::install()} again.",
      i = "Ask the server administrator to move the snapshot forward."
    )
  } else {
    bullets <- c(
      bullets,
      i = "Add a repository that carries these versions, then try again."
    )
  }

  cli::cli_abort(bullets, class = "hvtiR_unmet_floor", parent = err)
}

#' Close a target set over in-family dependencies
#'
#' @param packages Character vector of member package names.
#' @param deps Dependency edges, as returned by `member_deps()`.
#' @param registry The registry, used to order the result.
#' @return `packages` plus every member reachable from it through `deps`,
#'   ordered as the registry orders them.
#' @noRd
expand_targets <- function(packages,
                           deps = member_deps(),
                           registry = members()) {
  out <- packages

  repeat {
    extra <- unlist(deps[intersect(out, names(deps))], use.names = FALSE)
    fresh <- setdiff(extra, out)
    if (length(fresh) == 0L) break
    out <- c(out, fresh)
  }

  registry$package[registry$package %in% out]
}

#' Install a set of members
#'
#' Every spec goes to [pak::pak()] in one call, so pak solves the members
#' and the dependencies they share, such as `TemporalHazard`, which
#' `hvtiRlifetables` and `hvtiRtemplates` both import, together and against
#' one another's GitHub `main`.
#'
#' When pak cannot solve because a dependency floor is newer than the
#' repositories offer, `explain_install_failure()` names the floor and the
#' `repos` override in place of pak's raw error.
#'
#' @param packages Character vector of member package names.
#' @param force Bypass the loaded-namespace guard.
#' @param pin Install the ragg and textshaping pair [pin_textshaping()] names
#'   first, when the system harfbuzz is too old. `FALSE` for `setup()`'s
#'   bootstrap, which pins in the study itself.
#' @return The character vector of specs passed to pak, invisibly.
#' @noRd
install_members <- function(packages,
                            force = FALSE,
                            loaded_action = c("error", "warning"),
                            command = "install()",
                            pin = TRUE) {
  loaded_action <- match.arg(loaded_action)

  if (length(packages) == 0L) {
    cli::cli_alert_success("All hvtiR members are up to date.")
    return(invisible(character(0)))
  }

  warn_shared_cache()
  blocked <- check_loaded(packages)

  if (length(blocked) > 0L && !force) {
    condition <- c(
      paste0(
        "Cannot install required {.pkg {blocked}}: already loaded ",
        "in this session."
      ),
      i = paste0(
        "No members were installed. ",
        "{cli::qty(length(blocked))}Restart R and run {.run hvtiR::",
        command,
        "} before anything attaches {?it/them}."
      ),
      i = "Pass {.code force = TRUE} to install anyway (unsafe on Windows)."
    )

    if (loaded_action == "warning") {
      # A warning prints after the call returns, and is lost entirely under
      # suppressWarnings() or options(warn = -1). Say it now as well, so
      # "update did nothing" never happens without a word.
      cli::cli_alert_danger(
        "Nothing installed: {.pkg {blocked}} {?is/are} loaded in this session."
      )
      cli::cli_warn(condition)
      return(invisible(structure(character(0), blocked = blocked)))
    }

    cli::cli_abort(condition)
  }

  # On a harfbuzz too old for textshaping 1.1.0 (RHEL 8), install the pair
  # setup() pins before the members, which would otherwise pull the current
  # ragg and textshaping and fail to compile them.
  if (pin) {
    project <- Sys.getenv("RENV_PROJECT", "")
    pair <- c("ragg", "textshaping")
    locked <- if (nzchar(project)) {
      pair[!is.na(locked_versions(pair, project))]
    } else {
      character()
    }
    pin_textshaping(
      session_library(),
      locked = locked, command = paste0("hvtiR::", command)
    )
  }

  specs <- build_specs(members(), packages)
  tryCatch(
    pak_install(specs),
    error = function(err) explain_install_failure(err, packages)
  )

  cli::cli_alert_success("Installed {length(specs)} member{?s}.")
  if (length(blocked) > 0L) {
    # Forced past the guard: the session still runs the old copies.
    cli::cli_alert_warning(paste0(
      "Restart R: {.pkg {blocked}} {?was/were} loaded and ",
      "{?runs/run} the old version until you do."
    ))
  }
  invisible(specs)
}

# hvtiR is deliberately not a member of its own registry -- an installer that
# resolved itself would be circular -- so its repository is named here rather
# than looked up in members().
# Package constant, spelled like MIN_R_VERSION so that it reads as a constant
# and not as a local at its use site.
# nolint next: object_name_linter.
SELF_REPO <- "ehrlinger/hvtiR"

#' Check hvtiR itself against its own repository
#'
#' Because `hvtiR` is absent from [hvtiR::members()], nothing else in the
#' package looks at it. Without this, `update()` can leave a user current on
#' every member and silently stale on the tool that installed them.
#'
#' Pure given its arguments, following `classify_status()`, so every state is
#' testable without a network call.
#'
#' @param installed Installed `hvtiR` version, or `NA_character_`.
#' @param latest Version on the repository's `main`, or `NA_character_`.
#' @param remote Was the remote consulted?
#' @return A list with `installed`, `latest`, and a `state` as returned by
#'   `classify_status()`.
#' @noRd
self_check <- function(installed = installed_version("hvtiR"),
                       latest = if (remote) {
                         remote_version(SELF_REPO)
                       } else {
                         NA_character_
                       },
                       remote = TRUE) {
  list(
    installed = as.character(installed),
    latest = as.character(latest),
    state = classify_status(installed, latest, remote = remote)
  )
}

#' Report hvtiR's own version
#'
#' `update()` cannot update `hvtiR` in place: calling it means the namespace is
#' already loaded, so the guard in `install_members()` would refuse. Reporting
#' is therefore the whole remedy, and the message names the bootstrap command
#' rather than offering to run it.
#'
#' @param self A list as returned by `self_check()`.
#' @return `NULL`, invisibly. Called for the message.
#' @noRd
report_self <- function(self) {
  if (self$state == "stale") {
    cli::cli_alert_warning(
      "hvtiR {self$installed} is behind {self$latest} on GitHub."
    )
    cli::cli_alert_info(
      "Update the installer with {.code pak::pak(\"ehrlinger/hvtiR\")}."
    )
  } else if (self$state == "ahead") {
    cli::cli_alert_info(
      "hvtiR {self$installed} is ahead of {self$latest} on GitHub."
    )
  } else if (self$state %in% c("unknown", "missing")) {
    cli::cli_alert_info(
      "hvtiR {self$installed} - could not be checked against GitHub."
    )
  } else {
    cli::cli_alert_info("hvtiR {self$installed} is current.")
  }

  invisible(NULL)
}

#' The hvtiR version this session runs
#'
#' `installed_version()` reads `DESCRIPTION` from disk, which pak replaces in
#' place on Linux and macOS, while the loaded namespace keeps the version and
#' registry it was loaded with until R restarts. A seam, so tests can set it.
#'
#' @return A version string, or `NA_character_` if hvtiR is not loaded.
#' @noRd
running_version <- function() {
  if (!isNamespaceLoaded("hvtiR")) return(NA_character_)
  unname(getNamespaceVersion("hvtiR"))
}

#' Warn when the active study's library holds debris
#'
#' Two kinds ([library_debris()]): links into a renv cache this user cannot
#' read, which pak sees as not installed and cannot replace; and `_cache`,
#' pak's staging directory left by a failed install, which pak works around
#' but renv's library scan fails on. The repair follows [setup()]'s: remove
#' the debris, then, only when links went, stop using the per-user cache,
#' copy the remaining links in and restore only what was removed, leaving
#' every installed package alone. A bare `renv::restore()` would revert what
#' `install()` or `update()` puts in, and `restore(packages =)` alone would
#' still revert their installed dependencies.
#' @noRd
warn_shared_cache <- function() {
  if (renv_state() != "active") return(invisible(NULL))
  lib <- session_library()
  # Defined in setup.R; lintr cannot resolve it across source files.
  # nolint next: object_usage_linter.
  debris <- library_debris(lib)
  if (length(debris) == 0L) return(invisible(NULL))
  # Read by cli's glue below, which lintr cannot see.
  # nolint start: object_usage_linter.
  links <- setdiff(debris, "_cache")
  cache <- deparse1(file.path(lib, "_cache"))
  rm_cache <- paste0(
    "if (!nzchar(Sys.readlink(", cache, "))) unlink(", cache,
    ", recursive = TRUE, expand = FALSE)"
  )
  rm_links <- paste0("file.remove(", deparse1(file.path(lib, links)), ")")
  # restore(packages =) also restores their dependencies, so exclude what
  # is installed: it may be what this install just updated.
  restore <- paste0(
    "renv::restore(packages = ", deparse1(links), ", exclude = setdiff(",
    "rownames(installed.packages(", deparse1(lib), ", noCache = TRUE)), ",
    deparse1(links), "))"
  )
  rerun <- paste0(
    "hvtiR::setup(root = ", deparse1(Sys.getenv("RENV_PROJECT")),
    ", adopt = TRUE)"
  )
  # nolint end
  stale <- paste(
    "{.file _cache} is pak's staging directory, left by a failed install;",
    "pak works around it, but renv fails when it scans the library."
  )
  if (length(links) == 0L) {
    cli::cli_warn(c(
      "This study's library holds a leftover {.file _cache}.",
      i = paste(stale, "Remove it, in the study:"),
      " " = "{.code {rm_cache}}"
    ))
    return(invisible(NULL))
  }
  steps <- c(
    if ("_cache" %in% debris) {
      paste(
        "Remove {.file _cache}; the renv steps below fail until it is gone:",
        "{.code {rm_cache}}"
      )
    },
    "Remove the links, never their targets: {.code {rm_links}}",
    "Then {.code renv::settings$use.cache(FALSE)}.",
    "Then {.code renv::isolate()}.",
    paste(
      "Then reinstall only the removed packages, leaving installed ones as",
      "they are: {.code {restore}}. A bare {.code renv::restore()} would put",
      "back the lockfile's version of everything, undoing this install."
    )
  )
  steps <- paste0(seq_along(steps), ". ", steps)
  names(steps) <- rep(" ", length(steps))
  cli::cli_warn(c(
    "This study's library holds links pak cannot replace: {.val {links}}.",
    i = "They point into a renv cache this user cannot read.",
    i = if ("_cache" %in% debris) stale,
    i = paste(
      "Repair in this order, in the study, or run {.code {rerun}}, adding",
      "{.arg study} and {.arg study_tracker_id}, from a session started",
      "outside the project:"
    ),
    steps
  ))
}

#' Install every hvtiR member
#'
#' Installs all members from GitHub `main`, whether or not they are already
#' present. This is the command for a project with nothing installed yet;
#' use [hvtiR::update()] to install only what is missing or out of date.
#'
#' It installs only into a project's library: a study's, or another renv
#' project's. In a session whose library is your personal one it stops before
#' installing anything and says what to do: open the study's `.Rproj`, or,
#' in a study or project folder with no renv library yet, run
#' [hvtiR::setup()] there.
#'
#' Any renv project counts, so to try the family without a study, install into
#' a new scratch project. `dir.create()` refuses a folder that already exists,
#' so the project never lands in one that holds other files. `restart = FALSE`
#' and [renv::load()] activate it in this session, whatever the front end:
#'
#' ```r
#' dir <- file.path(
#'   path.expand("~"),
#'   paste0("hvtiR-scratch-", format(Sys.time(), "%Y%m%d-%H%M%S"))
#' )
#' stopifnot(dir.create(dir))
#' renv::init(dir, bare = TRUE, restart = FALSE)
#' renv::load(dir)
#' renv::install(c("pak", "ehrlinger/hvtiR"))
#' hvtiR::install()
#' ```
#'
#' To install outside a study on purpose, on a machine with no study, pass
#' `personal = TRUE`. It installs into this session's library, the first on
#' `.libPaths()`, and installs the same thing: every member from GitHub
#' `main`. Never use it for study work: a study's lockfile does not see that
#' library, so its next snapshot cannot record what the analysis ran on.
#'
#' Members are installed from GitHub rather than CRAN because GitHub is where
#' family releases land first. CRAN is a downstream republication for members
#' that are published there.
#'
#' On Linux with a system harfbuzz older than 2.5.0, such as RHEL 8's, it
#' first installs `ragg` 1.3.3 and `textshaping` 0.4.1, the newest pair that
#' compiles there, as [hvtiR::setup()] does. A study that already has or locks
#' either package keeps it, and the message names the `renv::install()` call
#' that pins them by hand.
#'
#' @param personal Install into this session's library even when it is not a
#'   study's, such as your personal library. `FALSE` by default, so an
#'   install outside a study project stops instead.
#' @param force Bypass the loaded-namespace guard. A package whose namespace
#'   is loaded cannot be safely overwritten; on Windows the write fails and
#'   leaves a broken library. Unsafe: restart R instead.
#' @return The character vector of `"owner/repo"` specs passed to pak,
#'   invisibly.
#' @export
#' @examples
#' \dontrun{
#' install()
#' }
install <- function(force = FALSE, personal = FALSE) {
  require_target_library("install", personal)
  install_members(members()$package, force = force)
}

#' How to get into a study project, for a message
#'
#' A study, or a project folder with no `_study.yml` yet (one made with
#' RStudio's New Project wizard), that has no `renv/activate.R` has no
#' library to open into: opening its `.Rproj` changes nothing, so the hint is
#' [setup()] instead.
#' @param study The enclosing study root, or `NULL` when there is none.
#' @param candidate The project folder `setup()` would adopt, or `NULL`.
#' @return One string: the study's own `.Rproj` when one is there.
#' @noRd
open_project_hint <- function(study = enclosing_study(),
                              candidate = safe_project_candidate()) {
  root <- if (is.null(study)) candidate else study
  if (!is.null(root) &&
        !file.exists(file.path(root, "renv", "activate.R"))) {
    return(paste(
      paste0("{.file ", escape_braces(root), "}"),
      "has no study library yet: run",
      "{.fn hvtiR::setup} here with its Study Tracker title and ID, then",
      "run it again."
    ))
  }
  rproj <- if (is.null(study)) {
    character(0)
  } else {
    list.files(study, pattern = "[.]Rproj$")
  }
  if (length(rproj)) {
    return(paste0(
      "Open the study's project: double-click {.file ",
      escape_braces(rproj[1L]), "} in the Files pane, then run it again."
    ))
  }
  paste(
    "Open the study's project: double-click its {.file .Rproj} file in the",
    "Files pane (or File > Open Project), then run it again."
  )
}

#' [project_candidate()], or `NULL` when the working directory is gone
#' @noRd
safe_project_candidate <- function() {
  tryCatch(project_candidate(), error = function(e) NULL)
}

#' Is this session's library the active study project's?
#' @param project The `RENV_PROJECT` environment variable, possibly `""`.
#' @param library The session's first library.
#' @return `TRUE` or `FALSE`.
#' @noRd
in_study_library <- function(project = Sys.getenv("RENV_PROJECT", ""),
                             library = session_library()) {
  nzchar(project) && path_within(library, project)
}

#' Stop unless this session installs into a study's renv library
#'
#' hvtiR installs into a study's library and never into a personal one.
#' Outside the study's project renv is not active, so the session's library
#' is the user's own, and an install there leaves the study's lockfile
#' behind it (2026-11-12: a later snapshot failed). [setup()] starts a study
#' from outside any project, and installs through a child R in the study.
#' @param command The calling function's name, without parentheses.
#' @param project The `RENV_PROJECT` environment variable, possibly `""`.
#' @param library The session's first library.
#' @param study The enclosing study root, or `NULL`.
#' @param candidate The project folder `setup()` would adopt, or `NULL`.
#' @return `project`, invisibly.
#' @noRd
require_study_library <- function(command,
                                  project = Sys.getenv("RENV_PROJECT", ""),
                                  library = session_library(),
                                  study = enclosing_study(),
                                  candidate = safe_project_candidate()) {
  if (in_study_library(project, library)) return(invisible(project))
  cli::cli_abort(c(
    paste0(
      "This session is not in a study project, so {.fn ", command, "} would ",
      "install into {.file {library}}, the first library on ",
      "{.code .libPaths()}, not a study's. hvtiR installs ",
      "only into a study's library."
    ),
    i = open_project_hint(study, candidate),
    if (is.null(study) && is.null(candidate)) {
      c(i = "A new study starts with {.fn hvtiR::setup}.")
    },
    i = paste0(
      "Developing a family package, not a study? {.code hvtiR::", command,
      "(personal = TRUE)} installs into {.file {library}}, ",
      "the first library on {.code .libPaths()}."
    )
  ))
}

#' Stop unless this session installs into a study, or `personal` says not to
#'
#' `personal = TRUE` is the deliberate way past [require_study_library()],
#' for package development that needs the newest members locally. It says
#' which library it installs into, so the choice is never silent.
#' @param command The calling function's name, without parentheses.
#' @param personal `TRUE` or `FALSE`, as the caller received it.
#' @return `NULL`, invisibly.
#' @noRd
require_target_library <- function(command, personal) {
  if (!isTRUE(personal) && !isFALSE(personal)) {
    cli::cli_abort("{.arg personal} must be {.code TRUE} or {.code FALSE}.")
  }
  if (!personal) {
    require_study_library(command)
    return(invisible(NULL))
  }
  cli::cli_alert_info(
    "Installing into {.file {session_library()}}, by {.code personal = TRUE}."
  )
  cli::cli_alert_info(
    "Not for study work: open the study's project and install there."
  )
  invisible(NULL)
}

#' The status() and doctor() lines for a session outside a study project
#' @return Character vector of formatted lines.
#' @noRd
not_in_project_lines <- function() {
  cli::cli_fmt({
    cli::cli_alert_danger(paste(
      "Not in a study project: {.fn hvtiR::update} would install into the",
      "first library on {.code .libPaths()}, not a study's, so it stops."
    ))
    cli::cli_alert_info(open_project_hint())
  })
}

#' Update out-of-date hvtiR members
#'
#' Installs only the members whose status is `"missing"` or `"stale"`, into
#' the study's library: outside a study project or another renv project it
#' stops before installing anything, as [hvtiR::install()] does, unless
#' you pass `personal = TRUE`. When
#' everything is current, reports that and installs nothing. Members whose
#' version or commit could not be checked against GitHub are reported as
#' unchecked rather than silently treated as current.
#'
#' The target set is expanded over in-family dependencies (see
#' `member_deps()`) before installing, so a stale member's in-family
#' dependency is sent to pak alongside it even when that dependency is
#' already current. Without this, installing e.g. just `hvtiRlifetables`
#' sends pak to CRAN to resolve its `TemporalHazard` import, where the
#' required version may not exist.
#'
#' `hvtiR` itself is checked by [hvtiR::status()], but never installed:
#' calling `update()` means the installer's namespace is already loaded, so it
#' cannot update itself. When the installer is behind GitHub, `update()` stops
#' before installing any member and names `pak::pak("ehrlinger/hvtiR")`. An
#' old installer carries its own release's registry and dependency edges, so
#' members updated through it can be resolved against a stale map. Update
#' hvtiR, restart R, then run `update()` again. It also stops when hvtiR was
#' updated on disk but the session still runs the older copy, which is what
#' happens until R is restarted.
#'
#' On Linux and macOS `update()` installs over a member that is already
#' loaded, then tells you to restart R: the session keeps running the old copy
#' until you do. On Windows it cannot, so there `update()` warns and installs
#' nothing; restart R and run `update()` before those packages attach. The
#' returned empty character vector carries a `blocked` attribute listing the
#' loaded members, so callers can distinguish this from an up-to-date result.
#'
#' On Linux with a system harfbuzz older than 2.5.0, such as RHEL 8's, it
#' first installs `ragg` 1.3.3 and `textshaping` 0.4.1, the newest pair that
#' compiles there, as [hvtiR::setup()] does. A study that already has or locks
#' either package keeps it, and the message names the `renv::install()` call
#' that pins them by hand.
#'
#' @param force Bypass the loaded-namespace guard. `TRUE` by default except
#'   on Windows, where overwriting a loaded package leaves a broken library.
#'   See [hvtiR::install()].
#' @param stale_installer Update members even when hvtiR itself is behind
#'   GitHub, or newer on disk than the copy this session runs. `FALSE` by
#'   default, so an old installer stops rather than resolving members against
#'   its own release's registry.
#' @param personal Update this session's library even when it is not a
#'   study's, such as your personal library. `FALSE` by default. See
#'   [hvtiR::install()].
#' @return The character vector of `"owner/repo"` specs passed to pak,
#'   invisibly. Empty if nothing needed updating. If loaded members prevent
#'   installation, the empty vector has a `blocked` attribute with their names.
#' @export
#' @examples
#' \dontrun{
#' update()
#' }
update <- function(force = .Platform$OS.type != "windows",
                   stale_installer = FALSE, personal = FALSE) {
  require_target_library("update", personal)
  st <- status(remote = TRUE)

  self <- attr(st, "self", exact = TRUE)
  if (is.null(self)) self <- self_check()
  if (identical(self$state, "stale") && !isTRUE(stale_installer)) {
    cli::cli_abort(c(
      paste0(
        "hvtiR {self$installed} is behind {self$latest} on GitHub, so no ",
        "members were updated."
      ),
      i = paste0(
        "Update the installer with {.code pak::pak(\"ehrlinger/hvtiR\")}, ",
        "restart R, then run {.run hvtiR::update()}."
      ),
      i = paste0(
        "Pass {.code stale_installer = TRUE} to update members with this ",
        "installer anyway."
      )
    ))
  }
  running <- running_version()
  restart_first <- !is.na(running) && !is.na(self$installed) &&
    package_version(running) < package_version(self$installed)
  if (restart_first && !isTRUE(stale_installer)) {
    # pak updated hvtiR on disk, but this session still runs the old registry.
    cli::cli_abort(c(
      paste0(
        "This session runs hvtiR {running}, but {self$installed} is ",
        "installed, so no members were updated."
      ),
      i = "Restart R, then run {.run hvtiR::update()}.",
      i = paste0(
        "Pass {.code stale_installer = TRUE} to update members with the ",
        "running installer anyway."
      )
    ))
  }
  report_self(self)
  targets <- st$package[st$status %in% c("missing", "stale")]

  unchecked <- sum(st$status == "unknown")

  if (length(targets) == 0L && unchecked > 0L) {
    cli::cli_alert_warning(
      paste0(
        "Nothing to update, but {unchecked} member{?s} could not be ",
        "checked against GitHub."
      )
    )
    return(invisible(character(0)))
  }

  if (unchecked > 0L) {
    cli::cli_alert_warning(
      "{unchecked} member{?s} could not be checked against GitHub."
    )
  }

  targets <- expand_targets(targets)

  install_members(
    targets,
    force = force,
    loaded_action = "warning",
    command = "update()"
  )
}
