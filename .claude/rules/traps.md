---
paths:
  - "demoreel"
  - "ci.sh"
---
# Environment facts and traps

`demoreel window` needs PySide6, and nothing else does:
`cmd_window` imports it, and only it (`docs/specs/DEMO-0086-recording-window.md`).

## Verified environment facts

Checked by running them on this machine — do not re-derive, but do re-verify if
something behaves unexpectedly:

- `Xvfb`, `xdotool`, `wmctrl`, `ffmpeg` and `xvfb-run` are installed. demoreel
  does not use `xvfb-run`: it starts `Xvfb` itself, with `-displayfd`.
- `Xvfb :99 -screen 0 1600x1000x24` starts; `xdotool getdisplaygeometry` against
  it returns `1600 1000`.
- `xdotool` is reliable *inside* Xvfb. The common warning that it fails under
  Wayland applies to the user's real session, not to a virtual X display where
  every client is an X client.
- `/run/user/1000/wayland-0` exists on this session, and that is what makes
  unsetting `WAYLAND_DISPLAY` useless — see the trap below. Measured with GTK4:
  inherited → no window on Xvfb; unset → no window on Xvfb; set to an
  unresolvable name → window appears. Measured 2026-10-22, set empty → window
  appears for GTK3, GTK4, Qt, SDL (`ffplay`), a winit app, a Flatpak with and
  without `--nosocket=wayland`, and `vkcube` and `glxgears` on `--gpu`.
  `strace` shows libwayland then connecting to `/run/user/1000/`, which
  refuses.
- An empty 1280x800 Xvfb is 99.994% one grey level; a 200x100 window drops that
  to 98%. That gap is what the blank-recording check is calibrated against.
- **demoreel's process name is `python3`, not `demoreel`.** It is a script run
  through its shebang, so the kernel takes the name from the interpreter.
  `pgrep -x demoreel` therefore matches nothing and always reports success,
  whatever is running. Checking for a leaked run means the Xvfb it started, or
  the pid the caller already holds. Not its state file: every run leaves that
  behind, so `stop` can read how the run ended.
- `-a` actions reach the app on the `--gpu` path as well as under Xvfb —
  measured with a click and a keystroke against `gtk4-demo` on the compositor,
  both landing. No auth or DISPLAY difference for xdotool beyond the run's env,
  which it already gets.

## Traps

- **The app's private sound output needs two variables, `PULSE_SINK` and
  `PIPEWIRE_NODE`, never one.** With `PULSE_SINK` alone, an ALSA app (`aplay`)
  goes through PipeWire's ALSA plugin to the user's speakers, and so does a
  native PipeWire app. Measured: dropping `PIPEWIRE_NODE` sent two of the
  gate's three tones to the real output. Do not "tidy" `Sound.env` down to
  one. A probe that plays sound outside demoreel needs both too.

- **`WAYLAND_DISPLAY` is set empty, not unset and not to a made-up name,
  and that is not a stylistic choice.** `wl_display_connect(NULL)`
  falls back to the hardcoded `$XDG_RUNTIME_DIR/wayland-0` when the variable is
  absent, so `env.pop()` sends the app straight to the user's real compositor;
  `Xvfb` then records black, `ffmpeg` exits 0 and every signal says success.
  An empty value is not absent to libwayland: the connection fails, and the
  toolkit falls back to X11. A made-up name does that too, but winit reads any
  non-empty value as "use Wayland" and never falls back, so it stopped every
  winit app at start (DEMO-0281). An inherited `WAYLAND_SOCKET` is removed
  from every process demoreel starts: libwayland reads it ahead of
  `WAYLAND_DISPLAY`, and winit when that is empty. With it set, a winit app
  aborted at start under the empty value, and `record --gpu` failed before
  recording (measured 2026-10-22). Do not "tidy" `WAYLAND_DISPLAY` back to a `pop()` or to a
  name. Do not neutralise `XDG_RUNTIME_DIR` instead: that variable also
  carries the D-Bus and PipeWire socket paths.
  Do not reach for `QT_QPA_PLATFORM=xcb` — same objection as in
  `flatpak.md`, it is Qt-only.
- **The app's session D-Bus is the run's own, and its system bus leads
  nowhere, unless `--desktop-bus`** (DEMO-0371). A KDE file dialog listed the
  user's real drives. They come from UDisks on the *system* bus: under a
  private session bus alone, `dbus-run-session` included, every drive still
  showed (measured 2026-12-07). So `DBUS_SYSTEM_BUS_ADDRESS` names a socket
  nothing makes. Do not unset it instead: a client then goes to the system
  bus's usual socket.
- **The private session bus is a `dbus-daemon` demoreel starts, not
  `dbus-run-session` around the app.** The wrapper would take the app's pid,
  turn a missing command from an `OSError` into exit 1, and run a script with
  no shebang through `sh`. The daemon gets the app's environment, so a
  service it starts draws on the private display, cannot reach the system bus
  either, and carries the run's `XAUTHORITY` for `end_strays`. Do not add
  `--systemd-activation`: that starts services in the user's real session.
- **The app is told `XDG_SESSION_TYPE=x11`, and that is what lets a Chromium
  or Electron app start.** Chromium picks Wayland when the inherited value is
  `wayland`, then exits when it cannot connect instead of falling back: a
  Brave Flatpak stopped at start with "Failed to initialize Wayland platform"
  (DEMO-0283). The value is true on both backends, since the app's display is
  X11 on each. Do not drop it as redundant beside the empty
  `WAYLAND_DISPLAY`, and do not swap it for `--ozone-platform=x11`, which is
  per-app knowledge.
