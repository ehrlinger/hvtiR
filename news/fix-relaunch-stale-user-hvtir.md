* `setup()` run from inside a project no longer relaunches itself in a fresh R
  whose `hvtiR`, read from the user library, is older than the session's. It
  stops instead, naming both versions and how to update the user library's
  copy. The older `setup()` could reject an argument the newer one passes,
  which failed with an opaque `unused argument (workspace_prefs = FALSE)` from
  `hvtiRutilities::study_setup()`.
