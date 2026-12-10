* `setup()` run from inside a project now updates the user library's older
  `hvtiR` itself, through the same R and library paths its check uses, then
  reruns outside the project (#232). It stops only if that update fails, and
  then gives a command that installs into the library the check reads. The
  old advice, `pak::pak("ehrlinger/hvtiR")` "outside any project", sent the
  install to the study library or, through a site `Rscript` wrapper, to
  another R.
