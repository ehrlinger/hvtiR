* `setup()` no longer rewrites your RStudio preferences unless you ask: `workspace_prefs` now defaults to `FALSE`.
  Those preferences are global, so `TRUE` turns off `.RData` restore and save in every project you open, not only the
  study's. Pass `workspace_prefs = TRUE` to keep the old behaviour.