- **stdout carries the finished path and nothing else.** The app's own output
  goes to our stderr, or to `--app-log`, never to stdout — a caller writing
  `out=$(demoreel record ...)` collects whatever the app printed otherwise.
  `subprocess.Popen` inherits the parent's stdout unless told not to, so the
  way to reintroduce the bug is to drop the `stdout=` argument, not to add
  anything. `record --events` replaces the path with JSON lines, each one
  `emit` writes, and the last of them holds the path: still nothing an app
  can write to. The finishing commands keep the rule: the path alone, and their
  plan on stderr. `motion` writes no file, so its report is what it prints on
  stdout.
- **`--settle` and the blank check are the same test**, `display_is_blank`, in
  two roles: a gate before recording and an assertion during and after it. That
  is deliberate — one definition of "nothing is on this display" — and it means
  the threshold and its comparator are written once, as `BLANK_THRESHOLD` and
  `frame_is_flat`, and serve both roles. `ci.sh` imports them rather than
  restating them, so it is not a copy to keep in step. The remaining copies
  are prose: `README.md` and the blank-recording trap below. Move them
  with the definition, or the docs stop describing what the tool does. It also
  sets `--settle`'s honest limit: it waits for any pixel variation, not for the
  app to be ready, so a startup screen with a cursor on it counts as drawn (a
  real `xterm` measures 0.977). Do not tune the threshold for one of the two
  roles alone.
- **A blank recording is an error, deliberately.** One frame is sampled halfway
  through the `-d` countdown and one after it, and the run fails if either is
  more than 99.9% one colour. Blank at halfway means at least half the
  countdown is empty, and the run stops there (DEMO-0008). A `-d 0` run has no
  halfway point. Each sample is skipped when the app has already exited: it
  left an empty display behind, and that video is fine. So is a blank sample
  with the app gone within `CLOSING_GRACE`: its window goes before its process. The check exists
  because the failure it catches is silent: a valid file, exit 0, and nothing
  in the picture. Do not downgrade it to a warning. A sample that fails is a
  third answer, "could not tell", and it fails the run too (`SampleError`).
  Never fold it into "not blank": that is the success path, and it is how the
  guard once passed everything whenever its own measurement broke (DEMO-0033).
- **A single-instance app will not start on the virtual display.** If a copy is
  already running on the real desktop, the new launch hands over to it and exits
  **0** — a successful process that never shows a window. finbreak behaves this
  way (FIBR-0204). The error message must name this, or it reads as a demoreel
  bug. An exit 0 that leaves a process in the app's group is a fork, not a
  hand-over, and the run waits for its window: Kate 23.08 forks so (DEMO-0351).
- **The window to record is the biggest one, and that is deliberate.** An app
  with a modal startup dialog has two windows; picking by search order gets the
  dialog about as often as not, and it then gets stretched to fill the frame
  while the real window sits untouched behind it. finbreak's unlock dialog hit
  exactly this. Do not restore `ids[-1]` — xdotool's output is not ordered by
  id, so it was never even picking the newest window. Do not add a
  `--window-name` filter either: that is per-app configuration wearing a
  different hat, and size separates the two windows without knowing anything
  about the app. The candidates are visible windows with a title under either
  title property (`named_windows`). Do not narrow that back to
  `xdotool search --name .`, which reads only WM_NAME and never finds vkcube
  (DEMO-0043). Do not widen it to every visible window either: that list holds
  a nameless display-sized window that would win on size.
- **No window manager runs on the virtual display**, and none should be added —
  one app needs no WM. So `xdotool windowactivate` is skipped, and
  `fill_frame` sets focus with `windowfocus`, which needs no WM. Do not drop
  it as redundant: GTK and Qt take keys without it, but a winit app ignores
  every `key` and `type` step until it is focused (DEMO-0206). An app whose
  dialogs need stacking or positioning may
  misbehave; the answer would be a minimal WM, not more code here.
- **Every message goes through `tr`, `trn`, `tr_help` or `tr_listed`, and
  never at import time.** The language is chosen in `main()`, so a message translated at
  import is always English, and passes every check that runs in English. The
  gate refuses one (DEMO-0060 INV-15). A message is one or more whole
  sentences; never join translated fragments, because word order differs
  between languages. A command line, a flag name, a path and stdout are never
  translated.
- **No code reads a meaning out of a translated string.** Where a caller needs
  a reason, it gets one from an exception or a return value: `TextUnavailable`
  is how `demoreel check` learns why text cannot be drawn. Splitting a message
  into lines to print each with the prefix is layout, and is fine.
- **`ci.sh` runs under `LC_ALL=C`**, so its English matches pass whatever the
  developer's locale. A step that tests a translation removes it for its own
  runs, with `env -u LC_ALL`, or it passes without testing anything. A changed
  English message also needs `./ci.sh --pot`, or the template step fails.

## Wayland-only apps: the limit of this design

An app that cannot speak X11 at all will not run on `Xvfb`, and
`--nosocket=wayland` breaks it rather than redirecting it. `--gpu` does not
help either — that backend pushes the app to X11, for the reason
`.claude/rules/gpu-backend.md` gives. This is
a real limit of the approach, not a bug to fix in the code.

If one turns up, the option is `wlheadless-run`, which runs a client against a
headless compositor *without* Xwayland in the way. `--gpu`'s recorder could
capture such a client. Finding, sizing and driving it could not: all of that is
`xdotool`, which is X-only. So it is a different tool from this one. This note
exists so a future session meeting such an app reaches for
the known option instead of concluding the whole design was a mistake.
