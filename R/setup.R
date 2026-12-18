#' Packages a study needs beyond the members
#'
#' Two groups, kept here beside [members()] so one place owns the list. First,
#' Suggested packages that members' study-facing functions use: `arrow` reads
#' and writes registered data, and `quarto` renders a job, so
#' `hvtiRtemplates::render_job()` and `submit_job()` stop without it. No member
#' imports `quarto`, so a study that installed it by hand still left it out of
#' its lockfile. `ggiraph` gives the `dc-eda` template its hover figures; the
#' template falls back to static ones without it, which is why nothing else
#' declares it. Second, the standard analysis set the team
#' Quick Start used to install by hand, approved for every study on 2026-10-21.
#' renv runs in explicit mode, so a package reaches the lockfile only when the
#' study declares it or something declared needs it.
#'
#' Several of the standard set already arrive as member dependencies
#' (`gtsummary` and `flextable` through hvtiRtables, `randomForestSRC` and
#' `varPro` through ggRandomForests, `haven` and `survival` through several).
#' They are declared anyway: study code calls them directly, and a member
#' dropping one must not drop it from every study's lockfile. All are CRAN
#' packages, so [install_specs()] passes them through to the configured
#' repositories.
#'
#' @return A character vector of package names.
#' @noRd
environment_extras <- function() {
  c(
    "arrow", "quarto", "ggiraph",
    "tidyverse", "haven", "gtsummary", "flextable", "survival", "survminer",
    "randomForestSRC", "varPro", "pacman"
  )
}

#' Every package a study declares
#'
#' @param registry The registry, as returned by [members()].
#' @return A character vector: `hvtiR`, the members, then the extras.
#' @noRd
declared_packages <- function(registry = members()) {
  c("hvtiR", registry$package, environment_extras())
}

#' Install specs for declared packages
#'
#' @param packages Character vector of package names.
#' @param registry The registry, as returned by [members()].
#' @return `packages` with `hvtiR` and members as `"owner/repo"`; other names
#'   are returned unchanged.
#' @noRd
install_specs <- function(packages, registry = members()) {
  repos <- c(SELF_REPO, registry$repo)
  names(repos) <- c("hvtiR", registry$package)
  unname(ifelse(packages %in% names(repos), repos[packages], packages))
}

# The hvtiRutilities release that carries study_setup(derived_from =) and
# study_promote(): 1.5.22 (hvtiRutilities#283, #284, versioned in #285).
# Package constant, spelled like MIN_R_VERSION.
# nolint next: object_name_linter.
UTILITIES_FLOOR <- "1.5.22"

#' An exported hvtiRutilities function, installing the package first if needed
#'
#' Reached by name rather than through Imports, so hvtiR still installs on a
#' bare machine with only cli and utils.
#' @param name Function name.
#' @return The function.
#' @noRd
utilities_fn <- function(name) {
  version <- installed_version("hvtiRutilities")
  if (is.na(version) || package_version(version) < UTILITIES_FLOOR) {
    install_members(
      expand_targets("hvtiRutilities"),
      command = "setup()", pin = FALSE
    )
  }
  getExportedValue("hvtiRutilities", name)
}

#' Run R code in a fresh R process in the study
#'
#' The study's library is the target only in a process that loads the
#' project; this session's namespaces came from another library. renv's own
#' installer, not its pak back end: pak skips LinkingTo packages and the
#' snapshot's validation then aborts (spike check 5). Never force the snapshot.
#' The caller's code turns the pak back end off itself (see `pak_off()`), since
#' `system2(env =)` does not work on Windows.
#' @param expr R code, one string.
#' @param root The study root.
#' @return A list: `status` (integer) and `output` (one string).
#' @noRd
run_in_study <- function(expr, root) {
  owd <- setwd(root)
  on.exit(setwd(owd), add = TRUE)
  # A file, not `-e`: R truncates a long -e argument, and the code embeds the
  # locked versions of every package, which runs to tens of kilobytes.
  script <- tempfile(fileext = ".R")
  on.exit(unlink(script), add = TRUE)
  con <- file(script, open = "w", encoding = "UTF-8")
  writeLines(expr, con)
  close(con)
  out <- suppressWarnings(system2(
    file.path(R.home("bin"), "Rscript"), c("--vanilla", shQuote(script)),
    stdout = TRUE, stderr = TRUE
  ))
  status <- attr(out, "status")
  list(
    status = if (is.null(status)) 0L else status,
    output = paste(out, collapse = "\n")
  )
}

#' The variables a fresh R outside any project gets
#'
#' renv saves each startup variable as `RENV_DEFAULT_<key>` when it
#' activates, writing `"<NA>"` for one that was unset. The fresh R gets those
#' saved values back, so it starts on the user's own libraries, not the
#' study's. `HVTIR_SETUP_CHILD` marks it, so it never starts another.
#' @return A named character vector; `NA` means unset.
#' @noRd
outside_project_env <- function() {
  keys <- c(
    "R_PROFILE", "R_PROFILE_USER", "R_ENVIRON", "R_ENVIRON_USER",
    "R_LIBS_USER", "R_LIBS_SITE", "R_LIBS"
  )
  saved <- paste0("RENV_DEFAULT_", keys)
  values <- Sys.getenv(saved, unset = NA, names = FALSE)
  env <- c(RENV_PROJECT = NA_character_, HVTIR_SETUP_CHILD = "1")
  if (all(is.na(values))) return(env)
  # renv's own marker for "was unset"; set literally it would hide the user's
  # profile.
  values[values %in% "<NA>"] <- NA_character_
  names(values) <- keys
  cleared <- rep(NA_character_, length(saved))
  names(cleared) <- saved
  c(values, cleared, env)
}

#' Set and unset environment variables
#' @param env A named character vector; `NA` unsets.
#' @noRd
apply_env <- function(env) {
  unset <- is.na(env)
  if (any(unset)) Sys.unsetenv(names(env)[unset])
  if (any(!unset)) do.call(Sys.setenv, as.list(env[!unset]))
  invisible(NULL)
}

#' Run a script in a fresh R outside any project
#'
#' From an empty folder, so no project's `.Rprofile` activates renv, and with
#' the variables of [outside_project_env()]. Not `--vanilla`: the user's own
#' profile is what finds their library. Set here and restored, not through
#' `system2(env =)`, which does not work on Windows.
#' @param script Path to an R script.
#' @param capture `TRUE` to return standard output; otherwise the run prints
#'   to the console.
#' @return A list: `status` (integer) and `output` (one string).
#' @noRd
run_outside_project <- function(script, capture = FALSE) {
  env <- outside_project_env()
  old <- Sys.getenv(names(env), unset = NA, names = TRUE)
  apply_env(env)
  on.exit(apply_env(old), add = TRUE)
  dir <- tempfile("hvtiR-setup-")
  dir.create(dir)
  owd <- setwd(dir)
  on.exit({
    setwd(owd)
    unlink(dir, recursive = TRUE)
  }, add = TRUE)
  out <- suppressWarnings(system2(
    file.path(R.home("bin"), "Rscript"), shQuote(script),
    stdout = if (capture) TRUE else "", stderr = if (capture) FALSE else ""
  ))
  if (!capture) return(list(status = as.integer(out), output = ""))
  status <- attr(out, "status")
  list(
    status = if (is.null(status)) 0L else as.integer(status),
    output = paste(out, collapse = "\n")
  )
}

#' Write R code to a script file, as UTF-8
#' @noRd
write_script <- function(lines, path) {
  con <- file(path, open = "w", encoding = "UTF-8")
  on.exit(close(con), add = TRUE)
  writeLines(lines, con)
}

#' Make a path absolute against this session's working directory
#'
#' The fresh R runs in a folder of its own, where a relative path would mean
#' somewhere else.
#' @noRd
absolute_path <- function(path) {
  path <- path.expand(path)
  if (!grepl("^([/\\\\]|[A-Za-z]:)", path)) path <- file.path(getwd(), path)
  normalizePath(path, winslash = "/", mustWork = FALSE)
}

#' `.Platform$OS.type`, as a seam the tests replace
#' @noRd
os_type <- function() .Platform$OS.type

#' `Sys.info()[["sysname"]]`, as a seam the tests replace
#' @noRd
sys_name <- function() Sys.info()[["sysname"]]

#' Say so when installs on Linux will compile from source
#'
#' CRAN and Package Manager's plain URLs serve Linux source packages, so every
#' install compiles: arrow took 28 minutes on a server, and a package whose
#' system libraries are missing fails outright. Package Manager serves the same
#' snapshot as binaries under `__linux__/<distro>/`. The distro is not guessed
#' here; the user's profile is where that URL belongs.
#' @param repos The repositories the installs use.
#' @return `TRUE` when it warned, invisibly.
#' @noRd
source_repos_notice <- function(repos) {
  if (!identical(sys_name(), "Linux")) return(invisible(FALSE))
  if (any(grepl("/__linux__/", repos, fixed = TRUE))) {
    return(invisible(FALSE))
  }
  cli::cli_alert_warning(paste(
    "No repository serves Linux binaries ({.url {unname(repos)}}), so",
    "packages may compile from source: slower, and a package whose system",
    "libraries are missing fails."
  ))
  cli::cli_alert_info(paste(
    "For binaries, interrupt and set Posit Package Manager's URL with",
    "{.code __linux__/<distro>/} in it: in {.file renv.lock} when the study",
    "has one, as its repository is the one used, otherwise in",
    "{.code options(repos = )} in {.file ~/.Rprofile}."
  ))
  invisible(TRUE)
}

#' Whether this session holds a DLL open from inside the study, on Windows
#'
#' Windows locks a loaded DLL, and this session stays alive while the fresh R
#' runs, so the fresh R could not replace that package (see [install()]).
#' @param target The study root.
#' @noRd
holds_study_dlls <- function(target) {
  if (os_type() != "windows") return(FALSE)
  paths <- vapply(getLoadedDLLs(), function(d) d[["path"]], character(1))
  any(vapply(paths, path_within, logical(1), dir = target))
}

#' The hvtiR version a fresh R outside any project loads
#'
#' That R uses the user library, not the study's, so its hvtiR can be older
#' than this session's. An older `setup()` may not know the arguments this one
#' passes it.
#' @return A `package_version`, or `NULL` when hvtiR does not load there.
#' @noRd
fresh_r_hvtir_version <- function() {
  script <- tempfile(fileext = ".R")
  on.exit(unlink(script), add = TRUE)
  write_script(paste(
    'cat("HVTIR_VERSION=", if (requireNamespace("hvtiR", quietly = TRUE))',
    'format(utils::packageVersion("hvtiR")) else "FALSE", "\\n", sep = "")'
  ), script)
  run <- run_outside_project(script, capture = TRUE)
  if (run$status != 0L) return(NULL)
  lines <- trimws(strsplit(run$output, "\n", fixed = TRUE)[[1L]])
  # The marker keeps a profile's own output from being read as the answer.
  found <- sub("^HVTIR_VERSION=", "", grep(
    "^HVTIR_VERSION=[0-9]+([.-][0-9]+)+$", lines, value = TRUE
  ))
  if (length(found) == 0L) return(NULL)
  package_version(found[[length(found)]])
}

#' The fresh R's code that picks the library to update hvtiR in
#'
#' The first library that R sees, unless it is the site or system library or
#' not writable, as when the user library's folder was never created and R
#' dropped it; then the user library, created if need be, so a shared server's
#' site library is never written to. It stops rather than guess when
#' `R_LIBS_USER` is empty or `NULL` (R's way to turn the user library off), or
#' the user library still cannot be written. Base R only: it runs in the fresh
#' R, and a test evaluates it with `.libPaths()` replaced.
#' @return Lines of R code that leave the library in `lib`.
#' @noRd
update_lib_lines <- function() {
  c(
    "lib <- .libPaths()[1L]",
    "shared <- normalizePath(c(.Library.site, .Library), mustWork = FALSE)",
    "# file.access() cannot tell a writable folder on Windows; there the",
    "# shared-library test does the work.",
    "if (file.access(lib, 2L) != 0L ||",
    "    normalizePath(lib, mustWork = FALSE) %in% shared) {",
    "  first <- lib",
    "  lib <- Sys.getenv('R_LIBS_USER')",
    "  lib <- strsplit(lib, .Platform$path.sep, fixed = TRUE)[[1L]][1L]",
    "  if (is.na(lib) || !nzchar(lib) || identical(lib, 'NULL')) {",
    "    stop('The first library, ', first, ', is shared or not writable, ',",
    "         'and R_LIBS_USER names no user library.', call. = FALSE)",
    "  }",
    "  lib <- path.expand(lib)",
    "  dir.create(lib, recursive = TRUE, showWarnings = FALSE)",
    "  if (file.access(lib, 2L) != 0L) {",
    "    stop('The user library, ', lib, ', cannot be written.',",
    "         call. = FALSE)",
    "  }",
    "}"
  )
}

#' Update the fresh R's hvtiR when it is older than this session's
#'
#' Installs through the same R and the same restored library paths the guard
#' checks, into the library [update_lib_lines()] picks. Telling the user to run
#' `pak::pak()` "outside any project" sent the install to the wrong library: a
#' shell `Rscript` wrapper picked another R, and an install inside the study
#' went to the study library.
#' @param fresh,mine The fresh R's version and this session's.
#' @return A list: `ok`, whether the install exited cleanly; `lib` and
#'   `installed`, where it installed and the version it left there; and
#'   `version`, the fresh R's version after it, or `NULL`.
#' @noRd
update_fresh_hvtir <- function(fresh, mine) {
  cli::cli_alert_info(paste(
    "A fresh R outside the project loads {.pkg hvtiR} {fresh}, older than",
    "this session's {mine}. Updating it in the user library."
  ))
  script <- tempfile(fileext = ".R")
  out <- tempfile(fileext = ".txt")
  on.exit(unlink(c(script, out)), add = TRUE)
  write_script(c(
    paste0("hvtir_out <- ", deparse1(out)),
    update_lib_lines(),
    paste0("pak::pak(", deparse1(SELF_REPO), ", lib = lib, ask = FALSE)"),
    "writeLines(c(lib, format(utils::packageVersion('hvtiR', lib.loc = lib))),",
    "           hvtir_out)"
  ), script)
  run <- run_outside_project(script)
  if (run$status != 0L || !file.exists(out)) {
    return(list(ok = FALSE, lib = NULL, installed = NULL, version = NULL))
  }
  res <- readLines(out)
  list(
    ok = TRUE, lib = res[[1L]], installed = package_version(res[[2L]]),
    version = fresh_r_hvtir_version()
  )
}

