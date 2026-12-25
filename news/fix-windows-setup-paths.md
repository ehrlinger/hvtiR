* The `setup()` rerun tests pass on Windows. They expected the study root
  exactly as written, `/studies/demo`, but `setup()` makes it absolute before
  the fresh R gets it, and on Windows that adds the drive of the working
  directory. The test of relative paths compared spellings, while
  `normalizePath()` leaves the 8.3 short form of the working directory
  (`RUNNER~1`) in a path that does not exist yet; it now checks the folder each
  path points to. `setup()` itself is unchanged.
