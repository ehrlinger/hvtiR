# Design records

How `hvtiR` was specified and built.

| File | What it is |
|---|---|
| [2026-08-19-hvtiverse-design.md](2026-08-19-hvtiverse-design.md) | The design spec: what the package does, and why each choice was made over its alternatives. |
| [2026-08-19-hvtiverse-plan.md](2026-08-19-hvtiverse-plan.md) | The implementation plan: ten test-driven tasks, each with the code and tests to write. |
| [2026-09-01-snapshot-restore-design.md](2026-09-01-snapshot-restore-design.md) | **Rejected.** The design spec for `snapshot()` and `restore()`: pinning the family by commit SHA, why not by release, and why `renv` made the whole thing unnecessary. |
| [2026-09-02-issue-templates-design.md](2026-09-02-issue-templates-design.md) | The design spec for the GitHub issue templates: why YAML forms over markdown, why installation and bug reports are separate intakes, and why the member-change form asks for package name and repository as two fields. |
| [2026-10-07-team-review-overview.md](2026-10-07-team-review-overview.md) | Six designs from the 2026-10-07 team training, implemented in `hvtiRutilities`, `hvtiRtemplates` and `hvtiRdatabuild`: interactive runs that say "render the job", registering to a dated parquet with `update_manifest()`, `"built"` as a dataset name, template-first job names, figures saved as PDF and PNG, and ancillary, subset and combined datasets. Start here; it links the six. |
| [2026-10-10-long-data-design.md](2026-10-10-long-data-design.md) | The umbrella for long data across `hvtiRutilities`, `hvtiRtemplates`, `hvtiRbootstrap` and `TemporalHazard`: every read records the patient column and a shape (`patient`, `record`, `interval`, `counting`), templates declare the shapes they accept, and every consumer takes the patient as `id =`. Repeated measures, patient resampling and multiple events each get their own design on top of it. |
| [2026-10-12-family-version-coherence-design.md](2026-10-12-family-version-coherence-design.md) | **Implemented.** Keeping the family coherent across releases: a floor table in the catalog-versions job that fails on an unsatisfiable hard floor between members, a release rule to re-run dependents' CI after a sibling merges, and an integration run in `hvtiR` that installs the family in one `pak` call and tests the members that consume siblings. |
| [2026-10-20-study-environment-setup-design.md](2026-10-20-study-environment-setup-design.md) | **Designed and planned.** `hvtiR::setup()` makes a study environment right instead of naming fixes: cleanup before renv, renv in explicit mode from a study `DESCRIPTION`, restore-never-upgrade for an existing lockfile, and on-demand installs in `hvtiRutilities` and `add_job()`. From the 2026-10-19 biostatistics training. |
| [2026-10-20-study-environment-setup-plan.md](2026-10-20-study-environment-setup-plan.md) | The implementation plan for the design above: sixteen tasks across `hvtiRtemplates`, `hvtiRdatabuild`, `hvtiRutilities` and `hvtiR`, in release order, starting with a renv spike. |
| [2026-11-05-setup-adopt-project-design.md](2026-11-05-setup-adopt-project-design.md) | **Approved.** Adopting a legacy study from its own RStudio project, the default path: with no `_study.yml` above it, `setup()` offers to adopt the project folder (default No), refuses a subfolder or package, and never adopts non-interactively. |
| [2026-11-05-setup-adopt-project-plan.md](2026-11-05-setup-adopt-project-plan.md) | The implementation plan for the design above: five test-driven tasks in `R/setup.R`, its tests, the README and the study-environment article. |
| [2026-11-05-robust-setup-design.md](2026-11-05-robust-setup-design.md) | **Approved.** A `setup()` that lets people get to work: heal forced pins from the study's mirror (only under `upgrade = TRUE`), degrade optional packages that still fail, record them in `renv/hvtiR-setup.dcf`, finish and open the project; two cleanup stops in `hvtiRutilities::study_setup()` become warnings. |
| [2026-11-05-robust-setup-plan.md](2026-11-05-robust-setup-plan.md) | The implementation plan for the design above: four `hvtiRutilities::study_setup()` tasks (Part A, released first), then nine hvtiR tasks (Part B): a new `R/heal.R`, the wiring into `setup()`, `doctor()`, and John's acceptance run on lri. |
| [2026-10-20-r-universe-scope.md](2026-10-20-r-universe-scope.md) | **Scoping, not decided.** Serving the family from R-universe so studies install it without the GitHub API or personal tokens: setup, the `boostmtree` fork, Linux binaries, version retention and what it means for `renv::restore()`, and the alternatives (internal PPM, drat). |
| [hvtiRutilities: 2026-12-01-submission-reproducibility-design.md](https://github.com/ehrlinger/hvtiRutilities/blob/main/dev/specs/2026-12-01-submission-reproducibility-design.md) | **Approved 2026-12-01, not built; lives in hvtiRutilities.** Reproducible at submission: verify that the manuscript's outputs came from the checkpointed code, packages and data, then freeze them. hvtiR's share is section 4.3: `update()`, `install()` and `setup(upgrade = TRUE)` stop in a frozen study, and `doctor()` reports lockfile and manifest drift. |

The 2026-08-19 pair records the v1.0.0 build. Later records cover changes made
on top of it, and a design that reverses an earlier decision says so in its
header. They are kept because the reasoning behind the design is harder to
recover than the code. They are not user documentation -- start with the README
or `vignette("hvtiR")` for that.

They live under `dev/specs/` because that is where the portfolio house style puts
development records, and `-design` / `-plan` carries the distinction rather than a
subdirectory. They are emphatically not under `docs/`, which belongs to pkgdown:
pkgdown refuses to build into a directory it did not create, so anything of ours
in `docs/` breaks the site build.
