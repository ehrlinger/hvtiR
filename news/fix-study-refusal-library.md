* Outside a study, the refusal from `install()` and `update()`, the `status()` and `doctor()` line, and the
  `install()` help no longer call the session's library "your personal library". They name it as the first library on
  `.libPaths()`, which can be a shared one.