#' Run `setup()` in a fresh R outside any project, then open the study
#' @param child_cmd The call the fresh R runs, deparsed.
#' @param cmd The call to offer the user if it fails, deparsed.
#' @param target The study root.
#' @param workspace_prefs As for [setup()]. Applied here: RStudio's
#'   preferences belong to this session, and the fresh R has no RStudio.
#' @return What `setup()` returned in the fresh R.
#' @noRd
relaunch_setup <- function(child_cmd, cmd, target, workspace_prefs) {
  cli::cli_alert_info(
    "Running {.fn setup} in a fresh R session outside the project."
  )
  rds <- tempfile(fileext = ".rds")
  script <- tempfile(fileext = ".R")
  on.exit(unlink(c(rds, script)), add = TRUE)
  write_script(c(
    paste("res <-", child_cmd),
    paste0("saveRDS(res, file = ", deparse1(rds), ")")
  ), script)
  run <- run_outside_project(script)
  if (run$status != 0L || !file.exists(rds)) {
    cli::cli_abort(c(
      paste(
        "{.fn setup} stopped in the fresh R session",
        "(exit status {run$status}); its output is above."
      ),
      i = "Rerun it from a session started outside any project: {.code {cmd}}"
    ))
  }
  res <- readRDS(rds)
  if (isTRUE(workspace_prefs)) set_workspace_prefs()
  open_project(target)
  res
}

rstudio_available <- function() {
  requireNamespace("rstudioapi", quietly = TRUE) && rstudioapi::isAvailable()
}

#' Stop RStudio restoring and saving .RData
#' @return `TRUE` if RStudio preferences were written, invisibly.
#' @noRd
set_workspace_prefs <- function() {
  if (!rstudio_available()) return(invisible(FALSE))
  rstudioapi::writeRStudioPreference("load_workspace", FALSE)
  rstudioapi::writeRStudioPreference("save_workspace", "never")
  cli::cli_alert_success(
    "RStudio will no longer restore or save {.file .RData}."
  )
  invisible(TRUE)
}

#' Restart into the study project
#' @param root The study root.
#' @noRd
open_project <- function(root) {
  if (rstudio_available()) {
    rstudioapi::openProject(root)
  } else {
    cli::cli_alert_info(
      "Restart R in {.path {root}} to use the study's library."
    )
  }
  invisible(NULL)
}

#' Code that turns renv's pak back end off in the child
#' @noRd
pak_off <- function() "options(renv.config.pak.enabled = FALSE); "

#' The child's code to read the package names a lockfile records
#' @param root The study root.
#' @return One string of R code.
#' @noRd
locked_expr <- function(root) {
  p <- deparse1(file.path(normalizePath(root, winslash = "/"), "renv.lock"))
  paste0(
    pak_off(),
    "cat('\\nHVTIR_LOCKED=', paste(names(renv::lockfile_read(", p,
    ")$Packages), collapse = ','), '\\n', sep = ''); ",
    "repos <- tryCatch(unlist(renv::lockfile_read(", p,
    ")$R$Repositories), error = function(e) NULL); ",
    "if (!length(repos)) repos <- getOption('repos'); ",
    "repos <- repos[!is.na(repos) & nzchar(repos) & repos != '@CRAN@']; ",
    "cat('HVTIR_REPOS=', if (length(repos)) paste0(names(repos), '=', repos, ",
    "collapse = ';'), '\\n', sep = '')"
  )
}

#' The first library of this session
#' @noRd
session_library <- function() .libPaths()[1L]

#' The last lines of a child's output, safe to hand to cli
#'
#' Child output carries carriage-return progress, ANSI escapes and
#' sometimes invalid UTF-8, none of which cli's wrapping tolerates. Braces
#' are doubled so glue prints them rather than evaluating them.
#' @param output One string.
#' @param n Lines to keep.
#' @return Character vector, one element per line.
#' @noRd
tail_lines <- function(output, n = 40L) {
  output <- iconv(paste(output, collapse = "\n"), "UTF-8", "UTF-8", sub = "?")
  lines <- cli::ansi_strip(unlist(strsplit(output, "[\r\n]+")))
  lines <- lines[nzchar(trimws(lines))]
  lines <- escape_braces(lines)
  utils::tail(lines, n)
}

#' Bullets for a child's output, one `x` bullet per line
#' @noRd
output_bullets <- function(output, n = 40L) {
  lines <- tail_lines(output, n)
  names(lines) <- rep("x", length(lines))
  lines
}

#' Save a child's full raw output where the abort can name it
#' @param output The child's output.
#' @param root The study root. With it the log goes under `renv/logs/` and
#'   the path returned is relative to `root`; without it, to `tempdir()`.
#' @noRd
save_setup_log <- function(output, root = NULL) {
  stamp <- format(Sys.time(), "%Y%m%d-%H%M%S")
  pattern <- paste0("setup-", stamp, "-")
  if (is.null(root)) {
    path <- tempfile(pattern = paste0("hvtiR-", pattern), fileext = ".log")
  } else {
    dir <- file.path(root, "renv", "logs")
    dir.create(dir, recursive = TRUE, showWarnings = FALSE)
    path <- tempfile(pattern = pattern, tmpdir = dir, fileext = ".log")
    rel <- file.path("renv", "logs", basename(path))
  }
  writeBin(charToRaw(enc2native(paste0(output, collapse = "\n"))), path)
  if (is.null(root)) path else rel
}

#' Is `path` inside `dir`?
#' @noRd
path_within <- function(path, dir) {
  path <- normalizePath(path, winslash = "/", mustWork = FALSE)
  dir <- normalizePath(dir, winslash = "/", mustWork = FALSE)
  identical(path, dir) || startsWith(path, paste0(sub("/$", "", dir), "/"))
}

#' A GitHub token from the git credential store
#' @return The token, or `NULL` when there is none.
#' @noRd
gitcreds_token <- function() {
  if (!requireNamespace("gitcreds", quietly = TRUE)) return(NULL)
  tryCatch(
    gitcreds::gitcreds_get("https://github.com")$password,
    error = function(e) NULL
  )
}

#' Does this session have a personal GitHub token?
#'
#' Installs do not need one: pak ships a shared token. renv has none, so a
#' restore of a GitHub-locked package may. The children inherit this session's
#' environment, so a `GITHUB_PAT` serves both pak and renv.
#' @return `TRUE` or `FALSE`.
#' @noRd
github_credentials_available <- function() {
  nzchar(Sys.getenv("GITHUB_PAT")) || !is.null(gitcreds_token())
}

#' How to give renv a GitHub token
#' @noRd
github_credentials_hint <- function() {
  c(
    i = paste(
      "Create a token with {.code usethis::create_github_token()},",
      "scope {.val repo}."
    ),
    i = paste(
      "Put {.code GITHUB_PAT=<token>} in {.file ~/.Renviron}",
      "({.code usethis::edit_r_environ()})."
    ),
    i = "Restart R, then check {.code nzchar(Sys.getenv(\"GITHUB_PAT\"))}."
  )
}

#' The child's code to remove the packages this run added
#'
#' pak's additions are not in the locked state. After a guard trip they stay
#' behind unless removed, and the library would no longer match the lockfile.
#' Only directories with a `DESCRIPTION` that were not in `pkgs_var` go: they
#' were created by this run. A link is removed itself, never its target. A
#' `NULL` list (child 1 did not report one) removes nothing.
#' @param lib_var Name of the child's variable holding the library path.
#' @param pkgs_var Name of the variable holding the package directories the
#'   library had after the restore.
#' @return One string of R code.
#' @noRd
cleanup_expr <- function(lib_var, pkgs_var) {
  paste0(
    "if (!is.null(", pkgs_var, ")) { ",
    "ents <- list.files(", lib_var, "); ",
    "ents <- ents[file.exists(file.path(", lib_var,
    ", ents, 'DESCRIPTION'))]; ",
    "for (a in setdiff(ents, ", pkgs_var, ")) { x <- file.path(", lib_var,
    ", a); if (nzchar(Sys.readlink(x))) file.remove(x) else ",
    "unlink(x, recursive = TRUE) } }; "
  )
}

#' The child's check that no locked package moved
#'
#' A locked dependency can be upgraded to satisfy a newly declared package, and
#' the snapshot would then record it. Compares each locked package's `Version`
#' and, where the lockfile records one, `RemoteSha` with the project library.
#' On a difference it removes what this run added ([cleanup_expr()]), restores
#' the moved packages, reports them and exits 3 without snapshotting. A restore
#' that fails is reported as `HVTIR_RESTOREFAIL=`; the exit is still 3.
#' With `upgrade` the moves are reported as `HVTIR_MOVED=` and nothing rolls
#' back. Expects `lib`, `before` (locked versions), `sha` (locked
#' `RemoteSha`s, `""` when none), `libpkgs` and `upgrade` in the child.
#' @param p The study root, deparsed.
#' @return One string of R code.
#' @noRd
guard_expr <- function(p) {
  paste0(
    # Recommended packages (mgcv, nlme, ...) live in R's system library, so
    # look across every library on the path, the project's first.
    "paths <- unique(c(lib, .libPaths())); ",
    "from_desc <- function(n, f) tryCatch({ ",
    "d <- find.package(n, lib.loc = paths, quiet = TRUE)[1L]; ",
    "if (is.na(d)) return(NA_character_); ",
    "read.dcf(file.path(d, 'DESCRIPTION'), fields = f)[1L, 1L] }, ",
    "error = function(e) NA_character_); ",
    "now <- vapply(names(before), from_desc, '', f = 'Version'); ",
    "nowsha <- vapply(names(before), function(n) { ",
    "s <- from_desc(n, 'RemoteSha'); if (is.na(s)) '' else s }, ''); ",
    "lsha <- sha[names(before)]; ",
    "bysha <- !is.na(lsha) & nzchar(lsha) & nowsha != lsha; ",
    # "1.2-5" and "1.2.5" are one version: compare as versions, not strings.
    "moved <- vapply(names(before), function(n) is.na(now[[n]]) || ",
    "!isTRUE(tryCatch(package_version(now[[n]]) == package_version(",
    "before[[n]]), error = function(e) now[[n]] == before[[n]])), NA); ",
    "changed <- names(before)[moved | bysha]; ",
    "if (length(changed)) { ",
    "moves <- paste0(changed, ':', before[changed], '->', ",
    "now[changed], ifelse(bysha[changed], paste0(' (RemoteSha ', ",
    "substr(lsha[changed], 1L, 7L), '->', substr(nowsha[changed], 1L, 7L), ",
    "')'), ''), collapse = ','); ",
    "if (upgrade) { ",
    "cat('\\nHVTIR_MOVED=', moves, '\\n', sep = '') } else { ",
    cleanup_expr("lib", "libpkgs"),
    "tryCatch(renv::restore(project = ", p, ", packages = changed, ",
    "prompt = FALSE), error = function(e) { ",
    "cat('\\nHVTIR_RESTOREFAIL=', paste(changed, collapse = ','), '\\n', ",
    "sep = ''); ",
    "cat('HVTIR_RESTOREERR=', gsub('[\\r\\n]+', ' ', conditionMessage(e)), ",
    "'\\n', sep = '') }); ",
    "cat('\\nHVTIR_CHANGED=', moves, '\\n', sep = ''); ",
    "quit(status = 3L, save = 'no') } }; "
  )
}

#' Entries of a library that block renv and pak
#'
#' A study's `renv/library` is shared by the team, but renv's default cache is
#' per user, so the library fills with symlinks into home caches that a
#' teammate cannot read. pak sees such a link as "not installed" and cannot
#' replace it. Base R only: [unlink_expr()] ships this function to the child.
#' A failed pak install also leaves its staging directory, `_cache`, a real
#' directory without a `DESCRIPTION`, which renv then trips over on every scan.
#' @param lib A library path.
#' @return Names of the entries: `_cache` when it is that leftover, then each
#'   symlink whose target is missing or unreadable.
#' @noRd
# Package constant, spelled like MIN_R_VERSION.
# nolint next: object_name_linter.
DEBRIS_SRC <- paste(
  "function(lib) {",
  "entries <- list.files(lib, all.files = TRUE, no.. = TRUE);",
  "path <- file.path(lib, entries);",
  "link <- nzchar(Sys.readlink(path));",
  "desc <- file.path(path, 'DESCRIPTION');",
  "dead <- link & (!file.exists(path) | file.access(path, 4L) != 0L |",
  "(dir.exists(path) & file.access(path, 1L) != 0L) |",
  "(file.exists(desc) & file.access(desc, 4L) != 0L));",
  "staging <- entries == '_cache' & !link & dir.exists(path) &",
  "!file.exists(file.path(path, 'DESCRIPTION'));",
  "c(entries[staging], entries[dead]) }"
)
library_debris <- eval(parse(text = DEBRIS_SRC))

