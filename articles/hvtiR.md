# Install, update and check the family

## The problem

The HVTI R package family is twelve packages spread across twelve GitHub
repositories. Setting up a machine used to mean twelve
[`pak::pak()`](https://pak.r-lib.org/reference/pak.html) calls, in an
order you had to know, against repository names that have not always
matched the package names: `hvtiRpropensity` lived in
`ehrlinger/hvtiPropensityScores` and `TemporalHazard` in
`ehrlinger/temporal_hazard` until the 2026-08 renames.

`hvtiR` reduces that to one call, and adds a way to ask whether you are
current. If you are beginning work on a study, read [Start
here](https://ehrlinger.github.io/hvtiR/articles/start-here.md) first;
this page is about the family on your machine.

## The members

The registry is the package’s only piece of data. It maps each package
to the repository it installs from:

``` r

hvtiR::members()
#>            package                      repo
#> 1   hvtiRutilities  ehrlinger/hvtiRutilities
#> 2   hvtiRdatabuild  ehrlinger/hvtiRdatabuild
#> 3      hvtiRtables     ehrlinger/hvtiRtables
#> 4   hvtiRtemplates  ehrlinger/hvtiRtemplates
#> 5        hvtiPlotR       ehrlinger/hvtiPlotR
#> 6  hvtiRlifetables ehrlinger/hvtiRlifetables
#> 7   hvtiRbootstrap  ehrlinger/hvtiRbootstrap
#> 8  hvtiRpropensity ehrlinger/hvtiRpropensity
#> 9  hvtiRimputation ehrlinger/hvtiRimputation
#> 10  ggBoostedTrees  ehrlinger/ggBoostedTrees
#> 11  TemporalHazard  ehrlinger/TemporalHazard
#> 12 ggRandomForests ehrlinger/ggRandomForests
```

## What you have

[`hvtiR::status()`](https://ehrlinger.github.io/hvtiR/reference/status.md)
compares what is installed against what is on each repository’s `main`
branch. When pak recorded the installed GitHub commit, the comparison
catches new commits even when the package version did not change:

``` r

hvtiR::status()
```

    hvtiR 1.2.3 - 12 members

      v hvtiRutilities   1.4.3      1.4.3      ok
      v hvtiRdatabuild   0.2.4      0.2.4      ok
      ! hvtiRtables      1.0.2      1.0.3      stale
      x hvtiPlotR        -          2.8.2      missing
      ...

    i 2 members need updating. Run hvtiR::update().

The status column takes one of six values:

| Status     | Meaning                                           |
|------------|---------------------------------------------------|
| `ok`       | installed version and recorded commit are current |
| `stale`    | installed version or recorded commit is behind    |
| `missing`  | not installed                                     |
| `ahead`    | you have a local development build                |
| `unknown`  | GitHub could not be reached                       |
| `ok-local` | installed; the remote was not consulted           |

Packages installed without GitHub commit provenance fall back to the
version comparison. The table stays version-focused; commit SHAs are
used internally only to resolve a tie between equal versions.

[`status()`](https://ehrlinger.github.io/hvtiR/reference/status.md)
checks `hvtiR` itself separately because the installer is not a family
member. It stays outside the table. When it is behind, the report names
the available version and the command that updates it:

``` r

pak::pak("ehrlinger/hvtiR")
```

The object is a plain data frame underneath, so you can use it in a
script:

``` r

st <- hvtiR::status()
st$package[st$status == "stale"]
```

On a machine with no outbound network, skip the remote entirely:

``` r

hvtiR::status(remote = FALSE)
```

    hvtiR 1.2.3 - 12 members

      - hvtiRutilities   1.4.3      -          ok-local
      - hvtiRdatabuild   0.2.4      -          ok-local
      - hvtiRtables      1.0.3      -          ok-local
      - hvtiRtemplates   1.2.2      -          ok-local
      - hvtiPlotR        2.8.2      -          ok-local
      - hvtiRlifetables  0.1.4      -          ok-local
      - hvtiRbootstrap   0.9.4      -          ok-local
      - hvtiRpropensity  0.1.8      -          ok-local
      - hvtiRimputation  0.1.1      -          ok-local
      - ggBoostedTrees   0.0.7      -          ok-local
      - TemporalHazard   1.2.12     -          ok-local
      - ggRandomForests  4.0.0      -          ok-local

    i Remote was not consulted; versions shown are installed versions only.

## Installing and updating

In a project with nothing installed yet, install everything. By default
hvtiR installs only into an active renv project’s library, a study’s or
another’s: the project must be open and its renv library first on
[`.libPaths()`](https://rdrr.io/r/base/libPaths.html). Otherwise
[`install()`](https://ehrlinger.github.io/hvtiR/reference/install.md)
and [`update()`](https://ehrlinger.github.io/hvtiR/reference/update.md)
stop and say what to do, which is to open the study’s `.Rproj` or, for a
study with no renv library yet, to run
[`hvtiR::setup()`](https://ehrlinger.github.io/hvtiR/reference/setup.md)
there. The message also names `personal = TRUE`, for package
development, which installs into the first library on
[`.libPaths()`](https://rdrr.io/r/base/libPaths.html). Never use it for
study work.

``` r

hvtiR::install()
```

Thereafter, install only what has fallen behind:

``` r

hvtiR::update()
```

[`hvtiR::update()`](https://ehrlinger.github.io/hvtiR/reference/update.md)
reuses the installer check made by
[`status()`](https://ehrlinger.github.io/hvtiR/reference/status.md), but
it never installs `hvtiR` itself. Its namespace is already loaded, which
is exactly what the guard below refuses. When the report says it is
behind, reinstall it the way you first installed it:

``` r

pak::pak("ehrlinger/hvtiR")
```

### When a member is already loaded

On Linux and macOS,
[`hvtiR::update()`](https://ehrlinger.github.io/hvtiR/reference/update.md)
installs over a member that is already loaded in the session, then says
so:

    ! Restart R: hvtiPlotR was loaded and runs the old version until you do.

Restart R before you use it. The session keeps the copy it loaded, and
the new one on disk is not the one running.

On Windows
[`hvtiR::update()`](https://ehrlinger.github.io/hvtiR/reference/update.md)
cannot do that, so it warns and installs nothing.
[`hvtiR::install()`](https://ehrlinger.github.io/hvtiR/reference/install.md)
refuses the same way on every platform, but stops with an error rather
than a warning:

    Warning:
    Cannot install required hvtiPlotR: already loaded in this session.
    i No members were installed. Restart R and run `hvtiR::update()` before anything attaches it.
    i Pass `force = TRUE` to install anyway (unsafe on Windows).

This is not fussiness. On Windows a package whose namespace is loaded
cannot be overwritten: the write fails outright and leaves a
half-installed library. The returned empty character vector carries a
`blocked` attribute with the loaded package names. Restart R and run the
update before you attach anything.

## Set up a study

A study needs more than an installed family: its own library, a lockfile
and its identity.
[`hvtiR::setup()`](https://ehrlinger.github.io/hvtiR/reference/setup.md)
does all of that once per study, and [Start
here](https://ehrlinger.github.io/hvtiR/articles/start-here.md) walks
through it.

## Reproducible installs

[`hvtiR::install()`](https://ehrlinger.github.io/hvtiR/reference/install.md)
resolves every member from GitHub `main`, so it gives you the newest
code rather than a fixed one. Two people running it a week apart can end
up on different commits under the same version number. A study pins them
through
[`setup()`](https://ehrlinger.github.io/hvtiR/reference/setup.md), as [A
study’s package
environment](https://ehrlinger.github.io/hvtiR/articles/study-environment.md)
explains. For any other project, pin the versions with
[renv](https://rstudio.github.io/renv/):

``` r

renv::init()      # once per project
hvtiR::install()  # installs into the project library
renv::snapshot()  # records every package, and each member's commit
```

`renv.lock` then names the exact commit behind each member, and
[`renv::restore()`](https://rstudio.github.io/renv/reference/restore.html)
rebuilds that library on another machine. This works because pak records
the commit it installed from, which is the field renv reads.

A member installed from a local working copy rather than from GitHub
carries no such commit, so renv has none to record for it.

## When something will not install

``` r

hvtiR::doctor()
```

The doctor reports on your environment ahead of the status table: the
installed `hvtiR` version, your R version against the family’s strictest
requirement, your platform, whether `pak` is installed to install
members with, the package repositories R is configured to use, and
whether an `renv` project is active.

Every member but `TemporalHazard` and `ggRandomForests` needs R 4.4.0 or
newer, which is the single most common reason a member will not install.
Note that `hvtiR` itself requires only R 4.1.0 — deliberately, so that
the diagnostic still runs on a machine whose R is too old for the
members it is reporting on.

The second most common reason is a repository that is frozen in time.
RStudio Server sites often point R at a dated Posit Package Manager
snapshot, and a dependency released after the snapshot date is invisible
to pak. The install then fails with “Could not solve package
dependencies”. The doctor warns when a configured repository is such a
snapshot, and its “Dependency floors” section names each requirement the
repositories cannot meet: `ggRandomForests` needs `varPro (>= 3.3.0)`,
for example, which reached CRAN on 2026-09-22. Reading those floors
takes the network, so `hvtiR::doctor(remote = FALSE)` skips that
section.

## Why GitHub and not CRAN

Every member installs from GitHub `main`, including `ggRandomForests`,
which is also published on CRAN.

Development flows from the family repositories to CRAN, not the other
way around. GitHub `main` is therefore the leading release source, while
CRAN is a downstream republication for members that are published there.

One consequence is worth knowing: because `ggRandomForests` came from
GitHub, a later `install.packages("ggRandomForests")`, or another tool
that installs it from CRAN, replaces it with the CRAN version, even an
older one.
[`update.packages()`](https://rdrr.io/r/utils/update.packages.html) does
not, since it only moves to a higher version. If a version looks wrong,
run
[`hvtiR::status()`](https://ehrlinger.github.io/hvtiR/reference/status.md).

The same replacement can happen to `TemporalHazard`, and there it may
not be harmless. `hvtiRlifetables` requires `TemporalHazard (>= 1.2.0)`
in its `Imports:` field, and `hvtiRtemplates` requires
`TemporalHazard (>= 1.4.1)` in its own from 1.7.6, requirements R
enforces when the namespace loads. If a CRAN downgrade no longer
satisfies one, that package will not load until
[`hvtiR::update()`](https://ehrlinger.github.io/hvtiR/reference/update.md)
puts the GitHub release back.
