* `setup()` from inside a project, when it updates the fresh R's older
  `hvtiR`, now installs into the user library, created if need be, when that
  R's first library is the site or system library or not writable. When the
  update works but GitHub `main` is still older than the session's
  development build, it says so instead of reporting a failed update.
* A failed `ragg`/`textshaping` pin, or a failed raise of a suggested
  package, clears only pak's own `_cache` staging folder, so the snapshot
  still runs; `setup()` is quiet about the pin once the study holds the
  pinned pair.
