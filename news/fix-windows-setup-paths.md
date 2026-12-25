* The `setup()` rerun tests pass on Windows. They expected the study root
  exactly as written, `/studies/demo`, but `setup()` makes it absolute before
  the fresh R gets it, and on Windows that adds the current drive. The test of
  relative paths built its expected path from the long form of the working
  directory, while a folder that does not exist yet keeps the 8.3 short form
  (`RUNNER~1`) when normalized. Both now build the expected path the way
  `setup()` does. `setup()` itself is unchanged.
