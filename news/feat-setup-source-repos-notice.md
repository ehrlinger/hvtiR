* `setup()` on Linux warns before installing when no repository serves Linux
  binaries (no `__linux__/<distro>/` URL), since every package then compiles
  from source: arrow took 28 minutes on a server, and a package whose system
  libraries are missing fails. It names where the binary URL belongs.
* When `setup()` stops because installing unmet requirements failed, the
  message now says why the install stopped and where the full output was
  saved, instead of only that some are "still unmet".
