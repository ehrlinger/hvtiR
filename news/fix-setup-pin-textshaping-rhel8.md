* `setup()` on Linux with a system harfbuzz older than 2.5.0, such as RHEL 8's
  1.7.5, installs `ragg` 1.3.3 and `textshaping` 0.4.1 into the study library
  before the family, and says so (#234). textshaping 1.1.0 does not compile
  against that harfbuzz (r-lib/textshaping#85), and current `ragg` needs it,
  so the install failed until the pair was pinned by hand. It pins only a
  study that has neither package, installed or in its lockfile; otherwise it
  changes nothing and prints the `renv::install()` call that pins them.
