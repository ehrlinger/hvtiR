# Splitting a study folder

A study folder sometimes grows a second project. A follow-on analysis
starts in the folder of the paper it grew out of, because it reads the
same data and the same people work on both. Then it gets a Study Tracker
(ST) project of its own, and the folder now holds two studies.

The family assumes one folder per ST. `_study.yml` holds one
`study_tracker_id`, so every checkpoint recorded in the folder is filed
under that ID, whichever project it belongs to. A submission checkpoint
for the second project lands in the first project’s history. The fix is
a parent folder with one subfolder per ST:

    <parent>/
      <legacy work, no longer a study>
      <kept>/      ST <kept-id>: the existing study, moved down one level
      <new>/       ST <new-id>: set up fresh

This page is the procedure. How it ends depends on one question: does
the study already have a checkpoint remote? Look in `_study.yml`. A
study with one has a URL under `checkpoint: remote:`, and its
checkpoints have been leaving the folder for a repository in
`CORR_STUDIES`. Steps 1 to 7 are the same either way; step 8, the
checkpoint record, is different, and the two cases are at the end.

Everything here runs on the lri servers, never from a Mac over the SMB
mount. The move script’s safety checks look for running processes, and
they can only see the server’s from the server.

## The rules that shape the procedure

**Each subfolder is a full study with its own copy of the data.** A
dataset shared between the two was tried once. Data corrections made it
untenable: a fix for one study changed the other’s results under it.

**One subfolder keeps the existing study; the other is set up new.** The
one whose ID `_study.yml` already names keeps everything setup and renv
manage at the root: `_study.yml`, `DESCRIPTION`, `manifest.yaml`,
`renv.lock`, `renv/`, `.Rprofile`, `.Renviron`, `.renvignore`,
`_quarto.yml`, `.hvti/` (the study’s ID key), `.checkpoint/` (the
checkpoint history), `.quarto/`, and the `.Rproj` file, renamed for the
subfolder.

**The parent keeps the legacy work** and stops being an renv project.

**Results do not move between studies; rerun them.** Template results
label patients by ID digests made with the study’s own key,
`.hvti/id_key`. The new study gets a different key, so a result moved
across matches no one there, and one study cannot read a patient set
saved by another.

## 1. Inventory and decide

- List which jobs, result sets and datasets belong to which ST. Legacy
  jobs from other analysts may be in the folder too; ask them which of
  theirs join a subfolder.
- Decide which ST keeps the existing study. Normally that is the one
  `_study.yml` names.
- Read `.checkpoint/log.yml` and note any checkpoint that belongs to the
  other ST. Every entry is filed under the folder’s one ID, so judge by
  its kind, date and note. Each one is dealt with in step 8.

## 2. Write the move script, dry run first

Write the move as a shell script that only prints what it would do, and
applies it only when asked (`APPLY=1`). Before it moves anything it
should stop when:

- `_study.yml` does not name the ID you expect to keep;
- a target subfolder exists and is not empty;
- a process is running against the study (`pgrep -f <root>`);
- `.checkpoint/lock` exists, so a checkpoint is being recorded.

Then the script:

- **moves** the files setup and renv manage (the list above), the kept
  ST’s jobs, their run files, the `_archive/` upgrade backups and the
  kept ST’s result sets into `<kept>/`;
- **moves** the new ST’s jobs into `<new>/`, leaving their run files and
  results behind (they are rerun there, see the rules above);
- **copies** the data each subfolder reads, including the study’s main
  dataset (the one registered under `built:`), not only the named ones;
- **copies** `.gitignore`.

Test the script on a mock tree in a temporary directory before you point
it at the study. Then read the dry run on the real folder, and apply.

## 3. Reopen the kept study

Restart R from the kept subfolder’s `.Rproj`. A session opened before
the move still points at the old library path and warns. Then:

``` r

hvtiRutilities::study_status()
```

The manifest should verify every dataset by checksum, and the
checkpoints should be listed as before.

## 4. Set up the new study