#' Real packages in a library whose `DESCRIPTION` the user cannot read
#'
#' These belong to a teammate and are not ours to delete, so setup stops and
#' names them. Base R only: [unreadable_expr()] ships it to the child.
#' @param lib A library path.
#' @return Names of the package directories (not links) with an existing but
#'   unreadable `DESCRIPTION`.
#' @noRd
# Package constant, spelled like MIN_R_VERSION.
# nolint next: object_name_linter.
UNREADABLE_SRC <- paste(
  "function(lib) {",
  "entries <- list.files(lib, all.files = TRUE, no.. = TRUE);",
  "path <- file.path(lib, entries);",
  "desc <- file.path(path, 'DESCRIPTION');",
  "entries[!nzchar(Sys.readlink(path)) & dir.exists(path) &",
  "file.exists(desc) & file.access(desc, 4L) != 0L] }"
)
library_unreadable <- eval(parse(text = UNREADABLE_SRC))

#' The child's code to stop on [library_unreadable()] packages
#' @param lib_var Name of the child's variable holding the library path.
#' @return One string of R code.
#' @noRd
unreadable_expr <- function(lib_var) {
  paste0(
    "library_unreadable <- ", UNREADABLE_SRC, "; ",
    "bad <- library_unreadable(", lib_var, "); ",
    "if (length(bad)) { cat('\\nHVTIR_UNREADABLE=', ",
    "paste(bad, collapse = ','), ",
    "'\\n', sep = ''); quit(status = 4L, save = 'no') }; "
  )
}

#' The child's code to clear [library_debris()] from the project library
#'
#' Removes each link itself, never its target and never recursively; the one
#' real directory it removes is pak's `_cache`. Prints `HVTIR_UNLINKED=` with
#' the names when it removed any; the following restore reinstalls them.
#' @param lib_var Name of the child's variable holding the library path.
#' @return One string of R code.
#' @noRd
unlink_expr <- function(lib_var) {
  paste0(
    "library_debris <- ", DEBRIS_SRC, "; ",
    "gone <- library_debris(", lib_var, "); ",
    "for (g in gone) { x <- file.path(", lib_var, ", g); ",
    "if (nzchar(Sys.readlink(x))) file.remove(x) else ",
    "unlink(x, recursive = TRUE, expand = FALSE) }; ",
    "if (length(gone)) cat('\\nHVTIR_UNLINKED=', ",
    "paste(gone, collapse = ','), '\\n', sep = ''); "
  )
}

#' Rewrite study repositories to the session's binary form of the same ones
#'
#' Posit Package Manager serves one snapshot as source at `<base>/<snapshot>`
#' and as binaries at `<base>/__linux__/<distro>/<snapshot>`. A study's
#' lockfile often records the source form, and installing from it compiles
#' every package, which some cannot do with a server's default compiler. A
#' study repository is replaced only by a session repository that is exactly
#' its `__linux__/<distro>/` form: same scheme, host, port, path and
#' snapshot. The distro is never guessed and the snapshot never changed.
#'
#' R's default CRAN (`https://cloud.r-project.org`, or `@CRAN@` unset) is also
#' replaced, by the session repository of the same name whose URL is a
#' `__linux__/<distro>/latest` one: that is what a child started with
#' `--vanilla`, which never reads the site profile, records in a new study's
#' lockfile. Only `latest`, which carries what CRAN does; a dated snapshot
#' could lack the versions the lock records. A mirror named otherwise was
#' someone's choice and is kept.
#'
#' Self-contained base R, because the children evaluate its deparsed source.
#' @param study The study's repositories, a named character vector.
#' @param session The session's repositories, e.g. `getOption("repos")`.
#' @return `study`, with each repository swapped for its binary form when the
#'   session has one.
#' @noRd
binary_repos <- function(study, session) {
  snames <- names(session)
  session <- as.character(session)
  default_cran <- c("https://cloud.r-project.org", "@CRAN@")
  for (i in seq_along(study)) {
    if (sub("/$", "", study[[i]]) %in% default_cran) {
      same <- !is.null(snames) & snames %in% names(study)[i]
      hit <- which(same & grepl("/__linux__/[^/]+/latest/?$", session))
      if (length(hit)) study[[i]] <- session[[hit[1L]]]
      next
    }
    parts <- regmatches(
      study[[i]],
      regexec("^(https?://[^/]+(?:/[^/]+)*)/([^/]+)/?$", study[[i]],
              perl = TRUE)
    )[[1L]]
    if (length(parts) != 3L) next
    pre <- paste0(parts[[2L]], "/__linux__/")
    post <- paste0("/", parts[[3L]])
    cand <- sub("/$", "", session)
    mid <- substring(cand, nchar(pre) + 1L, nchar(cand) - nchar(post))
    found <- startsWith(cand, pre) & endsWith(cand, post) &
      nchar(cand) > nchar(pre) + nchar(post) &
      nzchar(mid) & !grepl("/", mid, fixed = TRUE)
    if (any(found)) study[[i]] <- session[found][[1L]]
  }
  study
}

#' This session's repositories, without R's unset placeholder
#'
#' The children run with `--vanilla` and never read the site profile, which is
#' where a server names its Package Manager, so they are handed these.
#' @return A named character vector, or `NULL` when none is set.
#' @noRd
session_repos <- function() {
  repos <- getOption("repos")
  repos <- repos[!is.na(repos) & nzchar(repos) & repos != "@CRAN@"]
  if (length(repos)) repos else NULL
}

#' Child code that sets the repositories for the run
#'
#' `renv::load()` resets `repos` from the lockfile, so this follows it.
#' @param repos A named character vector, or `NULL` for nothing.
#' @return One string of R code, defining `hvtir_repos`.
#' @noRd
repos_expr <- function(repos) {
  if (!length(repos)) return("")
  paste0(
    "hvtir_repos <- ", deparse1(c(repos), width.cutoff = 500L), "; ",
    "options(repos = hvtir_repos); "
  )
}

#' Parse the `HVTIR_REPOS` line a child reports
#' @param x The line's value, `name=url;name=url`, or empty.
#' @return A named character vector, or `NULL`.
#' @noRd
parse_repos <- function(x) {
  if (length(x) != 1L || !nzchar(x)) return(NULL)
  pairs <- strsplit(strsplit(x, ";", fixed = TRUE)[[1L]], "=", fixed = TRUE)
  stats::setNames(
    vapply(pairs, function(p) paste(p[-1L], collapse = "="), ""),
    vapply(pairs, `[`, "", 1L)
  )
}

#' Child run 1: restore the lockfile, report the library and locked versions
#' @param root The study root.
#' @param repos The repositories to restore from, or `NULL` to leave renv's.
#' @return One string of R code.
#' @noRd
restore_expr <- function(root, repos = NULL) {
  p <- deparse1(normalizePath(root, winslash = "/"))
  paste0(
    pak_off(),
    "renv::load(", p, "); ",
    repos_expr(repos),
    "lib <- renv::paths$library(project = ", p, "); ",
    unreadable_expr("lib"),
    # Clear first: a leftover `_cache` makes renv's own library scan fail.
    unlink_expr("lib"),
    "renv::settings$use.cache(FALSE, project = ", p, "); ",
    "renv::isolate(project = ", p, "); ",
    "renv::settings$snapshot.type('explicit', project = ", p, "); ",
    "renv::restore(project = ", p, ", prompt = FALSE",
    if (length(repos)) ", repos = hvtir_repos", "); ",
    "locked <- renv::lockfile_read(file.path(", p, ", 'renv.lock'))$Packages; ",
    "cat('\\nHVTIR_LIB=', lib, '\\n', sep = ''); ",
    # name:version:RemoteSha, the sha empty when the record has none.
    "cat('HVTIR_LOCKVER=', if (length(locked)) paste0(names(locked), ':', ",
    "vapply(locked, function(x) as.character(x$Version), ''), ':', ",
    "vapply(locked, function(x) if (is.null(x$RemoteSha)) '' else ",
    "as.character(x$RemoteSha), ''), collapse = ','), '\\n', sep = ''); ",
    # The library as the lockfile left it: what a guard trip must go back to.
    "ents <- list.files(lib); ",
    "cat('HVTIR_LIBPKGS=', paste(ents[file.exists(file.path(lib, ents, ",
    "'DESCRIPTION'))], collapse = ','), '\\n', sep = '')"
  )
}

#' The child's code to install the build-time dependencies pak skips
#'
#' pak installs hard dependencies but not `LinkingTo` packages, and the
#' snapshot's validation then aborts. Those are CRAN packages, which renv
#' installs from the configured repositories with no GitHub API. An install
#' that fails does not stop the child: each package that still lacks one is
#' named in `out`, the child's left-out list, for [left_out_closure()].
#' Expects `out` in the child.
#' @param lib_var Name of the child's variable holding the library path.
#' @param project The study root.
#' @param installer The function that installs, called as `installer(need,
#'   project =, prompt =)`; a test passes the name of its own.
#' @param repos The repositories to install from, or `NULL` for renv's; the
#'   child must have set `hvtir_repos` (see [repos_expr()]).
#' @return One string of R code.
#' @noRd
linking_expr <- function(lib_var, project, installer = "renv::install",
                         repos = NULL) {
  p <- deparse1(project)
  paste0(
    "d <- file.path(", lib_var, ", list.files(", lib_var,
    "), 'DESCRIPTION'); d <- d[file.exists(d)]; ",
    "lt <- as.character(unlist(lapply(d, function(f) tryCatch(",
    "read.dcf(f, fields = 'LinkingTo')[, 'LinkingTo'], ",
    "error = function(e) NA_character_)))); ",
    "lt <- trimws(sub('[(].*$', '', unlist(strsplit(lt[!is.na(lt)], ',')))); ",
    "lt <- unique(lt[nzchar(lt) & lt != 'R']); ",
    "need <- lt[!vapply(lt, function(n) length(find.package(n, lib.loc = c(",
    lib_var, ", .Library), quiet = TRUE)) > 0L, NA)]; ",
    "if (length(need)) tryCatch(", installer, "(need, project = ", p,
    ", prompt = FALSE", if (length(repos)) ", repos = hvtir_repos",
    "), error = function(e) cat('\\nHVTIR_FILLERR=', gsub('[\\r\\n]+', ' ', ",
    "conditionMessage(e)), '\\n', sep = '')); ",
    "still <- need[!vapply(need, function(n) length(find.package(n, ",
    "lib.loc = c(", lib_var, ", .Library), quiet = TRUE)) > 0L, NA)]; ",
    "for (f in if (length(still)) d else character()) { ",
    "x <- tryCatch(read.dcf(f, fields = c('Package', 'LinkingTo'))[1L, ], ",
    "error = function(e) NULL); ",
    "if (is.null(x) || is.na(x[['LinkingTo']])) next; ",
    "hit <- intersect(trimws(sub('[(].*$', '', strsplit(x[['LinkingTo']], ",
    "',')[[1L]])), still); ",
    "if (length(hit)) out[x[['Package']]] <- paste0('needs ', hit[1L], ",
    "' to build, which could not be installed') }; "
  )
}

#' Unmet version requirements among a library's packages
#'
#' Reads `Depends`, `Imports` and `LinkingTo` of every package in `lib`, finds
#' each required package across `paths` and keeps the requirements the
#' installed version does not meet (`>=`, `>`, `==`). A required package that
#' is absent is unmet. R and the base packages are skipped. Versions compare as
#' versions, so `1.2-5` is `1.2.5`. Base R only: [floors_expr()] ships it to
#' the child.
#' @param lib A library path.
#' @param paths Libraries to look for the required packages in.
#' @param fields The `DESCRIPTION` fields to read.
#' @param only Packages whose requirements to read, or `NULL` for all.
#' @return A data frame of `by`, `dep`, `op`, `ver`, `has`; no rows when all
#'   are met.
#' @noRd
unmet_requirements <- function(lib, paths = unique(c(lib, .libPaths())),
                               fields = c("Depends", "Imports", "LinkingTo"),
                               only = NULL) {
  base_pkgs <- c(
    "R", "base", "compiler", "datasets", "graphics", "grDevices", "grid",
    "methods", "parallel", "splines", "stats", "stats4", "tcltk", "tools",
    "utils"
  )
  pkgs <- list.files(lib)
  if (!is.null(only)) pkgs <- intersect(pkgs, only)
  desc <- file.path(lib, pkgs, "DESCRIPTION")
  rows <- lapply(desc[file.exists(desc)], function(f) {
    x <- tryCatch(
      read.dcf(f, fields = c("Package", fields)),
      error = function(e) NULL
    )
    if (is.null(x)) return(NULL)
    v <- x[1L, -1L]
    spec <- unlist(strsplit(paste(v[!is.na(v)], collapse = ","), ","))
    spec <- trimws(gsub("\\s+", " ", spec))
    spec <- spec[nzchar(spec)]
    if (!length(spec)) return(NULL)
    has_ver <- grepl("(", spec, fixed = TRUE)
    data.frame(
      by = unname(x[1L, 1L]),
      dep = trimws(sub("[(].*$", "", spec)),
      op = ifelse(has_ver, sub("^[^(]*[(] ?([<>=!]+).*$", "\\1", spec), ""),
      ver = ifelse(has_ver,
                   sub("^[^(]*[(][^0-9]*([0-9][0-9.-]*).*$", "\\1", spec), ""),
      stringsAsFactors = FALSE
    )
  })
  req <- do.call(rbind, rows)
  none <- data.frame(by = character(), dep = character(), op = character(),
                     ver = character(), has = character(),
                     stringsAsFactors = FALSE)
  if (is.null(req)) return(none)
  known <- req$op %in% c("", ">=", ">", "==")
  req <- req[!req$dep %in% base_pkgs & known, ]
  if (!nrow(req)) return(none)
  req$has <- vapply(req$dep, function(n) {
    d <- find.package(n, lib.loc = paths, quiet = TRUE)[1L]
    if (is.na(d)) return(NA_character_)
    tryCatch(read.dcf(file.path(d, "DESCRIPTION"), fields = "Version")[1L, 1L],
             error = function(e) NA_character_)
  }, "")
  met <- vapply(seq_len(nrow(req)), function(i) {
    if (is.na(req$has[i])) return(FALSE)
    if (req$op[i] == "") return(TRUE)
    isTRUE(tryCatch(
      do.call(req$op[i], list(package_version(req$has[i]),
                              package_version(req$ver[i]))),
      error = function(e) TRUE
    ))
  }, NA)
  req <- req[!met, ]
  rownames(req) <- NULL
  req
}

