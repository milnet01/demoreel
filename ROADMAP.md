<!-- ants-roadmap-format: 1 -->
<!-- Generated from the Ants Terminal roadmap store. Edit it with roadmap_log; hand edits are discarded by the next write. -->
<!-- ants-roadmap-id-high-water: DEMO=553 -->
# demoreel — Roadmap

> **Format:** v1 — see
> the maintainer's `roadmap-format.md` standard, which is not in this repository.
> Every actionable bullet carries a stable ID; ID is identity,
> position is priority.

**Legend** — 📋 planned · 🚧 in progress · ✅ shipped · 💭 considered

## 0.1.0 — Records anything, from anywhere

Shipped. The tool is callable from any session, needs no flags for the
simplest case, and a gate proves it still records.

- ✅ [DEMO-0001] **Make demoreel reachable from every Claude Code session.**
  Two halves. A PATH symlink so it runs as one word from any
  directory, and a machine-wide record-demo skill whose description
  loads at the start of every session, so a request to record an app
  routes here on its own.

  Resolved (2026-09-07): both installed and confirmed working -- the
  skill appeared in the session's own skill list once written.
  **Layman:** Any session, in any project, can now record a video without being told this tool exists.
  Kind: feature.
  Source: user-request-2026-09-07.

- ✅ [DEMO-0002] **Make -o optional, defaulting to <app>-<timestamp>.mp4.**
  Every call previously had to name an output file. Without -o the
  file now lands in the current directory named from the app and a
  timestamp, and stdout still carries that path and nothing else.

  Resolved (2026-09-07): verified by recording xclock with no -o and
  reading the sampled frame.
  **Layman:** The simplest possible call is now `demoreel record -- kate`.
  Kind: enhancement.
  Source: user-request-2026-09-07.

- ✅ [DEMO-0003] **Add a CI gate that both a local run and GitHub execute.**
  ci.sh holds every check; the GitHub workflow installs the programs
  and calls it, so the two cannot drift. Checks are ruff against an
  in-repo ruleset, a parse, and a smoke recording that samples a frame
  and fails if the app never reached the picture.

  Wired to the machine-wide pre-push hook via ants.gate.command and
  ants.gate.docsGlob, so a code push runs it and a docs-only push does
  not.

  Resolved (2026-09-07): gate passes locally end to end.
  **Layman:** Problems get caught before a push instead of after one.
  Kind: test.
  Source: user-request-2026-09-07.

- ✅ [DEMO-0004] **Serve the roadmap from the roadmap store.**
  The project had no ROADMAP.md at all, so this was a bootstrap rather
  than a migration. ROADMAP.md is now generated from the store and
  should not be hand-edited.

  Resolved (2026-09-07): registered, and .ants/project.json declares
  the roadmap path.
  **Layman:** The roadmap is now queryable item by item rather than read whole.
  Kind: chore.
  Source: user-request-2026-09-07.

- ✅ [DEMO-0005] **Define the version scheme and what reaching 1.0 requires.**
  demoreel reports a version and accepts --version. The breaking
  surfaces and the 1.0 exit condition are in
  docs/standards/versioning-overrides.md, which is the one file the
  global versioning standard leaves each project to answer.

  Resolved (2026-09-07).
  **Layman:** It is now written down what each version number means for this tool.
  Kind: doc.
  Source: user-request-2026-09-07.

## Full review 2026-12-06 — fixes

Every valid finding of the 2026-12-06 full review, security first, then bugs,
then the rest. Fixed before any other roadmap work, one batch per session. The
batches are in docs/reviews/local/2026-12-06-full/fix-plan.md (local only).

- ✅ [DEMO-0373] **Tab completion in fish can run a planted demoreel file from the current folder.**
  Review type: Codebase. Severity: security. Batch: S1.
  completions/demoreel.fish:25 - "set -l exe (command -v -- $typed); or
  return". fish answers "./demoreel" for a relative PATH entry, and the
  script then loads it as Python. bash (demoreel.bash:31) and zsh
  (_demoreel:30) refuse a path that does not start with "/". Breaks
  SECURITY.md § Tab completion.
  Fix: add the same absolute-path test, with the comment bash has.
  Raised by: review-code (2-review-code.md) #1 (security),
  review-readability (4-review-readability.md) MEDIUM fish:25 and
  correctness lead fish:25.
  Verified: proven. In a scratch folder with PATH=".:/usr/bin:/bin",
  fish -c 'source completions/demoreel.fish; complete -C "demoreel stop
  "' ran the folder's fake demoreel (marker written); the bash function
  did not.
  **Layman:** Pressing Tab after "demoreel stop" in the fish shell can run a stranger's file if your search path has a relative folder in it.
  Kind: security.
  Source: full-review-2026-12-06 (Codebase; batch S1).
  Lanes: completions.

- ✅ [DEMO-0374] **A video path holding hidden terminal or text-direction characters is accepted and printed as it is.**
  Review type: Codebase. Severity: security. Batch: S3.
  demoreel:2662 - CONTROL_CHARACTER = re.compile(r"[\x00-\x1f\x7f]").
  The -o check refuses only C0 and DEL; C1 (NEL, CSI), U+2028/2029, bidi
  overrides and surrogate bytes pass, and the path is printed raw at
  demoreel:3289 "print(output)". UNSAFE_IN_VALUE (demoreel:208) already
  lists the wider set.
  Fix: refuse with the wider class (one shared class, see the
  readability item on the four unsafe-character classes).
  Raised by: review-code (2-review-code.md) #2.
  Verified: code read at 2662, 2754, 3289 and 208-211.
  2026-12-07 (batch S3): -o refuses C0, DEL, C1, the line and paragraph
  separators, the bidi embeddings, overrides and isolates, and a byte
  that is not UTF-8 in 0x80-0x9f (C1 to an 8-bit terminal). Other bytes
  that are not UTF-8 stay allowed: DEMO-0094 promises such a name makes
  a film and stdout gives its exact bytes (fin_s73), so the review's
  "surrogate bytes" was narrowed to the ones a terminal obeys.
  **Layman:** An output file name can contain invisible characters that change how the terminal shows the line, and demoreel prints it unchanged.
  Kind: security.
  Source: full-review-2026-12-06 (Codebase; batch S3).
  Lanes: output paths.

- ✅ [DEMO-0375] **Measuring a script's text runs ffmpeg with no memory cap, against the rule for untrusted input.**
  Review type: Codebase. Severity: security. Batch: S2.
  demoreel:5220 - "drawn = subprocess.run(" in _drawn_size, outside
  run_capped/memory_cap. The first strip is unclamped: demoreel:5201
  "strip = max(fontsize * 80, room * 2)" (only the doubling is clamped
  to TEXT_STRIP_MOST at 5210). finishing-commands.md: "A run of a file
  someone else made goes through run_capped"; SECURITY.md promises the
  half-memory read limit.
  Fix: run it through run_capped with memory_cap, and clamp the first
  strip.
  Raised by: review-code (2-review-code.md) #3 (and its dismissed 5201
  premise, kept inside this one).
  Verified: code read at 5195-5235.
  **Layman:** When a film script asks for very large text, the program that measures it is not held to the memory limit every other untrusted job is.
  Kind: security.
  Source: full-review-2026-12-06 (Codebase; batch S2).
  Lanes: finishing/film.

- ✅ [DEMO-0376] **The edit command reads its script whole, with no size limit, from any file or from standard input.**
  Review type: Codebase. Severity: security. Batch: S2.
  demoreel:7124 - "text = sys.stdin.read() if a.script == "-" else
  Path(a.script).expanduser().read_text(encoding="utf-8")". A FIFO,
  /dev/zero or a huge file is read whole. SECURITY.md treats scripts as
  untrusted and promises a read limit.
  Fix: read at most a fixed number of bytes (plus one, to refuse), as
  desktop_entry does with DESKTOP_FILE_LIMIT.
  Raised by: review-code (2-review-code.md) #4.
  Verified: code read at 7121-7130.
  **Layman:** Giving "demoreel edit" an endless or huge file makes it try to load all of it into memory.
  Kind: security.
  Source: full-review-2026-12-06 (Codebase; batch S2).
  Lanes: finishing/film.

- ✅ [DEMO-0377] **The secret scan before a push reads its settings from the working folder, not from the commits being pushed.**
  Review type: Codebase. Severity: security. Batch: S4.
  .githooks/pre-push:67 - gitleaks git --no-banner --redact
  --log-opts="$range" . . gitleaks loads .gitleaks.toml and
  .gitleaksignore from the source folder, which is the working tree;
  none is tracked today. The hook says it "answers for the pushed
  commits, not the working tree".
  Fix: pass --config and --gitleaks-ignore-path from the tip (or an
  empty default), or run it inside the gate's worktree.
  Raised by: review-code (2-review-code.md) #5 (LOW).
  Verified: code read at 63-74; gitleaks' config lookup is argued, not
  run.
  The pre-push hook scans each pushed range with gitleaks inside the
  tip's detached worktree, so its settings are the committed ones.
  Measured first with real gitleaks 8.30.1: an uncommitted
  .gitleaksignore turned a planted key's scan from exit 1 to 0; scanning
  the tip's worktree still found it. --release-chain case: red with the
  old hook, green with the new.
  **Layman:** An uncommitted settings file could change what the secret check looks for when you push.
  Kind: security.
  Source: full-review-2026-12-06 (Codebase; batch S4).
  Lanes: packaging/release chain.

- ✅ [DEMO-0378] **In bash, Tab after "demoreel stop" inserts a run name as typed text, so odd characters in it become shell code.**
  Review type: Codebase. Severity: security. Batch: S1.
  completions/demoreel.bash:131 - [[ $name == "$cur"* ]] &&
  COMPREPLY+=("$name"). The completion is registered as "complete -F
  _demoreel demoreel" (line 145) with no -o filenames, so bash inserts
  the word unquoted. A state file is same-user only, which SECURITY.md
  says is no boundary, hence LOW.
  Fix: insert printf %q of each name.
  Raised by: review-code (2-review-code.md) #6.
  Verified: code read at 122-134 and 145.
  **Layman:** A recording name with symbols like ; or $( ) would be pasted into your command line as commands when you press Enter.
  Kind: security.
  Source: full-review-2026-12-06 (Codebase; batch S1).
  Lanes: completions.

- ✅ [DEMO-0379] **The recording window shows run messages as rich text, so a message holding HTML is drawn as HTML.**
  Review type: Codebase. Severity: security. Batch: S3.
  demoreel:4255 - self.status.setText(event.get("text", "")). QLabel's
  default AutoText format renders text that looks like HTML; the file
  has no setTextFormat call (grep finds none). Message text can carry an
  app's or a file's name.
  Fix: setTextFormat(Qt.PlainText) on every label that shows run text.
  Raised by: review-code (2-review-code.md) #7 (LOW).
  Verified: code read at 4253-4258; grep setTextFormat: no match.
  2026-12-07 (batch S3): the four labels that show run or check text
  (status and the three problem labels) are made by run_text_label, with
  PlainText. The window check now sets <b>x</b> on every QLabel the
  window holds and fails if it is drawn as HTML.
  Release note (2026-12-22): no CHANGELOG entry: the window it fixes is
  not in a release yet.
  **Layman:** If a message contains web-page markup, the window draws it as formatting or links instead of showing the plain text.
  Kind: security.
  Source: full-review-2026-12-06 (Codebase; batch S3).
  Lanes: window.

- ✅ [DEMO-0380] **No test checks that typed text stays out of the process list, so that guard could be undone unnoticed.**
  Review type: Test. Severity: security. Batch: S4.
  ci.sh:8889 - d.run_action("type " + "x" * 5000, {}). The spy keeps
  xdotool's argv (8890) but checks only the timeout. The guard is
  demoreel:1502 act("type", ..., "--file", "-", stdin_text=...)
  (DEMO-0018). Reverting 1502 to pass the text as an argument leaves the
  gate green.
  Fix: assert the typed text is not in argv and is on stdin.
  Raised by: review-tests (1-review-tests.md) #9.
  Verified: read ci.sh 8885-8895 and demoreel 1498-1502.
  The type-pace check now also asserts the text is not in xdotool's
  argv, that argv ends --file -, and that stdin carries the text. Red:
  two scratch copies passing the text as an argument both failed it
  while the old check passed; green on HEAD.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** The safeguard that hides typed passwords from other users has no check, so a later change could remove it and every check would still pass.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch S4).
  Lanes: gate: recording checks.

- ✅ [DEMO-0381] **A failed take can overwrite a good one when two runs write to the same file at once.**
  Review type: Codebase. Severity: bug. Batch: B1.
  demoreel:2647 - "elif os.path.lexists(output):" then move_into_place,
  which fsyncs and os.replace()s (2627). Check-then-replace: a good run
  can land between the check and the replace.
  Fix: move a failed take only if nothing is there, atomically (os.link
  then unlink, which fails on an existing name), and keep it beside -o
  otherwise.
  Raised by: review-code (2-review-code.md) #8.
  Verified: code read at 2641-2657 and 2606-2632.
  2026-12-08 (batch B1): a failed take goes to -o by a hard link
  (link_into_place), which fails on a taken name, so a good take that
  landed meanwhile is kept and the failed one stays beside it, named. A
  link refused for another reason falls back to the rename while the
  name is free; a made-up name is claimed afresh and numbered.
  **Layman:** If two recordings save to the same file name together, the failed one can replace the good one.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B1).
  Lanes: output paths.

- ✅ [DEMO-0382] **After a Flatpak app's recording, its leftover processes may not be cleaned up when no private sound output exists.**
  Review type: Codebase. Severity: bug. Batch: B2.
  demoreel:2082 - marks = {f"XAUTHORITY={auth}".encode()}. Inside the
  sandbox Flatpak sets XAUTHORITY=/run/flatpak/Xauthority, so only the
  PULSE_SINK mark can match, and it is absent when private_sound returns
  None.
  Fix: add a mark that survives the sandbox (DISPLAY plus the run's own
  variable, e.g. a DEMOREEL_RUN token set in the app env), and test with
  a Flatpak.
  Raised by: review-code (2-review-code.md) #9.
  Verified: code read at 2076-2110; the Flatpak XAUTHORITY path is
  argued (libflatpak strings), not run.
  **Layman:** Bits of a Flatpak app can keep running after the recording when demoreel could not make its private sound output.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B2).
  Lanes: record/display core.

- ✅ [DEMO-0383] **A relative XDG_RUNTIME_DIR puts the run's lock and state files under the current folder.**
  Review type: Codebase. Severity: bug. Batch: B3.
  demoreel:762 - named = os.environ.get("XDG_RUNTIME_DIR") / if named:
  return Path(named). Breaks the absolute-path and one-lock-per-name
  rules; needs a misconfigured environment.
  Fix: ignore a value that is not absolute, as the XDG spec says, and
  fall through to logind.
  Raised by: review-code (2-review-code.md) #10 and its synthesis theme
  (a).
  Verified: code read at 755-770.
  **Layman:** If a setting is written as a relative folder, demoreel keeps its private files in whatever folder you happen to be in.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B3).
  Lanes: record/display core.

- ✅ [DEMO-0384] **In the window, a Stop that fails to start leaves Stop and closing the window dead.**
  Review type: Codebase. Severity: bug. Batch: B5.
  demoreel:4225 - self.stop_child.finished.connect(self.stop_ended);
  only the record child connects errorOccurred (4200). A start failure
  never emits finished, so stop_child stays set and stop_run returns
  early.
  Fix: connect errorOccurred on the stop child to a handler that clears
  it and reports.
  Raised by: review-code (2-review-code.md) #11.
  Verified: code read at 4195-4235.
  Release note (2026-12-22): no CHANGELOG entry: the window it fixes is
  not in a release yet.
  **Layman:** If the helper that stops a recording cannot start, the window's Stop button and close button stop working.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B5).
  Lanes: window.

- ✅ [DEMO-0385] **Stacked texts and split labels with spaces at their edges are measured too narrow and can be cut off.**
  Review type: Codebase. Severity: bug. Batch: B6.
  demoreel:5515 - "if placed and words != words.strip():" adds
  advance_width only for placed texts; stacked texts and slice labels
  are centred by advance at 5961 and 6417 ("x=(w-text_w)/2").
  Fix: apply the advance-width measure to every text that is centred,
  not only placed ones (extend the DEMO-0354 fix).
  Raised by: review-code (2-review-code.md) #12.
  Verified: code read at 5510-5520, 5955-5964, 6412-6418.
  **Layman:** A caption that starts or ends with spaces can be sized wrongly and get clipped at the frame edge.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B6).
  Lanes: finishing/film.

- ✅ [DEMO-0386] **A very long film piece at 29.97 frames a second can lose its last frame to rounding.**
  Review type: Codebase. Severity: bug. Batch: B6.
  demoreel:5907 - rate = first["rate"] if first and first["rate"] else
  30; -t at 7086 divides by the float while ffmpeg gets rate_text's
  three decimals. At 30000/1001 the gap is about 3.3e-8 s a frame, so a
  piece over about 1.5 M frames loses its last frame, inside the 24 h
  limit.
  Fix: compute -t from the same rational ffmpeg is given
  (fractions.Fraction).
  Raised by: review-code (2-review-code.md) #13.
  Verified: arithmetic checked by review-code; quote read; not run.
  **Layman:** In a film longer than about 14 hours at the common TV frame rate, the last frame of a piece can go missing.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B6).
  Lanes: finishing/film.

- ✅ [DEMO-0387] **If saving the run's state fails at the very end, the run crashes and prints no path although the video is saved.**
  Review type: Codebase. Severity: bug. Batch: B1.
  demoreel:859 - tmp.write_text(json.dumps(entry)) in write_state,
  unhandled; the last call (3285) runs after the take is at -o, before
  print(output) (3289).
  Fix: catch OSError in write_state's last call: note it and still print
  the path.
  Raised by: review-code (2-review-code.md) #14 (two lanes
  independently).
  Verified: code read at 852-860 and 3283-3289.
  2026-12-08 (batch B1): the last write_state in record is caught;
  a note says the state could not be saved and why, and the path is
  still printed. New message drafted in all 16 catalogs.
  **Layman:** A full or broken disk at the last moment makes demoreel crash without telling you where your finished video is.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B1).
  Lanes: record/display core.

- ✅ [DEMO-0388] **The wait, move and hold steps silently ignore extra words.**
  Review type: Codebase. Severity: bug. Batch: B3.
  demoreel:1421 - return verb, {"seconds": step_seconds(args[0])}; no
  argument count is checked for wait, move or hold.
  Fix: refuse a step with more arguments than its verb takes, naming the
  step.
  Raised by: review-code (2-review-code.md) #15.
  Verified: code read at 1395-1425.
  **Layman:** A typo like "wait 2 3" runs as "wait 2" instead of being refused.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B3).
  Lanes: record/display core.

- ✅ [DEMO-0389] **Releasing a held key or mouse button after the display has gone adds a timeout and hides the real error.**
  Review type: Codebase. Severity: bug. Batch: B3.
  demoreel:1512 - xdotool(env, "keyup", v["key"]) in a finally (also
  mouseup at 1532), called even when the display is gone.
  Fix: skip the release (or suppress its error) when the display has
  ended, so the first error stands.
  Raised by: review-code (2-review-code.md) #16.
  Verified: code read at 1505-1532.
  **Layman:** If the screen has already closed, demoreel still tries to let go of a held key, waits, and then reports the wrong problem.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B3).
  Lanes: record/display core.

- ✅ [DEMO-0390] **Recording with --gpu from cron or SSH fails because the compositor is not told where the runtime folder is.**
  Review type: Codebase. Severity: bug. Batch: B3.
  demoreel:1107 - env=dict(os.environ, WLR_BACKENDS="headless"). When
  runtime_dir() found /run/user/<uid> itself, cage gets no
  XDG_RUNTIME_DIR, and wlroots cannot make its socket.
  Fix: pass XDG_RUNTIME_DIR=str(runtime_dir()) in cage's env.
  Raised by: review-code (2-review-code.md) #17.
  Verified: code read at 1100-1109 and 755-770; libwayland's refusal
  argued.
  **Layman:** Starting a graphics-card recording from a scheduled job or remote login fails even though demoreel found the right folder.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B3).
  Lanes: record/display core.

- ✅ [DEMO-0391] **The leftover-process sweep can crash when a file handle number is above 1023.**
  Review type: Codebase. Severity: bug. Batch: B2.
  demoreel:2106 - return len(select.select(held, [], [], 0)[0]) ==
  len(held); select() raises ValueError for descriptors past 1023.
  Fix: use select.poll() (or os.waitid on pidfds).
  Raised by: review-code (2-review-code.md) #18.
  Verified: code read at 2104-2110.
  **Layman:** In a process with very many open files, the cleanup step can fail with an error.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B2).
  Lanes: record/display core.

- ✅ [DEMO-0392] **Cleanup crashes when the state folder's path is not valid UTF-8.**
  Review type: Codebase. Severity: bug. Batch: B2.
  demoreel:2082 - f"XAUTHORITY={auth}".encode() is strict UTF-8; a
  surrogate-escaped path raises in teardown.
  Fix: use os.fsencode(auth).
  Raised by: review-code (2-review-code.md) #19.
  Verified: code read at 2082.
  **Layman:** If the private folder's name has unusual bytes, the end-of-run cleanup fails with an error.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B2).
  Lanes: record/display core.

- ✅ [DEMO-0393] **The final copy for --gpu and --audio recordings has a fixed 60-second limit whatever the length.**
  Review type: Codebase. Severity: bug. Batch: B4.
  demoreel:1841 - capture_output=True, timeout=6 * CALL_TIMEOUT); the
  comment at 1844 says a long recording's copy can outlast the bound.
  Fix: scale the bound with the recording's size or length, or drop it
  for a stream copy.
  Raised by: review-code (2-review-code.md) #20.
  Verified: code read at 1835-1848.
  **Layman:** A long recording with sound or on the graphics card can fail at the very end because the last copy step runs out of time.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B4).
  Lanes: record/display core.

- ✅ [DEMO-0394] **Replacing an old file with no read permission for its owner leaves the new take stranded.**
  Review type: Codebase. Severity: bug. Batch: B1.
  demoreel:2619 - os.chmod(part, stat.S_IMODE(old.st_mode)) runs before
  os.open(part, os.O_RDONLY) for fsync (2622); a 0200 or 0000 mode makes
  that open fail.
  Fix: fsync before copying the mode, or open read-write before the
  chmod.
  Raised by: review-code (2-review-code.md) #21.
  Verified: code read at 2606-2627.
  2026-12-08 (batch B1): the old file's mode is set with fchmod
  through the part's open descriptor, so a 0200 or 0000 mode no longer
  stops the open for fsync.
  **Layman:** If the old video at the output path was set to unreadable, the new one cannot be put in its place.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B1).
  Lanes: output paths.

- ✅ [DEMO-0395] **A stop signal during the last step of shot fails the run after the picture is already saved.**
  Review type: Codebase. Severity: bug. Batch: B1.
  demoreel:2602 - with signals_held(): return _move_into_place(...); on
  leaving, a held signal runs _exit_on_signal (165-166), which dies
  after the picture is at -o (cmd_shot 3441), with no path printed.
  Fix: in shot, act on the held signal before the rename, or treat the
  picture as delivered and print it.
  Raised by: review-code (2-review-code.md) #22.
  Verified: code read at 150-166, 2595-2603 and 3436-3466.
  2026-12-08 (batch B1): a stop held during move_into_place (and
  link_into_place) is dropped once the file is in place, when that
  function opened the outermost hold; shot and record print the path.
  **Layman:** Pressing Ctrl+C at the wrong moment can make shot say it failed even though the picture file was written.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B1).
  Lanes: output paths.

- ✅ [DEMO-0396] **With --events and standard output closed, the first event crashes the run.**
  Review type: Codebase. Severity: bug. Batch: B4.
  demoreel:7998 - if sys.stdout is not None: (only reconfigure is
  guarded); start_events (283) turns events on regardless and emit (298)
  writes to None, raising AttributeError, while emit catches only
  OSError (300).
  Fix: in emit, treat sys.stdout None like a gone reader.
  Raised by: review-code (2-review-code.md) #23.
  Verified: code read at 278-303 and 7992-7999.
  Release note (2026-12-22): no CHANGELOG entry: the --events option it
  fixes is not in a release yet.
  **Layman:** If the output channel is closed when demoreel starts with --events, it crashes on its first message.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B4).
  Lanes: record/display core.

- ✅ [DEMO-0397] **demoreel check reports a broken ffmpeg as one without libx264.**
  Review type: Codebase. Severity: bug. Batch: B4.
  demoreel:2403 - return " libx264 " in encoders; the exit status of
  "ffmpeg -encoders" (2398) is not read.
  Fix: return None (could not tell) when ffmpeg exits non-zero.
  Raised by: review-code (2-review-code.md) #24.
  Verified: code read at 2395-2403.
  **Layman:** If ffmpeg itself is broken, check says the wrong thing is missing.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B4).
  Lanes: record/display core.

- ✅ [DEMO-0398] **An -o path through a link and ".." lands in a different folder than the system would pick.**
  Review type: Codebase. Severity: bug. Batch: B1.
  demoreel:2753 - path = Path(os.path.abspath(Path(raw).expanduser()));
  abspath folds ".." lexically before the link is resolved.
  Fix: resolve the parent with os.path.realpath (strict) before joining
  the name, or refuse ".." after a link.
  Raised by: review-code (2-review-code.md) #25.
  Verified: code read at 2748-2756.
  2026-12-08 (batch B1): own_path joins the path to the cwd without
  folding "..", so walk_links takes ".." after a link as the kernel
  does. README -o row and SECURITY.md say so.
  **Layman:** A save path like "link/../video.mp4" can put the video somewhere other than where the system would put it.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B1).
  Lanes: output paths.

- ✅ [DEMO-0399] **Reading the distro name ignores single quotes and the /usr/lib/os-release fallback.**
  Review type: Codebase. Severity: bug. Batch: B3.
  demoreel:2361 - return [i.strip('"') for i in ids] (single quotes
  kept); 2356 reads only /etc/os-release.
  Fix: strip both quote kinds and fall back to /usr/lib/os-release, as
  os-release(5) says.
  Raised by: review-code (2-review-code.md) #26.
  Verified: code read at 2353-2361.
  **Layman:** On some Linux systems, check cannot tell which distro it is on, so its install advice is missing.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B3).
  Lanes: record/display core.

- ✅ [DEMO-0400] **--framerate 0 and --size 0x0 are accepted at first and only fail after the display and app have started.**
  Review type: Codebase. Severity: bug. Batch: B3.
  demoreel:7687 and 2499 - rec.add_argument("-r", "--framerate",
  type=int, default=30, ...); SIZE_RE ^(\d+)x(\d+)$ (36) accepts 0, and
  prepare (2499-2507) checks only evenness.
  Fix: refuse a zero or negative rate and size in prepare, before
  anything starts.
  Raised by: review-code (2-review-code.md) #27.
  Verified: code read at 2495-2507, 7684-7688 and grep for framerate
  checks (only films check, at 5909).
  **Layman:** Asking for zero frames a second or a zero-size screen is not refused straight away; it fails later and more slowly.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B3).
  Lanes: record/display core.

- ✅ [DEMO-0401] **A .desktop entry that is a pipe makes the window's app list hang forever.**
  Review type: Codebase. Severity: bug. Batch: B5.
  demoreel:3779 - with open(path, "rb") as file:; os.walk (3809) lists
  FIFOs, and nothing checks for a regular file before open.
  Fix: open with O_NONBLOCK and fstat for a regular file, or skip
  non-regular entries.
  Raised by: review-code (2-review-code.md) #28.
  Verified: code read at 3775-3782 and 3808-3820.
  Release note (2026-12-22): no CHANGELOG entry: the window it fixes is
  not in a release yet.
  **Layman:** A special file in the applications folder can freeze the recording window when it lists apps.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B5).
  Lanes: window.

- ✅ [DEMO-0402] **Relative entries in XDG_DATA_HOME or XDG_DATA_DIRS are read from the current folder.**
  Review type: Codebase. Severity: bug. Batch: B5.
  demoreel:3804 - dirs = [home, *(d for d in (env.get("XDG_DATA_DIRS")
  or ...).split(":") if d)]; no absolute-path filter.
  Fix: drop non-absolute entries, as the XDG base-directory spec says.
  Raised by: review-code (2-review-code.md) #29 and synthesis theme (a).
  Verified: code read at 3800-3808.
  Release note (2026-12-22): no CHANGELOG entry: the window it fixes is
  not in a release yet.
  **Layman:** The window can list apps from whatever folder you started it in if a setting holds a relative folder.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B5).
  Lanes: window.

- ✅ [DEMO-0403] **The window checks the folder on disk at every form change, on its own screen thread.**
  Review type: Codebase. Severity: bug. Batch: B5.
  demoreel:4114 - None if os.path.isdir(folder) else tr("This is not a
  folder.")); runs on the GUI thread at every change, against DEMO-0086
  INV-13.
  Fix: check the folder only on Record, or off the GUI thread.
  Raised by: review-code (2-review-code.md) #30 (bug and performance
  lanes).
  Verified: code read at 4110-4116; INV-13 wording taken from the
  report.
  Release note (2026-12-22): no CHANGELOG entry: the window it fixes is
  not in a release yet.
  **Layman:** Typing in the window can stutter when the chosen folder is on a slow or sleeping drive.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B5).
  Lanes: window.

- ✅ [DEMO-0404] **The window's app list sorts by code point and picks translated names in the wrong order.**
  Review type: Codebase. Severity: bug. Batch: B5.
  demoreel:3827 and 3824 - sorted(apps, key=lambda app:
  app[0].casefold()); Name[{c}] for c in languages follows gettext's
  list, not the Desktop Entry spec's lang_COUNTRY@MODIFIER order.
  Fix: sort with locale.strxfrm and follow the spec's lookup order.
  Raised by: review-code (2-review-code.md) #31.
  Verified: code read at 3820-3827.
  Release note (2026-12-22): no CHANGELOG entry: the window it fixes is
  not in a release yet.
  **Layman:** App names in other languages can be listed in a strange order or shown in the wrong language variant.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B5).
  Lanes: window.

- ✅ [DEMO-0405] **A script line "font" with an empty name silently uses the default font.**
  Review type: Codebase. Severity: bug. Batch: B6.
  demoreel:4444 - family, colon, rest = (name or
  "sans:bold").partition(":"); "" falls to the default.
  Fix: refuse an empty font name at parse time, naming the line.
  Raised by: review-code (2-review-code.md) #32.
  Verified: code read at 4440-4447.
  **Layman:** Writing an empty font name in a film script is not refused; the default font is used without saying so.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B6).
  Lanes: finishing/film.

- ✅ [DEMO-0406] **The final sound step opens every clip at once, so a very long list fails only after the picture is made.**
  Review type: Codebase. Severity: bug. Batch: B6.
  demoreel:7008 - inputs += ["-vn", *clip_input(scene)] for every
  sound-keeping clip into one ffmpeg.
  Fix: check the input count before the picture is encoded, or mix the
  sound in groups.
  Raised by: review-code (2-review-code.md) #33.
  Verified: code read at 7001-7015; ffmpeg's input limit argued.
  **Layman:** A film with very many clips that keep their sound can fail at the last step, after all the slow work is done.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B6).
  Lanes: finishing/film.

- ✅ [DEMO-0407] **Long looping music is held whole in memory without a size check before encoding.**
  Review type: Codebase. Severity: bug. Batch: B6.
  demoreel:6205 -
  chain.append(f"aloop=loop=-1:size={math.ceil(music.length *
  SOUND_RATE)}")
  Fix: check the loop size against aloop's cap and memory before
  encoding, and refuse with a reason.
  Raised by: review-code (2-review-code.md) #34.
  Verified: code read at 6200-6206; ffmpeg's size cap argued.
  **Layman:** A long piece of background music can use a lot of memory, and this is not checked before the film is made.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B6).
  Lanes: finishing/film.

- ✅ [DEMO-0408] **sheet never checks that text can be drawn, and reports a timeout as a general failure.**
  Review type: Codebase. Severity: bug. Batch: B6.
  demoreel:7548 and 7560 - drawtext is used with no text_font/drawtext
  check; on TimeoutExpired, made = subprocess.CompletedProcess([], 1,
  "", "") so the message gives no reason.
  Fix: check drawtext first as card does, and say the step timed out.
  Raised by: review-code (2-review-code.md) #35.
  Verified: code read at 7540-7565.
  **Layman:** The frame-sheet command can fail with an unclear message when text drawing is missing or the last step is too slow.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B6).
  Lanes: finishing/film.

- ✅ [DEMO-0409] **The OBS submit script uses gh before checking it is installed, so any gh failure reads as missing release files.**
  Review type: Codebase. Severity: bug. Batch: B7.
  packaging/obs/obs-submit.sh:68 - gh release download "$tag" ... || die
  "release $tag has no $tarball and PKGBUILD attached yet"; the gh check
  is at 85.
  Fix: check for gh before line 68 and keep gh's own error text.
  Raised by: review-code (2-review-code.md) #36.
  Verified: code read at 60-93.
  Fixed 2026-12-10 (B7): obs-submit checks for gh before it downloads,
  and a failed download no longer guesses the cause. ./ci.sh
  --release-chain runs it with gh off PATH.
  Release note (2026-12-22): no CHANGELOG entry: a maintainer script no
  user runs.
  **Layman:** If the GitHub tool is missing, the release script says the release files are missing instead.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B7).
  Lanes: packaging/release chain.

- ✅ [DEMO-0410] **install.sh writes its list of installed files only at the end, so a failed install leaves folders nothing removes.**
  Review type: Codebase. Severity: bug. Batch: B7.
  packaging/install.sh:105 - the manifest is written at 105-110, after
  every file is placed.
  Fix: write the manifest as files and folders are made, or on an EXIT
  trap.
  Raised by: review-code (2-review-code.md) #37.
  Verified: code read at 90-110.
  Fixed 2026-12-10 (B7): install.sh writes its list on every exit, a
  failed one included. ./ci.sh --release-chain installs from a copy
  missing a file, then checks --uninstall leaves nothing.
  **Layman:** If installing from source fails part way, the folders it made are never cleaned up by uninstall.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B7).
  Lanes: packaging/release chain.

- ✅ [DEMO-0411] **The leftover sound-output sweep judges process ids from its own namespace.**
  Review type: Codebase. Severity: bug. Batch: B2.
  demoreel:2191 - if found and not alive(int(found[1])): pids in a sink
  name from another pid namespace are judged here.
  Fix: also key the sink by a namespace-stable token, or skip sinks it
  cannot prove are its own.
  Raised by: review-code (2-review-code.md) #38 (exotic).
  Verified: code read at 2185-2193.
  **Layman:** Inside some containers, demoreel can mistake whose leftover sound outputs are still in use.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B2).
  Lanes: record/display core.

- ✅ [DEMO-0412] **demoreel check says --audio is ready when ffmpeg is missing.**
  Review type: Debt. Severity: bug. Batch: B4.
  demoreel:2251 - except OSError: return True in has_pulse_input;
  audio_problems (3537) then lists nothing.
  Fix: return False (or report ffmpeg missing) on OSError, and say so on
  the --audio line.
  Raised by: review-readability (4-review-readability.md) correctness
  lead demoreel:2251.
  Verified: proven: with PATH lacking ffmpeg, ./demoreel check printed
  "record and shot: NOT READY - missing ffmpeg" and "--audio: ready".
  **Layman:** The readiness check tells you sound recording works even when the video tool it needs is not installed.
  Kind: fix.
  Source: full-review-2026-12-06 (Debt; batch B4).
  Lanes: record/display core.

- ✅ [DEMO-0413] **shot samples the screen even at --settle 0, unlike record, and can fail on that sample.**
  Review type: Debt. Severity: bug. Batch: B4.
  demoreel:3418-3426 (vs settle() at 2970) - cmd_shot calls
  wait_until_drawn(env, display, width, height, a.settle)
  unconditionally; settle() skips it with "drawn = not a.settle or
  wait_until_drawn(...)". A SampleError then dies with "--settle could
  not sample".
  Fix: have shot call settle() (one copy), which also removes the
  duplicated message.
  Raised by: review-readability (4-review-readability.md) MEDIUM
  demoreel:2970 and correctness lead demoreel:3418.
  Verified: code read at 2970-2981 and 3410-3426.
  **Layman:** Taking a picture with no waiting still checks the screen once, and can fail for a check you asked to skip.
  Kind: fix.
  Source: full-review-2026-12-06 (Debt; batch B4).
  Lanes: record/display core.

- ✅ [DEMO-0414] **After the recording crashes, the window shows a meaningless exit status.**
  Review type: Debt. Severity: bug. Batch: B5.
  demoreel:4292 - tr("The recording ended without saying how, with exit
  status {status}. ...", status=status); run_ended(self, status,
  _exit_status, ...) ignores Qt's crash flag, and exitCode() is not
  meaningful after a CrashExit.
  Fix: when exit_status is CrashExit, say the recording crashed instead
  of quoting a status.
  Raised by: review-readability (4-review-readability.md) correctness
  lead demoreel:4292.
  Verified: code read at 4274-4298.
  Release note (2026-12-22): no CHANGELOG entry: the window it fixes is
  not in a release yet.
  **Layman:** If the recording process crashes, the window reports a made-up exit number rather than saying it crashed.
  Kind: fix.
  Source: full-review-2026-12-06 (Debt; batch B5).
  Lanes: window.

- ✅ [DEMO-0415] **A font file that does not exist is reported as having a bad character in its path.**
  Review type: Debt. Severity: bug. Batch: B6.
  demoreel:4465 - usable = bool(found) and Path(found).is_file() and not
  set(found) & FILTER_CANNOT_CARRY; one die (4468) says "has a character
  in its path that ffmpeg's filters cannot carry" for both causes.
  Fix: split the two tests and give the missing-file case its own
  message (a new message needs ./ci.sh --pot).
  Raised by: review-readability (4-review-readability.md) correctness
  lead demoreel:4465.
  Verified: code read at 4455-4470.
  **Layman:** When the font demoreel finds is not actually a file, the error blames the file name instead.
  Kind: fix.
  Source: full-review-2026-12-06 (Debt; batch B6).
  Lanes: finishing/film.

- ✅ [DEMO-0416] **An error that ends a run does not clear the progress line first, so the message runs into it.**
  Review type: Debt. Severity: bug. Batch: B4.
  demoreel:250 - def die(msg): sys.exit(f"demoreel:
  {to_terminal(msg)}"); note() calls progress(None) first (260), die
  does not.
  Fix: call progress(None) in die before exiting.
  Raised by: review-readability (4-review-readability.md) correctness
  lead demoreel:250.
  Verified: code read at 245-262; only on a terminal with a progress
  line shown.
  **Layman:** When demoreel stops with an error during a countdown, the error is printed on the same line as the countdown text.
  Kind: fix.
  Source: full-review-2026-12-06 (Debt; batch B4).
  Lanes: record/display core.

- ✅ [DEMO-0417] **The check for the finishing-commands line passes on another line, so that line could vanish unnoticed.**
  Review type: Test. Severity: bug. Batch: B8.
  ci.sh:3639 - finl=$(grep -iE
  'edit|trim|caption|join|card|motion|poster|finishing' ...) also
  matches "text on a card or a caption" (demoreel:3524), so removing the
  finishing line (3520) still passes.
  Fix: match the finishing line's own words (e.g. "thumbnail and sheet:
  ").
  Raised by: review-tests (1-review-tests.md) #1.
  Verified: read ci.sh 3637-3641; check output in this session shows the
  card/caption line.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A test meant to confirm one line of "demoreel check" output is fooled by a different line.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B8).
  Lanes: gate: finishing checks.

- ✅ [DEMO-0418] **The planted-link test plants links at names demoreel no longer uses, so two of its checks cannot fail.**
  Review type: Test. Severity: bug. Batch: B8.
  ci.sh:5323 - for cmd in "poster A.mp4 -t 0.1 -o
  $dir/po.png:.po.demoreel-part.png" ...; new_part now names parts
  ".demoreel-{kind}-{secrets.token_hex(8)}" (demoreel:1657), so 5333 and
  5337 cannot fail.
  Fix: drop the planting or plant at a stubbed name; CLAIMPY (about
  5451) is the real guard.
  Raised by: review-tests (1-review-tests.md) #2.
  Verified: read ci.sh 5321-5338 and demoreel 1655-1662.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A safety test puts traps where the program never looks any more, so it proves nothing.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B8).
  Lanes: gate: finishing checks.

- ✅ [DEMO-0419] **The catalog-name check passes for the wrong reason: the copied catalog is refused for its header.**
  Review type: Test. Severity: bug. Batch: B10.
  ci.sh:12493 - if catalog_check reads "$tmp/tr/cat/name/z-z.po"
  2>/dev/null; then - the copy of zz.po keeps "Language: zz", so
  load_catalog refuses it on the header even without the name check
  (CATALOG_PY 255-257); stderr is discarded.
  Fix: set Language to z-z in the copy and require "not a language
  code".
  Raised by: review-tests (1-review-tests.md) #3.
  Verified: read ci.sh 12371 and 12490-12495; the header refusal is from
  the review, not re-run.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A translation test is refused for a different reason than the one it claims to test.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B10).
  Lanes: gate: translation.

- ✅ [DEMO-0420] **The Tab-completion case for a demoreel run off the search path can pass having run nothing.**
  Review type: Test. Severity: bug. Batch: S1.
  ci.sh:7529 - offered "$shell" "demoreel stop " </dev/null) >/dev/null
  2>&1 || true - no control, unlike 7503 and 7518; path_without_demoreel
  (7495) drops any PATH folder holding demoreel, which with /usr/bin
  also drops the shells and python3.
  Fix: keep the status and add a positive control.
  Raised by: review-tests (1-review-tests.md) #4.
  Verified: read ci.sh 7526-7530.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** One completion safety test swallows every failure, so on some machines it checks nothing.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch S1).
  Lanes: gate: release chain.

- ✅ [DEMO-0421] **The stop-after-blank test can pass when stop misses a slow-starting run.**
  Review type: Test. Severity: bug. Batch: B9.
  ci.sh:11303 - if blankpath=$(./demoreel stop "${GATE_RUN}blankstop"
  2>/dev/null); then - fired straight after the background start;
  cmd_stop waits only STOP_GRACE (1.0 s). A "no recording named" refusal
  satisfies 11303-11308, and the run still fails blank later.
  Fix: wait for the run's state file, and require the "failed after it
  was stopped" words.
  Raised by: review-tests (1-review-tests.md) #5.
  Verified: read ci.sh 11300-11310 and demoreel 3598-3601.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A test of stopping a failed recording can pass for the wrong reason when the machine is slow.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B9).
  Lanes: gate: recording checks.

- ✅ [DEMO-0422] **The window's quoting test checks Python's own quoting, not demoreel's.**
  Review type: Test. Severity: bug. Batch: B9.
  ci.sh:9517 - bad = [argv for argv in argvs if
  shlex.split(shlex.join(argv)) != argv] - no demoreel code runs; the
  AST walk forbids only posix= and " ".join, so an f-string join in
  use_app/app_argv would pass.
  Fix: drive use_app then app_argv with these argvs.
  Raised by: review-tests (1-review-tests.md) #6.
  Verified: read ci.sh 9513-9518.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A test of how the window passes app commands never runs demoreel's own code.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B9).
  Lanes: gate: recording checks.

- ✅ [DEMO-0423] **The teardown test may kill before the held ffmpeg exists, so it can pass without testing teardown.**
  Review type: Test. Severity: bug. Batch: B9.
  ci.sh:12338 - sleep 2 then kill "$nested" - nothing shows the shim's
  held process (exec sleep 303, 12323) existed before the TERM; if not,
  "left" is empty however teardown behaves.
  Fix: poll for the held process with that TMPDIR before killing.
  Raised by: review-tests (1-review-tests.md) #7.
  Verified: read ci.sh 12336-12340.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A cleanup test can finish before the thing it means to clean up has even started.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B9).
  Lanes: gate: recording checks.

- ✅ [DEMO-0424] **Odd file names are tested on only some finishing commands.**
  Review type: Test. Severity: bug. Batch: B8.
  ci.sh:5033 (with 5051-5052, 5105-5106) - for name in '12:30:05.mp4'
  '-report.mp4' 'a%d.mp4'; do - protocol-shaped names reach only edit
  and motion, and the protocol-whitelist watch covers edit, poster,
  thumbnail, sheet, motion; trim, caption, join and card --like get
  neither.
  Fix: add those commands to the watch, or the names to the loop.
  Raised by: review-tests (1-review-tests.md) #8.
  Verified: read ci.sh 5033-5034; coverage claim from the review.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** The test that file names are never treated as special instructions skips four commands.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B8).
  Lanes: gate: finishing checks.

- ✅ [DEMO-0425] **Two runs started together do not reliably overlap, so the name-lock test can pass without the lock.**
  Review type: Test. Severity: bug. Batch: B9.
  ci.sh:11319-11334 - two runs started back to back; nothing forces the
  second check into the first's window.
  Fix: hold the first run inside the window, or test the lock
  in-process.
  Raised by: review-tests (1-review-tests.md) #10.
  Verified: read ci.sh 11319-11334.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** The test for two recordings with the same name may not actually make them clash.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B9).
  Lanes: gate: recording checks.

- ✅ [DEMO-0426] **The bad --region test accepts any error that mentions --region.**
  Review type: Test. Severity: bug. Batch: B9.
  ci.sh:12206 - grep -q -- '--region' "$tmp/bad.err" matches any usage
  error.
  Fix: match "takes x,y,w,h" and "does not fit inside" (demoreel:3331,
  3334).
  Raised by: review-tests (1-review-tests.md) #11.
  Verified: read ci.sh 12205-12207.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A test of the region option passes on any error, not the one it is about.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B9).
  Lanes: gate: recording checks.

- ✅ [DEMO-0427] **Four "-o is an input" refusals do not check why they were refused.**
  Review type: Test. Severity: bug. Batch: B8.
  ci.sh:2589-2595 - expect_refused "caption with -o the input" (and
  join, card, edit) carry no expected words; only trim has them (2586).
  Fix: pass "also a file this command reads" to each.
  Raised by: review-tests (1-review-tests.md) #12.
  Verified: read ci.sh 2585-2596.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** Some refusal tests pass on any refusal, not the specific reason.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B8).
  Lanes: gate: finishing checks.

- ✅ [DEMO-0428] **The "encodes once" count has no control showing its pattern matches anything.**
  Review type: Test. Severity: bug. Batch: B8.
  ci.sh:3440-3442 - grep -cE -- '-i [^ ]*(demoreel-piece|pieces\.txt)'
  with no positive control.
  Fix: assert the pattern matches the piece-making calls first.
  Raised by: review-tests (1-review-tests.md) #13.
  Verified: read ci.sh 3440-3442.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A test that counts re-encoding would read zero forever if a file name changed.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B8).
  Lanes: gate: finishing checks.

- ✅ [DEMO-0429] **The no-text check only checks the line changed, not that it says NOT READY.**
  Review type: Test. Severity: bug. Batch: B8.
  ci.sh:3648 - [ "$txtl2" != "$txtl" ] only.
  Fix: require NOT READY in the line.
  Raised by: review-tests (1-review-tests.md) #14.
  Verified: read ci.sh 3647-3649.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A test passes if a line just changes, even if it does not say text is unavailable.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B8).
  Lanes: gate: finishing checks.

- ✅ [DEMO-0430] **The film-length check matches 10.4 anywhere, so 10.45 or 110.4 pass.**
  Review type: Test. Severity: bug. Batch: B8.
  ci.sh:3450 - grep -q '10\.4' "$fe" unanchored.
  Fix: anchor the number in the plan line.
  Raised by: review-tests (1-review-tests.md) #15.
  Verified: read ci.sh 3449-3451.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A length check is loose enough to accept wrong numbers.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B8).
  Lanes: gate: finishing checks.

- ✅ [DEMO-0431] **Each --framerate refusal passes with either of two messages.**
  Review type: Test. Severity: bug. Batch: B8.
  ci.sh:5218 - grep -qE 'frame rate is at most 1000|--framerate takes a
  number above zero' for every value.
  Fix: expect the message that fits each value.
  Raised by: review-tests (1-review-tests.md) #16.
  Verified: read ci.sh 5217-5219.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A test accepts the wrong reason for refusing a frame rate.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B8).
  Lanes: gate: finishing checks.

- ✅ [DEMO-0432] **The finished-path check tests that a file exists, not that it is the one asked for.**
  Review type: Test. Severity: bug. Batch: B8.
  ci.sh:5335 - [ -s "$written" ] only.
  Fix: compare $written with the -o given.
  Raised by: review-tests (1-review-tests.md) #17.
  Verified: read ci.sh 5334-5336.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A test confirms some file was named, not the right one.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B8).
  Lanes: gate: finishing checks.

- ✅ [DEMO-0433] **The run-name check cannot see a record call made through a variable.**
  Review type: Test. Severity: bug. Batch: B10.
  ci.sh:8127 - re.search(r'/demoreel"?' r" record\b(?! --help)", line)
  misses "$dr_path" record (11929).
  Fix: match calls through a variable too.
  Raised by: review-tests (1-review-tests.md) #18.
  Verified: read ci.sh 8126-8128.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A rule that every recording in the checks has a name misses one written a different way.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B10).
  Lanes: gate: core.

- ✅ [DEMO-0434] **The workflow-permission check misses a write grant written on one line in braces.**
  Review type: Test. Severity: bug. Batch: B10.
  ci.sh:13132 - the pattern needs write at end of line, so permissions:
  { packages: write } is missed, against "however it is spelled"
  (13130).
  Fix: parse the YAML, or match write before "}" or ",".
  Raised by: review-tests (1-review-tests.md) #19.
  Verified: read ci.sh 13130-13133.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A security check on GitHub settings can miss one way of writing a permission.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B10).
  Lanes: gate: core.

- ✅ [DEMO-0435] **The key-header search hides a grep error when there is no .git folder.**
  Review type: Test. Severity: bug. Batch: B10.
  ci.sh:13150 - found=$(grep -rnE -- "$key_header" . || true), while the
  git branch (13148) refuses an error.
  Fix: keep grep's status and refuse 2 or more.
  Raised by: review-tests (1-review-tests.md) #20.
  Verified: read ci.sh 13146-13151.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A secret-key check can silently fail to search in the Ubuntu copy of the checks.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B10).
  Lanes: gate: core.

- ✅ [DEMO-0436] **The documented-flags check skips check and window help.**
  Review type: Test. Severity: bug. Batch: B10.
  ci.sh:7781-7786 - reads record/shot/stop/finishing/top help, not check
  or window; latent (neither takes options today).
  Fix: add check and window to the loop.
  Raised by: review-tests (1-review-tests.md) #21.
  Verified: read ci.sh 7780-7787.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A check that documented options exist does not read two commands.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B10).
  Lanes: gate: core.

- ✅ [DEMO-0437] **The docs-glob step prints the same line whether it compared anything or not.**
  Review type: Test. Severity: bug. Batch: B10.
  ci.sh:7672-7678 - with ants.gate.docsGlob unset nothing is compared,
  yet "docs glob:" prints.
  Fix: say "not configured, nothing compared" in that case.
  Raised by: review-tests (1-review-tests.md) #22.
  Verified: read ci.sh 7670-7679.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A check looks like it passed even when it had nothing to compare.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B10).
  Lanes: gate: core.

- ✅ [DEMO-0438] **The clean-scan push test does not show the stand-in scanner ran.**
  Review type: Test. Severity: bug. Batch: B10.
  ci.sh:7323 - checks only that the push succeeded; a "not installed"
  route would pass.
  Fix: assert the stand-in gitleaks logged a call.
  Raised by: review-tests (1-review-tests.md) #23.
  Verified: read ci.sh 7322-7324.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A test of the pre-push secret scan could pass with the scanner skipped.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B10).
  Lanes: gate: release chain.

- ✅ [DEMO-0439] **Earlier pushes in the hook test use the machine's real secret scanner if one is installed.**
  Review type: Test. Severity: bug. Batch: B10.
  ci.sh:7236-7305 - pushes run the host's gitleaks when installed
  (pre-push:65).
  Fix: put the stand-in first on PATH for every push.
  Raised by: review-tests (1-review-tests.md) #24.
  Verified: quote read (7236-7240); route from pre-push:65.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** The same test takes different paths on different machines.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B10).
  Lanes: gate: release chain.

- ✅ [DEMO-0440] **The keyboard-chatter test passes untested if setxkbmap is missing.**
  Review type: Test. Severity: bug. Batch: B9.
  ci.sh:9196 - setxkbmap failures are ignored; latent (present here and
  in CI_PACKAGES).
  Fix: skip the step, counted, when setxkbmap is absent.
  Raised by: review-tests (1-review-tests.md) #25.
  Verified: read ci.sh 9195-9197.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A test silently checks nothing on a machine without one small tool.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B9).
  Lanes: gate: recording checks.

- ✅ [DEMO-0441] **The _NET_WM_NAME window test rests only on one message being absent.**
  Review type: Test. Severity: bug. Batch: B9.
  ci.sh:8908 - if grep -q 'no window appeared' ...; no elapsed-time
  bound as the --gpu step has.
  Fix: add an elapsed-time bound.
  Raised by: review-tests (1-review-tests.md) #26.
  Verified: read ci.sh 8905-8912.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A window-finding test passes if one message is missing, without checking timing.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B9).
  Lanes: gate: recording checks.

- ✅ [DEMO-0442] **The slow-libx264 check ignores check's exit status.**
  Review type: Test. Severity: bug. Batch: B9.
  ci.sh:10383 - PATH="$tmp/slowx264:$PATH" python3 - ... || true
  Fix: require a non-ready exit.
  Raised by: review-tests (1-review-tests.md) #27.
  Verified: read ci.sh 10382-10384.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A test does not check that "could not tell" is not reported as ready.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B9).
  Lanes: gate: recording checks.

- ✅ [DEMO-0443] **The state-file collision test retypes demoreel's file names, so a rename leaves it testing old names.**
  Review type: Test. Severity: bug. Batch: B9.
  ci.sh:12050-12056 - names = ("a", "a.Xvfb", ...) and
  f"/s/{name}.json", ".lock", ".ffmpeg.log", ".display.log" are
  literals.
  Fix: take the names from demoreel's own path functions.
  Raised by: review-tests (1-review-tests.md) #28.
  Verified: read ci.sh 12049-12057.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A test copies file names by hand, so it would quietly test the wrong names after a rename.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B9).
  Lanes: gate: recording checks.

- ✅ [DEMO-0444] **The sound spec says a queue setting is always used, but the code rightly leaves it out on some ffmpeg versions.**
  Review type: Codebase. Severity: other. Batch: O6.
  demoreel:1571 - _input_queue = ["-thread_queue_size", "1024"] if takes
  else []. docs/specs/DEMO-0106-app-sound.md lines 112 and 116 say the
  option is always set on both inputs.
  Fix: amend § 4.3 to say it is set where ffmpeg takes it (amending.md,
  write-doc).
  Raised by: review-code (2-review-code.md) #39.
  Verified: code read at 1565-1572; grep of the spec.
  Release note (2026-12-22): no CHANGELOG entry: documents only.
  **Layman:** A design document says one thing and the program, for a measured reason, does another; the document should change.
  Kind: doc-fix.
  Source: full-review-2026-12-06 (Codebase; batch O6).
  Lanes: docs: specs.

- ✅ [DEMO-0445] **Fedora 43 reached end of life on 2 December 2026 but is still a build target, and Fedora 45 is missing.**
  Review type: Codebase. Severity: other. Batch: B7.
  packaging/obs/targets - "Fedora_43 Fedora:43/standard
  docker.io/library/fedora:43 dnf 1 ...". Fedora's announcement
  (discussion.fedoraproject.org, "Fedora Linux 43 Has Reached End of
  Life") gives 2026-12-02. Fedora 44 is listed; Fedora 45 is not.
  Fix: drop Fedora_43, add Fedora_45 (obs-setup.sh, ./ci.sh --obs-check,
  README's distro list and DEMO-0068's table move with it).
  Debian 12 (regular support ended July 2026, LTS to June 2028) and
  Ubuntu 22.04 (standard support to May 2027) are still supported and
  newer targets exist; not filed.
  Raised by: check-dependencies (0-check-dependencies.md) (left
  unconfirmed there).
  Verified: one web search each, 2026-12-06; targets file read.
  Fixed 2026-12-10 (B7): targets lists Fedora_45 in place of Fedora_43;
  README follows. OBS itself changes only when
  packaging/obs/obs-setup.sh runs, and ./ci.sh --obs-check for Fedora_45
  waits on that.
  **Layman:** One Linux version the project builds packages for is no longer supported, and the newest one is not on the list.
  Kind: fix.
  Source: full-review-2026-12-06 (Codebase; batch B7).
  Lanes: packaging/release chain.

- ✅ [DEMO-0446] **Small analyser gaps: the bash completion is not linted by the gate, and three tool false positives are not calibrated.**
  Review type: Codebase. Severity: other. Batch: B10.
  - ci.sh:8108 - shell_scripts=(ci.sh .githooks/pre-push
  packaging/install.sh packaging/obs/*.sh) leaves out
  completions/demoreel.bash, which is shellcheck-clean.
  - .claude/audit/audit-config.json - add vulture false positives
  demoreel:459/461 (table +=), 4313 (closeEvent), 8006 (argparse._).
  - A .typos.toml for ci.sh variable names fo, pn, nd would remove 68 of
  76 typos hits.
  Raised by: check-code (0-check-code.md) config recommendations.
  Verified: ci.sh 8108 read; vulture and typos hits from the report.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A few code-checking tools are not set up to cover every file, and some known false alarms are not recorded.
  Kind: audit-fix.
  Source: full-review-2026-12-06 (Codebase; batch B10).
  Lanes: gate: core.

- 💭 [DEMO-0447] **Speed: recording and check start-up do avoidable work (measure before changing).**
  Review type: Codebase. Severity: other. Batch: O2.
  - demoreel:1529 - a drag starts 60 xdotool processes a second while
  recording (measure with strace -c and the recorder's drop counters).
  - demoreel:2398 via 3481 and 7581 - check runs ffmpeg -encoders three
  times (./ci.sh --perf check row 0.84 s).
  - demoreel:2259 - --audio decodes the sound a second time for loudest.
  - demoreel:3343 - shot re-encodes the PNG even without --region (perf
  shot row 1.03 s).
  - demoreel:3197, 1565 - record's start-up checks run in series; ffmpeg
  -h long runs just before the first frame.
  - demoreel:374 - catalogs parsed a character at a time on every
  translated command (cProfile --version with and without a language).
  - demoreel:1323 (50 ms window poll, no back-off), 3027 (halfway grab
  while recording), 1502 (stop waits for a type step), 4238 (window
  copies up to 1 MiB of stderr per read).
  Raised by: review-code (2-review-code.md) #40-45, #56.
  Verified: quotes read (all cited lines found); unmeasured.
  Measured 2026-12-12, CPU time (load 13 to 27 on 12 threads, so wall
  time is a ceiling). None is large; nothing changed or filed.
  - drag: on a -noreset Xvfb, as demoreel's, a 0.5 s drag took 0.51 s,
  and 60 xdotool moves cost 0.15 CPU s. Without -noreset the server
  resets after each client and one move takes 55 ms: measure with it.
  - check: ffmpeg -encoders runs three times (strace), 0.13 CPU s each,
  so 0.26 of check's 1.1 CPU s.
  - --audio's loudest: 0.11 s per 60 s of sound.
  - shot without --region: the re-encode is 0.2 s of a 5 s shot.
  - start-up: python start to the recording ffmpeg was 1.0 s; ffmpeg -h
  long, 0.13 s, runs before Xvfb starts, not before the first frame.
  - catalogs: load_catalog takes 10 to 13 ms (de, ar, zh_CN).
  - window poll, halfway grab, 1 MiB stderr copy: each an xdotool or one
  frame, about 15 to 100 ms; stop waits for a type step at 60 ms a
  character (TYPE_DELAY_MS).
  Closed as considered: measured, small.
  **Layman:** Some steps when starting a recording or running check repeat work or run one after another; each needs measuring before any change.
  Kind: perf.
  Source: full-review-2026-12-06 (Codebase; batch O2).
  Lanes: record/display core.

- 💭 [DEMO-0448] **Speed: film making repeats probes and draws more than it keeps (measure before changing).**
  Review type: Codebase. Severity: other. Batch: O2.
  - demoreel:6863 with 6869 - a later piece redraws the whole earlier
  scene to keep only its crossfade tail.
  - demoreel:7079 - pieces are encoded one after another (edit-24: 29.49
  s wall, 113.68 s CPU); any parallelism must respect memory_cap.
  - demoreel:5890 - 2 probes per clip and 1 ffmpeg per text line in
  series; first clip probed twice, a split's first slice probed twice
  (5602 and 5760, also readability lead).
  - demoreel:6726 - zoompan runs on 4x pixels for every frame of a
  zoomed scene.
  - demoreel:7546 - sheet grabs each frame with its own ffmpeg in series
  (3.05 s wall, 7.95 s CPU).
  - demoreel:6660 - a windowed clip is converted to RGBA per frame.
  - Faststart on every intermediate piece (1546, 7087) is DEMO-0013: add
  the per-piece detail there, not here.
  Raised by: review-code (2-review-code.md) #46-50, #51 (DEMO-0013),
  #56; review-readability (4-review-readability.md) lead 5602/5760.
  Verified: quotes read; 5602/5760 double probe confirmed by reading;
  unmeasured.
  Measured 2026-12-12 (CPU time; wall is a ceiling under load).
  Large, filed: crossfade redraw DEMO-0483, zoom scale DEMO-0484, sheet
  DEMO-0482. Small, no change:
  - pieces in series: the quiet baseline's edit-24 used 3.9 cores on
  average (113.68 CPU s in 29.49 s); two at once would double the 1.2 GB
  peak on a shared machine. Kept.
  - probes: 35 ffprobes for a 12-clip film, 0.14 CPU s each, 4% of it;
  a text line's ffmpeg 0.1 CPU s.
  - RGBA window: yuva420p in a scratch copy saved 13% of a windowed
  scene (13.4 to 11.6 CPU s), with its look unchecked. Not filed.
  - faststart per piece: noted on DEMO-0013.
  Closed as considered.
  **Layman:** Making a film redoes some checks and drawing work; each idea needs measuring before any change.
  Kind: perf.
  Source: full-review-2026-12-06 (Codebase; batch O2).
  Lanes: finishing/film.

- 💭 [DEMO-0449] **Speed: Tab completion and the push path repeat work (measure before changing).**
  Review type: Codebase. Severity: other. Batch: O2.
  - completions/demoreel.bash:32 (also _demoreel:32, demoreel.fish:26) -
  every Tab after stop compiles the whole script with no bytecode (not
  DEMO-0279, which was the duplication).
  - .github/workflows/ci.yml:157 - needs: ci makes the packages job wait
  for the whole gate; DEMO-0068 § 4.4 says "beside".
  - .githooks/pre-push:88 - a branch and a tag on one commit run the
  full gate twice.
  - .githooks/pre-push:103 - a push with no new commits (a tag on a
  pushed commit) runs the full gate; whether a tag push is meant to
  re-gate is unstated (see also the pre-push readability batch).
  Raised by: review-code (2-review-code.md) #52-55.
  Verified: quotes read; unmeasured.
  Measured 2026-12-12. Large, filed: packages beside the gate DEMO-0485,
  the pre-push double gate DEMO-0486. Small: a Tab after stop takes about
  0.1 s (0.07 CPU s), against 0.02 s for an empty python3 -I -B.
  Closed as considered.
  **Layman:** Pressing Tab and pushing code do some work twice; each needs measuring first.
  Kind: perf.
  Source: full-review-2026-12-06 (Codebase; batch O2).
  Lanes: packaging/release chain.

- ✅ [DEMO-0450] **Missing recording tests: the default-display finish path, a dead event reader, and two untested branches.**
  Review type: Test. Severity: other. Batch: B9.
  - ci.sh:10941 - "a run finishes only what it recorded, and keeps its
  first error" skips wherever --gpu is not ready and all three runs are
  --gpu; the default backend is not exercised.
  - demoreel emit() reader-gone path (about 290) - nothing closes the
  reader while the parent lives; the 9392 comment says "when the program
  reading the events dies" but 9412 kills only the parent.
  - ci.sh:11817 - the retake step says --gpu and --audio finish through
  the same code "and the gate records on both", but the step runs
  neither (fix the comment or add the runs).
  - ci.sh:12092-12093 - kept_shot_folder's symlink and newline branches
  have no case.
  Raised by: review-tests (1-review-tests.md) #29, #32, #33, #34.
  Verified: quotes read at 10940-10942, 11816-11818, 12091-12094; emit
  read at 289-303.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** Some recording behaviours have no check at all, or only on the graphics-card path.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B9).
  Lanes: gate: recording checks.

- ✅ [DEMO-0451] **Missing finishing and gate tests: check's finishing line never goes NOT READY, music refusal, and summary skips.**
  Review type: Test. Severity: other. Batch: B8.
  - demoreel:3520 - no check drives check's finishing-commands line to
  NOT READY (fin_s28 removes only drawtext).
  - ci.sh:5910 - the silent-music refusal is tested only through trim
  --music, never a script's music or sound line.
  - ci.sh:7754 (awk at 473, 492) - no --summary fixture holds a skipped
  line, so the summary's skipped list (promised at 1846) is untested.
  Raised by: review-tests (1-review-tests.md) #30, #31, #35.
  Verified: lane-read; quotes not re-read beyond line existence.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** A few promised behaviours of check, the film music and the gate summary have no test.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch B8).
  Lanes: gate: finishing checks.

- ✅ [DEMO-0452] **Gate steps that can fail falsely on a busy machine because they wait fixed times.**
  Review type: Test. Severity: other. Batch: O1.
  - ci.sh:9210 - the wait for "recording" falls through after 10 s
  without failing; use wait_recording (8352).
  - ci.sh:9919 - the window step drives with fixed waits ("wait 2",
  "wait 4").
  - ci.sh:9977 - stop fired straight after the background start against
  STOP_GRACE 1 s.
  - ci.sh:10177 and 10267 - fixed time.sleep(1) before input to xterm.
  - ci.sh:7478 - the "sleep 120 &" stand-in run can expire before fish's
  turn under heavy load.
  - ci.sh:7683 (with line 23) - a relative $0 such as demoreel/ci.sh
  stops resolving after cd; latent.
  - ci.sh:7631-7633 - the Ubuntu parity leg runs with no memory limit,
  the second DEMO-0094 cause.
  Raised by: review-tests (1-review-tests.md) #36-42.
  Verified: quotes read at 9209-9211, 7477-7479, 7682-7684, 7630-7634;
  others lane-read.
  2026-12-10: a gate failure first noted here as a fixed wait was
  DEMO-0481 (the private bus socket name too long), not load.
  2026-12-12 (batch O1): each fixed wait now waits on a condition.
  The frozen-display step uses wait_recording and fails if the run never
  records. The slow-stop step waits for the run's state file
  (wait_registered) before stop: with a python3 slowed 1.5 s at start the old
  order printed "no recording named 'o1slow' is running", the new one
  stopped it. The window step drops "wait 2" and "wait 4": the window's Stop
  asks again until the run has started. The held-key xterm waits for its key
  file; the drag xterm clicks until a mouse report arrives, and leaves those
  reports out. The completion stand-in sleeps 1800 s and is killed at the end.
  ci.sh resolves itself once after its cd (gate_self); run as demoreel/ci.sh
  from the folder above, the old copy listed no modes, and a check now runs it
  that way. The Ubuntu leg runs with --memory 16g.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** Some checks wait a fixed number of seconds and can fail just because the computer is busy, not because anything is wrong.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Test; batch O1).
  Lanes: gate: recording checks.

- ✅ [DEMO-0453] **Gate cost: steps that wait out timeouts or render more than their claim needs (measure first).**
  Review type: Test. Severity: other. Batch: O1.
  - ci.sh:11848 - a window-less app with the default 20 s
  --startup-timeout in the 61.7 s retake step; similar flat cases pass
  --startup-timeout 2.
  - ci.sh:1306-1315 - packages (446.1 s) runs four waves; 1312 shares no
  distro with 1310 and could join it; needs per-wave timing.
  - ci.sh:6594 and 6628 - fin_s103 (47.3 s) and fin_s104 render 20 films
  for two claims.
  - ci.sh:5048 - fin_s76 (69.4 s, slowest check) could split as s76b
  was.
  - ci.sh:10904 - -d 8 where the claim needs the run to outlive a 2 s
  wrapper.
  - ci.sh:10746 - fixed 8 s storm; needs a time-to-hang measurement.
  - ci.sh:10941 - runs check a second time; $tmp/check.err from 10353
  already holds it.
  Raised by: review-tests (1-review-tests.md) #43-49.
  Verified: quotes read at 11847-11849, 1305-1315, 10940-10942; timings
  from the baseline log; unmeasured per call.
  2026-12-12 (batch O1), measured against a baseline gate the same
  day. Changed: the retake's window-less run takes --startup-timeout 2 (one
  run 24.2 s -> 6.2 s, same messages; the step 45.0 s -> 23.6 s). The
  signal storm runs 2 s, not 8: with the old Event put back, all ten timed
  runs hung within their first millisecond. The --gpu half reads check's saved
  output instead of running check again. Package waves 2 and 3 are one wave of
  five; each wave now prints its time (26 s, 136 s, 106 s). Measured and left:
  -d 8 on the wrapper run costs nothing (8.2 s at -d 8, 7.9 s at -d 4: the run
  ends when the app closes). fin_s104 already draws at 320x240. Finishing
  checks sum to 945.7 s over four lanes in 246.3 s, and fin_s76 is the second of 121 to start,
  so splitting it cannot shorten the gate. Step times summed: 1129.1 s ->
  983.8 s.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** Some checks take longer than they need to; each idea needs timing before any change.
  Kind: perf.
  Source: full-review-2026-12-06 (Test; batch O1).
  Lanes: gate: finishing checks.

- ✅ [DEMO-0454] **Gate checks that repeat a run or bundle several claims, so a failure is reported under the wrong name.**
  Review type: Test. Severity: other. Batch: O1.
  - ci.sh:12165 - "a flat picture is refused" repeats the flat shot at
  11963; only its empty-stdout check is new. Merge.
  - ci.sh:3082 - repeats a run the loop at 3074-3081 made, only to grep
  its words. Merge.
  - fin_s12s (3072-3115) and fin_s32 - refusals and layout in one check.
  Separate.
  - ci.sh:7374 (release images step also holds the old-pins note,
  same_as_built refusal and openSUSE signature check) and 10373 (libx264
  step also holds the --audio ready check). Separate.
  - ci.sh:8512-8520 - the --audio step's shot half could be its own
  step.
  Raised by: review-tests (1-review-tests.md) #50-54.
  Verified: quotes read at 12164-12166 and 3081-3083; others lane-read.
  2026-12-12 (batch O1): "a flat picture is refused" is merged into
  "a shot lands whole; a flat one is refused, prints no path and leaves what
  was at -o". The sheet loop checks "at most 100 frames" on its own run.
  fin_s12s keeps the refusals and fin_s12n the layout; fin_s32 keeps the
  text fades and fin_s32b the band. The release-images step is four steps
  (digests, old pins, a package changed after its build, openSUSE's
  signature checks). The --audio ready check and the --audio shot half are
  steps of their own; DEMO-0106's test pointers follow.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** Some checks do the same thing twice, or test several things at once so the first failure hides the rest.
  Kind: refactor.
  Source: full-review-2026-12-06 (Test; batch O1).
  Lanes: gate: finishing checks.

- ✅ [DEMO-0455] **Display start-up, unsafe-character lists and record/shot teardown are each written twice and have drifted.**
  Review type: Debt. Severity: other. Batch: S3.
  - demoreel:960 (MEDIUM) - Xvfb and --gpu display start-up each carry
  their own pipe-read loop and failure cleanup (kill+wait vs
  end_process; whole log vs 3 lines), no stated reason.
  - demoreel:208 (MEDIUM) - four hand-kept unsafe-character classes
  (UNSAFE_IN_VALUE, UNSAFE_IN_MESSAGE, UNSAFE_IN_FILLED,
  REFUSED_CHARACTERS); only one says how it relates to another. Do with
  the -o character security fix.
  - demoreel:3235 (MEDIUM) - cmd_record's one finally block both tears
  down and finishes the video; teardown 3242-3250 equals cmd_shot
  3454-3462 (pinned by DEMO-0106 wording).
  Raised by: review-readability (4-review-readability.md).
  Verified: every quoted line found at the cited line (scripted check
  over all readability cites); premises as marked in the report.
  2026-12-07 (batch S3): the unsafe-character bullet is done. The four
  classes, and -o's new UNSAFE_IN_PATH, are built from named pieces
  (CONTROLS, CONTROLS_BUT_LAYOUT, SEPARATORS, EMBEDDINGS, ISOLATES,
  NOT_UTF8, RAW_C1), each saying what it leaves out. The display
  start-up and record/shot teardown bullets are still open.
  **Layman:** The same job is coded in two places that no longer match, so a fix in one can miss the other.
  Kind: refactor.
  Source: full-review-2026-12-06 (Debt; batch S3).
  Lanes: record/display core.

- ✅ [DEMO-0456] **Signal and event code: confusing names and comments that no longer match.**
  Review type: Debt. Severity: other. Batch: O3.
  - demoreel:125 - _signals_held (flag) and _signal_held (number) differ
  by one letter.
  - demoreel:119 - _request_stop docstring omits SIGHUP, which
  cmd_record also routes to it (3164-3165).
  - demoreel:132 - "either signal" left from a two-signal list; the
  docstring names three.
  - demoreel:273 - _events is a yes/no but reads as a collection.
  - demoreel:1000 - write_cookie's three-valued said (None / "" / text)
  unexplained; "if said:" would pass a timed-out xauth.
  Raised by: review-readability (4-review-readability.md).
  Verified: every quoted line found at the cited line (scripted check
  over all readability cites); premises as marked in the report.
  Done 2026-12-19 (O3): _holding_signals/_pending_signal, _events_on,
  SIGHUP in _request_stop's docstring, write_cookie's three values
  explained.
  Release note (2026-12-22): no CHANGELOG entry: code or comments only,
  with no change a user sees.
  **Layman:** A few names and comments in the stop-signal and progress code mislead a reader.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Debt; batch O3).
  Lanes: record/display core.

- ✅ [DEMO-0457] **Recording comments that name things wrongly or leave out a unit.**
  Review type: Debt. Severity: other. Batch: O3.
  - demoreel:1236 - changed_share says "differ from the one before";
  NEW_FRAME (1217) compares with the last new frame.
  - demoreel:1215 - CHANGED_WINDOW = 10 is seconds, not an app window;
  no unit.
  - demoreel:1601 (also 1732) - comments name record()'s finally block;
  there is no record().
  - demoreel:1714 (MEDIUM) - start_wf_recorder does not say whether
  demoreel corrects the --gpu sound lag ("the fix is its own"); the lag
  itself is DEMO-0201.
  Raised by: review-readability (4-review-readability.md).
  Verified: every quoted line found at the cited line (scripted check
  over all readability cites); premises as marked in the report.
  Done 2026-12-19 (O3): changed_share names NEW_FRAME, CHANGED_WINDOW's
  unit, cmd_record's finally named, start_wf_recorder says demoreel does
  not correct the --gpu sound lag.
  Release note (2026-12-22): no CHANGELOG entry: code or comments only,
  with no change a user sees.
  **Layman:** Some comments in the recording code point to code that does not exist or leave out what a value means.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Debt; batch O3).
  Lanes: record/display core.

- ✅ [DEMO-0458] **Translation loader: limits and rules that are written twice or not explained.**
  Review type: Debt. Severity: other. Batch: O3.
  - demoreel:506 - "larger than 1 MiB" literal beside CATALOG_LIMIT
  (334).
  - demoreel:641 - a missing message moves to the next catalog, an
  unusable one goes straight to English; the spec split is not stated.
  - demoreel:593 - why __file__ may be absent is unstated.
  - demoreel:422 - read_po keeps msgid/plural as one-item lists (for
  continuation lines) with no comment.
  - demoreel:315 (lead, unchecked: needs co-change history) - the
  catalog reader shares one file with display and lock code.
  Raised by: review-readability (4-review-readability.md).
  Verified: every quoted line found at the cited line (scripted check
  over all readability cites); premises as marked in the report.
  Done 2026-12-19 (O3): the size limit's message reads CATALOG_LIMIT;
  _lookup states the next-catalog/English split (DEMO-0060 § 4.5); why
  __file__ may be absent; read_po's one-item lists. The unchecked lead
  (catalog reader sharing a file with display code) was not acted on: it
  needs co-change history.
  Release note (2026-12-22): no CHANGELOG entry: code or comments only,
  with no change a user sees.
  **Layman:** The code that loads translations repeats a size limit and leaves some rules unexplained.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Debt; batch O3).
  Lanes: translation loader.

- ✅ [DEMO-0459] **Output-path helpers: one argument that does two jobs and checks with no stated reason.**
  Review type: Debt. Severity: other. Batch: B1.
  - demoreel:2468 (MEDIUM) - prepare()'s suffix also selects recording
  mode (suffix == ".mp4" at 2472, 2504).
  - demoreel:2735 - refuse_control_characters checks only the output,
  with no docstring saying why.
  - demoreel:2712 - refuse_link/own_path treat what as a two-value
  switch; anything not "app log" gets output wording.
  - demoreel:2606 - _move_into_place, a one-caller private twin; its
  name does not say the public one holds signals.
  Raised by: review-readability (4-review-readability.md).
  Verified: every quoted line found at the cited line (scripted check
  over all readability cites); premises as marked in the report.
  2026-12-08 (batch B1): prepare takes recording=True/False and
  derives the suffix; own_path refuses a what other than "output" or
  "app log"; refuse_control_characters says why only -o is checked;
  _move_into_place is inlined under the hold.
  Release note (2026-12-22): no CHANGELOG entry: code or comments only,
  with no change a user sees.
  **Layman:** Some helper functions for where videos are saved have hidden double meanings.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Debt; batch B1).
  Lanes: output paths.

- ✅ [DEMO-0460] **Command-line help, check and stop: lists and defaults typed by hand in several places.**
  Review type: Debt. Severity: other. Batch: O3.
  - demoreel:7694 (MEDIUM) - the step-word list is kept by hand in
  record -a help, shot -a help and ACTION_EXAMPLES.
  - demoreel:7684 - defaults written twice: default= and a literal
  "(default: ...)" (7683-7688, 7723, 7741-7742, 7757, 7769, 7911-7913).
  - demoreel:3505 - the NOT READY heading and bullet layout written four
  times in cmd_check.
  - demoreel:3520 - the finishing-command list typed by hand in two
  check messages.
  - demoreel:3632 - run_succeeded waits for exit and returns a path; the
  name sounds like a quick check.
  - demoreel:3320 - shot_region is also used by motion and sheet; the
  docstring names only motion.
  - demoreel:7732 - the comment on what shot drops from record's options
  omits --events.
  - demoreel:3619 - cmd_stop loops over live though exactly one entry
  can reach the loop.
  Raised by: review-readability (4-review-readability.md).
  Verified: every quoted line found at the cited line (scripted check
  over all readability cites); premises as marked in the report.
  Done 2026-12-19 (O3): ACTION_FORMS beside ACTION_EXAMPLES feeds both
  -a helps; one readiness() helper for check's lines; wait_for_video
  (was run_succeeded); cmd_stop stops its one run without a loop;
  shot_region and shot's option comment corrected. The (default: ...)
  texts stay typed, so no message changed; a gate step now fails when
  one differs from its option's default. The finishing-command list
  stays written out in both check messages, each one whole message
  (DEMO-0296).
  Release note (2026-12-22): no CHANGELOG entry: code or comments only,
  with no change a user sees.
  **Layman:** Lists of steps, defaults and command names are copied by hand, so they can drift apart.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Debt; batch O3).
  Lanes: record/display core.

- ✅ [DEMO-0461] **Window code: a misleading function-name rule and two confusing names.**
  Review type: Debt. Severity: other. Batch: B5.
  - demoreel:3704 (MEDIUM, refactor) - the comment says every window_*
  function is the window's; five (1176, 1186, 1191, 6611, 6636) are
  engine or film code, yet ci.sh's WINDOW_FUNCTIONS_PY selects by that
  prefix.
  - demoreel:4228 - in stop_ended/run_ended, status is the exit code and
  _exit_status Qt's crash flag.
  - demoreel:4241 - events_kept holds only the unfinished last line,
  unlike its neighbour stderr_kept.
  Raised by: review-readability (4-review-readability.md).
  Verified: every quoted line found at the cited line (scripted check
  over all readability cites); premises as marked in the report.
  Release note (2026-12-22): no CHANGELOG entry: code or comments only,
  with no change a user sees.
  **Layman:** The window's code uses names that suggest the wrong thing, and one naming rule other checks rely on is broken.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Debt; batch B5).
  Lanes: window.

- ✅ [DEMO-0462] **Edit-script parsing: the Scene object and its docstrings leave out fields, kinds and lines.**
  Review type: Debt. Severity: other. Batch: O4.
  - demoreel:4581 (MEDIUM) - Scene.__init__ omits seek, read,
  read_sound, fontsize, textfile, set later (5648-5649, 5819-5824).
  - demoreel:5737 (MEDIUM) - check_scene also sets the cut and seek
  values the graph reads.
  - demoreel:4578 - the docstring names check_film, which does not
  exist.
  - demoreel:4574 - the Scene docstring lists clip and card only; split
  and slice are kinds too.
  - demoreel:4768 - parse_script's docstring omits the ring line.
  - demoreel:4924 - above = verb if verb not in ("text", "sound") else
  above has no effect and no comment.
  - demoreel:5486 - three default text places in a nested conditional,
  no reason for the card-with-picture case.
  - demoreel:5178 - "§ 4.5" names no spec (DEMO-0060 meant).
  Raised by: review-readability (4-review-readability.md).
  Verified: every quoted line found at the cited line (scripted check
  over all readability cites); premises as marked in the report.
  Shipped (2026-12-22): Scene.__init__ sets every field; docstrings name
  all four kinds, check_scene and the ring line; `above` is plain; a
  card text's default place has its reason; § 4.5 names DEMO-0060.
  Release note (2026-12-22): no CHANGELOG entry: code or comments only,
  with no change a user sees.
  **Layman:** The code that reads film scripts does not say all it stores, so a reader can miss where values come from.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Debt; batch O4).
  Lanes: finishing/film.

- ✅ [DEMO-0463] **Film limits and constants written as bare numbers or in several places.**
  Review type: Debt. Severity: other. Batch: O4.
  - demoreel:6984 (MEDIUM) - the -60..20 dB volume range is written at
  6984, 6235 and 6136.
  - demoreel:7486 (MEDIUM) - SHEET_FRAMES + 1 is deliberate (lets
  cmd_sheet refuse) with no comment.
  - demoreel:7419 - "2 MB" literal beside THUMB_MOST_BYTES.
  - demoreel:7147 - the negative/non-finite check for --music-fade-* is
  unreachable: type=seconds refuses first.
  - demoreel:6836 - PIECE_SCENES - 1: the reason is only in the spec.
  - demoreel:5984 - an unexplained 0.3 of the last line's size in card
  layout (unchecked beyond the quote).
  - demoreel:6760 - the two-endings message indexes endings[1], assuming
  exactly two.
  - demoreel:6916 - disk_nearly_full must return the string "disk", not
  a bool.
  Raised by: review-readability (4-review-readability.md).
  Verified: every quoted line found at the cited line (scripted check
  over all readability cites); premises as marked in the report.
  Shipped (2026-12-22): VOLUME_LOW/HIGH with one check_volume;
  PICTURE_GAP named; reasons given for the sheet's one-past count and
  the piece limit; the unreachable --music-fade check is gone. The 2 MB
  in the message stays literal, noted beside THUMB_MOST_BYTES, to spare
  every catalog a retranslation.
  Release note (2026-12-22): no CHANGELOG entry: code or comments only,
  with no change a user sees.
  **Layman:** Several film limits are typed as raw numbers in more than one spot, so changing one can miss the others.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Debt; batch O4).
  Lanes: finishing/film.

- ✅ [DEMO-0464] **Film text and timing: repeated messages, a false comment and a fall-through default.**
  Review type: Debt. Severity: other. Batch: O4.
  - demoreel:6554 (MEDIUM) - drawn_background falls through to grid for
  any DRAWN_DARK name not handled; DRAWN_DARK is also the valid-name
  list.
  - demoreel:5946 - "its band comes with it" is false on the drawbox
  fallback (5959-5961 use top, not place). Lead 5959 says a banded
  sliding text then does not slide; see "could not verify" in the merge
  notes.
  - demoreel:5415 - the TextUnavailable-to-die message is built four
  times (5415, 5519, 5654, 7448).
  - demoreel:5314 - "up to TIME_SLACK before the start means the start"
  written at 5314, 5354, 5439, 6240; check_slides (5692) does it
  differently.
  - demoreel:5063 - run_capped's end-of-file line handling is packed
  into two conditional expressions.
  Raised by: review-readability (4-review-readability.md).
  Verified: every quoted line found at the cited line (scripted check
  over all readability cites); premises as marked in the report.
  5959-5961 read.
  Shipped (2026-12-22): drawn_background refuses a name it does not
  draw; from_start holds the TIME_SLACK rule for texts, zooms, rings,
  sounds and slides; run_capped's last line is spelled out; the band
  comment says check_texts refuses a sliding band on drawbox. The
  repeated message was already die_text_unavailable (9996445).
  Release note (2026-12-22): no CHANGELOG entry: code or comments only,
  with no change a user sees.
  **Layman:** Some film text code repeats itself, and one comment says a band slides when on old ffmpeg it does not.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Debt; batch O4).
  Lanes: finishing/film.

- ✅ [DEMO-0465] **make_film, script_words, sound fades and the thumbnail/sheet cleanup each carry long or copied code.**
  Review type: Debt. Severity: other. Batch: O4.
  - demoreel:7001 (MEDIUM) - make_film does checks, sound graph, piece
  split, render and mux in one body (unchecked beyond the lane;
  DEMO-0177 wording pins it).
  - demoreel:4738 (MEDIUM) - script_words: which kinds are dicts vs
  objects is spread over branch tests (unchecked beyond the quote).
  - demoreel:6008 - sound_fades is a line-for-line copy of fade_filters
  with afade.
  - demoreel:7421 - the same cleanup and DEMO-0359 comment in
  cmd_thumbnail and cmd_sheet.
  Raised by: review-readability (4-review-readability.md).
  Verified: every quoted line found at the cited line (scripted check
  over all readability cites); premises as marked in the report.
  Shipped (2026-12-22): make_film hands off to scene_lengths, film_sound
  and joined_pieces; script_value reads a word and script_words stores
  it; fade_filters serves the sound too; picture_in_work holds the
  thumbnail and sheet cleanup.
  Release note (2026-12-22): no CHANGELOG entry: code or comments only,
  with no change a user sees.
  **Layman:** Some of the film code is long or copied, which makes it hard to change safely.
  Kind: refactor.
  Source: full-review-2026-12-06 (Debt; batch O4).
  Lanes: finishing/film.

- ✅ [DEMO-0466] **Packaging: file lists kept by hand in two places and headers that name the wrong readers.**
  Review type: Debt. Severity: other. Batch: O5.
  - packaging/obs/obs-submit.sh:54 (MEDIUM) - the shipped list and the
  staging steps (96-128) are two hand-kept lists of one file set (they
  agree today).
  - packaging/install.sh:29 - "Install and --uninstall both read this
  list" is false when a manifest exists (52-53).
  - packaging/install.sh:30 - demoreel.spec %files is a second hand-kept
  list of installed paths, unmentioned.
  - packaging/obs/targets:2 - the header names obs-setup.sh and ci.sh
  --obs-check as readers, not obs-status.sh (56).
  - packaging/obs/obs-status.sh:54 - "counts only" is ambiguous about
  excluded rows.
  - packaging/PKGBUILD:13 - three dependency lists differ on purpose
  with no pointer to the DEMO-0068 table.
  Raised by: review-readability (4-review-readability.md).
  Verified: every quoted line found at the cited line (scripted check
  over all readability cites); premises as marked in the report. targets
  header read in this session.
  Shipped (2026-12-22): obs-submit.sh stages from copies made from its
  shipped list, so a file left off it stops the script; the comments in
  install.sh, targets, obs-status.sh and PKGBUILD name the right readers.
  Release note (2026-12-22): no CHANGELOG entry: code or comments only,
  with no change a user sees.
  **Layman:** Some packaging files keep the same list in two places or describe themselves wrongly.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Debt; batch O5).
  Lanes: packaging/release chain.

- ✅ [DEMO-0467] **The pre-push hook's choice of full or docs-only gate is implicit and its rule sits far from its code.**
  Review type: Debt. Severity: other. Batch: O5.
  - .githooks/pre-push:106 - any --docs-mode answer other than --docs
  silently becomes the full gate; no comment.
  - .githooks/pre-push:109 - an empty $mode is passed as an argument and
  relies on ci.sh treating "" as none (ci.sh:47).
  - .githooks/pre-push:103 - changed/unresolved span the whole push but
  decide each tip's mode (also perf: re-gating a tag, review-code
  #54-55).
  - .githooks/pre-push:29 - the never-read-the-working-tree's-ci.sh rule
  sits about 60 lines from the code it governs.
  Raised by: review-readability (4-review-readability.md).
  Verified: code read at pre-push 55-117.
  Shipped (2026-12-22): the hook says that only the answer --docs shortens
  the run and that one decision covers the whole push; it passes no empty
  argument; the rule on whose ci.sh runs sits beside its code.
  Release note (2026-12-22): no CHANGELOG entry: code or comments only,
  with no change a user sees.
  **Layman:** The script that runs before a push decides how much to check in ways that are not written down.
  Kind: review-fix.
  Source: full-review-2026-12-06 (Debt; batch O5).
  Lanes: packaging/release chain.

- ✅ [DEMO-0468] **A ci.sh comment says the GitHub workflow pipes paths into --docs-mode, but it calls --docs-mode-between.**
  Review type: Debt. Severity: other. Batch: B10.
  ci.sh:420-424 - "The GitHub workflow does not: it pipes the changed
  paths into ./ci.sh --docs-mode below". .github/workflows/ci.yml:120
  runs ./ci.sh --docs-mode-between "$base" "$head".
  Fix: name --docs-mode-between in the comment.
  Raised by: review-readability (4-review-readability.md) correctness
  lead ci.sh:420-424.
  Verified: read ci.sh 420-425; grep docs-mode in ci.yml.
  Release note (2026-12-22): no CHANGELOG entry: code or comments only,
  with no change a user sees.
  **Layman:** A comment in the checks script describes the online workflow wrongly.
  Kind: doc-fix.
  Source: full-review-2026-12-06 (Debt; batch B10).
  Lanes: gate: core.

- ✅ [DEMO-0469] **CONTRIBUTING tells translators to check their work with the installed demoreel, which does not read their edits.**
  Review type: Document. Severity: other. Batch: O6.
  CONTRIBUTING.md:41 - "LANGUAGE=de LANG=de_DE.UTF-8 demoreel --help".
  The installed command reads catalogs only from beside the installed
  script (packaging/install.sh:13; SECURITY.md:156), not from the
  clone's po/.
  Fix: use ./demoreel from the clone in that step.
  Raised by: review-readme (5b) #7 (both lanes).
  Verified: read CONTRIBUTING.md:41, install.sh:13, SECURITY.md:156.
  Release note (2026-12-22): no CHANGELOG entry: documents only.
  **Layman:** A translator following the guide would see the old text and think their change did nothing.
  Kind: doc-fix.
  Source: full-review-2026-12-06 (Document; batch O6).
  Lanes: docs: CONTRIBUTING/SECURITY.

- ✅ [DEMO-0470] **The manual page says videos have no sound, lists shot's options wrongly, and names no repository.**
  Review type: Document. Severity: other. Batch: O6.
  - demoreel.1:89 - "A video is an H.264 MP4 with no sound." Stale since
  --audio (demoreel.1:306 documents it).
  - demoreel.1:104-107 - shot "takes the options of record except -d, -r
  and -n"; ./demoreel shot --help has no --audio, and README.md:255
  lists it among the exclusions.
  - demoreel.1:849 - "README.md in the source repository covers why
  ..."; no address is given.
  Raised by: review-readme (5b) set-aside items and #4.
  Verified: demoreel.1 lines read; shot --help grep for --audio: 0
  matches.
  Release note (2026-12-22): no CHANGELOG entry: documents only.
  **Layman:** The built-in manual has two outdated lines and points to a website it never names.
  Kind: doc-fix.
  Source: full-review-2026-12-06 (Document; batch O6).
  Lanes: docs: man page.

- ✅ [DEMO-0471] **README uses this project's own names, the author's machine and undefined terms without explaining them.**
  Review type: Document. Severity: other. Batch: O6.
  - README.md:1263 - the record-demo skill: where is it and how does a
  reader get it? It is not in the repository.
  - README.md:1354 - "finbreak does exactly this (FIBR-0204)": another
  project's tracker id.
  - README.md:1722 - "the roadmap verbs" and "the roadmap store" (1721)
  are not explained, nor how an outsider proposes a change.
  - README.md:894 (also 1405, 1624) - "This machine runs KDE's
  Magnifier": whose machine? The author's.
  - README.md:250 - "the private screen" is explained only later, in §
  How it avoids filming your desktop.
  - README.md:390 (also demoreel.1:129, SECURITY.md:57) - "backend" is
  never defined, nor which is the default.
  - README.md:467 - "the numbers given to xdotool": nothing says the
  steps go through xdotool.
  Raised by: review-readme (5b) #1, 2, 3, 9, 11, 12, 13.
  Verified: every quote found at its line (scripted check).
  Release note (2026-12-22): no CHANGELOG entry: documents only.
  **Layman:** A newcomer reading the README meets names and words that are never explained.
  Kind: doc-fix.
  Source: full-review-2026-12-06 (Document; batch O6).
  Lanes: docs: README.

- ✅ [DEMO-0472] **README leaves out how to add the openSUSE repository and where Mageia gets the --gpu programs.**
  Review type: Document. Severity: other. Batch: O6.
  - README.md:85 - the OBS repository address is given with no zypper,
  dnf, apt or pacman line, unlike every other step.
  - README.md:166 - "Mageia, which has no package for cage, wlr-randr or
  wf-recorder": can --gpu work there, and where do those come from?
  README.md:1212-1214 says only that --gpu needs them.
  Raised by: review-readme (5b) #20, 21.
  Verified: quotes found at their lines.
  Release note (2026-12-22): no CHANGELOG entry: documents only.
  **Layman:** Two install paths in the README stop short of telling the reader what to type.
  Kind: doc-fix.
  Source: full-review-2026-12-06 (Document; batch O6).
  Lanes: docs: README.

- ✅ [DEMO-0473] **CONTRIBUTING and SECURITY assume the reader knows the gate, the release recipe, DEMO ids and gh.**
  Review type: Document. Severity: other. Batch: O6.
  - CONTRIBUTING.md:55 (also README.md ~1582) - what must be installed
  before ./ci.sh runs; the linter is named only through ruff.toml.
  - CONTRIBUTING.md:113 and :162 - "Cutting a release" and "After a
  release: OBS" need a private key and the home:milnet account; nothing
  says they are maintainer-only.
  - CONTRIBUTING.md:125 - "the release recipe" is not a file or command
  named anywhere.
  - CONTRIBUTING.md:26 - whether docs/quickstart/<code>.md is
  hand-edited or built from the .po reads both ways (ci.sh:
  hand-written, checked).
  - SECURITY.md:9 - "the gate" is used throughout and defined only in
  README § Checks, unlinked.
  - SECURITY.md:45 (also 54, 102, 140, 165; README.md:1572) - DEMO-nnnn
  ids are never said to be ROADMAP.md items.
  - SECURITY.md:46 - "tools, which flag these call sites" names no tool.
  - SECURITY.md:228 - gh is named "the GitHub CLI" only at 243, and
  whether it needs a login is never said.
  Raised by: review-readme (5b) #5, 6, 8, 10, 14, 15, 16, 17.
  Verified: quotes found at their lines (CONTRIBUTING:162 is a line
  later, 163).
  Release note (2026-12-22): no CHANGELOG entry: documents only.
  **Layman:** The contributor and security guides use project terms and tools without saying what they are.
  Kind: doc-fix.
  Source: full-review-2026-12-06 (Document; batch O6).
  Lanes: docs: CONTRIBUTING/SECURITY.

- ✅ [DEMO-0474] **CONTRIBUTING and SECURITY do not say how to send a code fix or which roadmap items are known security issues.**
  Review type: Document. Severity: other. Batch: O6.
  - CONTRIBUTING.md:5 - "Other ways to contribute will be added here as
  they open." May I send a code fix or a bug report, and how?
  - SECURITY.md:290 - "The items tracked in ROADMAP.md are already
  known": ROADMAP has no security heading, and "recorded here" reads as
  either file.
  Raised by: review-readme (5b) #18, 19.
  Verified: quotes found at their lines.
  Release note (2026-12-22): no CHANGELOG entry: documents only.
  **Layman:** The guides do not tell someone how to report a bug or which security problems are already known.
  Kind: doc-fix.
  Source: full-review-2026-12-06 (Document; batch O6).
  Lanes: docs: CONTRIBUTING/SECURITY.

- ✅ [DEMO-0475] **Roadmap and changelog records: a lost commit id, ten shipped items with no release note, two items in the wrong section.**
  Review type: Document. Severity: other. Batch: O7.
  - DEMO-0367 body - "failed the push of a0b9261": a0b9261 is not an
  ancestor of HEAD; the same subject landed as ccf62e2. Name ccf62e2 or
  describe the attempt.
  - changelog_query lint since 2026-11-11 - DEMO-0292, 0358, 0085, 0086,
  0366, 0089, 0090, 0092, 0253, 0369 shipped with no CHANGELOG bullet
  and no "Release note (...): no CHANGELOG entry" line. 0089 and 0090
  are user-visible; the rest need only the no-entry line.
  - DEMO-0096 and DEMO-0362 sit under released section 0.4.0 but shipped
  2026-11-14/15 and their CHANGELOG entries are under [Unreleased]. Move
  them to the 1.1.0 section, or accept late-closed items.
  Raised by: review-ledger (5a) findings 1-3.
  Verified: git merge-base --is-ancestor a0b9261 HEAD: not an ancestor;
  ccf62e2 holds the subject. Items 2-3 taken from the ledger's lint run.
  Done 2026-12-22 (O7): DEMO-0367 names ccf62e2; DEMO-0096 and DEMO-0362
  moved to 1.1.0. Every item shipped since 1.0.0, this review's
  included, has a CHANGELOG entry or a line saying why it has none.
  Release note (2026-12-22): no CHANGELOG entry: documents only.
  **Layman:** Some project records point at a commit that no longer exists or leave out notes for finished work.
  Kind: doc-fix.
  Source: full-review-2026-12-06 (Document; batch O7).
  Lanes: roadmap/changelog.

- ✅ [DEMO-0476] **record --steps reads its steps file or standard input whole, with no size limit.**
  demoreel read_steps: "text = sys.stdin.read() if path == \"-\" else
  Path(path).expanduser().read_text(...)". The same defect DEMO-0376
  fixed in edit: /dev/zero or a huge file is read whole. Found checking
  the 2026-12-07 "Share the machine" rule 2 (stream large data) at
  claude-config's request.
  Fix: read at most a fixed number of bytes plus one and refuse past it,
  as cmd_edit does with SCRIPT_LIMIT. Test: --steps /dev/zero under
  ulimit -v is refused with the size message, not a MemoryError.
  **Layman:** Giving "demoreel record --steps" an endless or huge file makes it try to load all of it into memory.
  Kind: fix.
  Source: in-session-2026-12-07.

- ✅ [DEMO-0478] **pactl runs without the session's XDG_RUNTIME_DIR, so --audio from cron or SSH likely finds no sound server.**
  demoreel: pactl() runs pactl with the inherited environment. From cron or
  SSH without PAM there is no XDG_RUNTIME_DIR, so libpulse cannot find
  /run/user/<uid>/pulse/native. B3 (DEMO-0390) gave cage and wf-recorder
  runtime_dir(); pactl, ffmpeg's pulse input and the app's sound env did not
  get it. Not measured: first reproduce with env -u XDG_RUNTIME_DIR
  demoreel record --audio, then fix and add a gate check.
  **Layman:** Recording with sound may fail when demoreel is started by a timer or over SSH, because the sound tool is not told where the sound server is.
  Kind: fix.
  Source: user-request-2026-12-08.

- ✅ [DEMO-0479] **A film whose first clip runs just under a whole frame rate draws its picture at the whole rate and times its sound at the clip's, so they drift apart.**
  Severity: bug. demoreel: rate_text gives "30" for any rate within 0.01 of a whole number, so a first clip at 29.995 (5999/200) makes the pieces at 30 frames a second, while lengths, total, atrim and the music's fade-out use 29.995. Measured 2026-12-08 in ci.sh's "a film's -t keeps its last frame and its sound" stand-in: a 52002 s film's picture lasted 51993.35 s, 8.65 s short of its sound, about 0.6 s an hour. B6 (DEMO-0386) keeps the sound whole by giving the join the longer -t; the picture still ends early.
  Fix: one rate for both: time lengths and total from Fraction(rate_text(rate)), or give ffmpeg the clip's own rational.
  **Layman:** A long film made from a clip whose frame rate is a hair under 30 can end its picture before its sound.
  Kind: fix.
  Source: B6 review lane, 2026-12-08.

## Backlog

- ✅ [DEMO-0119] **Correct two stale facts: README says nothing is tagged, DEMO-0068 lists the old --gpu programs.**
  README.md § Versioning says "Nothing has been tagged yet, so everything
  sits under [Unreleased]". v0.1.1, v0.2.0, v0.2.1 and v0.2.2 are tagged.
  DEMO-0068 names xwayland-run and cage as the recommended --gpu packages.
  --gpu now needs cage, Xwayland and wlr-randr, and record --gpu also needs
  wf-recorder (README § Apps that need the graphics card). Found while
  answering the website session on 2026-09-28; the user has not yet said
  whether to fix them.
  Resolved (2026-09-28): README § Versioning now says each tagged release
  has its own section and unreleased changes sit under [Unreleased].
  DEMO-0068 now names cage, Xwayland, wlr-randr and wf-recorder.
  **Layman:** Two places in the notes still describe how things used to be, and need updating.
  Kind: doc-fix.
  Source: in-session-2026-09-28.

- 💭 [DEMO-0130] **Grow demoreel into a fully featured video editing tool.**
  Raised by the user on 2026-09-30 as an idea, not a decision: "I am just
  toying with the idea but we may be able to turn this into a fully
  featuring video editing tool in the future."

  Nothing is planned or designed. DEMO-0123 to DEMO-0129 are the light
  editing that is planned; this is what might lie beyond them.

  What it would reopen if taken up, all of it named out of scope today in
  README `What it will never do` and CLAUDE.md `Scope ceiling`: a
  timeline, transitions beyond a fade, zoom, sound mixing, and a way to keep a project
  between runs (a config or project file). DEMO-0123's new ceiling is
  written to hold those out, so taking this up means moving the ceiling
  again, with the user.

  Worth deciding first, if it comes back: whether a full editor is still
  demoreel, or a second tool that takes demoreel's files. The recorder's
  promises (private display, no prompts, safe to run twice at once) do not
  depend on any editing, and an editor's size would sit beside them in one
  file.
  **Layman:** An idea the user is toying with: one day, demoreel could become a full video editor, not only a recorder with light editing.
  Kind: feature.
  Source: user-request-2026-09-30.

- ✅ [DEMO-0138] **The versioning rules leave "playable" and "the exit status generally" undefined.**
  Filed from the DEMO-0133 gate, outside what that change touched; do
  not re-review, fold in directly, then gate the edit.
  1. `docs/standards/versioning-overrides.md`, What is not a breaking
     surface: pixel format is listed as unprotected "beyond the video
     remaining playable H.264", and "playable" names no player. The
     code pins `yuv420p`, which is what browsers play. One conformer
     ships a move off it as a PATCH, another as a break. Say what
     playable is measured against, or protect the pixel format.
  2. Breaking surfaces, "Exit behaviour on a blank recording, and the
     exit status generally": the body gives no rule for "generally". It
     names only tightening as breaking. Unsettled: loosening (a blank
     run exiting 0), which non-zero code, and the other failing exits
     in `vouch_for` (no video, an unplayable one, and the `--gpu`
     read-back). Both are the user's call on what is promised.
  3. Added from loop 9 of the same gate: Breaking surfaces, the
     default output name. The stamp's own format (`YYYYmmdd-HHMMSS`)
     is neither protected nor excluded; a glob survives a change to it,
     a script that sorts by name or parses the stamp does not.
  Put to the user 2026-09-30, not yet answered. Recommendations given:
  (1) protect playability: a move to a pixel format browsers cannot
  play is breaking; (2) protect exit status both ways: a run that
  failed and now succeeds, or the reverse, is breaking; (3) protect
  only the default name's prefix and ending, not the stamp's format.
  Each answer changes the document, which is a gated standard.
  Answered (2026-10-01): the user took all three recommendations.
  (1) a pixel format browsers cannot play is breaking; (2) exit status
  is protected both ways; (3) only the default name's prefix and ending
  are protected, not the stamp's format. Next: edit the standard, gate
  the edit.
  Resolved (2026-10-01): all three answers written into
  versioning-overrides.md and gated, three loops to a calm cap (loop-log
  rows 10 to 12). The exit-status answer is written as: a run that
  succeeded and now fails is breaking, unless an exclusion names the
  cause; a `record` run one of vouch_for's checks fails must not start
  succeeding; any other failure (a crash, a refused flag) may. Taken
  literally, "either direction" made every crash fix breaking, which both
  lanes found. Filed from the gate: DEMO-0139.
  **Layman:** Two phrases in the rules on what counts as a breaking change can be read two ways; say which is meant.
  Kind: doc-fix.
  Source: review-contract-2026-09-30 versioning-overrides loop 8.

- ✅ [DEMO-0139] **The versioning rules do not say whether the met display-paths condition is part of the 1.0 exit.**
  Filed from the DEMO-0138 gate, loop 3 (row 12), outside what that
  change touched. `docs/standards/versioning-overrides.md` § Reaching
  1.0 gives one exit condition (outside use of a recorded video), then
  keeps the previous, met condition (all three display paths exercised
  by a step that fails on a flat frame): "what it required still
  governs the gate", "not a condition still being waited on", and "a
  skip for one of those reasons does not withdraw the condition". One
  conformer cuts 1.0.0 on the first line alone while a --gpu or Flatpak
  step is broken; another stays at 0.x. Say in one sentence whether the
  path requirement binds the version or only the gate. Gate the edit.
  Resolved (2026-10-01, 5230748): the user chose that the display-paths
  requirement binds the gate, not the version. MAJOR waits on outside
  use alone; a broken step still stops a 1.0 release through the
  pre-push gate. Gate rows 13-15 converged at loop 3, also naming whose
  page counts for the exit condition and naming GIMP as the Flatpak
  step's app.
  **Layman:** The rules for when demoreel reaches version 1.0 can be read two ways; say which is meant.
  Kind: doc-fix.
  Source: review-contract-2026-10-01 versioning-overrides loop 12.

- 💭 [DEMO-0140] **Grow demoreel into a full video editing suite, after the queued work.**
  The user decided this on 2026-10-01: no rush, and every item already
  queued is finished first. Starting it means changing the scope lines
  that rule an editor out today: CLAUDE.md § Scope ceiling and README.md
  § What it will never do. Under the user's global CLAUDE.md rule 14 those
  are a change of direction, and the gate runs before anything is built.
  No spec, no design, no order yet.
  Broken out (2026-10-02, user request): DEMO-0141 to DEMO-0162, in
  section 2.0.0 — A full video editor. The user asked for the editor to
  be as user friendly as possible; DEMO-0142's spec makes that its first
  design goal, and DEMO-0143 and DEMO-0162 carry it.
  **Layman:** demoreel will one day become a complete video editor, but only after everything already planned is done.
  Kind: feature.
  Source: user-decision-2026-10-01.

- ✅ [DEMO-0165] **A stop issued straight after launching a run once missed it, on a busy machine.**
  The gate step `stop ends a run started with -d 0` failed once at about
  12:56 on 2026-10-02: `no recording named 'gatestop' is running`. It
  passed on the run before and the run after. Measured afterwards:
  registration takes about 0.2s against STOP_GRACE's 1.0s. Twenty tries
  with all 12 CPUs saturated gave no failure, and the disks were idle when
  checked. The Ants Terminal test suite and a Chrome recording were running
  at the time. Cause unproven. If it recurs, capture `iostat` and `uptime`
  at that moment before changing STOP_GRACE.
  Measured 2026-10-07 at load 21-22 on 12 CPUs: a record run takes
  0.20-0.40s from launch to the point where it registers (timed as a run
  refused at the libx264 check, which sits just before it). About half of
  that is has_libx264(), which runs `ffmpeg -hide_banner -encoders` inside
  prepare(), before claim_name and write_state: 0.10-0.19s per call at that
  load. So a miss needs the run's start to be several times slower again,
  which fits memory pressure evicting ffmpeg's libraries. Still unproven.
  If it recurs, one fix that does not touch STOP_GRACE is to register
  before the ffmpeg check.
  Recurred 2026-10-15 at about 09:40, in the gate's ubuntu:24.04 re-run
  (podman), right after the --packages step's ten container installs.
  The native run of the same gate passed the step minutes earlier. Load
  at the start of the gate was 1.35; iostat and uptime were not captured
  at the miss.
  Fixed 2026-10-16. Cause shown: an ffmpeg 3s slow to list its encoders
  made a stop sent straight after launch miss the run, as in the gate.
  record now asks ffmpeg about libx264 and pulse input after the run is
  stoppable, not before. New gate step "stop finds a run whose ffmpeg is
  slow to answer" fails on the old order and passes on the new. The user
  chose (2026-10-16) to fix this rather than move the step out of the
  push gate, as claude-config had asked.
  **Layman:** Once, the automatic checks asked a recording to stop so quickly that it was not found; it has not happened again.
  Kind: investigate.
  Source: in-session-2026-10-02.

- ✅ [DEMO-0171] **`demoreel check` says --gpu is ready when wf-recorder's ffmpeg libraries have no libx264.**
  Found 2026-10-08 after installing Packman's ffmpeg 9.0.1 (DEMO-0170).
  `check` asks the ffmpeg program for libx264, and for --gpu only that
  the programs exist. wf-recorder does not run ffmpeg: it loads
  libavcodec itself, here openSUSE's libavcodec.so.62 (8.1.2-6.1), which
  has no libx264. `check` said "--gpu: ready" and the gate's --gpu step
  then failed with wf-recorder's "Failed to find the given codec:
  libx264". Fix: ask the libavcodec wf-recorder links whether it has
  libx264, and skip the gate's --gpu step when check says --gpu is not
  ready.
  Plan (2026-10-08, user-approved; no code written yet). Red already
  seen: `demoreel check` printed "--gpu: ready" with Packman ffmpeg
  9.0.1 installed, and the gate's --gpu step then failed.
  Approach, proved by a throwaway python3 -I probe on this host:
  `ldd $(which wf-recorder)` gives /lib64/libavcodec.so.62; ctypes
  CDLL of it, avcodec_find_encoder_by_name(b"libx264") is NULL, while
  ffmpeg's /lib64/libavcodec.so.63 returns non-NULL; a made-up encoder
  name is NULL on both; python3 links no libavcodec.
  1. In demoreel, beside has_libx264: linked_library(program, stem)
     parses ldd, None if it cannot tell; has_encoder(library, encoder)
     uses ctypes, True if it cannot tell (has_libx264's convention).
     Add `import ctypes`. cmd_check only, --gpu backend only, when
     wf-recorder is present: one new tr() message naming the library.
     Not in prepare(): it would lengthen the time before a run
     registers (DEMO-0165).
  2. ci.sh --gpu step: also skip, printing check's reasons, when
     `./demoreel check` reports "--gpu: NOT READY".
  3. ci.sh test: has_encoder on ffmpeg's linked libavcodec is True for
     libx264 and False for a made-up name; linked_library of python3
     is None. Runs on GitHub and in the Ubuntu image.
  4. ./ci.sh --pot, and translate the one new message in all 16
     po/*.po catalogs (INV-5: none missing, none fuzzy).
  Then: build wf-recorder from source into ~/.local against Packman's
  ffmpeg 9 (user chose this over releasing with --gpu skipped), check
  that `demoreel check` says --gpu ready, push, look at a --gpu vkcube
  frame, then cut 0.4.0.
  Resolved (2026-10-08): check now asks the libavcodec wf-recorder
  loads (linked_library, has_encoder) and says "--gpu: NOT READY"
  naming it; red then green on this host (.so.62). The gate's --gpu
  step skips when check says so. New ci.sh step tests both helpers.
  One new message, translated in all 16 catalogs. Building
  wf-recorder against ffmpeg 9 is machine setup, not this item.
  **Layman:** The readiness check could say GPU recording works when the recorder it uses cannot write the video.
  Kind: fix.
  Source: in-session-2026-10-08.

- ✅ [DEMO-0176] **`demoreel check` says --gpu is ready when wf-recorder cannot even start.**
  Found 2026-10-10. A system update installed Packman's libavcodec63
  (9.0.2-1699.3.pm.1). openSUSE's wf-recorder 0.6.0+git4-1.8 needs
  symbol version LIBAVCODEC_63.1, which that build lacks, so
  `wf-recorder --version` fails at load. `demoreel check` still
  printed `--gpu: ready`: it reads wf-recorder's linked libavcodec for
  libx264 (DEMO-0171) but never runs wf-recorder. So ci.sh's --gpu step
  did not skip, and the full gate failed on `record --gpu` with
  "wf-recorder could not start recording".
  Fix: have check run wf-recorder once (e.g. --version) and report
  --gpu NOT READY with its stderr when it fails. A new message needs
  all 16 catalogs.
  Shipped 2026-10-10: start_failure runs `wf-recorder --version`; a
  failure adds the existing "could not start recording" and "It said"
  messages, so no new translation. ci.sh step "check says --gpu is not
  ready when wf-recorder cannot start" fakes the loader error on a test
  PATH: red before the fix, green after. Full gate exit 0, Ubuntu step
  included; --gpu step now skips here on its own rule.
  **Layman:** The readiness check can say GPU recording works when the recorder program is broken, so the failure shows up only when you try to record.
  Kind: fix.
  Source: in-session-2026-10-10.

- ✅ [DEMO-0189] **versioning-overrides.md still promises every video stays silent, which 0.7.0 changed.**
  docs/standards/versioning-overrides.md, § What is not a breaking
  surface, protects "the video remaining H.264 that a web browser plays,
  silent, and in an .mp4". Since DEMO-0177 a film keeps its clips' sound
  by default, and `record --audio` adds sound (DEMO-0106). That break is
  why 0.7.0 is a MINOR. Restate what is now promised about sound: when a
  video has it, and which flag or script line decides. It is a
  standard, so the change runs through review-contract.
  Shipped (2026-10-11), a6dfd92..e1ff0db: whether a video has a sound
  track is a protected surface (record --audio; a film's clip sound or
  music; sound off and --no-sound), the music and level lines are part of
  the edit script's promise, and the encoder bullet promises a
  browser-playable sound format instead of silence. Gated by
  review-contract rows 16 to 18, cap reached.
  **Layman:** The rules page about what counts as a breaking change still says videos are always silent; it needs to describe the new sound behaviour.
  Kind: doc-fix.
  Source: in-session-2026-10-11 cut-release 0.7.0.

- ✅ [DEMO-0190] **versioning-overrides.md's --gpu skip list leaves out ci.sh's third skip reason.**
  docs/standards/versioning-overrides.md, § Reaching 1.0, lists the --gpu
  step's prerequisites as programs and a render node. ci.sh has a third
  skip: "demoreel check says --gpu is not ready" (DEMO-0171, the case
  where every program is present and wf-recorder still cannot record).
  A reader judging a skip against the list would call that one
  unsanctioned. Found by a lane during the 2026-10-11 gate, outside the
  change it gated. A standard, so the edit runs through review-contract.
  Shipped (2026-10-11) in 3049b72: § Reaching 1.0 now names `demoreel
  check` not saying `--gpu: NOT READY` among the --gpu step's
  prerequisites. No gate: it records what ci.sh already does.
  **Layman:** The rules page lists the reasons the GPU test may be skipped, and it is missing one.
  Kind: doc-fix.
  Source: review-contract-2026-10-11 versioning-overrides row 18.

- ✅ [DEMO-0192] **memory_cap limits virtual memory, which a windowed trailer exceeds at 4 GB while using far less.**
  memory_cap sets RLIMIT_AS to half the machine's memory, at least 4 GB.
  RLIMIT_AS counts address space ffmpeg reserves, not what it uses.
  Measured 2026-10-11 on this machine (12 threads), four 1600x1000
  scenes with crossfades at 1600x1000: plain clips need 2-3 GB of
  address space at a 0.83 GB resident peak; the same in windows
  (DEMO-0183) need 4-5 GB at 1.32 GB resident. At 1920x1080 the
  windowed film needs 4-6 GB. So on a machine with 8 GB or less, where
  the cap is 4 GB, such a trailer fails with ffmpeg's "Could not open
  encoder before EOF". MALLOC_ARENA_MAX=2 saved about 1 GB only.
  Options to weigh: a cap on resident memory instead (cgroup or a
  watchdog on RSS), a higher floor, or fewer ffmpeg threads. The cap
  exists to stop a runaway graph (14 GB in six minutes); whatever
  replaces it must still do that.
  Resolved 2026-10-14: a cap on resident memory. memory_cap() is now half
  the machine's memory with no floor, and run_capped polls the film's
  ffmpeg's VmRSS every 0.25 s, killing it past the cap; make_film then
  dies saying so (one new message, 16 catalogs). RLIMIT_AS is gone, so a
  caller's own ulimit -v still applies and nothing else limits address
  space. Red: the old script under the 4 GB an 8 GB machine gave it
  failed a four-scene windowed 1920x1080 trailer. Green: the new one,
  with its cap set to that machine's 4 GB, made it whole at a 1.66 GB
  peak. Gate step fin_s68 holds both halves; a copy counting VmSize
  fails it.
  **Layman:** On a computer with little memory, a trailer with several windowed scenes may fail even though it needs little real memory.
  Kind: investigate.
  Source: in-session-2026-10-11 DEMO-0183 build.
  Lanes: finishing.

- ✅ [DEMO-0193] **Run the finishing checks side by side, each in its own copy of the inputs.**
  Asked for by the user on 2026-10-12: CI speed-ups that cannot flake, mindful
  of this machine's resources. The finishing checks time nothing, so a busy
  machine makes them slower, never wrong; the recording checks stay one at a
  time (DEMO-0042, DEMO-0120). FIN_JOBS at a time (at most 4, or the core
  count), each at nice 10 in its own copy of the inputs, printed in order.
  Measured locally: 245 s one after another, 65-68 s side by side, four runs
  green. Isolation found one hidden dependency (K.mp4, now a shared input).
  GitHub's run on 2026-10-12 spent 110 s of its 320 s gate here. Not taken:
  the 62 s translation step and the rest are recordings; GitHub's install
  (23 s) already skips man-db.
  **Layman:** The checks for the video-editing commands now run four at a time, so the pre-push check and GitHub's are quicker.
  Kind: perf.
  Source: user-request-2026-10-12.

- ✅ [DEMO-0196] **Verify record --gpu --audio and update README's line saying wf-recorder does not start here.**
  README's sound status says `--gpu --audio` is not yet verified
  because wf-recorder does not start on this machine. That was written
  before this machine's wf-recorder was rebuilt and Packman's
  libavcodec62 arrived (DEMO-0174); the full gate's --gpu recording step
  ran on 2026-10-13. Record --gpu --audio once here, check the sound is in
  the video and not on the speakers, then correct the line. Noticed
  while building DEMO-0174, not fixed there (outside its change).
  Resolved 2026-10-14. This machine's wf-recorder had broken again after
  an ffmpeg update; rebuilt per the usual recipe, and --gpu -- vkcube showed
  a shaded cube. record --gpu --audio with the gate's three-tone app: all
  three players' streams on the run's own sink, three tones in an AAC 48 kHz
  stereo track. Sync measured with the gate's flash-and-beep app: 50-132 ms
  late, filed as DEMO-0201. README's status line, start_wf_recorder's
  docstring and DEMO-0106 sections 4.3, 6 and 13 now say so.
  **Layman:** Check that recording a 3D app with its sound works, and fix the README sentence that says it could not be tested.
  Kind: doc-fix.
  Source: in-session-2026-10-13.

- ✅ [DEMO-0198] **obs-status.sh reads a state marked about to change as final, and fails before OBS has built.**
  Measured 2026-10-14 on the first real submit of 0.9.0: straight after
  obs-submit.sh, osc results printed "broken*" for every target, and
  obs-status.sh failed on its first poll with "no logfile". osc results
  -v showed "outdated (was: broken: no source uploaded)": the state
  predates the upload and a rebuild was queued. pending() strips the
  trailing * before matching, so a stale state reads as final. Fix: treat
  any state ending in * as pending. Proof of the fix is that same first
  poll waiting instead of failing.
  Lanes: packaging.
  Fixed in 81a3be3 (2026-10-14): a state ending in * counts as
  pending. Proved red then green against a stand-in osc printing that
  morning's twelve broken* lines.
  **Layman:** The script that waits for the openSUSE build servers stops too early and reports a failure that is not real.
  Kind: fix.
  Source: in-session-2026-10-14.

- ✅ [DEMO-0199] **check gives Mageia Fedora's RPM Fusion command, and README gives Leap Tumbleweed's Packman address.**
  Found by the cold review of DEMO-0068's spec on 2026-10-14, outside
  the amendment it gated, so filed here rather than fixed in the run.
  (1) Mageia 10's /etc/os-release says ID_LIKE="mandriva fedora", so
  distro_family() returns dnf and x264_advice prints "Fedora's
  ffmpeg-free leaves it out. Enable RPM Fusion, then: sudo dnf swap
  ffmpeg-free ffmpeg --allowerasing". Mageia's own route to a libx264
  ffmpeg is not yet measured. Measured:
  podman run mageia:10 grep ID_LIKE /etc/os-release. The OBS target's
  expected text, "this ffmpeg has no libx264", never tests the advice.
  (2) README § Install's Packman line uses the openSUSE_Tumbleweed path.
  Leap 16.0 needs .../suse/openSUSE_Leap_16.0/ (measured 2026-10-14:
  that path gives an ffmpeg with drawtext and libx264). DEMO-0068's
  INV-6 now excuses Leap's text line on the strength of Packman, so a
  Leap user following README gets the wrong repository. The 16
  quick-start pages mirror the line.
  Lanes: check, docs.
  User, 2026-10-14: this is next, ahead of other queued work, because
  Leap 16.0's place on OBS rests on users reaching Packman (DEMO-0068
  INV-6's one exception). Before writing Mageia's advice, measure in a
  clean mageia:10 container how a Mageia user gets an ffmpeg with
  libx264; do not write it from memory.
  Resolved 2026-10-14. Measured in a clean mageia:10 container:
  core's ffmpeg has no libx264; tainted's has. check now prints, on
  Mageia: sudo dnf install dnf5-plugins; sudo dnf config-manager setopt
  mageia-<arch>-tainted.enabled=1 updates-<arch>-tainted.enabled=1;
  sudo dnf distro-sync ffmpeg. Those three, run in the container, give
  an ffmpeg with libx264. targets' Mageia line now expects "dnf
  distro-sync ffmpeg", so --obs-check fails there until a release with
  the fix is on the openSUSE Build Service. README and the 16
  quick-start pages give Tumbleweed and Leap 16.0 their own Packman
  lines; Leap's ran clean in opensuse/leap:16.0 (libx264 and drawtext).
  Mageia's install command names Fedora packages: filed as DEMO-0200.
  **Layman:** On Mageia and openSUSE Leap, demoreel's advice for getting a full ffmpeg points at the wrong place.
  Kind: review-fix.
  Source: review-contract-2026-10-14 DEMO-0068 spec loop 6.

- ✅ [DEMO-0200] **check's install command on Mageia names Fedora's packages, which Mageia does not have.**
  Found while fixing DEMO-0199. Mageia 10's ID_LIKE names fedora, so
  install_hint uses PACKAGES["dnf"]. Measured 2026-10-14 in a clean
  mageia:10 container with dnf repoquery --whatprovides: ffmpeg,
  xdotool and pulseaudio-utils resolve; xorg-x11-xauth,
  xorg-x11-server-Xvfb, cage, xorg-x11-server-Xwayland, wlr-randr and
  wf-recorder resolve to nothing. check printed "Install with: sudo dnf
  install xdotool xorg-x11-xauth cage xorg-x11-server-Xwayland
  wlr-randr wf-recorder". Measure Mageia's real names before writing
  them; some of the --gpu programs may not be packaged at all.
  Resolved 2026-10-14. Measured in a clean mageia:10 container (dnf repoquery
  --whatprovides, every repository enabled): xauth is xauth, Xvfb is
  x11-server-xvfb, Xwayland is x11-server-xwayland; ffmpeg, xdotool and
  pulseaudio-utils match Fedora; cage, wlr-randr and wf-recorder are in no
  Mageia repository. PACKAGES has a mageia row, which DISTRO_FAMILIES finds
  by ID before ID_LIKE's fedora. install_hint names programs the row lacks
  in a new message ("This distro has no package for ..."), translated in
  all 16 catalogs. README and the 16 quick-start pages carry Mageia's lines.
  Old and new script side by side in mageia:10: old asked for Fedora names,
  new asks for Mageia's and names the three it lacks.
  **Layman:** On Mageia, the command demoreel suggests for installing missing programs asks for packages under names Mageia does not use.
  Kind: fix.
  Source: in-session-2026-10-14 DEMO-0199.
  Lanes: check.

- ✅ [DEMO-0202] **On a slow machine, check says ready when it could not tell whether ffmpeg has libx264.**
  has_libx264() returns True when `ffmpeg -encoders` times out
  (CALL_TIMEOUT, 10 s since 14d5af9): "cannot tell; let the recording
  itself say what is wrong". For record that is a deliberate choice, but
  `demoreel check` then prints "ready". Seen 2026-10-14 at load 24.8 on
  12 CPUs with several gates running: the pre-push --packages step's
  Fedora from-source check printed "record and shot: ready" and, for
  --gpu, "this ffmpeg has no libx264", and failed expecting the libx264
  line for both (log ~/.local/state/cc-job/demo0199-push.log, the
  original DEMO-0199 session's). check should report "could not tell"
  as its own answer, as SampleError does for the blank check (DEMO-0033),
  not fold it into ready.
  Resolved (2026-10-15): has_libx264() answers None on a timeout; check
  reports "could not tell whether this ffmpeg has libx264" as NOT READY
  on the record, --gpu and finishing lines, and record and edit still go
  ahead. ci.sh step "check says when it could not tell whether ffmpeg
  has libx264".
  **Layman:** On a very busy computer, the setup check can say everything is ready when it actually ran out of time checking.
  Kind: fix.
  Source: in-session-2026-10-14 DEMO-0199 push.
  Lanes: check.

- ✅ [DEMO-0203] **On a slow machine, check says --audio is ready when it could not tell whether ffmpeg reads from a sound server.**
  DEMO-0202's shape, one probe over: has_pulse_input() returns True when
  `ffmpeg -devices` times out, and audio_problems() then reports
  "--audio: ready". Found while fixing DEMO-0202, not seen failing. The
  fix is the same: a third answer for check, while record --audio still
  goes ahead on it.
  Fixed 2026-10-16. has_pulse_input() answers None on a timeout; check's
  --audio line says it could not tell, and record --audio goes ahead on
  it. The check step's slow ffmpeg is now slow on -devices too, and
  check printed "--audio: ready" under it before the fix. The new line's
  16 translations are drafts, not yet checked by DeepSeek or Gemini.
  **Layman:** On a very busy computer, the setup check can say sound recording is ready when it actually ran out of time checking.
  Kind: fix.
  Source: in-session-2026-10-15 DEMO-0202.
  Lanes: check.

- ✅ [DEMO-0204] **ci.sh could print a short summary instead of every step's output.**
  A gate's whole log lands in a session's context when it is read. A
  --quiet mode printing one PASS/FAIL/SKIP line per step, plus the full
  output of a failing step only, would keep that out. The pre-push hook
  already writes the full log to a file.
  Resolved (2026-10-15) by a simpler route than a quiet mode: `./ci.sh
  --summary LOG` reads a saved gate log and prints the step count, every
  skipped step, and on a failure only the failing step (its last 60
  lines). The gate's own output is unchanged. CLAUDE.md tells sessions
  to use it.
  **Layman:** The automatic checks print a lot of text, and an AI session pays to read it; a short summary would be cheaper.
  Kind: chore.
  Source: token-ideas-2026-10-15.

- ✅ [DEMO-0205] **Let shot keep only one region of the picture, with --region x,y,w,h.**
  Asked for by doom-ants, Rolodex and rusty-psn through the 2026-10-15
  token survey: doom-ants measured six PNGs of 190K-420K characters as
  95% of one session's reads. Needs the user's word first: README
  § What it will never do rules out crop now, and DEMO-0151 puts cropping
  a clip in 2.0.0. A region of a still taken at capture is narrower than
  that, but it is the same word. Today a caller can crop the PNG with
  ffmpeg before reading it.
  User 2026-10-15: build it. Their words: "Cropping makes sense to add as
  a feature. Not sure why cropping isn't allowed. It is up to the person
  using this app to get the image / video they require." So the README
  § What it will never do line against crop goes, for stills and for
  video (video cropping is DEMO-0151). That README edit is a contract
  change: gate it with review-contract before building.
  Shipped 2026-10-16. README gated first (readme-loop-log rows 22-23,
  converged at loop 2). The whole screen is saved in the shot's own
  folder and checked there; only a passing picture is cut and written to
  -o. A rectangle that does not fit, or is not four whole numbers with w
  and h above 0, stops the run before the app starts. Four new messages,
  drafted in all 16 catalogs; their check is DEMO-0210. Video cropping
  stays DEMO-0151.
  **Layman:** A screenshot could hold just the part of the app being checked, so a session reading it pays for a small picture instead of a big one.
  Kind: feature.
  Source: peer-request-2026-10-15 ants-terminal-95 token survey.
  Lanes: shot.

- ✅ [DEMO-0208] **Check the two new messages' translations with Gemini in Chrome.**
  The user said "check now" on 2026-10-15; it stopped because the Claude
  in Chrome extension was not connected. The messages: the libx264
  timeout line from ee853fc (DEMO-0202) and the -d help line from
  4d7ff8b and c3ef6f8, in all 16 po files. A list of both, per language,
  is in /mnt/Emulators/claude-scratch/gemini-check.txt. Method: the
  memory note translation-check-via-gemini. A flag like -a stays a
  separate word; a changed msgstr needs msgfmt -c and the full gate.
  Done 2026-10-15. Gemini passed 26 of 32 lines. It flagged the libx264
  line in ar, es, he, pt_BR, zh_CN and zh_TW for "asking" ffmpeg as if
  it were a person; each now uses the word for a query. The catalogs
  stay drafts: a Gemini pass is not a native check (DEMO-0060).
  **Layman:** Have a second AI read the newest translated messages, so wrong wording gets caught.
  Kind: chore.
  Source: user-request-2026-10-15.
  Lanes: po.

- ✅ [DEMO-0209] **The gate's closed-terminal step deletes every new shot folder, another session's included.**
  ci.sh step "a closed terminal finishes the video and leaves nothing
  running" removes each shot-* folder that appeared during its own shot.
  A shot another session takes at the same time makes one too, and the
  step removes it under that run. Found while fixing the same step's
  Xvfb count, which matched other sessions' servers by name and failed
  the gate on 2026-10-16 (now matched by process ancestry). Not seen
  failing. A fix: remove only the folder the step's own shot names in
  its output, which the step already reads from the terminal.
  Fixed 2026-10-16. The step reads its own shot's folder from its Xvfb's
  -auth path and removes that one alone. Shown: a folder made while the
  step's shot ran was deleted by the old step and kept by the new one.
  **Layman:** A test that tidies up after itself could delete a screenshot's working folder belonging to another session running at the same moment.
  Kind: fix.
  Source: in-session-2026-10-16 DEMO-0165.
  Lanes: ci.

- ✅ [DEMO-0210] **Check DEMO-0203's new message in all 16 catalogs: DeepSeek for zh_CN, zh_TW, ja, ko; Gemini for the rest.**
  The msgid "could not tell whether this ffmpeg can read from a sound
  server: asking it took over {seconds}s." went in as drafts in 8c8d31d.
  Each draft follows its catalog's libx264 "could not tell" line and its
  "has no pulse input" line. User 2026-10-16: DeepSeek
  (https://chat.deepseek.com/) for the Chinese catalogs, and try it for
  ja and ko; Gemini for the others. Blocked on 2026-10-16 by the Chrome
  extension not being connected (/chrome, Reconnect extension). A pass
  improves a draft; it does not confirm one (docs/specs/DEMO-0060).
  Added 2026-10-16: DEMO-0205's four new messages need the same pass:
  the shot --region help line, "--region takes x,y,w,h in whole pixels,
  ...", "--region {region} does not fit inside the {size} picture." and
  "could not cut the --region rectangle out of the picture."
  Done 2026-10-16. Gemini (12 catalogs) and DeepSeek (zh_CN, zh_TW,
  ja, ko) passed every error-message draft. The shot --region help
  line was moved to each catalog's own help-line form in he, it, pl,
  pt_BR, ru and ko; both models agreed. DeepSeek's zh swap of 画面
  for 图片 was declined: messages 4 and 5 and "could not take the
  picture." already use 画面. Drafts improved, not confirmed.
  **Layman:** The one new sentence in every language still needs a second check by another AI before it is as good as the rest.
  Kind: doc-fix.
  Source: in-session-2026-10-16 DEMO-0203.
  Lanes: po.

- ✅ [DEMO-0211] **Let motion look at one region of the video, with --region x,y,w,h.**
  The website session's biggest token cost is reading frame sheets as
  images to find when part of a video changes. motion already answers
  "where does it stand still" in text; with --region it answers that for
  one rectangle, the same x,y,w,h form shot --region takes (DEMO-0205).
  Cropping is allowed since the user's 2026-10-15 ruling. Tell
  ants-projects-hub-website when it ships.
  Shipped 2026-10-16. README gated first (readme-loop-log row 24,
  converged at loop 1). cmd_motion crops with exact=1 before the test
  and checks the rectangle with shot_region; ci.sh fin_s6r covers it.
  The new help line is drafted in all 16 catalogs and passed Gemini
  and DeepSeek on first reading.
  **Layman:** A session could ask when one part of a video changes and get a short list of times, instead of reading pictures of frames.
  Kind: feature.
  Source: peer-request-2026-10-16 ants-projects-hub-website via claude-config.
  Lanes: motion.

- ✅ [DEMO-0212] **Consider a frame sheet: several frames of a video, with their times, as one picture.**
  Asked for as video_frames {path, every_s | at[], crop?, scale}.
  Needs the user's word: README § What it will never do lets demoreel
  take a frame from a video, and says nothing of tiling several into one
  picture. The motion --region item above answers the same need in text,
  which costs a session far less; build that first and ask whether this
  is still wanted.
  User 2026-10-16: build it; it will be needed when demoreel becomes a
  full video editor, and adding a feature to README needs no review.
  Shipped as `demoreel sheet`: --every or --at, --region, --width,
  --columns, at most 100 frames, .png or .jpg, each frame's start time
  under it.
  **Layman:** One picture showing a video's frames side by side, each labelled with its time.
  Kind: feature.
  Source: peer-request-2026-10-16 ants-projects-hub-website via claude-config.
  Lanes: poster.

- 🚫 [DEMO-0279] **The three completion scripts each carry the same Python that lists running recordings.**
  completions/demoreel.bash, demoreel.fish and _demoreel each load the
  demoreel script as a module and call live_runs(), five identical lines
  with the same comment above them. A change to live_runs() needs all
  three edited. The gate's `demoreel stop |gatelive` line covers each
  shell, so a missed copy fails there; that is why this was queued, not
  fixed. The remedy the review proposed, a way for demoreel itself to
  print the running names, adds to the command line, which is a design
  decision rather than a readability fix.
  Dropped at the user's decision (2026-10-22). The gate's `demoreel stop
  |gatelive` line already fails on a missed copy, and the remedy, a new
  option to print running names, costs documentation, translations and a
  test for a few repeated lines.
  **Layman:** Tab completion after `demoreel stop` asks demoreel which recordings are running, and each shell's file holds its own copy of that question.
  Kind: review-fix.
  Source: review-readability completions/ 2026-10-21.

- ✅ [DEMO-0280] **ci.sh has shellcheck findings that nothing checks.**
  `shellcheck -x ci.sh` on 2026-10-21 reported warnings SC2046 (unquoted
  command substitution), SC2154 and SC2034, and notes SC2086, SC2016,
  SC2015 and SC2059. Many SC2086 sites look like deliberate word
  splitting (a variable holding several ffmpeg arguments), so each needs
  a judgement: quote it, use an array, or disable it with a reason, as
  the existing `# shellcheck disable=SC2086 # each case is several
  words` lines do. Then add a gate step that runs shellcheck on ci.sh,
  the hooks and packaging/ scripts, so the count stays at zero.
  Shipped 2026-10-21. Real fixes: the x264 options are an array, an eval
  became an associative array, unused read targets are `_`, and
  printf takes '%b' instead of a variable format. Deliberate word
  splitting and literal dollars are disabled on their line with the
  reason. New gate step "shellcheck" over ci.sh, .githooks/pre-push,
  packaging/install.sh and packaging/obs/*.sh, with shellcheck in
  CI_PACKAGES. SC2015 is excluded for the run: the gate's `test &&
  test || { fail; }` shape is intended, and Ubuntu's 0.9 flags lines
  of it that 0.11 accepts. PKGBUILD is left out.
  **Layman:** The script that tests demoreel has warnings from a shell-checking tool, and nothing runs that tool on it, so new ones can creep in.
  Kind: fix.
  Source: user-request-2026-10-21 (fix or file pre-existing warnings).

- ✅ [DEMO-0282] **The pre-push gate fails under host load: the package containers' demoreel check hits its 10s limits.**
  2026-10-22: ./ci.sh passed on the tree, the push's gate failed, and
  a second push's gate passed with no change. Only the last five lines
  were kept: a blank-display message, which several steps print on
  purpose. Ants Terminal's gate ran at the same time, so load is
  likely but unproven. Next time, push under cc-job so the log stays,
  and run ./ci.sh --summary on it to name the step.
  2026-10-22, a second push gate failed, log kept: the ubuntu
  from-source container's `demoreel check` said "could not tell whether
  this ffmpeg has libx264: asking it took over 10s", while five
  containers ran at once. ci.sh now starts ffmpeg once untimed before
  that check. ./ci.sh --packages then passed all ten runs; the race was
  not reproduced on demand, so the fix is not proven. Whether the first
  failure (on 948579c) had the same cause is unknown. Close this if no
  push gate fails this way again.
  2026-10-22, push of b85b743, log kept (cc-job push284): failed again
  after ddc3c3c's warm-up. In the packages step, debian and arch
  `demoreel check` said "could not tell whether this ffmpeg has libx264:
  asking it took over 10s" and "Xvfb did not start"; fedora passed.
  Load average ~15 from another session's C++ container build. The same
  day a full ./ci.sh had its Ubuntu leg fail its first smoke recording
  (unfinished file) beside the package builds, then pass alone. So the
  warm-up is not enough: the container checks' fixed limits fail under
  host load. Not closed.
  2026-10-22, bc9031e: run_check asks demoreel check up to three times
  after a time limit. Pushed through the gate, but no retry fired on
  either push run (load had fallen to ~6), so the fix is not yet seen
  working under load. One of those runs failed instead on
  download.opensuse.org timing out in the opensuse-source container, a
  mirror fault; the next passed. Still open: the Ubuntu leg's smoke
  recording failing under load (unfinished file). Close once a push
  under load shows a retry note and passes.
  2026-10-22: bc9031e's GitHub run failed before ci.sh started. The
  apt install step hit its 15-minute limit on a slow Ubuntu mirror. It
  says nothing about the retry; the next push's run is the first test.
  2026-10-29, gate on PR #1 (cc-job pr1-gate): every host step passed,
  then the Ubuntu leg's first smoke recording failed with "ffmpeg could
  not start recording" and no ffmpeg output, beside the package builds.
  Re-run alone (cc-job pr1-parity) it failed later instead, at --cursor:
  "the display did not give up a frame within 10s". Load average 31:
  another session's Vestige C++ build, a semgrep run, and two KDE
  filenamesearch kioworkers at ~70% CPU each for 30 minutes. So the
  fixed limits inside the Ubuntu leg fail under load too, not only the
  package containers'. The PR does not touch either path.
  2026-10-29, later: the push gate (cc-job push-0029b) started at load
  5.4 and failed the same way as 2026-10-22: the Ubuntu leg's first
  smoke recording left an unfinished file while the packages step ran
  beside it. The Ubuntu leg alone on the same tree (cc-job parity-main,
  load ~10) passed. So the packages step's own containers are enough
  load to fail it; running the two side by side (DEMO-0277) is the
  likely cause.
  2026-10-29, a88e583: the Ubuntu leg now runs after the packages step,
  in the foreground, not beside it. Its push gate (cc-job push-0029c,
  load ~8) passed: packages 178s, then the Ubuntu leg 271s. One pass
  proves little; close once a few more push gates pass with no Ubuntu
  leg failure.
  2026-10-30: GitHub CI passed for a88e583 (ci and packages jobs) and
  for f1a854a (ci; packages skipped, a roadmap-only change). GitHub has
  no local Ubuntu leg, and f1a854a's push ran the docs-only gate, so
  neither counts toward closing: the count of passing full push gates
  since a88e583 is still one.
  2026-10-30, push of 40cc7b6 (cc-job push-0030, load ~3): the full push
  gate passed, Ubuntu leg included. One step skipped: the real-Flatpak
  step, because GIMP was open on the desktop. Passing full push gates
  since a88e583: two.
  2026-10-30: 1b24baf's full push gate passed, the Ubuntu leg with it (301 s),
  with no Ubuntu-leg limit failure. Its failed runs before that push were a
  check of mine: an amix subtraction that reads -22 dB for a file against
  itself on ffmpeg 6.1.1, not this item's fault. Third full gate since a88e583.
  2026-10-30, push of e48d561 (cc-job push-0030c, load about 14 at the
  start, from another session's C++ build): the full push gate passed,
  the Ubuntu leg with it (305 s), with no Ubuntu-leg limit failure. One
  step skipped: the real-Flatpak step, because GIMP was open. Fourth
  full gate since a88e583, and the first of them under real load. GitHub
  CI also passed for 1b24baf.
  2026-10-30, push of a003a3d (cc-job push-0030d, load about 7 at the
  start, 11 to 12 later): the Ubuntu leg failed at --cursor, "blank at
  the end". Its xterm ran `sleep 10`, so a slow start-up can end the
  sleep as the recording ends. A sweep of sleep lengths on this machine
  reproduced it once in 11 runs, at 3.9 s with -d 3. Whether that is
  what happened in the leg is inferred: the log has no timings. This is
  a real demoreel race, not only a fixture: an app's window goes before
  its process, and a sample between the two reads blank with the app
  still running. Fixed: a blank sample gives the app CLOSING_GRACE to
  exit, and the fixture sleeps 60 s. The sweep then failed 0 of 21. This
  run does not count toward closing; the count stays at four, with this
  one failure, now of a different cause from the side-by-side one.
  2026-10-30, push of 9c7b008 (cc-job push-0030e, load about 14 at the
  start): the full push gate passed, the Ubuntu leg with it (317 s). One
  step skipped: the real-Flatpak step, because GIMP was open. Passing
  full push gates since a88e583: five, with one failure (a003a3d, the
  closing-app race, since fixed).
  2026-10-30, push of 4aa2a50 (cc-job push-0030f, load about 3): the
  full push gate passed, the Ubuntu leg with it (345 s). One step
  skipped: the real-Flatpak step, because GIMP was open. Passing full
  push gates since a88e583: six, with one failure (a003a3d). A full
  ./ci.sh in a worktree earlier the same day failed in its own new step
  on the Ubuntu leg, a fault in that check, fixed in 234f2ef; it was not
  a push gate and is not counted.
  2026-10-31, push of e327e89 (cc-job push-0031a, load about 4): the
  full push gate passed, the Ubuntu leg with it. One step skipped: the
  real-Flatpak step, because GIMP was open. Passing full push gates
  since a88e583: seven, with one failure (a003a3d). The same day, a
  worktree gate failed once on a sync check (57 ms against 40) at load
  about 7 and passed unchanged on re-run; it was not a push gate and is
  not counted.
  2026-10-31: d87f531's full push gate passed, Ubuntu leg included:
  eight passes, one failure since a88e583.
  2026-10-31: 6dc5b52's full push gate passed, Ubuntu leg included: nine
  passes, one failure since a88e583.
  2026-10-31: 1ff75a9's full push gate passed, Ubuntu leg included: ten
  passes, one failure since a88e583.
  2026-11-02: be05b2f's full push gate passed its Ubuntu leg. Two
  earlier attempts stopped: 7c4f75b failed on the Ubuntu leg for real
  faults in that code (a lost frame on ffmpeg 6.1.1, a test's memory
  limit), not a flake, and d54ff72 stopped on ruff.
  2026-11-03: the full push gate for c3141be (DEMO-0286) passed with its
  Ubuntu leg, no flaky failure.
  2026-11-04: review-tests found fixtures timed from their own start,
  not from demoreel's recording state, which can only fail under load:
  ci.sh steps near the old lines 7724, 7828, 8091 (a 40 ms sync bound at
  30 fps), 8105, 8337, 8546, 8837, 8900, 9180, 9317 and 9758. Candidate
  causes for this item. Details:
  ~/.local/share/demoreel-private-reviews/review-tests-2026-11-04/message-2.md
  § 3, dimension 5.
  2026-11-04: push of 87ab7d0 failed in "the --gpu backend records an
  app that needs the card": vkcube's recording had 52% new frames in the
  middle, and the stutter note fired. A heavy signal test of mine ran
  beside it, so load is the likely cause. Not reproduced.
  2026-11-04: push of 3000c30 failed in the same --gpu step at 31% new
  frames. Cause found: the GPU was 99% busy (gpu_busy_percent) with
  blender-5.2 at full load, and a hand-run vkcube on --gpu then gave
  41%. The stutter check needs an idle GPU; the gate cannot tell a busy
  card from a stuttering recorder.
  2026-11-04: the same 10 s limit failed a finishing check at load 29
  ("reading B.mp4 took over 10s", the no-sound-track check), passing on
  the tree minutes earlier. And the push gate's "--audio keeps sound and
  picture in step" failed at load 14-21 with the GPU quiet: 75 ms apart
  against the 40 ms bound.
  2026-11-05: "--audio keeps sound and picture in step" failed the push
  gate twice more (75 ms, then 164 ms apart, at load 14-20), and passed
  6 of 6 runs alone minutes later (15-30 ms), on the tree and on origin
  alike. It passed inside the gate once two sessions held their builds.
  So it is load, not code. Asking busy sessions for a 15-minute window
  works; each said yes.
  2026-11-05, later: the sync step failed once more at load 8 (55 ms),
  then passed (14 ms) on the retry minutes after. A quiet window from
  busy peers must last until git push returns: the Ubuntu leg reruns the
  recording steps, and one failed there after a window was released
  early.
  2026-11-05: 5e4c27b's full push gate (cc-job push-1105a, load about
  3-4) passed, Ubuntu leg included, the sync step with it. One step
  skipped: the real-Flatpak step, because GIMP was open.
  2026-11-14, closed. Four more full push gates passed since
  5e4c27b, each with its Ubuntu leg and packages step: 792c8a3,
  1db04e6, ed7517d and 8e0a483 (cc-job push-1109a, demo0365-push,
  push358, pushruff). 1db04e6's ran under heavy load: its finishing
  step took 1103 s against 178 s on ed7517d's, and its packages step
  562 s against 218 s. No cc-job log on this machine holds run_check's
  retry note, so the retry has never been needed. No push gate has
  failed under load since the 2026-11-05 sync-step failures. The load-sensitive fixtures review-tests named, and the busy-GPU
  stutter case, move to DEMO-0366.
  **Layman:** One automatic check failed once and passed on the next try, and nobody saw which check it was.
  Kind: investigate.
  Source: in-session-2026-10-22 DEMO-0206.

- ✅ [DEMO-0285] **An edit scene that plays several videos at once as side-by-side slices, frame for frame.**
  Asked for by the website session for the DOOM Ants trailer (APHW-0030),
  on the user's behalf; sample at
  /mnt/Games/Trailers/doom-ants-SAMPLE-B-same-view.mp4, reference code
  split_sample.py beside its footage. Wants: N videos, frame N of each in
  one output frame; refuse inputs differing in size, rate or frame count;
  a chosen part of each; a timed eased slide between sets of slices;
  borders; a label per slice, clipped to it; sound lines as now; 5 x 1080p
  at 60 fps within memory, sources off /tmp.
  README § What it will never do rules this out today: "Two clips are on
  screen together only while one scene changes into the next", and only
  the listed things may move. So it needs a scope lift through the review
  gate first, as DEMO-0182 was, and the user's decision. Not to be built
  before both.
  User, 2026-10-30: take this after the security pass (DEMO-0094) and
  before the whole-project audit (DEMO-0095). It starts with the scope
  lift through the review gate, as DEMO-0182 did.
  Scope lifted in 804242e. Spec accepted 2026-11-02, after its two
  review loops: docs/specs/DEMO-0285-split-scene.md. The last fixes are
  read by no reviewer, so the build is their reader. Nothing built yet.
  Built in 7c4f75b, d54ff72 and be05b2f. The full gate with its Ubuntu
  copy passed, and GitHub run 41491343960 passed. The website session
  has been told it is ready to try. Baseline figure: DEMO-0300.
  **Layman:** Show the same moment from several recordings next to each other, split by borders, for a comparison trailer.
  Kind: feature.
  Source: peer-request-2026-10-30 APHW-0030.

- ✅ [DEMO-0286] **Decide the website session's other trailer asks: click rings, themed backgrounds, text at any position, full-frame zoom.**
  From the same request. tools/trailer.py in the website session does these
  today, and taking them would retire it. Crop is DEMO-0151 already (1.6.0).
  README rules out cursor highlighting permanently and only the zoom,
  background and text uses it lists; arrows and callouts are DEMO-0233
  (1.2.0). Each needs the user's decision before any work.
  User, 2026-10-30: take all four: full-frame zoom, text at any
  position, click rings and themed backgrounds, in the same scope lift
  as DEMO-0285. Click rings need README's cursor-highlighting line
  reworded. Crop stays DEMO-0151.
  Scope lifted in 804242e. Spec accepted 2026-11-02, after its two
  review loops: docs/specs/DEMO-0286-trailer-effects.md. A ring still
  showing when a held clip's own frames end is refused (the review's
  call, kept in the main session 2026-11-02). Nothing built yet.
  Shipped 2026-11-03 in c3141be. Full push gate with its Ubuntu copy
  passed, nothing skipped; ./ci.sh --finishing also passed on ffmpeg
  6.1.1 in the CI image before the push. Each of spec § 7's mutations
  was run and turned its step red.
  **Layman:** Choose which of the other effects in the website's own trailer script demoreel should take over.
  Kind: feature.
  Source: peer-request-2026-10-30 APHW-0030.

- ✅ [DEMO-0287] **On Ubuntu 24.04's xdotool, two clicks at one spot end the run as a display that stopped answering.**
  Found while fixing DEMO-0094. On xdotool 3.20160805.1, a second
  `mousemove --sync` to the same spot with a window under it never returns
  (measured). Likely fix: skip --sync when the pointer is already there.
  This predates DEMO-0094.
  2026-11-05: 210f12d. Reproduced in the ubuntu:24.04 image and fixed; a
  gate step covers it.
  **Layman:** A script that clicks the same place twice can fail on Ubuntu.
  Kind: fix.
  Source: review-code-2026-10-30 DEMO-0094.

- ✅ [DEMO-0288] **Find out whether Ctrl+C during a shot prints a traceback.**
  Seen while fixing DEMO-0094, unmeasured: `shot` has no SIGINT handler.
  2026-11-05: measured, no. A SIGINT to a shot's group at 0.2, 0.6, 1.2,
  2 and 3 s (display starting, app starting, settling) gave exit 1, a
  message and no traceback, and no display left. Each kept its folder,
  which is DEMO-0295.
  **Layman:** Pressing Ctrl+C while taking a picture may show an ugly error.
  Kind: investigate.
  Source: review-code-2026-10-30 DEMO-0094.

- ✅ [DEMO-0289] **A wrapper script whose first process exits ends the recording at once, though its child still draws.**
  Seen while fixing DEMO-0094, not changed. The run reads the leader's
  exit as the app closing. Decide whether the group's life should count.
  2026-11-05: settled by DEMO-0351, measured. `sh -c 'xclock & exit 0'`,
  and the same with the child starting 1 s late, each recorded the whole
  -d 2 (21 frames): an exit 0 that leaves a process in the app's group is
  waited for. A wrapper that exits 3 still fails, as an app's failure
  should.
  **Layman:** Recording an app through a launcher script can stop straight away.
  Kind: investigate.
  Source: review-code-2026-10-30 DEMO-0094.

- ✅ [DEMO-0290] **--app-log with process substitution fails: /dev/fd resolves to a pipe name that does not exist.**
  `--app-log >(cmd)` fails, because the path resolves to `pipe:[..]`.
  Older than DEMO-0094's path walk, and the walk keeps it. Found while
  closing the output-paths subject.
  2026-11-05: 0e77df3. The walk ends at a pipe's /proc entry, and the
  app log writes through the run's own descriptor.
  **Layman:** Sending an app's output straight into another command, rather than a file, does not work.
  Kind: fix.
  Source: review-fix DEMO-0094 2026-10-31.

- ✅ [DEMO-0291] **A film whose first scene is one frame long, followed by a clip, fails with no reason given.**
  `card 0.2` at 5 frames a second, then a clip: "ffmpeg could not make the
  film" and nothing more. Older than DEMO-0094, which found it while
  closing the untrusted-input subject.
  2026-11-05: 9495e99. concat gave a one-frame scene no length; frames
  are numbered after it now.
  **Layman:** A very short title card before a clip stops the film from being made, and the message does not say why.
  Kind: fix.
  Source: review-fix DEMO-0094 2026-10-31.

- ✅ [DEMO-0292] **The next real release must prove the new release workflow works.**
  DEMO-0094 split release.yml in two. Only a real release can prove: the
  two jobs and the artifact handed between them; attest from the second job
  with the same sourceRepositoryDigest; github.sha on a release event; the
  refs/tags/ checkout; gh with the job tokens; concurrency; pulls of pinned
  images on GitHub's runner. Before a release, run ./ci.sh --release-images.
  Close after the first release's run and download checks pass.
  Closed 2026-11-11 by the 1.0.0 release. release.yml run 43103121157
  passed, build and release jobs, after ./ci.sh --release-images. The
  five downloaded files passed SECURITY.md's three checks: the tag
  verifies against GitHub's published signing key, every file matches
  SHA256SUMS, and every file, SHA256SUMS included, has a build record
  tied to v1.0.0's commit and release.yml.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** The safer release steps can only be fully tested by doing a real release.
  Kind: investigate.
  Source: review-fix DEMO-0094 2026-10-31.

- ✅ [DEMO-0293] **.githooks/pre-push makes its gate's worktree with mktemp -d on /tmp, which is RAM here.**
  Older than DEMO-0094, which found it while editing the hook.
  2026-11-05: 7f0529c. The hook's worktree goes under
  ~/.cache/demoreel-pre-push.
  **Layman:** The check before a push keeps a copy of the project in memory rather than on disk.
  Kind: fix.
  Source: review-fix DEMO-0094 2026-10-31.

- ✅ [DEMO-0294] **install.sh --uninstall leaves files a newer version dropped, and folders it made.**
  It removes the list in the checkout it runs from. Left open by DEMO-0094's release-chain subject.
  2026-11-05: da9c54e. An install from source keeps its own list;
  --uninstall reads it and removes the folders it made once empty.
  **Layman:** Removing a from-source install can leave a few old files behind.
  Kind: fix.
  Source: review-fix DEMO-0094 2026-10-31.

- ✅ [DEMO-0295] **Failed shots keep their folders in the state directory for good, in RAM.**
  A failed shot keeps its folder, now with its whole screen, so the caller can look. Nothing ever removes one. Removal needs a rule: a shot folder has no lock, so its age cannot prove no session is using it.
  Decided by the user 2026-11-09: yes, after 7 days, as recommended below.
  Recommendation: yes. At each shot's start, remove failed-shot folders
  older than 7 days, and have a running shot hold a lock in its own
  folder so a live one is never taken. A week leaves time to look at a
  failure; each folder holds one screen, and they live in RAM. README
  then says how long a failed shot's folder is kept.
  Shipped 2026-11-09: each shot removes shot-* folders untouched for 7
  days whose lock is free; a running shot locks its own folder
  (hold_shot_folder, remove_old_shots). README § shot says a failed
  shot's folder is kept a week. ci.sh checks both a real shot and the
  sweep's refusals.
  **Layman:** A screenshot that fails leaves a small folder in memory, and nothing ever clears it.
  Kind: fix.
  Source: review-code-2026-10-30.

- ✅ [DEMO-0296] **`demoreel check` builds a message from the translated fragment "record and shot".**
  A message is one or more whole sentences. The gate's fragment check does not reach it, because the translation step does not run `check`.
  2026-11-05: e2d9ae4. Each check line is one whole message; the
  fragments are gone from every catalog.
  **Layman:** One message in `demoreel check` is put together from pieces, which reads wrongly in some languages.
  Kind: fix.
  Source: review-code-2026-10-30.

- ✅ [DEMO-0297] **The refusal of a very wide line can overstate how many characters would fit.**
  The refusal itself is correct. The measuring strip clips the line, so its "about N would fit" comes out too high.
  2026-11-05: cc0f907. A cut-off line is measured again on a wider
  strip; the suggested size is in proportion.
  **Layman:** When a line of text is too wide, the suggested length can be too long.
  Kind: fix.
  Source: review-code-2026-10-30.

- ✅ [DEMO-0298] **spec_lint reports a missing plain-language header on the older specs.**
  The layout is newer than those specs. Either add the header or record that older specs are exempt.
  2026-11-05: the header was added to all seven, not an exemption: the
  summaries are what a non-programmer reader needs. spec_lint is clean.
  **Layman:** Older design documents lack a plain-language summary that newer ones have.
  Kind: doc-fix.
  Source: review-code-2026-10-30.

- ✅ [DEMO-0299] **When a film comes out short of its planned frames, say so instead of printing a blank reason.**
  run_film_ffmpeg dies with 'ffmpeg could not make the film.' and an empty
  second line when the only fault is the frame count: ffmpeg said nothing and
  the file is valid. Seen on ffmpeg 6.1.1 on 2026-11-02, before DEMO-0285's
  spare frame. It should name the frames made and planned. A new message needs
  ./ci.sh --pot and --add-message.
  2026-11-05: 9495e99. A short film says frames made and planned.
  **Layman:** A failed film can stop with no reason shown; it should say how many frames it made and how many it should have made.
  Kind: fix.
  Source: found-building-DEMO-0285-2026-11-02.

- ✅ [DEMO-0300] **Give the edit-split row in ./ci.sh --perf its baseline figure.**
  DEMO-0285 INV-13 is unproven: perf_measure has the row, but
  docs/perf-baseline.tsv has no figure, so --perf prints 'no baseline' for it.
  The machine's load was too high on 2026-11-02. --perf refuses a load of 10 or
  more. Run ./ci.sh --perf-baseline on a quiet machine, before a release.
  2026-11-05, GPU idle, load 5-7: ./ci.sh --perf against the 2026-10-30
  baseline said nothing is over 1.5 times it (cc-job perf-1105). Then
  ./ci.sh --perf-baseline wrote the file at 73243ab with an edit-split
  row: 25.58 s CPU, 886 MB peak (the --perf run minutes before measured
  26.1 s and 877 MB). The other rows moved by under 10% in CPU, edit-24
  down from 121 to 114 s. DEMO-0285 INV-13 now has its figure.
  **Layman:** The speed and memory check has no starting figure for split-screen yet, because the machine was too busy to measure it fairly.
  Kind: test.
  Source: found-building-DEMO-0285-2026-11-02.

- ✅ [DEMO-0346] **A fast draft render of an `edit` script at a low size and frame rate.**
  Offered by editly (fast mode) and auto-editor. Useful before the
  editor exists.
  2026-11-05: met with the options edit already has, not a new flag.
  README § edit (f924709) gives the recipe, -s 400x250 -r 10 for 1600x1000
  clips: a three-scene film took 7.1 s at full size and 2.2 as a draft.
  A --draft flag that works out the shape itself is the step after, if
  wanted; the catch it would remove is that -s must keep the clips' shape.
  **Layman:** Check a film in seconds before the real render.
  Kind: feature.
  Source: research-2026-11-03.

- ✅ [DEMO-0350] **The translators' note on the no-window refusal still says push or zoom.**
  DEMO-0286 let zoom work with no window, so only push reaches
  \"{word} acts on a clip's window\" in check_scene. Its translators'
  comment still says \"{word} is push or zoom\". Fixing it changes the
  template and every catalog's comment: run ./ci.sh --pot after.
  Also found then: script_number's \"takes a number of seconds\" is
  the message for a negative text x/y, as it already was for size.
  2026-11-04: f5f8c14 fixed the note; ./ci.sh --pot rewrote the
  template. The second finding above (script_number's seconds message
  for a negative x/y) is not fixed: it needs a new message in every
  catalog, and is folded into DEMO-0359.
  **Layman:** A note for translators describes a message wrongly since zoom stopped needing a window.
  Kind: doc-fix.
  Source: review-fix-2026-11-03.

- ✅ [DEMO-0360] **msgfmt -c warns that every catalog lacks four standard header fields.**
  Each po/*.po gives four warnings under msgfmt -c: PO-Revision-Date,
  Last-Translator, Language-Team and MIME-Version are missing (measured
  2026-11-05, the same on HEAD before DEMO-0296). The gate passes, as
  they are warnings. MIME-Version 1.0 can simply be added. The other three
  name people or dates: decide what a draft catalog says there before
  anything is written, and keep personal details out of this public
  repository. ./ci.sh --pot and --add-message may need to keep them.
  2026-11-05: MIME-Version 1.0 added to the template (./ci.sh --pot
  writes it) and to every catalog. msgfmt -c now gives three warnings
  per catalog, not four. PO-Revision-Date, Last-Translator and
  Language-Team stay absent by decision: they would name people or dates
  in this public repository, and demoreel reads none of them.
  --add-message already filters those warnings.
  **Layman:** The translation files are missing a few standard lines at the top that the translation tools expect; harmless, but noisy.
  Kind: chore.
  Source: found-2026-11-05 DEMO-0296.

- ✅ [DEMO-0361] **GitHub CI fails when the Ubuntu mirror crawls: the install step times out before the gate starts.**
  Run 42073616861 (5e4c27b, 2026-11-05): "Install the programs demoreel
  needs" hit its 15-minute limit while azure.archive.ubuntu.com served
  packages at tens of KB/s, with several "Ign:" retries. The local push
  gate had passed the same commit. The same stall hit bc9031e on
  2026-10-22. The stall is in the package downloads, after apt-get
  update, so caching the .deb files (actions/cache on a key built from
  ./ci.sh --ci-packages) would skip it on a warm cache. Measure first
  (local-gate.md § 9: one lever per change, before and after). Also
  consider a second mirror. The failed job was re-run.
  2026-11-08, 59a7da6: the .deb files go to ~/apt-archives, cached by
  actions/cache v6.1.0 on a key of the package list's hash and the ISO
  week. Measured on GitHub: cold run 42508158811 found no cache,
  fetched 73.3 MB in 4 s, saved 69.8 MiB; warm run 42509229010
  (workflow_dispatch) restored it in 2 s and fetched "0 B/73.3 MB".
  The install step took 22 s cold and 19 s warm: unpacking dominates
  when the mirror is fast, so the gain is the stall, not the time.
  Still on the mirror: apt-get update's 13 MB of indexes, and the
  first run of each week fetches what Ubuntu changed. The stalls seen
  were in the package downloads. A second mirror was not tried: one
  lever per change.
  **Layman:** Sometimes GitHub's download server is so slow that the checks never get to run, and the run shows as failed though nothing is wrong.
  Kind: fix.
  Source: found-2026-11-05 DEMO-0358.

- 💭 [DEMO-0363] **After 2.0.0, find out what today's features would take on Windows.**
  The user, 2026-11-09, made precise: the Windows version they asked for
  is the 2.0.0 editor (DEMO-0364). Today's features, recording and the
  finishing commands, are investigated for Windows only after 2.0.0
  ships. Recording rests on Linux-only parts: Xvfb, xdotool, flock, and
  cage with Xwayland for --gpu. The finishing commands need only ffmpeg
  and ffprobe, and fc-match for a font; if the editor draws with the
  same engine, they may reach Windows with it.
  Then:
  1. Check whether the finishing commands run on Windows as they are,
     and what stops them if not.
  2. Find whether Windows offers a private display an app can be
     recorded and driven on, with no prompt, keeping the real desktop
     out of frame. Without one, Windows recording cannot meet
     CLAUDE.md's non-negotiable requirements.
  3. A Windows recorder would be a third display backend, which
     CLAUDE.md rules out. Changing that rule is the user's decision,
     once step 2 has an answer.
  **Layman:** After the full editor ships, see whether demoreel's recording and editing commands can run on Windows.
  Kind: investigate.
  Source: user-request-2026-11-09.

- ✅ [DEMO-0358] **Speed up the slowest gate checks the 2026-11-04 test review measured.**
  review-tests 2026-11-04 dimension 12, from the 2026-10-31 log:
  fin_s76 takes 50.7 s; px.py's one() decodes every frame; two
  recordings run in series in one 18 s step; eight smaller ones.
  Time them again on a quiet machine before changing anything.
  2026-11-05: the speed items DEMO-0359 carried join this one: the
  no-output check makes a 1600x1000 card and a 12 s join to check a name;
  the music step rebuilds its control film on each of four tag runs; the
  piece-name link check joins a 30 s film to plant one link; the tag check
  makes ten scenes where four make two pieces; the translation step's
  stdout and status runs go one at a time. Time on a quiet machine first.
  2026-11-05, CI tuning (local-gate.md § 9, asked by claude-config):
  ci_report over 30 days found the ci job's median rising from 5m12s to
  9m35s over its newest five passing runs (40m budget); the gate step
  itself took 9m18s in run 41979111121. That growth is this item's. The
  two near-budget findings were single stalls: the apt install hit 15m
  once (bc9031e, a slow mirror) and the packages step 25m once
  (ddc3c3c); normally they take 16 s and about 2 min. The apt install is
  16 s on a normal run. The cache lever is not settled here: see
  DEMO-0361, filed when the next run failed on the same stall. The local
  push gate's slowest steps
  on 5e4c27b: the Ubuntu leg 519 s, the finishing checks 272 s, the
  packages 239 s.
  2026-11-09, quiet machine (load under 1, GPU 12%), full gate green
  on 4065a15 in about 24 min: the Ubuntu leg 465 s, the finishing
  checks side by side 172 s, the packages 163 s, translation stdout and
  status 56 s, the -o move and retake 40 s. Slowest finishing checks:
  a file name is a name 48 s, a tag is never a measurement 21 s, the
  5.25 GB film 18 s, drawn backgrounds 17 s. The Ubuntu image is 18
  days old: rebuild it (./ci.sh --parity-build) before timing anything.
  User's conditions, 2026-11-09: every speed-up lands in both the local
  gate and GitHub CI, which must stay in step; nothing flaky, so each
  changed check passes several runs in a row before it lands; local
  speed-ups respect the machine's resources (12 cores, 31 GB, shared
  with other sessions), so cap how much runs at once.
  2026-11-09, after rebuilding the Ubuntu image: the leg alone took 459 s.
  Inside it the finishing batch keeps its four cores full (420 s of checks
  in 113 s), so its wall time falls only with less work. 1097c73: the
  translation stdout step runs its commands four at a time, 55.4 s to
  36 s alone, eight passes in a row, same 157 messages. c7391dd (the
  user chose it, 2026-11-09): with eight cores or more the leg starts
  with the gate on the last four and the gate takes the rest; it is read
  before the packages step, never beside it. Four full gates in a row
  passed in 12.5, 13.0, 15.3 and 12.9 min, against about 24; the gate
  waited 0.1 s at most for the leg. Not done: the -o retake step (40 s,
  nine recordings sharing one -n and one folder count, left serial for
  its flake risk) and the finishing checks' work cuts listed above.
  2026-11-09: paused by the user's choice, to prepare 1.0.0. The full gate
  now takes about 13 min, against about 24. Left: the -o retake step and
  the finishing checks' work cuts above. Moved to the backlog.
  2026-11-12: the finishing checks' work cuts landed. The music
  control film is made once, not four times; the no-output check's cards
  are 320x240 at 10 and half a second, and its join is 7 s, not 12; the
  planted-piece and tag checks join four scenes, which still make two
  pieces (film_pieces measured [[0, 1, 2], [3]]); fin_s76 is two checks,
  registered first; px.py's one() selects its frame and stops, 54 cases
  byte-equal with the old read. ./ci.sh --finishing at load 5-8: 237 s
  before, then 189, 183 and 193 s, three passes in a row. Left serial by
  judgement, for their flake risk under load (DEMO-0282): the -o retake
  step's nine recordings, and the sound step's record and shot.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** Make the automatic checks faster.
  Kind: perf.
  Source: review-fix-2026-11-04 DEMO-0095.

- 📋 [DEMO-0168] **Translate the manual page, once its English has settled near 1.0.**
  Split from DEMO-0064, which translated the messages and --help. The
  user chose on 2026-10-02 to translate the manual page later: until it
  settles, every change would need ten more edits. Decide the layout
  (man/<code>/demoreel.1, where a package installs it) and how the gate
  checks each copy against the English.
  Decided by the user 2026-11-09: after 1.0.0. The page still changes,
  and each change would need edits in every language.
  Decided by the user 2026-12-23: after 2.0.0, since 1.2.0 to 2.0.0 each change
  the page.
  **Layman:** `man demoreel` will be translated too, but only near 1.0, so each change to the manual doesn't need ten more edits.
  Kind: doc.
  Source: user-decision-2026-10-02.

- 💭 [DEMO-0120] **Consider running ci.sh's recording checks in parallel.**
  local-gate.md section 9's test-parallelism lever, the one not taken on
  2026-09-28. Measured then on GitHub: install 24 s, ruff 4 s, the gate
  124 s, nearly all of it recordings run one after another. Safe only
  where checks share no state: each needs its own --name, and several
  checks time things (DEMO-0078's frozen display, the countdown) and
  would flake on a loaded machine. Measure before and after, one lever
  per change, and run the changed gate repeatedly before trusting it.
  Not taken now because 2.5 min per push is already cheap on a public
  repository and the flake risk is real.
  **Layman:** The automatic checks spend about two minutes making test recordings one after another; running some side by side could cut that.
  Kind: perf.
  Source: claude-config-request-2026-09-28.

- ✅ [DEMO-0366] **Gate fixtures that time themselves from their own start can fail falsely on a busy machine.**
  Split from DEMO-0282 when it closed. review-tests 2026-11-04
  (dimension 5) found fixtures timed from their own start, not from
  demoreel's recording state: the step-timing, hold, drag, --settle,
  stop-during-steps and sync checks among them. Their line numbers in
  that review are stale; the review is at
  ~/.local/share/demoreel-private-reviews/review-tests-2026-11-04/message-2.md
  § 2. None has been seen failing yet. Also here: the --gpu stutter
  check cannot tell a busy card (gpu_busy_percent near 100) from a
  stuttering recorder (2026-11-04, blender at full load); it could
  skip, saying why, when the card is busy.
  Shipped 2026-11-15 (4cb6611). Six fixtures now wait for the run's
  recording state or for what they watch: blank-until-second-half,
  resize-once, the sync flash, the held-key and drag stops, and the
  stop-latency check (second-slowest of ten). The memory-cap check's
  hang guard went 15 s to 60 s after failing at load 30. The --gpu
  stutter half skips, counted, at 90% card busy or more. The
  signal-during-start check needs no recording state and was left. Full
  gate green at load 13-20.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** Some automatic checks measure time from the wrong starting point, so a busy computer can make them fail when nothing is wrong.
  Kind: test.
  Source: DEMO-0282-2026-11-14.

- ✅ [DEMO-0367] **The gate's sound-and-picture sync step still fails when the machine is busy.**
  "--audio keeps sound and picture in step" failed the push of 78c07b4
  on 2026-11-15 at load 21 (85 ms apart against the 40 ms bound). The
  same tree passed the full gate minutes earlier. DEMO-0282 (shipped)
  logged the same failure at load 8-21 and settled on quiet windows,
  not a fix. Find whether the offset is in the recording (then it is a
  real defect under load) or in the fixture's own timing, which
  review-tests 2026-11-04 flagged; fix the one it is.
  2026-11-18: failed the push of ccf62e2 at load 15-16 (44 ms
  apart); the full gate on the same tree passed it minutes earlier
  (1 ms apart).
  2026-11-18: failed the full gate on DEMO-0090's tree at load 16-22
  (50 ms apart); the same tree passed it at load under 3 an hour later.
  2026-12-07: again in the local gate at load 21 (another project busy):
  sound and picture 57 ms apart against the 40 ms limit, flash 1.333s,
  beep 1.391s. Unrelated tree change (batch S3).
  2026-12-11 (batch B9): measured, and the offset is in the recording.
  An instrumented copy of the fixture logged when it flashed and when its
  beep left for pacat. Recorded niced on two cores (10,11), as the gate
  runs: idle, 6-19 ms apart. With four equal-priority busy loops on those
  cores: 54, 70, 75 and 240 ms, the beep late each time. The fixture
  handed the beep over 20-30 ms after the flash in every run, idle or
  loaded, and two of the late runs had no feeder underrun at all. With
  pacat itself moved off the loaded cores, 47 and 70 ms in two of four.
  So a starved ffmpeg stamps the pulse input late; the fixture's own
  timing does not explain it. Next: say whether the shift (pulse start
  minus x11grab start, finish_audio_video) or drift during the run
  carries it, e.g. two flashes a few seconds apart, then fix there.
  2026-12-23: two causes. The picture, not the sound, was late: opening
  the pulse input stalls x11grab, and the frames it then grabbed at once
  pushed every later frame one slot on. An fps filter now lays the
  picture out by each frame's time. And the fixture's own beep came up to
  155 ms after its flash under load, so the step now compares the video
  with the times the app noted. Fixed recorder: 9 of 9 at load 13-33;
  the old one failed 3 of 6.
  **Layman:** A test that checks sound lines up with the picture fails when other programs are busy, so a correct change can be blocked from going out.
  Kind: test.
  Source: gate-failure-2026-11-15.

- 📋 [DEMO-0368] **GitHub's packages job fails while openSUSE's Tumbleweed mirror is part-way through an update.**
  Run 44383344269 (dbf27a8, 2026-11-18), both attempts, about 20
  minutes apart: the opensuse-test container stopped at "Repository
  'openSUSE-Tumbleweed-Oss' is invalid", a repodata file "not found on
  medium" (primary.xml.zst, then appdata.xml.gz). Debian, Fedora,
  Arch and Ubuntu passed; the local gate's packages step had passed
  the same tree. Options to measure, one at a time: retry the refresh
  with a wait, or point the container at a fixed Tumbleweed snapshot
  repository. Re-run the job once the mirror settles.
  2026-12-02: again on run 46970640436 (1b7432a), both attempts three
  minutes apart: appdata.xml.gz "not found on medium". The ci job
  passed; the local gate's packages step passed the same tree.
  2026-12-11 (B10): the packages container now reads openSUSE's
  repositories up to three times, two minutes apart, then turns off
  their refresh so no later install reads a mirror mid-update
  (zypper_refresh in ci.sh, with a stand-in check). Not yet seen against
  a real half-updated mirror, so this stays open until a GitHub packages
  run either passes one or fails again; if it fails again, try the
  snapshot repository next.
  2026-12-23: the four GitHub packages runs since the retry was added (B10)
  all passed, and none met a half-updated mirror: their logs hold no "could
  not read the repositories" line. So the retry is still unproven there and
  this stays open. Nothing to build until a run meets one.
  2026-12-23: a fourth failure, run 51270037463 (502656b): cdn.opensuse.org
  timed out on appdata.xml.gz in all three tries, so the retry alone is not
  enough. A re-run three minutes later passed. Commit 8624232: the third try
  now reads openSUSE's newest dated snapshot
  (download.opensuse.org/history/<date>), whose files never change and which
  another server delivers. In the real container, after two forced failures,
  it refreshed and installed a package. Stays open until a GitHub run meets a
  bad mirror and passes by it, or none has failed this way by 1.1.0.
  2026-12-23: 8624232 is on main; GitHub run 51297848848 passed, with no bad
  mirror met.
  **Layman:** When openSUSE's download server is half-updated, the openSUSE package test cannot install anything, and the run shows as failed though nothing is wrong.
  Kind: fix.
  Source: found-2026-11-18 DEMO-0092.

- ✅ [DEMO-0371] **A recorded app shares the user's session D-Bus, so a file dialog can show the user's real drive names in the video.**
  Vestige's run showed a KDE file dialog listing the user's real drives.
  Ask: launch the app under dbus-run-session by default, with an
  opt-out flag. Today the record-demo skill tells callers to do this by
  hand, for helper apps only. Tell claude-config when it ships.
  Shipped 2026-12-07. Measured first: the drives come from UDisks on the
  system bus, so a private session bus alone (dbus-run-session included)
  still listed every one in a KDE file dialog; only cutting the system
  bus hid them. User's decision 2026-12-07: both by default, opt-out
  --desktop-bus. A run now starts its own dbus-daemon (not
  dbus-run-session, which would take the app's pid and exit status) with
  the run's environment, points DBUS_SYSTEM_BUS_ADDRESS at a socket
  nothing makes, and ends the bus on every exit path. dbus-daemon is now
  a required program in every package. Gate: a step proves the app's
  session bus is private, live and gone after the run, its system bus
  leads nowhere, and --desktop-bus gives the caller's back; red on the
  old code. Left, in SECURITY.md: a program that dials the desktop's
  socket in XDG_RUNTIME_DIR by name, as systemctl --user does, still
  reaches it.
  **Layman:** An app being recorded can still talk to the user's desktop services, so private details such as drive names can appear in the video.
  Kind: security.
  Source: peer-request-2026-12-06 (Vestige via claude-config, CFG-0947).

- ✅ [DEMO-0372] **record --events reports when each -a/--steps step ran, as its offset from the first frame.**
  Shape asked: a `step` event carrying the step text and its offset in
  seconds from the first frame, so cut points can be found without
  `motion`. Tell claude-config when it ships.
  Shipped in 412246f; claude-config told.
  **Layman:** The event log will say at what second of the video each scripted step happened, so cut points are easy to find.
  Kind: feature.
  Source: peer-request-2026-12-06 (Vestige via claude-config, CFG-0947).

- ✅ [DEMO-0477] **A long XDG_RUNTIME_DIR makes every run fail: the private D-Bus socket's path passes the kernel's 108-byte limit.**
  Measured 2026-12-08: shot with XDG_RUNTIME_DIR set to a folder of about
  70 characters failed at start with "dbus-daemon: Failed to start
  message bus: Socket name too long" (DEMO-0371's bus lives in the run's
  folder under the state directory). /run/user/<uid> is short, so a
  desktop session does not meet it; a caller who points
  XDG_RUNTIME_DIR elsewhere, as the gate's shot_aside does, can.
  Fix: put the bus socket under a short path of the run's own (or an
  abstract socket), or refuse early naming the limit. Test: a run with
  a long XDG_RUNTIME_DIR records.
  **Layman:** If your system's runtime folder has a long path, recording fails at the start because a socket name gets too long.
  Kind: fix.
  Source: found-in-session-2026-12-08 (batch B1 red run).

- ✅ [DEMO-0480] **With --cursor, an app's widgets that set no pointer of their own show X's bare root cursor, a black X, instead of an arrow.**
  Severity: bug. Xvfb's root window has no cursor set, so a GTK4 app recorded with record --cursor shows the X11 default 'X' over every widget that sets no cursor of its own. Reported by the rolodex session 2026-12-09 (inbox message 3131), on demoreel 1.0.0; XCURSOR_THEME=Adwaita did not help. Its workaround was in the app (set_cursor_from_name('default')).
  Fix to try: set the root window's cursor to left_ptr (as xsetroot -cursor_name left_ptr does) once the display is up, on both backends, then check a GTK4 frame shows an arrow. Measure first whether it needs --cursor only or every run.
  **Layman:** In a recording that shows the mouse pointer, the pointer can appear as a black X instead of the usual arrow.
  Kind: fix.
  Source: rolodex session, inbox message 3131, 2026-12-09.

- ✅ [DEMO-0481] **A long state directory stops every record and shot: the private D-Bus socket name is too long.**
  start_private_bus (DEMO-0371) has dbus-daemon listen in the run's folder
  (unix:dir=<state dir>/<run folder>). A unix socket path holds at most
  108 bytes, so a long XDG_RUNTIME_DIR fails the run before the app starts:
  "dbus-daemon did not start ... Failed to start message bus: Socket name
  too long", advising --desktop-bus, which gives up the private bus.
  Measured 2026-12-10: the full gate run with TMPDIR on
  /mnt/Emulators/.claude/Scratchpad/demoreel/b8/gate-tmp failed "the test
  tones play only on a run's private output" this way (the step's shot
  uses XDG_RUNTIME_DIR under $tmp). Fix: a short socket folder (a 0700
  directory made under /tmp or the runtime root, keyed to the run), or
  check the length and say so in words. Add a gate case with a long
  XDG_RUNTIME_DIR.
  **Layman:** If the folder demoreel keeps its files in has a long name, recording fails at the start instead of working.
  Kind: fix.
  Source: gate-failure-2026-12-10.

- ✅ [DEMO-0482] **Speed: sheet takes each frame with its own ffmpeg; one pass is about three times cheaper on a dense sheet.**
  Measured 2026-12-12 on a 20 s 1600x1000 testsrc2 file, sheet --every 2
  (10 frames): demoreel sheet 8.9 CPU s, 4.5 s wall; one ffmpeg reading
  the file once (select, scale, tile) 2.7 CPU s, 0.5 s wall.
  - One pass decodes the whole file, so it loses to per-frame seeks on a
  few frames far apart in a long video: choose by the frames asked for.
  - It must pick the same frame frame_at picks, and stay small in memory
  (DEMO-0408, the 6 GB cap note in cmd_sheet).
  From DEMO-0448.
  Shipped in f754819 and b2f64b9. A 20 s 1600x1000 file: --every 0.5 fell from
  31.6 to 4.0 CPU s, --every 2 from 9.2 to 3.4, with the same bytes.
  **Layman:** Making a contact sheet opens the video once per frame; reading it once would be several times quicker for closely spaced frames.
  Kind: perf.
  Source: full-review-2026-12-06 (O2 measurement, 2026-12-12).
  Lanes: finishing/film.

- ✅ [DEMO-0483] **Speed: a piece that starts with a crossfade redraws the whole earlier scene to keep its tail.**
  Measured 2026-12-12: 12 windowed 4 s clips joined by 0.5 s crossfades,
  pieces of PIECE_SCENES against one ffmpeg (PIECE_SCENES 100 in a
  scratch copy): 109 against 94 CPU s, 16% more. The same film with cuts:
  86 against 85, so the cost is the redrawn scenes alone.
  A fix draws only the frames from the crossfade's start; every effect of
  that scene timed from its start (text, zoom, push, rings) must keep its
  moment. ci.sh's pieces-against-one comparison holds the frames.
  From DEMO-0448.
  Shipped in f754819, corrected in b2f64b9: a tail was timed up to a tick
  early and could show the frame beside (60 fps in a 30 fps film, speed 2).
  12 crossfaded windowed clips: 148 to 132 CPU s. 150 cases of file, rate and
  scene then compared frame for frame, all the same.
  **Layman:** A film with crossfades is drawn about a sixth slower than it needs to be, because some scenes are drawn twice.
  Kind: perf.
  Source: full-review-2026-12-06 (O2 measurement, 2026-12-12).
  Lanes: finishing/film.

- 🚫 [DEMO-0484] **Speed: a zoom upscales its whole scene, not only the moments it zooms.**
  Measured 2026-12-12, an 8 s clip of a 1600x1000 file: no zoom 7.2 CPU
  s; a 1 s zoom 9.3; a zoom over all 8 s 12.2. Scaled by its share, the
  1 s zoom needs about 0.6 of its 2.1, so about 1.5 CPU s, 16% of that
  scene, goes on frames that show no zoom.
  zoom_filters scales every frame to 2x before zoompan. A fix confines the
  2x scale to the zoom's frames, with no visible step where it starts.
  From DEMO-0448.
  Tried 2026-12-23 and left out. The frames before the zoom were scaled once
  on a branch of their own: 10.7 CPU s fell to 8.5 on an 8 s clip whose zoom
  starts at 6 s, about 20%. But drawn at its own size, small text is sharp until the
  zoom starts and softens on that frame, by up to 64 levels of 255: the
  visible step this item rules out.
  **Layman:** A short zoom makes its whole scene slower to draw; only the zoomed part needs the extra work.
  Kind: perf.
  Source: full-review-2026-12-06 (O2 measurement, 2026-12-12).
  Lanes: finishing/film.

- ✅ [DEMO-0485] **Speed: on GitHub the packages job waits for the whole gate instead of running beside it.**
  Measured 2026-12-12 from run 46950371301 (2026-12-02): ci 8 min 51 s,
  then packages 2 min 12 s, 11 min 6 s in all. needs: ci in
  .github/workflows/ci.yml serialises them; DEMO-0068 § 4.4 says beside.
  The job uses needs.ci.outputs.mode to skip a documentation-only push,
  so running beside needs that mode worked out in the packages job too.
  The repository is public, so the extra job on a failed gate costs no
  paid minutes.
  From DEMO-0449.
  Shipped in d596495. GitHub run 51249110521: the packages job ran beside
  the gate, and the whole run took 8 min 13 s.
  **Layman:** Each GitHub check of a change takes about two minutes longer than it needs to, because two jobs run one after the other.
  Kind: perf.
  Source: full-review-2026-12-06 (O2 measurement, 2026-12-12).
  Lanes: packaging/release chain.

- ✅ [DEMO-0486] **Speed: .githooks/pre-push gates one commit twice when a branch and a tag point at it.**
  Read 2026-12-12: the hook loops over every pushed ref, so a branch and
  a tag at one commit run ./ci.sh twice, a whole gate each (8 min 51 s on
  GitHub, 2026-12-02). A new tag on a commit the remote already has lists
  no changed file and runs the full gate. Gating each distinct commit
  once is a plain saving. Whether a tag alone should re-gate is unstated:
  ask the user. Only clones without the machine-wide hook use this file.
  See the pre-push readability batch (O5).
  From DEMO-0449.
  Decided by the user 2026-12-22: pushing a tag alone does not run the gate again
  on a commit that already passed it.
  **Layman:** Pushing a release tag together with its branch runs the whole set of checks twice, and pushing a tag alone runs them again.
  Kind: perf.
  Source: full-review-2026-12-06 (O2 measurement, 2026-12-12).
  Lanes: packaging/release chain.

- ✅ [DEMO-0487] **The quick-start pages do not say that demoreel check may be unable to tell.**
  README § Install step 3 says `demoreel check` says ready, names what is
  missing, or says it could not tell and why (5247882). The step in every
  docs/quickstart/<code>.md gives only the first two. Add the third in each
  language, in the words of the catalog's "could not tell" messages, and
  have each line read by a second translator.
  **Layman:** The translated install pages leave out one of the three answers the check command can give.
  Kind: doc-fix.
  Source: debt-sweep-2026-12-22.

## Standing chores

Recurring work with no finished state. It is checked on a schedule and never
closes, so it sits outside every version heading.

- 📋 [DEMO-0010] **Keep CI's pinned versions in step with their latest releases.**
  CI pins ruff and the checkout action. Both are pinned AT their latest
  release rather than held below one, so no hold-ledger entry is owed
  under the dependency standard -- a pin at latest is not a hold.

  They still go stale on their own. The ruff pin must move with the
  version installed on the dev machine, or a local run and CI stop
  linting with the same tool, which is the one thing the shared gate
  exists to prevent.

  If either ever has to stay below its latest release, that becomes a
  hold and needs a ledger row naming what broke, at which version, and
  what would release it.
  Checked (2026-09-08): both pins are at their latest release, so nothing is
  owed today and the item stays open as the standing chore it describes.

  ruff is pinned at 0.16.6, which is what the machine has installed and what
  astral-sh/ruff reports as its latest release -- so a local run and CI lint with
  the same tool.

  actions/checkout is pinned by SHA 3d3c42e5aac5ba805825da76410c181273ba90b1,
  commented v7.0.1. Verified the comment rather than trusting it: the tag ref for
  v7.0.1 resolves to exactly that commit, and v7.0.1 is the latest release.

  Neither is held below its latest, so no hold-ledger row is owed.
  Checked (2026-09-19): ruff moved 0.16.6 -> 0.16.8, its latest release,
  in ci.sh and in the machine's pipx install together. actions/checkout is
  still v7.0.1, its latest. The item stays open as the standing chore.
  Checked (2026-10-02): ruff moved 0.16.8 -> 0.16.10, its latest
  release, in ci.sh and in the machine's pipx install together; `ruff
  check . demoreel` clean with it, and the parity image rebuilt for the
  new pin. actions/checkout is still v7.0.1, its latest. The item stays
  open as the standing chore.
  Checked (2026-10-21): ruff moved 0.16.10 -> 0.17.1, its latest
  release, in ci.sh and in the machine's pipx install together; tried
  first in a throwaway venv, `ruff check . demoreel` clean, parity
  image rebuilt, full gate green. actions/checkout is still v7.0.1,
  its latest. A third pin now falls under this item: actions/attest in
  release.yml (DEMO-0084), at v4.2.2, its latest; both SHAs resolve to
  their commented tags. The item stays open as the standing chore.
  Checked (2026-11-12): ruff moved 0.17.1 -> 0.17.4, its latest
  release, in ci.sh and in the machine's pipx install together; tried
  first in a throwaway venv, `ruff check . demoreel` clean, parity
  image rebuilt. The five actions (checkout v7.0.1, cache v6.1.0,
  upload-artifact v7.0.2, download-artifact v8.0.2, attest v4.2.2)
  are each at their latest release, and each SHA resolves to its
  commented tag. The item stays open as the standing chore.
  Checked (2026-12-11): ruff moved 0.17.4 -> 0.17.7, its latest release,
  in ci.sh and in the machine's pipx install together; tried first in a
  throwaway venv, `ruff check . demoreel` clean, parity image rebuilt,
  full gate green. The five actions (checkout v7.0.1, cache v6.1.0,
  upload-artifact v7.0.2, download-artifact v8.0.2, attest v4.2.2) are
  each still their latest release. The item stays open as the standing
  chore.
  Checked 2026-12-23: ruff 0.17.7 -> 0.17.8 (f44ce02). The five GitHub actions
  are still at their latest releases.
  **Layman:** Two version numbers are written down in CI and will go stale unless someone bumps them.
  Kind: chore.
  Source: user-request-2026-09-07.

- 📋 [DEMO-0164] **At each release, send Ants Terminal the tag, the script's sha256 and the po/ files.**
  Ants Terminal bundles demoreel pinned by tag and hash (DEMO-0163) and
  takes the files from the git tag. Send the tag, `sha256sum demoreel` at
  that tag, and each po/*.po with its hash, to the Ants Terminal session
  (slug ants-terminal). Through 1.0.0 at least, per the user.
  **Layman:** Every new demoreel version is passed to Ants Terminal, so its bundled copy keeps up.
  Kind: chore.
  Source: DEMO-0163-2026-10-02.

- ✅ [DEMO-0169] **The Ubuntu leg's smoke length check fails when other sessions load the machine.**
  Measured 2026-10-02. The smoke step wants a `-d 5` video of 5.0 to
  5.5 s. Inside the parity container (taskset to 4 cores) with host
  load 13 to 20, two pushes failed it at 9.33 s and 7.45 s while the
  host leg passed. Re-run by hand at load 20: three runs each of the
  code before and after DEMO-0121 gave 5.35, 5.81, 5.23 and 5.31, 5.23,
  5.65 s, so the cause is load, not the change. Workaround used: push
  when the 1- and 5-minute load averages are both under 5. To decide:
  whether the gate should check the load first and say so, or measure
  the countdown in a way load cannot stretch.
  Reading of the code (2026-10-02), not yet measured: start_ffmpeg
  returns on ffmpeg's first progress report, and record() starts the
  countdown there. x11grab stamps frames with wall-clock time, so the
  video runs from the first captured frame to the stop; a first report
  delayed by load puts that delay into the video. That fits 4.3 s extra
  at load 20 on 4 cores. If true, it is a product defect, not only a
  gate one: on a busy machine `-d 5` gives a longer video. Not measured,
  because measuring means loading the shared machine on purpose.
  Candidate fixes for the user to weigh: count the countdown from the
  first frame's own timestamp, or cap the output with -t at the duration
  (which would cut the countdown's last moments instead).
  Decided (user, 2026-10-07): measure the cause first, under load made
  on purpose inside a container held to a couple of cores; then start
  the countdown from the first frame's own timestamp. Then 0.4.0.
  Resolved 2026-10-07. Measured in the parity image, --cpus 2, with
  x11grab's own frame times (-copyts in a throwaway copy): the first
  frame came 0.13-0.16s before the first report idle and 0.22-0.41s
  under 24 busy-loops; the stop end added 0.1s or less. Loaded lengths
  5.40-5.55s, one past the gate's 5.5. Fix: start_ffmpeg reads the
  first frame's time from ffmpeg's "start:" line and the countdown
  counts from it. After: 5.03-5.13s idle, 5.03-5.16s loaded. Full gate
  passed in the image (smoke 5.10s); host leg not run, DEMO-0170.
  **Layman:** The final check before a push can fail just because the computer is busy with other work, not because anything is wrong.
  Kind: investigate.
  Source: in-session-2026-10-02.

- ✅ [DEMO-0170] **Put Packman's ffmpeg back once it fits Tumbleweed again.**
  Found 2026-10-07. That day at 14:40 an update replaced Packman's
  ffmpeg-8 and its 64- and 32-bit libraries with openSUSE's 8.1.2-6.1,
  which has no libx264. `demoreel check` says NOT READY for every
  command, and a recording fails at once with the Packman message, so
  nothing fails silently. The host gate cannot pass, so no push.
  Why it cannot go back yet: openSUSE's rebuilt packages (audaspace,
  pipewire-spa-plugins, wine) now require versioned symbols such as
  `libavcodec.so.62(LIBAVCODEC_62)` that Packman's 8.1.2-1699.6.pm.35
  lacks. A dry run of `zypper install --from packman
  --allow-vendor-change ffmpeg-8 libavcodec62 ...` wanted to remove
  about 40 packages, Plasma and MAME among them; it was cancelled.
  User's choice (2026-10-07): wait for Packman, no stand-in ffmpeg.
  To do: re-run that dry run, 64-bit names only; when it removes
  nothing, install, then `demoreel check` and push the queued work.
  Meanwhile the Ubuntu image's ffmpeg has x264, so the gate's Ubuntu
  leg still runs on its own.
  Checked 2026-10-07 (later session): 64-bit-only dry run of ffmpeg-8
  libavcodec62 libavdevice62 libavfilter11 libavformat62 libavutil60
  libswresample6 libswscale9 from Packman still offers 1699.6.pm.35
  and still removes Plasma, MAME, Flatpak and more. Cancelled.
  Checked 2026-10-07 (third session): after a refresh, the same
  64-bit dry run still offers Packman 1699.6.pm.35, which conflicts with
  openSUSE's ffmpeg-8-mini-libs 8.1.2-6.1. Its only working solution now
  lists 214 deinstallations, among them kwin6, plasma6-session, Flatpak
  and Wine. Cancelled; nothing installed or removed.
  Resolved 2026-10-08: Packman dropped ffmpeg-8 and now ships ffmpeg
  9.0.1-1699.7.pm.5, whose libraries carry new sonames (libavcodec63 and
  so on) and sit beside openSUSE's 8.1.2 libraries. Installing it from
  Packman removed only openSUSE's ffmpeg-8 tools package, which nothing
  required. The user approved ffmpeg 9 over waiting for 8. After it,
  `ffmpeg -encoders` lists libx264 and `demoreel check` reports every
  command ready. Undo: reinstall ffmpeg-8 from the OSS repository.
  **Layman:** A system update swapped in a video tool that cannot make demoreel's videos, so recording is down on this machine until the usual one can go back.
  Kind: chore.
  Source: in-session-2026-10-07.

- ✅ [DEMO-0173] **Trim what CLAUDE.md loads at every session start, and report the figure to claude-config.**
  Asked by claude-config 2026-10-08 (inbox msgs 474 and 499, read and
  acked). Keep what most sessions need in CLAUDE.md; move
  subsystem sections (the --gpu backend, the finishing commands) to
  .claude/rules/<topic>.md with `paths:` frontmatter, or to docs/ with
  a one-line pointer saying when to read them. Move verbatim, never
  drop. Leave a pointer line under each moved heading: a rules file
  loads only on a native Read. If .gitignore has `.claude/*`, add
  `!.claude/rules/`. Use write-doc; record rule 14 in the commit body.
  Measure `claude -p "/context"` "Memory files" before and after, and
  send claude-config that one line. demoreel told claude-config it
  comes after 0.4.0; the user ordered it after the DEMO-0068 design.
  Done (2026-10-10). The --gpu backend and finishing-command sections
  moved word for word to .claude/rules/gpu-backend.md and
  .claude/rules/finishing-commands.md (paths: demoreel, ci.sh), with a
  pointer under each heading; the false "no spec and none is wanted"
  line now names docs/specs/. claude -p "/context", Memory files:
  19.7k before, 16.2k after; this CLAUDE.md 9.9k to 6.4k. Sent to
  claude-config.
  **Layman:** Make each new session start lighter by moving rarely-needed notes out of the always-loaded instructions.
  Kind: chore.
  Source: claude-config-request-2026-10-08.

## 0.1.1 — Before the first tag

Nothing here breaks a documented surface, so all of it lands in a PATCH.

- ✅ [DEMO-0009] **Add a CHANGELOG before cutting the first tagged release.**
  The project has no CHANGELOG.md and no tags. The version scheme is
  now defined, so the remaining piece before a v0.1.0 tag is somewhere
  to record what each release contains.
  Resolved (2026-09-08): CHANGELOG.md added in Keep a Changelog format, per
  changelog-format.md section 4, with everything under [Unreleased] because
  nothing has been tagged. Verified it parses for the tooling -- changelog_query
  reads the entry back.

  Two further documents the skeleton expects were absent and were added in the
  same commit: SECURITY.md, which names this project's trust boundaries and links
  DEMO-0017, DEMO-0018 and DEMO-0019 rather than restating them; and
  docs/standards/README.md, saying the global standards are read in place and
  what this directory declares.

  Not created, deliberately: docs/design.md, because this project's CLAUDE.md
  makes README.md the design contract; docs/discovery.md, because the project was
  not built through that flow; docs/decisions/, because the decisions already
  live in README.md and CLAUDE.md.

  ci.sh's readability check covers the new documents.
  **Layman:** There is nowhere yet to record what changed between versions.
  Kind: release.
  Source: in-session-2026-09-07.

- 💭 [DEMO-0013] **Drop or condition the faststart rewrite, which re-reads the whole video.**
  The recorder passes `-movflags +faststart`, which moves the index to the
  front of the file once recording finishes. That is a full extra pass
  over the output.

  It is invisible on a five second clip and grows with the recording. It
  buys progressive playback over HTTP, which matters for a file streamed
  from a web server and not for one uploaded to a submission or opened
  locally.

  Encoding parameters are explicitly not a breaking surface, so this can
  change in a PATCH. Measure a long recording first -- the cost should be
  established rather than assumed.
  Measured (2026-09-08), as the bullet asked, before deciding anything.

  The cost is real but small and tracks file SIZE rather than duration. On a
  20-second recording of an xterm (1.4 MB out) the difference was inside the
  noise: 2.89s without, 2.87s with. On a six-minute high-bitrate encode of the
  same content (47.8 MB out) it was 48.07s without and 51.58s with -- about 3.5
  seconds, roughly 7%.

  Method: a lossless ffv1 capture of a scrolling xterm on Xvfb, re-encoded with
  and without the flag. Both files were byte-identical in size, so the flag costs
  time and not space.

  Recommendation: keep it. 7% of encode time on a large file is a fair price for
  progressive playback, and the tool's own reason for existing is a Flathub
  submission, where the video is likely to be served over HTTP rather than opened
  locally. The bullet assumed the opposite; the assumption is what the
  measurement corrects. Not closing the item -- whether to drop or condition the
  flag is a call for the user, and the numbers are now here to make it on.
  Decided (2026-09-08) by the user, on the measurement above: keep the
  faststart rewrite. 7% of encode time on a large file is a fair price for
  progressive playback, and this tool's own reason for existing is a
  Flathub submission, where the video is served over HTTP rather than
  opened locally. Closing as considered -- measured, decided, no change.
  Reviewed (2026-09-30) at the user's request. Stays considered. The
  2026-09-08 measurement and decision still hold, and the finishing
  commands (DEMO-0132) now promise the same index-at-the-front file, which
  the Ants Projects Hub site requires of every video.
  Per piece (2026-12-12, from DEMO-0448): a film in pieces encodes each
  piece with ENCODER, so each gets the rewrite too, before the final
  film's. Measured: a faststart remux of a 7.4 MB 12-scene film took 0.13
  to 0.21 s, within the noise of the same remux without it; a piece is a
  quarter of that. Stays considered.
  **Layman:** Every recording is written twice; the second pass buys something we may not need.
  Kind: perf.
  Source: in-session-2026-09-07.

- 💭 [DEMO-0014] **Tune the encoder for screen content instead of general video.**
  The recorder uses `-preset veryfast -crf 23` with no tuning. A GUI
  recording is mostly static with sharp text, which is the case x264's
  still-image and animation tunings exist for, and it is nothing like the
  content the defaults assume.

  Likely a smaller file at the same or better legibility, which is what
  matters for a demo video of an interface. Cheap to try and cheap to
  measure: record the same app twice and compare size against how readable
  the text is.

  Encoding parameters are not a breaking surface, so this is a PATCH.
  Measured (2026-09-08). The premise does not hold up, and the recommendation is
  to leave the encoder alone.

  Method: a lossless ffv1 capture of a scrolling xterm on Xvfb -- text, sharp
  edges, mostly static, which is the content the bullet is about -- encoded four
  ways at preset veryfast, and compared on size and on SSIM against the lossless
  master.

    current (crf 23)      1,395,493 bytes   SSIM 0.988
    tune stillimage       1,296,149 bytes   SSIM 0.985
    tune animation        1,594,559 bytes   SSIM 0.992
    tune zerolatency      2,448,669 bytes   SSIM 0.994

  So stillimage is about 7% smaller and marginally WORSE by SSIM, not better --
  the bullet expected "a smaller file at the same or better legibility". Looked at
  the frames rather than trusting the metric, cropping a text region from the
  current and stillimage encodes: both equally legible, no visible difference.

  The argument against changing it is what the measurement added. This tool
  records static interfaces AND spinning 3D, and one default serves both. On the
  --gpu cube recording the same tunings land within a few percent of each other,
  so there is no tuning that is right for both kinds of content and no flag to
  select one -- adding one would be a knob the scope ceiling does not want.

  Recommendation: no change. 7% on a demo clip does not earn a default that is
  wrong for half the tool's targets.
  Decided (2026-09-08) by the user, on the measurement above: leave the
  encoder alone. The premise did not hold -- `tune stillimage` is about 7%
  smaller and marginally WORSE by SSIM, not better, and the frames are
  indistinguishable. One default has to serve both static interfaces and
  spinning 3D, and no tuning is right for both. Closing as considered --
  measured, decided, no change.
  Reviewed (2026-09-30) at the user's request. Stays considered. The
  2026-09-08 measurement still holds, and Slipcase's own figures that day
  agree: its hand re-encode did not make the file smaller.
  **Layman:** The video settings are tuned for film; a mostly-still app window compresses far better.
  Kind: perf.
  Source: in-session-2026-09-07.

- ✅ [DEMO-0015] **The gate exercises recording only; stop and the scripted actions are untested.**
  ci.sh runs `record` twice and nothing else. `stop`, the `-a` scripted
  actions, `--app-log`, `--settle` and `--cursor` are all documented, and
  nothing proves any of them still works.

  The `-a` actions are the sharpest gap, because a scripted click that
  quietly stops landing still produces a valid-looking video of an app
  sitting there doing nothing -- the same silent failure the blank check
  exists to catch, one level up.

  All of it is reachable with xclock or xterm on the existing Xvfb path,
  so this needs no new infrastructure, unlike the two backend items.
  Resolved (2026-09-08): two steps added to ci.sh.

  The scripted actions are exercised by recording an xterm running a shell that
  reads one line and writes it to a file, so the app itself reports what arrived.
  wait, type and key are covered. move and click are not -- neither xclock nor
  xterm reports a click anywhere the script can read -- and the step says so
  rather than implying coverage it lacks.

  stop is exercised by starting a -d 0 run and ending it, asserting stop prints
  the output path, the run then exits zero, and a video is there. --app-log rides
  along on the same run. stop is retried rather than waited for on the video
  file: a run becomes addressable when it writes its state file, after ffmpeg
  starts, so the .mp4 exists a moment before stop can find it by name. The first
  version of the step raced exactly there.

  Both steps proved able to fail: disabling the type action reddens the first,
  making stop print a different path reddens the second.

  xterm is now a gate dependency and joins both the required-programs check and
  the workflow's apt list; x11-apps does not ship it.

  Still uncovered: --settle and --cursor. --settle needs an app that is uniformly
  black for a known interval, which neither xclock nor xterm is.
  **Layman:** Half the tool's features have no automatic check behind them.
  Kind: test.
  Source: in-session-2026-09-07.

- ✅ [DEMO-0016] **Warn when a Flatpak target is missing the flags it needs.**
  A Flatpak target needs `--socket=x11`, `--nosocket=wayland` and
  `--filesystem=/tmp/.X11-unix` on its own command line. Without them the app renders on the real compositor,
  the virtual display stays empty, and the run fails the blank check with
  a message that lists the cause among two possibilities.

  Seeing `flatpak run` in the command without `--nosocket=wayland` and
  saying so up front would turn a wasted recording into an immediate,
  specific error.

  This is a guard on a documented footgun, not per-app knowledge: it reads
  the caller's own command line and hardcodes nothing about any
  application.
  Resolved (2026-09-08): demoreel reads the caller's command line and, on a
  `flatpak run` missing any of the three flags, names which before the recording
  starts.

  A warning rather than a refusal, deliberately: a manifest with no wayland socket
  does not need --nosocket=wayland, and deciding that would mean knowing the app --
  which is the per-app knowledge the scope ceiling rules out. Matched by prefix, so
  --filesystem=/tmp/.X11-unix:ro counts as present.

  Exercised in four cases: no flags names all three; only --nosocket=wayland
  missing names that one; a complete command including the :ro form is silent; a
  non-Flatpak target is silent.

  The gate covers both directions, using a stub named flatpak -- what is under test
  is the reading of the command line, and the stub keeps the step working on a
  runner with no Flatpak installed. Proved able to fail: disabling the warning
  reddens it.
  **Layman:** Recording a Flatpak the wrong way gives a black video and no clue why.
  Kind: enhancement.
  Source: in-session-2026-09-07.

- ✅ [DEMO-0017] **The Xvfb display has no auth cookie, while the --gpu display does.**
  `start_gpu_display` creates an Xauthority file at mode 0600 and hands
  it to every client through XAUTHORITY. The default path starts Xvfb with
  `-nolisten tcp` and no `-auth`, and its env carries no XAUTHORITY at all.

  So the two backends do not offer the same protection, and the weaker one
  is the default. `-nolisten tcp` closes the network, not other local
  processes reaching the socket.

  That matters more here than in most tools, because the whole reason this
  display exists is to keep what is on it out of view. An app recorded on
  it may be showing exactly what the user did not want captured.

  The GPU path already shows the shape of the fix, so this is applying an
  existing pattern rather than inventing one. Measure first: confirm what
  a process running as another user can actually do with the socket on
  this system, so the fix answers a demonstrated reach rather than an
  assumed one.
  Resolved (2026-09-08): both backends now put the display behind an
  MIT-MAGIC-COOKIE-1 cookie in a 0600 Xauthority file, handed to every client
  through XAUTHORITY.

  Measured first, as the bullet asked. Before: a client with XAUTHORITY=/dev/null
  read the geometry and grabbed a frame showing the window. Socket permissions are
  not the answer -- ss shows Xvfb listening on an abstract socket as well as the
  filesystem one, and the abstract namespace has no permissions at all. After: the
  uncredentialed client is refused for both, and one holding the run's cookie
  still works.

  The ordering is deliberate. The cookie is keyed to the display number and
  -displayfd is what reports it, and dropping -displayfd would cost the
  concurrency property the README calls non-negotiable. So: start with an empty
  auth file, learn the number, write the cookie, SIGHUP the server to re-read, and
  report success only once a client holding the cookie connects. Between start and
  reset the display is open and nothing has been drawn on it.

  xauth joins the Xvfb backend's required-programs check and the workflow's apt
  list. The gate probes the live run's own reported display; removing -auth
  reddens it.
  **Layman:** While a recording runs, other programs on the machine can watch that private display.
  Kind: security.
  Source: in-session-2026-09-07.

- ✅ [DEMO-0018] **Text from `-a type` is visible in the process list while it is typed.**
  The type action runs `xdotool type --delay 60 <text>`, passing the text
  as a command-line argument. Command lines are readable by other local
  users through the process list for as long as the process runs, and the
  60ms delay means it runs for as long as the text is long.

  A demo that types into a login form is the obvious case, and it is a
  plausible thing to record.

  `xdotool type --file -` reads the text from stdin instead, which keeps
  it out of the process list. Same feature, same grammar, nothing exposed.
  Resolved (2026-09-08): the type action now feeds xdotool on stdin via
  `type --file -`. Same feature, same grammar; the helper gained a keyword-only
  stdin_text argument, so no existing call site changed.

  Measured with a canary as the typed text, scoped to xdotool's own processes --
  the first attempt matched the test harness's own command line and reported a
  leak that was the test's. Before: the canary was in xdotool's argv. After: it
  was not. Typing still lands, checked by having an xterm write back what it
  received.

  The bullet's "nothing exposed" was half right, and the difference is now
  measured. demoreel's OWN argv still carries the text, because -a 'type SECRET'
  is how the caller wrote it, and for the whole run rather than just the typing.
  Filed as DEMO-0025; SECURITY.md states the residual rather than claiming more
  than the code does.
  **Layman:** Anything the script types can be read by other users on the machine as it happens.
  Kind: security.
  Source: in-session-2026-09-07.

- ✅ [DEMO-0019] **The run-state directory falls back to a predictable path under /tmp.**
  `state_dir()` uses XDG_RUNTIME_DIR when set and otherwise
  `/tmp/demoreel-<uid>`, creating it with `exist_ok=True` and then setting
  mode 0700.

  The name is predictable, so on a shared machine another user can create
  that path first. `exist_ok=True` means demoreel then adopts it, and the
  chmod follows a symlink rather than refusing it.

  XDG_RUNTIME_DIR is set in a normal desktop session, so this is the
  fallback path rather than the usual one -- which is also why it would go
  unnoticed. Refusing a directory that is not already owned by the caller
  would close it.
  Resolved (2026-09-08): state_dir() now lstats the path before using it -- lstat
  rather than stat, because a symlink planted at that name is followed by stat and
  by chmod alike -- and stops unless the result is a directory the caller owns. A
  pre-existing plain file at the name used to raise an uncaught FileExistsError
  and now says what is wrong.

  Exercised in four situations: a normal run with XDG_RUNTIME_DIR set still works;
  the /tmp fallback with a planted symlink is refused; a plain file at the name is
  refused readably; the clean /tmp fallback works and leaves a 0700 directory we
  own. The ownership branch cannot be reached without root, so it was checked as a
  predicate against directories that really are root-owned rather than claimed.

  The gate covers it, inside its own scratch directory with XDG_RUNTIME_DIR
  pointed there -- planting the real name under /tmp would collide with any other
  recording on the machine. Proved able to fail: with the guard removed the step
  reddens.

  One correction to this bullet's reasoning. Unguarded, demoreel did not silently
  adopt a planted path: the chmod that follows fails and the run crashes with a
  traceback. The exposure worth closing is a symlink to a directory the caller
  DOES own, where the chmod succeeds and the state writes land wherever the
  attacker pointed.
  **Layman:** Without one environment variable set, run state lands somewhere another user could have prepared first.
  Kind: security.
  Source: in-session-2026-09-07.

- ✅ [DEMO-0020] **The privacy promise is argued rather than demonstrated.**
  Found by a cold reader answering "how would we know it works" from the
  documents alone. Every other dimension of the stated purpose has a
  recorded measurement behind it -- the GPU path has a shaded cube, the
  blank check has grey-level figures, the scripted actions have a click
  that landed. Privacy has an argument: nothing of the user's session is on
  the display, so nothing of it can be in frame.

  The argument is sound and the property is the reason the tool exists,
  which is exactly why it should not be the one claim resting on reasoning.

  What would count, in the reader's own framing: a recording made with the
  magnifier active and private windows open on the real desktop, with the
  frames confirmed clean. Once done it belongs in README's verified list
  beside the others.
  Resolved (2026-09-08): measured, and recorded in README's verified list
  beside the others.

  KWin's Magnifier was already enabled and was not touched. A window of one
  unique colour was opened on the real desktop over the user's ordinary
  session and confirmed mapped there by wmctrl. Both backends then recorded,
  and every frame of each recording was decoded at full resolution and
  checked against that colour.

  No pixel came within 40 of it -- closest 135.8 under Xvfb, 117.8 under
  --gpu. The whole Xvfb recording measured zero saturation. The --gpu frames
  are the shaded LunarG cube, so that backend reached the card while staying
  clean.

  The detector was proved able to fire rather than assumed to be: over a clip
  that really is the marker colour, encoded the same way, it matched every
  pixel. A first attempt reported a leak through an integer overflow in the
  analysis, not in the tool; the control is what made that distinguishable.

  Not a gate step -- it needs a real desktop to be private about, and CI has
  none.
  **Layman:** The one thing this tool exists to guarantee has never been checked in an actual recording.
  Kind: test.
  Source: adopt-project-2026-09-07.

- ✅ [DEMO-0021] **Three places implement the documentation-only decision; only its value has one home.**
  `ci.sh --docs-glob` is the single definition of the pattern, and both the
  workflow and the machine-wide pre-push hook read it. But each then does
  its own matching: the workflow splits and pattern-matches in its own
  bash, and the hook does the same again in its own.

  So the value has one home and the semantics have three. Two of them
  agreeing today is not the same as them being one thing, and the drift
  would show up as a push classified differently in the two places -- the
  exact failure the shared script exists to prevent.

  Moving the classification into `ci.sh` behind a flag, so both callers ask
  it rather than reimplementing it, would close it. The hook is
  machine-wide and not this project's to change, so this may only be
  reachable for the workflow half.
  Resolved (2026-09-08): ci.sh --docs-mode now owns the decision, not just
  the glob. The workflow pipes the changed paths in and runs whatever comes
  back, reimplementing nothing.

  The pre-push hook is machine-wide, so its copy stays -- three
  implementations become two, which is what the bullet said was reachable.

  Behaviour-preserving and measured: the removed workflow logic and
  ci.sh --docs-mode were run side by side over every commit in this
  repository's history, and no verdict moved. Edge cases checked
  separately: all-documentation, mixed, code-only, empty input, blank
  lines.
  **Layman:** The rule for what counts as a docs push is written once but acted on in three separate places.
  Kind: refactor.
  Source: cold-read-2026-09-07.

- ✅ [DEMO-0022] **The gate never induces a blank recording, so the guard against one is untested.**
  The smoke step proves a good recording succeeds. Nothing proves a bad one
  fails.

  That matters more than an ordinary coverage gap because the behaviour is
  a protected surface the versioning overrides name, and CLAUDE.md says
  outright not to downgrade it to a warning. Someone could do exactly that
  and the gate would stay green.

  It is cheap to induce: an app that maps a window and then exits while its
  parent stays alive leaves the display blank with the run still live,
  which is the branch that fails. That shape was already used by hand this
  session to confirm the behaviour, so the gate can use the same one.
  Resolved (2026-09-08): ci.sh gained a step that induces the failing
  branch -- an app that maps a window then kills it while the shell owning
  it stays alive, leaving the display blank with the run still live. It
  asserts a non-zero exit, that the blank-display guard was the cause, that
  no path reached stdout, and that the partial video was left on disk.

  Proved it can fail: downgrading the guard's die() to note(), the exact
  change CLAUDE.md forbids, reddens the gate with "a blank recording
  exited 0".
  **Layman:** The check that refuses an empty video has itself never been checked.
  Kind: test.
  Source: cold-read-2026-09-07.

- ✅ [DEMO-0023] **CLAUDE.md changed direction and owes an independent cold read.**
  Two edits on 2026-09-07 changed what a conforming session does: ROADMAP.md
  is generated and must not be hand-edited, and a change is verified by
  running ./ci.sh rather than by recording something by hand. Both change
  behaviour, so the global rule 14 gate applies.

  It was recorded in the commit body and deliberately not run, because the
  session had already spent three loops and nine lanes gating
  docs/standards/versioning-overrides.md. Filing it so the decision is
  visible somewhere a session will actually look.

  Run it as: review-contract CLAUDE.md --genre standard. Note that the
  CLAUDE.md class keeps its loop log OUTSIDE the document, in a dated
  record under docs/, rather than appending a table to a file every session
  loads.
  Resolved (2026-09-07): review-contract, genre standard, three loops of
  three cold lanes. Nine verified findings, all nine fixed.

  Loop 1 found five: the pipeline listed the scripted actions before
  ffmpeg when the code records first; the Flatpak section was headed
  "two extra flags" while its own example passes three; the blank-check
  trap stated the frame sample unconditionally when it is skipped once
  the app has exited; "no dependence on the caller's working directory"
  is a non-negotiable the tool breaches by design; and "ci.sh holds a
  third copy" of the threshold, when there are two literals.

  Loop 2 found three, one of them loop 1's own over-claim. Loop 3 found
  one, and it was loop 2's.

  Cap reached at three, and VIOLENT -- the final loop's only finding
  landed on text this run wrote. Under the skill's own rule, review of
  the document as it stands ends here and is not to be re-run. Eight of
  the nine findings were pre-existing rather than in the change that
  armed the gate, so the run was mostly an audit.

  The loop log is at docs/reviews/claude-md-loop-log.md, kept outside
  the document because it loads into every session.

  Limitation recorded there and worth repeating: the lanes are not
  cold and cannot be. Claude Code injects this project's CLAUDE.md as
  project instructions, so every lane held the document before it read
  its brief. All six lanes across loops 2 and 3 disclosed this
  unprompted.

  Two code findings were filed rather than fixed, since this is a
  documentation gate: DEMO-0024 (the tool and its gate disagree at the
  exact threshold value) and an annotation on DEMO-0011.
  **Layman:** One document was edited in a way that changes what future sessions do, and nobody independent has checked it.
  Kind: doc.
  Source: in-session-2026-09-07.

- ✅ [DEMO-0024] **The tool and its gate disagree about a frame measuring exactly the threshold.**
  `display_is_blank` returns `... > 0.999`, so a frame measuring exactly
  0.999 is NOT blank and the run succeeds. `ci.sh`'s smoke check exits
  non-zero `if dominant >= 0.999`, so the same frame fails the gate.

  Demonstrated rather than inferred: `0.999 > 0.999` is False and
  `0.999 >= 0.999` is True.

  CLAUDE.md calls these the same test and tells a session to move every
  copy of the threshold together. They are not quite the same test, and
  the difference sits at the one value the whole check turns on.

  Narrow in practice -- a real frame rarely lands on the boundary
  exactly -- which is why it has gone unnoticed and why it is a PATCH
  rather than urgent. Pick one comparator and use it in both places.
  Resolved (2026-09-08): ci.sh's smoke assertion now fails at > 0.999,
  matching display_is_blank. The gate is not a user-facing surface, so
  aligning it to the tool changes no protected behaviour; changing the
  tool to match the gate would have failed runs that pass today, which
  the versioning overrides call breaking. Verified by reading both
  comparators out of the two files and running a frame measuring exactly
  the threshold through each: both now say not-blank.
  **Layman:** One exact value makes the tool say the app is there and the gate say it never arrived.
  Kind: fix.
  Source: review-contract-2026-09-07 loop 2.

- ✅ [DEMO-0026] **Any app that exits 0 without a window is told it is a single-instance app.**
  Surfaced by a cold lane during the README gate, as a code-side note
  rather than a document finding.

  `wait_for_window` dies when the app exits with status 0 before showing a
  window, and the message names the single-instance hand-over as the
  cause: "Close that copy, then run demoreel again."

  The first sentence is a fact and is always true. The rest is a
  diagnosis, and it is a guess -- a command that legitimately does its
  work and exits, or an app that failed for some unrelated reason and
  still returned 0, gets told to close a copy that is not running.

  Small, and the hand-over case is the common one on this machine
  (FIBR-0204), which is why the message was written that way. Worth
  softening rather than rewriting: state what happened, offer the
  single-instance explanation as the likely cause rather than the
  established one.

  Not urgent and not a correctness defect -- the run fails either way, and
  it fails for a real reason.
  Resolved (2026-09-08). The message now states what happened, offers the
  hand-over as the LIKELY cause, and names the other case -- a command
  that finished without needing a window.

  Demonstrated while working on this, which is what the item predicted:
  `demoreel record -- true` was told to close a copy of itself.

  Stderr text is explicitly not a protected surface
  (versioning-overrides.md § What is not a breaking surface), so this is
  not a breaking change.
  **Layman:** One error message explains a failure with a cause that may not be the real one.
  Kind: enhancement.
  Source: review-contract-2026-09-08 loop 3.

- ✅ [DEMO-0027] **A fresh clone of this repository has no gate at all.**
  The pre-push gate reaches this project through two settings that live
  outside it. `core.hooksPath` is `/home/ants/.claude/githooks`, an
  absolute path on this machine, and `ants.gate.command` is `./ci.sh` in
  this repository's LOCAL git config. Neither is cloned, and there is no
  `.githooks/` directory here and no `.git/hooks/pre-push`.

  So the gate exists for exactly one checkout on one machine. The
  repository is public: anyone who clones it gets ci.sh and no hook that
  runs it, and nothing tells them a gate was ever expected.

  The standard the machine works to treats a project with a pipeline, a
  gate script and no reachable pre-push hook as being in breach. This
  project is only not in breach because of configuration a contributor
  cannot see.

  A repository-local `.githooks/pre-push` that execs `./ci.sh`, plus one
  line in the README telling a contributor to run `git config
  core.hooksPath .githooks`, would make the gate travel with the code.
  Resolved (2026-09-08). `.githooks/pre-push` now travels with the code,
  and README.md gives the one command that turns it on.

  Kept thin: ci.sh already owns the glob and the matching, so the hook
  only finds the push range and hands the changed paths to `./ci.sh
  --docs-mode` -- the same division the GitHub workflow uses, so the mode
  decision still has one home. It gates the pushed commits in a detached
  worktree rather than the working tree, because those are the same only
  when the tree is clean.

  Verified all three paths by feeding it a push range directly rather than
  assuming: a code push ran the full gate and exited 0, a
  documentation-only push selected `./ci.sh --docs` and exited 0, and a
  commit with a deliberately broken gate step was refused with "gate
  FAILED ... push aborted" and exit 1. shellcheck clean.

  Corrected the README while there. It claimed the gate "runs
  automatically before a push" -- true only on the machine that had
  configured it -- and described the hook as machine-wide doing its own
  glob matching, which is not true of the hook this repository now ships.

  Not enabled in this checkout: core.hooksPath here still points at the
  machine-wide hook, which is the user's setup to change.
  **Layman:** The check that runs before a push is set up on this machine, not in the project, so nobody else gets it.
  Kind: chore.
  Source: recommendation-2026-09-08.

- ✅ [DEMO-0028] **The blank threshold still has two homes; the project already solved this twice.**
  DEMO-0024 fixed the comparators disagreeing. The duplication that
  allowed it is still there: `display_is_blank` holds the threshold and
  its comparator, and ci.sh's smoke assertion holds its own copy of both.
  CLAUDE.md says to move every copy together, which is a rule a person has
  to remember.

  This project has already answered this question twice, the same way
  both times. `ci.sh --ruff-version` and `ci.sh --docs-glob` exist so that
  the workflow reads a value rather than restating it, and the comment on
  each says why. The threshold is the same shape of problem pointing the
  other way: the tool owns the value, so the gate should ask the tool.

  A read-only `demoreel --blank-threshold` that prints the number, with
  ci.sh reading it, would leave one home. That adds a flag to the
  command-line surface, which the versioning overrides make a protected
  surface -- so it is worth deciding whether a hidden argument or a
  smaller mechanism is better before adding it.
  Measured (2026-09-08): unifying the two copies means choosing a cost profile
  too, and neither copy is uniformly better.

  The tool counts with `max(frame.count(v) for v in set(frame))`, which is one
  pass per distinct byte value. The gate's copy uses `Counter(...).most_common(1)`,
  a single pass. On a 1600x1000 frame they agree exactly on the value, and their
  cost inverts with the picture: on an empty display, one distinct value, the
  tool's form is about five times FASTER; on a busy screen with 256 distinct
  values it is about twice as slow.

  That favours keeping the tool's form as the shared one. The case it wins is a
  blank display, which is exactly what `wait_until_drawn` polls against, and the
  case it loses is sampled once at the end of a run.

  So whichever direction this item takes, it should move the tool's expression
  rather than the gate's, and say why in a comment -- otherwise the next reader
  sees an obviously worse-looking loop and tidies it into the Counter form.
  Resolved (2026-09-08). The threshold and its comparator are now
  `BLANK_THRESHOLD` and `frame_is_flat` in demoreel, and ci.sh imports
  them rather than restating them -- the same answer this project reached
  for `ci.sh --ruff-version` and `--docs-glob`, pointing the other way.
  Importing runs nothing: demoreel's module level is imports and
  constants, and main() is behind an `__name__` guard.

  Kept the tool's expression rather than the gate's, as this item's
  measurement said to, and recorded why beside it -- otherwise the next
  reader tidies it into Counter.most_common and makes the polling case
  worse.

  No new flag. `demoreel --blank-threshold` was the suggestion here, but
  the command line is a protected surface and a permanent public flag is
  too much to pay for a test convenience. Loading the module by path costs
  nothing and adds no surface.

  CLAUDE.md's trap was updated: ci.sh is no longer one of the copies.
  **Layman:** One number is written down in two files, and keeping them in step is nobody's job.
  Kind: refactor.
  Source: recommendation-2026-09-08.

- ✅ [DEMO-0029] **A failing gate step can leave a recorder running and block the next run.**
  Two gate steps start a `-d 0` recording in the background. If an
  assertion between the launch and the stop fails, the step exits and the
  recorder is left running -- `-d 0` means it never ends by itself.

  Measured during this session rather than imagined. A failing step left a
  run named `gatecookie` alive; the next gate run then refused that name,
  and the failure it reported was the leftover rather than the defect. It
  cost two cycles to recognise.

  The cookie step now stops its recorder before failing. The stop step
  does not: its `stop never found the running recording` path exits with
  the recorder still up, and that is the branch most likely to fire.

  One trap at the top of the gate that stops every run it may have
  started, alongside the existing temp-directory trap, would make this
  structural rather than per-step.
  Resolved (2026-09-08). One EXIT trap, as the item asked. Each step that
  launches a recorder appends its pid to `gate_pids`; the trap signals
  them, waits for each to run its own teardown, and SIGKILLs anything that
  outlives the wait.

  The wait alone was not enough, which only appeared once the abort case
  was measured properly. A recorder signalled before it has installed its
  handlers dies without tearing anything down and leaves its Xvfb holding
  a display number. So the trap also sweeps, matching on the auth file
  path rather than the process name, and only for the gate's own `gate*`
  runs -- two sessions may record at once, and killing every Xvfb this
  user owns would end someone else's recording.

  A/B with an injected failure between the launch and the stop: the old
  ci.sh leaves an Xvfb and a state file, the new one leaves neither.

  Worth recording, because it cost most of this item: the detector was
  `pgrep -x demoreel`, which matches nothing. demoreel is a Python script,
  so its process name is `python3`, and every "no recorder left behind"
  reading that check produced was true by construction. The Xvfb count was
  the only honest signal, and it had been reporting the leak throughout.

  Checked separately, and NOT a defect: demoreel's own SIGTERM teardown is
  clean at every point in startup -- ten of ten, sampled from 0.05s to
  3.5s -- and its deliberate blank-recording failure exit cleans up too.
  **Layman:** When a check fails, it can leave a recording going that then gets in the way of the next attempt.
  Kind: test.
  Source: recommendation-2026-09-08.

- ✅ [DEMO-0031] **Nothing mechanical keeps the pinned action in step with its latest release.**
  DEMO-0010 is a standing chore: two versions are pinned and both go stale
  on their own. Checked on 2026-09-08 and both were current, which is the
  problem -- the check happened because a session went looking.

  The ruff pin has a mechanism already, and a good one: the gate fails if
  the installed ruff is not the pinned one, so drift between the dev
  machine and CI cannot go unnoticed. The action pin has nothing. It is a
  SHA with a version comment, and only a reader comparing it against
  upstream would ever notice it aging.

  A `.github/dependabot.yml` watching `github-actions` would open a pull
  request when the action moves, turning that half of DEMO-0010 from a
  habit into a notification. It costs one small file and no CI minutes on
  a public repository.

  It does not replace DEMO-0010: the ruff pin still has to move with the
  version installed here, which no bot can know.
  Resolved (2026-09-08). `.github/dependabot.yml` watches `github-actions`
  weekly, so the checkout pin opens a pull request when it moves instead
  of aging in silence. No Actions minutes: Dependabot runs on GitHub's own
  infrastructure.

  Said in the file itself that this does NOT cover the ruff pin, so the
  next reader does not assume both halves of DEMO-0010 are now mechanical.
  RUFF_VERSION has to move with the ruff installed on the machine running
  the gate, which no bot can know, and the gate already fails when the two
  disagree.
  **Layman:** Keeping one pinned version fresh depends on somebody remembering to look.
  Kind: chore.
  Source: recommendation-2026-09-08.

- ✅ [DEMO-0032] **Decide what the first release's notes actually say before tagging.**
  CHANGELOG.md carries one entry describing what demoreel is, written on
  the grounds that nothing has been tagged, so everything belongs to the
  first release.

  That was reasonable when it was written and is now thin. Several changes
  have landed since that a reader would want named -- the private display
  gained an auth cookie, scripted text left the process list, the
  run-state directory is checked before use. Those are security
  properties, and a first release that mentions none of them undersells
  what it ships.

  The release standard warns against reconstructing a changelog from a
  commit range, so this is not a request to do that. It is a decision to
  make deliberately before the tag: either the single entry stands as the
  initial-release description, or the notable items get their own lines.

  Going forward the cheaper habit is to add each item's entry as it lands,
  using the changelog verb, rather than at release time.
  Decided (2026-09-08) by the user, with the options put: keep the "what
  this is" entry as the lead, and add named lines for the notable items.

  Six added. Five under Security -- the private display's auth cookie
  (DEMO-0017), scripted text leaving the process list (DEMO-0018), the
  run-state directory ownership check (DEMO-0019), stop no longer
  signalling a process it did not start (DEMO-0036), and the workflow's
  token and shell hardening (DEMO-0037, DEMO-0038). One under Fixed, the
  error message that named a cause it could not know (DEMO-0026). One
  under Added, the pre-push gate now shipping with the repository
  (DEMO-0027).

  Not a reconstruction from the commit range, which releases.md warns
  against: every line cites the roadmap item it came from, and the ids
  were read off the roadmap rather than recalled.

  Reordered so the headline entry leads its section -- the changelog verb
  inserts at the top of a category, which had put a contributor-facing
  line above the one describing the tool.

  The habit this item asked for starts here: an entry goes in as its item
  lands, through the changelog verb, rather than at release time.
  **Layman:** The changelog describes what the tool is, and says nothing about the fixes made since.
  Kind: release.
  Source: recommendation-2026-09-08.

- ✅ [DEMO-0035] **The gate's linter has never analysed a single source file.**
  `ci.sh` runs `ruff check .` and reports "All checks passed!". Asked
  which files that command actually selects, ruff answers with one:
  `ruff.toml`. The source file is named `demoreel` with no extension, and
  ruff's default include list is `*.py`, `*.pyi` and `*.ipynb` -- so the
  only Python in the project is invisible to the only linter.

  Not theoretical. `ruff check demoreel`, same config, reports PLW1510 on
  the `xauth` call added today: a `subprocess.run` with no explicit
  `check` argument. PLW is in the project's own select list, so this is a
  rule the project chose, breached in the tree, with the gate green.

  Every "All checks passed!" in this project's history was that command
  finding nothing to look at.

  The fix is one line either way: name the file (`ruff check demoreel
  ci.sh` style) or add `extend-include = ["demoreel"]` to `ruff.toml`.
  Naming the file in ci.sh is the more honest of the two, because the next
  source file added would silently fall out of an include list the same
  way.

  Fix the PLW1510 in the same change, or the first honest run is red.
  Resolved (2026-09-08). The lint step now names the tree and the
  source file: `ruff check . demoreel`. Naming the tree as well keeps any
  *.py added later covered without a second edit.

  The hollow gate was the failure, not the one breach it hid, so the step
  also asserts ruff selected the file and fails loudly if it did not.
  Proved the assertion fires by running it against the old invocation --
  it reports ruff selecting `ruff.toml` alone and exits 1.

  Fixed the PLW1510 breach in the same change. The `xauth` call already
  tests `added.returncode` itself, so the explicit `check=False` states
  what the code was doing. Checked the other two `subprocess.run` sites:
  both were already deliberate -- `xdotool()` takes `check` as a
  parameter, and the frame grab carries a noqa with its reason.

  Verified: ./ci.sh passes end to end, the lint step reporting "ruff
  analysed demoreel". Removed the warning paragraph from CLAUDE.md, as
  that paragraph instructed.
  **Layman:** The automatic code check passes because it is looking at nothing.
  Kind: fix.
  Source: check-code-2026-09-08.

- ✅ [DEMO-0036] **A stale state file lets stop terminate a process it never started.**
  The state file records a pid and nothing else, and `alive()` asks only
  whether SOME process holds that pid. A run killed with SIGKILL, or lost
  to a power cut, leaves its state file behind -- the cleanup is in a
  `finally` block, which those paths never reach. Linux then recycles the
  pid.

  So `cmd_stop` reads a stale file, `alive()` says yes about a process
  that is not ours, and it sends SIGUSR1. The default action for SIGUSR1
  is to terminate.

  Demonstrated rather than reasoned about, using a process created for the
  test: a `sleep` was started, a state file naming its pid was written as
  a killed run would have left one, and `demoreel stop` ended it. The
  shell reported "User defined signal 1".

  The impact is bounded -- same user, no privilege gained -- but it is an
  unrelated process dying because a recording crashed earlier, which is
  hard to attribute and easy to blame on something else.

  Recording something that identifies the process incarnation alongside
  the pid would close it. The start time in field 22 of `/proc/<pid>/stat`
  is the usual choice: it is unique per pid incarnation, readable without
  privilege, and comparing it before signalling costs one file read.
  Resolved (2026-09-08). The run records the start time from field 22 of
  /proc/<pid>/stat alongside the pid, and `is_our_run()` compares it
  before treating a state file as ours. It replaces the bare `alive()` at
  both call sites.

  The second call site was a bug in its own right, not just a copy: the
  duplicate-name guard refused to start a new run when a stale file's pid
  had been recycled, so a crashed recording could block its own name.

  An entry with no recorded start time cannot be checked, and an entry
  that cannot be checked is the one this refuses. Nothing is released yet,
  so no state file in the wild has the old shape.

  Reproduced against both versions, using a `sleep` as the stand-in for a
  process that inherited the number. Pre-fix: stop printed a path, exited
  0, and the shell reported the sleep dying with "User defined signal 1".
  Post-fix: the no-start-time and wrong-start-time cases are both refused,
  the process survives, and the stale files are cleaned up.

  Locked in ci.sh as its own step, proved red against the pre-fix code and
  green against the fix.

  A race remains in principle -- the process could exit between the check
  and the signal -- but that window is microseconds against however long a
  stale file has been lying around. Said so in the code rather than
  implying the hole is fully closed.
  Release level (2026-09-08), decided by the user and recorded here
  because nothing else on disk carries it.

  This fix changes `stop`'s exit status in an observable case: against a
  state file whose process is not ours it used to exit 0 and print a path,
  and now exits 1 saying no recording is running. versioning-overrides.md
  protects "the exit status generally" and says its list is not
  exhaustive, so under the 0.x ladder a break would have earned 0.2.0
  rather than 0.1.1.

  Judged NOT a break, and shipped in 0.1.1. The old exit 0 was the defect
  rather than a promise: in that situation no recording IS running, so the
  tool now answers what it documents, and the old answer came bundled with
  terminating an unrelated process. Nothing could sensibly have depended
  on it.

  Written down because the next release will meet this question again and
  the reasoning is not derivable from the diff.
  **Layman:** If a recording is killed abruptly, a later stop can kill an unrelated program instead.
  Kind: security.
  Source: check-code-2026-09-08.

- ✅ [DEMO-0037] **The workflow leaves its credentials readable to every later step.**
  Found by `zizmor` as `artipacked`, medium confidence.

  `actions/checkout` writes the job's token into `.git/config` unless it is
  told `persist-credentials: false`. The workflow does not tell it, so the
  token stays on disk for the rest of the job -- readable by every later
  step, and by anything those steps run.

  This job runs `./ci.sh`, which runs the linter, the recorder and the
  target apps. None of that needs the token, and none of it should be able
  to reach it.

  The repository is public, so the blast radius is bounded by what the
  token can do rather than by who can read the workflow -- but a public
  repository is also the one where a supply-chain step is most likely to
  be someone else's code.

  The fix is one line under the existing `with:` block. Check first that
  nothing in the gate needs to push or authenticate; nothing appears to,
  since the workflow only reads.
  Resolved (2026-09-08). `persist-credentials: false` added to the
  checkout step. Checked first that nothing in the job needs the token:
  it only reads, and fetch-depth still gets its history during checkout
  itself.

  Verified: zizmor reports no findings where it previously reported
  artipacked.
  **Layman:** The build checkout stores a token on disk where anything later in the job can read it.
  Kind: security.
  Source: check-code-2026-09-08.

- ✅ [DEMO-0038] **A step's output is expanded straight into a shell command line.**
  Found by `zizmor` as `template-injection`, low confidence.

  The workflow's last step is `run: ./ci.sh ${{ steps.mode.outputs.mode
  }}`. GitHub substitutes that expression into the shell script before the
  shell sees it, so the value is code rather than an argument.

  Here the value comes from `ci.sh --docs-mode`, which prints `--docs` or
  nothing, so there is no live injection -- which is why the tool rates it
  low and why this is filed for hardening rather than as a breach.

  What makes it worth closing anyway is that the pattern outlives the
  reasoning. The guarantee rests on what `--docs-mode` can print, which is
  a fact about a script that will keep changing, checked by nobody.
  Passing the value through `env:` and referencing it as a shell variable
  removes the question rather than answering it.

  The same step is DEMO-0021's, so this is worth folding in if that area
  is touched again.
  Resolved (2026-09-08). The mode value now reaches the gate step through
  `env:` and is referenced as a quoted shell variable.

  Fixed the same pattern in the mode step as well, rather than only the
  one step zizmor named -- its four expressions are substituted the same
  way, and leaving them would have been fixing one copy of the defect.

  The argument is quoted and empty for a full run. Verified rather than
  assumed: `./ci.sh ""` runs past the documentation-only exit into the
  required-programs and lint steps, because ci.sh reads its argument as
  "${1:-}" and an empty one is simply not "--docs".

  Verified: actionlint clean, zizmor reports no findings.
  **Layman:** The build pastes a value into a command instead of passing it as data.
  Kind: security.
  Source: check-code-2026-09-08.

- ✅ [DEMO-0039] **Every external tool is invoked by bare name, resolved through PATH.**
  Flagged at six call sites by both `ruff` (S607) and `bandit` (B607):
  `Xvfb`, `ffmpeg`, `xdotool`, `xauth`, `xwfb-run` and the caller's own
  command are all started by name.

  This is an investigation rather than a defect, and the honest reading is
  that it is probably fine. demoreel runs as the caller with no elevated
  privilege, so anyone who can alter that caller's PATH can already run
  code as them -- resolving absolutely would move nothing.

  What makes it worth an hour is the one asymmetry: demoreel is invoked by
  other sessions and by a skill, so its PATH is inherited rather than
  chosen, and it is the one program on this machine designed to be started
  by something else. A tool substituted under it would see the private
  display, which is the whole thing this project protects.

  Decide it deliberately: either resolve the fixed helpers once at startup
  with `shutil.which` and use the absolute paths, or record why bare names
  are correct here. The caller's own command stays a bare name whatever is
  decided -- it is the caller's to choose, and the required-programs check
  already uses `shutil.which` for its own probe.
  Decided (2026-09-08) by the user, with both options put: leave the bare
  names as they are, and record why.

  The reasoning the investigation asked for. demoreel runs as the caller
  with no elevation, so anyone who can alter that PATH can already run
  code as them; `shutil.which` resolves through the same PATH, so pinning
  would be the same trust wearing a different hat. The asymmetry that made
  it worth an hour is real and is now written down rather than re-derived:
  demoreel inherits its PATH rather than choosing one, because it is meant
  to be started by other tools, so a substituted helper would see the
  private display.

  Recorded in two places on purpose. SECURITY.md gains it as a trust
  boundary, where an outside reader looks and where the other boundaries
  already are. `.claude/audit/audit-config.json` carries the same decision
  for the next sweep, with a `revisit_if` naming what would overturn it --
  privilege, setuid, or invocation by something running as another user.
  **Layman:** The tool finds its helper programs by name, so whatever is first on the search path wins.
  Kind: investigate.
  Source: check-code-2026-09-08.

- ✅ [DEMO-0040] **Nothing records which security findings are by design, so every run re-derives them.**
  This project has no audit config, so a security sweep starts from raw
  tool output every time.

  Most of that output is by construction. `bandit` at security-pass
  threshold returns fourteen findings, of which eleven are the subprocess
  family -- B404, B603, B607 -- on a tool whose entire job is starting
  subprocesses. `ruff --select S` reports the same sites again as S603 and
  S607. `vulture` reports the `signum` parameter of the signal handler as
  an unused variable, which is a signature the interpreter requires.

  One finding is real and already handled: `bandit` B108 on the `/tmp`
  fallback in `state_dir`, which DEMO-0019 guarded rather than removed --
  so the path is still hardcoded and the tool will keep naming it.

  A small `.claude/audit/audit-config.json` recording those as calibrated,
  with the reason beside each, would make the next run's output the part
  that is new. Without it, whoever runs the next sweep re-decides the same
  fourteen findings and may decide them differently.

  Record the reason, not just the rule id -- a suppression with no
  reasoning is indistinguishable from one added to make a report quiet.
  Resolved (2026-09-08). `.claude/audit/audit-config.json` now records the
  calibration, each entry carrying its reason as the item asked: the
  subprocess family on a tool whose job is starting subprocesses, the
  bare-name decision from DEMO-0039, B108 on the /tmp fallback that
  DEMO-0019 guarded rather than removed, and vulture's `signum`, which is
  a signature the interpreter requires.

  Ran the tools rather than copying this item's description of them, and
  two things came back different. zizmor's two "suppressed" findings are
  not its own defaults: --persona=auditor shows `anonymous-definition` and
  `concurrency-limits`, both real and both below the default threshold.
  They are recorded under `known_open` rather than `calibrated`, because
  neither is a false positive and neither was acted on. semgrep is
  installed but has never been run against this project, so it is marked
  as having no baseline rather than described as if it had one.
  **Layman:** The security tools flag the same expected things every time, and nobody has written down that they are expected.
  Kind: chore.
  Source: check-code-2026-09-08.

- ✅ [DEMO-0041] **While --settle waits for an app to draw, it competes with it for the machine.**
  `wait_until_drawn` polls `display_is_blank` every 0.25 s, and each call
  spawns a fresh ffmpeg to grab one frame off the display.

  Measured in CPU time rather than wall clock, because the machine was
  building something else at the time and a wall-clock figure from a
  contended machine is not a slow number, it is no number at all. One
  sample costs about 112 ms of CPU on a 1600x1000 display and moves 1.6 MB
  across a process boundary. Polling every 250 ms, that is most of a core
  for as long as the wait lasts.

  It bites only when `--settle` is used, and that is the sharp end of it:
  `--settle` exists for apps that spend seconds building GPU acceleration
  structures, so the sampler is burning CPU on the same machine, at the
  same moment, as the work it is waiting for. A default run samples once
  at the end and pays this no attention.

  One obvious idea was measured and does NOT work. Decimating the frame
  before counting -- `scale=128:80:flags=neighbor`, a hundredth of the
  data -- gives an all but identical answer (0.98056 against 0.98057 on a
  small window, same verdict on an empty display) and saves only about
  10%, because the cost is the process spawn and the capture, not the
  data. So a smaller frame is not the lever.

  What is left to investigate: back the poll off as the wait lengthens, or
  keep one sampler alive instead of spawning per poll. The second is
  faster and larger -- it means holding an ffmpeg open or talking X
  directly, and the project is standard-library-only by design.
  Resolved (2026-09-08). Took the first of the two options this item left
  open: back the poll off as the wait lengthens, rather than keeping a
  sampler alive. The second means holding an ffmpeg open or speaking X
  directly, and this tool is standard-library-only by design.

  The poll starts tighter than the old fixed interval and widens to a
  ceiling. From the per-sample cost measured above, a 20s settle takes 22
  samples instead of 56, and a 30s settle 31 instead of 83. A fast-drawing
  app is answered sooner than before, because the first interval is
  shorter.

  What it costs is stated in the code rather than hidden: up to the
  ceiling between the app drawing and the recorder noticing, against a
  fixed quarter-second. That is the right trade when the alternative is
  taking CPU from the app to find out a second earlier.

  The dead end this item measured is recorded beside the loop so it is not
  retried: decimating the frame gives the same answer and saves about 10%,
  because the cost is the process spawn and the capture, not the data.

  Verified directly, since the gate does not exercise --settle. Against a
  display that never draws it returns False after exactly the timeout, in
  7 samples where the old interval would have taken 12. Against one that
  draws on the third look it returns True in a quarter of a second.
  **Layman:** The check that waits for the app to appear is itself expensive, and runs four times a second.
  Kind: perf.
  Source: optimisation-pass-2026-09-08.

- 💭 [DEMO-0042] **The gate records nine times, one after another, before every push.**
  `ci.sh` now performs nine `demoreel record` invocations. Seven ask for a
  duration -- 12, 5, 4, 3, 3 seconds and two of zero -- and each pays the
  fixed setup on top. The recording steps dominate the gate's wall time,
  and the gate runs before every push as well as on CI.

  The steps are independent by construction. Each run gets its own display
  number from the server rather than choosing one, and the two that need
  naming already use distinct `-n` values, so nothing about them requires
  running in sequence.

  Against that, two real objections. Parallel recordings contend for CPU
  on the runner, and several of these steps are timing-sensitive -- the
  stop step already had to be rewritten around a race, and the cookie step
  left an orphan when it failed. Making them concurrent could trade a
  minute of wall time for a flaky gate, which is a bad trade for a check
  that gates every push.

  So this is an investigation, not a plan. Measure the gate's wall time on
  a quiet machine first -- nothing here has, because the machine was busy
  during this pass -- and if the recordings are as dominant as their
  durations suggest, try the two cheapest steps concurrently before
  reaching for the rest. DEMO-0029's teardown trap should land first;
  parallel steps make an orphan harder to attribute, not easier.
  Measured (2026-09-08), as this item asked, and DEMO-0029's teardown
  landed first as it also asked.

  The full gate takes about 54 seconds: 53.87s and 53.75s on two runs.
  Both were taken at a load average around 8, so the quiet-machine figure
  this item wanted is still missing -- something else on this machine was
  busy throughout. What the pair does show is that the number is not
  contention-sensitive: two runs under a heavy load agreed to within a
  tenth of a second, which is not what a CPU-bound gate does.

  The recordings are as dominant as their durations suggested. The gate
  makes ten recording runs; their requested durations come to about 36
  seconds, plus two `-d 0` runs that end when stopped. So roughly
  three-quarters of the gate is recording, and the remaining ~14 seconds
  is fixed setup spread over ten runs -- about 1.4s each, which agrees
  with DEMO-0012's estimate from the other direction.

  The single largest step is the scripted-actions run at 12 seconds, a
  third of all the recording time. That is a bigger lever than
  concurrency and does not risk the flakiness this item warns about.

  This item also got MORE expensive today, which is worth stating: the
  --cursor coverage added under DEMO-0030 is two further 3-second
  recordings, so about 6 of the 54 seconds is new.

  Recommendation: do not make the steps concurrent. The item's own
  objection stands -- several steps are timing-sensitive, the stop step
  already had to be rewritten around a race, and a flaky gate is a bad
  trade for a check that runs before every push. The payoff is at most
  ten to fifteen seconds. Shortening the 12-second actions run, if its
  assertions still hold, is the cheaper and safer place to look.

  Left open for the user's call rather than closed on that recommendation.
  Decided (2026-09-08) by the user, on the measurement above: leave the
  gate sequential.

  The item's own objection is what decided it. Several steps are
  timing-sensitive, the stop step already had to be rewritten around a
  race, and a check that fails at random is worse than a slow one for
  something that runs before every push. The payoff was at most ten to
  fifteen seconds of a fifty-four second run.

  The measurement stays useful whatever happens next: three-quarters of
  the gate is recording, the fixed setup is about 1.4s per run, and the
  single largest step is the twelve-second scripted-actions run. That last
  is the cheaper lever if the gate's cost ever does become a problem.
  Reviewed (2026-09-30) at the user's request. Stays considered. It is
  the same question as DEMO-0120, which was looked at again on
  2026-09-28 with a newer measurement and left for the same reason: a
  check that fails at random is worse than a slow one.
  **Layman:** The pre-push check runs nine separate recordings in a row, and waits for each.
  Kind: perf.
  Source: optimisation-pass-2026-09-08.

## 0.2.0 — Stricter guards and honest durations

Each of these changes what an existing caller receives, which is what a
MINOR is spent on while the leading zero is there.

- ✅ [DEMO-0008] **The blank check samples the display once, near the end of the run.**
  The guard asks whether the display is blank after recording. An app
  that draws nothing until the final moments passes it, and hands back
  a video that is mostly empty.

  Sampling once more, early in the run, would catch that without
  changing what the check means. The threshold is shared with --settle
  and is load-bearing in both roles, so it must not be tuned for one.
  Resolved (2026-09-19): a second sample halfway through the -d
  countdown, chosen by the user over a fixed offset or periodic sampling.
  Blank there fails the run on the spot; -d 0 keeps the end sample only.
  Threshold untouched. Gate step "a recording blank until its second half
  is refused" watched red against the build before it (exit 0).
  **Layman:** A video that was empty for most of its length can still pass the check.
  Kind: fix.
  Source: in-session-2026-09-07.

- ✅ [DEMO-0011] **Two concurrent runs sharing a name clobber each other's state file.**
  Measured, not inferred. Two `-d 0` recordings started together with no
  `-n` both write the state file for the name `default`, so the second
  overwrites the first. Stopping then removes the file and the first run is
  orphaned: it keeps recording, keeps its display, and `demoreel stop`
  answers "no recording is running" while it is still going. It had to be
  signalled by pid to shut down.

  This breaks the concurrency-safety requirement the README states -- the
  display number is picked safely, but the state file that makes a run
  addressable is not.

  The display number is already unique per run, so keying the state file by
  that, or by pid, would remove the collision without a new concept. Note
  that `cmd_stop` filters by name and then loops, so its loop can only ever
  print one line today; a fix here changes that, which is a stdout-contract
  change and therefore breaking.
  Progress (2026-09-07): re-measured during the CLAUDE.md gate, and the
  defect is narrower than this bullet reads. There IS a guard: a second
  unnamed run started while the first is recording exits 1 with "a
  recording named 'default' is already running (pid N). Use --name to
  tell this run apart from it." Verified by running it.

  The clobber survives only in the check-then-write race. `cmd_record`
  tests `statefile.exists()` near the start and calls
  `statefile.write_text(...)` only after `start_ffmpeg`, so two runs
  launched together both pass the check before either writes. Verified
  by running that too: both recorded on `:1` and `:2`, and
  `default.json` held the second run's pid and output.

  So the fix is the ordering, not a new guard -- adding one duplicates
  what is already there. Do not delete the existing `die()`; it covers
  every non-race case.
  Resolved (2026-09-19): the duplicate-name check is an flock on
  `<name>.lock` held for the run's life (`claim_name`), so it has no
  check-then-write gap. Ten simultaneous pairs: one records, one exits 1.
  Gate step "two runs started together under one name" watched red against
  the old code (both exited 0). stdout of `stop` is unchanged.
  **Layman:** Start two recordings at once without naming them and one becomes impossible to stop.
  Kind: fix.
  Source: in-session-2026-09-07.

- ✅ [DEMO-0012] **Requested duration overshoots, and every run pays about a second of fixed setup.**
  Measured: `-d 3 -s 1280x800 -- xclock` produced a 4.07 second video in
  5.09 seconds of wall clock. So the clip is about a third longer than
  asked for, and roughly a second goes on setup before anything is
  recorded.

  The causes are two fixed half-second sleeps around starting the app and
  the recorder, plus quarter-second polling granularity in the wait loops.
  Waiting on the actual condition rather than a fixed interval would
  recover most of it.

  The overshoot matters more than the latency: a caller stitching clips
  together gets lengths it did not choose. Note that making `-d` mean what
  it says changes what an existing flag means, which the versioning
  overrides make a breaking change.
  Measured (2026-09-08) during an optimisation pass, so whoever implements this
  has the anatomy rather than the symptom.

  The fixed second is two half-second sleeps and nothing else: one in
  `start_ffmpeg` after the recorder is launched, one in `cmd_record` after the
  window is moved and sized. A third, 0.1 s, was added later in `start_xvfb`
  while waiting for the auth cookie to take effect -- that one already polls a
  real condition rather than sleeping blind, and is the shape the other two
  want.

  On top of those, the wait loops poll on a 0.25 s granularity, so a window that
  appears just after a poll costs up to another quarter second, and the duration
  loop polls at 0.2 s, which is part of the overshoot half of this item.

  One thing NOT worth pursuing, measured rather than assumed: `wait_for_window`
  spawning an xdotool per poll costs about 2.1 ms of CPU each. It is negligible
  against the sleeps, so waiting on the condition is the whole of the win here
  and the process spawns are not worth removing.
  Resolved (2026-09-19): the countdown starts at ffmpeg's first
  progress report, and the recorder stops before the end-of-run sample.
  The resize and window waits poll real conditions. -d 1/3/6 now give
  1.2/3.2/6.2 s (was +1.17 s), wall time -d + 0.93 s (was + 2.3 s). The
  remaining 0.2 s is ffmpeg's own start and stop, left rather than hidden
  behind a tuned constant. Gate asserts -d 5 lands in [5.0, 5.5].
  **Layman:** Ask for a 3 second clip and you get just over 4 seconds, after a second of waiting.
  Kind: perf.
  Source: in-session-2026-09-07.

- ✅ [DEMO-0033] **When the blank check cannot take its sample, it reports the run as fine.**
  `display_is_blank` grabs one frame and, when the grab produces nothing,
  returns False -- with the comment that a failed sample is not evidence
  of a blank display. The reasoning is sound and the consequence is not:
  False means not blank, which is the success path.

  So the guard disarms itself precisely when it stops working, and it does
  so silently. That is the same shape of failure the guard exists to catch
  -- a valid file, exit 0, and nothing in the picture -- one level up.

  Demonstrated rather than argued: called against a display that cannot be
  sampled, the function returns False.

  It is not hypothetical. The sample takes the run's environment because
  the display now needs an auth cookie, so anything wrong with that
  environment produces an empty grab rather than an error, and the run
  succeeds. `wait_until_drawn` shares the function, so `--settle` returns
  immediately in the same conditions.

  The fix is to make the three cases distinct -- blank, not blank, could
  not tell -- and treat the third as a failure or at minimum a warning
  naming the reason. Failing a run that succeeds today is breaking under
  the versioning overrides, which is why this sits here rather than in the
  patch section.
  Resolved (2026-09-19): `display_is_blank` raises `SampleError` with
  ffmpeg's reason when no full frame comes back. The end-of-run check
  fails the run on it, and `--settle` stops the run. Gate step "the blank
  check says when it could not look" samples a real empty display with and
  without its cookie; watched red against the old `return False`.
  **Layman:** The check that refuses an empty video quietly passes everything if its own measurement breaks.
  Kind: fix.
  Source: recommendation-2026-09-08.

- ✅ [DEMO-0034] **A run cannot be stopped until it has already started recording.**
  A run becomes addressable when it writes its state file, which happens
  after the window appears and after ffmpeg starts -- so up to the startup
  timeout, twenty seconds by default, `demoreel stop` cannot find a run
  that is demonstrably launching.

  Reproduced with the two commands the README used to show side by side:
  the stop exits 1 saying no recording of that name is running, while the
  recording carries on. With `-d 0` that leaves a run nothing will ever
  end, which is how it was found.

  The README now separates the steps and shows a retry loop, and the gate
  retries for the same reason. Both are workarounds for the same gap, and
  three cold lanes independently read the original snippet as a defect.

  Two routes, and they are not equivalent. Writing the state file earlier
  makes the run addressable sooner, but the state file is also what the
  duplicate-name check reads, so moving it interacts directly with
  DEMO-0011 and should be designed with it rather than before it. Having
  `stop` wait briefly for a matching name is smaller, and changes what
  `stop` does when there is genuinely no such run -- which is a
  command-line surface the versioning overrides protect.

  Either way the observable behaviour of `stop` changes, so it sits here.
  Resolved (2026-09-19): the state file is written at the run's start with
  `recording:false` and rewritten once ffmpeg starts. `stop` waits for a
  starting run to record, and looks for up to STOP_GRACE (1 s) before
  saying none exists. Ten back-to-back record/stop pairs all produced a
  video. README's retry loop and the gate's are gone.
  **Layman:** Start a recording and try to stop it straight away, and you are told it is not running.
  Kind: enhancement.
  Source: recommendation-2026-09-08.

- ✅ [DEMO-0043] **On --gpu, vkcube's window is never found, so every run waits out the startup timeout.**
  Measured on 0.1.1 and on the DEMO-0012 build alike:
  `record -d 3 -s 640x480 --gpu -- vkcube` prints "no window appeared
  within 20s; recording anyway", takes about 24 s of wall time, and the
  cube sits unresized in the frame. The recording itself is correct.

  `wait_for_window` searches `xdotool search --onlyvisible --name .`, so
  the likely cause is that the window under rootful Xwayland on cage has
  no name or is not reported as visible. Not yet diagnosed.

  Fixing it changes no protected surface, so it is a PATCH, filed here
  because 0.2.0 is the next release. The gate cannot catch it: it records
  on Xvfb only (DEMO-0006).
  Resolved (2026-09-19): diagnosed as vkcube setting only _NET_WM_NAME,
  which `search --name` never reads; Xvfb had the same miss. The new
  `named_windows` keeps visible windows getwindowname can title. --gpu
  vkcube: 3.95 s wall (was ~24 s), window fills the frame. Gate step "a
  window titled only by _NET_WM_NAME is found" watched red against 0.1.1.
  **Layman:** Recording a graphics app takes twenty seconds longer than it should, and its window is not stretched to fill the frame.
  Kind: fix.
  Source: in-session-2026-09-19.

## 0.2.1 — The gate reaches the paths it documents

Checks for the two paths `ci.sh` has never exercised, plus the flag surface the
documentation check reads in one direction only. Nothing here changes a
protected surface, so the project's own ladder makes it a PATCH.

- ✅ [DEMO-0006] **Cover the --gpu backend in the CI gate.**
  The gate records on Xvfb only, so a regression in the compositor
  path would reach a user before a check caught it. Needs a runner
  with a usable card, which an ordinary GitHub runner is not.

  This is one of the two conditions for reaching 1.0.
  Decided (2026-09-20) by the user, with the options put: add the step now
  and let it skip where there is no card, rather than waiting for a runner
  with one. It records `--gpu -- vkcube` and fails if the sampled frame is
  flat, which is the failure a valid file hides. On a machine without
  `cage`, `xwfb-run` or a usable card the step skips and says so, so GitHub
  stays green while this machine gains the cover.

  Moved to the 0.2.1 group in the same decision: the work breaks no
  protected surface, so it is a PATCH under this project's own ladder, and
  the 1.0 question it feeds is its own item.
  Shipped (2026-09-20) in b7f152f. The step records `--gpu -- vkcube`,
  samples a frame through the same `assert_frame_drawn` helper the Xvfb
  smoke test now uses, and bounds the wall time so a window the search
  cannot find reads as a startup timeout rather than as a slow pass.

  Measured on this machine: RADV NAVI23 selected, WSI xcb -- so the app
  was pushed to X11 inside cage as the design requires -- dominant grey
  level 0.7921 against the 0.999 blank threshold, window found in 5s. The
  frame was looked at rather than only measured: a shaded cube filling the
  frame. The gate went from 55s to 65s.

  Both skip branches were exercised with the guard lifted verbatim: a
  missing program names it, and an absent render node says there is no
  card to reach. A skip prints its reason and is not a pass.
  **Layman:** The graphics-card recording path is not tested automatically yet.
  Kind: test.
  Source: in-session-2026-09-07.

- ✅ [DEMO-0007] **Cover a Flatpak target in the CI gate.**
  The README documents three flags a Flatpak target needs, and nothing
  checks that the recipe still works. Needs a published application to
  point at.

  This is the second of the two conditions for reaching 1.0.
  Decided (2026-09-20) by the user, with the options put: point a step at a
  real installed Flatpak rather than the stub, skipping where that app is
  absent. The stub tests demoreel's reading of the caller's command line;
  nothing today tests the recipe against Flatpak itself.

  Target is a plain GTK application from Flathub rather than finbreak,
  which is the app that hit both known traps -- a startup dialog and
  single-instance handover. `flatpak list --app` on this machine shows
  several, org.gimp.GIMP among them.

  Moved to the 0.2.1 group in the same decision, on the same ground as
  DEMO-0006.
  Shipped (2026-09-20) in b00d57f. The step records org.gimp.GIMP with the
  three documented flags and samples a frame through `assert_frame_drawn`.

  Measured: the private display is reached in about five seconds, dominant
  grey level 0.7578 against the 0.999 blank threshold. What is in frame at
  three seconds is GIMP's splash, and the step says so -- it proves a real
  Flatpak drew on the private display through those flags, not that GIMP
  finished starting.

  Two candidates were measured and rejected first, rather than guessed at.
  PeaZip is Qt and could not load its platform plugin, so no window
  appeared within the startup timeout. Millionaire exited before the end of
  the run -- MESA reported no DRI3 support -- which skips the blank check by
  design, so it returned exit 0 with a flat frame.

  Three skips, all exercised: no flatpak, the application not installed,
  and a copy already running. The last was tested against a real running
  instance, because a handover leaves the private display empty and would
  fail the step for a reason that is not demoreel's.

  The negative case -- the same app without --nosocket=wayland -- is
  deliberately not run. It reaches the user's real compositor, which means
  opening a window on their desktop, and this gate runs before every push.
  The stub step above it still covers the warning.
  **Layman:** The Flatpak recipe in the README is documented but not tested.
  Kind: test.
  Source: in-session-2026-09-07.

- ✅ [DEMO-0044] **The documented-flags check reads one direction, so six long forms are undocumented.**
  `ci.sh`'s "documented flags exist" step takes every backticked flag in
  `README.md` and asserts demoreel accepts it. The reverse is unchecked, and
  the reverse is where the drift is.

  Measured 2026-09-20 by comparing the three `--help` outputs against the
  flags README backticks: `--action`, `--duration`, `--framerate`,
  `--name`, `--output` and `--size` are accepted and appear nowhere in
  README.md, which documents only their short forms. `--version` is
  documented in prose rather than backticked, so it is an artefact of the
  extraction and not drift.

  It matters because `versioning-overrides.md` § Breaking surfaces makes
  the command line and its flags protected. An alias nobody wrote down is
  still a surface a script can depend on, and removing one would be a
  break nobody could have anticipated from the contract.

  Two halves: document the long forms in README.md, and add the missing
  direction to the gate step so the next alias cannot arrive unannounced.
  The step's counter is even named `undocumented` while counting the
  opposite direction.

  Documenting an alias that already works breaks nothing, so this is a
  PATCH. Withdrawing one instead would be a MINOR.
  Shipped (2026-09-20) in a1ad64e. Both halves: README's option table
  carries both spellings per row, and the gate step checks both directions.

  The new direction matches on a word boundary rather than with grep -F --
  a bare `-o` matches inside "read-only", and the check would have passed
  on any README containing it. `-h` and `--help` are skipped as argparse's
  own. The step's help text now includes `stop --help`, which it never read
  before.

  Proved red before green: with `--output` taken back out of the table the
  gate exits 1 and names the flag; restored, it exits 0.
  **Layman:** Six spellings of existing options work but are written down nowhere.
  Kind: doc-fix.
  Source: in-session-2026-09-20.

- ✅ [DEMO-0045] **The CI runner image changes under us on 2026-10-19.**
  Run 35510735694 (the v0.2.0 release commit) carried a GitHub annotation:
  "The ubuntu-latest label will migrate to Ubuntu 26 beginning October 19,
  2026", pointing at actions/runner-images issue 14748.

  `ci.yml` asks for `ubuntu-latest` and installs ffmpeg, xvfb, xdotool,
  x11-apps, x11-utils and xterm from apt. A package renamed or dropped on
  the new image fails the gate on a commit that changed nothing, and the
  first run to find out is whichever push lands after the switch.

  Two routes, and the choice is the user's: try the new image early by
  naming it explicitly in a branch, or pin the image so the switch happens
  when we choose it. `standards/dependencies.md` counts a runner image as a
  dependency, and a pin at latest owes no hold-ledger row -- the same
  reasoning DEMO-0010 records for the other two pins.

  Nothing about the tool changes, so this is a PATCH.
  Answered (2026-09-20) by running the gate on the new image rather than
  by choosing a route blind. The user picked the try-it-early option with
  both put.

  Branch `runner-image-probe` asked for `ubuntu-26.04` by name and
  dispatched the workflow against it (run 35517113487). The label already
  exists, a runner picked the job up, the full gate ran -- "no resolvable
  range; running the full gate" -- and every check passed on
  Ubuntu2604-Readme image 20260907.131.

  So the October migration is a non-event for this project and no pin is
  needed. `ci.yml` keeps `ubuntu-latest`, unchanged.

  The run also verified the new steps' skip branches on a real GitHub
  runner, which the local harness could only simulate: "skipped: this
  machine has no xwfb-run cage vkcube" and "skipped: this machine has no
  flatpak".

  Nothing was merged. The probe branch is deleted; the evidence is the run.
  **Layman:** The machine GitHub runs our checks on is being replaced; we should try the new one before it arrives.
  Kind: chore.
  Source: in-session-2026-09-20.

- ✅ [DEMO-0047] **`stop` hands back a path for a recording that then fails its blank check.**
  Surfaced by a `review-contract` lane reading the versioning overrides, and
  confirmed in the code rather than taken from the report.

  `cmd_stop` signals the recorder with SIGUSR1 and prints `entry["output"]`
  immediately. The recording process then takes its end-of-run sample, and
  on a blank display it dies without printing a path. So a caller running
  `out=$(demoreel stop mydemo)` holds a path for a run that failed, while a
  caller running `out=$(demoreel record ...)` correctly holds nothing.

  That is the silent-failure shape this project keeps closing: a valid
  file, a path handed back, and nothing in the picture. It is not a
  documentation defect -- the standard describes `record` accurately -- so
  it was surfaced rather than fixed in that document.

  Not obvious what the fix is, which is why this is an investigation. stop
  cannot know the verdict at the moment it signals: it would have to wait
  for the recorder to exit and take its status, which changes how long a
  stop takes and what it prints. Weigh that against the exposure before
  writing anything.

  The gate's stop step uses an app that draws, so it never meets this.
  Resolved (2026-09-25): stop now waits for the run to exit and prints the
  path only if the run succeeded. The user chose this over printing
  regardless, and over documenting the gap. Measured before the fix: stop
  returned in about 0.1 s and the recorder finished 0.7-0.9 s later, so the
  path also named a file ffmpeg was still writing -- ffprobe found no moov
  atom in it. The run now writes "result": "ok" to its state file just
  before printing, and leaves that file for stop to read. A zombie counts as
  exited, since the script waiting on stop may be the one that must reap it.
  Two gate steps, both red against the old code: stop's path must already
  probe as a finished video, and stop must fail with a blank run.
  **Layman:** Stopping a recording prints the file straight away, even when the recording turns out to be empty and fails.
  Kind: investigate.
  Source: review-contract-2026-09-20.

- ✅ [DEMO-0048] **Move CLAUDE.md's dated history into docs/history/claude-md.md.**
  What stays is what is true now and what a breach looks like. What moved
  is dated provenance, the wording a rule replaced, and the argument that
  settled a rule. Traps did not move: a trap is what is true now.

  CLAUDE.md 16158 -> 15781 bytes, and docs/history/claude-md.md is 2606.
  The saving is small because the file is almost all trap and mechanism,
  which the instruction excluded from the move. Reporting the real figure
  rather than cutting content that earns its place.

  Rule 14: no line changes for a conformer, so no gate. ./ci.sh --docs
  green.
  **Layman:** The project's instructions file now says only what is true today; the story of how each rule got there moved to a separate file it links to.
  Kind: doc.
  Source: user-request-2026-09-21 (CFG-0492, relayed via claude-b1).

- ✅ [DEMO-0049] **An app that makes Xvfb print a lot freezes the display, and demoreel with it.**
  Found when the gate hung in the GIMP Flatpak step. `start_xvfb` gave the
  server a stderr pipe and read it only while starting. Every keymap an app
  loads makes Xvfb run xkbcomp, whose warnings go to that pipe. Once it
  filled, the server blocked mid-write: no window appeared, ffmpeg could not
  connect, and an `xdotool` call waited on the frozen display with no
  timeout reaching it.

  Reproduced without GIMP: an app running `setxkbmap us` sixty times froze
  a `-d 2` run until `timeout 60` killed it.

  Resolved (2026-09-25): the server's stderr now goes to the run's display
  log, the file the `--gpu` backend already writes. It is kept when a run
  fails and removed when it succeeds. The same repro records in seconds.
  ci.sh has a step running it, and CI installs x11-xkb-utils for
  `setxkbmap`.
  **Layman:** A chatty app could freeze the private screen, and the recording hung forever instead of failing.
  Kind: fix.
  Source: in-session-2026-09-25.

## 0.2.2 — Quicker and lighter

Released early on 2026-09-26 with what was done: `demoreel shot`, the 10 s bound on display calls, the self-resize warning, and the shot log-folder fix. The user chose to cut it then because the next change, typing `type` steps exactly, is breaking. The speed and memory items planned here moved to 0.3.0 unchanged.

- ✅ [DEMO-0079] **Put a timeout on every xdotool and frame-sample call.**
  Found in the DEMO-0049 hang: `xdotool getwindowname` waited on a frozen
  display for minutes, and `--startup-timeout` never fired. The deadline
  is checked between calls, and nothing bounds a single call. The wrapper
  `xdotool()` and the sampler in `display_is_blank` both call
  `subprocess.run` with no timeout.

  DEMO-0049 removed the cause found that day. Any other way a display can
  stop answering hangs the run the same way. Give each call a timeout and
  turn an expiry into an error that names the display. A sample that
  times out is the "could not tell" answer, SampleError, never "not
  blank" -- DEMO-0033's rule.
  Resolved (2026-09-25): xdotool() and display_is_blank() both pass
  CALL_TIMEOUT (10 s; a `type` step gets 0.05 s more per character).
  An xdotool expiry dies naming the display, and a grab expiry is a
  SampleError, never "not blank". ci.sh freezes Xvfb with SIGSTOP
  mid-run: 0.2.1 hung until timeout(1) killed it at 60 s, now the run
  fails saying the display stopped answering. The grab half was
  checked on its own against a frozen bare Xvfb: SampleError after
  10.0 s.
  **Layman:** If the private screen stops answering, the recording should fail with a message instead of waiting forever.
  Kind: fix.
  Source: in-session-2026-09-25.

- ✅ [DEMO-0099] **An app that resizes itself after demoreel sizes it records partly off-frame, and nothing says so.**
  Found recording Vestige, a GLFW/OpenGL editor, with `--gpu` at the
  default 1600x1000. demoreel moved and sized the window, and
  `wait_for_size` passed. Then the app set itself to 1920x1080, larger
  than the display. In one run, the whole 32 s showed the window's corner
  at about (930, 454), with black everywhere else. In a second run it sat
  at 0,0 but was cropped at the right and bottom, cutting off a panel.
  Every check passed both times: the picture was not flat.

  Recording at `-s 1920x1080`, the app's own size, gave a correct video
  from start to finish.

  Two parts. Detect it: sample the window's geometry again when the blank
  check samples the display, and warn on stderr if it no longer matches
  the frame, naming the size the app chose so the caller can pass `-s`
  with it. Then find out whether re-applying the size once the app
  settles is safe, or starts a resize fight. Not measured on Xvfb yet.
  Progress (2026-09-25): detection shipped. window_off_frame
  reads the window's geometry beside each blank sample and warns
  once, naming the size to pass to -s. ci.sh has a step with an xterm
  that keeps shrinking itself: silent on 0.2.1, warned after the fix.
  Still open: whether re-applying the size once the app settles is
  safe, or starts a resize fight. Not measured.
  Second case (2026-09-25, from doom-ants): DOOM_Ants on a 1920x1080
  xwfb-run display sized its own window to 1708x800, so a game can
  choose a frame smaller than the display too. Their other report,
  that killing xwfb-run alone leaks cage, Xwayland and the app, does
  not apply to demoreel: measured the same day, cage/Xwayland/vkcube
  counts were unchanged after a normal --gpu run, a SIGTERM and a
  timeout(1) kill, since end_process signals the whole group.
  Closed (2026-09-26) on the detection half, which ships in 0.2.2.
  The open question, re-applying the size, moved to DEMO-0108.
  **Layman:** If an app changes its own window size after demoreel has set it, the video shows it cropped or off to one side, and demoreel doesn't warn you.
  Kind: fix.
  Source: peer-request-vestige-2026-09-25.

- ✅ [DEMO-0100] **Add `demoreel shot`, which saves one picture of an app instead of a video.**
  Asked for by the user on 2026-09-25. Decided with them: a separate
  command rather than a flag on `record`, and exactly one picture per
  run. For several pictures, run it several times.

  Same private screen and window sizing as `record`. It waits for the
  app to draw, runs any `-a` steps, writes one PNG, closes the app and
  prints the path. A flat picture fails the run, as a blank recording
  does. No `-d`, `-r` or `stop`. It holds a private run name, so it
  never collides with a recording.

  README is the design contract and says the tool makes videos, so the
  README section goes through review-contract before the code.
  Resolved (2026-09-25): built to the gated README (loop-log rows 4-5).
  prepare/launch/place_window are lifted out of cmd_record and shared;
  the display starters take a file prefix instead of a run name, so a
  shot keeps its files in a mkdtemp folder under the state dir,
  removed on success and named on failure. take_picture reads the
  saved PNG back through frame_is_flat. ci.sh: the flag check reads
  `shot --help`, a 321x241 shot of xclock passes and leaves nothing,
  a flat picture fails printing no path. Checked by eye: xclock on
  Xvfb and vkcube on --gpu. The record-demo skill lives in ~/.claude
  and still needs a line on `shot`.
  **Layman:** Take a screenshot of an app on the private screen, so nothing from your real desktop is in the picture.
  Kind: feature.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0107] **A `shot` that fails early keeps its private folder without naming it, and the folders pile up in RAM.**
  Album Builder reported two `demoreel shot` runs exiting 1 with no
  message, where a retry worked. Not reproduced: eight runs of the same
  shape against kcalc all succeeded. Every exit path in demoreel prints,
  so the message was probably dropped by the caller; asked for the exact
  capture. But the failures left four shot-* folders in
  /run/user/1000/demoreel-1000, which is tmpfs (RAM).

  README promises the kept folder is kept on failure "like the logs",
  and cmd_shot names it only on the settle-sample and final-picture
  paths. A die in launch() or place_window() keeps it silently. Fix:
  name the folder on every failure path, or remove it where there is
  nothing in it worth reading. Add a gate step that fails a shot early
  and checks the message names the folder.
  Settled (2026-09-25): the silent exit was the caller's. Album
  Builder's failing runs ended in `>/dev/null 2>&1`, which discarded
  demoreel's own message. Not a demoreel bug. The folder-naming half
  stands; album-builder deleted the four leftover folders itself.
  Resolved (2026-09-25): cmd_shot catches SystemExit from every die()
  inside its run and re-raises it naming the kept folder; the settle
  path's own "Kept:" line is removed so none names it twice. ci.sh
  shoots /nonexistent/app: 0.2.1-era code left shot-* unnamed in
  /run/user, now the message names it and the step deletes it. Gate
  green apart from the real-Flatpak step, which failed on this
  machine's unmounted document portal (/run/user/1000/doc empty), not
  on demoreel; run green with that step skipped.
  **Layman:** When taking a picture fails, demoreel leaves a small folder behind in memory and doesn't always say where it is.
  Kind: fix.
  Source: peer-request-album-builder-2026-09-25.

## 0.3.0 — Friendly at a terminal

A person at a terminal gets as much from demoreel as a script does. The command line keeps its rules: no prompts, no config file, and stdout carries the path and nothing else. The graphical window the user also asked for on 2026-09-25 is 0.6.0. It builds on the error wording, countdown and restructured recording loop made here.

This is a MINOR because two changes to the `-a` grammar are breaking, both chosen by the user on 2026-09-26: `type` types its text exactly (DEMO-0101), and the pointer starts in a corner rather than the centre (DEMO-0103). The speed and memory items first planned for 0.2.2 moved here too.

- ✅ [DEMO-0050] **Show worked examples at the end of `--help`.**
  `demoreel --help` and `demoreel record --help` list the flags and nothing
  else. A person meeting the tool for the first time has to go to README.md
  to learn what a working command looks like.

  Add an examples block under each: a timed recording, `-d 0` with `stop`,
  scripted actions, `--gpu`, and a Flatpak with its three flags. argparse
  carries this as an epilog with RawDescriptionHelpFormatter.

  The gate already checks that every flag README documents is one the tool
  accepts. Extend it so every example in `--help` also parses.
  Resolved (2026-09-28): EXAMPLES and RECORD_EXAMPLES are the epilogs,
  and the parser moved into build_parser() so ci.sh can use it. The
  gate step "every --help example parses" shows red with no examples,
  a bad -a step and an example naming no app.
  **Layman:** Typing demoreel --help shows real commands you can copy, not just a list of options.
  Kind: ux.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0051] **Name the install command when a required program is missing.**
  Today a missing program stops the run with its name: `missing required
  program(s): xdotool`. A person then has to find which package provides
  it, and the name differs by distro -- `xwfb-run` comes from
  `xwayland-run`, and `setxkbmap` from `x11-xkb-utils` on Debian.

  Read /etc/os-release and name the install command for openSUSE, Debian
  and Ubuntu, Fedora and Arch, for the backend in use. An unknown distro
  gets the program names as today.

  The package table is knowledge about distros, not about apps, so it does
  not breach the per-app rule. It is shared with the setup-check item
  below, and written once.
  Resolved (2026-09-27): PACKAGES maps each program to its package for
  zypper, apt, dnf and pacman, looked up that day in each distro's own
  index (rpm here; apt-file on ubuntu:24.04 and debian:stable; dnf
  repoquery on fedora; pacman -F on archlinux). distro_family() reads
  ID and ID_LIKE from /etc/os-release; an unknown distro gets the names
  only, as before. Gate step with a PATH lacking xdotool, red on the old
  code. DEMO-0052 reuses the table.
  **Layman:** If something demoreel needs isn't installed, it tells you the exact command to install it.
  Kind: ux.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0052] **Add `demoreel check`, which tests a machine's setup without recording.**
  The only way to learn whether a machine can record is to record, and a
  missing program is reported one run at a time.

  `demoreel check` reports every program each backend needs, whether
  Xvfb starts, and for `--gpu` whether a render node exists. It names the
  install command for each gap, from the table the missing-program item
  uses. It exits non-zero if the default backend cannot record.

  A new subcommand is a MINOR change under the versioning overrides. It
  prints to stderr, so stdout keeps its one-line contract.
  Resolved (2026-09-27): cmd_check reports "record and shot" and
  "--gpu" as ready or NOT READY: missing programs (with DEMO-0051's
  install hint), libx264 (DEMO-0117), for the default backend an Xvfb
  started and locked the way a run does, and for --gpu a /dev/dri
  renderD* node. stderr only. Exits 1 only when the default backend is
  not ready. Checked with doctored PATHs (missing tools, no libx264, an
  Xvfb that fails). Gate step: ready here with empty stdout, NOT READY
  with the install command without xdotool. README mentions it.
  **Layman:** One command tells you whether this computer is ready to record, and what to install if not.
  Kind: feature.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0053] **Show a live countdown while recording, when stderr is a terminal.**
  A person running `demoreel record -d 30` sees one line saying recording
  has started, then nothing until it ends. There is no sign the run is
  alive, or how long is left.

  When stderr is a terminal, update one line in place with the time left,
  or the time so far on a `-d 0` run. End with a summary: length and file
  size. When stderr is not a terminal -- a script, a log, a Claude session
  -- print exactly what is printed today, so callers see no change.

  The display is magnified on this machine, so keep it to one short line
  and no colour.
  Resolved (2026-09-27): progress() writes one line in place with \r
  and \033[K (no colour) when stderr is a tty: "recording, Ns left", or
  "recording for M:SS (Ctrl+C to finish)" on -d 0. note() clears it
  first; summarise() prints length and size after vouch_for. Off a tty
  nothing new is written. Both tolerate a closed terminal (DEMO-0115).
  Checked on a pty for -d 3 and -d 0 + Ctrl+C. Gate step red on the old
  code, green after. README says so.
  **Layman:** While it records, you see how many seconds are left instead of a silent wait.
  Kind: ux.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0054] **Make Ctrl+C a documented, tested way to finish a recording.**
  A person running `demoreel record -d 0` in the foreground will reach for
  Ctrl+C, not a second terminal. The code catches SIGINT and finishes the
  video, but README never says so and the gate never tests it.

  Unverified: Ctrl+C at a terminal signals the whole foreground process
  group. The app is started in its own session and escapes that. Whether
  ffmpeg does has not been checked. If ffmpeg gets SIGINT directly, it
  may stop on its own before demoreel asks it to. Measure that first.

  Then document it beside `stop` and add a gate step that sends SIGINT
  to the process group and checks for a finished video.
  Resolved (2026-09-27): measured SIGINT to the run's process group.
  --gpu was fine (cage has its own session; wf-recorder finishes on
  SIGINT). On Xvfb the run exited 0 with a video, but Xvfb shared the
  group and died, the app died with it, and check_at_end skipped the blank
  sample as if the app had closed itself. ffmpeg also gets the SIGINT and
  finishes the file itself, which is harmless. Xvfb now starts in its own
  session; end_server kills the group for both backends. README documents
  Ctrl+C beside stop. Gate step: Ctrl+C gives a finished video, and on an
  app that draws nothing it fails "blank at the end". Red on the old code
  ("could not sample"), green after.
  **Layman:** Pressing Ctrl+C should stop the recording and still leave you a good video.
  Kind: test.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0055] **Rewrite every error so it says what happened and what to do next.**
  Some errors already do this -- the blank-display error names both
  likely causes and the fix for each. Others are terse: `--size must look
  like 1600x1000`, or `Xvfb did not start.` followed by the server's own
  output.

  Go through every `die()` and `note()` and make each one name the
  problem, the likely cause, and the next step.

  This goes before the translation work in 0.4.0, which translates these
  same messages. Rewording them after translation means translating twice.
  Resolved (2026-09-27): went through every die() and note() (listed
  with ast). Those already naming cause and next step were left alone.
  Rewritten: signal exit, state dir, Xvfb and GPU display start, cookie
  write, recorder starts, GPU finish, --size (an odd size now suggests the
  next even one), could not run the app, app exited before a window (the
  command to run it alone), no window / nothing drawn (the flag to raise),
  no video, stop with no match (names what is running). Malformed -a
  steps crashed with a traceback: parse_step() now reads every step before
  the display starts and gives an example. Clauses the gate greps for are
  unchanged. Gate step red on the old code (IndexError), green after.
  **Layman:** Every error message tells you in plain words what went wrong and how to fix it.
  Kind: ux.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0056] **Add tab completion for bash, zsh and fish.**
  Complete the subcommands, every flag, the `-a` action verbs, and the
  names of running recordings for `demoreel stop`, read from the state
  directory.

  Hand-written scripts, not a dependency. argcomplete would need a
  package installed, and the tool is standard library only. The gate
  checks that each script names every flag the parser accepts, the same
  check README's flags already get.
  Resolved (2026-09-28): completions/demoreel.bash, _demoreel and
  demoreel.fish. Running names come from demoreel's own live_runs() via
  python3, never from the lock, which a completion must not take. The
  gate step drives each shell (zsh through zpty) and was shown red with a
  flag missing from bash, `hold` missing from zsh, and fish listing every
  state file. CI now installs zsh and fish so GitHub covers all three.
  **Layman:** Pressing Tab completes demoreel's commands and options, like it does for other programs.
  Kind: feature.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0057] **Write a man page.**
  A person used to Linux tools types `man demoreel`, and there is nothing.

  Write one covering both subcommands, every flag, the action grammar,
  exit status, files under the state directory, and the Flatpak and
  `--gpu` notes. The gate checks it names every flag, like README.

  The install packages in 0.5.0 put it where `man` finds it. Until then,
  `man ./demoreel.1` reads it in place.
  Resolved (2026-09-28): demoreel.1 at the top of the repository, with
  no version or date in .TH so a release has nothing more to bump. The
  gate step names every option, subcommand and step against the parser,
  and runs groff -ww; shown red with an option and a step removed, and
  with an undefined macro.
  **Layman:** `man demoreel` works, like it does for other command-line tools.
  Kind: doc.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0058] **Give README an Install section and a quick start written for a person.**
  README has a Quick start but no Install section. It lists what must be
  installed only under Constraints already verified on this machine, which
  reads as a note to ourselves. A section headed for Claude Code sessions
  sits above the one on Flatpaks.

  Add an Install section per distro. Lead with a person's path: install,
  record, watch the video, stop a long recording. Keep the section for AI
  callers, placed after the human path.

  Verify it by running it: `verify-instructions` in a clean container per
  distro, not by reading it.
  Progress (2026-09-27): podman images opensuse/tumbleweed, ubuntu:24.04,
  debian:stable, fedora:latest and archlinux:latest were pulled to look up
  package names (DEMO-0051) and are kept for this item's per-distro
  verify-instructions run. Remove the ones this project pulled once it is
  done (ubuntu:24.04 was already there before).
  Resolved (2026-09-28): verify-instructions at --isolation container on
  opensuse/tumbleweed, debian:stable, ubuntu:24.04, fedora:latest (44)
  and archlinux:latest. On each: the install line, clone and link as an
  ordinary user, demoreel check, and a 3-second xclock recording that
  came out h264 1600x1000. Stock ffmpeg on openSUSE and Fedora was
  reported not ready, and ready after the Packman / RPM Fusion step.
  Substituted: root for sudo, non-interactive flags, a package-list
  refresh on the fresh images, auto-trusting Packman's key (README now
  says to answer `a`). Found: ~/.local/bin is never on PATH on Arch, even
  in a new login shell; README's ~/.bashrc line fixed it on all five.
  Unverified here: xdg-open (no desktop) and --gpu recording (no card);
  the --gpu package names all resolved. The images this project pulled
  are removed.
  **Layman:** The front page explains how to install it and make a first video, step by step.
  Kind: doc.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0059] **Put a short demo video at the top of README.**
  A person landing on the repository reads prose about a video tool
  without seeing a video.

  Record a short clip of a real app with scripted actions, with demoreel,
  and embed it at the top of README. Keep the command that made it beside
  it, so the clip is also a working example.

  This is inside the repository, so it does not meet the 1.0 condition in
  versioning-overrides.md. That needs use outside it.
  Decided by the user (2026-09-27): the clip is a small, compressed file
  committed in the repo under docs/, recorded with demoreel itself, kept
  around 1 MB or less. Not a GIF, and not hosted elsewhere.
  Decided by the user (2026-09-28): an animated WebP committed under
  docs/, shown at the top of README as an image. Replaces the MP4 of
  2026-09-27, because GitHub strips a video tag in a README and does not
  play a video file stored in the repo. Still in the repo, not hosted
  elsewhere, not a GIF, around 1 MB.
  Resolved (2026-09-28): docs/media/readme-demo.webp, 58 KB, 800x500,
  KCalc driven by -a steps (click, 1234*5678, Return, /2, Return), with
  both commands beside it in README. Checked on GitHub after the push:
  the rendered README keeps the <img>, and the file is served as
  image/webp. Not observed playing in a browser (the Chrome extension
  was not connected); the file is a valid animated WebP (ANIM chunk, 46
  frames).
  **Layman:** The project page shows a video made with demoreel, so people see what it does before reading.
  Kind: marketing.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0081] **Split `cmd_record` into its stages before the countdown hooks into it.**
  `cmd_record` is by far the longest function in the file. It checks
  dependencies, parses the size, starts the display and app, sizes the
  window, waits for a draw, records, samples, tears down and reports, all
  inline, sharing locals across the whole span.

  The countdown in this version needs a hook in the recording loop. The
  GUI in 0.6.0 needs progress from it too. Split it into its stages, with
  the `try`/`finally` teardown kept in one place, before either lands.

  The file stays one file. Splitting it into modules would give up the
  single-executable property CLAUDE.md states, for no gain.
  Resolved (2026-09-27): cmd_record now reads as its stages: launch,
  place_window, settle, start_recorder, run_countdown (the loop the
  countdown hooks into), stop, check_at_end, then vouch_for after the one
  try/finally teardown. The five shared sample locals became a Checks
  object. Stage bodies moved unchanged. Still one file. Full ./ci.sh green.
  **Layman:** The main recording function does everything in one long block; break it into clear steps.
  Kind: refactor.
  Source: in-session-2026-09-25.

- ✅ [DEMO-0098] **Add a held-key action, for apps that move while a key is down.**
  Asked for by the vestige session on 2026-09-25: its demo would show
  walking forward by holding W for a few seconds. The `-a` grammar has
  `key`, which presses and releases at once, and nothing that holds.

  Add `hold KEY SECONDS`, built on xdotool keydown and keyup. The keyup
  must run on every exit path, including a stop mid-hold, or the key stays
  down on the private display for the rest of the run.

  A new verb extends the grammar without changing an existing one, so it
  is MINOR under the versioning overrides. README, `--help` and the tab
  completion list it with the others.
  Resolved (2026-09-27): `hold KEY SECONDS` = xdotool keydown, a wait on
  the stop event, and keyup in a finally. A bad step dies naming the
  form ('hold w 3'). In --help for record and shot, and in README. Gate
  step holds `a` in an xterm and stops mid-hold: 22 auto-repeated letters
  during, none after. Red with the keyup skipped on a stop (35, then 72).
  Tab completion (DEMO-0056) must list it too.
  Follow-up (2026-09-27): the vestige session asked for this but was not
  running when it shipped, so it has not been told. Message it when one
  is live (ListAgents), naming `-a 'hold w 3'`.
  **Layman:** Let a demo hold a key down for a few seconds, e.g. to walk forward in a 3D scene.
  Kind: feature.
  Source: peer-request-vestige-2026-09-25.

- ✅ [DEMO-0108] **Find out whether re-applying the frame size after an app resizes itself is safe.**
  Split from DEMO-0099, whose detection half shipped in 0.2.2: demoreel
  warns once and names the size the app chose. Still open: re-apply the
  frame size once the app settles, or does that start a resize fight?
  Measure on both backends with Vestige (sets 1920x1080 on a 1600x1000
  display) and DOOM_Ants (sets 1708x800 on 1920x1080). Not measured yet.
  Progress (2026-09-28): asked the vestige and doom-ants sessions
  (session_message ids 120, 121) for the exact command to launch each
  app for a recording; no reply yet. Builds exist:
  Vestige/build-release/bin/vestige and
  DOOM_Ants/packaging/build/doom_ants-0.7.2-x86_64.AppImage. The vestige
  message also delivered the `-a 'hold w 3'` note (DEMO-0098).
  Resolved (2026-09-28): re-applying is safe for both apps measured.
  Method: a scratch copy of demoreel that, when window_off_frame fires,
  runs windowmove 0 0 and windowsize WxH, then logs the window geometry
  every 0.1 s for 8 s. Launch commands from the vestige and doom-ants
  sessions.
  Vestige, --gpu --settle 60 -s 1600x1000 --demo-flythrough: drifted to
  1920x1080 before halfway; after the re-apply it held 1600x1000 for all
  8 s (one geometry, no fight). It redrew the whole scene at the new
  size, letterboxed to keep 16:9; before, the frame showed a crop.
  Vestige was not tried on Xvfb, where a GPU app records black.
  DOOM_Ants 0.7.2 AppImage, -windowed, renderer 0, -s 1920x1080: no
  drift on Xvfb or --gpu; it filled the frame both times. The 1708x800
  case did not reproduce with that command.
  Limit: 8 s watched, two apps. Follow-up to build it: DEMO-0121.
  **Layman:** When an app changes its own window size, demoreel now warns; this checks whether it could safely put the size back instead.
  Kind: investigate.
  Source: peer-request-vestige-2026-09-25.

- ✅ [DEMO-0073] **Cap ffmpeg's encoder threads, which set most of a recording's memory.**
  Measured 2026-09-25, during a default 1600x1000 recording of xclock:
  ffmpeg 537568 kB resident, Xvfb 62472 kB, demoreel 23756 kB, the app
  9504 kB.

  ffmpeg's share follows x264's thread count, which defaults to a
  multiple of the cores -- twelve here. Encoding a 1600x1000 test pattern
  for ten seconds at the tool's own settings, peak resident memory:

    threads auto   571136 kB   1.23 s
    threads 8      377220 kB   1.58 s
    threads 4      306696 kB   2.49 s
    threads 2      267116 kB   2.49 s

  Every setting stays several times faster than real time. Fewer threads
  also leave more CPU for the app being recorded, which is what the video
  shows.

  Before choosing a number: a test pattern is harder to encode than most
  screens but is not a live capture. Record a busy app at the default
  size on a machine with fewer cores, and read ffmpeg's dropped and
  duplicated frame counts. A cap that drops frames is not worth the
  memory. Encoding parameters are not a breaking surface.
  Progress (2026-09-28): the drop test the item asked for is done.
  glxgears full-frame on a 1600x1000 Xvfb, with Xvfb, the app and ffmpeg
  all pinned to 4 cores (taskset -c 0-3), ffmpeg with start_ffmpeg's
  exact arguments plus -threads N, 12 s, two runs each, load 1.5-4.7:
    auto 315 MB, 8 358 MB, 4 276 MB, 2 236 MB peak RSS;
    every run 360 of 360 frames, drop=0 dup=0.
  On this 12-core machine auto is 528 MB (DEMO-0074's run). Next: add
  "-threads", "4" to start_ffmpeg's x264 options with a comment citing
  this, run ./ci.sh, re-measure peak RSS on a real record (about 530 ->
  about 280 MB expected), then flip. wf-recorder (--gpu) was not
  measured for threads and peaks near 150 MB already (DEMO-0074).
  Resolved (2026-09-28): start_ffmpeg passes -threads 4. ./ci.sh green.
  Two default 1600x1000 xclock recordings, load about 2 on 12 cores:
  ffmpeg peak 265728 kB and 271796 kB, down from 537568 kB.
  **Layman:** The video encoder uses far more memory than it needs; limiting it roughly halves that.
  Kind: optimize.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0074] **Measure the `--gpu` backend's memory, and cut what it does not need.**
  The Xvfb path was measured on 2026-09-25; the `--gpu` path was not. It
  runs xwfb-run, cage and Xwayland in place of Xvfb, and the recorded app
  has a GPU context. Measure each process's resident memory during a
  `--gpu -- vkcube` run and compare against the Xvfb figures. File a fix
  only for what the numbers show.
  Resolved (2026-09-28), measured, no fix filed. Each process's VmHWM
  (the kernel's peak-RSS mark), sampled every 0.2 s over its whole tree,
  during `record --gpu -d 10 -- vkcube`, three runs:
    wf-recorder 138544-150116 kB, cage 83668-102264 kB, Xwayland 88960-
    89092 kB, vkcube 30876-30940 kB, demoreel (python3) 26896-27136 kB.
  While recording that is about 400 MB. The same run on Xvfb with xclock:
  ffmpeg 528500 kB, Xvfb 131492 kB, demoreel 27160 kB, app 9452 kB, about
  700 MB. So --gpu is the lighter backend, and its largest part is the
  encoder again. A second ffmpeg of about 138 MB is the stutter measure
  (mpdecimate over the finished file); it runs after recording stops, so
  it does not raise the run's peak. Nothing here holds memory a setting
  would remove: cage and Xwayland are the backend itself. The encoder
  cap is DEMO-0073. The machine was busy (load ~4 on 12 cores), which
  moves timings, not peak memory. This item's first line predates the
  backend change: it runs cage, Xwayland and wf-recorder, not xwfb-run.
  **Layman:** Find out how much memory the graphics-card recording mode uses, and trim it.
  Kind: investigate.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0075] **Notice `stop` at once, instead of up to a fifth of a second late.**
  The recording loop in `cmd_record` sleeps 0.2 s between checks, and the
  signal handler only sets a flag. Python resumes an interrupted sleep
  after a handler runs (PEP 475), so a stop lands up to 0.2 s late. That
  short extra tail ends up in the video.

  Wake the loop from the handler -- a threading.Event waited on with a
  timeout, or signal.set_wakeup_fd. Measure the time from signal to
  ffmpeg's quit, before and after.
  Resolved (2026-09-27): _stop is a threading.Event; the recording loop
  and the `wait` action wait on it instead of sleeping. Measured signal to
  loop exit, in process, 30 stops at random moments: before median 107 ms,
  max 192 ms; after 0.1 ms. The loop exit calls stop_recorder straight
  away, so this is the signal-to-quit delay; the end-to-end figure was not
  taken separately. A stop 0.1 s into `wait 5` now returns at 0.10 s. New
  gate step: red at 195 ms with the sleep put back, green at 0.1 ms.
  **Layman:** The recording reacts to a stop request immediately rather than after a short pause.
  Kind: perf.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0076] **Find where the time goes between `stop` and a finished video.**
  Measured 2026-09-25 with xclock: the recorder exits 0.7 to 0.9 s after
  `stop` signals it. Since DEMO-0047, `stop` waits that long before it
  answers. The steps in that gap: ffmpeg finishing and its faststart pass,
  the end-of-run blank sample, which starts a second ffmpeg to grab one
  frame, then ending the app and the display.

  Time each step, then shorten the largest. The faststart pass stays --
  DEMO-0013 decided that on measurement. The blank sample must stay a real
  sample of the display.
  Resolved (2026-09-28). Timed per step with a harness that wraps
  demoreel's functions without editing it, 5 runs each of xclock and
  kcalc at 1600x1000, machine quiet (load 1.7-2.1). Stop to exit:
  median 0.47 s (item said 0.7-0.9). Largest step: the end-of-run
  blank check, 0.25-0.26 s = ffmpeg grab 0.15 + analysis 0.11. Then
  stop_recorder 0.11 (ffmpeg finishing, faststart included), vouch_for
  0.09, teardown 0.01. Shortened the analysis: frame_is_flat now counts
  one candidate (the mode of a 1-in-997 sample) and decides exactly,
  falling back to dominant_fraction only when the candidate is under
  1 - threshold. Verdicts diffed old vs new over 13 frames (real app
  screens, threshold edge cases, a frame built to force the fallback):
  0 moved; busy frame 102 ms -> 0.7 ms. After: stop to exit 0.36-0.42 s,
  check_at_end 0.15 s. The grab stays a real sample of the display.
  **Layman:** Stopping takes nearly a second; find out which step is slow and speed it up.
  Kind: investigate.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0077] **Find where the time goes between launch and the first recorded frame.**
  DEMO-0042 measured about 1.4 s of fixed setup per run. The steps:
  starting Xvfb, installing the cookie and waiting for the reset,
  launching the app, polling for its window, resizing and waiting for
  the size, optional `--settle`, then ffmpeg's first frame. Several of
  these poll at a fixed interval.

  Time each step with a real app and shorten the largest. Every
  safety check stays: the cookie ordering and the window-size wait each
  fixed a real defect.
  Resolved (2026-09-28), measured, no fix needed. Same harness, 5 runs
  each, quiet machine. Launch to capturing: median 0.46 s with xclock,
  0.57 s with kcalc (DEMO-0042 measured about 1.4 s). Steps: python
  start 0.11, Xvfb + cookie + app launch 0.10, finding the window
  0.07 (xclock) / 0.18 (kcalc: the app's own startup), resize wait
  0.005, ffmpeg start to first frame 0.17. The largest demoreel-owned
  step is ffmpeg's own start-up, which the first-frame signal must wait
  for (DEMO-0012). Nothing left worth shortening.
  **Layman:** Starting a recording has a fixed delay; find out which step is slow and speed it up.
  Kind: investigate.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0078] **Shorten the gate's longest step, the scripted-actions recording.**
  DEMO-0042 measured the gate and found the scripted-actions step the
  single largest, a recording of about twelve seconds. It closed the
  parallel-steps idea as considered and named this step as the cheaper
  lever. Since then, steps added for DEMO-0006, DEMO-0007, DEMO-0047 and
  DEMO-0049 have made the gate longer.

  Shorten the waits inside that step to what the assertions need, and
  check it still fails when an action is broken.
  Resolved (2026-09-28). The premise had moved: the scripted-actions
  step now takes about 4.5 s, because a run already ends when its app
  closes. Timed per step on 2026-09-28 (machine busy, load ~4-6 on 12
  cores, so ranking only), the longest was "a display that stops
  answering fails the run", 39 s of a 169 s gate. Of that, 25 s was
  teardown: stop_recorder's graceful 15 s + 5 s and end_server's 5 s,
  each waiting on the frozen display for a video the run does not
  return. Now a display-call timeout sets _display_gone, and the
  recorder and the display are killed at once. The run fails in 13 s,
  with the same message. The step asserts it gives up within 25 s: red
  on the previous commit (38 s), green on the fix (13 s). Longest step
  after: 14 s.
  **Layman:** The pre-push checks spend the most time in one test; make that test quicker.
  Kind: perf.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0080] **Replace the hand-written wait loops with one polling helper.**
  The file has several loops that poll with a fixed sleep and a deadline:
  waiting for the display after the cookie reset, for the window, for its
  size, for the first draw, for a starting run in `stop`, and now for a
  stopped run to exit. Each picks its own interval, and each writes its
  own deadline arithmetic.

  One helper, taking a check, a timeout and an interval. Tuning the
  intervals is then one change, which is what the launch-time item in this
  version needs, and a new wait cannot get the deadline wrong. Behaviour
  stays the same, and the gate proves it.
  Resolved (2026-09-27): poll(check, timeout, interval, grow, ceiling)
  now carries seven waits: the lock, the window, its size, the first draw
  (its 0.1 s growing to 1 s kept), stop finding a run, stop waiting for it
  to record, and stop waiting for it to exit. Intervals unchanged. Left
  out on purpose: the three pipe reads, which wait in select, and the
  recording loop, which DEMO-0081 and DEMO-0075 rework. Full ./ci.sh green.
  **Layman:** Several bits of code each wait for something in their own way; make them share one tidy method.
  Kind: refactor.
  Source: in-session-2026-09-25.

- ✅ [DEMO-0082] **Check what happens when the output path is a symlink someone else planted.**
  ffmpeg is started with `-y`, so it overwrites whatever is at the `-o`
  path. If a caller records to a shared directory such as `/tmp`, another
  local user can create a symlink at that name first. The video would
  then be written through it, over a file the caller owns.

  Unverified: most distros set fs.protected_symlinks=1, which refuses to
  follow such a link in a sticky world-writable directory. Whether this
  machine, and the GitHub runner, do was not checked, nor what ffmpeg does
  when the open is refused. Measure it. If the protection is not
  guaranteed, refuse an output path that is a symlink the caller does not
  own, the same way `state_dir()` refuses a planted directory. SECURITY.md
  gets the result either way.
  Resolved (2026-09-27): worse than the item assumed. prepare() called
  resolve() on -o and --app-log, so demoreel followed the link itself and
  fs.protected_symlinks (1 here) never applied: a link at the -o path had
  its target overwritten, exit 0. own_path() now refuses a symlink whose
  owner is not the caller, and follows the caller's own. Gate step uses a
  root-owned /usr/bin link as the foreign one; red on the old code (it
  wrote through to /usr/libexec/getconf/getconf), green after. SECURITY.md
  records it. The GitHub runner's sysctl was not checked; the refusal does
  not depend on it.
  **Layman:** Make sure another user on the same computer can't trick demoreel into overwriting one of your files.
  Kind: security.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0101] **Quotes inside a `type` step are silently removed before the text is typed.**
  Found recording Ants Terminal for its session. `-a "type printf '...'"`
  typed printf and its argument with the single quotes gone, because
  run_action splits every step with shlex before joining the words back
  for `type`. The shell then ran the colour codes as commands. Wrapping
  the text in double quotes works around it.

  `type` should take the rest of the step verbatim after the verb, since
  it is text to type, not arguments. That changes what an existing step
  types, so check it against the versioning overrides first. README's
  Scripted steps list gets one line on quoting either way.
  Resolved (2026-09-26), breaking, so it opens 0.3.0 (user's choice).
  `type` now types everything after the verb and one whitespace
  character, exactly. The other verbs keep shlex, and an unbalanced
  quote there now dies with one line instead of a traceback. ci.sh's
  scripted-actions step types an apostrophe, both quotes and a double
  space; red on 0.2.2 (ValueError), and a mutant typing the joined
  args typed nothing and failed it.
  **Layman:** Typing a command with quotes in a demo loses the quotes, so the command on screen goes wrong.
  Kind: fix.
  Source: peer-request-ants-terminal-2026-09-25.

- ✅ [DEMO-0102] **A Qt app recorded with an isolated, empty config gets a half-dark palette.**
  Reported by games-hub-35. With XDG_CONFIG_HOME pointed at an empty
  directory, so the owner's settings stay out of frame, Qt takes the
  window background dark and the text light-theme: dark on dark grey,
  and a menu entry invisible. With the owner's kdeglobals it is
  readable. Reproduced by them on Xvfb at 1600x1000.

  The isolation belongs to the caller's command, not to demoreel, so
  this is documentation: README and the record-demo skill say to copy
  ~/.config/kdeglobals into an isolated config. Not verified here yet.
  Also from finbreak (2026-09-25): a single-instance app need not be
  closed on the real desktop if the caller points its XDG_* dirs at a
  temp folder, since its socket lives under them. Say that beside the
  single-instance note. And say the "Failed to create wl_display" line
  a Qt app logs is expected: it is demoreel's unresolvable
  WAYLAND_DISPLAY working. QT_QPA_PLATFORM=xcb stays declined.
  Resolved (2026-09-26) in README "Things that catch you out".
  Reproduced with kcalc on Xvfb via `demoreel shot`: XDG_CONFIG_HOME
  pointed at an empty folder gave labels too dark to read; with
  ~/.config/kdeglobals copied in, readable. README now says to copy it,
  states finbreak's XDG-lock option beside the single-instance note, and
  says a Qt app may print "Failed to create wl_display" (kcalc printed
  nothing, so "may"). The record-demo skill's half is asked of claude-04.
  **Layman:** Recording a KDE or Qt app with fresh settings can make its text dark on dark and hard to read.
  Kind: doc.
  Source: peer-request-games-hub-2026-09-25.

- ✅ [DEMO-0103] **The pointer starts in the middle of the private screen and triggers hover highlights.**
  Reported by games-hub-35: a fresh Xvfb puts the pointer at the
  centre, so the tile under it shows a hover highlight in frame before
  any step runs, even though --cursor is off and no pointer is drawn.

  Either move the pointer to a corner before the app starts, or say in
  README that a first `move` step clears it. Measure which apps it
  affects first.
  Resolved (2026-09-26), breaking, in 0.3.0 (user's choice: park it,
  not just document it). launch() parks the pointer at the bottom-right
  corner on both backends: before the app starts on Xvfb, as soon as the
  display exists on --gpu. Xvfb also needed -noreset: it reset on its last
  client leaving, which put the parked pointer back at the centre the
  moment the parking xdotool exited. Measured with an app reading
  `xdotool getmouselocation` at start: 0.2.2 X=200 Y=150, park without
  -noreset X=200 Y=150, fixed X=399 Y=299 on a 400x300 display; --gpu
  reads 399,299 a second in. ci.sh has the step; the --cursor step now
  moves the pointer mid-frame, since a cornered pointer is mostly off
  the picture.
  **Layman:** Before any scripted step, the hidden mouse pointer sits mid-screen and can light up whatever is under it.
  Kind: ux.
  Source: peer-request-games-hub-2026-09-25.

- ✅ [DEMO-0109] **A GPU-heavy app recorded with `--gpu` comes out at a few new frames a second, and nothing says so.**
  Reported by vestige-1a. Vestige's fly-through at 1920x1080 on --gpu
  recorded 83-89 unique frames of 770-910 (mpdecimate), while its own
  profiler showed 35-62 fps throughout. tblend shows exact duplicates in
  runs with a jump about every 13 frames, including where the app ran a
  steady 62 fps. glxgears at the same size records ~93% unique, so light
  apps are fine. Ruled out by them: software GL (radeonsi on an RX 6600),
  resolution, vsync, the app's own speed under the same xwfb-run+cage.
  Their hypothesis, unverified: under GPU saturation the Xwayland root
  that x11grab reads is refreshed only occasionally.

  Two parts. Find the cause and fix the capture if it can be fixed here
  (compositor-side capture is a different tool; see CLAUDE.md's
  Wayland-only note). And make it visible: a low unique-frame ratio after
  a --gpu run should be reported, as a blank video is.
  Measured (2026-09-26), GPU 0% busy before each run, doom-ants
  holding its GPU work: Vestige repro at 1920x1080, -d 25. demoreel as
  is: 756 frames, 67 unique. With -fps_mode passthrough: 753 frames, 90
  unique, so x11grab delivers ~30 grabs/s on time and ffmpeg pads
  nothing; dup_frames cannot see this. The grabs return a stale picture.
  Grabbing the app window (-window_id) beside a root grab: 361 frames,
  89 unique vs root 792/142, so the window is stale too. Next: does
  compositor-side capture (wlr-screencopy via wf-recorder, in the OSS
  repo, not installed) see every frame? The warning must compare frame
  content, not read dup_frames.
  Confirmed (2026-09-26): compositor-side capture sees every frame.
  wf-recorder (installed with the user's OK) on cage's own socket,
  12 s beside a normal demoreel run of the same Vestige fly-through:
  643 frames, 643 unique (~54 fps). demoreel's x11grab over the same
  run: 588 frames, 156 unique. GPU read 70% during it, which is Vestige
  itself. So the stale picture is Xwayland's X-side copy, and capturing
  from cage on --gpu is the fix candidate; that changes a runtime
  dependency and the README contract, so it goes to the user first.
  Switch attempted (2026-09-26, user chose "switch, plus a warning"),
  blocked on sizing. cage's headless output is always 1280x720 and
  xwfb-run starts Xwayland with -fullscreen, so the X screen is SCALED
  into it: an 800x600 xterm came out stretched, and the 643/643 Vestige
  capture above was shrunk to 1280x720. wlr-randr (installed with the
  user's OK) resizes the output, but Xwayland 24.1.13 keeps its first
  size: after resizing to 1920x1080 a red xterm filled only the top-left
  1280x720 (55.6% of the frame black, exactly the uncovered share), and
  `xrandr -s` on the X side changed nothing. Resized cage + wf-recorder
  on Vestige: 357 frames, 344 unique, but only 1280x720 of the picture.
  So the output must be sized BEFORE Xwayland starts, which xwfb-run has
  no hook for: capturing from cage means demoreel starting cage and
  Xwayland itself. wf-recorder also needs -D, or SIGINT is ignored while
  the screen is still, and -y, or it prompts before overwriting.
  Closed (2026-09-26) on the visible-failure half, the user's choice
  of "a note on --gpu runs". changed_share counts frames that differ
  (mpdecimate hi=lo=256, frac=0) over 10 s from the middle; below 70%
  a --gpu run prints a note worded "if the app was moving". Measured:
  Vestige 48%, vkcube 96%, a still xterm 1%; synthetic stutter 27%,
  smooth 100%. ci.sh pins both, and the vkcube --gpu step now fails if
  it draws the note. The capture fix itself is DEMO-0111.
  **Layman:** A demanding 3D app looks smooth on screen but its demoreel video stutters badly, and demoreel doesn't warn you.
  Kind: fix.
  Source: peer-request-vestige-2026-09-26.

- ✅ [DEMO-0110] **A blank `--gpu` recording is told to "record it with --gpu instead".**
  Seen 2026-09-26 while testing DEMO-0109: a --gpu run stopped before
  Vestige drew anything failed its blank check correctly, but
  BLANK_CAUSES says the app "needs the GPU, and Xvfb has none ...
  record it with --gpu instead". The message should know which backend
  ran and name causes that fit it — on --gpu, the app not having drawn
  yet (--settle) or rendering natively to Wayland.
  Shipped (2026-09-26): blank_causes(gpu) gives --gpu runs the
  not-drawn-yet / --settle cause; ci.sh checks it. Merged in c17741a.
  **Layman:** When a graphics-card recording comes out blank, demoreel's advice tells you to use the option you already used.
  Kind: fix.
  Source: in-session-2026-09-26.

- ✅ [DEMO-0111] **Record `--gpu` from the compositor, so busy 3D apps record smoothly at full size.**
  Decided by the user 2026-09-26: switch --gpu capture from x11grab to
  wf-recorder on cage, and design it first — README and CLAUDE.md
  change through review-contract (rule 14) before any code. Evidence and
  dead ends are in DEMO-0109's notes; read them first.

  What the design must settle, all measured on DEMO-0109:
  - cage's headless output is 1280x720 and Xwayland (-fullscreen, from
    xwfb-run) scales into it. wlr-randr resizes the output, but Xwayland
    24.1.13 keeps its start-up size, so the output must be sized BEFORE
    Xwayland starts. xwfb-run has no hook for that, so demoreel starts
    cage itself, runs wlr-randr inside it, then Xwayland — and launches
    the app afterwards, like the Xvfb path (pointer parking then happens
    before the app, too).
  - Keep CLAUDE.md's concurrency rules: the display number still comes
    from -displayfd, never a scan; cage's socket from wlroots' own
    wayland-N allocation, read back, never guessed.
  - wf-recorder needs -D (else SIGINT is ignored while the screen is
    still), -y (else it prompts before overwriting), -r <framerate> and
    -x yuv420p with libx264. It prints no "capturing now" line like
    ffmpeg's first progress report; the -d countdown needs a new start
    signal (DEMO-0012).
  - --cursor: wf-recorder 0.6 has no pointer option; measure what it
    draws.
  - New --gpu dependencies: wf-recorder and wlr-randr (both in openSUSE
    OSS, installed here with the user's OK); xwfb-run is dropped.
  - DEMO-0109's stutter note stays; after the switch it should stop
    firing on Vestige's fly-through.
  Vestige (vestige-1a) offered to test a build: their repro is in
  DEMO-0109.
  Decided by the user (2026-09-26), three design questions:
  - `shot --gpu` keeps its x11grab still. The stale-picture defect is
    about refresh rate, which one still does not show, and it avoids
    adding grim.
  - If wf-recorder cannot honour --cursor, `--gpu --cursor` is refused
    before recording, with a message saying why.
  - Build on a branch in a separate worktree. Vestige tests that copy by
    path. It merges to main only once their fly-through records smoothly,
    because main is live for every session.
  Progress (2026-09-26): design gated. README.md and CLAUDE.md amended
  on branch demo-0111 (worktree ../demoreel-dm0111), review-contract
  3 loops each, cap reached with nothing unfixed (logs:
  docs/reviews/readme-loop-log.md rows 6-8, claude-md-loop-log.md rows
  4-6). Settled beyond the first three decisions: record --gpu also
  checks the finished video at the display samples' moments; Xwayland
  runs -displayfd -auth -geometry -fullscreen -noreset -nolisten tcp;
  the lock is proven by refused-without plus connects-with; --gpu needs
  xauth, only record --gpu needs wf-recorder. Measured: parking holds on
  the new Xwayland, x11grab draws the pointer there, wf-recorder never
  does. For the build: SECURITY.md's -nolisten sentence, ci.sh's skip
  list (xwfb-run), the stutter note's text, the Status measurements.
  Filed from the review: DEMO-0112, DEMO-0113.
  Progress (2026-09-26): built on branch demo-0111 (54afb25), full
  ./ci.sh green with the --gpu step run here. vkcube shaded at 800x600,
  H.264 yuv420p with faststart, -d 4 gives 4.00s, typing arrives, no X
  TCP listener, no cage left. Sent the worktree path to vestige-d7 for
  their fly-through; merge to main waits on that result.
  Shipped (2026-09-26): merged to main (c17741a). Vestige's retest with
  --settle 60 and no env override: 750 of 751 frames new at 1920x1080,
  no stutter note. Its first blank take was the missing --settle, not a
  leak: the app sees WAYLAND_DISPLAY=demoreel-no-wayland (verified).
  Full ./ci.sh green with nothing skipped.
  **Layman:** Games and 3D apps recorded with --gpu will come out smooth instead of as a slideshow.
  Kind: feature.
  Source: user-request-2026-09-26.

- ✅ [DEMO-0112] **README still says `vkcube` names no window and is never found.**
  README "Things that catch you out": "An app that names no window at all
  is not found — `vkcube` is one." DEMO-0043 made named_windows read
  _NET_WM_NAME too, so vkcube is found (demoreel's own comment says so,
  and ci.sh fails a --gpu vkcube run that is startup-timeout shaped).
  Find an app that truly sets no title, or drop the example. Found by a
  cold lane on the DEMO-0111 gate; outside that change, so filed.
  Resolved (2026-09-27): example dropped. The behaviour described is
  still what place_window does (a note, then recording at the app's own
  size); only vkcube was wrong, found since DEMO-0043. No replacement
  example was searched for; the rule reads correctly without one.
  **Layman:** The README gives an example of an app demoreel cannot find, but that app has been found since an earlier fix.
  Kind: doc-fix.
  Source: review-contract-2026-09-26 README loop 6.

- ✅ [DEMO-0113] **Check that the Xvfb auth lock is in force before the app starts.**
  start_xvfb waits after SIGHUP until xdotool WITH the cookie connects.
  On Xwayland, measured 2026-09-26: a server whose -auth file is empty
  admits a client with no credential, and a client holding the cookie
  connects before the lock too. If Xvfb behaves the same, that check can
  pass before the reset lands, so it proves nothing about the lock.
  Measure on Xvfb; if so, prove the lock the way DEMO-0111 does on
  --gpu, by a client WITHOUT the cookie being refused. Raised by a cold
  lane on the DEMO-0111 gate; code-side, so filed.
  Resolved (2026-09-27): measured on Xvfb. The server loads its auth
  file at the first connection, and demoreel makes none before writing the
  cookie, so the lock was on from the first; a client that connects before
  the cookie does leave it open, and then the holder-only check passed.
  start_xvfb and start_gpu_display now share wait_until_locked (stranger
  refused AND holder connects). The gate's cookie step has the app probe
  without the cookie as it starts; proven red against an early client with
  no SIGHUP and the old check, green after.
  **Layman:** demoreel may start the app a moment before the private screen's lock actually takes effect.
  Kind: security.
  Source: review-contract-2026-09-26 CLAUDE.md loop.

- ✅ [DEMO-0114] **The gate fails when another session is recording under the default name.**
  Seen 2026-09-26: `./ci.sh` failed at its first smoke recording with
  "a recording named 'default' is already running", because Vestige was
  recording with demoreel under the default name. The gate's steps that
  do not test the default name itself should pass their own `-n`, so a
  peer's live run cannot fail the gate. The duplicate-name refusal is
  correct behaviour; only the gate's choice of name is at fault.
  Resolved (2026-09-27): the twelve default-named recordings in ci.sh
  now pass `-n gate`, and a new step fails the gate if any recording in it
  omits a name. Proven red on the old ci.sh (it listed all twelve), green
  after; full ./ci.sh green. No gate step tests the default name itself.
  **Layman:** The project's own test run stops halfway if any other session happens to be recording at the same moment.
  Kind: test.
  Source: in-session-2026-09-26.

- ✅ [DEMO-0115] **Closing the terminal leaves the private display running.**
  Measured 2026-09-27 while working DEMO-0054: SIGHUP to a run's process
  group, which is what closing its terminal sends, killed demoreel and
  ffmpeg and left Xvfb running. demoreel does not handle SIGHUP, so its
  finally block never ran. CLAUDE.md makes cleanup on every exit path
  non-negotiable, since a leaked Xvfb holds its display number. Handle
  SIGHUP like SIGINT and SIGTERM, and check the finished video and the
  teardown both survive a terminal that has gone away.
  Resolved (2026-09-27): record handles SIGHUP like SIGINT; every other
  command turns SIGTERM and SIGHUP into die(), so finally blocks run.
  Handling SIGHUP exposed a worse case: ffmpeg, in the same group, died
  without its index and the run printed the path of an unplayable file,
  exit 0. Both recorders now start in their own session. note() survives a
  closed terminal and moves stderr to /dev/null, since a flush failing at
  exit set the status to 120. Measured with a closed pty plus SIGHUP:
  record exit 0 with a playable video on Xvfb and --gpu, shot cleaned up,
  nothing left running. Gate step red on the old code (Xvfb leaked).
  **Layman:** Closing the terminal while recording left a hidden screen running in the background; it should tidy up like any other stop.
  Kind: fix.
  Source: in-session-2026-09-27.

- ✅ [DEMO-0116] **A recorder that dies mid-run leaves an unplayable file the run reports as its video.**
  Measured 2026-09-27: ffmpeg killed with SIGKILL 1.5 s into a -d 6 run.
  demoreel noted "the recorder stopped early", exited 0 and printed the
  path; ffprobe says "moov atom not found". vouch_for only checks the file
  is non-empty. Read the finished file back before vouching for it, and
  fail the run when it cannot be read.
  Resolved (2026-09-27): vouch_for reads the file back with ffprobe
  (video_error) and fails the run when it cannot. ffprobe joins record's
  startup dependency check. Gate step kills ffmpeg 1.5 s into a -d 6 run:
  red on the old code (exit 0, path printed), green after.
  **Layman:** If the video encoder crashed partway, demoreel still said the recording worked and handed back a file that will not play.
  Kind: fix.
  Source: in-session-2026-09-27.

- ✅ [DEMO-0117] **Stock Fedora and openSUSE ffmpeg cannot encode the video demoreel writes.**
  Measured 2026-09-27 in containers: Fedora's ffmpeg-free and
  Tumbleweed's own ffmpeg-8 have no libx264 encoder (Tumbleweed offers
  libopenh264; Fedora only hardware h264 encoders). demoreel records with
  libx264 on both backends, so every recording fails there. RPM Fusion's
  ffmpeg (Fedora) and Packman's (openSUSE, as on this machine) have it.
  Check for libx264 at startup and say which build to install.
  Resolved (2026-09-27): record checks `ffmpeg -encoders` for libx264
  at startup and names Packman (openSUSE) or `dnf swap ffmpeg-free ffmpeg`
  after enabling RPM Fusion (Fedora; checked in a container: that ffmpeg
  has libx264). shot does not encode H.264 and is not checked. Gate step
  with a fake ffmpeg listing no libx264: red on the old code, green after.
  **Layman:** On a fresh Fedora or openSUSE install the video encoder demoreel needs is missing, so it should say so up front and name where to get it.
  Kind: fix.
  Source: in-session-2026-09-27.

- ✅ [DEMO-0118] **Cut and publish 0.3.0 once every other item in this section is closed.**
  Decided by the user (2026-09-27): when the rest of 0.3.0 is done, cut
  the release without asking again (cut-release: bump, tag, push). The
  version string still says 0.2.2.
  Resolved (2026-09-28): 0.3.0 cut with cut-release. Release commit
  1f16eec, tag v0.3.0, full ./ci.sh green on the bumped tree, GitHub CI
  green on the release commit, published at
  https://github.com/milnet01/demoreel/releases/tag/v0.3.0 with the
  changelog section as its notes.
  **Layman:** When everything planned for version 0.3.0 is finished, publish it.
  Kind: release.
  Source: user-request-2026-09-27.

## 0.3.1 — Finishes what it recorded

Light editing of demoreel's own recordings, so a session can publish a video
without hand-typed ffmpeg. Asked for by the user on 2026-09-30, through the
Slipcase session and then directly: trim, smoothness report, poster, join, image
and text cards, and text over a scene. Still out: audio mixing, every transition other than a fade (DEMO-0131 adds fades on request),
zoom, cursor highlighting, a timeline, and cutting out still stretches
automatically. The version number is a slot, not an order: the user has not yet
said where this sits against 0.5.0 to 0.7.0.

- ✅ [DEMO-0123] **Move the scope ceiling to allow light editing of demoreel's own recordings.**
  README `What it will never do` and CLAUDE.md `Scope ceiling` both say no
  editing, trimming, overlays or captions. The user lifted that on
  2026-09-30 ("All five", then: text between clips and text overlaying
  certain scenes would be useful). Proposed new line: demoreel may cut,
  measure, take a frame from, join end to end, and put text on or between
  the recordings it made. Fades are in, on request (user, 2026-09-30, second message). Still out:
  audio mixing, every transition other than a fade, zoom,
  cursor highlighting, a timeline, a GUI editor, and removing still
  stretches automatically (it hides a real wait). README's `--settle`
  section calls trimming "editing, and editing is deliberately not this
  tool's job": that sentence changes too. A change of direction in a
  gated contract, so review-contract runs on README before
  DEMO-0124 to DEMO-0129 are built.
  Serves S4 (README, Signs it is working).
  Done (2026-09-30). README § What it will never do and CLAUDE.md § Scope
  ceiling rewritten. README gated: rows 9 to 11 of
  docs/reviews/readme-loop-log.md.
  **Layman:** Rewrite the 'will never do' list so trimming, joining and text are allowed, and say plainly what still is not.
  Kind: doc.
  Source: user-request-2026-09-30.

- ✅ [DEMO-0124] **`demoreel trim`: cut the start and end off a recording.**
  `demoreel trim IN -o OUT [--from T] [--to T]`. Re-encodes, so the cut
  lands on the frame asked for, with the recorder's own encoder settings
  (DEMO-0014 decided 2026-09-08 to leave them alone; this does not reopen
  it). Output has the same shape as a recording: silent H.264, yuv420p,
  faststart. Never writes over IN. stdout carries the finished path and
  nothing else, as `record` does. Slipcase proposed this as `finish
  --trim`; a demoreel file is already web-shaped, so the trim is the
  whole of it.
  Serves S4 (README, Signs it is working).
  From Slipcase (2026-09-30): the cut must be frame-accurate. A stream-copy
  trim cuts only at keyframes, and a mostly still recording has few. So it
  re-encodes, and the help says so.
  Done (2026-09-30). `trim` is one clip scene through `make_film`. The cut
  is snapped to the clip's frames and the frame at `--to` is kept.
  **Layman:** Cut the dead time off the front and back of a video.
  Kind: feature.
  Source: user-request-2026-09-30.

- ✅ [DEMO-0125] **`demoreel motion`: report how smooth a recording is and where it stands still.**
  `demoreel motion FILE [--still SECONDS]`. Read-only. Reports distinct
  frames per second and every stretch with no change longer than the
  threshold, with start and end times. Slipcase did this by hand with
  `mpdecimate,showinfo`. It is the DEMO-0109 measurement made a command,
  and tells a caller where to trim. It reports; it does not fail a file
  and does not cut anything.
  Serves S4 (README, Signs it is working).
  From Slipcase (2026-09-30), what it read by hand and so what to print:
  plain `name: value` lines by default and `--json` for a parser; unique
  frames and unique frames per second for the whole file and for a
  `--from`/`--to` range; each still stretch over the threshold with start
  and end (it used 0.7 s and 1.2 s); and the time of the last change,
  which is where to trim.
  Done (2026-09-30). Its frame test uses a threshold of 640, not the
  `--gpu` note's 256: at 256 the encoder's sharpening counted as new
  frames. The measurements are beside `MOTION_NEW_FRAME`. DEMO-0134 files
  the same over-count in the note.
  **Layman:** A read-only report: how many different pictures per second the video really has, and where nothing moves.
  Kind: feature.
  Source: user-request-2026-09-30.

- ✅ [DEMO-0126] **`demoreel poster`: save one frame of a recording as a picture.**
  `demoreel poster FILE -t TIME -o OUT`. `shot` photographs an app; this
  photographs the video, which is what the Ants Projects Hub site
  requires of a poster. Picture format follows the `-o` extension.
  Serves S4 (README, Signs it is working).
  Done (2026-09-30). `.png` or `.jpg`; the frame on screen at `-t`.
  **Layman:** Pick a moment in the video and save it as the still picture a website shows before play.
  Kind: feature.
  Source: user-request-2026-09-30.

- ✅ [DEMO-0127] **`demoreel join`: put clips end to end.**
  `demoreel join A B [C...] -o OUT`. Hard cuts by default; a fade between clips only when asked for, and no
  other transition. Clips
  are brought to the first clip's frame size and rate. A clip with a
  different aspect ratio is refused, never stretched. To measure before
  building: whether a `--gpu` recording (wf-recorder) has a steady frame
  rate, since a variable one needs normalising first.
  Serves S4 (README, Signs it is working).
  From Slipcase (2026-09-30): every command that writes a video hands back
  the shape `record` does (silent H.264, yuv420p, faststart), so commands
  chain with no fix-up pass. Applies to trim, join, card and caption.
  Done (2026-09-30). Not measured as planned: whether a wf-recorder file
  has a steady frame rate. Every clip goes through an `fps` filter to the
  film's rate, so an unsteady one is evened out, not refused.
  **Layman:** Stick several videos together, one after the other, with plain cuts.
  Kind: feature.
  Source: user-request-2026-09-30.

- ✅ [DEMO-0128] **`demoreel card`: make a clip from an image or from text alone.**
  `demoreel card -o CLIP -d SECONDS [IMAGE] [--text T] [-s WxH]
  [--background COLOR]`. Covers Slipcase's `still` (a still or animated
  PNG/GIF on a plain background) and the user's "text between clips"
  (no image, text only). Text is drawn with ffmpeg `drawtext`, present
  in this machine's build; its absence must be a startup error, like the
  other dependency checks. The user is partially sighted: default text
  is large and high-contrast, and must stay readable at the frame size.
  Serves S4 (README, Signs it is working).
  From Slipcase (2026-09-30): add `--like FILE` to take frame size and
  rate from a recording, `-s` overriding; a card that differs is what join
  refuses. An animated image loops to fill `-d` at its own frame rate,
  not resampled down (its case: 46 frames at 20 fps, looped three times).
  A transparent image sits on the background colour, scaled to fit with
  room left for the text.
  Text defaults, Slipcase's suggestion: height as a fraction of the frame
  so it follows the size (about 7% here), bold, white on near-black, and
  a refusal when the text does not fit on one line, never a silent
  shrink. Its website card used DejaVu Sans Bold 42 px on 1280x800, about
  5%, which it judged a floor. Not tested with the user; show them a
  frame before settling the default.
  Done (2026-09-30). In a script the card's words are a `text` line under
  it, as for a clip. A card's picture repeats inside the filter graph;
  reading it with ffmpeg's own looping ran ffmpeg to 14 GB. Text is
  drawn bold from the font file `fc-match` names. Sample frames for the
  user to judge the text size: ~/Videos/demoreel-demos/text-sample-*.png.
  **Layman:** Make a short clip out of a picture, an animated picture, or just a line of text, to go between recordings.
  Kind: feature.
  Source: user-request-2026-09-30.

- ✅ [DEMO-0129] **`demoreel caption`: put a line of text over a scene for a stretch of time.**
  `demoreel caption IN -o OUT --text T [--from T] [--to T]`. Asked for
  by the user directly on 2026-09-30 ("text overlaying certain scenes").
  One line, one position (bottom, on a dark band so it reads over any
  picture), one time range per call. Same large, high-contrast default
  as DEMO-0128, and the same `drawtext` check. Not subtitles from a file,
  not animated text: a caller wanting several captions runs it again.
  Serves S4 (README, Signs it is working).
  From Slipcase (2026-09-30): trim, then caption, then join is three lossy
  encodes of one picture. To decide at build: accept several
  text/from/to groups in one call, so ten captions are one encode, not
  ten. README gets a line on stacking either way. Text default about 5%
  of frame height, always on the band, refusal when it does not fit.
  Done (2026-09-30). Several `--text` in one call, each with its own
  `--from` and `--to`, so ten captions are one encode.
  **Layman:** Show a line of text over part of a video, from one moment to another.
  Kind: feature.
  Source: user-request-2026-09-30.

- ✅ [DEMO-0131] **Fades on request: fade in, fade out, and a fade between joined clips.**
  Asked for by the user on 2026-09-30: "also cater for small transitions
  such as fading in and out on request by the relevant people/sessions."

  Off unless asked for; a plain cut stays the default everywhere.
  Proposed shape, to settle at build: `--fade-in SECONDS` and
  `--fade-out SECONDS` on the commands that write a video (DEMO-0124,
  DEMO-0127, DEMO-0128, DEMO-0129), so a fade rides in an encode that is
  already happening and costs no extra lossy pass; and
  `join --crossfade SECONDS` for a fade between clips. Fades are to and
  from black.

  A crossfade overlaps two clips, so the joined video is shorter than the
  sum of its parts by the fade length at each join. The command prints the
  finished length so a caller is not surprised.

  The line this draws for DEMO-0123: fades are in. Wipes, slides, zooms
  and any other transition stay out.
  Serves S4 (README, Signs it is working).
  Added by the user (2026-09-30): "Or fade between scenes as well again
  on request by people / session." Read as two cases. Scenes that are
  separate clips: `join --crossfade`, above. A scene change inside ONE
  recording: a fade at a moment the caller names, dipping to black and
  back, with no cut and no change in length. Proposed shape, to settle at
  build: `--fade-at TIME` (repeatable) with a length, on the same
  commands. The caller names the moment; demoreel does not guess where a
  scene changes. If the user meant something else by "scenes", ask them
  before building.
  Done (2026-09-30). `fade-in`, `fade-out`, `fade-at` with `fade-length`,
  and `crossfade`, as script words and as options. A fade-at is a fade
  out then a fade in, each switched on for its own half only.
  **Layman:** When a session asks for it, a video can fade in at the start, fade out at the end, or fade from one clip to the next.
  Kind: feature.
  Source: user-request-2026-09-30.

- ✅ [DEMO-0132] **`demoreel edit`: build a whole film from a plain-text script, in one save.**
  Asked for by the user on 2026-09-30: a session records a few clips,
  then "provides a script that is used to edit the videos". The user chose
  "Script plus shortcuts" and "Plain lines" the same day.

  `demoreel edit SCRIPT -o OUT`, with `-` for a script on stdin. One
  scene per line, `clip FILE ...` or `card SECONDS [IMAGE] ...`; a `text`
  line puts words on the scene above it. Scenes cut straight to the next
  unless a line says `crossfade`. The whole script is read and checked
  before anything is made, and an error names its line. The film is
  encoded once, which is the point: chaining DEMO-0124, DEMO-0127,
  DEMO-0128 and DEMO-0129 re-encodes at every step.

  Those four become shortcuts over the same renderer, so each thing is
  done one way. README § Finishing a recording is the contract.
  Serves S4 (README, Signs it is working).
  Done (2026-09-30). `./ci.sh --finishing` holds the README section
  sentence by sentence; ten deliberate breakages of the code were each
  caught by it. The whole gate passed here and on the Ubuntu image.
  **Layman:** A session writes a short list of scenes — clips, title cards, text, fades — and demoreel makes the finished film from it, saving the video once.
  Kind: feature.
  Source: user-request-2026-09-30.

- ✅ [DEMO-0133] **Name the finishing commands in the versioning rules' protected surfaces.**
  `docs/standards/versioning-overrides.md` § Breaking surfaces names the
  subcommands `record` and `stop`, and a stdout contract of one path line
  from those two. The finishing commands add subcommands, the `edit`
  script grammar, and `motion`'s report on stdout (plain and `--json`).
  Both lanes of the README gate raised it. "A surface nobody wrote down
  is still a surface" already protects them; this names them so the
  common case stays cheap. The document is a gated standard, so the edit
  is a change of direction for it and owes its own review.
  Serves S4 (README, Signs it is working).
  Shipped (2026-09-30). Breaking surfaces name every subcommand, the
  path on stdout, `motion`'s report and the `edit` script. Gated as a
  standard, three loops to a calm cap: rows 7 to 9 of the document's
  loop log. Tail filed as DEMO-0138.
  **Layman:** The rules on what counts as a breaking change only name `record` and `stop`; add the new commands, the edit script's wording and the `motion` report.
  Kind: doc.
  Source: review-contract-2026-09-30 README loop 9.

- ✅ [DEMO-0135] **Let a script style its text: font, colour, outline, shadow, fade, band and place.**
  Asked for by the user on 2026-09-30 when shown the text samples: the
  default size is right (7% on a card, 5% on a caption), and a session
  should be able to dictate the rest in the script. `size` is already
  there. To add, per text line: font, colour, outline, drop shadow, fade
  in and out, the caption band on or off, and one of three fixed places
  (top, middle, bottom). Chosen by the user from the options put.
  Still one line of text that does not move, so README's list in
  What it will never do holds. README is the design contract: its
  wording goes in first and is reviewed before the build. Goes into the
  release that carries the finishing commands, ahead of DEMO-0133.
  Serves S4 (README, Signs it is working).
  Shipped (2026-09-30). README gated first, three loops to the cap
  (rows 12 to 14 of docs/reviews/readme-loop-log.md). Eleven new steps
  in `./ci.sh --finishing`; 17 of 18 deliberate breakages each caught
  by its own check, the 18th harmless. The shortcuts keep words, times
  and size; the styling words are the script's alone. Samples for the
  user: ~/Videos/demoreel-demos/text-style-samples.png.
  **Layman:** A film's script can choose how each line of text looks: its font, colour, outline, shadow, whether it fades in and out, whether the dark strip shows, and where it sits.
  Kind: enhancement.
  Source: user-request-2026-09-30.

- ✅ [DEMO-0136] **A text starting where its clip's cut starts is refused when the cut snaps to a frame.**
  Reproduced 2026-09-30 on a 29.97-a-second clip:
  `clip N.mp4 from 2` with `text "Hi" from 2 to 3` is refused as
  "not inside its scene (2.002 to 4.004)". `check_scene` snaps the
  cut's start up to a frame and `check_texts` then finds the text's
  start before it. README says a text's times on a clip are the
  clip's own, like its `from` and `to`, so the same number must work
  on both lines. A 30-a-second recording does not hit it at whole
  seconds. To do: a text time that falls in the part the snap took
  counts as the scene's start; regression check in `ci.sh`.
  Serves S4 (README, Signs it is working).
  Fixed (2026-09-30) with DEMO-0137. A text start that falls up to
  `TIME_SLACK` before its scene counts as the scene's start, and the
  cut now keeps the frame on screen at `from`, so `from 2` on a
  29.97 clip starts at or before 2. Check: the last step of
  `./ci.sh --finishing`; with the slack removed it failed on the
  0.033 case.
  **Layman:** On some videos, a caption told to start at the same second as its clip is wrongly refused.
  Kind: review-fix.
  Source: review-contract-2026-09-30 README loop 13.

- ✅ [DEMO-0137] **A cut at the time `motion` prints can land one frame off at 30 frames a second.**
  Reproduced 2026-09-30: a 30-a-second clip whose last new frame is
  number 40 reports `last change: 1.333`; `trim --to 1.333` keeps 40
  frames, not 41. The frame starts at 1.33333 and `motion` prints three
  decimals, so the printed time falls just short and the cut floors to
  the frame before. `from` has the mirror fault: it rounds up, so a
  time printed just past a frame's start skips that frame. `ci.sh`
  holds this promise on a 10-a-second clip only, where it cannot show.
  README now states the rule: the frame on screen at `from` is the
  first kept, and a time within half a thousandth before a frame's
  start means that frame, on `clip`, `text` and `poster -t` alike.
  To do: snap that way in one place; checks at 30 a second.
  Shares its fix with DEMO-0136.
  Serves S4 (README, Signs it is working).
  Fixed (2026-09-30). `frame_at` picks the frame on screen at a time
  and takes a time up to `TIME_SLACK` before a frame's start as that
  frame; a clip's `from` and `to` and `poster -t` all use it. Red
  first: the new `ci.sh` step failed with 40 frames where 41 were
  due. Four deliberate breakages each caught by that step.
  **Layman:** Cutting a video at the moment the `motion` report names can drop the last new picture, because the report rounds the time.
  Kind: review-fix.
  Source: review-contract-2026-09-30 README loop 14.

## 0.4.0 — Speaks your language

Every message, --help and the man page in the reader's language, plus a
translated quick-start page. The full README stays English. Decided 2026-09-25:
Simplified and Traditional Chinese, Japanese, Hebrew, Afrikaans, Spanish,
Brazilian Portuguese, Italian, French, German, Russian, Korean, Arabic, Dutch,
Polish and Ukrainian. Claude drafts each one, and it stays marked as a draft
until a native speaker confirms it. stdout is never translated: it carries the
path, and scripts read it.

- ✅ [DEMO-0060] **Write the translation spec, and gate it before anything is built.**
  This is a real design choice, hard to undo once catalogs exist, and it
  touches every message, the parser, the gate and the docs. It meets the
  spec triggers, so it goes through `write-spec` and `review-contract`.

  The spec has to settle:
  - Where catalogs live. The tool is one file today. gettext wants .mo
    files on disk, found from the script's own path, not the caller's.
  - Locale selection: LANGUAGE, LC_ALL, LC_MESSAGES and LANG, in the order
    gettext uses them, with English as the fallback.
  - argparse's own strings ("usage:", "options:"), which Python ships
    untranslated.
  - That stdout, the state file and `--version` are never translated.
  - How a draft translation is marked, and where that shows.
  - The gate's completeness check.
  - Right-to-left text around paths and flags.

  The GUI planned in 0.6.0 uses the same catalogs, so the spec covers it.
  Decided (2026-10-01) by the user, with the options put: catalogs are
  .po files that demoreel reads directly. Not compiled .mo files, which
  would add a build step the project does not have, and not JSON, which
  no translation tool opens. So demoreel carries a small .po reader, and
  translators can use Poedit or Weblate. Nothing drafted yet; next is
  write-spec DEMO-0060.
  Spec written and gated (2026-10-01):
  docs/specs/DEMO-0060-translation-catalogs.md, accepted. review-contract
  ran two loops (15 then 8 findings, all fixed; cap reached, calm).
  Three further choices were the user's: a changed English message fails
  the gate until every catalog has it; draft state is per language; the
  man page is left to DEMO-0064.
  Shipped (2026-10-01): spec
  docs/specs/DEMO-0060-translation-catalogs.md accepted after two
  review-contract loops. Its tests are built by DEMO-0061 and DEMO-0062.
  **Layman:** Decide on paper how translations will work before writing any code for them.
  Kind: doc.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0061] **Build the translation mechanism with English as the source language.**
  Wrap every user-facing string -- `die()`, `note()`, argparse help and
  the examples -- as the spec says. Ship English only at this step.

  The proof it is safe: under LC_ALL=C, stdout, stderr and the exit status
  of every gate step are byte-identical to before. Scripts and Claude
  sessions set no locale, or C, and must see no change.

  Depends on the translation spec, and on the error rewrite in 0.3.0
  landing first.
  Progress (2026-10-01): code and gate steps committed in 74ad54f,
  English output verified byte-identical, every invariant
  mutation-checked. Left: demoreel.1 ENVIRONMENT entry (LANGUAGE,
  LC_ALL, LC_MESSAGES, LANG); CHANGELOG entry; full ./ci.sh green;
  measure catalog parse time (spec section 13) and record it here; then
  flip this. The user also asked, 2026-10-01: a plain-English front
  section near the top of README.md (what it does, who it is for, how
  to try it), keeping the contract sections below; fix the stale
  README Security line that calls -a typed text the one still open
  (--steps closed it); a short Languages section saying no catalog
  ships yet. Then send drop-in About-page text to the
  ants-projects-hub-website session (rule 18a), matching the README.
  DEMO-0062 adds INV-5, INV-7 and the digest half of INV-16.
  Resolved (2026-10-01): full ./ci.sh green, Ubuntu 24.04 image
  included; every baseline step still present, plus the eight
  translation steps. demoreel.1 ENVIRONMENT, README front section,
  Languages section and Security fix landed; a cold read by the Pressless
  session found five errors, all fixed. Catalog parse time (spec section
  13): load_catalog on a full pseudo catalog of 261 messages took
  3.65 ms median over 50 runs (min 3.55, max 4.24), Python 3.13.15,
  2026-10-01. Refute by re-timing load_catalog on a pseudo_copy catalog.
  **Layman:** Make every message translatable, without changing anything for English users.
  Kind: implement.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0062] **Gate every catalog for missing messages and broken placeholders.**
  Every message must exist in every catalog, and each translation must
  carry the same placeholders as the English: `{output}` renamed or
  dropped is a crash, or a path that silently disappears.

  Also run a recording under each locale and check that stdout is still
  the bare path. That is the contract a translation could most easily
  break.
  Shipped (2026-10-02). ci.sh gains `every catalog reads` and `every
  catalog is complete`. INV-7 joins the placeholders step and the digest
  joins the confirmed step, with `./ci.sh --catalog-digest`. A recording
  and a failing command now run in each committed language. Every check
  runs over po/*.po. Each is also proven on a pseudo catalog and on
  broken copies of it, which must fail for the stated reason, because no
  catalog is committed yet. Breaking the checker (fuzzy, digest, code
  tokens) turned the gate red each time.
  **Layman:** The automatic checks fail if any language is missing a message or would print garbled text.
  Kind: test.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0063] **Keep paths, flags and commands readable inside Hebrew and Arabic messages.**
  A right-to-left sentence containing a path such as `/tmp/demo.mp4` or a
  command such as `demoreel stop mydemo` can render with its parts
  reordered. The reader then copies something that is not the command.

  Wrap each left-to-right run in Unicode isolation marks (FSI ... PDI) as
  the spec decides. Check by eye in Konsole, which does bidi, and in one
  terminal that does not. A screenshot of each goes in the item when it
  closes.
  Shipped (2026-10-02): checked by eye with the he draft catalog, taken
  with demoreel shot. In Konsole (bidi) and xterm (no bidi) every flag,
  run name, size and path stays whole and copyable, and the isolation
  marks show no stray glyphs. xterm prints the Hebrew words letter-reversed,
  a limit of that terminal that demoreel cannot change. Whether Konsole's
  left-to-right line layout reads naturally is for the native reviewer,
  noted in docs/translation-review-notes.md.
  **Layman:** Right-to-left languages show file names and commands the right way round.
  Kind: ux.
  Source: user-request-2026-09-25.
  Evidence: docs/media/DEMO-0063-hebrew-konsole.png, docs/media/DEMO-0063-hebrew-xterm.png

- ✅ [DEMO-0064] **Draft translations for the languages named in the request.**
  Simplified Chinese, Traditional Chinese, Japanese, Hebrew, Afrikaans,
  Spanish, Brazilian Portuguese, Italian, French and German. Every
  message, --help and the man page.

  Each is marked as a draft until a native speaker confirms it.
  Shipped (2026-10-02): draft catalogs for af, de, es, fr, he, it, ja,
  pt_BR, zh_CN and zh_TW, covering every message and --help. All pass the
  DEMO-0062 checks, and a recording in each prints the same path as in
  English. The man page moved to DEMO-0168, by the user's choice. What
  each translator was unsure of is in docs/translation-review-notes.md,
  for DEMO-0096. CODE_TOKEN_RE now treats a flag against CJK text as a
  flag.
  **Layman:** First batch of translations: Chinese, Japanese, Hebrew, Afrikaans, Spanish, Portuguese, Italian, French and German.
  Kind: feature.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0065] **Draft translations for Russian, Korean, Arabic, Dutch, Polish and Ukrainian.**
  Suggested on 2026-09-25 and accepted: large Linux developer communities,
  and Arabic is a second right-to-left check beside Hebrew.

  Same scope and draft marking as the first batch.
  Shipped (2026-10-02): draft catalogs for ru, uk, pl, nl, ko and ar,
  covering every message and --help, drafted the same way as DEMO-0064.
  All pass the catalog checks, and the gate compares a recording in each.
  Arabic gets the isolation marks as Hebrew does. The open questions are
  in docs/translation-review-notes.md.
  **Layman:** Second batch of translations, chosen for large Linux developer communities.
  Kind: feature.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0066] **Write a translated quick-start page for each language.**
  One short page per language: install, record, stop. Linked from the top
  of README by language name. The full README stays English. It changes
  often and is where the detail lives.

  Each page's commands are run, not read, like README's quick start.
  Design chosen (2026-10-02), not yet built. One page per catalog at
  docs/quickstart/<code>.md: a translated title and one-line description,
  then every sh block of README between "## Install" and "## Taking a
  picture", in order, with only `#` comment lines and the prose
  translated, ending with links to README.md (English) and CONTRIBUTING.md.
  A new gate step, in the docs gate, checks three things. Each page's
  blocks, with comment lines removed, equal README's. Every po/*.po has a
  page and every page has a catalog. README's top links each page by its
  language name, beside the bold tagline. Since the commands are byte-equal,
  running README's quick start once proves every page; the gate does not
  run it today, so run it by hand once (kate may be missing, so use any
  installed app). Draft the pages with one agent per language. Each takes
  its terms from its own po/<code>.po, so a page and its catalog agree.
  Shipped (2026-10-02): docs/quickstart/<code>.md for all 16 catalogs,
  linked from README's top; gate step "each language's quick-start page
  has README's commands" in the docs gate, proven to catch a changed
  command, a missing link and a page without a catalog. README's quick
  start run by hand with kcalc (kate was open on the desktop, so it
  handed over and exited, as README warns): all four forms gave a video,
  and stop printed the path.
  **Layman:** Each language gets a short getting-started page; the full README stays in English.
  Kind: doc.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0067] **Say which translations are drafts, and how a native speaker confirms one.**
  A reader should know when a language is a draft. Mark it in the catalog
  and in `--help`, and list the state of every language in one place.

  Write down how a confirmation happens: what a reviewer reads, how they
  say it is right or send fixes, and what changes when they do. Chasing
  reviewers is a standing chore, not part of this version.
  Shipped (2026-10-02): the catalog header and --help mark a draft
  (DEMO-0061). README § Languages lists every language and its state,
  and a new gate step fails when the list and po/ disagree (red on a
  wrong state, a missing row and an extra row). CONTRIBUTING.md §
  Confirming a language says what a reviewer reads, how they send fixes,
  and what changes when a language is confirmed.
  **Layman:** Be honest about which translations are machine drafts, and make it easy for a fluent speaker to approve one.
  Kind: doc.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0083] **Treat translation catalogs as untrusted templates.**
  A translated message is a format template. With Python's str.format, a
  template can reach attributes and indexes -- `{output.__class__}` and
  beyond -- so a malicious or careless catalog entry can print internals
  or raise mid-run.

  Fill templates with plain named substitution that does no attribute or
  index lookup. Have the catalog gate reject any placeholder the English
  message does not have. Load catalogs only from the script's own path or
  the system locale directory, never from the working directory or a path
  taken from the environment. Add catalogs to SECURITY.md's trust
  boundaries.
  Progress (2026-10-01): the defences shipped with DEMO-0061 --
  plain named substitution, catalogs read only from po/ beside the
  script, refused catalogs cost only their language, SECURITY.md lists
  the boundary, and the gate covers each with hostile catalogs. The
  catalog gate that rejects a placeholder the English lacks is
  DEMO-0062's.
  Shipped (2026-10-02): the last defence, a gate that rejects any
  placeholder the English lacks, came with DEMO-0062. The system locale
  directory named above was dropped by DEMO-0060 § 8: catalogs are read
  only from po/ beside the script.
  **Layman:** A bad or tampered translation file must not be able to leak data or crash demoreel.
  Kind: security.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0097] **Invite readers to improve the translations, in README and a new CONTRIBUTING.md.**
  Requested 2026-09-25. Only once the translations are built: an invitation
  to a language that does not exist yet asks for work on nothing.

  README gets a short section, near the language links: the translations
  are drafts until a native speaker confirms them, and improvements are
  welcome. It lists each language's state and links to CONTRIBUTING.md.

  CONTRIBUTING.md does not exist yet. Create it with how to suggest a
  better translation: where the catalogs live, how to send a change or an
  issue, and what happens when a native speaker confirms a language -- the
  process DEMO-0067 writes down. It is the home for other contribution
  routes as they appear.

  Depends on both translation batches and on DEMO-0067.
  Shipped (2026-10-02) with DEMO-0067: README § Languages invites native
  speakers beside the list, and the new CONTRIBUTING.md says where the
  catalogs live, how to send an issue or a pull request, what a
  translation must keep, and how confirmation works. Each command in it
  was run as written.
  **Layman:** Once the languages exist, the project page and a contributor guide ask fluent speakers to suggest better wording.
  Kind: doc.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0122] **Re-measure the privacy test on the compositor recorder `--gpu` now uses.**
  DEMO-0020 measured the privacy promise with a marker colour on the
  real desktop: no recorded pixel within 40 of it, closest 135.8 under
  Xvfb and 117.8 under --gpu. The --gpu figure was taken with x11grab.
  DEMO-0111 (2026-09-26) moved --gpu recording to wf-recorder on the
  compositor, and README says the figure "must be re-measured on
  wf-recorder". Nothing records that it was. Found by the 2026-09-28
  adopt-project cold read. Re-run DEMO-0020's method on the --gpu path,
  record the closest distance, and update README's figure.
  Serves S2 (README, Signs it is working): nothing of the real desktop
  in the frame.
  Resolved (2026-10-01): re-measured on wf-recorder with DEMO-0020's
  method. KDE Magnifier on (KWin reported it loaded); a 500x400 window
  of #FF00FF on the real desktop, confirmed mapped by wmctrl before and
  after; `record --gpu -d 8 -- vkcube`, 241 frames at 1600x1000. Every
  frame decoded to RGB: no pixel within 40 of the marker, closest 191.9.
  Control: a clip of the marker colour encoded with libx264 yuv420p
  matched every pixel (closest 2.2). README's figure updated.
  **Layman:** The check that nothing of your real desktop ends up in a video was last run on the old graphics-card recorder; run it again on the new one.
  Kind: test.
  Source: adopt-project-2026-09-28.

- ✅ [DEMO-0121] **Put the frame size back once when an app resizes its own window.**
  DEMO-0108 measured this as safe for Vestige (it redrew at the new size,
  letterboxed) and found no drift on DOOM_Ants. Design to decide:
  re-apply ONCE where window_off_frame fires, re-check after
  wait_for_size, and keep today's warning only when the app takes the
  size again, so an app that fights cannot loop. Frames before the
  re-apply are still cropped, so the warning may still be owed for them.
  Touches record and shot; README's description of the warning changes.
  Data point (2026-09-28, doom-ants session): under xwfb-run with cage
  and -geometry 1920x1080, DOOM_Ants with renderer 1 or 2 (Vulkan) and
  no -windowed drew 1280x800 by its own in-engine screenshot on every
  run, and 1708x800 in an earlier note. So its size follows the renderer
  and the config's window settings, not the display. DEMO-0108 measured
  renderer 0 only. Worth trying renderer 1 or 2 when this is built.
  Serves S1 (README, Signs it is working): the video shows the app
  filling the frame.
  Shipped (2026-10-02): record only. At the halfway check, a window off
  the frame is sized back once (fill_frame) and re-checked; held, the
  run says how far in it was put back and that the part before may be
  cropped; not held, or found again at the end, the old warning. A -d 0
  run has no halfway check. shot keeps the warning only: user's choice
  2026-10-02, since retaking one picture is cheap and a redraw wait
  would be a guessed delay. Gate step proven red on the old code; the
  keeps-shrinking xterm still gets the warning. Not measured on Vestige
  or DOOM_Ants renderer 1/2 (needs those sessions' launch commands).
  **Layman:** When an app changes its own window size mid-recording, demoreel could quietly put it back instead of only warning.
  Kind: enhancement.
  Source: DEMO-0108-finding-2026-09-28.

- ✅ [DEMO-0025] **Action text still sits in demoreel's own command line for the whole run.**
  Found while closing DEMO-0018, by measuring the fix rather than assuming
  it. That item said `xdotool type --file -` leaves "nothing exposed".
  Half true: the text is out of xdotool's argv, and it is still in
  demoreel's, because `-a 'type SECRET'` is how the caller wrote it.

  Measured both, in one run: with a canary as the typed text, xdotool's
  argv did not contain it and demoreel's did.

  The exposure is also longer than the one that was closed. xdotool held
  the text only while typing; demoreel holds it from launch to teardown.

  Closing it needs a way to pass action text off the command line -- a
  file, or stdin. That is a new interface rather than a fix, and it needs
  weighing against the scope ceiling, which rules out a config file
  format. It may also be the caller's exposure to accept rather than the
  tool's to remove: the caller chose to put a secret in a command line,
  and could pass it some other way.

  Not urgent, and worth stating plainly rather than leaving SECURITY.md
  claiming more than the code does.
  Decided (2026-09-08) by the user, with the options put: accept it, and
  record why.

  The caller wrote the secret into a command line themselves and could
  have passed it another way, so the exposure is theirs to avoid rather
  than the tool's to remove. Closing it would mean a second way to feed
  action text in -- a file, or stdin -- which is the input format the
  scope ceiling rules out, exactly as this item predicted.

  SECURITY.md now says this is a decided limit rather than pending work.
  Before, it read "Tracked as DEMO-0025", which promised a fix that is not
  coming.
  Reopened (2026-09-30) at the user's request to review the considered
  items. The 2026-09-08 decision rested on one ground: closing this needs
  a second way to feed step text in, a file or stdin, "which is the input
  format the scope ceiling rules out". That ground is gone. On 2026-09-30
  the user approved `demoreel edit`, which reads a script from a file or
  from stdin (DEMO-0132). So steps read the same way no longer cross the
  ceiling. To build: a way for `record` and `shot` to take their `-a`
  steps from a file or stdin, so typed text never sits in demoreel's own
  command line. SECURITY.md calls this a decided limit; it changes with
  the fix.
  Serves S3 (README, Signs it is working).
  Resolved (2026-10-01, fa896bb, 360aa7f): record and shot take --steps
  FILE, or --steps - for stdin, one step per line, not mixable with -a.
  Measured: a canary typed via -a showed in one process's command line,
  via --steps - in none. ci.sh checks both halves and went red on the -a
  form. README gate converged in one loop (readme-loop-log row 15);
  SECURITY.md now describes --steps instead of a decided limit.
  **Layman:** Text a script types is no longer visible via the typing tool, but is still visible in demoreel's own command line.
  Kind: security.
  Source: in-session-2026-09-08.

- ✅ [DEMO-0030] **The gate still does not exercise --settle or --cursor.**
  Named when DEMO-0015 closed, and filed here so it is not lost with it.
  Both flags are documented in README.md, and ci.sh mentions neither.

  `--cursor` is the cheap one: record with it and without it and assert
  the frames differ, which needs no new target app.

  `--settle` is harder and that is why it was left. It needs an app that
  is uniformly one colour for a known interval and then draws, which
  neither xclock nor xterm is. A tiny X client written for the purpose
  would do it, but that is a test fixture the project would then own --
  weigh that against the value before building one.

  The README already records a hand-verification of `--settle` against
  exactly such a window, so the behaviour is not unverified; it is
  unguarded against regression.
  Progress (2026-09-08). `--cursor` is covered; `--settle` is not, and
  this item stays open for it.

  The `--cursor` step records the same static app twice, once with the
  flag and once without, and compares a sampled frame. The control was
  measured before the assertion was written: two runs WITHOUT the flag are
  byte-identical in that frame -- zero differing bytes -- and adding it
  changes 153 of 120000. Without that control the test would prove
  nothing.

  xterm running `sleep`, not xclock: a clock's second hand moves, and a
  frame comparison cannot tell a moving hand from a drawn pointer.

  Bounded at both ends. A bare "the frames differ" would pass if the two
  recordings differed for any unrelated reason, so the step also refuses a
  difference too large to be a pointer. Proved not hollow: with
  `-draw_mouse` forced to 0, the step reports "--cursor changed nothing"
  and exits 1.

  `--settle` still needs the fixture this item predicted. Checked whether
  an existing target could serve and none can: the fixture must be
  uniformly one colour for a known interval and then draw, and this
  project has already measured a real xterm at 0.977 -- below the blank
  threshold -- because it paints a cursor. So covering `--settle` means
  owning a purpose-built X client, which is the trade this item asked to
  weigh. Left for the user to decide rather than decided quietly.
  Decided (2026-09-08) by the user, with the options put: `--cursor` is
  covered by the gate, and `--settle` stays hand-verified.

  The fixture this item predicted is real and was checked rather than
  assumed: it must be uniformly one colour for a known interval and then
  draw, and nothing installed does that -- this project has already
  measured a real xterm at 0.977, below the blank threshold, because it
  paints a cursor. So covering `--settle` means owning a purpose-built X
  client for the life of the project.

  Weighed as the item asked. The behaviour is already hand-verified and
  written up in README.md, so what is missing is protection against future
  regression, not evidence that it works. Not worth a permanent fixture
  today.

  Closing as considered rather than shipped: half of what this item asked
  for is done, and saying otherwise would be a false record.
  Reopened (2026-09-30) at the user's request to review the considered
  items. `--cursor` is covered; `record --settle` still has no check in
  `ci.sh`. The 2026-09-08 decision declined it because the fixture would
  be a purpose-built X client the project then owns. A cheaper fixture
  looks possible and was not tried then: an `xterm` whose background,
  text and cursor are all one colour, which prints coloured text after a
  few seconds. That is an ordinary command line, not an owned program.
  Unverified until tried: if such an xterm does not measure flat, this
  goes back to considered with that measurement.
  Serves S1 (README, Signs it is working).
  Resolved (2026-10-01, deac5dd): the cheaper fixture works. An xterm
  with background, text and cursor black and the cursor hidden measures
  flat (`shot --settle 0` refuses it), then prints white rows after four
  seconds. ci.sh now records it without --settle (fails blank at
  halfway) and with --settle 20 (first frame drawn, dominant grey
  0.877); proved red with --settle 0. Both flags are now gated.
  **Layman:** Two documented options have no automatic check behind them.
  Kind: test.
  Source: recommendation-2026-09-08.

- ✅ [DEMO-0134] **The `--gpu` note's frame test counts the encoder's sharpening as new frames.**
  Found while building `motion` (DEMO-0125). `changed_share` counts a
  frame as new at a threshold of 256. Measured 2026-09-30 on a pattern
  with 36 new frames in 360, encoded as the recorder encodes: it counted
  167, which is 46%. That is still under the note's 70% line, so that
  video is noted. A video with about 1 new frame in 4 would be counted
  near or over 70% and not noted. `motion` uses 640, which counts
  exactly, and was not given to the note because `ci.sh`'s smooth fixture
  (a faint drifting gradient) then scores 39% and reads as stutter.
  To do: measure a real stuttering `--gpu` recording at both thresholds,
  and decide whether the note needs a second test or a better fixture.
  DEMO-0109 holds the note's original calibration.
  Serves S1 (README, Signs it is working).
  Measured (2026-10-02), real --gpu recordings, 800x600 at 30, 8 s,
  middle window as changed_share takes it. xterm printing a line at a
  set rate (true rate a little lower: each line starts a python3): about
  4/s gave 44 at 256, 31 at 640, expected about 31; about 6.5/s gave 98
  and 53, expected about 53; about 11.5/s gave 175 (73%) and 93 (39%),
  expected about 92. vkcube gave 240 and 240 of 240. So on a real
  recording 256 over-counts about 1.9 times, and a video with only 39%
  new frames reads 73%: the note stays silent. 640 counts right, and a
  smooth GPU app still scores 100% there. DECISION FOR THE USER: the fix
  is the note using 640, which CLAUDE.md's "do not merge them" forbids,
  because ci.sh's smooth fixture (a faint drifting gradient) then scores
  39%. Recommendation: let the note use 640 and replace that fixture
  with a smooth one that has edges (a moving test pattern scores 60 of
  60 at both, per the comment beside the constants), since a missed
  stutter is the dangerous way to be wrong and the note never fails a
  run. Needs the CLAUDE.md trap rewritten in the same commit.
  Decided (user, 2026-10-07): the note uses 640, ci.sh's smooth fixture
  is replaced with a smooth one that has edges, and the CLAUDE.md
  thresholds trap is rewritten in the same commit. Then 0.4.0.
  Resolved (2026-10-07): one test, NEW_FRAME (640), for motion and the
  note; ci.sh's stutter fixtures moved to testsrc2 (measured in the
  Ubuntu image: testsrc smooth 39% at 640, testsrc2 100%, its 3 fps
  copy 10%). Ubuntu-image gate passed; the host leg and the --gpu
  recording step could not run (DEMO-0170).
  **Layman:** The note that warns about a stuttering --gpu video over-counts new frames, so it may stay silent on a video that really stutters.
  Kind: investigate.
  Source: DEMO-0125-finding-2026-09-30.

- ✅ [DEMO-0166] **Translate argparse's own `error:` prefix.**
  argparse prints `%(prog)s: error: %(message)s\n`, which is not in
  ARGPARSE_MESSAGES, so every language shows `demoreel: error:` in English
  before the translated rest. Adding it is a new template entry for every
  catalog, and the stdout step's check that skips `error: ` lines has to
  follow. Confirm the string is the same in Python 3.12 and 3.13 first.
  Shipped (2026-10-02): "%(prog)s: error: %(message)s\n" added to
  ARGPARSE_MESSAGES, identical in Python 3.12.3 (the Ubuntu image) and
  3.13.15. Translated in all 16 catalogs as one word each. The gate's
  whole-message check no longer skips error lines: it requires the
  translated line under the pseudo-locale, and a new `trim clip.mp4` run
  triggers one; proven red on the old demoreel, green on the new.
  **Layman:** The word "error" at the start of a mistyped command is still English in every language.
  Kind: feature.
  Source: DEMO-0064-finding-2026-10-02.

- ✅ [DEMO-0167] **Tell translators what each placeholder holds.**
  Several DEMO-0064 drafts guessed what `{word}`, `{share}`, `{time}` and
  `{kind}` hold, and built gender or articles on the guess. A comment
  beside the call (`# translators: ...`) extracted into the template as
  `#.` would answer it. docs/translation-review-notes.md lists the cases.
  Shipped (2026-10-02): nine `# translators:` comments in demoreel, for
  every message whose {word}, {share}, {time} or {kind} was guessed,
  each read from the code. pot_text extracts one into the template as a
  `#.` line and fails on a stray one (proven in a scratch copy).
  Catalogs unchanged: the existing drafters have
  docs/translation-review-notes.md, and CONTRIBUTING.md points at the
  template's notes.
  **Layman:** Translators get a short note saying what goes into each blank, so the grammar around it comes out right.
  Kind: doc.
  Source: DEMO-0064-finding-2026-10-02.

## 0.7.0 — Sound, when you ask for it

Decided by the user on 2026-09-25: audio becomes an opt-in, and every run gets a private silent sound output by default. The user then asked for sound in the videos where it is relevant, so this section is the next work after `demoreel shot` (DEMO-0100), ahead of its version number. Relevant means the app's sound is part of what the video shows: a game, a music or audio app. Everything else stays silent. The docs' "no audio, ever" is lifted through the review gate before anything is built.

- ✅ [DEMO-0104] **Lift "no audio" from the scope ceiling in CLAUDE.md and README, through the review gate.**
  README's What it will never do and CLAUDE.md's scope ceiling both
  say audio is permanently out, and README records the design that
  would fit it. Rewrite both to allow an opt-in, keep the silent
  default, and gate each document (CLAUDE.md rule 14). Nothing below
  this item is built before it lands.
  User decision (2026-10-10): sound joins 1.0.0, both the app's own
  sound and a music track added to a film (DEMO-0177 filed). The work is
  next, after the German and Afrikaans Gemini checks; it goes ahead of
  the packaging work. The website session's DOOM Ants trailer waits on
  it.
  User, 2026-10-10: the "no sound" rule was never the intent. It came
  from the first outline (commit 5b13983, 2026-08-07), and the user
  likely accepted a recommendation without reading it. demoreel's
  purpose is to record trailers and videos of the user's apps, and
  some of those need their sound. Write the rewrite from that purpose:
  sound belongs in the video when the app makes it. Do not frame it as
  a reluctant opt-in. Correct docs/history/claude-md.md § Audio in the
  same change.
  User, 2026-10-10 (later): sound is the caller's choice for each film:
  no sound, the app's own sound, a music track over it, or both. Only
  what Claude Code needs to make app videos goes into 1.0.0; trailer
  effects stay in 2.0.0.
  Shipped 2026-10-10: README § What you get and § What it will never do,
  CLAUDE.md § Scope ceiling, and docs/history/claude-md.md § Audio
  rewritten from the decision DEMO-0106's spec gate reviewed (rule 14's
  another-gate exception).
  **Layman:** Change the rule book so recording sound is allowed, before any sound code is written.
  Kind: doc.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0105] **Give every run a private silent sound output, so app sounds never reach the speakers.**
  Today every caller has to set PULSE_SERVER=unix:/nonexistent, or the
  app's sounds play on the user's speakers. Give each run its own sound
  output instead, reachable only by that run's app, and discarded by
  default. Must stay concurrency-safe and be cleaned up on every exit
  path, like the private screen. Measure PipeWire and PulseAudio both.
  User, 2026-10-10: app sound should never reach the speakers if it can
  be avoided; where a private output cannot be made, normal sound is
  acceptable. Probe the same day: a null sink loaded with pactl, a tone
  played into it with PULSE_SINK, and its monitor recorded with ffmpeg
  -f pulse (max -18.1 dB); nothing reached the speakers and the sink was
  gone after unload-module. PulseAudio 15.0.0 on PipeWire 1.6.9 here.
  Specified with DEMO-0106 in one design:
  docs/specs/DEMO-0106-app-sound.md.
  Built under docs/specs/DEMO-0106-app-sound.md (§ 4.1, § 4.2), accepted
  2026-10-10.
  Shipped 2026-10-10 (bb9d966): every record and shot loads a private
  null sink and sends the app to it with PULSE_SINK and PIPEWIRE_NODE;
  swept after a SIGKILL. Gate ./ci.sh passed.
  **Layman:** An app being recorded can never play sound through your speakers, without any setting.
  Kind: feature.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0106] **Add `--audio`, which records the app's own sound into the video.**
  Built on the private sound output above: ffmpeg records its monitor
  beside the picture, into one file. Off by default; without it the
  video stays silent as today. A new flag, so MINOR under the
  versioning overrides. The gate records a tone-playing app and checks
  the track is not silent.
  User, 2026-09-25: "Games should definitely have audio." A game is
  the plainest case of a relevant video, so the record-demo skill and
  README's guidance name games first. Test with one: a tone-only
  fixture proves the track, a real game proves it is worth having.
  User, 2026-10-10: app sound is off unless --audio is given.
  Probes 2026-10-10 (scratch /mnt/Emulators/claude-scratch/demoreel-sound).
  Routing: PULSE_SINK alone misses ALSA clients (aplay went to the
  speakers); PIPEWIRE_NODE catches ALSA and pw-play; set both. Flatpak
  passes both variables into the sandbox (GIMP --command=sh).
  Names: pactl accepts two null sinks with the same name, so the name
  must be unique and checked. A loader killed with SIGKILL leaves its
  module loaded, so a sweep is needed.
  Sync: one ffmpeg reading x11grab plus pulse put the sound about
  0.52 s early. Its log gives each input's wallclock "start:" (gap
  0.515 s here). A stream-copy remux with -itsoffset of that gap on
  the audio brought a screen flash and a beep to 14 ms apart (flash
  1.933 s, beep 1.919 s). -use_wallclock_as_timestamps with -copyts did
  not fix it. Never launch a probe app without WAYLAND_DISPLAY set to
  an unresolvable name: one opened on the real desktop.
  Spec: docs/specs/DEMO-0106-app-sound.md
  Accepted 2026-10-10 after two review-contract loops (16 verified, all fixed; capped, calm). Build order: DEMO-0104's document changes first, then this.
  Shipped 2026-10-10 (bb9d966): record --audio, sound shifted by the
  inputs' start gap and fitted to the picture; flash and beep 6 ms apart
  in the gate. Spec amended at Step 8 (impl row). --gpu --audio sync
  still unmeasured (spec § 13).
  **Layman:** Optionally put the app's sound into the video, for trailers.
  Kind: feature.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0177] **Add a music track to a finished film, mixed with the app's own sound when it has one.**
  User, 2026-10-10, relayed by the website session and confirmed by
  the user in this session: demoreel should be a one-stop shop, so
  music needs no second tool. Record app sound only for apps that make
  sound (DOOM Ants first); for the rest, sound is added afterwards.
  Shape (an edit-script line, a flag on the shortcuts, volume, fade,
  loop or cut to length) is decided in the design DEMO-0104 gates.
  Depends on DEMO-0104 landing first.
  Slipcase trailer's music, 2026-10-10: looped to the film's length,
  fade in over 1.5 s, fade out over 3 s. A useful default shape.
  User, 2026-10-10: music and app sound are independent choices; a film
  may have either, both mixed, or neither.
  User, 2026-10-10: music by a `music FILE` line in an edit script and a
  --music option on join, trim, caption and card. It repeats to fill the
  film, fades in and out, sits quieter under app sound, and volume and
  fades can be changed.
  From the approved Slipcase trailer (website session, 2026-10-10): the
  user picked music from the YouTube Audio Library, and it sat low, about
  -30 dB average, under the effects. So the music's default level is low,
  and the music is always a file the caller supplies.
  User, 2026-10-11: the volume is the caller's to control, softer or
  louder at chosen moments: a level on the music line, level lines for
  stretches, volume on a clip. Normalising is for the music, on or off.
  A clip's sound can be dropped (sound off, --no-sound). The shortcuts
  take --music, --music-level, --music-fade-in and --music-fade-out.
  Spec: docs/specs/DEMO-0177-film-music.md (accepted 2026-10-11, two
  review loops, capped calm).
  Shipped (2026-10-11) in 4e717d1: the finishing commands keep a clip's
  sound, and a film can have one music track. Full ./ci.sh exit 0,
  Ubuntu step included; --gpu and real-Flatpak recordings skipped.
  **Layman:** Put music under a trailer without needing a second program.
  Kind: feature.
  Source: user-request-2026-10-10.

## 0.8.0 — Trailers

The effects a real trailer needed, from the website session's Slipcase trailer
(2026-10-10). The user moved them into 1.0.0 the same day, after sound and
before packaging. The full editor stays 2.0.0.

- ✅ [DEMO-0182] **Lift the editing limits trailers need from the scope ceiling in CLAUDE.md and README, through the review gate.**
  README § What it will never do rules out transitions other than a
  fade, zoom, moving text, speed changes and two pictures on screen.
  Lift exactly what this release builds, and leave the rest for
  DEMO-0141 (2.0.0). Gate both documents (CLAUDE.md rule 14). Nothing
  else in this section is built before it lands.
  Shipped (2026-10-11) in f7491c5, with review fixes in 80465d9, 0c98146
  and 9d05a25. README § What it will never do lists what editing may do;
  CLAUDE.md § Scope ceiling points at it. Gated with review-contract
  --genre adr on README, rows 16-18 of docs/reviews/readme-loop-log.md,
  cap reached calm, all 9 verified findings fixed. The rest of 0.8.0 may
  now be built.
  **Layman:** Change the rule book so trailer effects are allowed, before any of them is built.
  Kind: doc.
  Source: user-request-2026-10-10.

- ✅ [DEMO-0183] **Show a clip in a smaller window with rounded corners and a soft shadow, over a background.**
  Slipcase trailer: a rounded-corner mask with alphamerge and a soft
  drop shadow. The trailer-sized part of DEMO-0149, which stays in
  2.0.0 for general layers and opacity.
  Spec: docs/specs/DEMO-0183-clip-window.md, accepted 2026-10-11 at the
  review cap (2 loops, 8 findings fixed).
  Resolved (2026-10-11): built to docs/specs/DEMO-0183-clip-window.md;
  INV-1 to INV-7 checked by fin_s54 to fin_s57 and the existing steps,
  each new step seen to fail on the mutations § 7 names. INV-6's memory
  limit amended to 3000000 (measured). Memory finding filed as
  DEMO-0192.
  **Layman:** The app appears as a neat floating window in the trailer instead of filling the whole frame.
  Kind: feature.
  Source: peer-website-session-2026-10-10.

- ✅ [DEMO-0184] **Push in slowly on a scene, or zoom smoothly towards a point between two times.**
  Slipcase trailer: scale with eval=frame for the push-in; zoompan
  after a 2x upscale, so it does not jitter, with smoothstep easing.
  The trailer-sized part of DEMO-0151; crop and rotate stay in 2.0.0.
  Builds without a spec, under DEMO-0183's layout (user, 2026-10-11):
  it acts on layer 3, the window, of docs/specs/DEMO-0183-clip-window.md
  § 4.4, and the shadow follows the window's size and place.
  Decided (user, 2026-10-11): push-in and zoom work on a windowed clip
  only, not on a full-frame clip. The window grows, or the picture
  inside it zooms toward a point; its shadow follows the window's size
  and place.
  Shipped 2026-10-12, words approved by the user that day: `push PERCENT`
  (0 to 20) on a windowed clip line, and a `zoom FACTOR [x] [y] [from]
  [to]` line under it (above 1, at most 4; x and y in percent, default
  50; times in the clip's own file). Push scales window and shadow about
  the window's middle with eval=frame; zoom is a 2x upscale then zoompan
  with smoothstep easing, staying zoomed after `to`. ci.sh fin_s59 and
  fin_s60 (13 refusals).
  **Layman:** The camera can drift closer, or glide in on the part of the app that matters.
  Kind: feature.
  Source: peer-website-session-2026-10-10.

- ✅ [DEMO-0185] **Reveal a logo: the picture grows slightly and fades in as it appears.**
  Slipcase trailer: an SVG drawn with rsvg-convert, scaled from 0.82 to
  1.0 with ease-out while fading in. The trailer-sized part of
  DEMO-0154; general keyframes stay in 2.0.0. An end card is this plus
  DEMO-0153's lines, all supplied by the caller.
  Builds without a spec (user, 2026-10-11): one word on a card's picture.
  Slipcase: scale 0.82 to 1.0 with ease-out over 0.9 s while fading in.
  Resolved (2026-10-11): card word `reveal S`: the picture grows 0.82 to
  1.0 on a cubic ease-out and fades in, both over S (the Slipcase
  builder faded over 0.5 of 0.9 s; one length is simpler to state). A
  card with no picture refuses it. SVG is not read: a caller converts to
  PNG first, as the trailer did with rsvg-convert.
  **Layman:** A trailer can open or close on the app's logo arriving smoothly.
  Kind: feature.
  Source: peer-website-session-2026-10-10.

- ✅ [DEMO-0150] **Add transitions beyond a fade: dissolves, wipes and slides.**
  Wanted by a real trailer (website session, Slipcase, 2026-10-10):
  xfade slideleft, slideup, wipeleft, circleopen, smoothleft, zoomin and
  fadeblack, one per join. Builder for reference:
  /mnt/Games/Trailers/tools/trailer.py (scratch, outside any repo).
  Builds without a spec (user, 2026-10-11): a transition name after the
  existing `crossfade` word, one of xfade's ready-made transitions.
  Resolved (2026-10-11): `crossfade S NAME` on a clip or card line, NAME
  one of the 58 xfade transitions ffmpeg 6.1.1 and 9.0.2 share (less
  `custom`); an unknown name is refused with the list. The sound still
  crossfades. `join --crossfade` keeps a plain fade: the item named the
  script word only.
  **Layman:** Choose how one scene changes into the next.
  Kind: feature.
  Source: user-request-2026-10-02.

- ✅ [DEMO-0152] **Change a clip's speed: slow motion, speed-up and freeze frame.**
  Wanted by the Slipcase trailer (2026-10-10): speed a clip up (setpts)
  and hold its last frame to fill the scene (tpad stop_mode=clone).
  Builds without a spec (user, 2026-10-11). Decided then: a clip's times
  (`from`, `to`, a text's times, `fade-at`) stay counted in the clip's own
  file, as now, whatever its speed.
  Resolved (2026-10-11): clip words `speed F` (0.25 to 4; setpts, and
  atempo in one or two stages) and `hold S` (tpad clone, after a trim to
  the clip's own frames). A freeze frame is `from T to T hold S`. Times
  stay in the clip's own file, as decided. Script-only, like `volume`.
  **Layman:** Make part of a video play slower or faster, or hold one moment still.
  Kind: feature.
  Source: user-request-2026-10-02.

- ✅ [DEMO-0153] **Titles and text that move, with more than one line and a choice of style.**
  Wanted by the Slipcase trailer (2026-10-10): lines that slide up and
  fade in with ease-out, staggered line by line, several per card, each
  with its own colour, size and font. An end card is this plus a logo:
  the caller supplies its lines (links and so on), demoreel holds no
  per-app content.
  Spec: docs/specs/DEMO-0153-moving-text.md, accepted 2026-10-11 at the
  review cap (2 loops, 10 findings fixed).
  Shipped 2026-10-12 to docs/specs/DEMO-0153-moving-text.md: text_stacks
  and place_stack lay out each stack once; text_filters slides with a
  cubic ease-out; picture_room reads scene.stacks. INV-1 to INV-8 in
  ci.sh fin_s61 to fin_s65, fin_s21 and the fading-band step. INV-5 and
  INV-8 were seen red against a linear rise and a one-line room.
  **Layman:** Add headings and captions that slide in, in the font, size and colour you pick.
  Kind: feature.
  Source: user-request-2026-10-02.

- ✅ [DEMO-0178] **A moving background behind a scene: a slow gradient in chosen colours, darkened, with a vignette.**
  From the Slipcase trailer (website session, 2026-10-10): ffmpeg's
  gradients source in the site's colours, darkened with
  colorchannelmixer, plus vignette, with the app's window (DEMO-0149)
  over it. The colours are the caller's, never per-app knowledge.
  Builds without a spec, under DEMO-0183's layout (user, 2026-10-11):
  it replaces layer 1, the background, of docs/specs/DEMO-0183-clip-window.md
  § 4.4, for a windowed clip and a card alike.
  Shipped 2026-10-12: `background` takes two to eight colours joined by
  commas, on a card and on a windowed clip. ffmpeg's gradients, turning
  0.36 rad a second at any rate, seeded by the scene's number, darkened
  to 38% with colorchannelmixer, vignette PI/4. ci.sh fin_s58 and three
  new refusal cases in fin_s56.
  **Layman:** A gently moving coloured backdrop for a trailer, instead of plain black.
  Kind: feature.
  Source: peer-website-session-2026-10-10.

- ✅ [DEMO-0186] **Play a sound file at a chosen moment of a film, such as a click when the pointer clicks.**
  The user approved the Slipcase trailer (2026-10-10) and loved its click
  sounds; two synthesized stretch sounds were rejected for a real recorded
  one. So the caller supplies the sound files and demoreel places them;
  it synthesizes none. Mixed with app sound and music (DEMO-0177). Needs
  DEMO-0182's scope lift, as every 0.8.0 item does.
  Spec: docs/specs/DEMO-0177-film-music.md, amended 2026-10-11 so a sound
  effect counts as sound and joins § 4.5's mix; no spec of its own (user,
  2026-10-11). The words of the line that places a sound are settled in
  the build.
  Shipped 2026-10-12: a `sound FILE [at S] [volume DB]` line under a scene,
  timed as a text's from (user's choice that day: the scene above, and the
  word sound). Each sound is one more amix input, padded and cut to the
  film. ci.sh: "a sound line plays its file at its moment, at its volume"
  and "edit refuses a bad sound line".
  **Layman:** A trailer can have click and whoosh sounds exactly where things happen on screen.
  Kind: feature.
  Source: peer-website-session-2026-10-10.

- ✅ [DEMO-0187] **Record footage and write notes for demoreel's own YouTube trailer.**
  Brief: /home/ants/.local/share/claude-handoff/ants-projects-hub-website-trailers-2026-10-10.md
  (shared, do not delete). Deliver 3 to 6 clips of 4 to 10 s at
  1920x1080 plus notes.md (two hook lines, a tagline, a caption per clip
  with click times, three feature lines, platforms, whether it makes
  sound) to /mnt/Games/Trailers/incoming/demoreel/, then message the
  ants-projects-hub-website session. Only released features, so after
  0.7.0 and 0.8.0 ship; no rush (website session, 2026-10-10).
  Delivered 2026-10-13: six clips (one command, scripted clicks, framed
  window, zoom, sliding titles, transitions) and notes.md in
  /mnt/Games/Trailers/incoming/demoreel/; website session told by
  session_message 635.
  **Layman:** Short clips of demoreel at work, for the website session to cut into a trailer.
  Kind: marketing.
  Source: peer-website-session-2026-10-10.

- ✅ [DEMO-0188] **Add a `drag X1 Y1 X2 Y2` step: press, move smoothly, release.**
  album-builder, 2026-10-10: its signature actions are dragging songs into
  order and dragging pane dividers, and the steps (wait, move, click, type,
  key, hold) cannot drag. It filmed at 2560x1440 to show a column it could
  not widen. Wanted: press at X1 Y1, move to X2 Y2 in small steps over
  about 0.5 to 1 s so it reads smoothly with --cursor, release. One more
  verb beside ACTION_EXAMPLES' others, run through xdotool like them; a
  recording action, so it needs no scope lift (unlike the rest of 0.8.0).
  The duration may be an optional fifth number.
  Shipped (2026-10-11) in 80c4dfa: `drag X1 Y1 X2 Y2 [SECONDS]`, 0.5 s
  by default, 60 moves a second, release on any end. Gate step reads an
  xterm in mouse mode. Full ./ci.sh exit 0, Ubuntu step included; --gpu
  and Flatpak steps skipped here.
  **Layman:** A recording can show something being dragged, like a song moved into order or a pane widened.
  Kind: feature.
  Source: peer-album-builder-2026-10-10.

- ✅ [DEMO-0191] **Loop music by its sound's length, not its file's, so a music video whose picture outlasts its sound does not go silent.**
  Found by DEMO-0177's review gate of 2026-10-11, outside the change it
  was gating, so filed rather than fixed. `sound_info` gives the music the
  container's length (`format=duration`), and DEMO-0177 § 4.4 step 4 loops
  by "the file's length". Measured 2026-10-11: an .mp4 with 8 s of picture
  and 3 s of sound reports 8.000000 for the format, 3.000000 for the sound.
  Under a 5 s film the music is not looped and goes silent after 3 s,
  breaking DEMO-0177 INV-8. If the sound is the longer stream, `aloop`'s
  `size` cuts each repeat short instead. Fix: measure the first sound
  stream's own duration, and amend § 4.4 step 4 to say so; a ci.sh step
  with such a file under a film between the two lengths.
  Resolved (2026-10-11): `sound_info` reads the first sound stream's own
  duration, the file's only where the stream gives none (a .mkv). Before
  the fix the film's sound stream ended at 2.5 s rather than going
  silent; fin_s46 now checks that case with assert_finished. DEMO-0177 §
  4.4 step 4 amended.
  **Layman:** Music taken from a video file keeps repeating to the end of the film instead of stopping early.
  Kind: review-fix.
  Source: review-contract-2026-10-11 DEMO-0177 loop 3, both lanes.

## 0.9.0 — Installs like any other program

A person installs demoreel from their distro's usual tools, and the programs it
needs come with it. The man page, tab completion and translations land where the
system looks for them.

- ✅ [DEMO-0068] **Package demoreel for openSUSE through the Open Build Service.**
  This machine's distro. The package declares Xvfb, xauth, ffmpeg and
  xdotool as requirements, and cage, Xwayland, wlr-randr and wf-recorder
  as recommended for `--gpu`. It installs the man page, completions and catalogs.
  Follow-up (2026-09-28): when the first package is attached to a GitHub
  release, message the Ants Projects Hub website project
  (session_message). Its demoreel download button stays on "Download
  source" until then.
  Note (2026-10-02): install po/ beside the script that
  /usr/bin/demoreel resolves to, or every language falls back to English
  with no error. docs/specs/DEMO-0060 § 4.2 allows no other catalog
  location (see DEMO-0071).
  Design decisions for 0.9.0, numbered 0.5.0 until 2026-10-11 (user, 2026-10-08). The packages are for
  strangers who find demoreel on the website or GitHub. On openSUSE
  and Fedora the package depends on the distro's ffmpeg like any
  other dependency; when that lacks libx264, `demoreel check` already
  names the Packman / RPM Fusion fix. Debian and Ubuntu get a .deb
  attached to each GitHub release, not a PPA. Files first, repos
  after: 0.9.0 ships .deb and .rpm files on the release plus the Arch
  PKGBUILD, built and install-tested in CI; publishing to OBS, COPR
  and the AUR follows as the user creates each account. Next step:
  the design document, through write-spec and its review gate.
  Finding for the design (2026-10-08, DEMO-0171): openSUSE's wf-recorder
  loads openSUSE's libavcodec, never Packman's, unless Packman's ffmpeg
  is the same major version. README's advice (zypper install --from
  packman ffmpeg) took ffmpeg 9 here while wf-recorder kept .so.62, so
  record --gpu could not write H.264. check now says so. The design
  must say what a stranger on openSUSE does for --gpu. This machine
  runs wf-recorder master c5de474 plus upstream PR #352 (ffmpeg 9
  port), built into ~/.local.
  Progress (2026-10-08): spec drafted at
  docs/specs/DEMO-0068-linux-packages.md (covers DEMO-0069 and
  DEMO-0070 too). Two more user decisions the same day: openSUSE
  record --gpu records losslessly then converts (filed as DEMO-0174);
  release files are built by a GitHub job when a release is published.
  review-contract loop 1 is done (5 verified, 5 fixed); loop 2, the
  cap for a spec, is owed before anything is built. Then set Status to
  accepted.
  Progress (2026-10-10): review-contract loop 2, the cap for a spec,
  done: 6 verified, 6 fixed, 1 dismissed; a calm cap. The spec is
  accepted (2026-10-10) and ready to build. Loop 2's fixes were read by
  no lane; implementation is their reader.
  User, 2026-10-11: the OBS account exists now (home:milnet, beside
  ants-terminal, finbreak and perch), so publish to OBS as part of this
  item, in its turn after 0.7.0 and 0.8.0. The spec's "files first, OBS
  once there is an account" line needs amending, and that amendment goes
  through review-contract before building. finbreak's packaging/obs/
  (_service tracking a release tag) is the model to follow.
  Progress (2026-10-13): built under the accepted spec. packaging/ holds
  install.sh, debian-control, demoreel.spec and PKGBUILD; ./ci.sh
  --packages builds all three and passed in all five containers
  (about three minutes), and spec section 7's three broken packages were
  each caught. ci.yml has a packages job; release.yml attaches the files
  when a release is published. The .deb's maintainer address is the
  GitHub noreply one (user, 2026-10-13). Left: README section Install
  (leads with the packages; written with DEMO-0072 so one README gate
  covers both), the first release carrying the files plus the website
  hand-off, then the OBS amendment, its review-contract run and the OBS
  publish.
  Progress (2026-10-13): README § Install leads with the packages,
  gated with DEMO-0072's from-source section (readme loop log rows
  19-21), and the 16 quick-start pages follow it. Left: the OBS amendment and its review-contract run,
  the OBS build, then the first release carrying the files plus the website hand-off.
  Progress (2026-10-13): the OBS amendment is in the spec (section 4.7,
  INV-11 to INV-14) and gated with review-contract to its cap (loop-log
  rows 3 and 4; 8 verified, 8 fixed). User decisions the same day: as
  many distro versions as OBS can serve, a script run on this machine
  after each release submits, and OBS builds from the release's own
  tarball. Next: build packaging/obs/ and ./ci.sh --obs-check, then the
  release carrying the files, then the OBS submit and the website
  hand-off.
  Progress (2026-10-13): the OBS packaging is built: packaging/obs/
  (targets, obs-setup.sh, obs-submit.sh, obs-status.sh, debian/,
  demoreel.dsc), ./ci.sh --obs-check, and INV-14's workflow grep. The OBS
  project home:milnet:demoreel exists with the 12 targets in
  packaging/obs/targets. An unpublished trial package,
  home:milnet:demoreel/demoreel-test, built every target from the
  unreleased tree; delete it (osc rdelete home:milnet:demoreel
  demoreel-test) once the real package has built. Screening in clean
  containers dropped Amazon Linux 2023 and Slowroll (spec section 9).
  Left: the full ./ci.sh on this commit, the 0.9.0 release (cut-release),
  then obs-submit.sh, obs-status.sh, ./ci.sh --obs-check, the README
  line pointing at
  https://download.opensuse.org/repositories/home:/milnet:/demoreel/
  (only once it exists), and the website hand-off.
  Progress (2026-10-13, later): 3bd9cf1 pushed after a green full gate.
  The user decided 0.9.0 waits for DEMO-0084 (built, gate green on
  e26dd59) and DEMO-0174 (planned, see its build plan), and that all
  three of DEMO-0068, 0069 and 0070 are flipped shipped at the release,
  with COPR and the AUR moved to a new backlog item first. The user also
  approved publishing 0.9.0 without a further prompt once its checks are
  green. Order: finish DEMO-0174; the user runs `gh auth refresh -h
  github.com -s admin:ssh_signing_key`, then `gh ssh-key add
  ~/.ssh/demoreel-release.pub --type signing --title "demoreel release
  signing"`; full ./ci.sh; push; file the COPR/AUR item and flip the
  three; cut-release 0.9.0 (its publish_precheck is ./ci.sh
  --signing-check); ./ci.sh --release-check v0.9.0; then the OBS steps
  (obs-submit.sh, obs-status.sh, ./ci.sh --obs-check), delete the trial
  package demoreel-test, add the README pointer to
  https://download.opensuse.org/repositories/home:/milnet:/demoreel/,
  and tell the ants-projects-hub-website session.
  Shipped with 0.9.0 (user decision 2026-10-13). The OBS submit,
  its status check, the README pointer and the website hand-off follow
  the release in the order above.
  Done (2026-10-14): 0.9.0 released and submitted to OBS. The first
  --obs-check failed on Leap 16.0 and openEuler 24.03 (no drawtext);
  user decisions that day: Leap kept with INV-6's one exception,
  openEuler removed. Spec amended and gated (loop 6), 11 targets pass
  --obs-check, demoreel-test deleted, README names the repository, and
  the website session was told. Left from the review: DEMO-0199.
  **Layman:** Install demoreel on openSUSE with zypper, dependencies included.
  Kind: package.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0069] **Package demoreel for Debian and Ubuntu.**
  The GitHub runner is Ubuntu, so the package can be built and installed
  there as a gate step. Requirements: xvfb, xauth, ffmpeg, xdotool.
  Recommends the `--gpu` pair where the distro carries it.
  Follow-up (2026-09-28): see DEMO-0068 - tell the website project when
  a package is attached to a release.
  Note (2026-10-02): install po/ beside the script that
  /usr/bin/demoreel resolves to, or every language falls back to English
  with no error. docs/specs/DEMO-0060 § 4.2 allows no other catalog
  location (see DEMO-0071).
  Decided 2026-10-08: a .deb attached to each GitHub release, not a
  PPA. See DEMO-0068 for the whole 0.9.0 design brief.
  Progress (2026-10-13): the .deb is built and tested on ubuntu:24.04
  and debian:stable by ./ci.sh --packages. See DEMO-0068 for what is left.
  Shipped with 0.9.0: the .deb is attached to the release.
  **Layman:** Install demoreel on Debian or Ubuntu with apt, dependencies included.
  Kind: package.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0070] **Package demoreel for Fedora and Arch.**
  Fedora through COPR, Arch as an AUR PKGBUILD. Same file layout and
  dependency split as the other packages.
  Follow-up (2026-09-28): see DEMO-0068 - tell the website project when
  a package is attached to a release.
  Note (2026-10-02): install po/ beside the script that
  /usr/bin/demoreel resolves to, or every language falls back to English
  with no error. docs/specs/DEMO-0060 § 4.2 allows no other catalog
  location (see DEMO-0071).
  Decided 2026-10-08: 0.9.0 ships the .rpm file and the Arch PKGBUILD,
  tested in CI; COPR and AUR publishing follow once the user has
  those accounts. See DEMO-0068.
  Progress (2026-10-13): the .rpm passes on fedora:latest and the Arch
  package on archlinux:latest, by ./ci.sh --packages. COPR and the AUR
  still wait on accounts. See DEMO-0068.
  Shipped with 0.9.0: the .rpm and the Arch package are attached
  to the release. COPR and AUR publishing moved to DEMO-0197.
  **Layman:** Install demoreel on Fedora (dnf) or Arch (from the AUR).
  Kind: package.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0071] **Let the tool find its translations whether installed or run from a checkout.**
  A package puts catalogs under /usr/share/locale. A checkout keeps them
  beside the script. The tool finds them from its own resolved path first,
  then the system location. The caller's working directory is never used,
  which the any-project requirement in CLAUDE.md demands.
  Closed (2026-10-02): already true under docs/specs/DEMO-0060 § 4.2's
  one rule, catalogs in po/ beside the script's resolved path. The spec
  rejected also searching /usr/share/locale (the user's decision), so
  this item's "then the system location" is superseded; a package
  installs po/ beside the script instead. Checked: via
  ~/.local/bin/demoreel from /mnt/Emulators, which has no po/,
  LANGUAGE=fr printed French.
  **Layman:** Translations work the same whether demoreel was installed from a package or run from its folder.
  Kind: implement.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0072] **Document an install from source, and check it in a clean container per distro.**
  For a distro with no package: which programs to install, where to put
  the script, man page, completions and catalogs. Verified by running it
  in a fresh container for each packaged distro, which also catches a
  missing dependency in the package lists.
  Shipped (2026-10-13): README § Install from source (gated with
  README § Install, docs/reviews/readme-loop-log.md rows 19-21).
  packaging/install.sh defaults to /usr/local and takes --uninstall;
  ./ci.sh --packages runs README's line and install.sh in a clean
  container of all five distros, then --uninstall, and passed.
  **Layman:** Anyone can install it by hand with a few commands, and those commands are tested.
  Kind: doc.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0084] **Let a user verify that what they installed is what was released.**
  Once demoreel ships as packages and release files, a user needs a way to
  check that what they got is what this repository built. Publish
  checksums with each GitHub release, sign release tags, and add a build
  provenance attestation from the workflow. Say in SECURITY.md how to
  check each one.
  Progress (2026-10-13): built under
  docs/specs/DEMO-0084-verify-a-download.md (accepted at its review
  cap). Tags are signed with ~/.ssh/demoreel-release (public half
  packaging/release-signers); ./ci.sh gains --signing-check (the bump
  recipe's publish_precheck), --verify-tag (the release job's first
  step) and --release-check; --packages --out writes SHA256SUMS; the
  release job attests every file. Full gate green on e26dd59. Left: add
  the key to the GitHub account as a signing key (needs the
  admin:ssh_signing_key scope from the user), then ./ci.sh
  --release-check on 0.9.0.
  Shipped with 0.9.0 (2026-10-14). The key is on the GitHub account
  as a signing key ("demoreel release signing"). ./ci.sh --release-check
  v0.9.0 runs straight after the release; a failure there reopens this.
  **Layman:** Downloads come with a way to check they are genuine and untampered.
  Kind: security.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0163] **Ship a copy of demoreel with Ants Terminal, in a form agreed with its maintainer.**
  The user asked on 2026-10-02, since making a video is now a Claude Code
  skill. The form (a plugin, a bundled file, an MCP verb) is being worked
  out with the Ants Terminal session. demoreel's side: it stays one file
  with po/ beside it (DEMO-0071), and the copy is pinned to a release tag
  so both projects know which version ships.
  Decided (2026-10-02). Ants Terminal bundles the normal, full demoreel,
  outside PATH under libexec/ants-terminal/, called by absolute path,
  pinned by release tag and sha256. Not a stripped copy: the user ruled
  that a small file ships whole, and demoreel is about half a percent of
  the terminal's size. It follows every release through 1.0.0, with po/
  beside it from 0.4.0. Its system tools are optional there, and it is
  left out of the Flatpak. First pin: v0.3.1. Left to do: send the tag,
  hash and new files at each release.
  Shipped (2026-10-02): Ants Terminal commit e6e2782c (ANTS-5617)
  vendors demoreel v0.3.1 at third_party/demoreel/, checks its sha256 at
  configure, installs it at <libexecdir>/ants-terminal/demoreel (/usr/lib
  on Arch) with po/ beside it once there is one, and tests --version in
  ctest. Its test record run exited 0 and printed only the path. Each
  release's hand-over is a standing chore.
  **Layman:** Anyone who installs Ants Terminal gets demoreel too, so Claude Code can make videos there with no extra setup.
  Kind: package.
  Source: user-request-2026-10-02.

- ✅ [DEMO-0174] **Let record --gpu work when wf-recorder's libavcodec has no libx264.**
  Decided by the user 2026-10-08, for the DEMO-0068 packaging design.
  openSUSE's wf-recorder links libavcodec.so.62, which has no libx264,
  and Packman ships no .so.62 build (only .so.63, which that wf-recorder
  cannot load). Measured: the .so.62 has ffv1, utvideo and huffyuv.
  So when wf-recorder's libavcodec lacks libx264, record losslessly to
  a temporary file beside -o and convert it with the ffmpeg program,
  which check already requires to have libx264. The finished file is
  unchanged: H.264, yuv420p, +faststart. Test-pattern cost, 10 s at
  1280x800: ffv1 17.6 MB, converted in about 1 s; measure a real
  recording before choosing the codec. check stops calling --gpu NOT
  READY for this case once the fallback exists.
  Decided by the user 2026-10-13: Packman has shipped libavcodec62 with
  libx264 since 2026-10-09, and the distro wf-recorder recorded --gpu
  correctly with it here. So instead of the lossless fallback, README's
  openSUSE --gpu steps gain `sudo zypper install --from packman
  --allow-vendor-change libavcodec62`, and check prints that command on
  openSUSE when wf-recorder's library has no libx264. Spec:
  docs/specs/DEMO-0068-linux-packages.md § 4.6, amended and in review.
  Build plan (2026-10-13; spec DEMO-0068 § 4.6 gated, loop 5 converged):
  (1) demoreel cmd_check: where wf-recorder's library has no libx264 and
  distro_family() is "zypper", append the new message "Packman's build
  of that library has libx264. Install it with:" and the line `sudo
  zypper install --from packman --allow-vendor-change <name>`, the name
  built from the library file (libavcodec.so.62 -> libavcodec62). (2)
  Draft that message into all 16 po/ catalogs, matching each one's
  translation of "Fedora's ffmpeg-free leaves it out. Enable RPM Fusion,
  then:" for register; run ./ci.sh --pot. (3) README § Install: add
  `sudo zypper install --from packman --allow-vendor-change
  libavcodec62` under "# openSUSE" in the --gpu sh block, and replace
  the "cannot write the video yet" paragraph (Packman's build has
  libx264; check names the package if wf-recorder loads a newer
  library). Rule 14 for README: another gate already decided it
  (DEMO-0068 loop 5); grep README for the key terms for Q2. (4) Mirror
  both into the 16 docs/quickstart/<code>.md pages: the same command
  line in the same block (ci.sh's quick-start step compares non-#
  lines), and a translated paragraph. Not measured: the vendor swap in a
  clean Tumbleweed container (download.opensuse.org repo metadata was
  broken all of 2026-10-13); retry it with packaging scratch
  /mnt/Emulators/claude-scratch/demoreel-0174/swap.sh.
  Progress (2026-10-13): built. check appends packman_advice (the
  command, package named from the library file) on openSUSE; the
  message is drafted in all 16 catalogs; README § Install and the 16
  quick-start pages carry the libavcodec62 line and paragraph; ci.sh
  step "check names Packman's library package on openSUSE" (red when the
  package name is cut). Full gate green up to the packages step, whose
  opensuse container failed on a mirror (liquidtelecom) missing
  Tumbleweed's appdata file; the GitHub-Ubuntu leg did not run. Before
  push: ./ci.sh --packages, then the full gate. The clean-container
  vendor-swap test is still owed. Flip shipped once those pass.
  Measured (2026-10-13, clean containers, ctypes probe of the libavcodec
  wf-recorder loads): opensuse/tumbleweed (repos on ftp.fau.de, since
  the default mirror lacked a metadata file) wf-recorder loads
  libavcodec62-8.1.3 vendor openSUSE, libx264 NO; after README's
  `zypper install --from packman --allow-vendor-change libavcodec62` the
  vendor is Packman and libx264 is yes. fedora:latest (44): wf-recorder
  loads libavcodec.so.62 from libavcodec-free, libx264 NO; after README's
  RPM Fusion `dnf swap ffmpeg-free ffmpeg --allowerasing` it comes from
  ffmpeg-libs-8.1.3 and libx264 is yes. So Fedora needs no new advice.
  The vendor-swap test is done. Left: ./ci.sh --packages once the
  opensuse container's mirror serves Tumbleweed's metadata, then the full
  gate, then flip.
  Shipped (2026-10-14): the opensuse container's mirror serves
  Tumbleweed's metadata again; the full ./ci.sh passed on 61363a1,
  every package container and the Ubuntu parity step included, and
  61363a1 was pushed after the pre-push gate passed again.
  **Layman:** On openSUSE, recording a 3D app works with the distro's own packages.
  Kind: feature.
  Source: user-request-2026-10-08.

## 1.0.0 — Every documented path tested

The exit condition in docs/standards/versioning-overrides.md: the gate
covers both display backends and the Flatpak invocation.

- ✅ [DEMO-0046] **Reword what reaching 1.0 requires, now that coverage can be conditional.**
  `versioning-overrides.md` § Reaching 1.0 holds MAJOR at 0 until the gate
  exercises both display backends and the Flatpak invocation, and explains
  that `--gpu` needs a runner with a usable card and Flatpak needs a
  published application. DEMO-0006 and DEMO-0007 now take a different
  route: the steps run where the hardware and the app are present and skip
  where they are not.

  So the condition as written is about to be satisfied on this machine and
  not on GitHub, and nothing in the document says which of those it meant.

  Decided (2026-09-20) by the user, with the options put: reword it, so 1.0
  means the checks exist and run wherever the hardware and the application
  are there.

  That is a change of direction in a standard -- a conformer reading it
  would cut 1.0 at a different time -- so the amendment runs
  `review-contract docs/standards/versioning-overrides.md --genre standard`
  before anything is built under it, per the machine-wide rule 14. Depends
  on DEMO-0006 and DEMO-0007 landing first: until the steps exist there is
  nothing for the new wording to describe.
  Shipped (2026-09-20) across 12de9ab, 9af13d8, 4cd2796 and e762cc2 --
  the rewrite and the three `review-contract` loops that gated it, rows 4
  to 6 of the document's own loop log.

  What the section says now: a path is exercised when a step records on
  it, looks at the picture and fails on a flat frame; a step need not run
  on every machine, and each one's prerequisites are named; a skip for one
  of those reasons prints its reason and does not withdraw the condition,
  but is still not a pass.

  The gate condition it originally held is met and is recorded as history.
  The live condition is new, and the user chose it over cutting 1.0 with
  both options put: MAJOR stays 0 until a video demoreel recorded has been
  used outside this repository, with the roadmap naming where. That
  wording is this session's rendering of the choice and is worth a second
  look by whoever owns the release.

  The gate cost eight fixes over three loops and reached its cap violently
  -- the last loop's findings were both repairs of the run's own earlier
  repairs, which is the same shape the document's previous gate recorded.
  Read row 6 before re-running it.
  **Layman:** Write down what 1.0 really waits for, now that the two missing checks can run here but not on GitHub.
  Kind: doc.
  Source: user-request-2026-09-20.

- ✅ [DEMO-0093] **Get a demoreel video used outside this repository, and record where.**
  The live 1.0 condition in versioning-overrides.md: a video demoreel
  recorded, used in another project's README, a store listing or a
  release page, with the roadmap naming where and linking to it.

  Other projects on this machine have GUI apps and no demo video. Offer
  them one. The owning session places it, since that project's files are
  its own. Record the link here when one lands.
  Progress (2026-09-25): demo videos recorded for games-hub (Games Hub,
  tile grid to Klondike and back) and vestige (meadow scene, --gpu at
  1920x1080). Copies are in ~/Videos/demoreel-demos/. Neither is public yet.
  vestige plans a demoreel-recorded video on antsprojectshub.co.za as its
  3D_E-0695; that published cut waits on its scripted demo mode, 3D_E-0696.
  vestige will send the URL to this project's mailbox. games-hub's owner
  decides on its README. Offers are waiting in the finbreak and ants-terminal
  mailboxes. The games-hub take also surfaced a real accessibility defect
  there (GHUB-0197): low-contrast controls on the dark palette.
  Progress (2026-09-25): first public use. The Ants Projects Hub
  site (antsprojectshub.co.za) now shows docs/media/demoreel-demo.mp4
  on demoreel's project page, live in projects hub commit 115f3b8.
  The clip is demoreel recording vkcube on --gpu inside a terminal
  it is also recording.
  Progress (2026-09-25): second public use. finbreak recorded a 30 s
  tour with demoreel itself, going public on
  antsprojectshub.co.za/p/fin-break.html. The Ants Terminal clip
  (~/Videos/demoreel-demos/ants-terminal-demo.mp4) is with the
  ants-terminal and hub sessions for its page and README; not
  confirmed live yet.
  Confirmed (2026-09-25) by the hub session, projects hub c474ce3:
  https://antsprojectshub.co.za/p/ants-terminal.html (Ants Terminal
  clip), https://antsprojectshub.co.za/p/fin-break.html (finbreak's
  tour) and https://antsprojectshub.co.za/p/demoreel.html, each
  credited "Recorded with demoreel."
  Confirmed (2026-09-25): the Ants Terminal clip is in the public
  README of github.com/milnet01/ants-terminal, commit 97d89b2d, as
  docs/screenshots/ants-terminal-demo.gif made from demoreel's MP4,
  credited "Recorded with demoreel on a private virtual screen".
  Confirmed (2026-09-26): vestige's page
  https://antsprojectshub.co.za/p/vestige-engine.html returned HTTP 200
  and served vestige-meadow.mp4, captioned "Recorded with demoreel."
  Also in Vestige's README as docs/media/vestige-meadow.mp4, per its
  session. Closed: the 1.0 condition is met by the Ants Terminal README
  and the hub pages named above.
  **Layman:** 1.0 waits for a video made with demoreel to be used somewhere real, like another project's page.
  Kind: marketing.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0216] **ci.sh --summary names the last step, not the failed one, on a --finishing run.**
  Seen 2026-10-16: ./ci.sh --finishing failed in "sheet lays out the
  frames asked for" and went on to the end, as the finishing checks
  do. --summary then printed "stopped in:" the memory-cap step, which
  passed, and not the FAIL line. CLAUDE.md says it prints only the
  step that failed. Reproduce: make one finishing assertion fail, run
  ./ci.sh --finishing to a log, then ./ci.sh --summary <log>.
  Shipped 2026-10-16 in d5be6fa: fin_run prints "this check failed"
  under a failed step, and --summary prints each such step under
  "failed:". Seen red on an injected sheet failure, green after; a gate
  step locks it.
  **Layman:** The short report of a failed test run pointed at the wrong test.
  Kind: fix.
  Source: in-session-2026-10-16 DEMO-0212.
  Lanes: ci.

- ✅ [DEMO-0215] **Second-model pass over DEMO-0212's new sheet messages.**
  Twelve new msgids and one changed one (the check line now ends
  "motion, poster and sheet") went in as drafts with DEMO-0212.
  DeepSeek for zh_CN, zh_TW, ja and ko; Gemini for the rest. Look at
  the word chosen for "a sheet" in the at-most-100 message: zh drafts
  use 拼图/拼圖, de Übersichtsbild. A pass improves a draft; it does
  not confirm one (docs/specs/DEMO-0060).
  Done 2026-10-16. DeepSeek (zh_CN, zh_TW, ja, ko): no changes; on a
  follow-up it kept 拼图/拼圖, the usual word for a photo collage.
  Gemini: the "a sheet" word became each language's contact-sheet or
  grid term in de, es, it, nl, pt_BR, pl, af, ru, uk, he (fr planche
  and ar اللوحة kept). Small wording fixes in it, nl, pt_BR, he.
  Suggestions that broke a catalog's own wording elsewhere were
  refused. Still drafts, not confirmed.
  **Layman:** The new frame-sheet sentences in every language still need a second check by another AI.
  Kind: doc-fix.
  Source: in-session-2026-10-16 DEMO-0212.
  Lanes: po.

- ✅ [DEMO-0206] **Find out why -a key presses did not reach an egui/winit app, while type and click did.**
  Reported second-hand by rusty-psn: `-a 'key ctrl+s'` had no effect on
  an egui/winit app on the private display. Not yet reproduced. First
  step: reproduce with a small winit app on both backends. A known cause
  to test: winit reads keys through XKB/XInput2, and xdotool key sends
  XTEST events that can miss there when no keymap or focus is set.
  Cause (2026-10-22): no window had X input focus, since no window
  manager runs. GTK and Qt take keys anyway; a winit 0.30 probe saw
  clicks but no `key` or `type` step until focused. fill_frame now calls
  `xdotool windowfocus --sync`; the probe received every step on Xvfb
  and --gpu. ci.sh's actions step checks the window has the keyboard.
  Separately, winit cannot start under NO_WAYLAND at all: DEMO-0281.
  **Layman:** One app ignored the scripted key presses, such as Ctrl+S, though typed text and clicks reached it.
  Kind: investigate.
  Source: peer-report-2026-10-15 rusty-psn via ants-terminal-95.
  Lanes: actions.

- ✅ [DEMO-0207] **Let the click step press the right or middle button, and let drag use them.**
  album-builder needed a right-click and a drag between two apps, and
  put xdotool calls inside its launched command to get them. `click`
  presses button 1 only (`xdotool click 1` in run_action). A trailing
  `right` or `middle` word on `click` and `drag` would cover it; it is
  a scripted step, which the README already allows. Not yet designed.
  The same report said -d 15 gave a 29.1 s video: README's -d row says
  the count starts when the steps finish, so that one is by design.
  Shipped 2026-10-22: `click` and `drag` take a last word `right` or
  `middle` (`left` is accepted too). ci.sh's drag step proves a right
  click and a right drag press button 3 in an xterm.
  **Layman:** A recording can show a right-click menu being opened.
  Kind: feature.
  Source: claude-config relay of an album-builder field report, 2026-10-15.

- ✅ [DEMO-0175] **Make a YouTube thumbnail from a recording.**
  Asked by the user 2026-10-10. Close to `poster`, which saves one
  frame at the recording's own size (1600x1000, 16:10, by default).
  YouTube asks for 16:9, 1280x720 recommended, as JPG or PNG under its
  size limit; check YouTube's current limits when this is built rather
  than trusting these. Open: whether it carries a line of title text,
  and how a 16:10 frame becomes 16:9 (crop or bars). Must stay inside
  CLAUDE.md § Scope ceiling: one picture, at most one line of text.
  Decided (user, 2026-10-10): a frame of the video plus an optional
  single line of large title text; a 16:10 frame is fitted to 16:9 by
  trimming the top and bottom, never with bars; built after the 0.9.0
  packaging work.
  Decided (user, 2026-10-30): a command of its own, `demoreel thumbnail
  VIDEO -t SECONDS [--text WORDS] -o OUT`, not an option on poster. The
  title is large bold white with a dark outline near the bottom, with no
  options for place or size. YouTube's limits, checked 2026-10-30 in
  third-party guides citing YouTube Help: 1280x720 at 16:9, JPG or PNG,
  2 MB uploading from a phone and 50 MB from a computer; the 2 MB one is
  the target.
  Shipped 2026-10-30: `demoreel thumbnail VIDEO -t SECONDS [--text WORDS]
  -o OUT.jpg|.png`. Gate steps "thumbnail cuts the frame to 16:9..." and
  "thumbnail refuses other endings...". The new messages' translations
  are drafts, for DEMO-0172 and DEMO-0096.
  **Layman:** Make the small picture YouTube shows for a video, in the size and file limits YouTube asks for.
  Kind: feature.
  Source: user-request-2026-10-10.

- ✅ [DEMO-0213] **A check that names every place a new option must appear, before it is added.**
  Adding shot --region touched the parser, demoreel.1, three completion
  scripts, README § The options and the po template. ci.sh catches a
  missing one only after the fact; this lists them, present or missing,
  for an option name given before the work starts.
  Shipped as ./ci.sh --option-places OPTION [COMMAND...], with a gate
  step that holds it to --region and a made-up option.
  **Layman:** When a new option is added, one command lists every file that has to mention it.
  Kind: chore.
  Source: in-session-2026-10-16 DEMO-0205.
  Lanes: ci.

- ✅ [DEMO-0214] **A helper that adds one message's drafts to all 16 catalogs and checks each.**
  Each new msgid meant a python heredoc appending to 16 catalogs, then
  msgfmt -c, then the gate's code-token check 138 steps into ./ci.sh,
  which today caught three drafts with a flag joined to a word. The
  helper appends, runs msgfmt and CODE_TOKEN_RE per language, and names
  the ones that fail at once.
  Shipped 2026-10-21 as ./ci.sh --add-message DRAFTS.json. Each catalog
  is built in a scratch directory and checked with msgfmt -c and the
  gate's reads and placeholders checks; po/ is written only when all 16
  pass. Tested on a copy: a stripped message re-added byte-identical; a
  joined flag (de) and a changed flag (zh_CN) named; a stray newline
  caught by msgfmt (it); a missing draft, a wrong plural count, a message
  not in the template and one already present each refused.
  **Layman:** Adding a new sentence in every language becomes one step that also checks each language straight away.
  Kind: chore.
  Source: in-session-2026-10-16 DEMO-0205.
  Lanes: po.

- ✅ [DEMO-0252] **Measure the time, CPU and peak memory of record, edit and every finishing command, and fix the worst before 1.0.**
  Baselines for every later version's performance item to compare
  against. Measure on a quiet machine (load below 10), several runs
  each. memory_cap already bounds a film's ffmpeg; this finds what
  else costs most. Record the figures in a file the gate can read, so a
  later change that makes one much worse is noticed.
  2026-10-30, first measurements, load about 1, three runs each, 1600x1000
  at 30/s inputs (a 20 s glxgears recording). GNU time: wall s, CPU s
  (user+sys, children), peak MB of the largest one process.
  check 0.9/0.9/60. record -d 10 xterm 11.0/5-7/270; record --gpu -d 10
  xterm 11.8/12/160 (twice Xvfb's CPU). trim 16 s 4.5/14/366. caption
  6.0/18/360. join 2x20 s crossfade 9.9/40/530. card 5 s 0.8/1.9/275.
  edit (4 scenes, 2 windowed) 8.8/42/865. motion 0.65/2.9/150. poster
  0.45/1.0/157. thumbnail 0.57/1.2/157. sheet 10 frames 2.8/8/151 (one
  ffmpeg per frame, expected). glxgears adds about 30 CPU s to a 10 s
  Xvfb record: the app, not demoreel.
  Worst: edit's peak memory grows with scenes. 2-second clips, plain /
  window 80: 2 scenes 0.5/0.8 GB, 6: 0.7/1.5, 12: 1.1/2.5, 24: 1.7/4.6.
  About 170 MB per windowed scene, so an 8 GB machine's cap (4 GB)
  refuses a 24-scene windowed film. One decoder thread per clip input
  saved under 10%: the cost is the single graph holding every scene.
  User decisions 2026-10-30: (1) make the film in pieces, joined without
  re-encoding, so memory stays flat with length; (2) the baseline is
  checked by a separate ./ci.sh --perf, run by hand before a release,
  flagging CPU or peak memory over 1.5x baseline; wall time recorded,
  not judged.
  2026-10-30: the worst is fixed: a film's picture is drawn in pieces.
  24 windowed scenes at 1600x1000: 4.6 GB peak before, 1.13 GB after, and 6
  scenes also 1.13 GB. CPU about 15% more (107 s to 123 s, load about 10),
  from drawing a crossfade's frames a second time. Compared with the old
  code at 10, 24, 30, 60 and 29.97 frames a second: same frame counts, every
  frame 38 dB or better, same sound. Why memory grew with scenes is not
  established; only that it stops growing in pieces, and that one decoder
  thread per clip did not explain it.
  Still open: the baseline file and ./ci.sh --perf, as decided above. Its
  figures must be taken again, since edit's have changed.
  2026-10-30: the baseline is docs/perf-baseline.tsv, made by ./ci.sh
  --perf-baseline; ./ci.sh --perf compares against it, as decided above. The
  inputs are now made by ffmpeg (testsrc2, 1600x1000 at 30/s, 20 s), so the
  figures do not rest on what glxgears drew, and record and shot use xterm.
  Taken at load below 10 at the start, with other sessions' builds running.
  CPU s and peak MB agree with the first measurements where the case is the
  same: trim 13.8/352, caption 16.0/353, join 38.6/526, motion 3.0/149. edit
  is 42.9/852, and 24 windowed scenes 121/808. Peak is lower than the 1.13 GB
  above because the input differs. Peak MB is the largest single process (read
  from wait4, the figure GNU time prints). GNU time on card gave 248-283 MB
  against the baseline's 261.
  card is the noisy row: its CPU s was 2.4, 3.5 and 3.0 in three --perf
  measurements, and it was flagged once at 3.5, so its limit of 3.5 is near
  what other work can cause. The cause of that spread is not established. The
  over-limit message says to run --perf again first; a second run passed.
  **Layman:** Know how fast and how memory-hungry demoreel is today, and fix the slowest parts before 1.0.
  Kind: perf.
  Source: user-request-2026-10-16.

- ✅ [DEMO-0263] **Count the steps for the common command-line tasks, cut the ones that can go, and check every feature is easy to find from --help.**
  List the common tasks (record an app, trim, caption, join, make a
  poster), write down the shortest command for each and how many
  options it needs, and remove any step a sensible default could do.
  Check each command and option is reachable from `demoreel --help` in
  one step. The counts are the baseline later versions compare against.
  2026-10-30: the counts are in docs/cli-steps.md. User decisions the
  same day: -o is optional on every finishing command, card lasts 3
  seconds unless told, and sheet with neither --every nor --at takes 12
  frames spread evenly. poster and thumbnail keep -t, since their frame
  is what gets published. No review-contract on README's change: the
  user was asked and said none. Every command is in --help and every
  option in COMMAND --help. An edit script's words are not, so edit
  --help now says where they are listed. Limit: two runs started in the
  same second from one input, by the same stem, can still pick one
  default name, since the check for a taken name is not atomic.
  **Layman:** Recording and finishing a video takes as few commands and options as possible, and every feature can be found in the help.
  Kind: ux.
  Source: user-request-2026-10-16.

- ✅ [DEMO-0094] **Run a full security pass before 1.0 and fix what it finds.**
  Everything since the last security look: the stop verdict, translations,
  packages and the window. Run `check-code` with its security tools
  (bandit, semgrep, gitleaks), zizmor over the workflow, and a
  `review-code` lane briefed on SECURITY.md's trust boundaries. Fix every
  verified finding. Bring SECURITY.md up to date, including the
  supported-versions line, which changes at 1.0.
  2026-10-30, in progress. check-code ran clean beyond calibrated rules.
  review-code ran; its reports and the findings ledger are kept outside
  this public repository until the fixes land (user, 2026-10-30), then
  go to docs/reviews/review-code-2026-10-30/. Subjects closed: the
  display lock, and how a run starts, fails and ends. Subjects left, one
  worktree each: output paths, untrusted text and media, the release
  chain and completions, the gate's own weak checks, then SECURITY.md in
  full. User rulings, 2026-10-30: edit scripts, media, fonts and file
  names are untrusted; a --steps file is as trusted as the command, with
  a key-name check; the lock checks are added rather than the claim
  narrowed.
  2026-10-31: subject closed: output paths. A run's name, every written
  path and part file, retakes, and the gate refusing root. Left:
  untrusted text and media, the release chain and completions, the
  gate's own weak checks, then SECURITY.md in full.
  2026-10-31: subject closed: untrusted text and media. Messages,
  catalogs, measurements, input formats and a film's limits. Left: the
  release chain and completions, the gate's own weak checks, then
  SECURITY.md in full.
  2026-10-31: subject closed: the release chain and completions. Left:
  the gate's own weak checks, then SECURITY.md in full.
  2026-10-31: the gate's own weak checks are closed (e8736ef to
  d87f531): a failed measurement or a wrong-reason refusal now fails its
  check; the gate's teardown signals only what it still runs and only
  its own runs; skipped parts are counted on its last line. Left for the
  sweep: failed shots in the gate still leave folders in the real state
  directory, and the last line reads "1 parts".
  2026-10-31: every finding of the review has an outcome and the sweep
  has run. Reports and ledger: docs/reviews/review-code-2026-10-30/.
  Proven by 1ff75a9: full push gate and GitHub CI both passed; the real
  Flatpak step skipped because GIMP was open. Left as their own items:
  DEMO-0292 (the next real release must prove the release workflow),
  DEMO-0293, DEMO-0294, DEMO-0295 to DEMO-0298.
  **Layman:** Before calling it finished, have the code checked end to end for security holes and fix any found.
  Kind: audit-fix.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0095] **Audit the whole project once before 1.0 and fix what it finds.**
  One pass per question, each by the skill that owns it: `review-code`
  for defects, `review-tests` for whether the gate tests what it claims,
  `verify-instructions` running README and every quick-start page,
  `review-ledger` for whether ROADMAP and CHANGELOG are true, and
  `check-dependencies` for the pins. Fix every verified finding before
  cutting 1.0.
  2026-11-04 run. check-dependencies: no advisories; every action
  current; ruff 0.17.1 against 0.17.3 (a bump changes the parity image's
  tag). review-ledger over v0.9.0..HEAD: fixed in d5c10b5.
  verify-instructions in clean ubuntu:24.04 and tumbleweed: everything
  ran with xterm; Kate 23.08 forks (DEMO-0351); README's trim example
  cut past the quick start's 20 s demo.mp4 (fixed); README documents
  shot --region, thumbnail and sheet, which the 0.9.0 package it tells
  you to install refuses, until the next release. review-code (since
  d5d079d, user's choice 2026-11-04) and review-tests: security items
  and the proven HIGHs fixed (6d93590, d3c2856 and the gate commits
  after); the rest filed as DEMO-0352 to DEMO-0359. Records kept
  privately in ~/.local/share/demoreel-private-reviews/, as the
  repository is public.
  2026-11-05: every verified finding is fixed. DEMO-0352 to DEMO-0357 and
  DEMO-0359 are done; DEMO-0358 (gate speed) carries on alone, as a cost
  and not a defect. One reasoned, unverified lane 1 item is left by
  judgement, its reason in the private record.
  **Layman:** Before calling it finished, check that the code, tests, docs and records all hold up, and fix anything that doesn't.
  Kind: audit-fix.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0194] **On Mageia, demoreel check gives Fedora's ffmpeg advice.**
  Measured 2026-10-13 in a clean mageia:10 container with the 0.9.0
  package installed: check exits 1 and says "sudo dnf swap ffmpeg-free
  ffmpeg --allowerasing". Mageia has no ffmpeg-free; its libx264 build
  is in the tainted repositories. x264_advice reads the package manager,
  dnf, and so takes Mageia for Fedora. It needs to tell them apart from
  /etc/os-release and name Mageia's own route, a new message in every
  po/ catalog. Mageia 10 is an OBS target (DEMO-0068 section 4.7);
  packaging/obs/targets expects only the "no libx264" line there until
  this is fixed, and then should expect the new advice.
  Resolved 2026-10-14 by 34f1f94 (DEMO-0199), which is this item's fix:
  check gives Mageia its tainted repositories, and packaging/obs/targets'
  Mageia line expects the new advice. Found open after the fact; nothing
  more to do.
  **Layman:** On Mageia, the setup check suggests a fix that only works on Fedora.
  Kind: fix.
  Source: in-session-2026-10-13.

- ✅ [DEMO-0277] **Time each gate step, then speed up the slowest ones.**
  The user asked to speed up ./ci.sh. step() prints a heading
  but no time, so no log says where the time goes. First make each
  step print its elapsed seconds and have ./ci.sh --summary list the
  slowest, then run the gate once and show the user that list before
  cutting anything. Some slow steps are there on purpose: the Ubuntu
  rerun catches failures only GitHub's older packages show, and
  --packages installs each package in a clean container per distro.
  Measure with load below 10, as DEMO-0252 does.
  Timing shipped in bd6abb5. First full run, load under 3: 155 steps,
  about 15.5 min. Ubuntu rerun 283s, packages 261s, "translation:
  stdout and exit status do not move" 79s, finishing batch 68s; no other
  step over 18s. During the DEMO-0213 push the packages step took about
  45 min: Fedora's mirror sent about 30 KB/s, and every run downloads
  fresh.

  User decision 2026-10-16: build all four, none drops a check.
  1. Start the Ubuntu rerun in the background before the packages step;
     its step waits for it. cleanup must stop its container (podman rm
     -f by name) when an earlier step fails.
  2. Keep downloads between runs: per-distro dir under
     ${XDG_CACHE_HOME:-~/.cache}/demoreel-ci, mounted at the package
     cache (apt archives, /var/cache/libdnf5, zypp/packages,
     pacman/pkg). Remove Debian's docker-clean, dnf keepcache=True with
     metadata always refreshed, zypper --keep-packages. Prune files
     unused for 30 days. /home has room.
  3. The translation step's time is mostly same_stdout: a 1 s recording
     plus a failing trim in each of 16 languages, serially. Parallel
     recordings collide with DEMO-0120's warning (timed checks flake
     under load), so measure: each language needs its own -n and
     directory, and run the changed gate repeatedly.
  4. Rebuild the Ubuntu image (./ci.sh --parity-build): 14 days old.
  2026-10-19: speed-ups 1 and 2 shipped (f7907d7, a414509). Full gate,
  steps summed: 1188s at bd6abb5, 905s after both. Ubuntu leg now
  waits 166s after the packages step instead of taking 283s alone.
  Packages: 261s before; --packages alone 168s cold, 111s warm, on a
  fast-mirror day. Cache: about 1.2 GB under ~/.cache/demoreel-ci.
  Next: 4 (./ci.sh --parity-build; the image was 16 days old on
  2026-10-19), then 3 (translation step).
  2026-10-19: speed-ups 4 and 3 shipped. 4: Ubuntu image rebuilt
  (localhost/demoreel-ci:8f0fcb5162b8); the gate then passed, 769s
  start to end, load up to 10. 3 (5c03ff7): same_stdout runs the
  committed languages four at a time, each in its own directory under
  its own -n. All 16 languages back to back: 48s before, 14s after.
  Translation step 82.6s before; 49.1s and 47.1s after, load under 10.
  Gate start to end 669s on the passing run. One run at load 29 failed
  in the Ubuntu leg's zsh completion (timeout 20), not this change.
  **Layman:** The checks that run before every push take too long; first measure which parts are slow, then fix those.
  Kind: perf.
  Source: user-request-2026-10-16.
  Lanes: ci.

- ✅ [DEMO-0278] **The tab completion step stops the gate without a word when zsh times out.**
  offered() runs zsh under `timeout 20` inside a $(...) pipeline. On
  2026-10-19, at load 29, the Ubuntu leg's log ended at "bash: ... all
  match" with no message: the likely cause is that timeout, failing the
  assignment under set -e. Unverified: the leg's own exit code was not
  kept. Make a timeout name itself (shell and line), and consider a
  longer limit; reproduce under load before changing the number.
  Shipped 2026-10-21. offered() now names a zsh failure on stderr: the
  command line, and either "did not finish in 20 seconds" or the exit
  status. --option-places lets that message through instead of reading
  the timeout as MISSING. Red then green on a copy with the limit at
  0.05s: the step's shape exited 124 silently, now with the message.
  The limit stays 20: load 29 cannot be made on demand, and the next
  such failure will now say whether the timeout was its cause.
  **Layman:** Under heavy machine load one check can fail without saying why, which makes the failure hard to read.
  Kind: fix.
  Source: gate-run-2026-10-19.
  Lanes: ci.

- ✅ [DEMO-0281] **A winit app (egui, Bevy, Alacritty) exits at start under demoreel, because it reads any WAYLAND_DISPLAY as Wayland.**
  winit 0.30 chooses Wayland whenever WAYLAND_DISPLAY is non-empty
  (platform_impl/linux/mod.rs, EventLoop::new) and never falls back
  to X11. NO_WAYLAND is non-empty, so a winit probe panicked with
  NoCompositor before opening a window (measured 2026-10-22). With
  `env WAYLAND_DISPLAY=` on the app's command line it ran on Xvfb.
  An empty value may be the toolkit-neutral fix: winit reads empty as
  unset, and libwayland connects to "$XDG_RUNTIME_DIR/", not wayland-0.
  Measured 2026-10-22 with an empty value: gtk4-demo and kcalc still
  recorded on Xvfb, not the real desktop. Still to measure before the
  change: --gpu with vkcube, a Flatpak, SDL and Electron. It rewrites
  the CLAUDE.md WAYLAND_DISPLAY trap, README's verified fact and
  gpu-backend.md, so rule 14's trigger fires.
  2026-10-22: NO_WAYLAND is now "", and main() removes an inherited
  WAYLAND_SOCKET from every process demoreel starts. The rule change was
  gated first (docs/reviews/claude-md-loop-log.md rows 7-9,
  readme-loop-log.md rows 25-27). Red then green: a winit probe now
  starts and takes a key on Xvfb and --gpu; `env WAYLAND_SOCKET=3
  demoreel record --gpu -- vkcube` now records. ci.sh checks the app
  gets an empty WAYLAND_DISPLAY and no WAYLAND_SOCKET.
  --nosocket=wayland stays as a spare guard (user, 2026-10-22).
  **Layman:** Apps built with Rust's common window library cannot be recorded at all unless the caller works around it.
  Kind: fix.
  Source: in-session-2026-10-22 DEMO-0206.
  Lanes: display.

- ✅ [DEMO-0283] **A Chromium Flatpak (Brave) exits at start under demoreel, even with README's three Flatpak flags.**
  Measured 2026-10-22: `flatpak run --socket=x11 --nosocket=wayland
  --filesystem=/tmp/.X11-unix com.brave.Browser` exits 1 with "Failed
  to initialize Wayland platform", under demoreel's made-up
  WAYLAND_DISPLAY and under an empty one alike. Adding
  `--ozone-platform=x11` to Brave's own arguments made it record.
  Chromium's ozone picks Wayland itself and does not fall back. Find
  what makes it pick Wayland (the Flatpak's wrapper, XDG_SESSION_TYPE,
  or its own default), whether a toolkit-neutral setting covers it,
  and otherwise say in README that a Chromium or Electron app needs
  --ozone-platform=x11. Electron natively is untested: none installed.
  2026-10-22, 55425ee: the cause is XDG_SESSION_TYPE=wayland, inherited
  from the user's session; Chromium's ozone reads it and picks Wayland.
  demoreel now gives the app XDG_SESSION_TYPE=x11, true of the private
  display on both backends. A plain `flatpak run com.brave.Browser`
  records on Xvfb and --gpu (frames checked). No README recipe needed.
  Electron natively is still untested: none installed.
  **Layman:** Browsers and Electron apps installed as Flatpaks cannot be recorded with the documented command.
  Kind: fix.
  Source: in-session-2026-10-22 DEMO-0281.
  Lanes: display.

- ✅ [DEMO-0284] **The Flatpak flags warning says a missing flag can send the app to the real compositor, which DEMO-0281 made untrue.**
  warn_if_flatpak_underflagged prints "A missing one can send it to
  your real compositor instead". With WAYLAND_DISPLAY empty, a Flatpak
  gets no Wayland socket, with or without --nosocket=wayland (measured
  2026-10-22). A missing --socket=x11 or --filesystem leaves the app
  unable to reach the private screen instead. Reword the message and
  its docstring, then ./ci.sh --pot and --add-message for every
  language. The user kept the flag itself (2026-10-22).
  2026-10-22, b85b743: wider than filed. A plain `flatpak run` records
  (finbreak, PeaZip, VICE, no flags), so the warning is removed rather
  than reworded, by the user's decision; README keeps the three flags as
  the fallback. Open until the review-contract gate on README.md and
  CLAUDE.md, batched with DEMO-0283, converges.
  2026-10-22: no review-contract gate after all. The user ruled the
  change a clarification of how a Flatpak is recorded, not a change to
  README's or CLAUDE.md's purpose. b85b743's "gate owed" lines are
  superseded by this ruling.
  **Layman:** A warning about Flatpak flags overstates the risk now, and its translations need the same fix.
  Kind: fix.
  Source: in-session-2026-10-22 DEMO-0281 review.

- ✅ [DEMO-0351] **README's first example, `demoreel record -- kate`, fails on Ubuntu 24.04, whose Kate forks into the background.**
  Measured 2026-11-04 by verify-instructions in a clean ubuntu:24.04
  container, as a normal user: Kate 23.08.5's first process exits 0
  at once and a child carries on (ppid 1) and draws its window.
  demoreel then says "the app exited immediately (status 0)" and blames
  a single-instance app. Same on 0.9.0's .deb and on main. Kate 26.08.2
  (Tumbleweed, this machine) stays in the foreground and records.
  Recommended fix: when the app exits 0 and a process it started is
  still alive, keep waiting for a window up to --settle, as demoreel
  already tracks those processes for teardown. That stays app-agnostic.
  No per-app flag. Then the message names forking as a cause too.
  2026-11-04: 6da4465. wait_for_window waits while the app's group has a
  member; a gate step records sh -c 'sleep 0.5; xclock & exit 0' and
  checks `-- true` is still told at once.
  **Layman:** On Ubuntu 24.04 the very first example in the README fails, because that version of Kate hands itself to a background copy and demoreel thinks it closed.
  Kind: fix.
  Source: review-fix-2026-11-04 DEMO-0095.

- ✅ [DEMO-0352] **Ctrl+C while shot or check starts a display can leave Xvfb running.**
  review-code 2026-11-04 lane 1 (MEDIUM): main's signals_held holds
  SIGTERM and SIGHUP while a display starts, not SIGINT, so a Ctrl+C
  in that window raises KeyboardInterrupt before the display is handed
  to its owner. Reasoned, not run. Full text:
  ~/.local/share/demoreel-private-reviews/review-code-2026-11-04/
  lane-01-record-primitives.md.
  2026-11-04: 9e03910. SIGINT goes through _exit_on_signal; the gate
  sends Ctrl+C to shot and check while Xvfb starts.
  **Layman:** Pressing Ctrl+C at the wrong moment can leave a hidden screen running in the background.
  Kind: fix.
  Source: review-fix-2026-11-04 DEMO-0095.

- ✅ [DEMO-0353] **A part that cannot be made when finishing a recording hides the whole take in an unnamed part.**
  review-code 2026-11-04 lane 1 (MEDIUM): finish_part calls
  new_part(output) outside its try; a die there leaves the take in the
  run's part with no message naming it. Same private record, lane 1.
  2026-11-04: f4f6f10. finish_part catches new_part's refusal like a
  failed copy: the log gets the reason, the message names the kept part.
  **Layman:** In a rare failure the finished recording could end up in a hidden file nobody is told about.
  Kind: fix.
  Source: review-fix-2026-11-04 DEMO-0095.

- ✅ [DEMO-0354] **A placed text's fit check ignores the ink's offset, descenders and leading spaces.**
  review-code 2026-11-04 lane 3 (MEDIUM, reasoned, not measured):
  check_texts' x,y fit uses text_size's box from its origin, not the
  drawn ink. Measure first: draw a line with descenders and a leading
  space at the edge and read the frame. Private record, lane 3.
  Measured 2026-11-04 on a 1600x1000 card, size 5. Descenders: refuted.
  "gap" at x 50 y 97 inks rows 945-981, inside the frame. Leading
  spaces: confirmed. " Hi" at x 97 inks columns 1568-1595 where "Hi"
  inks 1531-1572. " Hi" (12 spaces) at x 98 is accepted, and no ink
  lands in the frame at all. text_size measures the ink box; the
  placement centres drawtext's text_w, which counts the spaces.
  Recommended fix: measure the advance width too, for a placed text
  whose ends are spaces only (the common case stays one ffmpeg call).
  For example, measure "|"+text+"|" less "||". Stripping the spaces
  instead would change what a band around the text covers.
  2026-11-04: 4b6f339 measures a placed text with spaces at its ends
  between two bars (advance_width); fin_s99 refuses " Hi" at x 95 and
  draws "Hi" there.
  **Layman:** A text placed near the edge of the frame might be let through when part of it would fall outside.
  Kind: fix.
  Source: review-fix-2026-11-04 DEMO-0095.

- ✅ [DEMO-0355] **Several gate checks pass without showing they reached the case they test.**
  review-tests 2026-11-04, dimension 1. Each needs a control or a
  sharper assertion: hold and drag never show the stop cut
  them short; odd-named inputs are copies of one file; the memory-cap
  stand-in fails on its first read; join and card compared on length
  only; a ±0.15 s tolerance passes a film one frame short at 10 fps;
  V.mp4 and M.m4a never checked for the private tag. Locations and
  fix shapes: ~/.local/share/demoreel-private-reviews/
  review-tests-2026-11-04/message-2.md § 3.
  2026-11-04: 215ca96 closes all six. Proven by mutants: the sound join
  without its cap passed the old memory-cap check and fails the new one;
  hold and drag that ignore a stop fail the new timing.
  **Layman:** Some automatic checks could pass even if what they test broke, because they never confirm they actually got there.
  Kind: test.
  Source: review-fix-2026-11-04 DEMO-0095.

- ✅ [DEMO-0356] **The gate's package cache is shared by every gate run with no lock, and the tarball is hashed after root build containers could write it.**
  review-tests 2026-11-04 (dimension 6, MEDIUM) and review-code
  2026-11-04 lane 5 (MEDIUM). Hash the tarball and PKGBUILD before any
  container mounts them, and give each gate run its own cache folder
  or a lock. Private records name the lines.
  2026-11-05: 9dddea2. DEMO-0068 § 4.4 amended first. A build container
  rewriting PKGBUILD fails the new gate and passed the old one; the cache
  lock was seen held while a run's containers ran.
  **Layman:** Two checks running at once could trip over each other's package files.
  Kind: test.
  Source: review-fix-2026-11-04 DEMO-0095.

- ✅ [DEMO-0357] **A failing --gpu try_case in the gate leaks its Xvfb past every sweep.**
  review-code 2026-11-04 lane 7 and review-tests 2026-11-04 R2
  (MEDIUM): try_case's failure path does not end the display it
  started, and under load the case can pass falsely too.
  2026-11-04: 9e03910 makes try_case end its run and its servers on
  every way out. Still open: under load the case can pass falsely
  (review-tests R2).
  2026-11-04: the false pass under load is closed: servers() sees the
  stand-in shell before its exec, and the 1.5 s wait is gone.
  **Layman:** When one GPU check fails, it can leave a hidden screen running.
  Kind: test.
  Source: review-fix-2026-11-04 DEMO-0095.

- ✅ [DEMO-0359] **Close the remaining LOW findings of the 2026-11-04 code and test reviews.**
  About 35 LOW and INFO items from review-code 2026-11-04 (all seven
  lanes) and about 30 LOW from review-tests 2026-11-04. Do not
  re-review; fold in directly from
  ~/.local/share/demoreel-private-reviews/ (message-1.md in each).
  Some are security-adjacent, so their text stays out of this public
  roadmap until fixed. The 2026-10-30 run's open lane-1 lows (old
  lines 536, 2556, 2622, 2509, 1145) were not re-mapped either.
  2026-11-04 progress: 7ec6982 (a label's divide by zero) and a39f448
  (thumbnail and sheet clean their folder on a refusal; poster holds
  signals in cleanup; pactl and start_failure decode with
  errors="replace"; a catalog is read to its end). Still open from
  review-code: typed text with surrogates becomes "?"; script_number's
  seconds message for a negative x, y or slice size (needs a new message
  in every catalog); the split note's count should use trn; the box and
  read_file_capped items in lane 3; and three in lanes 1 and 2 whose
  text stays in the private record.
  2026-11-05: the surrogate typing, the flat-window message and
  run_capped's endless line are fixed. The missing-ffprobe traceback was
  not reproduced: finishing_tools() refuses a missing ffprobe first, and
  an unrunnable stand-in did not reach probe's call either; left as is.
  Still open: script_number's message for a negative x, y or size, and the
  split note's trn, both needing new messages in every catalog (do them
  as one batch); the rest of lane 3 and the private lane 1 and 2 items.
  2026-11-05: script_number's negative x, y and size are fixed, with one
  new message drafted in every catalog (drafts, not yet checked with
  Gemini/DeepSeek). The split note's trn is dropped: a split holds 2 to 8
  videos and the catalogs already avoid the plural. Also fixed, found on
  the way: escaped isolates in RTL line numbers. Still open: the private
  lane 1 and 2 items and the rest of review-tests' LOW list.
  2026-11-05, later: lanes 2 and 4 to 7 of review-code are done
  (82489c2, 2bc0221), and most of review-tests' LOW list (b399ae0,
  8112195). One lane 1 item is left by judgement: the review found no
  cheap fix, and its reason is in the private record. Still open from
  review-tests: the sheet's five-tile check (a 2x4 grid holds 5 to 8),
  the stderr-closed refusal (a crash passes too), trim --music alone
  checked by exit status only, nothing showing the Ctrl+C lands during the
  500 clicks, three fixtures that time themselves from a guessed start
  (blank halfway, the tones, --settle), and the dimension-12 speed items.
  2026-11-05: done. The last of review-tests' items landed in fe8db57,
  43e572d, 34e4022 and 3d66973. The speed items moved to DEMO-0358. One
  lane 1 item is left by judgement, its reason in the private record.
  **Layman:** Tidy up the many small issues the two reviews found.
  Kind: review-fix.
  Source: review-fix-2026-11-04 DEMO-0095.

- ✅ [DEMO-0365] **A run leaves behind any process the app started in a session of its own.**
  Measured 2026-11-11: one `record -- flatpak run org.gimp.GIMP` left
  two glycin loaders (`bwrap ... glycin-image-rs`, `glycin-svg`) running
  over a minute after demoreel exited, each in its own session and
  Flatpak scope, so ending the app's process group missed them.
  `flatpak ps` listed both as org.gimp.GIMP, which made the gate skip
  its Flatpak step as "already running" and sessions report GIMP open.
  They kept the run's XAUTHORITY and PULSE_SINK, which no other process
  has. Fix: at teardown, end the caller's processes carrying either.
  2026-11-11: end_strays ends the caller's processes still carrying the
  run's XAUTHORITY or sink name, after the display ends, in record and
  shot. ci.sh's children step gained two setsid sleeps, one ignoring
  SIGTERM; both outlived the run before the fix. A real GIMP Flatpak
  recording left no loaders after it.
  **Layman:** Recording GIMP's Flatpak left two of its image-loading helpers running after demoreel finished, so GIMP looked open when it was not.
  Kind: fix.
  Source: user-report-2026-11-11.

## 1.1.0 — A window for people who want one

demoreel can be used from the command line or from a graphical window. Requested
2026-09-25. This reverses the scope ceiling's "no GUI", so that rule is lifted
first, through the review gate. The command line keeps every other rule: no
prompts, stdout carries only the path, and the same guarantees hold. The window
is a front-end to the same recording engine, not a second one.

- ✅ [DEMO-0085] **Lift "no GUI" from the scope ceiling in CLAUDE.md and README, through the review gate.**
  CLAUDE.md's Scope ceiling and README's What it will never do both name a
  GUI as permanently out of scope. The user asked for one on 2026-09-25.

  Changing that changes what a conformer builds, so rule 14 applies to
  both documents. README goes through `review-contract`, as the design
  contract it is. The rest of the ceiling stays and should be restated
  beside the change: no audio, no config file format, no plugins, no
  per-app profiles, no recording the real screen.

  Nothing else in this version starts before this lands.
  Shipped 2026-11-15: "a GUI" left CLAUDE.md's Scope ceiling and README
  § What it will never do; the rest of both lists stands. No
  review-contract pass: the body asked for one under the old rule 14,
  and the current rule (user, 2026-10-31) gives a README or CLAUDE.md
  edit no automatic review. Nothing about the window is written there
  until its spec (DEMO-0086) exists.
  Release note (2026-12-22): no CHANGELOG entry: a project document; the
  window's own entry is DEMO-0087's.
  **Layman:** Update the project's rules so a graphical window is allowed, and have that change independently reviewed.
  Kind: doc.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0086] **Write the GUI spec, and gate it before anything is built.**
  A spec, through `write-spec` and `review-contract`. It must settle:
  - The toolkit. Tkinter is in the standard library and keeps the tool
    dependency-free, but looks dated and scales poorly. Qt is native on
    this machine's KDE desktop and is a large dependency. GTK 4 is native
    on GNOME. Weigh looks, dependency weight and accessibility. The
      window must run on Windows as well as Linux: it grows into the 2.0.0
      editor, which the user requires on both (2026-11-09). GTK 4's
      Windows support is weak; Qt and Tkinter run on both.
  - Whether the window runs the `demoreel` command as a child process or
    imports the engine. A child process keeps one engine and needs a
    machine-readable progress feed; importing needs the engine to raise
    errors rather than exit.
  - What it exposes, and what stays command-line only.
  - How it offers a Flatpak app without becoming the per-app profile
    registry the ceiling still rules out.
  - Keyboard use, screen readers, large text and the magnifier.
  - Translations, from the 0.4.0 catalogs.
  Decided by the user 2026-11-15: Qt through PySide6. The question was: (Which toolkit should the window use? It sets the
  project's first dependency beyond the standard library, and the spec
  cannot be written or gated without it. Recommendation: Qt through
  PySide6. It has the strongest screen-reader and magnifier support on
  Linux and on Windows, which matters most here; it is native on this
  KDE desktop; and it runs on Windows for the 2.0.0 editor. The cost is
  a large dependency (about 100 MB as a wheel, smaller as distro
  packages). Tkinter keeps demoreel dependency-free but exposes almost
  nothing to screen readers. GTK 4's Windows support is weak.
  2026-11-15)
  2026-11-15: the spec, docs/specs/DEMO-0086-recording-window.md, passed
  review-contract at its cap of two loops (17 findings fixed, none open)
  and is accepted. Ready to build. Loop log:
  docs/reviews/DEMO-0086-recording-window-loop-log.md.
  Shipped 2026-11-15: the spec is written and gated (a27dea3). DEMO-0087
  builds from it next.
  Release note (2026-12-22): no CHANGELOG entry: a project document; the
  window's own entry is DEMO-0087's.
  **Layman:** Decide on paper how the window will look and work before building it.
  Kind: doc.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0087] **Build the window: pick an app, set the options, record, stop, open the result.**
  Choose the app by command or from the installed applications. Set size,
  length or record-until-stopped, the graphics-card mode and the pointer.
  Press Record and see the countdown. Press Stop. Then open the video or
  show it in its folder.

  Errors show the same text the command line prints, translated the same
  way.
  Shipped 2026-11-18 in b9d21d2: `demoreel window` and `record
  --events`, with ci.sh steps for DEMO-0086 INV-1 to INV-14 (INV-15 is
  DEMO-0090's manual check). Scripted steps stay on the command line
  until DEMO-0088. The window steps skip where PySide6 is missing, as on
  GitHub, until DEMO-0091.
  **Layman:** A window where you choose an app, press Record, and get your video.
  Kind: feature.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0088] **Edit scripted actions in the window.**
  A list of steps -- wait, move, click, type, key -- to add, remove,
  reorder and edit, producing the same `-a` actions the command line
  takes. Show the equivalent command so a person can copy it into a
  script. Picking click coordinates on a live preview is a possible later
  step, not part of this item.
  Shipped 2026-11-18 in bd7787c: a steps list with a field for the
  selected step, Add from the examples, Remove, Move up and down. Each
  step is checked by window_step_problem (parse_step, and no line
  break); the copied command shows each as -a, and the run gets them
  through --steps - on standard input (ci.sh step "the window:
  scripted steps").
  **Layman:** Build the list of clicks and key presses for a demo in the window instead of typing them out.
  Kind: feature.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0089] **Run the app command from the window without a shell.**
  The window takes a command as text, so it has to become an argument
  list. Split it with shlex and run it as a list, never with shell=True,
  which is how the command line already runs it. The desktop entry's
  Exec line must quote correctly, and a file-picker path must reach the
  command as one argument, whatever characters it contains.
  Shipped 2026-11-18 in b9d21d2, built with DEMO-0087: every child is an
  argument list from sys.executable, the text field round-trips through
  shlex, and exec_to_argv follows the Desktop Entry Specification (ci.sh
  steps "the window: no shell", "commands survive the text field",
  "desktop entries").
  **Layman:** Whatever you type as the app to record is run as-is, never interpreted in a way that could run something else.
  Kind: security.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0090] **Make the window fully usable by keyboard, screen reader and magnifier.**
  Every control reachable by Tab and working with the keyboard. Every
  control named for a screen reader. Text follows the system font size.
  The layout holds under KWin's magnifier, which the user relies on. Check
  with the keyboard alone, and with Orca.
  Shipped 2026-11-18 in f5a6001. An AT-SPI listener on a private
  display found focus passing through the App command field on its way
  to Stop, and on to Open the video or the error: each control was
  disabled while it held focus. Focus now moves first; ci.sh step "the
  window: focus follows the run" holds it. The same listener heard all
  three announcements, and named every control. The keyboard check by
  hand passed. No Orca check: the user needs no screen reader, and
  asked for normal vision first, with accessibility as an option
  (user, 2026-11-18).
  **Layman:** People who can't use a mouse, use a screen reader, or magnify the screen can all use the window.
  Kind: accessibility.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0091] **Ship a desktop entry and icon, so the window appears in the app menu.**
  A .desktop file and an icon, installed by the 0.9.0 packages and by the
  install from source. The command-line tool installs as before; the menu
  entry opens the window.
  2026-11-18, from DEMO-0087's build: `demoreel window` without PySide6
  names no package yet; it says to install the distribution's PySide6
  package for Python 3. Once this item settles each distro's package
  name, add PySide6 to PACKAGES and route cmd_window's message through
  install_hint (DEMO-0086 § 4.1). This machine has two copies: the
  system's python313-pyside6 6.12.0, shadowed by a pip --user 6.11.0 in
  ~/.local.
  Shipped 2026-11-18 in d325dd9. Menu entry and icon in data/, placed by
  install.sh; PySide6 recommended (user, 2026-11-18); install_hint names
  each distro's PySide6 package. Debian 12 and Ubuntu 22.04 and 24.04
  have no PySide6, so the window cannot run there.
  **Layman:** demoreel shows up in your applications menu with its own icon.
  Kind: package.
  Source: user-request-2026-09-25.

- ✅ [DEMO-0092] **Test the window by recording it with demoreel.**
  The gate runs the window on a private display, which demoreel already
  provides. xdotool presses Record and Stop. The step checks that a
  finished video exists and that a frame of the window itself is not
  flat.
  2026-11-18: shipped in 42aac6c as ci.sh step "the window: recorded by
  demoreel, Record and Stop pressed". Record and Stop are pressed by
  key. Seen failing on a copy whose Stop was not connected.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** The automatic checks open the window on a private screen, press Record, and check a video comes out.
  Kind: test.
  Source: user-request-2026-09-25.

- 🚫 [DEMO-0172] **Check every draft translation with Gemini in Chrome and fix what it finds.**
  User 2026-10-08: use Gemini in Chrome through the Claude extension,
  as the Groundwork project did; its method was asked for the same day.
  Decided by the user the same day: corrections go into po/*.po and
  every catalog stays `draft`. Only a native speaker makes one
  `confirmed` (docs/specs/DEMO-0060 § 4.9; DEMO-0096 stays open).
  Order: after the 0.9.0 packaging design (DEMO-0068).
  Each fix keeps placeholders and code tokens as the English has them;
  the gate's placeholder and code-token checks refuse anything else.
  Method, from Groundwork (2026-10-08), which ran it on its own
  catalogs. One prompt per language, the whole catalog, no chunks.
  Each line is "code | English | draft"; plural forms get their own
  labelled lines. The prompt sets per-language rules (register,
  punctuation) plus shared ones: keep {placeholders} and code tokens
  exactly. It asks for ONLY the changed lines, as "code: new text".
  A local apply step writes nothing if any line changes its
  placeholders, fails to parse, or names an unknown code. For
  right-to-left languages it restores the direction marks Gemini
  drops. Then the full gate, and one commit per language.
  Chrome: clipboard paste failed. Put the prompt in a JS variable,
  compare its SHA-256 with the file's, insert it with
  document.execCommand('insertText') and press Return. Choose
  "3.1 Pro" (Flash-Lite barely checks). Wait outside the page, since
  page-JS waits over about 30 s time out. Read the last
  model-response. Reject a reply showing "Another model was used for
  this response", an empty one, or "Sorry, something went wrong".
  Two failures stop the day. Groundwork's apply script reads Qt .ts
  files, so demoreel needs its own for gettext .po.
  Progress (2026-10-10): tooling ready, nothing sent yet. Scratch
  tool /mnt/Emulators/claude-scratch/demoreel-gemini/pogem.py (outside
  the repo): `parts CODE` writes CODE.partN prompts beside it;
  `apply CODE REPLYFILE` writes nothing unless every line passes
  demoreel's own read_po, _usable and CODE_TOKEN_RE, keeps each
  message's edge spaces, and reads the file back. Tested 2026-10-10: a
  dropped placeholder, an unknown code and an unparseable line each
  wrote nothing; a valid plural change passed the gate's reads,
  complete and placeholders checks.
  Method changes found 2026-10-10. The model menu no longer offers
  "3.1 Pro": it is Auto plus Low, Medium or High; High ("extra
  thorough") was chosen. The box keeps only about 31,800 characters, so
  a whole catalog (about 46,000) is cut off silently; send each part in
  its own new chat. Clipboard paste and a localhost fetch both failed,
  and a local web server was refused by the session's safety check.
  What works: put the part's text into a page variable through the
  JavaScript tool, compare its SHA-256 with the file's
  (sha256sum CODE.partN), then document.execCommand('insertText') into
  `rich-textarea .ql-editor` and press Return. fr.part1 matched its hash
  and was inserted, then cleared unsent.
  Progress (2026-10-10, later): fr done in po/fr.po, uncommitted until
  the gate is green. Gemini proposed 8; applied 5 (13, 28, 96 reworded,
  167, 219), rejected 14 and 15 ("celle-ci" points at the session, not
  the recording) and 156 (join reads several inputs, so the plural
  stays). de part 1 sent and read: nothing to apply (62, 63, 65 wrongly
  lowercased a sentence start; 74 and 136 unchanged). de part 2 not sent.
  New gotchas: a new chat resets the model to Low, so set High each time
  (the menu shows Auto and High both checked; that is right). A reply
  naming "Auth-Cookie" is blocked from the JavaScript tool's output, so
  read the reply with get_page_text. The full gate was red on --gpu for
  a system reason; DEMO-0176 fixes check so that step skips.
  User decision (2026-10-10): finish German and Afrikaans, then stop.
  The other 14 languages wait until after 1.0.0.
  Open (2026-10-11): this item still sits in the 0.4.0 section, though
  the user ruled on 2026-10-10 that the remaining languages wait until
  after 1.0.0. User, 2026-10-11: moved to the 1.1.0 section.
  The user's call; not yet answered.
  Dropped by the user 2026-12-23: DEMO-0096's review did this check another
  way. All 16 languages are marked reviewed.
  **Layman:** A second AI reads each language's messages and points out mistakes, so the drafts are better while they wait for native speakers.
  Kind: ux.
  Source: user-request-2026-10-08.

- ✅ [DEMO-0253] **The recording window opens fast, never freezes while ffmpeg works, and uses almost no CPU when idle.**
  Long work runs outside the window's own thread. Measure start-up
  time, idle CPU and memory against 1.0.0's baselines.
  2026-11-18, from DEMO-0087's build: ci.sh's step "--perf's baseline
  has a figure for every command that does work" exempts `window` until
  this item adds its case to perf_measure and a row to
  docs/perf-baseline.tsv. Remove the exemption then.
  2026-12-02: perf_measure has a window case (its own Xvfb; wall is
  start-up, CPU and peak take in 10 s idle), and the baseline step no
  longer exempts window. Quiet machine, ffmpeg 9.1: start-up 0.27 s,
  CPU 0.33 s, peak 92 MB. A recording runs as a QProcess and the app
  list is read on its own thread, so ffmpeg's work never holds the
  window. Every other --perf row held within a few percent of the
  9.0.2 baseline.
  Release note (2026-12-22): no CHANGELOG entry: the window is not in a
  release yet, so nothing changed for a user.
  **Layman:** The window always answers a click straight away, even while a recording or a film is being made.
  Kind: perf.
  Source: user-request-2026-10-16.

- ✅ [DEMO-0264] **The recording window: count the clicks for each common task, check the menus flow, and every option is easy to find.**
  Record a common task in the fewest clicks; set a target count per
  task and meet it. Menus follow the order a user works in. Every
  feature can be found within two steps, or by searching for it.
  2026-12-22: recording an installed application and opening its video
  takes four clicks, from six; adding a step two, from three; recording
  the same app again one, as before. DEMO-0086 INV-16 holds the counts.
  Not tried with a real screen reader.
  **Layman:** Recording from the window takes as few clicks as possible, and nothing is hidden in a menu nobody would look in.
  Kind: ux.
  Source: user-request-2026-10-16.

- ✅ [DEMO-0276] **Send a suggestion or report a problem in one click, by email or as a GitHub issue.**
  Two choices, as for the usage log (DEMO-0274), and no Google Analytics
  route: a suggestion or a problem needs words from the user, and a way
  to answer them. Email opens a new message in the user's own mail
  program; GitHub opens a new issue with the right template. Both come
  filled in with demoreel's version and the system, and, for a problem,
  the last error, which the user can read and delete before sending.
  Nothing is sent until the user presses send. Email shows their address
  and GitHub their username: say so beside each button.
  User, 2026-12-23: email goes to ant.schemel@gmail.com, an address they
  chose for this and are content to have public. DEMO-0274 can reuse the
  two buttons.
  2026-12-23: the GitHub half is built: a button in the window, and one
  beside a failed run's error. The email half waits for the address.
  2026-12-23: the email half is built (0f46477): "Continue by email" beside
  "Continue on GitHub", and the dialog says who sees what by each. The
  link was handed to a stand-in mail program, not to a real one.
  **Layman:** A button lets the user send us an idea or a problem, through their own email or GitHub, with the details already filled in.
  Kind: feature.
  Source: user-request-2026-10-16.

- ✅ [DEMO-0369] **ci.sh refuses an option it does not know, instead of running the full gate.**
  `./ci.sh --help` (measured 2026-11-28) printed no help and started
  the full gate, recordings included. An unknown or mistyped mode
  should name the modes and exit non-zero, so a slip costs nothing.
  An unknown first argument now names the modes and exits 2 before
  any step. The list is read from ci.sh's own dispatch lines. Gate
  step "an unknown mode is refused, naming the modes, before any step
  runs" holds it.
  Release note (2026-12-22): no CHANGELOG entry: the project's own
  checks only.
  **Layman:** Mistyping a check command no longer starts the whole slow check by accident.
  Kind: fix.
  Source: found-2026-11-28.

- ✅ [DEMO-0370] **demoreel works on ffmpeg 9.1: record --audio starts, and a card's reveal makes its film.**
  ffmpeg 9.1 (Packman, installed 2026-12-01) made -thread_queue_size
  an output option alone. Every record --audio run failed before
  recording: "cannot be applied to input url". The gate's --audio step
  caught it. input_queue passes the option only where ffmpeg's help
  says it applies to the demuxer, as 6.1.1's does.
  Also on 9.1: fade fails a film on a frame whose size changed, so
  every card with reveal failed; reveal_filters now fades before it
  scales. And the ring under a zoom reads 14.1 below the grey in blue
  (26.8 on 6.1.1, same place and shape), so INV-5's threshold in
  DEMO-0286 went from 15 to 10; with no ring the probe reads the grey
  exactly.
  **Layman:** Recording an app with its sound works again after this week's ffmpeg update.
  Kind: fix.
  Source: gate-failure-2026-12-02.

- ✅ [DEMO-0362] **A third translation state, reviewed, between draft and confirmed.**
  Decided by the user 2026-11-09: a language that has been through
  DEMO-0096's thorough review is labelled reviewed, not draft and not
  confirmed. An AI pass never confirms a translation (user ruling
  2026-11-05), so confirmed stays for a native speaker.

  Touches the X-Demoreel-Review header values, the closing --help line
  (a reviewed language says it was checked by machine, not yet by a
  native speaker), README § Languages, CONTRIBUTING.md's confirmation
  steps, the gate's catalog checks, and docs/specs/DEMO-0060 § 4.9.
  2026-11-14: shipped. A header of `reviewed <digest>` marks a catalog
  reviewed; the digest is the confirmed one's, so an edit afterwards
  fails the gate. --help ends with "This translation has been checked
  by machine, but not yet by a native speaker." when reviewed catalogs
  and no draft supplied its text; a draft's line wins. The line has
  drafts in all 16 catalogs. Spec DEMO-0060 § 4.3, § 4.9 and INV-16,
  README § Languages, CONTRIBUTING, the manual page and the review
  notes' header follow. No language is reviewed yet: that is DEMO-0096.
  **Layman:** A language that has been checked thoroughly by machine gets its own label, so users can tell it apart from a raw draft.
  Kind: feature.
  Source: user-request-2026-11-09.

- ✅ [DEMO-0096] **Thoroughly review each draft translation, since no native speakers are available.**
  Changed by the user 2026-11-09: no native speakers are available, so
  each draft is thoroughly reviewed instead. It replaces the 2026-09-25
  decision (a draft until a native speaker confirms it). A native speaker
  can still confirm a language later; confirmed stays theirs alone.

  Thorough, per language, in this order:
  1. `~/.claude/tools/translate-review --lang <Language> po/<code>.po`
     (under cc-job). It checks placeholders, back-translates each line,
     judges it against the English, and proposes fixes on free models.
     Give it `--rules` with the CLAUDE.md translation traps (a command
     line, flag, path or stdout is never translated) and
     `docs/translation-review-notes.md`'s open questions.
  2. Paste its chrome.txt into Gemini, or DeepSeek for zh_CN, zh_TW, ja
     and ko, and merge the reply with `--second-opinion`.
  3. Read report.md. Apply each accepted fix to po/<code>.po by hand, then run
     `./ci.sh`, whose catalog checks include `msgfmt -c`. The tool never
     writes po/ itself.
  4. Answer the language's open questions in
     docs/translation-review-notes.md, then delete its section.
  5. Mark the language reviewed (DEMO-0362).

  Done when every catalog in po/ is reviewed. Record each language as it
  finishes. It does not hold any release.
  2026-11-15: steps 1 and 3 done for every language as it comes; de, fr, es, nl committed (9c8f659). This session had no Chrome tools, so step 2 used a Claude (Opus) reviewer reading each whole catalogue and judging every free-model proposal instead of Gemini/DeepSeek. It found what the free models missed in every language: register slips (du/tú/je), a capital Sie/Ihre reading as "you", "recording for {time}" worded as a planned length, the keyword ring translated. Per-language answers to the review notes are in the po commits. Nothing is marked reviewed yet, and the notes sections stay until it is.
  Decided by the user 2026-11-15: yes, the Claude read counts as step 2; mark each language reviewed. Edit-script words stay English only where the user types them (a script line or a backticked name); in ordinary prose they are translated. The question was: (Does the Claude whole-catalogue read count as step 2, so each language can be marked "reviewed <digest>" now? Recommendation: yes — it caught more than the free models and reads every line, not only doubtful ones; Gemini/DeepSeek can still be run later on a reviewed language and its fixes applied, which only moves the digest. Otherwise the marks wait for a session with Chrome connected. 2026-11-15)
  2026-11-15, later: all 16 catalogues have both passes (9c8f659,
  42aaa6a, 1dc9038), each with its notes answered in its commit body.
  What is left is steps 4-5 for each language: delete its notes section,
  mark it "reviewed <digest>" (./ci.sh --catalog-digest), update README
  § Languages. That waits on the question above. Things a fluent speaker
  should weigh are listed per language in the reviewers' reports in
  those commits.
  2026-11-15: step 1 now also takes `--forbid po/forbid/<code>.txt`
  (ba18df7: register slips and translated keywords this review found,
  narrowed of words that are also correct text). `--pot po/demoreel.pot`
  adds the template's translator comments, which each .po carries only half of.
  Every catalogue passes --check-only --forbid.
  Shipped 2026-11-15 in 3d620fc: all 16 catalogues marked reviewed with
  their digests; README § Languages and the review notes follow. A later
  Gemini or DeepSeek pass on a language only moves its digest.
  **Layman:** Check every machine-drafted translation thoroughly with AI tools, since no fluent speakers are available.
  Kind: chore.
  Source: user-request-2026-09-25, changed user-request-2026-11-09.
  Blocked-by: DEMO-0362.

- ✅ [DEMO-0488] **demoreel 1.0.0 and earlier crash while a newer demoreel is recording, because of its sound output name.**
  Seen 2026-12-22: 1.0.0's sweep_sinks reads the number after
  "demoreel-<uid>-" as a pid. e04b38d (DEMO-0411) put the pid namespace
  there, and 4026531836 does not fit a pid, so os.kill raises
  OverflowError and `record` ends in a traceback before it starts.
  Not released yet: fix it before 1.1.0 is cut.
  Fix: make the namespace start with a letter, demoreel-<uid>-ns<n>-<pid>-
  <token>, which the old pattern does not match, so an old demoreel leaves
  it alone. Amend DEMO-0106's name in sections 4.1, 4.2 and INV-4.
  Test: 1.0.0's pattern does not match a name load_sink makes, seen red
  on the current name first.
  **Layman:** On a computer with both an old and a new demoreel, the old one crashes whenever the new one is recording.
  Kind: fix.
  Source: found-2026-12-22.

- ✅ [DEMO-0489] **At the 1.1.0 release, take out README's paragraph saying the page describes the next version.**
  README § In plain words ends with a paragraph naming what 1.0.0 lacks,
  added 2026-12-22 because main's README describes 1.1.0. It is false from the
  moment 1.1.0 is out: remove it in the release commit.
  The user said yes on 2026-12-24: release 1.1.0 once DEMO-0501 is fixed,
  DEMO-0504's review of the tests is done and the full gate passes. DEMO-0195
  and DEMO-0201 moved to 1.2.0.
  Shipped 2026-12-27 in the release commit of 1.1.0.
  **Layman:** The page tells readers which features are not out yet; that note must go when they are.
  Kind: doc.
  Source: in-session-2026-12-22.

- ✅ [DEMO-0490] **A screen reader says what the recording window found and why it cannot record.**
  Orca 48 run in a container over a whole recording: every control was
  named, but the search never said which application it had found, nor that
  none matched, and a refused step gave no reason. Each is now its field's
  accessible description, said once typing pauses, and the two lists are
  named.
  Shipped in 77e6a6c and b2f64b9. Heard with Orca 48: the application found, no
  match, and a refused step once typing pauses.
  **Layman:** Someone using a screen reader now hears which application the search picked and what is wrong with a step, instead of silence.
  Kind: accessibility.
  Source: in-session-2026-12-23 Orca trial.

- ✅ [DEMO-0491] **trim and edit fail when a cut lands in a pause between a clip's frames.**
  Album_Builder: trim --from 0.72 on a demoreel recording with a gap from
  0.700 to 0.833 s: "frames made: 296; frames planned: 299". Rebuilt from
  its timings with the same figures. -ss drops the frame on screen at the
  cut, and PTS-STARTPTS then moves all after it forward. A short cut did not
  fail and showed the wrong picture. Fix: a clip that is not steady is asked
  when the frame shown at its start began, is read from there, and keeps its
  file's times. Every frame compared with the source over 20 cuts, .mp4 and
  .mkv, with speed; gate check fin_s113, red on the old code.
  2026-12-23: review found the lookup missed a pause that ends on a keyframe
  (ffprobe seeks by decode time); it now asks again from further back. The end
  of a cut could also come out a frame short; fixed. 60 random cuts: 26 wrong
  before, 4 after, each a one-frame rounding tie in an .mkv cut outside a pause.
  Shipped in cde7fa2, pushed at 880ceaa; full gate and GitHub run 51331351555
  passed.
  **Layman:** Trimming a recording made on a busy computer could fail, or leave the picture running ahead of the sound.
  Kind: fix.
  Source: album-builder-2026-12-23.

- ✅ [DEMO-0492] **A clip whose sound outlasts its picture cannot be cut.**
  A 10.93 s picture with 12 s of sound: trim --from 1 says "frames made:
  298; frames planned: 330". The length comes from the container, not the
  picture. No demoreel recording is known to have this shape; other
  programs' files can. Decide: hold the last frame, or end with the picture.
  Decided 2026-12-23: hold the last picture, as a player does. Built on branch
  split (11ac21d, d7790b8); its gate is queued. 0.02 s more sound than picture
  was enough to fail a cut.
  Shipped in 11ac21d and d7790b8; full gate and GitHub run 51338667815
  passed.
  **Layman:** Trimming a video whose sound runs longer than its picture fails instead of holding the last picture.
  Kind: fix.
  Source: found-2026-12-23 DEMO-0491.

- 🚫 [DEMO-0493] **A split scene plays a clip with pauses by frame count, so its timing drifts.**
  split_graph times each slice's frames by their number (settb, setpts=N),
  which pairs steady clips exactly. A clip with pauses loses them, evened
  out over the clip. The film's length is right. Fix idea: give a slice that
  is not steady an fps filter on its file's times first, as DEMO-0491 does.
  Not a defect: frame N beside frame N is the split scene's contract
  (DEMO-0285 INV-1, README, ci.sh "a split scene is frame for frame"), so a
  difference seen is one the videos hold. Filed 2026-12-23 without reading it.
  **Layman:** In a side-by-side scene, a recording made on a busy computer plays its pauses too fast.
  Kind: fix.
  Source: found-2026-12-23 DEMO-0491.

- ✅ [DEMO-0494] **The gate fails when another program's burst of work makes vkcube stutter.**
  Gate 4 of 2026-12-23 stopped at the --gpu step: 39% new frames, on a machine
  at load 64 on 12 cores. Ten repeats on the old and new code were all smooth.
  The card's load is read once, before the recording, so a burst after it is
  missed. The step now records again on a note, up to 3 times.
  Shipped in 880ceaa, with DEMO-0491. The gate that passed met a card at 99%
  and skipped this half, as DEMO-0366 allows; the retry was proved by hand.
  **Layman:** The project's own checks no longer fail because another program was briefly busy.
  Kind: test.
  Source: found-2026-12-23 gate 4.

- ✅ [DEMO-0495] **poster, thumbnail and sheet show the picture after a pause, not the one on screen.**
  A clip red to 0.67 s, paused, then blue from 1.67 s: poster -t 0.7 gives
  blue. grab_frame seeks to the time asked, and a seek lands on the next frame.
  DEMO-0491 fixed the same in a cut. Fix: seek from pause_seek's frame.
  Built on branch split (d7790b8); its gate is queued.
  Shipped in d7790b8; full gate and GitHub run 51338667815 passed.
  **Layman:** A still taken from a moment where the recording had paused now shows what was on screen then.
  Kind: fix.
  Source: found-2026-12-23 DEMO-0492.

- ✅ [DEMO-0496] **The gate's --gpu steps fail when another project keeps the graphics card busy.**
  2026-12-23: with the card 99% busy elsewhere, the step "a run finishes
  only what it recorded" failed: the private display did not answer
  `xdotool search` within 10 s. The same run took 10 to 25 s with the card
  busy and 4 s once it was less so, on old and new code alike, and gave the
  right answer in all 16 repeats. DEMO-0494 fixed the same cause in one
  other step. A fix should cover every --gpu step: run one again where the
  display stopped answering and the card is busy, and still fail where it
  is not.
  2026-12-23: shipped in 8021e8b. gpu_run in ci.sh makes a stalled --gpu
  run again, up to three tries, only while the card is 90% busy or more. It
  covers the vkcube, XDG_RUNTIME_DIR, blank-run, first-error and cookie steps.
  On a free card the run still fails at once. A slow vkcube run on a busy card
  counts as skipped.
  **Layman:** demoreel's own checks can fail just because another program is using the graphics card. They should notice that and try again.
  Kind: test.
  Source: found-2026-12-23.

- ✅ [DEMO-0497] **After 1.1.0 is published, record clips for the website's "What's new" video.**
  Three to six clips of 4 to 10 seconds from the published 1.1.0: the window,
  and edit's zoom, placed text, click rings, drawn backgrounds and split. They
  go in /mnt/Games/Trailers/incoming/demoreel-whats-new/ with a notes.md. The
  brief is ~/.local/share/claude-handoff/whats-new-videos-brief-2026-12-23.md.
  Check the site's demoreel pictures at the same time, then message
  ants-projects-hub-website.
  **Layman:** The website gets a short video of what is new in demoreel, so it needs clips of the new features.
  Kind: marketing.
  Source: peer-request-2026-12-23 ants-projects-hub-website.
  Priority: 3 — Asked for by the website; it waits for the release.

- ✅ [DEMO-0498] **The worst findings of the whole-code review are fixed.**
  Forked apps, big takes, a second Ctrl+C, a full disk, a hung stop, stills
  from uneven frames, turned clips, the 22.04 package, Python 3.14's colours,
  quoted type steps, short fades, slowed clips, names starting with ~, the
  pre-push hook, tag and sums checks.
  Built in a375d7a. It ships once the full gate passes.
  The full gate passed on 2026-12-24, and GitHub CI passed on abfa5f5.
  **Layman:** Recordings are no longer cut short or lost at the end, and stills and phone videos come out right.
  Kind: fix.
  Source: review-code-2026-12-23.
  Priority: 1 — It loses recordings and shows wrong pictures, so 1.1.0 should not ship without it.

- ✅ [DEMO-0501] **The window tells the user why it cannot record, and keeps the keyboard focus.**
  A folder check stuck on a hung mount leaves Record off with no reason, and a
  "not a folder" answer outlives its cause. The default folder is checked
  before the window shows. Move buttons send the focus away. A report that is
  too long is only said in a label. English locales miss Name[en_GB].
  Decided by the user on 2026-12-24: the list of apps leaves out terminal
  programs, an app starts in the folder its menu entry names, and this item is
  fixed before 1.1.0.
  Shipped 2026-12-27 in 461b766. Not tried: a mount that never answers, and
  Orca on a report that is too long.
  **Layman:** The window explains itself when it is stuck, and does not jump the keyboard elsewhere.
  Kind: fix.
  Source: review-code-2026-12-23.
  Priority: 2 — The window is what 1.1.0 is for, and these leave someone stuck in it.

- ✅ [DEMO-0504] **The checks are reviewed before 1.1.0.**
  Not covered by the code review: ci.sh's checks, the translations' text, the
  documents and .github/dependabot.yml. Decided by the user on 2026-12-24: review-tests runs before 1.1.0, and
  review-readability after it, as an item of its own.
  Shipped 2026-12-27. The checks had a full review on 2026-12-06, so this one
  read only those changed since, in five lanes. It found two serious gaps:
  the check on stopping a run while ffmpeg is slow no longer tested that, and
  the check that a film is encoded once missed the likeliest way to encode it
  twice. Both are fixed, with most of the middling ones. DEMO-0532 holds the
  rest.
  **Layman:** A review of whether our own tests are honest, before the release that relies on them.
  Kind: test.
  Source: review-code-2026-12-23.
  Priority: 2 — The release relies on them, and checks had changed since their review of 2026-12-06.

- ✅ [DEMO-0500] **Films and stills handle the edge cases the review found.**
  A clip from a file of uneven frames starts on the average rate's frame, and
  a long pause before stored-ahead frames is misread. Non-square pixels are
  stretched. A held clip can plan a frame too many at another rate. Slices are
  compared by a length that includes sound. "from" at the file's end fails in
  ffmpeg. A slow GIF pops in on reveal. Music in .mkv may not repeat, and loud
  float music can play above -1 dB. About 95 rings, 450 captions or a long
  sound graph pass the kernel's argument limit. A piece's time limit ignores
  frames drawn for a crossfade. Silence before a sound is held in memory. A
  font collection or variable font is drawn in its first face. A placed text's
  outline can be cut off. motion loses thousandths past 1000 s.
  Fixed so far: music and slices in a .mkv, and a clip from its file's
  end.
  Shipped 2026-12-24: the parts named as fixed. DEMO-0530 holds the
  rest.
  **Layman:** Some unusual films no longer fail or come out slightly wrong.
  Kind: fix.
  Source: review-code-2026-12-23.
  Priority: 2 — Each fails or spoils a film someone could reasonably ask for.

- ✅ [DEMO-0502] **The gate and the installer cannot pass by accident in the ways the review found.**
  --parity-build reuses old layers. --github-mode misses code in a cancelled
  run. --summary can report a pass after the Ubuntu leg failed. An interrupted
  packages step leaves containers. The cache's lock is pruned with it. A failed
  manifest write in install.sh empties the list --uninstall reads.
  Fixed, all but one: --github-mode still misses code in a cancelled
  run. GitHub names only the last push, so a fix must ask it which
  commit last passed.
  Shipped 2026-12-24: all but --github-mode, which DEMO-0531 holds.
  **Layman:** Our own checks and the installer are harder to fool.
  Kind: fix.
  Source: review-code-2026-12-23.
  Priority: 3 — They can hide a failure of the gate, and none has yet.

- ✅ [DEMO-0499] **Record and shot survive the unusual cases the review found.**
  An --app-log that names the -o file empties the last good take (the fix is
  written and waits for its message's translations). A named pipe with no
  reader hangs the run. A point outside the frame reads as a dead display. A
  -d 0 run goes on with its steps after the app closed. A recorder that fails
  at the end passes with a cut .mkv. --gpu -r 1 fails its end check. The raw
  frame queue can take 6-8 GB. pactl shares the terminal's Ctrl+C. Strays
  that start again, or whose environment cannot be read, are left. The sink is
  unloaded before strays end. nohup is undone, and stdout may not write every
  path. A run begun while logged out is not found after login.
  Decided by the user on 2026-12-24: -o refuses an ending ffmpeg cannot write
  before the app starts, and keeps .mkv. The rest of this item is for 1.2.0.
  Fixed so far, in the commit naming this item: the --app-log clash, the
  pipe, a point outside the frame, leftover steps, pactl and Ctrl+C, the
  order of the sink and the strays, and nohup. DEMO-0501's English names
  went with it.
  Shipped 2026-12-24: the parts named as fixed. DEMO-0533 holds the
  rest.
  **Layman:** Recording copes with odd cases, such as a step that clicks outside the picture, instead of failing or hanging.
  Kind: fix.
  Source: review-code-2026-12-23.
  Priority: 2 — Each spoils or loses a recording, but only in an unusual case.

## 1.2.0 — Point at it, or hide it

The road from 1.2.0 to 2.0.0 builds the full video editor (DEMO-0140),

after everything above. The editing limits are lifted through the review

gate and the editor is specced (DEMO-0141, DEMO-0142) before anything else

on that road is built. Then: marks for demo videos — hide, point,

spotlight, show the keys, zoom to the action — in edit scripts first, so

Claude Code can use them before the editor's window exists.

- ✅ [DEMO-0141] **Lift the editing limits from the scope ceiling in CLAUDE.md and README, through the review gate.**
  README.md § What it will never do and CLAUDE.md § Scope ceiling rule out
  layers, transitions other than a fade, zoom, moving text, speed changes
  and automatic removal. Each line lifted is a change of direction, so the
  gate runs on both files first. Recording stays on a private display.
  User, 2026-10-10: 2.0.0 also lifts "no plugins" from the scope ceiling
  (DEMO-0179), and the editor must be fully usable by Claude Code
  (DEMO-0181).
  DEMO-0182 (0.8.0) lifts the limits trailers need first; this item
  lifts the rest.
  User, 2026-12-27: also lift, by 2.0.0, a webcam, recording one's own
  screen by choice, and changing the pointer after recording. Recording
  stays private unless a person asks otherwise. The editor also edits any
  video, such as a film shot on a camera.
  Gated 2026-12-31 with review-contract --genre standard: 3 loops, capped
  calm, 13 of 16 findings fixed. The user answered the other three on
  2026-12-31. Rows 28-30 of readme-loop-log.md, 10-12 of claude-md-loop-log.md.
  **Layman:** Change the rules that say demoreel will never be a real editor, and have that change checked before anything is built.
  Kind: doc.
  Source: user-request-2026-10-02.

- ✅ [DEMO-0142] **Write the editor spec, and gate it before anything is built.**
  Ease of use is the first design goal: the user asked on 2026-10-02 for
  the editor to be as user friendly as possible. The spec also settles
  whether demoreel stays one standard-library file, what a saved project
  looks like, the timeline model (tracks, clips, positions), and whether
  editing lives in the 1.1.0 window, the command line, or both. It
  orders
    the items below. The editor runs on Windows as well as Linux (user,
    2026-11-09), so the spec settles what that asks of the toolkit, the
    engine and the packaging.
  User, 2026-12-27: an interface design shows what 2.0.0 should be, and the
  spec works from it. Every feature is open to a person in the window and
  to an AI without one.
  User, 2026-12-31, for this spec: closing the window while a film is
  being saved asks whether to finish or cancel, and nothing keeps running
  once the window is gone. The window remembers choices such as shortcuts,
  never a choice of what to film. There is one demoreel; the editor is an
  add-on package to it.
  2026-12-31: accepted after review-contract, two loops (the cap for a spec):
  docs/specs/DEMO-0142-editor.md. A clip's volume is in decibels, as in an
  `edit` script.
  **Layman:** Write down exactly how the editor will work, and have it checked, before writing any of it.
  Kind: doc.
  Source: user-request-2026-10-02.

- 📋 [DEMO-0217] **Blur or black out a region of the picture for a stretch of time.**
  A rectangle, its start and end time, and blur or solid fill.
  Cropping already exists for stills and video (DEMO-0151, DEMO-0205);
  this keeps the whole frame and hides one part of it. Usable from the
  window and from a script (DEMO-0181).
  **Layman:** Hide a password, an email address or any private detail that got into a recording.
  Kind: feature.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0233] **Arrows, boxes and hand-drawn callouts that point at part of the picture.**
  Camtasia's most-praised feature for screencasts (techsmith.com
  tutorials, annotations). Placed by coordinates and time, so a script
  can place one. Not cursor highlighting: it points at the picture.
  **Layman:** Point at a button or a menu with an arrow or a circle, so viewers know where to look.
  Kind: feature.
  Source: research-2026-10-16.

- 📋 [DEMO-0234] **Spotlight: dim everything but one area, and optionally enlarge it.**
  ScreenFlow callouts, Camtasia highlight. The opposite of the blur
  item: it shows one area rather than hiding it.
  **Layman:** Darken the rest of the screen so one part stands out.
  Kind: feature.
  Source: research-2026-10-16.

- 📋 [DEMO-0235] **Show the keys pressed during a recording as on-screen badges, taken from its -a steps.**
  Camtasia and ScreenFlow do this. demoreel already knows every key
  it sent, so nothing is guessed. Shows keys, not the pointer, so it is
  outside cursor highlighting; confirm that reading at the gate.
  **Layman:** Viewers see which shortcut was pressed, such as Ctrl+S, as a small label on screen.
  Kind: feature.
  Source: research-2026-10-16.

- 📋 [DEMO-0236] **Zoom in automatically where the scripted clicks and typing happen.**
  Camtasia SmartFocus and Screen Studio. demoreel knows its own click
  coordinates. Builds on zoom (DEMO-0151) and keyframes (DEMO-0154).
  Known weakness to avoid: SmartFocus cut off window edges.
  **Layman:** The video moves in close where something is clicked or typed, then back out.
  Kind: feature.
  Source: research-2026-10-16.

- 📋 [DEMO-0237] **Place a video inside a picture of a laptop, monitor or phone.**
  Camtasia's device frames. The frame images must be freely
  licensed or drawn by demoreel.
  **Layman:** Show the app on a drawn laptop or phone screen, for trailers and store pages.
  Kind: feature.
  Source: research-2026-10-16.

- 📋 [DEMO-0254] **Marks (blur, callouts, spotlight, key badges, auto zoom) add little time and memory to making a film.**
  Keep them in the film's one ffmpeg run. Measure a film with every
  mark against the same film without, and against 1.0.0's baselines.
  **Layman:** Adding arrows, blurs and zooms does not make saving a video much slower.
  Kind: perf.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0265] **Adding a blur, arrow, spotlight, key badge or auto zoom takes as few steps as possible, in a script and later in the window.**
  Count the words in the shortest edit-script line for each mark, and
  choose defaults so most need only a place and a time.
  **Layman:** Pointing at or hiding something in a video is quick, and the options are easy to find.
  Kind: ux.
  Source: user-request-2026-10-16.

- ✅ [DEMO-0301] **A `move` step glides the pointer along an eased path over a set time.**
  Offered by Screen Studio (smooth cursor) and Camtasia (cursor
  smoothing). Today only `drag` slides, over half a second.
  Shipped in 42b0287: `move X Y SECONDS`.
  **Layman:** The pointer slides smoothly to its target instead of jumping.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0302] **Hide the pointer while it stands still, and show it again when it moves.**
  Offered by Screen Studio. It hides the pointer and highlights
  nothing, so the cursor-highlight ban does not reach it.
  Tried 2026-12-23: hiding the pointer on the private display
  (XFixesHideCursor on its root window) does not hide it from the recording.
  ffmpeg's x11grab asks for the pointer's picture and draws it itself, so the
  frames came out the same as with it shown. What is left is ffmpeg's own
  -draw_mouse, fixed for a whole recording, so this needs the pointer drawn
  afterwards from a log of where it was: more than a small item, and best
  built with DEMO-0303, which needs the same drawing.
  **Layman:** The pointer disappears when nobody is using it.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0303] **Draw the pointer on `record --gpu`.**
  `record --gpu` refuses `--cursor` today (README). Screen Studio
  and Cap draw the pointer on every recording.
  **Layman:** Recordings made with the graphics card can show the mouse too.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0304] **Speed up only the stretches where scripted typing happens.**
  Offered by Screen Studio (speed up typing). Driven by the `-a`
  steps, like DEMO-0235 and DEMO-0236.
  **Layman:** Long typing plays fast while the rest stays at normal speed.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0274] **An opt-in usage log, with three ways to send it: email, a GitHub issue, or anonymous Google Analytics reports.**
  Off until the user turns it on; never asked by a prompt on the
  command line. It records which feature was used, steps per task, long
  pauses and errors; never file names, paths or anything in a video. A
  plain-text file the user can read before sending. One button opens a
  new email in their own mail program with the log filled in, ready to
  send; another opens a pre-filled GitHub issue, for a user who would
  rather not share an email address (a GitHub username is still seen).
  The log goes in the message text: not every mail program accepts an
  attachment this way. A long log must be cut to fit a link's length.
  Feeds DEMO-0162 and the ease-of-use items.
  User, 2026-10-16: all three routes are offered side by side, and the
  user picks one. Email and GitHub show who sent it; the Google
  Analytics route (DEMO-0275) is labelled anonymous, and is the only one
  that sends without a click each time.
  User, 2026-12-23: a small file may remember the yes. It is kept with the
  run files and deleted when the user says no (the window remembers nothing
  else, DEMO-0086 INV-9). In 1.2.0, not 1.1.0.
  The window may since 2026-12-31 remember other choices too (DEMO-0308),
  so the yes to the log need not be the only thing kept.
  **Layman:** If the user agrees, demoreel notes which features they use and where they got stuck. They choose how it reaches us: one-click email, a GitHub issue, or anonymous automatic reports.
  Kind: feature.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0275] **Opt-in automatic usage reports to Google Analytics, as Pressless sends them.**
  The only fully anonymous route: email and GitHub both show who sent
  it. demoreel has never used the network, so README and CLAUDE.md go
  through the review gate first.
  Model (user, 2026-10-16): Pressless's usage reports, PRESS-0262, sent
  with Google Analytics' Measurement Protocol
  (Pressless docs/specs/PRESS-0262-usage-reports.md, src/pressless/usage.py).
  What to copy: off by default; asked once in the window, never on the
  command line; unanswered counts as no; saying no forgets the random id.
  Only names demoreel chose are sent (feature, step, error type), never
  a path, a file name or an error's text. A copy of each report sent is
  kept for the user to read. Each send runs on its own thread with a
  five-second limit, to Google's European endpoint; a failure logs one
  line without the URL, which holds the key.
  The key is written into release builds from GitHub secrets and never
  committed; a build without it never asks. It ships in the program, so
  anyone can send fake reports: the figures are a guide.
  Google side (the user's to do): a new Analytics property with a
  stream, a Measurement Protocol secret, and custom dimensions.
  Pressless's lessons: error is a reserved event name; session_id cannot
  be a custom dimension; send numbers as numbers. The privacy policy on
  antsprojectshub.co.za must match the property's settings (2-month
  retention, no signals, no ads personalisation), so the website session
  writes it. Pressless's Google approval was for its sign-in feature, not
  for these reports; reports needed none.
  User, 2026-12-23: still wanted, but not in 1.1.0. In 1.2.0, after
  DEMO-0274, whose log and yes-file it uses. It will be the first time
  demoreel uses the network.
  **Layman:** If the user agrees, the usage notes are sent automatically and without a name, so they do not have to press send.
  Kind: feature.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0197] **Publish demoreel to COPR for Fedora and to the AUR for Arch.**
  Moved out of DEMO-0070 at the user's decision (2026-10-13), so that
  DEMO-0068, 0069 and 0070 ship with 0.9.0. 0.9.0 attaches the .rpm and
  the Arch package to the GitHub release, both tested by ./ci.sh
  --packages. Publishing them waits on a COPR account and an AUR
  account. packaging/demoreel.spec and packaging/PKGBUILD are the
  starting point; obs-submit.sh is the model for a script run on this
  machine after each release.
  Dependencies: DEMO-0070.
  Decided by the user 2026-12-23: moved to 1.2.0, so 1.1.0 does not wait for the
  two accounts.
  **Layman:** Install demoreel on Fedora with dnf and on Arch from the AUR, without downloading a file by hand.
  Kind: package.
  Source: user-request-2026-10-13.

- ✅ [DEMO-0503] **The review's low findings are each fixed or refused with a reason.**
  Eighty-three small findings, each to be checked against the code first. The
  list is in the maintainer's records of the review of 2026-12-23.
  2026-12-31: each checked against the code of that day, then fixed or refused
  with a reason. One part is left as DEMO-0553.
  **Layman:** A list of small rough edges gets worked through.
  Kind: fix.
  Source: review-code-2026-12-23.
  Priority: 3 — Nothing is lost by them today; each is small.

- ✅ [DEMO-0505] **The code's readability is reviewed after 1.1.0.**
  review-readability over the whole code. The user agreed to it on 2026-12-24,
  after 1.1.0 is out. Split from DEMO-0504.
  Shipped 2026-12-27. Ten lanes read demoreel, packaging/, completions/ and
  .githooks/ whole; ci.sh was left out, as the user decided on 2026-12-06.
  59 findings, none refuted when checked: 5 grave ones naming 3 problems,
  19 medium, 34 low and an unused argument. Filed as DEMO-0538 to
  DEMO-0548; the shared completion code stays, as DEMO-0279 settled.
  **Layman:** A review of whether a stranger could follow the code well enough to change it.
  Kind: refactor.
  Source: user-request-2026-12-24.
  Priority: 3 — It finds no lost recordings, and the release does not wait for it.

- 📋 [DEMO-0195] **Point openSUSE codec advice at OneUp and Groundwork once OneUp's codec action ships.**
  The user asked (2026-10-13) that OneUp and Groundwork cater for
  Packman's libavcodec with libx264, which record --gpu needs on
  openSUSE (DEMO-0174). Groundwork already does: its Media codecs item
  installs Packman's libavcodec, and Packman's priority 90 makes a later
  install come from Packman too (its session, 2026-10-13; not measured on
  a fresh system). OneUp's one-click Packman codec action is ONEUP-0274,
  planned for OneUp 2.1; the OneUp session will say when it is released.
  Then: README § Install's openSUSE codec lines and the 16 quick-start
  pages name OneUp and Groundwork beside the commands, and check's
  packman_advice may name them too. Keep the commands: they serve anyone
  using neither tool. Not before ONEUP-0274 ships.
  Dependencies: ONEUP-0274.
  **Layman:** On openSUSE, demoreel's install notes will name the user's own update tools for getting video codecs.
  Kind: doc.
  Source: user-request-2026-10-13.

- 📋 [DEMO-0201] **On record --gpu --audio, the sound lands 50-130 ms after the picture.**
  Measured 2026-10-14 with the gate's flash-and-beep app (ci.sh step
  "--audio keeps sound and picture in step"), four runs each, at load
  15-19 on 12 CPUs: --gpu put the beep 132, 50, 121 and 61 ms after the
  flash; the default backend, run straight after, 32, 4, 17 and 47 ms.
  The sound is late every time on --gpu. start_wf_recorder passes
  --audio to wf-recorder and has no counterpart to start_ffmpeg's
  late-start correction (DEMO-0169); where the offset comes from is not
  yet known. The gate's sync step runs on the default backend only.
  Fix the offset, then give the step a --gpu run where --gpu is ready.
  Spec: DEMO-0106 section 13 names the fallback, ffmpeg recording the
  monitor beside wf-recorder and shifting by the two start times.
  Progress (2026-10-14): the cause is in wf-recorder, not demoreel.
  PulseReader::init reads the clock that dates sample zero after
  pa_simple_new returns, and capture has begun inside that call. The
  ffmpeg-beside-wf-recorder fallback was built as a prototype and measured
  worse; upstream's wf-recorder pull request 353 measured no better.
  DEMO-0106 section 13 holds the numbers. demoreel builds nothing for it.
  This machine's hand-built wf-recorder now reads the clock before
  connecting (patch clock-before-connect.diff in its build folder). The
  item stays open until a wf-recorder release fixes it; then give the
  gate's sync step a --gpu run.
  Open (2026-10-14), waiting on the user: post the drafted comment on
  wf-recorder pull request 353
  (/mnt/Emulators/.claude/Scratchpad/demoreel/demo-0201/pr353-comment.md), or open a
  one-line pull request of our own instead. Recommended: the comment.
  Nothing is posted without the user's word. The user asked whether to
  build our own wf-recorder; recommended against (a compiled fork per
  distro, tracking ffmpeg's API, for about 15-20 ms), unless upstream
  stays unmerged for months, and then asking distros to carry the patch
  first. The user has not decided.
  Progress (2026-10-15): the user chose to post the measurements on
  wf-recorder pull request 353 rather than open a separate one. Posted:
  https://github.com/ammen99/wf-recorder/pull/353#issuecomment-6186368958
  2026-11-09, measured with the gate's flash-and-beep step on --gpu, six
  interleaved rounds per case (raw:
  /mnt/Emulators/.claude/Scratchpad/demoreel/demo-0201/results-2026-11-09.txt).
  clock-before-connect.diff is the whole fix; the 15-20 ms figure came
  from light load. Light load (2-4): patched mean +1 ms, Xvfb -25 ms.
  Load 3-11 on four cores: patched +7 ms (-3 to 18), the clock read
  after connecting +49 ms (23 to 89), Xvfb +3 ms. pa_simple_new took
  17-21 ms light and 22-50 ms loaded, and the old read adds it to the
  offset. Ruled out: dating sample zero at the first read (+21, +33 ms),
  wf-recorder's PipeWire backend (+18, +27 ms, up to 49). The video path
  is not the cause. Not yet tested: the PipeWire server itself under
  load. Left: send the patch and the table upstream (the user's call),
  and correct start_wf_recorder's docstring and DEMO-0106 section 13,
  which still say the patch saves only 15-20 ms.
  2026-11-09: the user chose our own pull request. Opened
  https://github.com/ammen99/wf-recorder/pull/358 from the fork
  milnet01/wf-recorder, branch fix-audio-clock-before-connect (3ca42e6,
  the patch alone on master c5de474; it compiles there). Close this item
  once a wf-recorder release carries the fix, and give the gate's sync
  step a --gpu run then.
  2026-11-11: start_wf_recorder's docstring and DEMO-0106 section 13 now
  carry the 2026-11-09 measurement (the patch is the whole fix). Scratch
  moved to /mnt/Emulators/.claude/Scratchpad/demoreel/.
  **Layman:** On a 3D app recorded with its sound, the sound comes a little after the picture, enough to notice on a click or a footstep.
  Kind: fix.
  Source: in-session-2026-10-14 DEMO-0196.
  Lanes: record, gpu.

- ✅ [DEMO-0530] **The film and still edge cases DEMO-0500 left are handled.**
  Split from DEMO-0500 at the 1.1.0 release. A clip from a file of uneven
  frames starts on the average rate's frame, and a long pause before
  stored-ahead frames is misread. Non-square pixels are stretched. A held
  clip can plan a frame too many at another rate. A slow GIF pops in on
  reveal. Loud float music can play above -1 dB. About 95 rings, 450
  captions or a long sound graph pass the kernel's argument limit. A piece's
  time limit ignores frames drawn for a crossfade. Silence before a sound is
  held in memory. A font collection or variable font is drawn in its first
  face. A placed text's outline can be cut off. motion loses thousandths
  past 1000 s.
  **Layman:** Some unusual films no longer fail or come out slightly wrong.
  Kind: fix.
  Source: review-code-2026-12-23.
  Priority: 2 — Each fails or spoils a film someone could reasonably ask for.

- ✅ [DEMO-0531] **GitHub's run gives code from a cancelled run the full gate.**
  Split from DEMO-0502 at the 1.1.0 release. --github-mode misses code in a
  cancelled run. GitHub names only the last push, so a fix must ask it which
  commit last passed.
  **Layman:** Our own checks cannot skip a change because a run was cancelled.
  Kind: fix.
  Source: review-code-2026-12-23.
  Priority: 3 — It can hide a failure of the gate, and none has yet.

- ✅ [DEMO-0532] **The smaller gaps the review of the checks found are closed.**
  Split from DEMO-0504. record --audio's sync is held only on average, not by
  its spread. The file-name check does not require each command to add an
  input. Only a PGP tag is tried, not an x509 one. A gate mode that lost its
  unknown-word guard would start gates inside gates. The leftover-steps run
  can fail on a slow start. The openSUSE retry's waits and address are not
  checked. Default 1 accepts "1.5" in the help. One of three forms of an
  unnamed recording has a control. An empty system bus address passes. The
  unread-bus and sandboxed-stray checks do not prove their bus or stray
  existed. In the window: Path= with a program name holding "=", a late
  answer for a stuck folder, an early look other than isdir, and a menu
  picked after a fixed wait.
  **Layman:** A few of our own checks could still miss a mistake.
  Kind: test.
  Source: review-tests-2026-12-27.
  Priority: 4 — Each can miss a fault, and none hides a known one.

- ✅ [DEMO-0533] **The recording edge cases DEMO-0499 left are handled.**
  Split from DEMO-0499 at the 1.1.0 release. Decided by the user on
  2026-12-24: -o refuses an ending ffmpeg cannot write before the app starts,
  and keeps .mkv. Today such a run fails after the app has started, with
  ffmpeg's own words. A recorder that fails at the end passes with a cut
  .mkv. --gpu -r 1 fails its end check. The raw frame queue can take 6-8 GB.
  Strays that start again, or whose environment cannot be read, are left.
  stdout may not write every path. A run begun while logged out is not found
  after login.
  Added 2026-12-27, from the cold review of DEMO-0541's fix, by reading: if
  the last sync of a finished video fails and nothing is at -o yet,
  move_into_place says it could not write there, and keep_failed_take then
  puts the video there without saying so.
  **Layman:** Recording copes with a few more odd cases instead of failing late.
  Kind: fix.
  Source: review-code-2026-12-23.
  Priority: 2 — Each spoils or loses a recording, but only in an unusual case.

- ✅ [DEMO-0534] **A signed release tag with a long message is not refused at random.**
  Found sending 1.1.0 to OBS: --verify-tag stopped reading at the tag's first
  blank line, and git was cut off part way through a long message. Fixed
  2026-12-27 in aae4609, with a check that signs a tag longer than a pipe
  holds. OBS went from 0.9.0 to 1.1.0 that day: 1.0.0 was never sent.
  **Layman:** Sending a release to the Linux package repository no longer fails by chance.
  Kind: fix.
  Source: in-session-2026-12-27.

- ✅ [DEMO-0535] **Text in a film that its font cannot draw is drawn in another font, or refused.**
  Found filming the website clips with 1.1.0: a card's text in Japanese,
  Korean or Arabic, and a split's label in Japanese, draws a row of empty
  boxes, and the run succeeds. The default font is the file fc-match gives for
  bold Sans, and drawtext does not fall back to another. fc-match can be asked
  for a font that has the text's characters. Where none has, or the named font
  lacks them, refuse, as a missing font is refused.
  **Layman:** Japanese, Korean, Arabic and similar text in a film comes out as empty boxes, with no warning.
  Kind: fix.
  Source: in-session-2026-12-27.

- ✅ [DEMO-0536] **The label boxes of a split are all one height.**
  Found filming the website clips with 1.1.0: "English", "German" and
  "Japanese" side by side got boxes of different heights, because each box
  follows its own letters. Measure them together.
  **Layman:** The dark boxes behind the names of side-by-side videos differ a little in height.
  Kind: fix.
  Source: in-session-2026-12-27.

- ✅ [DEMO-0537] **./ci.sh --obs-check tells the machine's job queue how far it is.**
  quiet-machine printed NO TASK COUNT after the check on 2026-12-27. Report
  one task per target in packaging/obs/targets.
  **Layman:** The check of the published packages shows its progress.
  Kind: chore.
  Source: in-session-2026-12-27.

- ✅ [DEMO-0538] **A thumbnail title with many spaces at its ends is refused, as a caption is.**
  title_filter measures only the ink, so 120 leading or trailing spaces
  pass the width check and nothing is drawn. check_texts and check_label
  add advance_width (DEMO-0354, DEMO-0385); this third copy was missed.
  Put the empty, one-line and measured-width checks in one helper that all
  three call, each keeping its own message.
  Rows: L05-F01, L06-F01, L07-F01, L07-F02. Shown by running it.
  Shipped 2026-12-27, on main at b5a2474.
  **Layman:** A thumbnail whose title has a long run of spaces at either end could come out with no title at all.
  Kind: fix.
  Source: review-readability-2026-12-27.
  Priority: 2 — It makes a picture with no title and says nothing.
  Lanes: finishing/film.

- ✅ [DEMO-0539] **The OBS check and set-up scripts work on the project they are told to.**
  - ci.sh --obs-check has the project and package typed in and ignores
    OBS_PROJECT and OBS_PACKAGE of packaging/obs/obs-env.sh (L09-F01).
  - obs-setup.sh applies its settings for any argument but --print, such
    as --help (L09-C01).
  - obs-setup.sh carries on when targets cannot be read, and would give a
    project with no repositories (L09-C02).
  Shipped 2026-12-27, on main at b5a2474. --obs-check reads the project
  alone: a repository belongs to a project.
  **Layman:** The check of the published openSUSE packages could look at the wrong project and still say all is well.
  Kind: fix.
  Source: review-readability-2026-12-27.
  Priority: 2 — A check can pass while it looks at the wrong project.
  Lanes: packaging/release chain.

- ✅ [DEMO-0540] **The pre-push hook says so when git is too old to scan a merge for secrets.**
  On git older than 2.35, merges is left empty and secrets typed while
  resolving a merge are not scanned, with no message (L10-C01).
  With it, in the same file: cleanup clears worktree itself (L10-F01), say
  why a commit with no ci.sh passes (L10-F02), and name merges and range
  for the log options they hold (L10-F03).
  Shipped 2026-12-27, on main at b5a2474. The hook names the missing
  option, not a git version.
  **Layman:** On an old git, the check for leaked passwords skipped part of its work without a word.
  Kind: security.
  Source: review-readability-2026-12-27.
  Priority: 2 — A secret typed while resolving a merge would go out unseen.
  Lanes: packaging/release chain.

- ✅ [DEMO-0541] **Recording, shot and check messages name the right file and the right cause.**
  - vouch_for guesses where a failed take ends up and keep_failed_take
    decides it; for a made-up name now taken they differ (L03-F01).
  - A timeout reading a saved picture is reported as the display not
    answering; use one grey-frame reader (L03-F02, L03-C02).
  - changed_share's ffprobe and ffmpeg share the terminal's session, so
    Ctrl+C can drop the few-frames note (L02-C01).
  - A second run can name the previous run's pid when the lock is held
    before the new state is written (L01-C02).
  - check never starts the private D-Bus, so it can say ready where
    dbus-daemon is installed but cannot start (L03-C04).
  Shipped 2026-12-27, on main at b5a2474.
  **Layman:** A few recording messages pointed at a file that had moved, or blamed the screen for something else.
  Kind: fix.
  Source: review-readability-2026-12-27.
  Priority: 3 — The messages mislead, but no recording is lost.
  Lanes: record/display core.

- ✅ [DEMO-0542] **Finishing commands give the right unit, frame time and advice when they refuse or report.**
  - A bad speed or push is refused as "takes a number of seconds"
    (L05-F02, L05-C01).
  - still_at reports a frame start that is no frame's start when the first
    frame is still to come, and sheet prints it (L07-F05, L07-C02).
  - A .jpg thumbnail that is too big is told a .jpg is smaller (L07-C03).
  - The memory cap is not looked at once both pipes close (L05-C02).
  Shipped 2026-12-27, on main at b5a2474.
  **Layman:** Some editing messages gave the wrong reason or a slightly wrong time.
  Kind: fix.
  Source: review-readability-2026-12-27.
  Priority: 3 — The messages mislead, but no film is lost.
  Lanes: finishing/film.

- ✅ [DEMO-0543] **Tab completion in fish offers running names only after the stop command.**
  "demoreel record -n stop " then Tab offers stop's run names, since
  __fish_seen_subcommand_from matches the word anywhere (L08-C01). Shown by
  running it.
  Shipped 2026-12-27, on main at b5a2474.
  **Layman:** In the fish shell, Tab could suggest running recordings in the wrong place.
  Kind: fix.
  Source: review-readability-2026-12-27.
  Priority: 4 — A stray suggestion, nothing more.
  Lanes: completions.

- ✅ [DEMO-0544] **The default size and frame rate are written once.**
  record, shot, card and film_shape each type 1600x1000 and 30, in the
  default and in the help (L04-F01). What DEMO-0460 left. Name each once and
  use it in the parser, film_shape and the help placeholders.
  Shipped 2026-12-27, on main at b5a2474.
  **Layman:** The standard video size and speed were typed in several places that could drift apart.
  Kind: refactor.
  Source: review-readability-2026-12-27.
  Priority: 3 — A change to one default would leave the others behind.
  Lanes: record/display core.

- ✅ [DEMO-0545] **Recording and core code: comments and names that mislead are put right.**
  Comments: RUN_FILES is not the whole list (L01-F01), alive (L01-F02),
  argparse plurals and their latent %s check (L01-F03, L01-C01), what --gpu
  shares (L02-F01), STEP_FORMS leaves out drag and click options (L02-F02),
  L02-F04, L02-F05, the app-log pipe (L03-F04), pactl (L03-F10).
  Names and dead code: L02-F03, L02-F06, L02-F07, L03-F06, L03-F07, L03-F08,
  L03-F09, L03-F11.
  Structure: finishing the video leaves cmd_record's finally block, what
  DEMO-0455 left (L03-F03); link_into_place and move_into_place share their
  hold and sync steps, and a failed sync acts the same in both or says why
  not (L03-F05).
  Shipped 2026-12-27, on main at b5a2474.
  **Layman:** Notes and names in the recording code that would mislead someone changing it are corrected.
  Kind: review-fix.
  Source: review-readability-2026-12-27.
  Priority: 4 — No change a user sees.
  Lanes: record/display core.

- ✅ [DEMO-0546] **Window code: buttons and boxes are not named like actions or Qt methods.**
  self.size and self.cursor hide QWidget's methods (L04-F02); report_error,
  open_video, open_folder, choose_folder and choose_program are buttons
  (L04-F03); window_reported cleans an error for a report (L04-F04).
  ci.sh reads several of these by name.
  Shipped 2026-12-27, on main at b5a2474.
  **Layman:** Names in the recording window that look like something else are changed.
  Kind: review-fix.
  Source: review-readability-2026-12-27.
  Priority: 4 — No change a user sees.
  Lanes: window.

- ✅ [DEMO-0547] **Film code: comments and names that mislead are put right.**
  Comments: L05-F03, L05-F04 (then --pot), L05-F05, L05-F07 (its proposed
  wording overstates the clamp), L05-F08, L06-F06, L06-F07 (held is
  explained at the attribute), L07-F04, L07-F08.
  Names: L05-F09, L05-F10, L06-F03, L06-F04, L06-F08, L07-F03, L07-F06.
  Structure: one finite-number reader (L05-F06); the cut and seek sums leave
  check_scene, whose docstring names all it sets, what DEMO-0462 left
  (L06-F02); the push offset is built in, not swapped in by text match
  (L06-F05); choosing sheet's frames is its own function (L07-F07).
  Shipped 2026-12-27, on main at b5a2474. CARD_MARGIN keeps its name;
  its comment says every text uses it.
  **Layman:** Notes and names in the editing code that would mislead someone changing it are corrected.
  Kind: review-fix.
  Source: review-readability-2026-12-27.
  Priority: 4 — No change a user sees.
  Lanes: finishing/film.

- ✅ [DEMO-0548] **PKGBUILD and the installer say which lines other scripts read.**
  ci.sh reads depends= as one line (L09-F02); obs-submit.sh matches the
  single sha256sums entry (L09-F03); install.sh is silent when the manifest
  folder cannot be made, with no reason given (L09-F04).
  Shipped 2026-12-27, on main at b5a2474.
  **Layman:** Packaging files now warn about lines that other scripts depend on.
  Kind: review-fix.
  Source: review-readability-2026-12-27.
  Priority: 4 — No change a user sees.
  Lanes: packaging/release chain.

- ✅ [DEMO-0549] **./ci.sh runs one named check by itself.**
  Two fixers asked for it on 2026-12-27: a name filter for the finishing
  checks (./ci.sh --finishing fin_s60) and one for a step by its title. One of
  them wrote its own runner, which left a recording running. A way to run the
  Ubuntu copy alone, on the step named, would also have found that day's two
  late failures in a minute, not a quarter of an hour each.
  2026-12-31: ./ci.sh --finishing NAME runs one finishing check. Still open:
  running any other step by its title.
  2026-12-31: `./ci.sh --step "TITLE"` runs any step alone; every step was
  tried so, here and in the Ubuntu image.
  **Layman:** Our checks can be run one at a time, so a small fix is tested in seconds.
  Kind: test.
  Source: in-session-2026-12-27.
  Priority: 3 — Two helpers each built their own runner, and three pushes failed late.

- ✅ [DEMO-0550] **Shift, Ctrl and Alt reach an app recorded with --gpu.**
  Reported by Vestige for `key shift+Tab`. Measured 2026-12-31 on Xwayland
  26.1.0: `type aBc!` arrived as `abc1`, and Ctrl and Alt were lost too.
  Cause: Xwayland now sets ignoreXkbActionsBehaviors on its keyboards, so a
  modifier xdotool presses no longer changes the state. Fix: set the
  modifiers on the display for the keys that need them.
  **Layman:** With --gpu, capital letters were typed as small ones and shortcuts such as Ctrl+S did nothing.
  Kind: fix.
  Source: vestige-report-2026-12-28.
  Priority: 1 — Typed text comes out wrong and the run says nothing.

- ✅ [DEMO-0551] **A typed letter outside English works when demoreel runs with no language set.**
  xdotool cannot type a character such as Ü in the C locale, so a `type` step
  fails, saying so, when a cron job or a bare service runs demoreel. Give
  xdotool a UTF-8 locale that exists on the machine, such as C.UTF-8.
  2026-12-31: for typing, xdotool gets C.UTF-8 where the locale is not
  UTF-8.
  **Layman:** Accented letters can be typed into an app even when a timer or a server starts demoreel.
  Kind: fix.
  Source: gate-2026-12-31.
  Priority: 4 — It fails loudly, and only outside a normal session.

- 📋 [DEMO-0552] **A capital accented letter is typed as a capital with an older xdotool.**
  On Xvfb in the Ubuntu 24.04 image, `type` with Über puts über in the app.
  The letter has no key, so xdotool makes one that answers with the small
  letter unless Shift is held. Tumbleweed's xdotool is right. See whether the
  helper that presses Shift on --gpu (typed_runs) can serve here too.
  **Layman:** On Ubuntu 24.04, typing Ü into an app gives ü.
  Kind: fix.
  Source: gate-2026-12-31.
  Priority: 3 — The video shows a wrong letter and nothing says so.

- 📋 [DEMO-0553] **The menu entry says so when the window cannot open.**
  Without PySide6 6.8 or later (Ubuntu 24.04 and Debian 12), the error goes to
  stderr, which nobody sees after a click in the menu. Show it as a desktop
  notification when stderr is not a terminal and notify-send is there.
  **Layman:** Clicking demoreel in the menu tells you what is missing instead of doing nothing.
  Kind: fix.
  Source: review-code-2026-12-23.
  Priority: 3 — A click that does nothing looks broken.

## 1.3.0 — Sound that sits right

Music and voice tracks, even loudness, music that ducks under a voice and

ends with the film, and a voice-over from the microphone. The microphone

lifts the app's-own-sound rule, so it waits for that line to pass the

review gate.

- 📋 [DEMO-0156] **Edit sound: music and voice tracks, volume, fades and mute.**
  Needs the 0.7.0 sound items first (DEMO-0104, DEMO-0106).
  **Layman:** Add music or a voice-over and set how loud each part is.
  Kind: feature.
  Source: user-request-2026-10-02.

- 📋 [DEMO-0223] **Even out loudness to the level video sites expect, and reduce background hiss.**
  Loudness normalisation to a target (for example ffmpeg's loudnorm,
  two-pass) and a noise-reduction filter. Check each site's current
  target when built rather than trusting a remembered number.
  **Layman:** Make every video play at a comfortable, even volume, with less hiss.
  Kind: feature.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0238] **Lower the music automatically while a voice speaks.**
  Premiere Pro and Resolve. Kdenlive users have asked for it since
  2018. A local version could use ffmpeg's sidechaincompress; not yet
  measured. Pairs with the voice track (DEMO-0156).
  **Layman:** Music gets quieter on its own when someone talks, and comes back up after.
  Kind: feature.
  Source: research-2026-10-16.

- 📋 [DEMO-0244] **Fit a music track to the film's length so it ends when the film ends.**
  Premiere Pro's Remix analyses the music. Music already repeats to
  fill a film (DEMO-0177); this ends it cleanly, for example by
  crossfading into its own ending. No model needed for that version.
  **Layman:** Music finishes neatly at the end of the video instead of being cut off.
  Kind: feature.
  Source: research-2026-10-16.

- 📋 [DEMO-0243] **Tag sound as voice, music or effects, and adjust or export each group on its own.**
  Final Cut's roles and stem export.
  **Layman:** Turn all the music down at once, or save the voice alone, for example for translation.
  Kind: feature.
  Source: research-2026-10-16.

- 📋 [DEMO-0232] **Record a voice-over from the microphone, after the review gate lifts the app's-own-sound rule.**
  Today only the recorded app's own sound goes into a video
  (docs/specs/DEMO-0106-app-sound.md). A microphone is a change of
  direction, so README and CLAUDE.md go through the review gate first,
  alongside DEMO-0141. The voice track itself is DEMO-0156's.
  **Layman:** Record your own voice explaining what happens in the video.
  Kind: feature.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0255] **Sound work (two-pass loudness, ducking, clean-up) never decodes the video twice and stays within memory.**
  A loudness measuring pass reads the sound alone. Measure time and
  peak memory against 1.0.0's baselines.
  **Layman:** Evening out the sound does not double the time it takes to save a video.
  Kind: perf.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0266] **Common sound tasks (add music, even the loudness, duck under a voice) take one step each, with good defaults.**
  Count the steps per task; most should need no settings at all.
  **Layman:** Adding music or making the sound even takes one step, not a page of settings.
  Kind: ux.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0305] **Audio effects: equaliser, compressor, limiter, noise gate, de-click and reverb.**
  Offered by Shotcut and Resolve (6-band clip EQ). DEMO-0223 covers
  loudness and hiss only.
  Design, 2026-12-27: also soften harsh "s" sounds, repair clipped sound,
  and set how wide the stereo is.
  **Layman:** Shape how a voice or music sounds.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0306] **Keep a voice's pitch when a clip's speed changes.**
  Offered by Shotcut (pitch compensation). First check what `speed`
  does to pitch today: README does not say.
  **Layman:** A sped-up video does not make voices squeaky.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0307] **Show speaker notes on screen while recording a voice-over.**
  Offered by Screen Studio. Pairs with DEMO-0232.
  **Layman:** A script to read from while you talk.
  Kind: feature.
  Source: research-2026-11-03.

## 1.4.0 — The editor opens

The editor's window, on 1.1.0's window: a project file, bring in any

video or picture, a timeline, a live preview, undo, autosave, and a first

edit a newcomer can make unaided. Every action stays usable from the

command line too (DEMO-0181).

- 📋 [DEMO-0144] **Save an edit as a project file and open it again.**
  **Layman:** Stop half-way through an edit and carry on later where you left off.
  Kind: feature.
  Source: user-request-2026-10-02.

- 📋 [DEMO-0145] **Bring in any video or picture, not only demoreel's own recordings.**
  Clips of differing size, frame rate and format are fitted to the
  project's frame.
  **Layman:** Use video clips and pictures from anywhere, whatever their size or speed.
  Kind: feature.
  Source: user-request-2026-10-02.

- 📋 [DEMO-0146] **Show a timeline: tracks, clips, a playhead, split, trim and ripple delete.**
  Builds on the 1.1.0 window (DEMO-0087).
  **Layman:** See the whole film laid out in a row, and cut, shorten and rearrange it by hand.
  Kind: feature.
  Source: user-request-2026-10-02.

- 📋 [DEMO-0147] **Preview the edit as it plays, and scrub through it.**
  **Layman:** Watch the edit straight away, and drag through it to find a moment, without exporting first.
  Kind: feature.
  Source: user-request-2026-10-02.

- 📋 [DEMO-0148] **Undo and redo every edit.**
  **Layman:** Take back a mistake, or bring back what you took back.
  Kind: feature.
  Source: user-request-2026-10-02.

- 📋 [DEMO-0225] **Autosave the project as you work, and offer it back after a crash.**
  Builds on the project file (DEMO-0144). Autosaves beside the
  project, never over it.
  **Layman:** A crash or a power cut never loses more than a moment's work.
  Kind: feature.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0143] **Make the editor easy for a first-time user.**
  Plain words instead of editing jargon, sensible defaults so most edits
  need no settings, a guided first edit, large clear controls, and every
  change undoable. Measured by the hands-on test below, not by opinion.
  **Layman:** Someone who has never edited a video can make a good one without reading a manual.
  Kind: ux.
  Source: user-request-2026-10-02.

- 📋 [DEMO-0256] **The editor starts fast, previews at full frame rate, and decodes on the graphics card where it can.**
  Hardware decoding (for example VAAPI) where the machine has it,
  with a software fallback. The window's thread never waits on decoding
  or saving. Measure start-up, preview frame rate, CPU, GPU and memory.
  **Layman:** The editor opens quickly and plays a video smoothly while you edit.
  Kind: perf.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0267] **Design the editor's menus and layout for few steps per task, a natural flow, and every feature easy to find.**
  List the common tasks, set a target number of clicks for each, and
  measure them. Menus follow the order work is done in. A search box
  finds any command by name. Large, clear controls (DEMO-0143,
  DEMO-0159). The counts are the baseline for 1.5.0 to 2.0.0.
  **Layman:** The editor's menus are laid out so that everything is quick to reach and nothing is hard to find.
  Kind: ux.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0308] **Editable keyboard shortcuts, and a search box that finds every command.**
  Offered by Shotcut and Resolve. Also helps people who work by
  keyboard alone.
  User, 2026-12-31: the window may remember changed shortcuts between
  launches. This lifts the 2026-12-23 ruling that it remembers nothing.
  **Layman:** Change the keys, and type to find any action.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0309] **Relink moved media, and pack a project with all its files into one folder.**
  Offered by Resolve (media management). Goes with project files
  (DEMO-0144). Kdenlive's project archiving is unverified.
  **Layman:** A project still opens after its files move, or on another machine.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0506] **The editor and the recording window take the look of the user's interface design.**
  The design has six screens, chosen from a bar at the top: Record, Edit,
  Motion, Color, Audio and Deliver. Each arrives with the version that
  builds its features. Edit has the clips on the left, the picture in the
  middle, the chosen clip's settings on the right and the timeline below.
  Dark slate panels; coral marks what the person does, teal what the AI
  does. Keep from DEMO-0086 § 4.6: text follows the system font and size,
  nothing is said by colour alone, and the desktop's light, dark or
  high-contrast choice is respected. The design's text is small and it
  needs a wide window, so both are settled in DEMO-0142 and DEMO-0159.
  **Layman:** The editor looks like the design you made, and stays readable at any text size.
  Kind: ux.
  Source: user-design-2026-12-27.

- 📋 [DEMO-0507] **Every edit is a named command, and a list shows the ones made so far.**
  A click in the window and an edit by an AI run as the same command, such
  as a split or a scale. The list says who made each one, and it can be
  copied into a script. It is how DEMO-0181 is met, so it comes first.
  Undo (DEMO-0148) walks the same list.
  **Layman:** Anything done by hand can be repeated by a script, and you can see what the AI did.
  Kind: feature.
  Source: user-design-2026-12-27.

## 1.5.0 — A timeline to work in

What makes a timeline quick to work in: waveforms, a media library,

snapping and markers, many clips at once, clips that keep their titles and

sound attached, reusable compound clips, alternative takes, and scene

detection.

- 📋 [DEMO-0224] **Show each clip's sound as a waveform on the timeline.**
  **Layman:** See where a click, a word or a beep is, so cuts land in the right place.
  Kind: feature.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0226] **A media library: the project's clips and pictures with small previews, to drag onto the timeline.**
  Ties to bringing in any video or picture (DEMO-0145).
  **Layman:** See all your clips and pictures in one place and drag them into the film.
  Kind: feature.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0227] **Snapping, markers, and markers saved as YouTube chapters.**
  Chapters export as the plain timestamp list YouTube reads from a
  video's description, and as chapters inside the file where the
  container supports it.
  **Layman:** Clips snap neatly into place, and you can mark moments that become chapters on YouTube.
  Kind: feature.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0228] **Select several clips, move, copy and paste them together, and group them.**
  **Layman:** Work on many clips at once instead of one at a time.
  Kind: feature.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0242] **Attach titles and sounds to their clip, so they move with it and gaps close by themselves.**
  Final Cut's connected clips and magnetic timeline. Goes further than
  ripple delete (DEMO-0146).
  **Layman:** Text and sound stay with the clip they belong to when the clip moves.
  Kind: feature.
  Source: research-2026-10-16.

- 📋 [DEMO-0240] **Fold several clips into one reusable clip that can be opened and edited later.**
  Final Cut's compound clips, Resolve's and Premiere's nested
  sequences.
  **Layman:** Make an intro or ending once, and reuse it in every film.
  Kind: feature.
  Source: research-2026-10-16.

- 📋 [DEMO-0241] **Keep several takes in one place on the timeline and switch between them.**
  Final Cut's auditions. Suits a script that records three takes and
  leaves the choice to the user.
  **Layman:** Record a few tries of the same moment and pick the best one later.
  Kind: feature.
  Source: research-2026-10-16.

- 📋 [DEMO-0239] **Find where the picture changes sharply, and mark or cut there.**
  Kdenlive and Premiere Pro. ffmpeg's scene score is one local way;
  not yet measured. motion's NEW_FRAME test is the related code here.
  **Layman:** Find the scene changes in a long video for you, so cutting it up is quick.
  Kind: feature.
  Source: research-2026-10-16.

- 📋 [DEMO-0257] **A timeline with hundreds of clips scrolls and zooms smoothly; previews and waveforms are cached on disk and drawn only when on screen.**
  Caches go on a real disk, never in /tmp, which is memory here.
  Memory stays flat as clips are added. Measure with a long project.
  **Layman:** Long projects stay as quick to work in as short ones.
  Kind: perf.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0268] **New timeline features fit the existing menus and keep each task's step count at or below 1.4.0's.**
  Re-measure the 1.4.0 task counts, and add counts for the new tasks.
  Check each new feature is easy to find.
  **Layman:** Adding timeline features does not make the editor more confusing or slower to use.
  Kind: ux.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0310] **Find the beats in a music track and snap cuts to them.**
  Offered by Final Cut Pro 12 (Beat Detection). Extends DEMO-0227's
  snapping.
  **Layman:** Cuts land in time with the music.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0311] **Line up two clips by their sound.**
  Offered by Shotcut (align by audio) and Resolve (sync by audio).
  **Layman:** Sync a separately recorded voice to the video.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0312] **Roll, slip and slide trims, insert and overwrite edits, and three-point editing.**
  Offered by Shotcut and Resolve. DEMO-0146 has split, trim and
  ripple delete only.
  Design, 2026-12-27: a clip opens in a viewer of its own, beside the
  film's, to mark the part to use.
  **Layman:** The fine trimming tools that professionals expect.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0313] **Keep named versions of an edit and compare two of them.**
  Offered by Resolve (timeline comparison). More than undo
  (DEMO-0148).
  **Layman:** Try an idea without losing the old cut.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0314] **Leave review notes at a moment in the film.**
  Offered by Resolve and Camtasia. Local notes only: hosted review
  links need a service, which demoreel does not run.
  **Layman:** Write "fix this here" on the timeline.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0315] **Keywords, smart collections and searchable notes in the media library.**
  Offered by Resolve (smart bins) and Kdenlive 25.04. Extends
  DEMO-0226.
  **Layman:** Find clips by tag or note.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0508] **Hide, lock, mute or solo a whole track.**
  Beside each track's name. Solo plays that track alone. Extends DEMO-0146.
  **Layman:** Switch a whole row of the timeline off, or protect it from being changed by accident.
  Kind: feature.
  Source: user-design-2026-12-27.

- 📋 [DEMO-0509] **A sound mixer: a level slider, a meter, left-right balance, mute and solo for each track.**
  With a level line drawn over each track's waveform, which can rise and
  fall over time. The effects are DEMO-0305's, the loudness reading is
  DEMO-0223's and the ducking is DEMO-0238's. Every slider also takes a
  typed number and works from the keyboard.
  **Layman:** See how loud each sound is while the film plays, and balance them against each other.
  Kind: feature.
  Source: user-design-2026-12-27.

- 📋 [DEMO-0510] **Edit a scene filmed by several cameras at once, switching between them as it plays.**
  Lined up by their sound (DEMO-0311) or their timecode. Kdenlive
  and Resolve offer it.
  **Layman:** Film with two cameras and choose, moment by moment, which one is shown.
  Kind: feature.
  Source: user-design-2026-12-27.

## 1.6.0 — Shaping the picture

Layers, zoom, pan, crop and rotate, keyframes, colour, and the window's

view onto what edit scripts already do: transitions, speed and moving

titles. Motion tracking comes last here, as the least needed.

- 📋 [DEMO-0149] **Layer video: picture-in-picture, overlays and opacity.**
  Wanted by the Slipcase trailer (2026-10-10): the clip in a smaller
  window with rounded corners (mask plus alphamerge) and a soft drop
  shadow, over a background.
  User, 2026-10-10: the trailer's rounded window and shadow moved to
  0.8.0 as DEMO-0183; general layers stay here.
  **Layman:** Put one video or picture on top of another, such as a small window in the corner.
  Kind: feature.
  Source: user-request-2026-10-02.

- 📋 [DEMO-0151] **Zoom, pan, crop and rotate a clip.**
  Wanted by the Slipcase trailer (2026-10-10): a slow push-in on the
  whole window (scale with eval=frame), and a smooth zoom towards a
  point between two times (zoompan after a 2x upscale so it does not
  jitter, smoothstep easing).
  User, 2026-10-10: push-in and zoom-to-a-point moved to 0.8.0 as
  DEMO-0184; crop and rotate stay here.
  **Layman:** Move in close on part of the picture, follow it across the screen, or cut off the edges.
  Kind: feature.
  Source: user-request-2026-10-02.

- 📋 [DEMO-0154] **Animate any setting over time with keyframes.**
  Wanted by the Slipcase trailer (2026-10-10): a logo reveal, the
  picture scaled from 0.82 to 1.0 with ease-out while it fades in.
  User, 2026-10-10: the logo reveal moved to 0.8.0 as DEMO-0185; general
  keyframes stay here.
  **Layman:** Make a zoom, a position or a fade change smoothly from one moment to another.
  Kind: feature.
  Source: user-request-2026-10-02.

- 📋 [DEMO-0155] **Correct colour: brightness, contrast, saturation and looks.**
  Research 2026-11-03: also load LUT files (Shotcut, Kdenlive) and a
  vignette (editly).
  **Layman:** Make a clip lighter, richer or warmer, or give the whole film one look.
  Kind: feature.
  Source: user-request-2026-10-02.

- 📋 [DEMO-0218] **Pick and preview transitions between clips in the editor.**
  edit scripts already take `crossfade S NAME` with xfade's
  ready-made transitions (DEMO-0150). This puts the same list in the
  window, with a preview. No second transition engine.
  **Layman:** Choose how one scene changes into the next by clicking, and see it before saving.
  Kind: feature.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0219] **Change a clip's speed in the editor: slow motion, speed-up, freeze frame and reverse.**
  `speed` and `hold` exist in edit scripts (DEMO-0152). This adds
  them to the window, and adds reverse, which neither has yet.
  **Layman:** Make part of a video play slower, faster, backwards, or hold one moment still.
  Kind: feature.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0221] **Design titles and name bars in the editor: font, colour, position and simple animation.**
  Moving text exists in edit scripts (DEMO-0153). This is the
  window's view onto the same text stacks, with ready-made styles.
  **Layman:** Make styled titles and the name bars that sit at the bottom of the screen, by clicking.
  Kind: feature.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0251] **Make a blur, label or arrow follow something that moves on screen.**
  Kdenlive and Resolve. Low value for app recordings, which rarely
  move, so it comes late. Kdenlive's tracker downloads models; prefer a
  method with none.
  **Layman:** A blur or arrow follows a moving thing, so it stays over what it hides or points at.
  Kind: feature.
  Source: research-2026-10-16.

- 📋 [DEMO-0258] **Effects preview in real time: on the graphics card where possible, with rendered frames cached.**
  Keyframes are cheap to work out per frame. Measure preview frame
  rate and memory with several layers and effects.
  **Layman:** Colour, zoom and layers show at once while you adjust them, without stuttering.
  Kind: perf.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0269] **Picture tools (layers, colour, keyframes, transitions) fit the menus, with step counts measured and every tool easy to find.**
  Ready-made looks and presets so most tasks need no fine-tuning.
  Re-measure the earlier task counts too.
  **Layman:** Colour, zoom and layers are easy to find and quick to use, even for a beginner.
  Kind: ux.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0316] **Set a window's shadow, corner radius and inset.**
  Offered by Screen Studio. The look is fixed today.
  **Layman:** Adjust how the floating window looks.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0317] **Use your own picture as the background behind a clip's window.**
  Offered by Screen Studio. DEMO-0286 adds five drawn backgrounds
  only.
  **Layman:** Put a wallpaper or photo behind the window.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0318] **Motion blur on fast zooms, pans and slides.**
  Offered by Screen Studio. Builds on DEMO-0151 and DEMO-0154.
  **Layman:** Fast camera moves look smooth instead of choppy.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0319] **Speed ramps: a clip's speed eases from one rate to another.**
  Offered by Resolve (retime curves) and Shotcut. DEMO-0219 has
  fixed speeds only; uses DEMO-0154's easing.
  **Layman:** Slow down smoothly into a moment, then speed back up.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0320] **Smooth slow motion that makes the in-between frames.**
  Offered by Resolve (Optical Flow) and Final Cut Pro (Smooth
  Slo-Mo). ffmpeg's `minterpolate` may do it; unchecked.
  **Layman:** Slowed-down video stays fluid instead of jerky.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0321] **Hide a jump cut inside one shot with a blended transition.**
  Offered by Premiere (Morph Cut) and Resolve (Smooth Cut).
  **Layman:** A cut out of the middle of a shot does not visibly jump.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0322] **Stabilise shaky footage.**
  Offered by Resolve and Shotcut. Matters for imported video only
  (DEMO-0145).
  **Layman:** Steady a wobbly phone video.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0323] **Upscale a small video sharply.**
  Offered by Screen Studio. Resolve's Super Scale is unverified.
  **Layman:** A small recording looks crisp at a larger size.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0324] **Make one colour see-through in an imported clip (green screen).**
  Offered by Camtasia (Remove a Color) and Shotcut (Chroma Key).
  It keys footage the user brings; it records no webcam. After
  DEMO-0149.
  **Layman:** Remove a green backdrop from behind someone.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0325] **Select a person or object once and mask it through the clip.**
  Offered by Resolve (Magic Mask), Final Cut Pro (Magnetic Mask)
  and Kdenlive 25.04. Builds on DEMO-0251.
  **Layman:** Click a thing and apply an effect to it alone.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0326] **Adjustment layers: one effect applied to everything beneath it for a stretch.**
  Offered by Shotcut and Resolve.
  **Layman:** Change the look of several clips at once.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0327] **Video scopes: waveform, histogram, vectorscope and RGB parade.**
  Offered by Shotcut, OpenShot and Resolve. Goes with DEMO-0155.
  **Layman:** Graphs that show whether colour and brightness are right.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0328] **Automatic light and colour fix, and matching colour between clips.**
  Offered by Final Cut Pro (Enhance Light and Color, Match Color).
  **Layman:** One step makes clips look right and alike.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0329] **Fit a clip of another shape over a blurred, enlarged copy of itself.**
  Offered by editly (contain-blur). Today a clip of another shape
  is refused unless it plays in a window.
  **Layman:** A tall phone clip fills a wide frame without black bars.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0330] **Bring in Lottie and other animated vector graphics.**
  Offered by Resolve 20, Shotcut and Kdenlive (Glaxnimate).
  DEMO-0145 covers video and pictures only.
  **Layman:** Use animated icons and stickers made in design tools.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0331] **A library of ready-made animated titles and name bars.**
  Offered by ScreenFlow, Camtasia and Resolve. DEMO-0221 designs
  titles and DEMO-0245 saves your own; neither ships presets.
  **Layman:** Pick a finished title style instead of designing one.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0332] **An audio visualiser: bars or a waveform that move with the sound.**
  Offered by Camtasia, OpenShot and Resolve.
  **Layman:** Show the music or voice as moving shapes.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0511] **Fine colour grading: colour wheels, curves, and changes to one colour or one area only.**
  Wheels for the dark, middle and bright parts, curves for each colour, a
  key that picks one colour such as skin, and a shape that limits a change
  to part of the picture. Steps apply in an order the person sets. A split
  view shows before and after, and a grade can be copied to another clip.
  Builds on DEMO-0155, and works beside DEMO-0327 and DEMO-0328.
  **Layman:** Give a film the colour and mood you want, as professional editors do.
  Kind: feature.
  Source: user-design-2026-12-27.

- 📋 [DEMO-0512] **A film's colour changes can leave app recordings as they were.**
  On by default for a clip demoreel recorded: a look given to the whole
  film then changes camera clips only.
  **Layman:** Your app keeps its true colours when the rest of the film is given a look.
  Kind: feature.
  Source: user-design-2026-12-27.

- 📋 [DEMO-0513] **Picture effects: blur, sharpen, glow, film grain, lens distortion and vignette.**
  For a clip, a stretch of it, or an adjustment layer (DEMO-0326). Blurring
  an area to hide it is DEMO-0217's.
  **Layman:** Common effects to soften, sharpen or style a picture.
  Kind: feature.
  Source: user-design-2026-12-27.

- 📋 [DEMO-0514] **Reduce noise and flicker in filmed video.**
  Grainy pictures from a dark room, and the flicker of lamps on camera.
  Goes with stabilising (DEMO-0322) and upscaling (DEMO-0323).
  **Layman:** Video filmed in poor light looks cleaner.
  Kind: feature.
  Source: user-design-2026-12-27.

- 📋 [DEMO-0515] **Cut a clip to a shape, make its dark or bright parts see-through, and choose how layers blend.**
  Shape masks, a brightness key and blend modes. A round corner picture of
  a presenter is the first use. Goes with DEMO-0149, DEMO-0324 and
  DEMO-0325.
  **Layman:** Show a presenter in a circle, or lay one picture softly over another.
  Kind: feature.
  Source: user-design-2026-12-27.

- 📋 [DEMO-0516] **Draw rectangles, ellipses, lines and free shapes, and number the steps on screen.**
  Extends the callouts of DEMO-0233 with plain shapes and a counter that
  numbers itself.
  **Layman:** Draw simple shapes on the video, and mark steps 1, 2 and 3.
  Kind: feature.
  Source: user-design-2026-12-27.

- 📋 [DEMO-0517] **Ready-made movements, such as smooth and overshoot, with a curve to adjust them.**
  Belongs to keyframes (DEMO-0154). Also copy a movement to another layer,
  play it in reverse, repeat it, or bring in letters one by one. A
  movement can be saved with a title style (DEMO-0331).
  **Layman:** Make titles and zooms move nicely by picking a style, then fine-tune it if you like.
  Kind: feature.
  Source: user-design-2026-12-27.

- 📋 [DEMO-0518] **Record the pointer apart from the picture, so its size and movement can be changed afterwards.**
  The recording keeps the pointer's path and clicks beside the video, and
  the editor draws the pointer, larger, smoother or not at all. Needed by
  following the pointer in a tall version (DEMO-0220). Goes with
  DEMO-0236 and DEMO-0302. Highlighting the pointer is ruled out today, so
  DEMO-0141 settles it.
  **Layman:** Make the mouse pointer bigger, smoother or hidden after recording, without recording again.
  Kind: feature.
  Source: user-design-2026-12-27.

## 1.7.0 — Words and voices

Subtitles, then the features that need a local speech or voice model:

automatic subtitles, typed narration, editing by transcript, filler-word

removal and voice clean-up. Whether to take on a model, and which, is this

release's first decision; it would be demoreel's first heavy dependency,

and nothing here uses an online service. Idle-stretch removal sits here

too, as the other cut offered for approval.

- 📋 [DEMO-0222] **Subtitles: bring in or save an .srt file, edit its lines, and burn them into the picture.**
  Import and export .srt, edit text and times on the timeline, and
  choose between a separate subtitle track and burned-in text.
  Research 2026-11-03: read and write VTT, ASS and TTML as well as .srt.
  **Layman:** Add subtitles to a video, or use subtitles made elsewhere.
  Kind: feature.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0246] **Make subtitles automatically from the speech in a video.**
  CapCut is known for it. Needs a speech model, which would be
  demoreel's first heavy dependency. Local only, never an online
  service; whether and which model is the spec's to decide. Writes the
  subtitle item's .srt.
  **Layman:** Spoken words become subtitles without typing them.
  Kind: feature.
  Source: research-2026-10-16.

- 📋 [DEMO-0247] **Make a voice-over from typed text.**
  CapCut and Clipchamp. Lets a script narrate a demo with no one
  recording. Needs a local voice model (Piper and espeak exist; not
  checked). The spec decides whether, and which.
  **Layman:** Type what should be said, and the video gets a spoken narration.
  Kind: feature.
  Source: research-2026-10-16.

- 📋 [DEMO-0248] **Edit a video by editing its transcript: delete words and the video is cut to match.**
  Descript's defining feature, and a good fit for an agent, which
  edits text easily. Needs speech-to-text with word timings, the same
  model as automatic subtitles.
  **Layman:** Cut a video by deleting words from its written-out text.
  Kind: feature.
  Source: research-2026-10-16.

- 📋 [DEMO-0249] **Cut 'um', 'uh' and stutters from a voice-over, for the user to approve.**
  Descript. Its own guides warn that removing every one sounds
  robotic, so each cut is offered, not made, like DEMO-0157. Needs the
  transcript item's model.
  Design, 2026-12-27: also remove breaths.
  **Layman:** Remove the ums and stumbles from a recorded voice.
  Kind: feature.
  Source: research-2026-10-16.

- 📋 [DEMO-0250] **Clean up a voice in one step: less echo and room noise, clearer speech.**
  Descript Studio Sound and Resolve's audio tools use models. Goes
  beyond the hiss item. Find first how far ffmpeg's own filters get.
  **Layman:** Make a voice recorded in an ordinary room sound clear.
  Kind: feature.
  Source: research-2026-10-16.

- 📋 [DEMO-0157] **Cut out still and idle stretches automatically, for the user to approve.**
  Builds on `motion`. Nothing is removed until the user agrees.
  **Layman:** Find the boring parts where nothing moves, and offer to cut them out.
  Kind: feature.
  Source: user-request-2026-10-02.

- 📋 [DEMO-0259] **Speech and voice models load only when asked, are held to a memory cap and a thread limit, and are freed after.**
  Prefer the smallest model that does the job, and say its cost
  before it is downloaded. Runs at low priority. Other sessions share
  this machine's memory.
  **Layman:** Making subtitles or a narration never slows the editor or the rest of the computer.
  Kind: perf.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0270] **Subtitles, narration and transcript editing are easy to find and take few steps; a model download is explained before it starts.**
  Count the steps per task. Say in plain words what a model is, how
  big it is, and that it stays on this computer, before downloading it.
  **Layman:** Adding subtitles or a narration is quick and clear, with no surprises.
  Kind: ux.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0333] **Captions that light up each word as it is spoken.**
  Offered by Screen Studio, Camtasia and Remotion. Builds on
  DEMO-0222 and DEMO-0246.
  **Layman:** Animated captions in the style of short social videos.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0334] **Translate subtitles into other languages.**
  Offered by Premiere 25.2, Descript, Camtasia and Loom.
  **Layman:** One video, with captions in many languages.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0335] **Search footage by its spoken words or by what is in the picture.**
  Offered by Premiere (Media Intelligence), Final Cut Pro 12 and
  Resolve (IntelliSearch). Uses DEMO-0246's transcript.
  **Layman:** Find the moment where you said "save".
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0336] **Build a first cut from a written script.**
  Offered by Resolve 20 (IntelliScript).
  **Layman:** Paste a script, and the matching takes are laid out in order.
  Kind: feature.
  Source: research-2026-11-03.

- 💭 [DEMO-0349] **Dub the narration into another language.**
  Considered, not planned: no source showed dubbing itself, only
  translation (Descript). After DEMO-0247.
  **Layman:** The narrator speaks another language.
  Kind: feature.
  Source: research-2026-11-03.

## 1.8.0 — Out the door

Getting a film out: export presets, tall and square versions, background

export, smooth editing of long videos, recording from inside the editor,

and style kits for a series.

- 📋 [DEMO-0158] **Export presets: web video, GIF, WebM, and a choice of size and frame rate.**
  Research 2026-11-03: add an image sequence (Shotcut) and animated PNG
  (ScreenFlow); animated WebP is unverified.
  Design, 2026-12-27: tick several files to make from one edit, sound alone
  among them, and choose the format, encoder, quality, highest data rate
  and the part of the film. The window shows the same export as a command.
  **Layman:** Save the finished film in the right shape for where it is going, in one step.
  Kind: feature.
  Source: user-request-2026-10-02.

- 📋 [DEMO-0220] **Make tall (9:16) and square (1:1) versions of a film, keeping the important part in frame.**
  Choose which part of a wide frame to keep, per clip, with a sensible
  centre default. Ties to export presets (DEMO-0158).
  **Layman:** Make a version of a video for phone platforms like Shorts, Reels and TikTok.
  Kind: feature.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0231] **Export in the background, and queue several exports.**
  User, 2026-12-31: closing the window while a film is being saved asks
  whether to finish or cancel. No export outlives the window.
  **Layman:** Keep editing while a video saves, and save several versions in one go.
  Kind: feature.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0230] **Edit long and large videos smoothly, using lighter stand-in copies while editing.**
  Proxy copies made in the background, used for preview only. Export
  always reads the originals. Mind memory: other sessions share this
  machine (.claude/rules/finishing-commands.md).
  **Layman:** Long or large videos play smoothly while you edit, and the final film still uses the full-quality originals.
  Kind: perf.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0229] **Start a demoreel recording from the editor and land the clip on the timeline.**
  Calls the same recording engine as `demoreel record`, on a private
  display as always. The window is a front-end, not a second engine.
  **Layman:** Press record in the editor; the new recording appears in your film, ready to edit.
  Kind: feature.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0245] **Save a style kit (fonts, colours, intro, logo) as a reusable project or script, and apply it in one step.**
  CapCut templates, Clipchamp brand kits. It must stay a saved
  project or edit script, never a config file format or a per-app
  profile (CLAUDE.md scope ceiling).
  **Layman:** Give a series of videos the same look without setting it up each time.
  Kind: feature.
  Source: research-2026-10-16.

- 📋 [DEMO-0260] **Export on the graphics card's video encoder where it has one, with a software fallback; background exports run at low priority.**
  VAAPI or NVENC where present, libx264 otherwise, same picture
  quality either way within a measured margin. Proxy copies are cleaned
  up when no longer used.
  **Layman:** Videos save faster, and saving one never makes the editor sluggish.
  Kind: perf.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0271] **Saving a film for a named place (YouTube, a phone, a GIF) takes one step; the export menus flow and are easy to find.**
  Count the steps per export task, and re-measure the earlier ones.
  **Layman:** Saving a finished video for YouTube or a phone takes one click.
  Kind: ux.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0337] **Offer short clips cut from a long video, for the user to pick.**
  Offered by Descript. Nothing is cut until the user picks it.
  **Layman:** Get social-media snippets from a long demo.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0338] **Draft a title, description and chapter list for publishing.**
  Offered by Camtasia, Cap and Descript. Pairs with DEMO-0227.
  **Layman:** Text ready to paste into a video site.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0339] **Show where a platform's buttons and captions will cover the picture.**
  Offered by Screen Studio (Reel mode). Goes with DEMO-0220.
  **Layman:** See what a phone app's buttons would hide.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0340] **Exchange timelines with other editors through OpenTimelineIO or EDL.**
  Offered by Kdenlive 25.04 (OpenTimelineIO) and Shotcut (EDL).
  **Layman:** Finish a demoreel edit in Resolve or Kdenlive.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0341] **Apply one edit or preset to many files in one run.**
  Offered by Shotcut (batch encode) and Remotion. Sits with
  DEMO-0231.
  **Layman:** Process a folder of recordings the same way.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0342] **Make a film loop seamlessly, its end flowing into its start.**
  Offered by Screen Studio.
  **Layman:** A GIF that repeats without a visible jump.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0343] **Export with a see-through background.**
  Offered by Cap and Shotcut.
  **Layman:** Lay the result over something else in another editor.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0344] **Copy the finished video to the clipboard.**
  Offered by Screen Studio.
  **Layman:** Paste it straight into a chat.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0345] **Tone-map HDR sources to standard video.**
  Offered by Shotcut and Resolve. Matters once outside video can be
  imported (DEMO-0145).
  **Layman:** HDR phone clips do not look washed out.
  Kind: feature.
  Source: research-2026-11-03.

- 💭 [DEMO-0347] **Upload straight to a video site, only when the user asks.**
  Offered by Resolve and ScreenFlow. Considered, not planned: it
  sends the film off the machine, so each upload is the user's call.
  **Layman:** Publish without opening a browser.
  Kind: feature.
  Source: research-2026-11-03.

- 💭 [DEMO-0348] **Make many versions of one film from a table of words and pictures.**
  Offered by Remotion. Considered, not planned: it must stay an
  edit script and never become a config file format.
  **Layman:** One template, with a version made for each product.
  Kind: feature.
  Source: research-2026-11-03.

- 📋 [DEMO-0519] **A person can record their own screen or one window, by choice.**
  Decided by the user on 2026-12-27: recording stays private, on demoreel's
  own display, as it is now, and a person who wants to record their own
  screen can. It is never the default, never chosen by a script that does
  not name it, and the window says plainly that the real screen will be
  filmed. Changes the first rule of README and CLAUDE.md, so it goes
  through DEMO-0141.
  **Layman:** If you want to film your own screen you can, but demoreel never does it unless you ask.
  Kind: feature.
  Source: user-design-2026-12-27.

- 📋 [DEMO-0520] **Record a webcam, alone or beside an app.**
  Decided by the user on 2026-12-27: in by 2.0.0. The webcam becomes a clip
  of its own, lined up with the app's recording. README and CLAUDE.md rule
  it out today, so it goes through DEMO-0141.
  **Layman:** Film yourself while you show your app, and place your picture in the video.
  Kind: feature.
  Source: user-design-2026-12-27.

- 📋 [DEMO-0521] **A step can name the button or text it wants, instead of a position in the picture.**
  Such as clicking "Add task", or waiting until some words appear. Found
  through the app's accessibility information, or the page's own for a web
  page; an app that offers none keeps positions.
  **Layman:** Scripts keep working when an app's layout moves, and are easier to write.
  Kind: feature.
  Source: user-design-2026-12-27.

- 📋 [DEMO-0522] **Record a web page by giving its address.**
  Opens a browser on the private display with an empty profile of its own,
  so no tabs, bookmarks or logins show.
  User, 2026-12-31: demoreel may open the browser itself, for web
  addresses only. This is the one exception to "no per-app profiles".
  **Layman:** Type a website's address and record it, with nothing of yours in the picture.
  Kind: feature.
  Source: user-design-2026-12-27.

- 📋 [DEMO-0523] **Record at double sharpness, and in an app's light or dark look.**
  Two choices on the Record screen. Each is passed to the app the way its
  toolkit expects, and the window says so where an app ignores it.
  **Layman:** Sharper recordings for large screens, and a choice of light or dark.
  Kind: feature.
  Source: user-design-2026-12-27.

- 📋 [DEMO-0524] **Run a script one step at a time, and record one step again.**
  The Record screen shows each step as done, next or waiting. Takes of a
  step are kept side by side to choose from (DEMO-0241), and the chosen
  ones go to the timeline (DEMO-0229).
  **Layman:** When one step goes wrong, redo that step and not the whole recording.
  Kind: feature.
  Source: user-design-2026-12-27.

- 📋 [DEMO-0525] **Write the steps by using the app yourself while demoreel watches.**
  On the private display: each click and key becomes a step that can be
  edited. Goes with the item that lets a step name a button.
  **Layman:** Use your app once, and demoreel writes the script for you.
  Kind: feature.
  Source: user-design-2026-12-27.

- 📋 [DEMO-0526] **Set the pace of a whole script: typing speed, the pause after each step, and how the pointer glides.**
  Three settings for all steps, so none has to be edited. A step's own time
  still wins.
  **Layman:** Make a demo calmer or quicker with one setting.
  Kind: feature.
  Source: user-design-2026-12-27.

- 📋 [DEMO-0527] **When an export ends, show the file, run a command, or tell the AI.**
  The command is one the person typed, run as an argument list and never
  through a shell.
  **Layman:** Start a long export, and have something happen by itself when it is done.
  Kind: feature.
  Source: user-design-2026-12-27.

## 1.9.0 — Plug-ins

A plug-in system, and the features that suit it moved into plug-ins so each

can be updated on its own. "No plugins" is lifted with the other limits in

1.2.0 (DEMO-0141).

- 📋 [DEMO-0179] **A plug-in system, so new effects and steps can be added to the editor without changing demoreel itself.**
  User, 2026-10-10: plug-ins for video editing, some written by us.
  The point is that updating a plug-in does not mean updating the
  whole app. Needs "no plugins" lifted first (DEMO-0141). The editor
  spec (DEMO-0142) decides what a plug-in may do and how it is
  found, versioned and trusted.
  **Layman:** Anyone, us included, can write an add-on that gives the editor a new effect.
  Kind: feature.
  Source: user-request-2026-10-10.

- 📋 [DEMO-0180] **Ship the features that suit it as plug-ins, so each can be updated on its own.**
  User, 2026-10-10. Candidates are self-contained effects such as
  transitions (DEMO-0150) and moving backgrounds (DEMO-0178); the
  editor spec (DEMO-0142) picks which. Depends on the plug-in system
  (DEMO-0179).
  **Layman:** Parts of the editor update separately, so a fix to one effect does not need a new release of everything.
  Kind: refactor.
  Source: user-request-2026-10-10.

- 📋 [DEMO-0261] **Plug-ins load only when used, and one that is slow or memory-hungry is measured and named.**
  Each plug-in's start-up time, run time and memory are measured,
  and the editor reports the one that crosses a limit.
  **Layman:** A badly made plug-in cannot quietly slow the editor down.
  Kind: perf.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0272] **Finding, adding and removing a plug-in is easy, and a plug-in's features show up where a user would look for them.**
  Count the steps to add and remove a plug-in. A plug-in's commands
  appear in the same menus and search as built-in ones.
  **Layman:** Plug-ins are easy to add, and their features appear in the menus where you would expect them.
  Kind: ux.
  Source: user-request-2026-10-16.

## 2.0.0 — A full video editor

The finished editor, after 1.2.0 to 1.9.0 have built it (DEMO-0140, the
user's decision of 2026-10-01; split into those versions 2026-10-16).
What is left for 2.0.0 is proof: every feature usable by Claude Code from
the command line, accessibility, translation, testing on long projects, a
first-time user's run, and a last performance pass.

- 📋 [DEMO-0159] **Make the editor fully usable by keyboard, screen reader and magnifier.**
  A timeline is the hardest part to make accessible, so this is designed
  in from the spec, not added at the end. Extends DEMO-0090.
  **Layman:** Everyone can edit, including people who cannot use a mouse or see the screen well.
  Kind: accessibility.
  Source: user-request-2026-10-02.

- 📋 [DEMO-0160] **Translate the editor's own words.**
  Through the same catalogs, as docs/specs/DEMO-0060 § 4.10 already
  provides for the window.
  **Layman:** The editor speaks the same languages as the rest of demoreel.
  Kind: feature.
  Source: user-request-2026-10-02.

- 📋 [DEMO-0161] **Test the editor by recording it with demoreel, and on long projects.**
  **Layman:** Prove the editor works by filming it in use, and check it stays quick on a long film.
  Kind: test.
  Source: user-request-2026-10-02.

- 📋 [DEMO-0162] **Watch a first-time user make a short film, and fix what stops them.**
  Give them a few clips and one task, say nothing, and note every place
  they hesitate or ask. Each one becomes a fix, then the test repeats.
  User, 2026-10-16: opt-in usage logs, sent by email or GitHub issue in
  one click, add to the watched sessions (1.1.0); automatic sending is
  under consideration for 1.4.0.
  **Layman:** Someone new tries the editor while we watch, and everything they get stuck on is fixed.
  Kind: ux.
  Source: user-request-2026-10-02.

- 📋 [DEMO-0181] **Make every editor feature usable by Claude Code, from the command line or a script, not only through the window.**
  User, 2026-10-10: "I would like Claude Code to be able to fully
  use" the 2.0.0 editor. Every edit the GUI can make is reachable
  non-interactively, plug-ins included. A design rule for the editor
  spec (DEMO-0142), and a check in the gate.
  **Layman:** Claude Code can make any edit a person can, so videos can be produced without anyone clicking.
  Kind: feature.
  Source: user-request-2026-10-10.

- 📋 [DEMO-0262] **A last performance pass on a long real project: CPU, GPU and memory within budget, on a modest machine as well as this one.**
  Compare against every earlier version's figures and fix any that
  got worse. Profile the slowest steps rather than guessing.
  **Layman:** Before 2.0, prove the finished editor stays quick on a long film and on an ordinary computer.
  Kind: perf.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0273] **A last ease-of-use pass: every task's step count, the menu flow and how easy each feature is to find, against every earlier version's figures.**
  Fix any task that grew more steps than its earlier count. Pairs
  with the first-time user test (DEMO-0162).
  **Layman:** Before 2.0, check the whole editor is still easy and quick to use, now that everything is in it.
  Kind: ux.
  Source: user-request-2026-10-16.

- 📋 [DEMO-0364] **Ship the editor on Windows as well as Linux.**
  The user, 2026-11-09: the 2.0.0 editor, with its graphical
  interface, must be on Windows as well. A Windows installer, the
  editor's tests run on Windows, and a first-time user's run there.
  The toolkit choice (DEMO-0086) and the editor spec (DEMO-0142) must
  allow it. Recording stays Linux-only until after 2.0.0 (DEMO-0363).
  **Layman:** The full video editor installs and works on Windows too, not only on Linux.
  Kind: package.
  Source: user-decision-2026-11-09.

- 📋 [DEMO-0528] **An AI panel: ask for a change in words, then accept or reject each edit it suggests.**
  Decided by the user on 2026-12-27: it works with any AI service, not only
  Claude. Suggestions show on the timeline before anything changes, each
  with its reason, and a before-and-after view compares the two. Three
  modes: the person edits, both do, or the AI drives while the person
  watches and can take over. No service is set up, and nothing is sent,
  until the person chooses one; the panel says what is sent. The editor is
  complete without it, for a person working alone.
  **Layman:** Tell an AI what you want, see its suggestions, and keep only the ones you like.
  Kind: feature.
  Source: user-design-2026-12-27.

- 📋 [DEMO-0529] **Edit a film shot on a camera or phone from first cut to finished file.**
  Asked by the user on 2026-12-27: 2.0.0 is a general video editor as well
  as a demo tool. This item tests the whole path on real footage: long
  clips, H.265, ProRes and 10-bit files, changing frame rates, HDR and flat
  camera pictures, turned phone clips, sound recorded apart, and a project
  an hour long. What fails becomes an item. The parts are DEMO-0145,
  DEMO-0230, DEMO-0309, DEMO-0311, DEMO-0312 and DEMO-0345.
  **Layman:** Go out and shoot a film, then edit all of it in demoreel.
  Kind: feature.
  Source: user-design-2026-12-27.
