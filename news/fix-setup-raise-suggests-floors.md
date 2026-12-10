* `setup()` now honours the version floors in the family's `Suggests`. A
  suggested package the study already has below a member's floor, such as a
  locked boostmtree 2.0.2 under hvtiRtemplates' `boostmtree (>= 2.0.13)`, is
  raised with pak, from the member's own `Remotes` entry, and the move is
  reported. Under `upgrade = FALSE` it is left as it is and `setup()` prints
  the `renv::install()` call that raises it. A suggested package the study
  does not have is still not installed.