#' The child's step that resolves unmet version requirements
#'
#' renv's snapshot validates the library and aborts on any package whose
#' installed version is below what another package requires; some of those
#' pre-exist in a study library. With `upgrade` the unmet packages are
#' installed through renv from the binary repositories, the library is checked
#' once more, and `HVTIR_RAISED=` names what was installed. With `upgrade`, a
#' package outside `essential` that is still unmet, because the install failed
#' or did not reach the floor, is named in `out`, the child's left-out list,
#' rather than stopping the run. Whatever else is unmet, or all of it when not
#' `upgrade`, is printed as `HVTIR_UNMET=` (entries separated by `;`, as an
#' entry holds a comma) and the child exits 5 before the snapshot. The lock
#' guard that follows sees the installs, so a locked package they moved is
#' reported there. Expects `lib`, `upgrade`, `essential` and `out` in the
#' child.
#' @param project The study root.
#' @param installer The function that installs, called as `installer(need,
#'   project =, prompt =)`; a test passes the name of its own.
#' @param repos The repositories to install from, or `NULL` for renv's; the
#'   child must have set `hvtir_repos` (see [repos_expr()]).
#' @return One string of R code.
#' @noRd
floors_expr <- function(project, installer = "renv::install", repos = NULL) {
  p <- deparse1(project)
  paste0(
    "unmet_requirements <- ",
    paste(deparse(unmet_requirements), collapse = "\n"), "\n",
    "unmet <- unmet_requirements(lib); ",
    "if (nrow(unmet) && upgrade) { ",
    "raised <- tryCatch({ ",
    installer, "(unique(unmet$dep), project = ", p, ", prompt = FALSE",
    if (length(repos)) ", repos = hvtir_repos", "); TRUE }, ",
    "error = function(e) { cat('\\nHVTIR_RAISEERR=', gsub('[\\r\\n]+', ' ', ",
    "conditionMessage(e)), '\\n', sep = ''); FALSE }); ",
    "if (raised) cat('\\nHVTIR_RAISED=', paste(unique(unmet$dep), ",
    "collapse = ','), '\\n', sep = ''); ",
    "unmet <- unmet_requirements(lib); ",
    "opt <- !unmet$by %in% essential; ",
    "for (i in which(opt)) if (!unmet$by[i] %in% names(out)) ",
    "out[unmet$by[i]] <- paste0('needs ', unmet$dep[i], ",
    "ifelse(nzchar(unmet$op[i]), paste0(' (', unmet$op[i], ' ', ",
    "unmet$ver[i], ')'), ''), ', has ', ifelse(is.na(unmet$has[i]), ",
    "'none', unmet$has[i])); ",
    "unmet <- unmet[!opt, , drop = FALSE] }; ",
    "if (nrow(unmet)) { cat('\\nHVTIR_UNMET=', paste0(unmet$by, ' needs ', ",
    "unmet$dep, ifelse(nzchar(unmet$op), paste0(' (', unmet$op, ' ', ",
    "unmet$ver, ')'), ''), ', has ', ifelse(is.na(unmet$has), 'none', ",
    "unmet$has), collapse = ';'), '\\n', sep = ''); ",
    "quit(status = 5L, save = 'no') }; "
  )
}

#' Widen a left-out list to every package that depends on one in it
#'
#' A package left out of the snapshot cannot be recorded, so nothing that
#' depends on it can be either: renv's snapshot validation would fail on the
#' dependent. Reads `Depends`, `Imports` and `LinkingTo` of every package in
#' `lib` and adds, until nothing changes, each package that needs one already
#' left out. Base R only: [finish_expr()] ships it to the child.
#' @param lib A library path.
#' @param out Reasons, named by the package left out.
#' @return `out`, with a reason for each dependent added.
#' @noRd
left_out_closure <- function(lib, out) {
  desc <- file.path(lib, list.files(lib), "DESCRIPTION")
  deps <- lapply(desc[file.exists(desc)], function(f) {
    x <- tryCatch(
      read.dcf(f, fields = c("Package", "Depends", "Imports", "LinkingTo")),
      error = function(e) NULL
    )
    if (is.null(x)) return(NULL)
    spec <- unlist(strsplit(paste(x[1L, 2:4][!is.na(x[1L, 2:4])],
                                  collapse = ","), ","))
    spec <- trimws(sub("[(].*$", "", spec))
    list(pkg = unname(x[1L, 1L]), deps = spec[nzchar(spec)])
  })
  deps <- Filter(Negate(is.null), deps)
  repeat {
    added <- FALSE
    for (d in deps) {
      if (d$pkg %in% names(out)) next
      hit <- intersect(d$deps, names(out))
      if (length(hit)) {
        out[d$pkg] <- paste0("needs ", hit[1L], ", which is left out")
        added <- TRUE
      }
    }
    if (!added) break
  }
  out
}

#' Child run 2: fill LinkingTo gaps, meet version floors, guard the lock,
#' snapshot
#'
#' The fill and the floors step go first because they install through renv,
#' which can move a locked package; the guard then sees that too. What they
#' could not satisfy, plus `keep_out`, is widened by [left_out_closure()] and
#' kept out of the snapshot with `exclude`, so the lock records none of it and
#' renv's validation does not trip on it. The child names it in
#' `HVTIR_LEFTOUT=` (`pkg=reason`, separated by `;`). A package in `essential`
#' among it is printed as `HVTIR_BLOCKED=` instead, and the child exits 5.
#' @param root The study root.
#' @param before Locked versions after restore, named by package.
#' @param sha Locked `RemoteSha`s, named by package, `""` for none.
#' @param libpkgs The library's package directories after the restore, or
#'   `NULL` when unknown (nothing is then removed on a guard trip).
#' @param repos The repositories to install from, or `NULL` to leave renv's.
#' @param record Whether to write `repos` into the lockfile after the
#'   snapshot. renv's snapshot keeps the repositories an existing lockfile
#'   already records, so the rewrite has to follow it.
#' @param upgrade Whether the guard reports moved packages instead of rolling
#'   them back.
#' @param essential Packages whose loss stops the run.
#' @param keep_out Reasons, named by package, for packages to leave out of the
#'   snapshot from the start.
#' @return One string of R code.
#' @noRd
finish_expr <- function(root, before, sha = NULL, libpkgs = NULL,
                        repos = NULL, record = FALSE, upgrade = TRUE,
                        essential = character(), keep_out = character()) {
  root <- normalizePath(root, winslash = "/")
  p <- deparse1(root)
  if (is.null(sha)) {
    sha <- stats::setNames(rep("", length(before)), names(before))
  }
  paste0(
    pak_off(),
    "renv::load(", p, "); ",
    repos_expr(repos),
    "lib <- renv::paths$library(project = ", p, "); ",
    "before <- ", deparse1(before, width.cutoff = 500L), "; ",
    "sha <- ", deparse1(sha, width.cutoff = 500L), "; ",
    "libpkgs <- ", deparse1(libpkgs, width.cutoff = 500L), "; ",
    "upgrade <- ", if (isFALSE(upgrade)) "FALSE" else "TRUE", "; ",
    "essential <- ", deparse1(as.character(essential), width.cutoff = 500L),
    "; ",
    "out <- ", deparse1(keep_out, width.cutoff = 500L), "; ",
    linking_expr("lib", root, repos = repos),
    floors_expr(root, repos = repos),
    "left_out_closure <- ",
    paste(deparse(left_out_closure), collapse = "\n"), "\n",
    "out <- left_out_closure(lib, out); ",
    "blocked <- intersect(names(out), essential); ",
    "if (length(blocked)) { cat('\\nHVTIR_BLOCKED=', paste0(blocked, ' ', ",
    "out[blocked], collapse = ';'), '\\n', sep = ''); ",
    "quit(status = 5L, save = 'no') }; ",
    "if (length(out)) cat('\\nHVTIR_LEFTOUT=', paste0(names(out), '=', ",
    "gsub('[;\\r\\n]+', ' ', out), collapse = ';'), '\\n', sep = ''); ",
    guard_expr(p),
    "renv::snapshot(project = ", p, ", prompt = FALSE, ",
    "exclude = if (length(out)) names(out)); ",
    if (record && length(repos)) {
      paste0(
        "lf <- renv::lockfile_read(file.path(", p, ", 'renv.lock')); ",
        "lf$R$Repositories <- as.list(hvtir_repos); ",
        "renv::lockfile_write(lf, file.path(", p, ", 'renv.lock')); "
      )
    },
    "cat('\\nHVTIR_LIB=', lib, '\\n', sep = '')"
  )
}

#' The ragg and textshaping releases that build against an old harfbuzz
#'
#' textshaping 1.1.0 uses `HB_OT_MATH_GLYPH_PART_FLAG_EXTENDER`, the name
#' harfbuzz gave that flag in May 2019 (2.5.0), so it does not compile on RHEL 8
#' (harfbuzz 1.7.5), where Package Manager serves it only as source
#' (r-lib/textshaping#85). Current ragg needs a newer textshaping, so the two
#' are pinned together.
#' @noRd
textshaping_pins <- c("ragg@1.3.3", "textshaping@0.4.1")
harfbuzz_math <- "2.5.0"

#' The system harfbuzz version, from pkg-config, on Linux
#' @return A `package_version`, or `NULL` off Linux, without pkg-config, or
#'   when pkg-config does not know harfbuzz.
#' @noRd
harfbuzz_version <- function() {
  if (sys_name() != "Linux") return(NULL)
  pc <- Sys.which("pkg-config")
  if (!nzchar(pc)) return(NULL)
  out <- suppressWarnings(tryCatch(
    system2(pc, c("--modversion", "harfbuzz"), stdout = TRUE, stderr = FALSE),
    error = function(e) NULL
  ))
  if (length(out) == 0L || !is.null(attr(out, "status"))) return(NULL)
  tryCatch(package_version(trimws(out[[1L]])), error = function(e) NULL)
}

#' Remove pak's staging folder from a library, if a failed install left one
#'
#' Only a real `_cache` directory without a `DESCRIPTION`, or a dead link, as
#' [library_debris()] defines them; a live link or a package of that name
#' stays.
#' @param lib A library path.
#' @noRd
clear_pak_staging <- function(lib) {
  staging <- intersect(library_debris(lib), "_cache")
  unlink(file.path(lib, staging), recursive = TRUE)
}

#' Install the pinned ragg and textshaping when the system harfbuzz is too old
#'
#' Runs before the family install, which then leaves them alone (pak's
#' `upgrade = FALSE`). Pins only when the study has neither package, in the
#' library or in the lockfile; otherwise it says how to pin by hand and changes
#' nothing. Does nothing when harfbuzz is new enough or unknown. A failed
#' install is reported and left for the installs that follow to report.
#' @param lib The study's library.
#' @param repos As for [pak_install_lib()].
#' @param locked Packages the lockfile records or healing left out.
#' @param command The command to run again after pinning by hand.
#' @return `TRUE` when the pins were installed, invisibly.
#' @noRd
pin_textshaping <- function(lib, repos = NULL, locked = character(),
                            command = "setup()") {
  hb <- harfbuzz_version()
  if (is.null(hb) || hb >= harfbuzz_math) return(invisible(FALSE))
  pair <- c("ragg", "textshaping")
  # Already pinned, by an earlier setup(): nothing to say.
  pinned <- vapply(pair, desc_field, character(1L), lib = lib,
                   field = "Version")
  if (identical(unname(pinned), sub("^.*@", "", textshaping_pins))) {
    return(invisible(FALSE))
  }
  # Pin only a study that has neither, installed or locked. Anything else is
  # the study's own choice, which setup() must not move or pull around as a
  # dependency of the other; it is told how to pin by hand instead.
  if (any(dir.exists(file.path(lib, pair))) || any(pair %in% locked)) {
    cli::cli_alert_info(paste(
      "The system harfbuzz is {hb}, too old for textshaping 1.1.0. This",
      "study already has or locks ragg or textshaping, so they are left as",
      "they are. If textshaping fails to build, run",
      "{.code renv::install(c(\"ragg@1.3.3\", \"textshaping@0.4.1\"),",
      "library = {deparse1(lib)})} and then {.code {command}} again."
    ))
    return(invisible(FALSE))
  }
  cli::cli_alert_info(paste(
    "The system harfbuzz is {hb}, too old for textshaping 1.1.0, so",
    "{.pkg ragg} 1.3.3 and {.pkg textshaping} 0.4.1 are installed instead."
  ))
  ok <- tryCatch(
    {
      pak_install_lib(textshaping_pins, lib, repos)
      TRUE
    },
    error = function(e) {
      # pak's staging folder, left by a failed install, trips the snapshot.
      clear_pak_staging(lib)
      cli::cli_alert_warning(
        "Installing them failed: {conditionMessage(e)}"
      )
      FALSE
    }
  )
  invisible(ok)
}

