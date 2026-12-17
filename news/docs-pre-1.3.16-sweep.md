* The README, the hvtiR vignette and "Start here" no longer say hvtiR never installs into your personal library: they
  name `personal = TRUE`, which the refusal outside a project now names too, and say it installs into the first library
  on `.libPaths()`, for package development and never for study work.
  They also say the default needs an active renv project library, and that the refusal names the `.Rproj` to open or,
  for a study with no renv library yet, `hvtiR::setup()`.
