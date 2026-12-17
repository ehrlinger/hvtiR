# hvtiR

[![R package
version](https://img.shields.io/github/r-package/v/ehrlinger/hvtiR)](https://github.com/ehrlinger/hvtiR)

[![lint](https://github.com/ehrlinger/hvtiR/actions/workflows/lint.yaml/badge.svg)](https://github.com/ehrlinger/hvtiR/actions/workflows/lint.yaml)

One command to install the HVTI R package family, and one command to say
whether you are current.

**Documentation:** <https://ehrlinger.github.io/hvtiR/>

**New to the family, or to a study?** [Start
here](https://ehrlinger.github.io/hvtiR/articles/start-here.html). It
sets the study up and sends you on to the [`hvtiRtemplates`
tutorials](https://ehrlinger.github.io/hvtiRtemplates/), in that order.

## Installation

``` r

# install.packages("pak")
pak::pak("ehrlinger/hvtiR")
```

Then, in a study’s project or another renv project, install every
member. By default hvtiR installs only into an active renv project’s
library: the project must be open and its renv library first on
[`.libPaths()`](https://rdrr.io/r/base/libPaths.html). Otherwise this
stops and says what to do, which is to open the study’s `.Rproj` or, for
a study with no renv library yet, to run
[`hvtiR::setup()`](https://ehrlinger.github.io/hvtiR/reference/setup.md)
there. For package development, `personal = TRUE` installs into the
first library on [`.libPaths()`](https://rdrr.io/r/base/libPaths.html)
instead; the message names it:

``` r

hvtiR::install()
```

### Set up a study

Open the study’s folder as an RStudio project (File \> New Project \>
Existing Directory), then in that project’s console:

``` r

install.packages("pak")
pak::pak("ehrlinger/hvtiR")
hvtiR::setup(
  study = "EDIT: the Study Tracker title",
  study_tracker_id = 0L,  # EDIT: the Study Tracker ID
  identity_source = "manual"  # you typed the identity; the default records it as verified
)
```

For an exploration of a registered study that Study Tracker has not
registered yet, pass `derived_from = <its ID>` in place of
`study_tracker_id`. With no `_study.yml` there,
[`setup()`](https://ehrlinger.github.io/hvtiR/reference/setup.md) asks
whether to adopt the folder; the default answer is Yes, so pressing
Enter alone adopts it and deletes the template copies cleanup removes.
Run this once per study, before anything else. Once the study’s renv is
active, rerunning it from inside installs nothing in that session,
because it replaces packages the session has loaded: it runs itself
again in a fresh R outside the project, updating that R’s hvtiR first
when it is older, and then reopens the project. It also stops the study
using renv’s per-user cache, so the shared library holds real copies a
teammate can read, and reinstalls any package that was only a link into
someone’s home. It cleans up template copies first and only then locks
the packages, so the lockfile records what the study declares and not
what the templates happened to mention. Adopting an existing (legacy)
study, by answering Yes or by passing `adopt = TRUE` with `root =`, is
what cleans up its template copies. **That deletes every `tp.*` file by
name, even an edited one, with no backup**, so rescue your own first or
add `cleanup = FALSE`. A study that already has a `renv.lock` keeps its
locked versions unless the declared family needs newer ones, in which
case [`setup()`](https://ehrlinger.github.io/hvtiR/reference/setup.md)
moves them, lists each move and records them (`upgrade = TRUE`, the
default; pass `upgrade = FALSE` for a study in revision, whose versions
must not move), and every package that lockfile recorded is declared on
first conversion, so none drop out. No personal GitHub token is needed:
the packages are installed with pak, which carries a shared token, and
renv keeps the environment (lockfile, restore, snapshot). It is safe to
rerun.

Every study gets the family and a standard set of analysis packages,
with no separate install step: `tidyverse`, `haven`, `gtsummary`,
`flextable`, `survival`, `survminer`, `randomForestSRC`, `varPro` and
`pacman`, plus `arrow` for registered data, `quarto` for rendering jobs
and `ggiraph` for interactive figures.
[`setup()`](https://ehrlinger.github.io/hvtiR/reference/setup.md)
declares them in the study’s `DESCRIPTION`, so the lockfile records
them. Add anything else with `hvtiRutilities::study_need()`.

## Keeping current

Run these in the study’s project.
[`update()`](https://ehrlinger.github.io/hvtiR/reference/update.md),
like
[`install()`](https://ehrlinger.github.io/hvtiR/reference/install.md),
stops unless an renv project is active and the session’s library is
inside it; it cannot tell the study from another renv project, so
opening the right one is yours:

``` r

hvtiR::status()   # what is installed, what is available
hvtiR::update()   # install only what is missing or stale
```

When pak recorded an installed package’s GitHub commit,
[`status()`](https://ehrlinger.github.io/hvtiR/reference/status.md) also
catches new commits on `main` that keep the same package version. The
five-column table stays version-focused; commit provenance is used
internally to decide whether an equal-version install is current.

[`hvtiR::status()`](https://ehrlinger.github.io/hvtiR/reference/status.md)
also checks `hvtiR` itself against GitHub. The installer stays outside
the member table, but the report names the available version and
`pak::pak("ehrlinger/hvtiR")` when it is behind.
[`hvtiR::update()`](https://ehrlinger.github.io/hvtiR/reference/update.md)
reuses the same check; it cannot update its own loaded namespace.

On Linux and macOS,
[`hvtiR::update()`](https://ehrlinger.github.io/hvtiR/reference/update.md)
installs over a member you have already attached in the session, then
tells you to restart R: the session keeps the old copy until you do. On
Windows a loaded package cannot be replaced, so there it refuses;
restart R and run it again before attaching anything.

## Reproducible installs

[`install()`](https://ehrlinger.github.io/hvtiR/reference/install.md)
resolves every member from GitHub `main`, so it gives you the newest
code rather than a fixed one. Two people running it a week apart can end
up on different commits under the same version number. When an analysis
has to be reproducible, pin the versions with
[renv](https://rstudio.github.io/renv/):

``` r

renv::init()      # once per project
hvtiR::install()  # installs into the project library
renv::snapshot()  # records every package, and each member's commit
```

`renv.lock` then names the exact commit behind each member, and

``` r

renv::restore()
```

rebuilds that library on another machine. This works because pak records
the commit it installed from, which is the field renv reads.

A member installed from a local working copy rather than from GitHub
carries no such commit, so renv has none to record for it.
[`hvtiR::doctor()`](https://ehrlinger.github.io/hvtiR/reference/doctor.md)
reports whether an renv project is active.

## When something will not install

``` r

hvtiR::doctor()
```

reports your R version against the family’s requirement (4.4.0 or
newer), your platform, whether `pak` is available, the package
repositories R is configured to use, whether an renv project is active,
and the full member table. It warns when a repository is a dated
snapshot and names each dependency version floor a member declares that
the repositories cannot meet. When a GitHub check fails, it also reports
the repository-specific reason.

## Members

| Package         | Repository                |
|-----------------|---------------------------|
| hvtiRutilities  | ehrlinger/hvtiRutilities  |
| hvtiRdatabuild  | ehrlinger/hvtiRdatabuild  |
| hvtiRtables     | ehrlinger/hvtiRtables     |
| hvtiRtemplates  | ehrlinger/hvtiRtemplates  |
| hvtiPlotR       | ehrlinger/hvtiPlotR       |
| hvtiRlifetables | ehrlinger/hvtiRlifetables |
| hvtiRbootstrap  | ehrlinger/hvtiRbootstrap  |
| hvtiRpropensity | ehrlinger/hvtiRpropensity |
| hvtiRimputation | ehrlinger/hvtiRimputation |
| ggBoostedTrees  | ehrlinger/ggBoostedTrees  |
| TemporalHazard  | ehrlinger/TemporalHazard  |
| ggRandomForests | ehrlinger/ggRandomForests |

Members install from GitHub `main` because that is where family releases
land first. CRAN is a downstream republication for members that are
published there.

A later
[`install.packages()`](https://rdrr.io/r/utils/install.packages.html) of
a member, or another tool that installs it from CRAN, replaces the
GitHub installation with the CRAN release, even an older one.
([`update.packages()`](https://rdrr.io/r/utils/update.packages.html)
does not: it only moves to a higher version.) This matters especially
for `TemporalHazard`: `hvtiRlifetables` declares
`Imports: TemporalHazard (>= 1.2.0)` and `hvtiRtemplates`, from 1.7.6,
`Imports: TemporalHazard (>= 1.4.1)`, and R enforces those requirements
at namespace load. If a CRAN downgrade no longer satisfies one, that
package will not load.
[`hvtiR::status()`](https://ehrlinger.github.io/hvtiR/reference/status.md)
will show `TemporalHazard` as `stale`, and
[`hvtiR::update()`](https://ehrlinger.github.io/hvtiR/reference/update.md)
repairs it.

`hvtiEDAreports` (Python, archived 2026-08-27) and the HVTI Recipes book
are not R packages and are not members.

## Further reading

- [Reference](https://ehrlinger.github.io/hvtiR/reference/) - every
  function, with examples.
- [Start
  here](https://ehrlinger.github.io/hvtiR/articles/start-here.html) -
  set up a study, then on to the `hvtiRtemplates` tutorials.
- [Install, update and check the
  family](https://ehrlinger.github.io/hvtiR/articles/hvtiR.html) -
  including what to do when a member will not install.
- [Changelog](https://ehrlinger.github.io/hvtiR/news/) - what changed in
  each release.
- [Design records](https://ehrlinger.github.io/hvtiR/dev/specs/) - the
  spec and implementation plan, kept because the reasoning behind the
  design is harder to recover than the code.