#' Raise packages the family suggests at a floor the study's copy is below
#'
#' A member's `Suggests` floor names the version its templates need, but
#' renv's snapshot validates only `Depends`, `Imports` and `LinkingTo`, and the
#' floors step reads the same, so a study that locked an older copy keeps it
#' and the job stops at render. Reads the `Suggests` of each member installed
#' in `lib` and finds the suggested packages installed below a `>=` or `>`
#' floor; an absent one is left absent. Under `upgrade` each is installed with
#' pak on its own, so one failure leaves the rest to be raised, from the
#' `Remotes` entry of the member with the strictest floor (or any member's),
#' and the lock guard reports the move. A failed install clears pak's staging
#' folder, which would otherwise stop the snapshot, and anything still below
#' its floor afterwards is reported. Without `upgrade` nothing is installed and
#' the call that would is shown.
#' @param lib The study's library.
#' @param family The family's package names.
#' @param repos As for [pak_install_lib()].
#' @param upgrade As in [setup()].
#' @return The specs installed, or that would have been, invisibly.
#' @noRd
raise_suggested_floors <- function(lib, family, repos = NULL, upgrade = TRUE) {
  low <- suggested_below(lib, family)
  if (!nrow(low)) return(invisible(character()))
  specs <- vapply(split(low, low$dep), function(x) {
    # The strictest floor decides, and its member's Remotes entry with it;
    # failing that any member's entry, as all name the same package.
    x <- x[order(-xtfrm(package_version(x$ver))), , drop = FALSE]
    spec <- vapply(x$by, remote_spec, character(1L), lib = lib,
                   dep = x$dep[1L])
    hit <- spec[!is.na(spec)]
    if (length(hit)) hit[1L] else x$dep[1L]
  }, character(1L))
  specs <- unname(specs)
  if (!isTRUE(upgrade)) {
    cli::cli_alert_warning(c(
      "Below the version the family suggests: {describe_low(low)}. ",
      "{.code upgrade = FALSE} keeps them; a job that needs one stops at ",
      "render. To raise them, run {.code renv::install({deparse1(specs)})} ",
      "in the study and then {.code renv::snapshot()}."
    ))
    return(invisible(specs))
  }
  cli::cli_alert_info(
    "Raising {describe_low(low)} to meet the family's floor."
  )
  # One at a time, so a package that fails leaves the others to be raised.
  for (spec in specs) {
    tryCatch(
      pak_install_lib(spec, lib, repos),
      error = function(e) {
        # pak's staging folder, left by a failed install, trips the snapshot.
        clear_pak_staging(lib)
        cli::cli_alert_warning(
          "Raising {.code {spec}} failed: {conditionMessage(e)}"
        )
      }
    )
  }
  still <- suggested_below(lib, family)
  if (nrow(still)) {
    cli::cli_alert_warning(c(
      "Still below the version the family suggests: {describe_low(still)}. ",
      "A job that needs one stops at render."
    ))
  }
  invisible(specs)
}

#' Suggested packages a study has below a member's `>=` or `>` floor
#' @param lib The study's library.
#' @param family The family's package names.
#' @return The rows of [unmet_requirements()] for them.
#' @noRd
suggested_below <- function(lib, family) {
  low <- unmet_requirements(lib, paths = lib, fields = "Suggests",
                            only = family)
  low[!is.na(low$has) & low$op %in% c(">=", ">"), , drop = FALSE]
}

#' A member's `Remotes` entry for a package, or `NA`
#' @param by The member.
#' @param lib The study's library.
#' @param dep The package.
#' @return One spec, or `NA`.
#' @noRd
remote_spec <- function(by, lib, dep) {
  remotes <- desc_field(lib, by, "Remotes")
  if (is.na(remotes)) return(NA_character_)
  r <- trimws(strsplit(remotes, ",", fixed = TRUE)[[1L]])
  named <- startsWith(r, paste0(dep, "="))
  repo <- basename(sub("@.*$", "", sub("^[^=]*=", "", r)))
  hit <- r[named | (!grepl("=", r, fixed = TRUE) & repo == dep)]
  if (length(hit)) hit[1L] else NA_character_
}

#' Rows of [suggested_below()] as one phrase
#' @param low Those rows.
#' @return One string.
#' @noRd
describe_low <- function(low) {
  paste0(low$dep, " ", low$has, " (", low$by, " suggests ", low$op, " ",
         low$ver, ")", collapse = ", ")
}

#' Install specs with pak into a given library
#' @param specs Install specs.
#' @param lib The library, a study's project library.
#' @param repos The study's repositories, a named character vector, or `NULL`
#'   for this session's.
#' @noRd
pak_install_lib <- function(specs, lib, repos = NULL) {
  if (!requireNamespace("pak", quietly = TRUE)) {
    cli::cli_abort(c(
      "The {.pkg pak} package is required to install hvtiR members.",
      i = 'Install it with {.code install.packages("pak")}, then try again.'
    ))
  }
  if (length(repos)) {
    old <- options(repos = repos)
    on.exit(options(old), add = TRUE)
  }
  invisible(pak::pkg_install(
    specs, lib = lib, upgrade = FALSE, ask = FALSE, dependencies = NA
  ))
}

#' Moved packages as cli bullets, the family apart from its dependencies
#' @param moves Entries like `pkg:old->new` with an optional RemoteSha note.
#' @param mark The bullet name for an entry.
#' @param raised Packages the floors step installed to meet a version
#'   requirement. A move of one of these that is not a family package goes in
#'   its own group. The step knows what it asked renv for, not why a package
#'   moved, so a package renv pulled in as a dependency of those installs is
#'   not attributed and stays under the dependencies the family needs.
#' @return A named character vector, escaped for cli; empty groups omitted.
#' @noRd
grouped_moves <- function(moves, mark = "*", raised = character()) {
  pkg <- sub(":.*$", "", moves)
  line <- sub(":", " ", gsub("->", " -> ", moves, fixed = TRUE), fixed = TRUE)
  line <- escape_braces(line)
  fam <- pkg %in% c("hvtiR", members()$package)
  out <- character(0)
  other <- !fam & pkg %in% raised
  for (g in list(list("Family packages", fam),
                 list("Dependencies the family needs", !fam & !other),
                 list("Other unmet requirements resolved", other))) {
    if (any(g[[2L]])) {
      out <- c(out, stats::setNames(g[[1L]], "i"),
               stats::setNames(line[g[[2L]]], rep(mark, sum(g[[2L]]))))
    }
  }
  out
}

#' Report the locked packages an `upgrade = TRUE` run moved
#' @param output The child's output.
#' @noRd
report_moves <- function(output) {
  moved <- child_value(output, "HVTIR_MOVED")
  if (!length(moved)) {
    return(invisible(NULL))
  }
  moves <- strsplit(moved[1L], ",", fixed = TRUE)[[1L]]
  cli::cli_alert_info("Moved {length(moves)} locked package{?s}:")
  raised <- child_value(output, "HVTIR_RAISED")
  raised <- if (length(raised)) {
    strsplit(raised[1L], ",", fixed = TRUE)[[1L]]
  } else {
    character()
  }
  cli::cli_bullets(grouped_moves(moves, raised = raised))
  invisible(NULL)
}

#' Abort for a child run that did not finish
#' @param result A [run_in_study()] result.
#' @param raw The child's raw output.
#' @param root The study's root, named in the recovery hint.
#' @param upgrade Whether the run was allowed to install what was unmet.
#' @noRd
abort_stage <- function(result, raw, root, upgrade = TRUE) {
  lines <- strsplit(result$output, "\n")[[1L]]
  moved <- grep("^HVTIR_CHANGED=", lines, value = TRUE)
  if (length(moved)) {
    moves <- strsplit(sub("^HVTIR_CHANGED=", "", moved[1L]), ",",
                      fixed = TRUE)[[1L]]
    moves <- grouped_moves(moves, "x")
    failed <- child_value(result$output, "HVTIR_RESTOREFAIL")
    outcome <- if (length(failed)) {
      err <- child_value(result$output, "HVTIR_RESTOREERR")[1L]
      err <- escape_braces(err)
      c(
        i = paste(
          "{.file renv.lock} was left unchanged and the packages this run",
          "added were removed, but these locked packages could not be",
          "restored: {failed[1L]}."
        ),
        if (!is.na(err)) c(x = err),
        i = paste(
          "Restoring a package the lockfile pins on GitHub needs a personal",
          "token:"
        ),
        github_credentials_hint(),
        i = "Then run {.fn setup} again."
      )
    } else {
      c(i = paste(
        "{.file renv.lock} was left unchanged, the packages this run added",
        "were removed, and the locked versions were restored."
      ))
    }
    cli::cli_abort(c(
      "Installing the declared packages would have moved locked versions.",
      moves,
      i = paste(
        "A newly declared package needs newer versions of packages the",
        "lockfile pins."
      ),
      outcome,
      i = paste(
        "To move them, rerun with {.code upgrade = TRUE} (the default);",
        "{.code upgrade = FALSE} keeps a study in revision on its locked",
        "versions."
      )
    ))
  }
  blocked <- child_value(result$output, "HVTIR_BLOCKED")
  if (length(blocked)) {
    reqs <- escape_braces(strsplit(blocked[1L], ";", fixed = TRUE)[[1L]])
    cli::cli_abort(c(
      "hvtiR packages in the study's library lack what they need:",
      stats::setNames(reqs, rep("x", length(reqs))),
      i = "{.file renv.lock} is unchanged.",
      i = paste(
        "The other packages can be left out, but these cannot. Install what",
        "they need by hand, then run {.fn setup} again; details in the full",
        "output."
      ),
      i = "Full output: {.file {save_setup_log(raw, root)}}"
    ))
  }
  unmet <- child_value(result$output, "HVTIR_UNMET")
  if (length(unmet)) {
    reqs <- strsplit(unmet[1L], ";", fixed = TRUE)[[1L]]
    reqs <- escape_braces(reqs)
    # Why the install of the unmet packages failed, which the child prints and
    # nothing else reports.
    raise_err <- escape_braces(child_value(result$output, "HVTIR_RAISEERR"))
    cli::cli_abort(c(
      "Packages in the study's library do not meet their version requirements:",
      stats::setNames(reqs, rep("x", length(reqs))),
      i = "{.file renv.lock} is unchanged.",
      if (upgrade) {
        c(
          i = paste(
            "{.fn setup} tried to install the required versions and some are",
            "still unmet. Install them by hand, then run {.fn setup} again."
          ),
          if (length(raise_err)) {
            c(x = paste("The install stopped:", raise_err[1L]))
          },
          i = "Full output: {.file {save_setup_log(raw, root)}}"
        )
      } else {
        c(i = paste(
          "{.code upgrade = TRUE} (the default) resolves them by installing",
          "the required versions; {.code upgrade = FALSE} leaves the study's",
          "library as it is."
        ))
      }
    ))
  }
  bad <- child_value(result$output, "HVTIR_UNREADABLE")
  if (length(bad)) {
    pkgs <- strsplit(bad[1L], ",", fixed = TRUE)[[1L]]
    cli::cli_abort(c(
      "These packages in the study's library cannot be read by you:",
      stats::setNames(pkgs, rep("x", length(pkgs))),
      i = paste(
        "Their owner (or an administrator) must fix the permissions, for",
        "example {.code chmod -R g+rX <library>/<pkg>}, or remove them.",
        "{.fn setup} will not delete another user's files."
      )
    ))
  }
  if (result$status != 0L) {
    # A failed compile explains the failure on its own; an authentication
    # message elsewhere in the output is then noise, not the cause.
    compiled <- compile_failures(result$output)
    specs <- record_specs(compiled, root)
    cmd <- record_command(specs[!is.na(specs)], root)
    unsafe <- names(specs)[is.na(specs)]
    # renv prints its authentication note even when a retry then succeeds, so
    # a complete failed list with no GitHub-locked package rules it out.
    failed <- restore_failures(result$output)
    github <- if (is.null(failed)) {
      character()
    } else {
      failed$pkgs[grepl("/", record_specs(failed$pkgs, root), fixed = TRUE)]
    }
    auth <- !length(compiled) &&
      grepl("authentication credentials", result$output, fixed = TRUE) &&
      (is.null(failed) || !failed$complete || length(github) > 0L)
    cli::cli_abort(c(
      "Installing the study's packages failed.",
      if (length(compiled)) {
        c(
          x = "These packages failed to compile: {.pkg {compiled}}.",
          i = "A locked version may not build under this R.",
          if (!upgrade) {
            c(i = paste(
              "{.code upgrade = FALSE} keeps this revision's locked versions:",
              "restore it under the R its {.file renv.lock} was made with, or",
              "decide deliberately to move the pin."
            ))
          } else {
            c(
              if (!is.na(cmd)) {
                c(i = "Record newer versions with {.code {cmd}}.")
              },
              if (length(unsafe)) {
                c(i = paste(
                  "Record a newer version from the source {.file renv.lock}",
                  "names for {.pkg {unsafe}}."
                ))
              },
              i = "Then run {.fn setup} again."
            )
          }
        )
      },
      if (auth) {
        c(
          if (length(github)) {
            "A GitHub token is needed to restore {.pkg {github}}."
          } else {
            "A GitHub token is needed."
          },
          github_credentials_hint()
        )
      },
      output_bullets(result$output),
      i = "Full output: {.file {save_setup_log(raw, root)}}"
    ))
  }
  invisible(NULL)
}

#' Packages whose build stopped at the compiler in a child's output
#'
#' Only valid package names are taken: the output is untrusted text.
#' @noRd
compile_failures <- function(output) {
  pattern <- paste0(
    "compilation failed for package [\u2018']",
    "([A-Za-z][A-Za-z0-9.]*[A-Za-z0-9])[\u2019']"
  )
  hits <- regmatches(output, gregexpr(pattern, output))[[1L]]
  unique(sub(pattern, "\\1", hits))
}

#' The packages renv's restore reports it failed to install
#'
#' R cuts a long error message short, so a list that ends on a comma is
#' marked incomplete. Only a line that names a package counts: renv can
#' print a traceback after its error, and the traceback quotes the format
#' string `"failed to install %s"`, which names none.
#' @param output A child's output.
#' @return `list(pkgs, complete)` from the last such line, or `NULL`.
#' @noRd
restore_failures <- function(output) {
  lines <- grep("failed to install ", strsplit(output, "\n")[[1L]],
                fixed = TRUE, value = TRUE)
  pattern <- "[\"\u201c]([A-Za-z][A-Za-z0-9.]*[A-Za-z0-9])[\"\u201d]"
  lines <- lines[grepl(pattern, lines)]
  if (!length(lines)) {
    return(NULL)
  }
  line <- trimws(lines[length(lines)])
  hits <- regmatches(line, gregexpr(pattern, line))[[1L]]
  list(pkgs = sub(pattern, "\\1", hits), complete = !endsWith(line, ","))
}

