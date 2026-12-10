# CLAUDE.md

## State

Working. The whole tool is one executable file, `demoreel`: Python 3, no build
step, no dependency manifest. README § Install lists what it needs, and
`demoreel check` reports what is missing.

`ROADMAP.md` is generated from the roadmap store. Do not hand-edit it — use the
roadmap verbs, or the next write reverts your edit.

`README.md` is the design contract; `docs/specs/` holds the specs written
beside it. This file and `.claude/rules/` hold the parts a session is most likely to break by accident.

Verify a change by running `./ci.sh`. Among its steps: the linter, a parse, a
check that every flag `README.md` documents is one the tool accepts, and a
smoke recording that samples a frame and fails if the app never reached the
picture. It is the same script CI runs, and it runs before a push. Add a check
there, never to the workflow. `./ci.sh --docs` is the documentation-only
subset, which a documentation-only push selects. `./ci.sh --finishing` runs
only the finishing commands' checks, which need no display; it is for working
on them, and the full gate runs them too. `./ci.sh --release-chain` runs only
the checks of tab completion, an install from source that fails part way, the
release tag, the OBS scripts, attaching files and `.githooks/pre-push`, against
stand-ins and scratch repositories, so nothing can reach a real remote. The full gate runs them too. A workflow runs only on
GitHub, so keep its logic in `ci.sh`, where those checks can reach it.

To read a gate's saved output, such as a `cc-job` log, run `./ci.sh --summary
<log>` rather than reading the log. It prints the slowest steps, the steps
that skipped and, on a failure, only the step that failed.


More gate modes (`--perf`, `--add-message`, `--option-places`, the Ubuntu
copy, `--packages`) are in `.claude/rules/gate.md`.

## What this tool is

One command that records a video of a GUI app running on a **private virtual X
display** (`Xvfb`), so the user's real desktop never appears in frame. Pipeline:
start `Xvfb` → launch the caller's app on it → wait for the window and size it
to the frame → record with `ffmpeg` (`wf-recorder` on `--gpu`) → optionally
replay scripted `xdotool` actions → tear everything down. The actions run while
the recorder is attached, or they are not in the video.

The virtual display is not an implementation detail, it is the reason the tool
exists. Recording the real screen catches private windows and catches KWin's
Magnifier lens, which the user cannot turn off because it is what makes the
screen readable.

It also finishes a recording: `edit` makes a film from a plain-text script of
scenes, `trim`, `caption`, `join` and `card` are one-scene shortcuts over the
same renderer, and `motion`, `poster`, `thumbnail` and `sheet` read a video
without changing it.
These work on files. They start no display and take no run name.

## Non-negotiable requirements

Any change that breaks one of these is wrong, even if it makes the tool simpler:

- **Callable from any Claude Code session, in any project.** Absolute paths;
  nothing the tool needs is found relative to the caller's working directory;
  nothing about any specific app hardcoded — the caller passes the command to
  run. Paths the caller passes are the deliberate exception: a relative `-o` or
  `--app-log` resolves against their directory, and an `-o`-less run writes its
  file there.
- **Concurrency-safe.** Two sessions may record simultaneously. `Xvfb
  -displayfd` picks the display number and reports it back, so there is no gap
  between "looks free" and "is ours" for a second run to lose. Never replace
  this with a scan for a free number, and never hardcode `:99`. The `--gpu`
  backend keeps the same property twice over: Xwayland reports its number
  through its own `-displayfd`, and `cage` picks its own Wayland socket name,
  which demoreel reads back from the environment `cage` gives its child. Never
  pass either one a name or number chosen in advance. The display number is
  only half of it: every
  file a run writes under the state directory is keyed off `--name`, which
  defaults to `default`. A run holds an `flock` on `<name>.lock` for its whole
  life (`claim_name`), and that lock — not the state file — is the duplicate
  check. Checking the state file and writing it later let two runs started
  together both record, one of them unreachable by `demoreel stop`
  (DEMO-0011). Never replace the lock with a check on the state file, never
  unlink the lock file, and never collapse the per-name paths to a fixed
  filename.
- **Non-interactive.** No prompts, no portal dialogs, no "pick a window" step.
  Needing a human click is what made Kooha and OBS unusable here.
- **Cleanup on every exit path, including failure.** A leaked `Xvfb` holds its
  display number and poisons the pool for later runs.

## Scope ceiling

The ceiling is what the tool *does*, not how long it is. Permanently out of
scope: webcam, highlighting the cursor (a ring a script places is on the
list), a daemon, a config file format, plugins, per-app profiles, and recording the real screen. Anything
needing more than "record this app doing these few things, and make that
recording fit to publish" wants OBS and a video editor instead.

**Editing stops at finishing a recording and making a short trailer from
it.** `README.md` § What it will never do holds the list of what editing may
do, and nothing off it is built. Still out: a clip laid over another picture,
except one clip's window over its background; two clips on screen together
outside a transition or a split scene's slices; pan and rotate beyond the list's zoom; animating
a setting over time in general; and anything removed from a video
automatically. An `edit` script is a
list of scenes for one film. It is not a config file: it holds no settings
for demoreel and is read only when named.

**Do not report or reason about the line count.** Judge a change by whether it
earns its place against the list above, and say nothing about length.

**Sound is in scope, and only ever by the caller's choice.** An app's own
sound goes into a video only with `--audio`, and no recorded app's sound
reaches the user's speakers: `docs/specs/DEMO-0106-app-sound.md` is the
contract. A clip's sound kept through the finishing commands, and music under
a film, are `docs/specs/DEMO-0177-film-music.md`.

**There are two display backends and there is not a third.** `Xvfb` has no DRI,
so a GPU app records black on it, and no flag changes that. That is what `--gpu`
exists for, and `Xvfb` remains the default.


## Rules that load with the code

Each file under `.claude/rules/` loads when a session reads the files its
`paths:` line names. Read the one that fits before changing that area:

- `traps.md`: verified environment facts and the traps in the code.
- `gpu-backend.md`: the `--gpu` path.
- `finishing-commands.md`: `edit`, its shortcuts, `motion`, `poster`,
  `thumbnail` and `sheet`.
- `flatpak.md`: recording a Flatpak, and the README recipe.
- `gate.md`: the gate's other modes and the package build.

## Rule history

This file states what is true now and what a breach looks like. The dated
decisions behind a rule, the wording a rule replaced, and the argument that
settled one are in [`docs/history/claude-md.md`](docs/history/claude-md.md).
Read it to question a rule; you do not need it to follow one.
