* Documentation brought up to date with this release: the README, the
  "hvtiR" vignette and `install()`'s internal notes now say that
  `hvtiRtemplates` imports `TemporalHazard (>= 1.4.1)` from 1.7.6, as
  `hvtiRlifetables` imports `TemporalHazard (>= 1.2.0)`, so a CRAN downgrade
  can stop either from loading. The "Split a study" vignette says that
  `install()` and `update()` now pin `ragg` and `textshaping` on lri as
  `setup()` does.