#' One field of a package's record in a lockfile's text
#'
#' Read with patterns, as [lockfile_r_version()] is.
#' @param text The lockfile's text.
#' @param pkg A valid package name.
#' @param name The field.
#' @return The value, or `NA_character_` when the record or field is absent.
#' @noRd
lock_field <- function(text, pkg, name) {
  key <- gsub(".", "\\.", pkg, fixed = TRUE)
  block <- regmatches(
    text, regexpr(paste0('"', key, '"\\s*:\\s*\\{[^}]*\\}'), text)
  )
  hit <- regmatches(
    block, regexec(paste0('"', name, '"\\s*:\\s*"([^"]*)"'), block)
  )
  if (length(hit) && length(hit[[1L]]) == 2L) hit[[1L]][2L] else NA_character_
}

#' A field of an installed package's `DESCRIPTION` in one library
#' @param lib A library path.
#' @param pkg A package name.
#' @param field The field.
#' @return The value, or `NA` when the package or the field is absent.
#' @noRd
desc_field <- function(lib, pkg, field) {
  path <- file.path(lib, pkg, "DESCRIPTION")
  if (!file.exists(path)) return(NA_character_)
  tryCatch(
    unname(read.dcf(path, fields = field)[1L, 1L]),
    error = function(e) NA_character_
  )
}

#' The `renv::record()` spec that keeps each locked package's source
#'
#' Read with patterns, as [lockfile_r_version()] is. A repository record keeps
#' the bare name; a GitHub record keeps `user/repo`, so a family member is never
#' moved to CRAN. Any other source, or no record, has no safe spec.
#' @param pkgs Valid package names.
#' @param root The study root.
#' @return A character vector named by `pkgs`, `NA` where there is no spec.
#' @noRd
record_specs <- function(pkgs, root) {
  path <- file.path(root, "renv.lock")
  text <- if (file.exists(path)) {
    paste(readLines(path, warn = FALSE), collapse = "\n")
  } else {
    ""
  }
  spec <- function(pkg) {
    source <- lock_field(text, pkg, "Source")
    user <- lock_field(text, pkg, "RemoteUsername")
    repo <- lock_field(text, pkg, "RemoteRepo")
    if (identical(source, "Repository")) {
      pkg
    } else if (identical(source, "GitHub") && !is.na(user) && !is.na(repo)) {
      paste0(user, "/", repo)
    } else {
      NA_character_
    }
  }
  vapply(stats::setNames(pkgs, pkgs), spec, character(1L))
}

#' One `renv::record()` call for every spec
#' @param specs Specs from [record_specs()], none `NA`.
#' @param root The study root.
#' @return One string of R code, or `NA_character_` when `specs` is empty.
#' @noRd
record_command <- function(specs, root) {
  if (!length(specs)) {
    return(NA_character_)
  }
  paste0(
    "renv::record(", deparse1(unname(specs)), ", project = ", deparse1(root),
    ")"
  )
}

#' The single value of a `KEY=` line in a child's output
#' @noRd
child_value <- function(output, key) {
  lines <- grep(paste0("^", key, "="), strsplit(output, "\n")[[1L]],
                value = TRUE)
  sub(paste0("^", key, "="), "", lines)
}

#' The study root, found without installing or loading anything
#'
#' Used by the guard in [setup()], which must run before anything can install.
#' Base R only: loading `hvtiRutilities` here would leave its namespace loaded
#' and block the upgrade that follows. The active renv project when there is
#' one, else the nearest directory at or above the working directory that holds
#' `_study.yml`, else the working directory.
#' @return A path.
#' @noRd
cheap_study_root <- function() {
  project <- Sys.getenv("RENV_PROJECT", "")
  if (nzchar(project)) return(project)
  study <- enclosing_study()
  if (is.null(study)) getwd() else study
}

#' The nearest directory at or above the working directory with a `_study.yml`
#' @return A path, or `NULL` when there is none.
#' @noRd
enclosing_study <- function() {
  dir <- normalizePath(getwd(), winslash = "/")
  repeat {
    if (file.exists(file.path(dir, "_study.yml"))) return(dir)
    parent <- dirname(dir)
    if (identical(parent, dir)) return(NULL)
    dir <- parent
  }
}

#' A study's folders, numbered and bare
#'
#' A copy of the internal `hvtiRutilities:::.study_folders()`; a test fails
#' when the two differ.
#' @noRd
# Package constant, spelled like MIN_R_VERSION.
# nolint next: object_name_linter.
STUDY_FOLDERS <- c(
  datasets = "00_datasets", descriptive = "10_descriptive",
  distributions = "20_distributions", analyses = "30_analyses",
  graphs = "40_graphs", documents = "50_documents",
  estimates = "90_estimates"
)

#' The RStudio project open in this session
#' @return A path, or `NULL` outside RStudio or with no project open.
#' @noRd
active_project <- function() {
  if (!rstudio_available()) return(NULL)
  tryCatch(rstudioapi::getActiveProject(), error = function(e) NULL)
}

#' The working directory, when it is a project root `setup()` may adopt
#'
#' Only `dir` itself is looked at: a project above it is not this
#' session's project.
#' @param dir The folder to test.
#' @return `dir`, normalized, or `NULL`.
#' @noRd
project_candidate <- function(dir = getwd()) {
  dir <- normalizePath(dir, winslash = "/", mustWork = TRUE)
  rproj <- list.files(dir, pattern = "[.]Rproj$", all.files = TRUE)
  if (length(rproj)) return(dir)
  active <- active_project()
  if (!is.null(active) &&
        identical(normalizePath(active, winslash = "/", mustWork = FALSE),
                  dir)) {
    return(dir)
  }
  NULL
}

#' Stop when a candidate folder cannot be a study root
#' @param candidate The folder `project_candidate()` returned.
#' @return `candidate`, invisibly.
#' @noRd
refuse_candidate <- function(candidate) {
  name <- basename(candidate)
  folders <- c(names(STUDY_FOLDERS), STUDY_FOLDERS)
  if (tolower(name) %in% tolower(folders)) {
    cli::cli_abort(c(
      "{.path {candidate}} is a study's {.file {name}} folder, not a study.",
      i = paste(
        "Open {.path {dirname(candidate)}} as the project instead, then",
        "run {.fn setup} again."
      )
    ), class = "hvtiR_adopt_refused", call = NULL)
  }
  desc <- file.path(candidate, "DESCRIPTION")
  if (file.exists(desc)) {
    type <- tryCatch(
      unname(read.dcf(desc, fields = "Type")[1L, 1L]),
      error = function(e) NA_character_
    )
    if (!identical(type, "Project")) {
      cli::cli_abort(c(
        "{.path {candidate}} holds a package {.file DESCRIPTION}, not a study.",
        i = "Pass {.arg root} to name the study folder."
      ), class = "hvtiR_adopt_refused", call = NULL)
    }
  }
  invisible(candidate)
}

#' `interactive()`, as a seam the tests replace
#' @noRd
is_interactive <- function() interactive()

#' Ask whether to adopt the project folder, defaulting to Yes
#'
#' Yes is the default because adopting is what `setup()` was called to do;
#' the question shows the folder, title and ID to check before pressing Enter.
#' @param question The prompt.
#' @return `TRUE`, `FALSE` or `NA` (cancelled).
#' @noRd
ask_adopt_project <- function(question) {
  utils::askYesNo(question, default = TRUE)
}

#' Confirm adopting the project folder as the study
#'
#' `adopt = TRUE` is the caller's confirmation; otherwise an interactive
#' session is asked and a non-interactive one stops, quoting the call.
#' @param candidate The folder `project_candidate()` returned.
#' @param study,study_tracker_id,adopt,workspace_prefs,upgrade As passed to
#'   [setup()].
#' @param dots `list(...)` from [setup()].
#' @return `candidate`.
#' @noRd
adopt_project <- function(candidate, study, study_tracker_id, adopt,
                          workspace_prefs, upgrade, dots) {
  refuse_candidate(candidate)
  if (isTRUE(adopt)) {
    cli::cli_alert_info(paste(
      "No {.file _study.yml} here; adopting the project folder",
      "{.path {candidate}}."
    ))
    return(candidate)
  }
  if (!is_interactive()) {
    cmd <- setup_command(
      candidate, study, study_tracker_id, TRUE, workspace_prefs, upgrade, dots
    )
    cli::cli_abort(c(
      paste(
        "{.path {candidate}} has no {.file _study.yml}, and {.fn setup}",
        "adopts a folder only when asked."
      ),
      i = "To adopt it, run: {.code {cmd}}"
    ), class = "hvtiR_adopt_unconfirmed", command = cmd, call = NULL)
  }
  ident <- if (is.null(study_tracker_id)) {
    paste0("exploration of ST ", dots[["derived_from"]])
  } else {
    paste0("Study Tracker ", study_tracker_id)
  }
  question <- paste0(
    candidate, " has no _study.yml. Adopt it as study \"", study,
    "\" (", ident, ")?",
    if (!isFALSE(dots[["cleanup"]])) {
      paste(
        " Adopting deletes the tp.* files, binder.summaries.doc,",
        "config.fixtemplates and exact template copies it holds;",
        "pass cleanup = FALSE to keep them."
      )
    }
  )
  if (!isTRUE(ask_adopt_project(question))) {
    cli::cli_abort(
      "Not adopted. Nothing was changed.",
      class = "hvtiR_adopt_declined", call = NULL
    )
  }
  candidate
}

#' Stop because `setup()` has no study to write to
#' @noRd
abort_no_study <- function() {
  cli::cli_abort(c(
    "No study encloses {.path {getwd()}}, so {.fn setup} has no target.",
    i = paste(
      "Open the study's folder as an RStudio project (File > New Project >",
      "Existing Directory) and run {.fn setup} there."
    ),
    i = "Or pass {.arg root}, the directory to set the study up in."
  ), call = NULL)
}

#' Call `study_root`, stopping outside a study rather than guessing a target
#' @param study_root The function.
#' @noRd
study_root_or_abort <- function(study_root) {
  tryCatch(study_root(), error = function(e) {
    # hvtiRutilities' exact wording; any other error is real.
    if (!grepl("no _study.yml found", conditionMessage(e), fixed = TRUE)) {
      stop(e)
    }
    abort_no_study()
  })
}

#' The `setup()` call to quote back in a stop
#'
#' Every formal is named once `dots` carries anything: one left off would
#' take an unnamed argument by position, or a short name by partial matching.
#' `workspace_prefs` is named always, since its default was once `TRUE`.
#' @param root,study,study_tracker_id,adopt,workspace_prefs,upgrade As for
#'   [setup()].
#' @param dots `list(...)` from [setup()].
#' @return The call, deparsed.
#' @noRd
setup_command <- function(root, study, study_tracker_id, adopt = FALSE,
                          workspace_prefs = FALSE, upgrade = TRUE,
                          dots = list()) {
  all_formals <- length(dots) > 0L
  deparse1(as.call(c(
    list(quote(hvtiR::setup)),
    Filter(Negate(is.null),
           list(root = root, study = study,
                study_tracker_id = study_tracker_id)),
    if (all_formals || isTRUE(adopt)) list(adopt = adopt),
    # Always quoted: the command may run under an hvtiR whose default was
    # TRUE, which would rewrite RStudio's preferences against the choice.
    list(workspace_prefs = workspace_prefs),
    if (all_formals || isFALSE(upgrade)) list(upgrade = upgrade),
    dots
  )))
}

#' Ask here the question the fresh R cannot
#'
#' The fresh R is not interactive, so `study_setup()` there would stop rather
#' than ask whether to adopt a study that already has a `_study.yml`.
#' @param target The study root.
#' @param adopt As passed to [setup()].
#' @param cleanup `cleanup` from the call's `...`, or `NULL`.
#' @return `adopt`, or `TRUE` once confirmed.
#' @noRd
adopt_before_rerun <- function(target, adopt, cleanup = NULL) {
  if (isTRUE(adopt) || !is_interactive() ||
        !file.exists(file.path(target, "_study.yml"))) {
    return(adopt)
  }
  question <- paste0(
    target, " already has a _study.yml. ",
    "Adopt it, adding what is missing?",
    if (!isFALSE(cleanup)) {
      paste(
        " Adopting deletes the tp.* files, binder.summaries.doc,",
        "config.fixtemplates and exact template copies it holds;",
        "pass cleanup = FALSE to keep them."
      )
    }
  )
  if (!isTRUE(ask_adopt_project(question))) {
    cli::cli_abort(
      "Not adopted. Nothing was changed.",
      class = "hvtiR_adopt_declined", call = NULL
    )
  }
  TRUE
}