Close any open project first.
[`setup()`](https://ehrlinger.github.io/hvtiR/reference/setup.md)
relaunches itself in a fresh R outside the project, and that R loads
hvtiR from your user or site library, not the study’s. If the copy there
is older than the one in your session,
[`setup()`](https://ehrlinger.github.io/hvtiR/reference/setup.md)
updates it there first, through the same R. It stops and names both
versions only when that update fails, or when a library ahead of yours
on that R’s path, such as one `R_LIBS` names, still holds an older copy.

Then set up the new subfolder:

``` r
hvtiR::setup(
  study = "<ST title>",
  study_tracker_id = <new-id>L,
  root = "<parent>/<new>",
  adopt = TRUE
)
```

`adopt = TRUE` keeps the files the move script copied in and adds only
what is missing. [Start
here](https://ehrlinger.github.io/hvtiR/articles/start-here.md) covers
what [`setup()`](https://ehrlinger.github.io/hvtiR/reference/setup.md)
does.

Jobs that came over from the old folder were not added with `add_job()`,
so the new study does not have their provenance hooks yet. Install them,
and keep the `_quarto.yml` this creates; every template job needs it:

``` r

hvtiRtemplates::install_provenance_hooks("<parent>/<new>")
```

Register the data. Pass `root`, or the calls act on whichever study the
session is in (or stop outside one). The study’s main dataset is
required even when every job reads a named one:

``` r

new <- "<parent>/<new>"
hvtiRutilities::register_data("built.sas7bdat", root = new)
hvtiRutilities::register_data("<file>", dataset = "<name>", role = "named",
                              root = new)
```

If `run_job()` then refuses because a package is installed but not
locked (a recommended package such as `cluster` is the usual one), run
the
[`renv::record()`](https://rstudio.github.io/renv/reference/record.html)
line its message prints.

## 5. Packages in the kept study

The kept study’s `DESCRIPTION` still declares every package the combined
folder used. Either trim it to what the subfolder’s jobs use, or install
the full list one package at a time and collect the failures, with a
[`tryCatch()`](https://rdrr.io/r/base/conditions.html) around each
[`renv::install()`](https://rstudio.github.io/renv/reference/install.html).
Expect failures for:

- packages archived on CRAN;
- private packages;
- packages that need system libraries lri does not have (sf, s2 and
  units need GDAL, GEOS, PROJ and udunits).

Never run `renv::snapshot(force = TRUE)`, and never
`renv::snapshot(packages = )`; the second replaces the whole lockfile
with the packages you name. Install whatever the snapshot reports as
missing, then run a plain `renv::snapshot(prompt = FALSE)`. [A study’s
package
environment](https://ehrlinger.github.io/hvtiR/articles/study-environment.md)
has the rest of the day-to-day renv work.

## 6. Outside the folders

- Point each ST’s data path in Study Tracker at its subfolder.
- Tell collaborators the new layout, and which subfolder each of them
  works in.

## 7. Running jobs afterward

A study renders one job at a time, so a chain of jobs runs in order:
start each with `run_job(path, final = TRUE)` and wait for
`job_status(path)` to report it finished before you start the next. Two
studies can render at the same time.

Old run files and `provenance.json` hold absolute paths to the old
location. Delete them along with any results that did not move.

## 8. Fix the checkpoint record

Each study’s checkpoint history is a git repository in
`.checkpoint/repo`, inside the folder. It moved with the kept study. The
new study’s history starts empty, at the split.

### Before the study has a checkpoint remote

Nothing has left the folder yet, so the split is a local move and the
history can still be corrected.

**Withdraw any checkpoint recorded under the wrong ST**, in the study
that holds it:

``` r

hvtiRutilities::study_checkpoint_withdraw(
  "<checkpoint_id>",
  reason = "recorded in ST<kept-id>, belongs to ST<new-id>",
  root = "<parent>/<kept>"
)
```

The `checkpoint_id` is the one `.checkpoint/log.yml` shows. The function
keeps the outbox entry, marked `state: withdrawn` with the reason, so
neither `study_checkpoint_push()` nor Study Tracker delivery ever sends
it. It deletes the entry’s local tag and takes its snapshot commit off
the history, replaying any later checkpoints onto the commit before it.
The reason is stored and leaves the folder with the outbox, so keep
patient information out of it. At the time of writing,
`study_checkpoint_withdraw()` is on hvtiRutilities `main` and not yet in
a tagged release.

Study Tracker delivery does not wait for a remote. If the misfiled
entry’s Study Tracker delivery already reads `delivered`, the function
stops, and the last part of the next section applies.

**Record the checkpoint again in the right study**, the new one, with
the same kind and the date the event happened:

``` r

hvtiRutilities::study_checkpoint(
  "<kind>",
  occurred_at = as.Date("<YYYY-MM-DD>"),
  note = "Recorded again after the split; files as copied at the split",
  root = "<parent>/<new>"
)
```

Say in the `note` that the snapshot holds the files as copied at the
split, not as they were on that date. The new study’s history starts at
the split, so there is no earlier state to snapshot.

**In the kept study, mention the split in the next checkpoint’s
`note`.** Each snapshot holds the whole study as it was, and the last
one held the whole old folder. The next one records every file that
moved to the parent or the new study as deleted, and the note is how a
reader of the history learns why.

### After the study has a checkpoint remote

Once `_study.yml` names a remote, `study_checkpoint()` pushes each
checkpoint as it records it, and the repository in `CORR_STUDIES` keeps
everything pushed to it. That history is append-only: force pushes are
denied, and a pushed tag is never moved. So the split goes differently.

**The kept study keeps its repository and its history.** Its
`_study.yml` moved with it and still names the same remote. Mention the
split in the next checkpoint’s `note`, as above; here it matters more,
because that checkpoint’s snapshot, showing every moved-out file as
deleted, is pushed to a history that cannot be rewritten.

**The new study gets a repository of its own, and its history starts at
the split.**
[`setup()`](https://ehrlinger.github.io/hvtiR/reference/setup.md) does
not create one. The new study’s checkpoints stay local until the
institution’s tooling connects it to a repository named for the new ST.
The pushed history of the old folder stays with the kept study, and none
of it can be carried across.

**A misfiled checkpoint that has not been delivered can still be
withdrawn.** `study_checkpoint_withdraw()` fetches the remote first, and
it withdraws an entry whose git and Study Tracker deliveries are both
still pending (a push that failed, for example) as long as the remote
does not hold its commit. Then record it again in the new study, as
above.

**A checkpoint already delivered under the wrong ST cannot be withdrawn,
and there is no way yet to correct it.** `study_checkpoint_withdraw()`
stops on an entry whose git or Study Tracker delivery is `delivered`,
and that is by design: the remote’s history is append-only and its tags
never move. Moving or annotating a delivered checkpoint is not
supported. Do not try to rewrite `.checkpoint/repo` or
`.checkpoint/log.yml` by hand. Leave the entry as it is, record the
checkpoint again in the right study if it needs to be there, and contact
the maintainer of hvtiRutilities and the institution’s checkpoint
tooling, John Ehrlinger, so the misfiled checkpoint is on record.

## Common problems

**[`setup()`](https://ehrlinger.github.io/hvtiR/reference/setup.md)
fails with `unused argument (workspace_prefs = FALSE)`.** Your session’s
hvtiR is too old to have the check described in step 4, and the fresh R
it launched loaded an older one still. Update the copy in your session
with `renv::install("ehrlinger/hvtiR")`, restart R and run
[`setup()`](https://ehrlinger.github.io/hvtiR/reference/setup.md) again;
from then on
[`setup()`](https://ehrlinger.github.io/hvtiR/reference/setup.md)
updates the fresh R’s copy itself. Running `pak::pak("ehrlinger/hvtiR")`
from a shell can go through a site `Rscript` wrapper to another R, and
the copy the check reads stays old.

**`textshaping` does not compile on lri.** Version 1.1.0 does not build
against RHEL 8’s harfbuzz
([r-lib/textshaping#85](https://github.com/r-lib/textshaping/issues/85)).
[`setup()`](https://ehrlinger.github.io/hvtiR/reference/setup.md),
[`install()`](https://ehrlinger.github.io/hvtiR/reference/install.md)
and [`update()`](https://ehrlinger.github.io/hvtiR/reference/update.md)
pin `ragg` 1.3.3 and `textshaping` 0.4.1 themselves when the study has
neither. A study that already has or locks one is left alone; pin the
pair by hand, together, because current `ragg` needs a newer
`textshaping`, then run the command again:

``` r

root <- "<parent>/<new>"
lib <- renv::paths$library(project = root)
renv::install(c("ragg@1.3.3", "textshaping@0.4.1"), library = lib, project = root)
```

**A moved result matches no patients.** It was made with the old study’s
ID key. Rerun the job in the study it now belongs to.
