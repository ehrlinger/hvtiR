* `install()` and `update()` install `ragg` 1.3.3 and `textshaping` 0.4.1
  before the family on Linux with a system harfbuzz older than 2.5.0, such
  as RHEL 8's 1.7.5, as `setup()` has since 1.3.14. Until now only `setup()`
  pinned them, so `install()` in a study on lri tried to compile
  `textshaping` 1.1.0 and failed (r-lib/textshaping#85). A study that
  already has or locks either package keeps it; the message then names the
  `renv::install()` call that pins them and the command to run again.