#' Rerun `setup()` outside the project when this session is inside one
#'
#' `setup()` replaces packages this session has loaded and would install into
#' the study library through this session. So from inside a project it runs
#' itself again in a fresh R outside any project, and returns what that
#' returned. When that fresh R loads an older hvtiR than this session, it
#' updates that copy first. It stops instead when that fresh R cannot load
#' hvtiR or the update fails, when this
#' session is already that fresh R, or on Windows when this session holds a
#' DLL from the study's library open.
#' @param root The study root, or `NULL`.
#' @param study,study_tracker_id,adopt,workspace_prefs,upgrade As passed to
#'   [setup()], quoted back in the command the fresh R runs.
#' @param dots `list(...)` from [setup()], quoted back likewise. A list, because
#'   forwarded as `...` a short name would partially match a formal here.
#' @return `NULL` when the session may run `setup()` itself; otherwise the
#'   result of the rerun.
#' @noRd
guard_session <- function(root, study, study_tracker_id,
                          adopt = FALSE, workspace_prefs = FALSE,
                          upgrade = TRUE, dots = list()) {
  active <- renv_state() == "active"
  guess <- if (is.null(root)) cheap_study_root() else root
  if (!active && !path_within(session_library(), guess)) return(invisible())
  # Read by cli's glue below, which lintr cannot see.
  # nolint next: object_usage_linter.
  target <- if (is.null(root) && nzchar(Sys.getenv("RENV_PROJECT", ""))) {
    Sys.getenv("RENV_PROJECT")
  } else {
    guess
  }
  # The fresh R runs elsewhere, so relative paths are fixed here.
  target <- absolute_path(target)
  if (is.character(dots[["template_dir"]])) {
    dots$template_dir <- absolute_path(dots[["template_dir"]])
  }
  # Read by cli's glue below, which lintr cannot see.
  # nolint next: object_usage_linter.
  cmd <- setup_command(
    target, study, study_tracker_id, adopt, workspace_prefs, upgrade, dots
  )
  project <- Sys.getenv("RENV_PROJECT", "")
  # A restart in RStudio reopens the last project, so the session can sit in
  # a different study's renv; nothing loaded then belongs to the target.
  other <- active && nzchar(project) && !path_within(project, target)
  reason <- if (other) {
    paste(
      "This session is inside another project, {.file {project}}, so",
      "{.fn setup} would install into that project's library."
    )
  } else {
    paste(
      "{.fn setup} replaces packages this session has loaded, and would",
      "install into the study's library through this session."
    )
  }
  child <- nzchar(Sys.getenv("HVTIR_SETUP_CHILD", ""))
  locked <- !child && holds_study_dlls(target)
  fresh <- if (!child && !locked) fresh_r_hvtir_version()
  mine <- utils::packageVersion("hvtiR")
  stale <- !is.null(fresh) && fresh < mine
  update_failed <- FALSE
  shadowed <- FALSE
  if (stale) {
    updated <- update_fresh_hvtir(fresh, mine)
    update_failed <- !updated$ok || is.null(updated$version)
    if (!update_failed) fresh <- updated$version
    stale <- update_failed || fresh < mine
    # The install reached this version, yet the fresh R loads an older copy
    # from a library ahead of it.
    shadowed <- stale && !update_failed && updated$installed >= mine
  }
  if (!is.null(fresh) && !stale) {
    adopt <- adopt_before_rerun(target, adopt, dots[["cleanup"]])
    cmd <- setup_command(
      target, study, study_tracker_id, adopt, workspace_prefs, upgrade, dots
    )
    child_cmd <- setup_command(
      target, study, study_tracker_id, adopt, FALSE, upgrade, dots
    )
    return(relaunch_setup(child_cmd, cmd, target, workspace_prefs))
  }
  cli::cli_abort(c(
    reason,
    if (locked) {
      c(x = paste(
        "On Windows this session holds the study library's compiled",
        "packages open, so a fresh R session could not replace them."
      ))
    } else if (shadowed) {
      c(x = paste(
        "{.pkg hvtiR} {updated$installed} was installed into",
        "{.file {updated$lib}}, but a fresh R session outside any project",
        "still loads {fresh} from a library ahead of it on its path, such as",
        "one {.envvar R_LIBS} names. Update or remove the copy there."
      ))
    } else if (stale && !update_failed) {
      # The update worked, but GitHub `main` is older than this session.
      c(x = paste(
        "A fresh R session outside any project loads {.pkg hvtiR} {fresh},",
        "the version on GitHub {.code main}, which is older than this",
        "session's {mine}, a development build. Install this build where",
        "that R finds it, or run {.fn setup} from this build outside any",
        "project."
      ))
    } else if (stale) {
      c(
        x = paste(
          "A fresh R session outside any project loads {.pkg hvtiR} {fresh}",
          "from the user or site library, older than this session's {mine},",
          "so its {.fn setup} may not accept what this one passes it.",
          "Updating it there failed; the output above says why."
        ),
        i = paste(
          "Update it through the same R this check uses, from this session:",
          "{.code f <- tempfile(fileext = \".R\");",
          "writeLines('pak::pak(\"ehrlinger/hvtiR\",",
          "lib = .libPaths()[1])', f);",
          "hvtiR:::run_outside_project(f)}."
        )
      )
    } else if (!child) {
      c(x = "A fresh R session outside any project cannot load {.pkg hvtiR}.")
    },
    i = "Run it from a session started outside any project: {.code {cmd}}",
    i = paste(
      "In RStudio, File > Close Project; check that",
      "{.code Sys.getenv(\"RENV_PROJECT\")} is empty."
    )
  ))
}

