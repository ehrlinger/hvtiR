* `setup()` now honours the `>=` and `>` floors in the family's `Suggests`.
  A suggested package the study already has below a member's floor, such as
  a locked boostmtree 2.0.2 under hvtiRtemplates' `boostmtree (>= 2.0.13)`,
  is raised with pak, one package at a time, from the `Remotes` entry of the
  member with the strictest floor, and the move is reported. A package that
  fails to install, or is still below its floor afterwards, is named, and
  the failed install's staging folder is cleared so the snapshot still runs.
  Under `upgrade = FALSE` nothing is raised and `setup()` prints the
  `renv::install()` call that would. A suggested package the study does not
  have is still not installed.
