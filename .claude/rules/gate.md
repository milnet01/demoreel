---
paths:
  - "demoreel"
  - "ci.sh"
  - "packaging/**"
  - ".github/**"
  - ".githooks/**"
  - "po/**"
  - "docs/perf-baseline.tsv"
---
# The gate: other modes and the packages

`./ci.sh --finishing fin_s60` makes the shared inputs and runs the one
finishing check named `fin_s60`. Use a function name from the `fin_step`
registrations in `ci.sh`. An unknown name exits 2 and suggests close names.

`./ci.sh --step "a held key"` runs one check by its full title or a unique
part of it, including finishing checks. A full title wins. An unknown or
ambiguous title exits 2 and lists suggestions or matches. If a step needs
earlier setup, put `# needs NAME` below its title and mark the shared lines
with `# setup NAME` and `# end setup`. List multiple names in execution order.

`./ci.sh --obs-check` checks the published OBS repositories and reports one
queue task for each target in `packaging/obs/targets`.

`./ci.sh --option-places OPTION COMMAND...` lists every file that must name an
option of those commands, each present or missing.

`./ci.sh --perf` measures what each command costs and fails on CPU time or peak
memory over 1.5 times `docs/perf-baseline.tsv`. Wall time is recorded, not
judged. Run it by hand before a release: it takes minutes, refuses a load of 10
or more, and the gate does not run it. `./ci.sh --perf-baseline` replaces the
figures. They belong to the machine and ffmpeg the file's header names. Peak
memory is the largest single process, not the sum.

To give a new message its drafts in every language, run `./ci.sh
--add-message DRAFTS.json` after `./ci.sh --pot`. It checks each language
with `msgfmt -c` and the gate's catalog checks, and names the ones that fail.
It writes `po/` only when all pass. The file's shape is in the comment above
it in `ci.sh`.

The full gate also runs itself again in a local `ubuntu:24.04` image
built from the same package list the workflow installs (`./ci.sh
--ci-packages`), so a difference in GitHub's older packages fails here first.
It has the four cores and 16 GB of memory of GitHub's runner.
With eight cores or more that copy starts with the gate, on the last four,
and is read before the packages step, never beside it (DEMO-0282).
`./ci.sh --parity-build` builds the image; a changed package list or ruff
version changes its tag and asks for a rebuild. Without it the Ubuntu step is
skipped. That is not a pass. A part of a check that could not run on this
machine, this step included, is counted on the gate's last line, and `./ci.sh
--summary` lists each one. GitHub's packages move
weekly and the image does not, so the step prints a note once the image is two
weeks old; rebuild then.

`packaging/` builds the `.deb`, the `.rpm` and the Arch package, and
`packaging/install.sh` alone decides where an installed file goes.
`./ci.sh --packages` builds all three and installs each in a clean container of
every distro it targets (`docs/specs/DEMO-0068-linux-packages.md`), then runs
README § Install from source in each (DEMO-0072). The full
gate runs it where `podman` is; GitHub runs it in its own job, and
`release.yml` runs it again to attach the files to a published release, in the
images `packaging/release-images` pins (`./ci.sh --release-images` refreshes it).
After the build wave its containers mount the files read-only.

The gate records on `--gpu` and on a real Flatpak as well, but only where
the machine has what those steps need — both skip on GitHub, so CI still covers
`Xvfb` alone. Touching the `--gpu` path still means looking at a frame:
`--gpu -- vkcube` is the cheap case, and it should show a shaded cube rather
than a flat colour. A valid file proves nothing on its own, and the automatic
check only knows flat from not-flat — a garbled picture passes it.