#' Set up a study's environment
#'
#' The one command a study needs before analysis. In order: checks R, installs
#' renv if it is missing, and, if asked, turns off RStudio's `.RData` restore
#' and save (a preference for the user, not the study; see `workspace_prefs`);
#' runs `hvtiRutilities::study_setup()` with renv on, which cleans up template
#' copies before renv when adopting; declares `hvtiR`, every member, the
#' packages they need and the team's standard analysis packages in the
#' study's `DESCRIPTION`; installs them into the
#' study's library with pak and renv; snapshots; checks that every
#' package's dependencies resolve there; and restarts into the project.
#'
#' The usual start is a legacy study opened as its own RStudio project
#' (File > New Project > Existing Directory): run
#' `setup(study, study_tracker_id)` in that project's console. With no
#' `_study.yml` there, `setup()` asks whether to adopt the project folder
#' (the default answer is Yes, so Enter alone adopts), and adopting cleans
#' up template copies unless `cleanup = FALSE` is passed. It refuses a
#' project opened at one of a study's folders, such as `30_analyses`, or
#' at a package. A
#' non-interactive session never adopts unasked: it stops and prints the
#' `setup(root = ..., adopt = TRUE)` call to run. The step-by-step flow,
#' with where to type each command, is in `vignette("start-here")`.
#'
#' renv runs in explicit mode: the lockfile records what the study's
#' `DESCRIPTION` declares, not whatever the code happens to mention. A study
#' that already has a `renv.lock` keeps its locked versions, and on first
#' conversion every package that lockfile recorded is declared, so none drop
#' out. They are restored, and only packages the lockfile lacks are installed;
#' one the library already holds is kept as it is, unless it is a member.
#' By default (`upgrade = TRUE`) it moves locked versions the declared family
#' needs and says which; `upgrade = FALSE` keeps a study in revision on its
#' locked versions.
#'
#' The standard analysis packages are `tidyverse`, `haven`, `gtsummary`,
#' `flextable`, `survival`, `survminer`, `randomForestSRC`, `varPro` and
#' `pacman`, all from the configured repositories. A study needs no separate
#' step to have them; anything beyond them is added with
#' `hvtiRutilities::study_need()`.
#'
#' Once the study's renv is active in a session, `setup()` would replace
#' packages that session has loaded. So from inside an active project it
#' installs nothing there: it runs itself again in a fresh R session started
#' outside any project, prints that session's output, and then opens the
#' project. When that fresh session loads an older `hvtiR` than this one, it
#' first updates that copy in the user library, through the same R. When that
#' fresh session cannot load `hvtiR` (installed only in a study's library), or
#' the update fails, it stops and names the command to run from a session
#' started outside the project.
#'
#' In the install, the study stops using renv's per-user cache
#' (`renv::settings$use.cache(FALSE)`, kept in `renv/settings.json`, so it
#' applies to everyone), links already in the library are copied in
#' (`renv::isolate()`), and any link whose target the user cannot read is
#' removed, as is pak's leftover `_cache` directory, and the package
#' reinstalled. A shared library cannot depend on one user's home.
#'
#' Two version problems are handled before and after the family install. On
#' Linux with a system harfbuzz older than 2.5.0, such as RHEL 8's, textshaping
#' 1.1.0 does not compile, so a study that has neither `ragg` nor `textshaping`
#' gets `ragg` 1.3.3 and `textshaping` 0.4.1; a study that already has either
#' is left alone and shown the `renv::install()` call that pins them. And a
#' package the family suggests at a version floor (`>=` or `>`) that the study
#' already holds below that floor is raised, one package at a time, from the
#' suggesting member's `Remotes`; under `upgrade = FALSE` it is only reported.
#'
#' No personal GitHub token is needed. The family is installed with pak, which
#' carries a shared token, into the study's library, and renv keeps the
#' environment: it restores the lockfile first, then snapshots, and installs
#' from the configured repositories the build-time (`LinkingTo`) dependencies
#' pak skips. Restoring a package the lockfile pins on GitHub goes through
#' renv, which has no shared token; a `GITHUB_PAT` (or a token in the git
#' credential store) covers that, and `setup()` warns when there is none.
#'
#' Two packages can land in this session's library rather than the study's:
#' `renv`, and `hvtiRutilities` with the packages it needs, are installed with
#' pak into the first library in [base::.libPaths()] when they are missing, and
#' `hvtiRutilities` also when it is older than 1.5.6. `setup()` runs them from
#' this session, so they must be there before the study's library exists.
#'
#' When an install fails, `setup()` heals what it safely can and leaves out
#' what it cannot. Before it changes `renv.lock` it copies the file to
#' `renv/renv.lock.before-setup-<time>`. A restore that fails is healed in up
#' to 10 rounds: a package that will not build under this R moves to the
#' newest version the study's repositories serve (only with `upgrade = TRUE`),
#' and a missing dependency is installed first; a dependency that will not
#' install leaves its dependents out. After that, `setup()` keeps leaving out
#' packages outside the family until the restore succeeds. A package left out
#' stays declared but is dropped from `renv.lock`. With `upgrade = TRUE` the
#' install stage then retries it at its current release, and it is locked if
#' it installs; with `upgrade = FALSE` it is not retried, because that would
#' move a pin. A package still missing at the end is named in a warning and
#' recorded in `renv/hvtiR-setup.dcf`; `setup()` finishes and opens the
#' project, and [doctor()] lists what was left out. A package whose
#' dependency is missing stays locked but cannot load until the dependency
#' installs. A family member that cannot install still stops `setup()`. Each
#' failure's log is kept in `renv/logs/`.
#'
#' Safe to rerun: each step checks before it acts.
#'
#' @param study The Study Tracker title.
#' @param study_tracker_id The Study Tracker ID, an integer. Give this or
#'   `derived_from`, not both.
#' @param root The study root, where `setup()` writes. By default the study
#'   enclosing the working directory; with none, the RStudio project folder
#'   the session is in, once its adoption is confirmed. Outside both,
#'   `setup()` stops and asks for it, so a new study always names its
#'   directory.
#' @param adopt Set up an existing study, adding only what is missing.
#'   Adopting cleans up template copies unless `cleanup = FALSE` is passed.
#' @param upgrade Whether the install may move versions the lockfile pins.
#'   The default, `TRUE`, moves them when the declared family needs newer
#'   ones: the guard lists each move (package, old and new version,
#'   `RemoteSha` changes) and the snapshot records the new versions. Pass
#'   `FALSE` for a study in revision, whose versions must not move: a locked
#'   package the install would move then stops the run and `renv.lock` is
#'   left unchanged.
#' @param workspace_prefs Whether to rewrite the user's RStudio preferences so
#'   that `.RData` is neither restored nor saved. These are global preferences:
#'   `TRUE` changes them for every project that user opens that does not set
#'   its own (an `.Rproj` saying `Yes` or `No` overrides them). The default,
#'   `FALSE`, leaves them as they are.
#' @param ... Passed to `hvtiRutilities::study_setup()`, such as `cleanup`,
#'   `template_dir` or `owner`. `renv` is not accepted: `setup()` always uses
#'   renv, so use `hvtiRutilities::study_setup()` directly for a study without
#'   it.
#' @param derived_from For an exploration of a registered study with no
#'   Study Tracker record of its own, the parent's Study Tracker ID. The study
#'   gets a provisional ID and checkpoints locally until
#'   `hvtiRutilities::study_promote()` gives it its own.
#' @return The study status from `hvtiRutilities::study_setup()`, invisibly,
#'   with attributes `healed` and `missing`: data frames of the pins moved
#'   and the packages left out.
#' @export
#' @examples
#' \dontrun{
#' setup(
#'   study = "Study Tracker title", study_tracker_id = 1234L,
#'   root = "/studies/example"
#' )
#' }
setup <- function(study, study_tracker_id = NULL, root = NULL, adopt = FALSE,
                  upgrade = TRUE, workspace_prefs = FALSE, ...,
                  derived_from = NULL) {
  if (getRversion() < MIN_R_VERSION) {
    cli::cli_abort(
      "R {getRversion()} is below the {MIN_R_VERSION} the family requires."
    )
  }
  if (is.null(study_tracker_id) == is.null(derived_from)) {
    cli::cli_abort(paste(
      "Give exactly one of {.arg study_tracker_id} (a registered study)",
      "or {.arg derived_from} (an exploration of one)."
    ))
  }
  dots <- list(...)
  if (!is.null(derived_from)) dots$derived_from <- derived_from
  if ("renv" %in% names(dots)) {
    cli::cli_abort(c(
      "{.fn setup} always uses renv; {.arg renv} cannot be passed.",
      i = "Use {.fn hvtiRutilities::study_setup} for a study without renv."
    ))
  }
  if (!isTRUE(workspace_prefs) && !isFALSE(workspace_prefs)) {
    cli::cli_abort("{.arg workspace_prefs} must be `TRUE` or `FALSE`.")
  }
  # The default path: a legacy study opened as its own RStudio project.
  # Resolved before the guard, so the guard and its quoted call name it.
  if (is.null(root) && is.null(enclosing_study())) {
    candidate <- project_candidate()
    if (!is.null(candidate)) {
      root <- adopt_project(
        candidate, study, study_tracker_id, adopt, workspace_prefs, upgrade,
        dots
      )
      adopt <- TRUE
    }
  }
  rerun <- guard_session(
    root, study, study_tracker_id, adopt, workspace_prefs, upgrade, dots
  )
  if (!is.null(rerun)) return(invisible(rerun))
  if (is.null(root)) {
    # Before utilities_fn(), which can install into this session's library.
    if (is.null(enclosing_study())) abort_no_study()
    root <- study_root_or_abort(utilities_fn("study_root"))
  }
  if (!github_credentials_available()) {
    cli::cli_warn(c(
      paste(
        "No personal GitHub token found. Installs use {.pkg pak}'s shared",
        "token; restoring a GitHub-locked package may need your own."
      ),
      github_credentials_hint()
    ))
  }
  if (!nzchar(Sys.getenv("GITHUB_PAT"))) {
    token <- gitcreds_token()
    if (!is.null(token)) {
      Sys.setenv(GITHUB_PAT = token)
      on.exit(Sys.unsetenv("GITHUB_PAT"), add = TRUE)
    }
  }
  # Defined in status.R; lintr cannot resolve it across source files.
  # nolint next: object_usage_linter.
  locked_r <- lockfile_r_version(root)
  if (!is.na(locked_r) && !identical(locked_r, as.character(getRversion()))) {
    cli::cli_alert_warning(paste(
      "This study's {.file renv.lock} was made under R {locked_r};",
      "this session runs R {getRversion()}, and the snapshot will record",
      "R {getRversion()}."
    ))
  }
  # Defined in status.R; lintr cannot resolve it across source files.
  # nolint next: object_usage_linter.
  if (!renv_available()) {
    pak_install("renv")
    # nolint next: object_usage_linter.
    if (!renv_available()) {
      cli::cli_abort(c(
        "{.pkg renv} is required and could not be installed.",
        i = 'Install it with {.code install.packages("renv")}, then try again.'
      ))
    }
  }
  if (workspace_prefs) set_workspace_prefs()

  lock_path <- file.path(root, "renv.lock")
  locked <- character(0)
  study_repos <- NULL
  if (file.exists(lock_path)) {
    read <- run_in_study(locked_expr(root), root)
    line <- grep("^HVTIR_LOCKED=", strsplit(read$output, "\n")[[1L]],
                 value = TRUE)
    if (read$status != 0L || length(line) != 1L) {
      cli::cli_abort(c(
        "Could not read the packages {.file renv.lock} records.",
        output_bullets(read$output)
      ))
    }
    locked <- strsplit(sub("^HVTIR_LOCKED=", "", line), ",", fixed = TRUE)[[1L]]
    study_repos <- parse_repos(child_value(read$output, "HVTIR_REPOS"))
  }
  # A study lives on one server, so its lockfile should name the binary URL its
  # teammates' restores can use. A source URL makes every restore compile, and
  # some packages (arrow needs a C++20 compiler) cannot compile with the
  # server's default one. The session's repository is the same Package Manager
  # served as binaries.
  # A study with no lockfile yet takes the session's: its children would
  # otherwise fall back to R's default CRAN, and the snapshot record that.
  session <- session_repos()
  repos <- if (is.null(study_repos)) {
    session
  } else {
    binary_repos(study_repos, session)
  }
  record <- !is.null(study_repos) &&
    !identical(unname(repos), unname(study_repos))
  if (record) {
    cli::cli_alert_info(paste(
      "Using {.url {repos[repos != study_repos][[1L]]}} in place of the",
      "study's {.url {study_repos[repos != study_repos][[1L]]}}, which serves",
      "Linux source only, for installs, and recording it in renv.lock."
    ))
  }

  status <- do.call(utilities_fn("study_setup"), c(
    list(root = root, study = study, study_tracker_id = study_tracker_id,
         adopt = adopt, renv = TRUE),
    dots
  ))
  root <- normalizePath(root, winslash = "/", mustWork = TRUE)

  packages <- union(declared_packages(), setdiff(locked, "renv"))
  utilities_fn("study_declare")(packages, root = root)
  # A failure of these stops setup; anything else is left out and recorded.
  essential <- c("hvtiR", members()$package)

  source_repos_notice(if (length(repos)) repos else getOption("repos"))
  cli::cli_alert_info(
    "Installing the study's packages; this can take several minutes."
  )
  heal <- heal_restore(root, repos, upgrade, essential)
  first <- heal$result
  missing <- heal$missing
  project_lib <- child_value(first$output, "HVTIR_LIB")
  lockver <- child_value(first$output, "HVTIR_LOCKVER")
  if (length(project_lib) != 1L || !dir.exists(project_lib) ||
        length(lockver) != 1L) {
    cli::cli_abort(c(
      "The restore did not report the study's library and locked versions.",
      output_bullets(first$output),
      i = "Full output: {.file {save_setup_log(heal$raw, root)}}"
    ))
  }
  unlinked <- child_value(first$output, "HVTIR_UNLINKED")
  entries <- strsplit(lockver, ",", fixed = TRUE)[[1L]]
  entries <- entries[nzchar(entries)]
  rest <- sub("^[^:]*:", "", entries)
  before <- sub(":.*$", "", rest)
  names(before) <- sub(":.*$", "", entries)
  sha <- sub("^[^:]*:?", "", rest)
  names(sha) <- names(before)
  libpkgs <- child_value(first$output, "HVTIR_LIBPKGS")
  if (length(libpkgs) == 1L) {
    libpkgs <- strsplit(libpkgs, ",", fixed = TRUE)[[1L]]
  } else {
    libpkgs <- NULL
  }
  # pak installs the newest release of any package it is named, so an extra
  # already in the library is left for the snapshot to record; members move.
  wanted <- setdiff(packages, names(before))
  family <- c("hvtiR", members()$package)
  wanted <- wanted[wanted %in% family | !wanted %in% libpkgs]
  family_wanted <- intersect(wanted, family)
  others <- setdiff(wanted, family)
  # upgrade = FALSE never moves a pin, and installing what healing left out
  # would lock it at its newest release.
  if (!isTRUE(upgrade)) others <- setdiff(others, missing$package)
  pin_textshaping(
    project_lib, repos, locked = union(names(before), missing$package)
  )
  add <- install_specs(family_wanted)
  if (length(add)) {
    tryCatch(
      pak_install_lib(add, project_lib, repos),
      error = function(e) {
        msg <- conditionMessage(e)
        auth <- grepl("authentication credentials", msg, fixed = TRUE)
        cli::cli_abort(c(
          "Installing the study's packages failed.",
          if (auth) c("A GitHub token is needed.", github_credentials_hint()),
          output_bullets(msg)
        ))
      }
    )
  }
  raise_suggested_floors(project_lib, family, repos, upgrade)
  # Everything outside the family may be left out: one call first, then one
  # at a time, so a single failure leaves out only itself.
  joint_error <- NULL
  errors <- list()
  if (length(others)) {
    together <- tryCatch(
      {
        pak_install_lib(install_specs(others), project_lib, repos)
        TRUE
      },
      error = function(e) {
        joint_error <<- conditionMessage(e)
        FALSE
      }
    )
    if (!together) {
      # pak's staging folder, left by a failed install, trips the snapshot.
      clear_staging <- function() {
        staging <- intersect(library_debris(project_lib), "_cache")
        unlink(file.path(project_lib, staging), recursive = TRUE)
      }
      clear_staging()
      errors <- lapply(stats::setNames(others, others), function(pkg) {
        tryCatch(
          {
            pak_install_lib(install_specs(pkg), project_lib, repos)
            NULL
          },
          error = function(e) conditionMessage(e)
        )
      })
      clear_staging()
      errors <- Filter(Negate(is.null), errors)
      for (pkg in setdiff(names(errors), missing$package)) {
        reason <- strsplit(errors[[pkg]], "\n", fixed = TRUE)[[1L]][1L]
        if (is.na(reason) || !nzchar(reason)) reason <- "failed to install"
        missing[nrow(missing) + 1L, ] <- list(
          pkg, reason, NA_character_, save_setup_log(errors[[pkg]], root)
        )
      }
    }
  }
  # A package the retry installed, or already there, is no longer left out,
  # unless healing dropped its pin and the copy is not that pin: under
  # upgrade = FALSE it stays out of the lock, and under upgrade its pin joins
  # the guard so the move is reported.
  keep_out <- character()
  pins <- heal$pins
  if (is.null(pins)) pins <- data.frame(package = character(),
                                        version = character(),
                                        sha = character())
  have <- vapply(missing$package, function(n) {
    desc_field(project_lib, n, "Version")
  }, character(1L))
  clear <- file.exists(file.path(project_lib, missing$package, "DESCRIPTION"))
  pinned <- pins$package[!is.na(pins$version)]
  for (i in which(clear & missing$package %in% pinned)) {
    pkg <- missing$package[i]
    pin <- pins[match(pkg, pins$package), ]
    lsha <- if (is.na(pin$sha)) "" else pin$sha
    if (isTRUE(upgrade)) {
      before[pkg] <- pin$version
      sha[pkg] <- lsha
      next
    }
    nsha <- desc_field(project_lib, pkg, "RemoteSha")
    same <- isTRUE(tryCatch(
      package_version(have[[i]]) == package_version(pin$version),
      error = function(e) identical(have[[i]], pin$version)
    )) && (!nzchar(lsha) || identical(nsha, lsha))
    if (same) next
    clear[i] <- FALSE
    missing$reason[i] <- paste0(
      "the library has ", have[[i]], " but renv.lock pinned ", pin$version,
      "; left out of renv.lock, as upgrade = FALSE keeps pins"
    )
    keep_out[pkg] <- missing$reason[i]
  }
  missing <- missing[!clear, , drop = FALSE]

  result <- run_in_study(
    finish_expr(root, before, sha, libpkgs, repos, record, upgrade,
                essential, keep_out),
    root
  )
  raw_output <- result$output
  result$output <- iconv(raw_output, "UTF-8", "UTF-8", sub = "?")
  abort_stage(result, raw_output, root, upgrade)
  report_moves(result$output)
  # What the child kept out of the snapshot: failed fills and their dependents.
  leftout <- child_value(result$output, "HVTIR_LEFTOUT")
  if (length(leftout)) {
    for (entry in strsplit(leftout[1L], ";", fixed = TRUE)[[1L]]) {
      pkg <- sub("=.*$", "", entry)
      if (!nzchar(pkg) || pkg %in% missing$package) next
      missing[nrow(missing) + 1L, ] <- list(
        pkg, sub("^[^=]*=", "", entry), NA_character_,
        save_setup_log(raw_output, root)
      )
    }
  }
  if (length(unlinked)) {
    gone <- strsplit(unlinked[1L], ",", fixed = TRUE)[[1L]]
    # pak's staging folder is not a link, and nothing reinstalls it.
    links <- setdiff(gone, "_cache")
    if ("_cache" %in% gone) {
      cli::cli_alert_info(paste(
        "Removed {.file _cache} from the study's library: pak's staging",
        "folder, left by a failed install."
      ))
    }
    if (length(links)) {
      cli::cli_alert_info(paste(
        "Removed {length(links)} unreadable cache link{?s} from the study's",
        "library and reinstalled: {.pkg {links}}."
      ))
    }
  }
  lib <- child_value(result$output, "HVTIR_LIB")
  if (length(lib) != 1L || !dir.exists(lib)) {
    cli::cli_abort(c(
      "The install did not report the study's library path.",
      output_bullets(result$output),
      i = "Full output: {.file {save_setup_log(raw_output, root)}}"
    ))
  }
  # Defined in status.R; lintr cannot resolve it across source files.
  # nolint next: object_usage_linter.
  gone <- unresolved_imports(packages, lib_loc = c(lib, .Library))
  if (nrow(gone)) {
    stuck <- gone[gone$package %in% essential, , drop = FALSE]
    if (nrow(stuck)) {
      bullets <- paste(stuck$package, "needs", stuck$missing)
      names(bullets) <- rep("x", nrow(stuck))
      cli::cli_abort(c(
        "Packages in the study's library are missing dependencies:",
        bullets
      ))
    }
    for (i in which(!gone$package %in% missing$package)) {
      missing[nrow(missing) + 1L, ] <- list(
        gone$package[i],
        paste0("installed, but needs ", gone$missing[i],
               ", which is not installed"),
        gone$missing[i], NA_character_
      )
    }
  }

  write_setup_record(root, heal$healed, missing, heal$backup,
                     attr(status, "cleanup"))
  # Reasons and pins come from child output, so braces are escaped.
  if (nrow(heal$healed)) {
    moves <- escape_braces(paste0(
      heal$healed$package, " ", heal$healed$from, " -> ", heal$healed$to,
      " (round ", heal$healed$round, ")"
    ))
    cli::cli_alert_info(paste(
      "Moved {nrow(heal$healed)} pin{?s} that would not build under this R;",
      "the old lock is {.file {heal$backup}}."
    ))
    cli::cli_bullets(stats::setNames(moves, rep("*", length(moves))))
  }
  if (nrow(missing)) {
    auth <- any(grepl("authentication credentials",
                      c(joint_error, unlist(errors)), fixed = TRUE))
    cli::cli_warn(c(
      paste(
        "The study is set up without {nrow(missing)} package{?s}:",
        "{.pkg {missing$package}}."
      ),
      stats::setNames(
        escape_braces(paste0(missing$package, ": ", missing$reason)),
        rep("x", nrow(missing))
      ),
      if (auth) github_credentials_hint(),
      i = "Jobs that load them stop until they install.",
      i = paste(
        "Rerun {.fn hvtiR::setup} to try them again; details in",
        "{.file renv/hvtiR-setup.dcf}."
      )
    ))
  } else {
    cli::cli_alert_success("The study's environment is set up.")
  }
  attr(status, "healed") <- heal$healed
  attr(status, "missing") <- missing
  # A fresh R started by setup() leaves the opening to the session that
  # started it.
  if (!nzchar(Sys.getenv("HVTIR_SETUP_CHILD", ""))) open_project(root)
  invisible(status)
}
