* `setup()` no longer rewrites your RStudio preferences unless you ask: `workspace_prefs` now defaults to `FALSE`.
  Those preferences are global, so `TRUE` turns off `.RData` restore and save in every project you open that does not
  set its own: an `.Rproj` saying `Yes` or `No` overrides them. Pass `workspace_prefs = TRUE` to keep the old behaviour.
  The rerun command `setup()` offers when it stops always names `workspace_prefs`, so an older hvtiR running it keeps
  your choice.
