# Contributing to demoreel

Thank you for helping. This file says how to report a bug or send a fix, how to
help with the translations, and how to test the packages.

## Bugs and fixes

**Report a bug** by opening an issue at
<https://github.com/milnet01/demoreel/issues>. Say what you ran, what it printed
and what `demoreel check` prints. Report a security problem privately instead, as
[SECURITY.md](SECURITY.md#reporting-a-vulnerability) says.

**Send a fix** as a pull request against `main`. For anything larger than a small
fix, open an issue first:
[README § What it will never do](README.md#what-it-will-never-do) lists what will
not be added. Run `./ci.sh` before you send it.
[README § Checks](README.md#checks) says what it needs installed. GitHub runs the
checks on it again. It is merged once they pass and the maintainer approves it.

## Translations

demoreel's messages and `--help` are translated. Every translation started
as a draft, written without a native speaker. README.md § Languages lists
each language and whether it is still a draft.

A draft says so: `--help` ends with a line saying the translation has not
yet been checked by a native speaker.

### Where they live

Each language is one file in [`po/`](po/), named by its language code:
`po/de.po` for German, `po/pt_BR.po` for Brazilian Portuguese. Each
message appears in it as the English (`msgid`) followed by its translation
(`msgstr`). Any text editor opens it, and so do translation tools such as
Poedit.

Each language also has a quick-start page,
`docs/quickstart/<code>.md`: README's install steps and first recording,
translated. It is edited by hand, not made from the `.po` file. Use the same
words for the same things as the `.po` file does. In its code blocks only the
lines starting with `#` are translated; the commands must stay exactly as
README has them, or the checks fail.

[`docs/translation-review-notes.md`](docs/translation-review-notes.md) lists
what to check in every language. Start there. Where a
placeholder's content is not obvious, the template
[`po/demoreel.pot`](po/demoreel.pot) says what it holds, in a
`#. translators:` line above the message.

### Seeing your language in use

In your clone, run its own copy of demoreel, `./demoreel`, with your language
chosen. An installed `demoreel` reads the translations it was installed with, not
your edits.

```
LANGUAGE=de LANG=de_DE.UTF-8 ./demoreel --help
LANGUAGE=de LANG=de_DE.UTF-8 ./demoreel trim x.mp4 -o y.mp4
```

Use your own language code in place of `de`. The second command fails on
purpose, to show an error message. If `LC_ALL` is set in your shell, it
wins over both; run `unset LC_ALL` first.

### Suggesting a better wording

Either way works:

- **Open an issue** at <https://github.com/milnet01/demoreel/issues>.
  Quote the English, the current translation, and your wording.
- **Send a pull request** that edits `po/<code>.po`. Run `./ci.sh --docs`
  if you can; the full `./ci.sh` checks the catalogs too.

A translation must keep a few things exactly as the English has them, or
the checks fail and demoreel prints the English instead:

- every placeholder in braces, such as `{output}` (you may move it);
- every command-line flag and every text in backticks, untranslated;
- `%s`, `%(value)r` and similar, in the entries marked
  `#. argparse formats this text with %` (write a percent sign as `%%`
  there);
- each `\n`, and the two spaces after it that indent the next line.

Words a user types into an edit script stay in English too: `clip`,
`card`, `text`, `font`, `band`, `on`, `off`, and the command names.

### Reviewing and confirming a language

A language has one of three states: draft, reviewed or confirmed. A
language is reviewed once the maintainer has put it through a thorough
machine review, and confirmed once a native speaker has read it and says it
is right. A machine review never confirms a language.

To record either:

1. The maintainer runs `./ci.sh --catalog-digest po/<code>.po`. It prints a
   fingerprint of every translation in the file.
2. The header line `X-Demoreel-Review:` becomes
   `X-Demoreel-Review: reviewed <fingerprint>` or
   `X-Demoreel-Review: confirmed <fingerprint>`.
3. README.md § Languages gives the language its new state. On a review,
   the language's section leaves `docs/translation-review-notes.md`.

The last line of `--help` then says a reviewed language was checked by
machine, and says nothing for a confirmed one. If any translation in the
file changes afterwards, the fingerprint no longer matches and the checks
fail. The header then goes back to `draft`, or a new review or confirmation
records a new fingerprint.

## Packages

`packaging/` holds the `.deb`, `.rpm` and Arch package definitions, and
`packaging/install.sh`, which decides where every installed file goes. A file
added to the install goes into `install.sh`, never into one format alone.

To build all three and test each in a clean container of every distro it
targets, you need `podman` and a network connection:

```sh
./ci.sh --packages
```

It builds from the tree as it stands, new files included. Add `--out <folder>`
to keep the files it built. It then runs README § Install from source in a
clean container of each distro, `--uninstall` included.

### Cutting a release

This part and the next are for the maintainer: they need the private signing key
and the `home:milnet` account.

Release tags are signed with `~/.ssh/demoreel-release`, a key kept for that
one job, whose public half is `packaging/release-signers`
(`docs/specs/DEMO-0084-verify-a-download.md`). The clone a release is cut
from signs every annotated tag with it:

```sh
git config gpg.format ssh
git config user.signingkey ~/.ssh/demoreel-release.pub
git config tag.gpgSign true
```

`./ci.sh --signing-check` says whether the next tag will be signed with a
key that file lists. The maintainer's release tool runs it before anything is
bumped (`publish_precheck` in `.claude/bump.json`), and the release workflow
attaches nothing to a release whose tag is unsigned.

A release builds in the images pinned in `packaging/release-images`. Refresh
them first, and commit the file, or the release is built on old packages:

```sh
./ci.sh --release-images
```

Before cutting one, on a quiet machine, check that nothing has grown costly:

```sh
./ci.sh --perf
```

It fails when a command's CPU time or peak memory is over 1.5 times
`docs/perf-baseline.tsv`. Find out why. If the cost is worth it, run
`./ci.sh --perf-baseline` and commit the file. The figures belong to the
machine and ffmpeg the file's header names.

Once the files are attached, check the release as a user would:

```sh
./ci.sh --release-check v<version>
```

It checks the tag against this clone's copy, its signature against the release
file and the key GitHub publishes, then downloads every file and checks each
against `SHA256SUMS` and a build record from the signed commit. It needs `gh`.

### After a release: OBS

The openSUSE Build Service builds each release for every distro version in
`packaging/obs/targets`, and publishes a repository for each. Nothing runs
this for you. Once the release's files are attached, run these on a machine
with `osc` logged in to the `home:milnet` account:

```sh
packaging/obs/obs-submit.sh    # send the release's tarball and the recipes
packaging/obs/obs-status.sh    # wait until every target has built
./ci.sh --obs-check            # install from each repository and test it
```

`obs-submit.sh` refuses when a recipe differs from the release's tag, when the
tarball is not the release's own, when the tag does not pass `--verify-tag`, and
when a file has no build record from the tag's commit, so it needs `gh`.
`--dry-run` stages the files in `build-obs/staged/` and sends nothing. After
editing `targets`, run
`packaging/obs/obs-setup.sh` to update the OBS project.
