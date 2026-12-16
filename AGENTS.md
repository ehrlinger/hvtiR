# hvtiR

The one-command installer and diagnostic for the HVTI R package family:
[`install()`](https://ehrlinger.github.io/hvtiR/reference/install.md),
[`update()`](https://ehrlinger.github.io/hvtiR/reference/update.md),
[`setup()`](https://ehrlinger.github.io/hvtiR/reference/setup.md),
[`status()`](https://ehrlinger.github.io/hvtiR/reference/status.md),
[`doctor()`](https://ehrlinger.github.io/hvtiR/reference/doctor.md) and
[`members()`](https://ehrlinger.github.io/hvtiR/reference/members.md).
Six exports across eight source files, importing `cli`, `rlang` and
`utils`. The job catalog and its `jobs()` accessor left this package in
1.2.0; they live in `hvtiRtemplates` as `inst/extdata/templates.json`
and `template_catalog()`.

**It is the entry point everyone installs through**, so a defect here is
the first thing a new user meets and the last thing they can diagnose.
It is also the only package in the family whose job is other packages:
most of its correctness lives in a registry and in how specs are handed
to `pak`, not in computation.

This file is the operational contract and applies in full. It is tool
neutral, so Codex and any other agent read the same rules. Claude Code
affordances live in `CLAUDE.md`, which imports this file.

## Definition of done

- `devtools::test()` passes.
- `devtools::check()` is **0 errors, 0 warnings, 0 notes**. Verified
  2026-08-20 at 1.0.0 (21s with `--no-manual` and vignettes skipped; the
  manual has its own gate).
- `devtools::document()` has been run and `man/` and `NAMESPACE` are
  committed with the source change.
- A change touching installation is tested through the mocked seam, not
  by installing.

## The standard of care

**This package is not headed to CRAN, and it is held to the CRAN
standard anyway.** The hvtiR packages are distributed internally to get
feedback faster than a public release allows, not to lower the bar.

- Before a release, audit against every chapter of the [CRAN
  Cookbook](https://contributor.r-project.org/cran-cookbook/), run
  `R CMD check --as-cran` with the manual and vignettes built, check
  reverse dependencies within the hvtiR family and check URLs.
- Every Cookbook or `--as-cran` finding is real work to do. Order
  findings by effort and risk, never by “would CRAN care”, and never
  offer “skip it, it’s internal” as an option.

## The automated gates

Seven workflows, as of 1.1.1. Until then this was the **only**
repository in the family with no lint and no coverage job, so nothing
caught a style regression or a coverage drop; both were added in 1.1.1,
together with the 26 lints that adding them surfaced. Do not read a
green PR as broader assurance than it gives.

| workflow | fails on |
|----|----|
| `R-CMD-check.yaml` | `R CMD check` across platforms |
| `check-manual.yaml` | the PDF manual build |
| `pkgdown.yaml` | the site build |
| `house-style.yaml` | drift between the composed `.claude/house-style.md` and the upstream standard |
| `version-check.yml` | a PR whose `Version:` went backwards, or stood still with no `news/` fragment added while shipping something (it ships nothing only when R’s built-in build exclusions or the base’s `.Rbuildignore` cover every file it touches, `.Rbuildignore` itself among them); or a `DESCRIPTION`/`NEWS.md` version disagreement |
| `lint.yaml` | [`lintr::lint_package()`](https://lintr.r-lib.org/reference/lint.html), **and** a `docs-current` job that reruns `roxygenise()` and fails on any diff in `man/`, `NAMESPACE` or `DESCRIPTION` |
| `test-coverage.yaml` | test failures under coverage; the codecov upload does not fail CI when no token is configured |

## Rules for this repo

- **Every spec goes to
  [`pak::pak()`](https://pak.r-lib.org/reference/pak.html) in ONE call.
  This is correctness, not optimisation.** `hvtiRlifetables` imports
  `TemporalHazard (>= 1.2.0)`; resolving it alone sends pak to CRAN,
  where that version does not exist, and the requirement fails. Passing
  every spec at once co-resolves `ehrlinger/TemporalHazard` and
  satisfies the import. `test-install.R` pins this with
  `expect_length(calls, 1L)` — a change that installs “only what is
  needed” one package at a time reintroduces the bug that shipped in
  1.0.0 and was fixed before release.
- **Members resolve from GitHub `main`, never from CRAN.** That is the
  whole point: the CRAN queue must not be able to block the family. A
  spec that reaches CRAN is a defect.
- **The registry is stored, not derived.** Every member’s package name
  currently matches its repository, but they diverged until the 2026-08
  renames — `hvtiRpropensity` lived in `ehrlinger/hvtiPropensityScores`,
  `TemporalHazard` in `ehrlinger/temporal_hazard`. Never infer a repo
  from a package name.
- **`R/remote.R` is the single network seam**, isolated so tests can
  replace it with
  [`testthat::local_mocked_bindings()`](https://testthat.r-lib.org/reference/local_mocked_bindings.html)
  and never reach the network. Keep it that way: a second network call
  somewhere else makes the suite flaky and slow, and it will not be
  obvious why.
- **`test-registry-live.R` is the exception that does reach the
  network**, guarded by `skip_on_cran()` and `skip_if_offline()`. It
  fetches each repo’s `DESCRIPTION` and asserts the `Package` field
  matches the registry entry — the gate that catches a renamed
  repository or a wrong mapping. If a member is renamed, this is the
  test that should fail first.
- **Adding a member is three things, not one**: the registry row in
  `R/members.R`, the dependency edges the installer expands, and a
  `Remotes:` line in *that member’s own* `DESCRIPTION` if it depends on
  another family package from GitHub. The missing `Remotes:` line in
  `hvtiRlifetables` is exactly what made the one-call rule load-bearing.
- **Roxygen markdown is ENABLED** (`Roxygen: list(markdown = TRUE)`), so
  write markdown in roxygen blocks. ⚠️ `hvtiRutilities` and
  `hvtiRtemplates` have no such field and need Rd markup instead. Check
  `DESCRIPTION` before moving a block between repos.
- **There is no `.lintr` here**, so lintr’s defaults apply — including
  the 80-character line length. The family uses 80, 120 and 135 in
  different repos; this one is at the default, and since 1.1.1 that
  default is **enforced by `lint.yaml`** rather than merely stated. Keep
  it that way: `hvtiRutilities` runs the same job with no config file,
  so the default is achievable here. A genuine false positive belongs
  behind a `# nolint` carrying its reason — there are three — not behind
  a widened rule. ⚠️ `# nolint next:` applies to the *literal* next
  line, so an explanatory comment goes **above** the directive, never
  between it and the code.
- **`NEWS.md` uses a DCF header** (`Package:` and `Version:` above the
  first heading), as ggRandomForests does. ⚠️ `hvtiRtemplates` uses
  plain markdown headings with no `Version:` line. Match the local file.
- **`inst/extdata/family-floors.csv` is the record of floors between
  members**, written by the catalog-versions job from each member’s
  `DESCRIPTION` on `main`. No other tool reads those floors:
  `dependency_floors()` drops every `Remotes:` package. An unsatisfiable
  `Depends`, `Imports` or `LinkingTo` floor fails that job, the one
  deliberate exception to its never-fail rule, because it breaks
  [`install()`](https://ehrlinger.github.io/hvtiR/reference/install.md)
  for every user.
- **Family release order: validate dependents before any tag.** Merge
  the leaf bumps (no family dependency) without tagging. Refresh the
  catalog, so dependents come from today’s floor table, not last
  Monday’s. Validate each dependent of a member that moved: re-run its
  latest `main` push run (`gh run rerun <id>`); GitHub allows that only
  within 30 days and 50 times, so when it is unavailable run
  `family-integration.yml`, and dispatch the dependent’s own R-CMD-check
  only as a last resort (it runs the full weekly sweep). Then tag. Never
  raise a floor before the version it names is on `main`, and read `>`
  as strictly newer. Before bumping `hvtiR`, refresh again: no
  `Depends`/`Imports`/`LinkingTo` row may be `FALSE`; empty cells (no
  floor) are fine and a `FALSE` `Suggests` row is a warning. Then run
  `family-integration.yml` and bump on green. Once `hvtiRtemplates` is
  tagged (or would have been, when only a package its templates draw
  with moved), rebuild and publish its template gallery against the
  installed release, as its `AGENTS.md` describes: the gallery is built
  by hand, and on 2026-10-15 it was found a week behind. See
  `dev/specs/2026-10-12-family-version-coherence-design.md`.
- **A file this package copies into a study for the analyst to edit
  carries a stamp:** a comment, in the file’s own syntax, naming this
  package, its version and the sha256 of the text copied, as
  hvtiRtemplates’ jobs carry
  `<!-- hvtiRtemplates: <template> <version> sha256:<hash> -->` (in an R
  file, `# hvtiR: <file> <version> sha256:<hash>`). Keep every text the
  package has shipped, as hvtiRtemplates’
  `inst/extdata/template-history.rds` does (rebuilt by
  `dev/template-history/build.R` at every bump), so an upgrade can find
  the base the analyst started from. Output the package generates,
  rather than text it copies, needs none. Code called at render time
  needs no stamp: `renv.lock` keeps the installed commit (or the CRAN
  version), and the run record keeps the package versions and the
  lockfile’s hash.

## Gotchas

- **A later
  [`update.packages()`](https://rdrr.io/r/utils/update.packages.html)
  can silently downgrade `ggRandomForests`** to its CRAN version,
  because that member exists on CRAN as well as GitHub.
  [`status()`](https://ehrlinger.github.io/hvtiR/reference/status.md) is
  how a user notices; nothing prevents it.
- **[`update()`](https://ehrlinger.github.io/hvtiR/reference/update.md)
  overwrites a loaded member by default, except on Windows.** Its
  `force` defaults to `.Platform$OS.type != "windows"`, so on Linux and
  macOS it installs past the loaded-namespace guard and then says to
  restart R, because the session still runs the old copy. On Windows,
  and in
  [`install()`](https://ehrlinger.github.io/hvtiR/reference/install.md)
  everywhere, the guard refuses. A user reporting “update did nothing”
  is on Windows or passed `force = FALSE`, with the package loaded; one
  reporting old behaviour after an update has not restarted R.
- `pak` is not a hard dependency — `pak_install()` checks for it and
  aborts with an install hint. Do not promote it to `Imports` to make a
  test simpler.
- `VignetteBuilder` is **quarto**, not `knitr`.

## Git and versioning

- **Never push to `main`.** Branch, then open a PR and let the
  maintainer merge.
- **`main` is protected by a GitHub ruleset, and nothing in this repo
  records that.** A clone shows no trace of it, so it is stated here.
  The ruleset is named `protect main` and enforces four rules on the
  default branch: no deletion, no force-push, pull-request-only, and an
  **automatic Copilot code review** on every PR. A rejected push comes
  from the server, not a local hook. It requires **one approving
  review**, with the repository admin role as a bypass actor, so the
  maintainer merges without waiting while anyone else needs a review.
  `require_code_owner_review` is **off**, in every repository in the
  family. It used to be on and inert — no repository in the family has a
  `CODEOWNERS` file — which meant adding one for any reason would have
  silently started requiring reviews the author cannot give themselves.
  It is off so the flag says what is true; turn it on deliberately,
  together with a `CODEOWNERS` file, or not at all. ⚠️
  `require_extra_approval_for_unattributed_changes` is **on**, which
  adds an approval for commits GitHub cannot attribute to a user
  account. It does not fire on commits authored by a linked account, and
  a `Co-Authored-By:` trailer does not trip it. It will fire on a
  contributor whose git email is not attached to their GitHub account,
  and the resulting requirement looks unexplained if you do not know the
  setting is there. ⚠️ **Read the ruleset rather than assuming.**
  Verified against the API on 2026-09-11 across the fourteen
  repositories in `house-style/repos.yml`: the thirteen packages plus
  `hvtiGraphics`, the book. All fourteen carry the same `protect main`:
  no deletion, no force-push, pull-request-only, Copilot review, one
  approving review, `require_extra_approval_for_unattributed_changes`
  on, `require_code_owner_review` off, and the repository admin role as
  the bypass actor. **Except Copilot review in `hvtiGraphics`**, removed
  on 2026-10-25 together with `house-style`, `hazard` and
  `boostmtree_src` (outside the fourteen): low-risk repos, pulled to
  save the Copilot credits that every automatic review draws from the
  maintainer’s CCF-Developers Business seat. A Copilot review that fails
  on exhausted credits does not block a merge. **All fourteen also
  enforce `required_status_checks`**, since the ruleset updates of
  2026-09-04 (`hvtiRimputation` on 2026-09-08). Here that is seven
  contexts: `ubuntu-latest (release)`, the one `R-CMD-check` leg a pull
  request runs (since 2026-10-12; macOS runs on a push to `main`,
  Windows in the weekly sweep), `lint`, `docs-current`, `house-style`,
  `pkgdown`, `test-coverage` and `version`. What differs between
  repositories is the list of contexts, which follows each one’s
  workflows, and two parameters. Only `ggRandomForests` sets
  `strict_required_status_checks_policy`, so a pull request there must
  be up to date with `main` before it can merge. Only `hvtiRbootstrap`
  and `hvtiRimputation` pin their contexts to the GitHub Actions app, so
  a status of the same name posted by anything else (another app, or a
  `gh api` call) does not satisfy them. ⚠️ **A workflow that produces a
  required context must never skip a pull request.** A required check
  whose workflow a `paths` or `paths-ignore` filter keeps from starting
  never reports, and the pull request waits on it forever: \#65, a
  `.claude/**`-only recompose, sat at “Expected – Waiting for status to
  be reported” on `test-coverage` for exactly that reason. Filter `push`
  if you like; leave `pull_request` unfiltered. `TemporalHazard` gets
  the same result another way, gating the expensive steps behind a
  `changes` job so that every context still reports. This paragraph has
  been wrong twice. Until 2026-09-03 it claimed a uniformity the API did
  not show; until 2026-09-11 it said three repositories enforced status
  checks, when from 2026-09-04 every one of them did.
- Versions are **straight three digits** (`1.0.0`). Never a `.9000`
  suffix or a fourth digit.
- **Patch-digit bumps only**, as fixes land. Minor and major are the
  maintainer’s decision.
- **Bump when you name a version, not when you merge.** A pull request
  lands without touching `Version:` and without editing `NEWS.md`. Its
  entry goes in a file of its own, `news/<branch>.md` with `/` in the
  branch name replaced by `-`: the bullet or bullets exactly as they
  will read in `NEWS.md`, and no heading. Two pull requests open at once
  never touch the same file, so they no longer conflict at the top of
  `NEWS.md`. A separate commit then moves `Version:` in `DESCRIPTION`
  and its `Date`, at most once a day, and runs
  `python3 .github/scripts/news.py collect`, which files the fragments
  under `# hvtiR X.Y.Z` in merge order, updates the DCF `Version:` line
  at the top of `NEWS.md`, and deletes them. The `version` job in
  `version-check.yml` fails a pull request that ships something, leaves
  `Version:` alone and adds no fragment. `.claude/house-style.md`
  carries the rule and the reasoning.
- **A change that ships nothing gets no `news/` fragment and no bump.**
  That is one where R’s built-in build exclusions or `.Rbuildignore`
  cover every file it touches, here `.github/`, `AGENTS.md`,
  `CLAUDE.md`, `dev/`, `tools/` and `.Rbuildignore` itself among others.
  No user can observe it, so the pull request and its commit message are
  the record. Read `.Rbuildignore` rather than judging by feel.
  `version-check` applies the same test.

## Looking up a dependency’s API

Read the installed documentation before calling a function from a
dependency you have not used in this session. Arguments get renamed,
defaults change and functions are deprecated between releases, so recall
is not a reliable source. The version that matters is the one installed
in the library the gates run against; the minimum in `DESCRIPTION` is
the oldest version the code must still work with.

- Version: `Rscript -e 'packageVersion("pkg")'`.
- Help page as text:
  `Rscript -e 'tools::Rd2txt(utils:::.getHelpFile(help("fn", package = "pkg")))'`.
- Signature and exports: `args(pkg::fn)`, `getNamespaceExports("pkg")`.
- What changed between versions: `news(package = "pkg")` or the
  package’s `NEWS.md`.
- The source, when the help page is thin: `pkg:::fn` prints it.

pkgdown sites and CRAN pages describe the latest release, which may not
be the installed one; confirm the version before relying on them. If the
installed docs contradict what you expected, the docs win. If an
argument you need does not exist, say so instead of substituting a
guess.

## Change discipline

1.  **Think before coding.** Do not assume, ask. If the request is
    ambiguous or a name, path or signature is uncertain, surface the
    confusion rather than running with a guess.
2.  **Simplicity first.** Write the minimum that solves the stated
    problem. No speculative abstractions.
3.  **Surgical changes.** Touch only what the task requires. Do not
    refactor, reformat or re-style adjacent code. Raise nearby problems
    separately rather than folding them in.
4.  **Goal-driven execution.** State what done looks like before
    starting, and use tests as the criterion. Installation changes are
    proved through the mocked seam.

## Prose

Documentation prose — README, roxygen `@description` and `@details`,
release copy — follows the house voice. This package’s README is the
family’s front door; it is read by people who have installed nothing
yet, so it must not assume any of the other packages.

## Release ordering

This package is **tier last, after the family** in the hvtiR release
order. It installs the family rather than importing it. Bump it when its
install list or the floors it checks change.

- **Order follows hard dependencies (`Imports`) only.** `Suggests` never
  forces an order; it matters only when a version floor moves.
- **A floor on another hvtiR package moves only in this package’s own
  bump**, to the version it was tested against, and only when it relies
  on something new there.
- **Before a bump merges, run each dependent’s tests against this
  package’s branch**: install it into a scratch library and run
  `R_LIBS=<lib> Rscript -e 'devtools::test()'` in the dependent.
- **Tag every bump** `vX.Y.Z`. `Remotes` are unpinned, so a floor is
  checked against the dependency’s `main`, not a tag.

The full policy and dependency graph are in the maintainer’s Obsidian
vault at `Projects/hvtiR release ordering.md`.
