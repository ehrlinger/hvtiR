# Update out-of-date hvtiR members

Installs only the members whose status is `"missing"` or `"stale"`, into
the study's library: outside a study project or another renv project it
stops before installing anything, as
[`install()`](https://ehrlinger.github.io/hvtiR/reference/install.md)
does, unless you pass `personal = TRUE`. When everything is current,
reports that and installs nothing. Members whose version or commit could
not be checked against GitHub are reported as unchecked rather than
silently treated as current.

## Usage

``` r
update(
  force = .Platform$OS.type != "windows",
  stale_installer = FALSE,
  personal = FALSE
)
```

## Arguments

- force:

  Bypass the loaded-namespace guard. `TRUE` by default except on
  Windows, where overwriting a loaded package leaves a broken library.
  See
  [`install()`](https://ehrlinger.github.io/hvtiR/reference/install.md).

- stale_installer:

  Update members even when hvtiR itself is behind GitHub, or newer on
  disk than the copy this session runs. `FALSE` by default, so an old
  installer stops rather than resolving members against its own
  release's registry.

- personal:

  Update this session's library even when it is not a study's, such as
  your personal library. `FALSE` by default. See
  [`install()`](https://ehrlinger.github.io/hvtiR/reference/install.md).

## Value

The character vector of `"owner/repo"` specs passed to pak, invisibly.
Empty if nothing needed updating. If loaded members prevent
installation, the empty vector has a `blocked` attribute with their
names.

## Details

The target set is expanded over in-family dependencies (see
`member_deps()`) before installing, so a stale member's in-family
dependency is sent to pak alongside it even when that dependency is
already current. Without this, installing e.g. just `hvtiRlifetables`
sends pak to CRAN to resolve its `TemporalHazard` import, where the
required version may not exist.

`hvtiR` itself is checked by
[`status()`](https://ehrlinger.github.io/hvtiR/reference/status.md), but
never installed: calling `update()` means the installer's namespace is
already loaded, so it cannot update itself. When the installer is behind
GitHub, `update()` stops before installing any member and names
`pak::pak("ehrlinger/hvtiR")`. An old installer carries its own
release's registry and dependency edges, so members updated through it
can be resolved against a stale map. Update hvtiR, restart R, then run
`update()` again. It also stops when hvtiR was updated on disk but the
session still runs the older copy, which is what happens until R is
restarted.

On Linux and macOS `update()` installs over a member that is already
loaded, then tells you to restart R: the session keeps running the old
copy until you do. On Windows it cannot, so there `update()` warns and
installs nothing; restart R and run `update()` before those packages
attach. The returned empty character vector carries a `blocked`
attribute listing the loaded members, so callers can distinguish this
from an up-to-date result.

On Linux with a system harfbuzz older than 2.5.0, such as RHEL 8's, it
first installs `ragg` 1.3.3 and `textshaping` 0.4.1, the newest pair
that compiles there, as
[`setup()`](https://ehrlinger.github.io/hvtiR/reference/setup.md) does.
A study that already has or locks either package keeps it, and the
message names the
[`renv::install()`](https://rstudio.github.io/renv/reference/install.html)
call that pins them by hand.

## Examples

``` r
if (FALSE) { # \dontrun{
update()
} # }
```
