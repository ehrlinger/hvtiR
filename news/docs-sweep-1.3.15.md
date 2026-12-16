* Documentation brought up to date with this release. The README and the
  "hvtiR" vignette now say that `hvtiRtemplates` imports
  `TemporalHazard (>= 1.4.1)` from 1.7.6, as `hvtiRlifetables` imports
  `TemporalHazard (>= 1.2.0)`, and that it is `install.packages()` from CRAN,
  not `update.packages()`, that can replace a GitHub installation with an
  older release. The help for `install()` and `update()`, and the "Split a
  study" vignette, now say that both pin `ragg` and `textshaping` on an old
  system harfbuzz, such as lri's, as `setup()` does.
