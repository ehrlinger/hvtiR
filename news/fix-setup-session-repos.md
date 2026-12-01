* `setup()` hands a study with no lockfile yet the session's repositories.
  Its child R sessions start with `--vanilla` and never read the site
  profile, where a server names its Package Manager, so they fell back to R's
  default CRAN and the first snapshot recorded `https://cloud.r-project.org`.
  Every later install then compiled from source; on lri, `textshaping` cannot
  compile against RHEL 8's harfbuzz, which left out `ragg` and `flextable`.
* A study whose lockfile already records R's default CRAN
  (`https://cloud.r-project.org`, or `@CRAN@`) moves to the session's
  repository of the same name when that is a `__linux__/<distro>/latest`
  one, and `setup()` records it in `renv.lock`. A dated snapshot, or any
  other mirror, is left alone.
