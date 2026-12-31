<!-- ants-spec-format: 1 -->
# DEMO-0142 — The editor: one project file, one list of commands, one picture engine

**Status:** accepted (2026-12-31).
**Kind:** implement.
**Source:** ROADMAP DEMO-0142 (user-request-2026-10-02; the interface design of 2026-12-27; § 3's decisions).
**Blocker for:** DEMO-0143, DEMO-0144, DEMO-0145, DEMO-0146, DEMO-0147, DEMO-0148, DEMO-0225, DEMO-0256, DEMO-0267, DEMO-0308, DEMO-0309, DEMO-0506, DEMO-0507.

Layman: this settles how the video editor saves its work, undoes it, shows it
and lets an AI do the same edits, before any of it is built.

## 1. Goal

demoreel 1.4.0 opens a video editor. `demoreel editor` shows the media, the
picture and a timeline; a person brings in any video or picture, cuts and
arranges it, watches it, undoes, saves the project and saves the film. An AI,
or a script, does every one of those things without a window, through
`demoreel project` and `demoreel render`, and a person with the project open
sees its edits arrive. The film saved is the film that was shown. Versions
1.5.0 to 2.0.0 add features to what this document fixes: the project file, the
commands, the journal and the engine. They do not replace them.

## 2. Problem

1. demoreel cannot save a half-finished edit. An `edit` script holds a list of
   scenes one after another (`make_film` draws them), so it has no tracks, no
   position in time and no place for a gap.
2. A film can only be seen by saving it. `make_film` builds ffmpeg filter
   graphs and runs them to a file. A graph cannot be changed while it plays,
   so it cannot serve a preview that follows each edit.
3. The recording window (DEMO-0086) runs `demoreel record` and holds no
   document. Nothing there can be undone, saved or shared with an AI.
4. Two ways of editing drift apart. If the window changed the project itself
   and the command line did it another way, a feature could work for a person
   and not for an AI. DEMO-0181 promises that never happens.
5. `demoreel` does not start on Windows: it imports `fcntl` at the top. The
   editor must run there by 2.0.0 (DEMO-0364).

## 3. Scope decisions (agreed with the user)

- **Ease of use is the first design goal** (user, 2026-10-02). Where two
  designs are close, the one a first-time user needs fewer steps for wins.
- **The interface design of 2026-12-27 is the target for 2.0.0**: six screens
  named Record, Edit, Motion, Color, Audio and Deliver. Each arrives with the
  version that builds its features (DEMO-0506). 1.4.0 shows Edit alone.
- **Every feature works for a person in the window and for an AI without one**
  (user, 2026-12-27).
- **Linux and Windows** (user, 2026-11-09). 1.4.0 ships on Linux; § 4.10 is
  what it owes Windows.
- **There is one demoreel, and the editor is an add-on package to it** (user,
  2026-12-31).
- **Closing the window while a film is being saved asks: finish, or cancel.**
  Nothing keeps running once the window is gone (user, 2026-12-31).
- **The window remembers choices such as shortcuts, never what to film**
  (user, 2026-12-31).
- **demoreel cuts nothing by itself.** README § What it will never do holds
  that limit and the others, and this document does not widen them.
- Decided here, by the writer, for the reasons § 8 gives: the project file is
  demoreel's own JSON, not OpenTimelineIO; undo and crash recovery are one
  journal; the engine is demoreel's own.

## 4. Design

### 4.1 Where it lives

```
demoreel                     the program, standard library only, as today
demoreel_editor/             the add-on, a Python package beside it
  system.py                  what differs between systems (§ 4.10)   standard library only
  model.py                   the project, its file and its journal   standard library only
  commands.py                every named command                      standard library only
  engine/                    pictures and sound for a moment         numpy, OpenGL (no window)
  window/                    the editor window                       PySide6
```

A layer imports only the layers above it in that list (INV-1).

`demoreel` gains three commands, whose functions import the add-on inside
their bodies:

```
demoreel editor [PROJECT]                 open the window
demoreel project PROJECT [COMMAND ...]    show or change a project
demoreel render PROJECT -o OUT            save the film
```

The add-on is looked for in one place: `demoreel_editor/` beside the program,
symlinks resolved, as `po/` is. The distro packages install it as
`/usr/share/demoreel/demoreel_editor/` from a second package,
`demoreel-editor`, which requires exactly its own version of `demoreel`.
Without the add-on, or without a library a command needs, the command exits 1
with one message naming the package, by `install_hint`'s route. `demoreel
project` needs no library beyond Python.

The program passes its own module to the add-on, so the add-on uses `tr`,
`trn`, `media_input`, `install_hint` and the event feed from the program and
keeps no copy of them.

### 4.2 The project

A project is one JSON file, `NAME.demoreel`, UTF-8, indented by one space, its
keys sorted, so that a version-control diff of an edit is short. The example is
laid out for reading, not as it is written.

```json
{
 "demoreel": "project",
 "format": 1,
 "next": 5,
 "film":  {"width": 1920, "height": 1080, "rate": "30"},
 "media": {"m1": {"path": "clips/opening.mp4", "kind": "video", "sound": true,
                  "width": 1920, "height": 1080, "length": "1001/50"}},
 "order": ["t2", "t3"],
 "tracks": {"t2": {"kind": "picture", "name": "Screen"},
            "t3": {"kind": "sound",   "name": "Music"}},
 "clips": {"c4": {"track": "t2", "media": "m1", "at": 0, "length": 300, "from": "0"}}
}
```

- **`film`** is the finished frame. `rate` is a whole number or a fraction
  such as `"30000/1001"`, held exactly.
- **Positions on the timeline are whole film frames.** `at` is a clip's first
  frame, `length` its number of frames, at least 1. So clips meet exactly and
  no sum of seconds can put a gap or an overlap between them.
- **`from` is where in the source the clip starts**, in seconds from the file's
  start, as an `edit` script's `from` is, held as an exact fraction in text
  (`"1001/30000"`).
- **Two clips on one track never overlap.** A command that would make them
  overlap is refused, or with `ripple=yes` moves the later clips along (§ 4.3).
- **`order` lists the tracks from the bottom up.** A picture track covers the
  ones before it. A sound track's place changes nothing in the film.
- **A video's own sound belongs to its clip**, at the clip's `volume`. It is
  not a second clip, so moving or cutting a clip cannot part it from its
  sound.
- **A track's `kind` is `picture` or `sound` in format 1.** Later versions add
  kinds, such as titles, captions and zooms.
- **A setting left out has its default**, which `model.py` holds in one table
  and `demoreel project PROJECT --defaults` prints. A clip's settings in
  format 1 are `volume` (0, in decibels up or down, over the range an `edit`
  script's `volume` takes), `speed` (1) and `fit` (`"inside"`: the whole
  picture, with bars where the shapes differ; or `"fill"`: no bars, the edges
  cut off). `speed` changes the sound as it does in an `edit` script.
- **A setting that changes over time is an object with a `keys` list**, from
  1.6.0 (DEMO-0154). Format 1 refuses one. It is named here so that no plain
  setting is ever an object.
- **Ids** are a letter and a number, from one count for all the letters. `next`
  holds the next number, and only an undo takes it back, so a deleted clip's id
  is not given to another. A command's result names the ones it made.
- **`media`** says what a file held when it was added: `kind` is `video`,
  `picture` or `sound`, and `length` is seconds, absent for a picture. A clip
  may not run past its media's length; a picture's clip may be any length.
- **A sound track plays only the sound** of what is on it, so a video there
  shows nothing. A picture track refuses media with no picture.
- **The film lasts to the end of its last clip.** Where no clip is, it is
  black and silent.
- **`path`** is relative to the project's folder where the file is under it,
  and absolute elsewhere.

**`format` goes up by one in every release that adds to the file.** A demoreel
opens every format up to its own, and saving writes its own. A higher format,
a field this format does not have, a value outside its range, or an id that
names nothing is refused with a message naming the place, and nothing is
opened. A project is never opened with part of it dropped.

Saving writes a new file beside the old one, syncs it, and renames it over.

### 4.3 Commands

**Everything that changes a project is a named command**, and nothing else is.
A click, a drag, a shortcut, a script and an AI all end in the same function.

```
clip.split c1 at=4.5
clip.trim c1 start=1.2 ripple=yes
media.add clips/opening.mp4
clip.add m1 track=t1 at=0
clip.delete c3 ripple=yes
clip.set c1 volume=-6
```

- A line is a name, then words in the order the command declares, then
  `key=value` pairs, split by `shlex` and written by `shlex.join`, so a line
  from `history` can be used in a script. A word is a pair only where its key is
  one the command takes. Any word can be given by its name, so a path that looks
  like a pair is `path=at=2.mp4`.
- A name is `thing.action`, in lower-case ASCII, never translated, as the
  words of an `edit` script are not. A name in use is never given another
  meaning. A plug-in's names will start with its own name and a colon
  (DEMO-0179); no built-in name holds a colon.
- **A moment** is seconds (`4.5`), `m:ss` or `h:mm:ss` with an optional
  fraction, or film frames (`135f`). It is a place in the film, and means the
  film frame on screen then. A place in a source is always the word `from`.
- **A command is a pure function** of the project and its own words:
  `apply(project, words) -> (project, made)`. It reads no file, no clock and
  no setting. `media.add` and `media.relink` need a file's length
  and shape: those are looked up first and handed to them. A relative path given
  to either counts from the folder the command is run in; the journal holds it
  as the project does.
- It works or it changes nothing. A refusal says what was wrong and what the
  command takes.

`commands.py` holds one table of them: name, words, defaults, one-line help.
`demoreel project --commands` prints it (`--json` for a program), the window's
search box searches it, and the window's menus are built from it. So a command
missing from the window or from the command line cannot happen by forgetting
(INV-5).

**1.4.0's commands.** Words in capitals are given in that order, and their
names are the same words in small letters. The rest have the default shown, or
must be given where none is, unless the row says otherwise.

| Command | Words |
|---|---|
| `project.new` | `width=1920 height=1080 rate=30` |
| `film.set` | any of `width= height= rate=`; a new rate is refused once a clip is placed |
| `media.add` | `PATH` |
| `media.remove` | `MEDIA`; refused while a clip uses it |
| `media.relink` | `MEDIA PATH` |
| `track.add` | `KIND name=`; it goes on top |
| `track.remove` | `TRACK`, with the clips on it |
| `track.move` | `TRACK to=`, its place in `order` from 1 |
| `track.set` | `TRACK name=` |
| `clip.add` | `MEDIA track= at= from=0 length= ripple=no`; `at` is the track's end, and `length` the rest of the media, or 5 seconds of a picture |
| `clip.move` | `CLIP`, either or both of `at= track=`, and `ripple=no` |
| `clip.split` | `CLIP at=` |
| `clip.trim` | `CLIP`, either or both of `start= end=`, and `ripple=no`; both are moments in the film |
| `clip.delete` | `CLIP ripple=no` |
| `clip.set` | `CLIP`, any of `volume= speed= fit=`, and `ripple=no`; a new speed keeps the same part of the source, so the clip's length changes |
| `range.delete` | `START END track= ripple=no`; every track unless one is named |

`ripple=yes` moves the later clips on the same track, to close a gap or to make
room.

`demoreel project PROJECT` alone prints the timeline as text, or with `--json`
the project as its file would hold it. With commands, each argument one whole
command (`"clip.split c1 at=4.5"`), or one a line from standard input (`-`), it
applies all of them or none, then prints the ids made. `undo`, `redo`, `save`
and `history` stand beside the commands there: they act on the journal, not on
the project's content. `save` saves even while a window has the project open.
`pack FOLDER` copies the project and its media into one folder (DEMO-0309).
`--as NAME` says who is editing; without it the name is `script`. The name `you`
is the window's, and refused.

### 4.4 The journal: undo, crash recovery and working together

Beside `NAME.demoreel` lies `NAME.demoreel-journal`, one JSON object a line,
only ever added to. Every change is written there, and synced, before it is
shown as done:

```json
{"n": 12, "who": "you", "command": "clip.split c1 at=4.5",
 "changes": [["clips", "c1", {"...": "before"}, {"...": "after"}],
             ["clips", "c9", null, {"...": "after"}]],
 "is": "<sha256 of the project after it>"}
```

- **A journal's first line holds only `n`, `format` and `is`**: the project it
  starts from. So a crash after the first edit still finds the saved project in
  it. `project.new` writes the project file and that line, and is not undone.
- `changes` lists each object that differs, as it was and as it is, `null` for
  one that was not there. `film`, `order` and `next` are listed whole, with
  `null` for the id. One function works it out by comparing the two projects,
  so no command writes its own undo.
- **Undo** adds a line, `{"n": 13, "undo": 12, ...}`, with the changes the
  other way round. **Redo** adds one too. Nothing is taken out of the file. A
  new edit after an undo ends what could be redone.
- **Undo takes back the last command, whoever made it.** The list shows who.
- **The project as saved is found by its hash.** `is` is the hash of the project
  as a save would write it. Lines after the last one whose `is` matches the
  project file, read and written again, are unsaved work. A journal in which no
  line matches belongs to another copy of the project: it is set aside as
  `NAME.demoreel-journal.old`, numbered where that name is taken, and a new one
  is started. While a window has the project open, no journal is set aside but
  by that window.
- **A journal from an older format** is matched and read in that format. The
  project is brought up to the new one after that, and a new journal is started,
  with any unsaved work as one line.
- **A last line cut short**, by a power cut, is dropped. Any other line that
  does not read ends the journal there, and the window says so.
- When a project is opened and its journal is over 5,000 lines or 20 MB, the
  oldest saved part is dropped and a new first line written, under the lock and
  only if no other program has the project open. Unsaved lines are never
  dropped.
- A drag writes one line, when it ends.

**Opening a project with unsaved work asks** whether to bring it back or go on
from the last save. Saying no sets the journal aside; it does not delete it.
Closing the window with unsaved work asks too: save, close without saving, which
sets the journal aside, or keep working. On the command line, `demoreel project`
refuses to change such a project until `--recover` or `--discard` says which.
While a window has the project open, the unsaved work is that window's: commands
go on top of it, and both options are refused.

**Two programs may work on one project at once.** Each change takes a lock on
the journal, reads the lines others added, applies its command to the result,
adds its line and lets go. A command that no longer fits, such as a split of a
clip someone deleted, is refused as any other is. The window watches the
journal and shows a new line as it arrives. This is how an AI edits a film a
person is watching, and it needs no server and no background program.

**Saving:** in the window, a person saves. A `demoreel project` command saves
too, before it lets the lock go, unless a window has the project open; then its
change waits, unsaved, with the person's own, and it says so. A window holds a
shared lock on `NAME.demoreel-open` for as long as it has the project open,
which is how the command knows. A lock left by a crash is let go by the system.

**`render`, `pack` and `demoreel project PROJECT` alone** use the project with a
window's unsaved work in it, so an AI that edits and then renders gets its own
edit. After a crash they refuse as a change does, until `demoreel project` is
told `--recover` or `--discard`.

### 4.5 The picture engine

One engine gives the finished picture of film frame N:

```
picture(project, n, size) -> texture     # the preview shows it, render copies it back
```

`demoreel render` and the preview both call it. There is no second way to draw
a film (INV-2).

**Decoding is a child ffmpeg for each clip**, started with `media_input`'s
arguments once the path is known to be a regular file, which `media_input` does
not check. It writes raw pictures to a pipe, with `-fps_mode passthrough`, since
by default ffmpeg repeats pictures to fill an uneven clip (38 became 121,
measured 2026-12-31). They are turned upright, with square pixels, in 8-bit
4:2:0 BT.709, or RGBA where the source has see-through parts. So the engine
reads what `edit` reads, under the same limits, a broken file can end only its
own child, and no video library is added.

- Each picture comes with its own time in the file, as an exact fraction:
  ffmpeg's `{ptsi} {tbi}`, counted from where the child was told to start.
  `{pts} {tb}` is rounded to the file's average rate, so an uneven clip would
  show wrong pictures (measured 2026-12-31).
- The picture for a film frame is the last one whose time is not after `from +
  (n - at) / rate * speed` by more than `TIME_SLACK`, as in `frame_at`. A `.mkv`
  rounds its times to a millisecond, and without the slack half the frames of a
  24000/1001 clip would come out one early (worked out from such times,
  2026-12-31). Before the file's first picture, the first one; after the last,
  the last. A child told to start between two pictures gives the later one
  first, so it is started far enough back to include the one on screen, as
  `pause_seek` does.
- Each child has a thread reading at most 8 pictures ahead. The child for the
  next clip starts a second before its turn.
- The pictures since the last keyframe are kept, within the budget in § 13, so
  a step back is a lookup.
- **While the playhead is being dragged**, the nearest picture that is ready
  is shown, and the exact one as soon as it is decoded. When it stops, the
  exact one always comes.

**Drawing is one OpenGL 3.3 compositor**, called through `ctypes`. Each layer is
a rectangle with its planes as textures, and the shader turns them to RGB. In
the window it draws in a context that shares with Qt's, on a thread of its own.
Where Qt gives it no OpenGL, as on the gate's display, it draws in the context
`render` uses and shows the picture copied back. `demoreel render` makes its
context with EGL's surfaceless platform, so it needs no display and no Qt. A
machine with no graphics card gets Mesa's software OpenGL, which is the same
compositor.

- The preview is drawn at the size it is shown, never larger than the film,
  and in a context shared with Qt's it is not copied back.
- For saving, the shader makes BT.709 4:2:0 planes too, and the film is tagged
  BT.709, or a player may guess other colours for a small one. So half as many
  bytes as RGB are copied back and nothing converts them after.

What this rests on was measured on 2026-12-31 with a prototype: 1080p H.264, a
keyframe every 250 frames, twelve threads and an RX 6600, on a machine busy
with other work.

| Milliseconds a frame | send to the card | draw | copy back |
|---|---|---|---|
| Card, 5 layers, 1080p | 6.1 | 0.7 | 6.8 |
| Card, 2 layers, 2160p | 6.3 | 0.9 | 44.3 |
| Software OpenGL, 3 layers, 1080p | 2.0 | 15.5 | 6.9 |

So a preview, which copies nothing back, fits 60 frames a second at five
layers. A jump to any frame took about 0.7 seconds, the same through a child
ffmpeg as through the PyAV library, since nearly all of it is decoding from
the last keyframe.

### 4.6 Sound

The mixer gives 48 kHz stereo in 32-bit floating point for any stretch of the
film, by adding the clips' sound at their volumes. It is clipped to the range
at the very end and nowhere before. Preview plays it and the saved film stores
it: one mixer, as there is one compositor. While playing, the sound card's
clock leads and the picture follows it: a late picture is skipped, and the
sound never waits.

### 4.7 Saving the film

`demoreel render PROJECT -o OUT` draws every frame in turn and hands them to
an ffmpeg with the video settings `edit` uses, so a film has the same quality
by either route. `OUT` follows `finishing_output`'s rules. It writes to a part
file and renames it when the count of frames in it is right. With `--events`
it reports on standard output as `record --events` does (DEMO-0086 § 4.3),
with one more event:

```
{"event": "frames", "done": <int>, "of": <int>}
```

The window runs this same command as a child process, with the project as it was
at that moment on its standard input (`demoreel render - --events -o OUT`, run
from the project's folder). So the person goes on editing, and the film is the
one they asked for.

Closing the window while a film is being saved asks: **Finish the film, then
close**, **Cancel the film and close**, or **Keep working**. The first hides
nothing: the window stays, with the progress, until the film is done. If the
window dies, `--events` tells the child, as it tells a recording. Where a
recording then finishes its video, `render` stops its ffmpeg and removes its
part file: on SIGHUP, and on an event that cannot be written.

### 4.8 The window

The Edit screen, from the design: media on the left, the picture in the
middle, the chosen clip's settings on the right, the timeline below, and one
line at the bottom showing the last command and who made it.

- **Coral marks what the person did (`you` in the journal), teal what an AI
  did**, which is every other name, and the words give the name: nothing is told
  by colour alone.
- **DEMO-0086 § 4.6 governs** names, focus, announcements, and sizes that
  follow the system font. The desktop's light, dark and high-contrast choice
  is followed.
- **At 1280x720, or at double text size, every control can still be reached.**
  Media and settings become tabs beside each other when both do not fit. The
  timeline scrolls inside itself. Nothing is cut off.
- **The timeline is reached by keyboard and read by a screen reader**: the
  arrow keys move from clip to clip, and each clip says its name, its track,
  where it starts and how long it is. DEMO-0159 checks this with people; the
  shape has to be right from the start, because a drawn timeline has no names
  unless it is built with them.
- **Making a project names it at once**, in `Videos/NAME/` unless told
  otherwise. There is no unnamed project, so the journal always has a place.
- **A search box finds every command** by its plain title or its name, and
  shows its shortcut (DEMO-0308).
- **Nothing on the window's thread waits** for a decoder, a drawing, a disk or
  a child, as DEMO-0086 INV-13 says.

| Common task | Steps in 1.4.0, at most |
|---|---|
| Start a project from a video file | 3 |
| Split at the playhead | 1 |
| Delete a clip and close the gap | 2 |
| Undo | 1 |
| Save the film with the usual settings | 2 |

A step is a click, a drag or a key press. DEMO-0267 measures them, and later
versions may not raise them.

### 4.9 What is remembered

The window keeps one JSON file, `editor.json`, in demoreel's folder under
`XDG_CONFIG_HOME` (`%APPDATA%` on Windows): changed shortcuts, the last few
projects, and the window's layout. It never holds a choice of what to film. No
command reads it: `demoreel project` and `demoreel render` do the same thing
whatever it says. Deleted or unreadable, the window starts with its defaults
and says nothing was found to be wrong, or what was.

### 4.10 What 1.4.0 owes Windows

The add-on touches the system in one module, `demoreel_editor/system.py`: file
locks, folders, telling a child its parent has gone, making OpenGL without a
window, and how a raw picture's time reaches the engine (§ 15). Everything else
in it is the same on both. The program's own top-level imports of Linux-only
modules, and top-level calls such as `os.getuid`, move inside the functions that
use them, so that `demoreel --help` runs on Windows. Recording stays on Linux:
its private display does not exist elsewhere. DEMO-0364 packages it, with an
ffmpeg beside it.

### 4.11 The order of building

1. DEMO-0144 with DEMO-0507, DEMO-0148 and DEMO-0225: the project, commands
   and journal, used through `demoreel project`.
2. DEMO-0145, then the engine and `demoreel render` (DEMO-0147, DEMO-0256).
3. DEMO-0146 with DEMO-0506 and DEMO-0308: the window over both.
4. DEMO-0309, DEMO-0143 and DEMO-0267.

An AI can edit and save a film after step 2, before there is a window.

## 5. Invariants

- **INV-1** — `demoreel project` needs nothing beyond Python's standard
  library, and every command that is not `editor`, `project` or `render` runs
  as before with the add-on absent. Without it, or without a library they
  need, those three exit 1 with one message naming what to install.
  *Test:* `ci.sh` step `the editor: the command line needs no add-on` —
  PySide6 and numpy each replaced by a module that raises `ImportError`;
  `demoreel project` makes a project and splits a clip; then the add-on's
  folder taken away.
  *Breaks when:* `model.py` or `commands.py` imports a library, or `demoreel`
  imports the add-on at its top.

- **INV-2** — The picture shown for a film frame is the picture saved for it.
  *Test:* `ci.sh` step `the editor: the film is what was shown` — a project of
  two picture tracks, a still and a clip of another shape; for 20 frames, the
  engine's picture against the same frame of the saved film, turned back to
  RGB, differs by no more than the encoder alone makes it, measured on the
  same pictures encoded by themselves.
  *Breaks when:* `render` draws through ffmpeg filters or a second compositor.

- **INV-3** — Film frame N shows the source picture that is on screen at that
  moment, for a clip whose frame rate differs from the film's, whose rate is
  uneven, or that starts between two pictures; and a saved film has exactly
  the number of frames its timeline has.
  *Test:* `ci.sh` step `the editor: the right frame` — clips with their frame
  number drawn on them, at 24000/1001, 25 and uneven, in a film of 30, and a
  24000/1001 `.mkv` in a film of its own rate, one even and one uneven clip with
  a `from` between two pictures; the number read from each saved frame against
  the one worked out with `fractions`.
  *Breaks when:* a time is held as a float and rounds to the frame before, or
  the slack or `{ptsi}` of § 4.5 is dropped.

- **INV-4** — A project that is not wholly understood is not opened.
  *Test:* `ci.sh` step `the editor: a project it cannot read` — one file each
  for a higher `format`, an unknown field, an unknown track kind, a clip on a
  track that is not there, two clips that overlap, a length of 0, and a `keys`
  object; each is refused with a message holding the place, and the file is
  unchanged.
  *Breaks when:* the reader skips what it does not know. A later save would
  then lose it.

- **INV-5** — Every command in the table can be run by `demoreel project` and
  is found by the window's search box, and the window changes a project by no
  other route.
  *Test:* `ci.sh` step `the editor: one list of commands` — each name in the
  table run on a small project; the search box asked for each; and the
  window's source walked for any call into `model.py` that writes.
  *Breaks when:* a menu item changes the project itself.

- **INV-6** — Undoing any command but `project.new` gives back the project as it
  was, byte for byte, and redoing gives the project after it.
  *Test:* `ci.sh` step `the editor: undo` — each command once, then 300
  commands chosen by a seeded generator, undone one by one and redone,
  comparing the written project each time.
  *Breaks when:* a command changes a part of the project the comparison does
  not look at.

- **INV-7** — A change that was shown as done survives a kill, a crash or a
  cut last line, and the project file itself is written only by a save.
  *Test:* `ci.sh` step `the editor: after a crash` — a stand-in for the
  window, holding `NAME.demoreel-open`, killed with
  SIGKILL straight after its third command says it is done; the project file
  is unchanged, and `--recover` gives all three. Then the journal cut in the
  middle of its last line: two.
  *Breaks when:* the command is reported before the journal is synced, or an
  autosave writes the project.

- **INV-8** — Two programs changing one project lose nothing: every command
  either is in the journal, applied after the one before it, or was refused.
  *Test:* `ci.sh` step `the editor: two at once` — two processes adding 50 clips
  each to their own track; 100 clips, a line for each, and each line's `is` the
  hash of replaying the changes up to it.
  *Breaks when:* a program applies a command to the project it read earlier
  without reading the new lines under the lock.

- **INV-9** — A project is data. Opening one runs nothing, fetches nothing and
  reads no file but its own journal and the media it names, and that media only
  if it is a regular local file, under `media_input`'s limits: never a playlist.
  *Test:* `ci.sh` step `the editor: a project from a stranger` — a project whose
  media are an `http:` address, a `concat:` line, a playlist naming a second
  file, and a named pipe, each given to `media.add`, and written into a project
  that `demoreel render` is run on; `strace` shows no connection and no open of
  the second file, and it does not hang.
  *Breaks when:* a path reaches a decoder without `media_input`'s limits.

- **INV-10** — What the window remembers changes no command, and is never a
  choice of what to film.
  *Test:* `ci.sh` step `the editor: what it remembers` — `demoreel project`
  and `render` run under `strace` do not open `editor.json`; the names the
  window writes there are compared with a literal list.
  *Breaks when:* a default is read from it by `commands.py` or the engine.

- **INV-11** — No program outlives the window, and a film that was not
  finished leaves no file under its name.
  *Test:* `ci.sh` step `the editor: closing while a film is saved` — each of
  the three answers, and the window killed; the processes left and the files
  in the folder are listed after each.
  *Breaks when:* the child is started without the parent-death signal, or
  writes to its output's own name.

- **INV-12** — Every clip on the timeline can be reached by keyboard and has
  an accessible name with its track, start and length; every control has a
  name.
  *Test:* `ci.sh` step `the editor: every clip and control is named and
  reachable`, offscreen, as DEMO-0086 INV-11's step does.
  *Breaks when:* the timeline is one drawn widget with no accessible children.

- **INV-13** — Each task in § 4.8's table takes no more steps than it says.
  *Test:* `ci.sh` step `the editor: steps for each common task`, mouse and key
  events counted, offscreen.
  *Breaks when:* a task gains a dialog.

- **INV-14** — The window's thread never waits for a decoder, a drawing, a
  disk or a child.
  *Test:* `ci.sh` step `the editor: the window never waits` — a stand-in
  decoder that sleeps 5 seconds; a timer on the window's thread is never more
  than 100 ms late.
  *Breaks when:* a picture is fetched inside a paint or a slider's signal.

## 6. Failure modes

- **A media file has moved or gone.** The project opens. Its clips show a
  plain picture naming the file, the window offers to find it
  (`media.relink`), and `render` refuses, naming every missing file.
- **A media file has changed since it was added**, and is now shorter than a
  clip needs: the clip holds its last picture, and the window and `render`
  both say so.
- **The journal cannot be written** (disk full, folder read-only): the command
  is refused and the project on screen stays as it was. A project in a
  read-only folder opens to be watched and saved as a film, not to be edited.
- **The project's drive has no file locks**, as some network drives have not:
  the project opens to be watched and saved as a film, not to be edited, and
  says so.
- **The decoder or the drawing fails for one frame:** the preview shows the
  last good picture and says what failed. `render` stops with the message and
  leaves no film.
- **No graphics card, or its driver fails:** the compositor starts again on
  software OpenGL, the window says the preview will be slower, and the film is
  the same.
- **The machine cannot keep up:** pictures are skipped, never the sound, and
  the window says the preview is behind. The saved film skips nothing.
- **The project file is changed by another program**, such as a version-control
  checkout, while the window has it open: its hash no longer matches, and the
  window asks whether to go on with what it shows, which saves it over the file
  at once, or open the file again, which sets the journal aside.
- **Two copies of a project, one journal:** the copy has no journal beside it
  and starts one. Nothing is shared by accident, since a journal is found by
  name and checked by hash.
- **A shared project shows more than the film:** the journal holds deleted
  titles and paths. `pack` leaves it out, and README says to send a packed
  folder rather than the project's own.

## 7. Tests

Each step INV-1 to INV-14 names is new in `ci.sh`. INV-1 to INV-11 need no
display. INV-1, INV-4, INV-6 to INV-8 and the command-line half of INV-5 need
Python and ffmpeg only and always run. The rest skip where a library is missing,
and are counted on the gate's last line. Each is seen failing first against the
breach its clause names.

INV-6's 300 commands use a fixed seed and print it, so a failure can be
repeated.

DEMO-0256 measures what the gate cannot on a shared machine: start-up time,
preview rate and memory, by the prototype's method (§ 4.5).

## 8. Alternatives considered (and rejected)

- **Extend the `edit` script instead of a project file.** It is a list of
  scenes one after another, written by hand, and read by an engine that saves
  only. Tracks, gaps, ids and undo would change what it means for everyone who
  has one. `edit` stays as it is.
- **OpenTimelineIO as the project file.** It is meant for exchange: what an
  effect's settings mean is left to each program, so every setting of ours
  would sit in its free-form part, and its Python package has no wheel for
  Python 3.14. DEMO-0340 exports it.
- **SQLite as the project file.** Safe against crashes by itself, but nobody
  can read a change in it, a version-control diff shows nothing, and an AI
  cannot look at it without a program.
- **Seconds on the timeline.** Adding up fractions of a second is how the
  finishing commands once lost and gained frames at joins
  (`.claude/rules/finishing-commands.md`). Whole frames cannot.
- **Each command writes its own undo.** One that forgets a field fails
  silently. Comparing the two projects cannot forget.
- **A server the window runs, for an AI to talk to.** It is a second way in,
  needs a port or a socket and a rule about who may use it, and is gone when
  the window is closed. The journal works either way.
- **PyAV to decode, and its own x264 to save.** No faster to jump (§ 4.5). It
  is another library to install, not found in Fedora's packages, and its
  ready-made form brings a second ffmpeg with other codecs than the one `edit`
  uses.
- **MLT or GStreamer Editing Services as the engine.** Both have tracks and
  effects ready. MLT's ready-made Windows module is built for another Python
  than PySide6's, MLT draws layers on the processor by default, and in both,
  each effect the design asks for that they lack would be a plug-in in C.
- **libmpv for the preview.** It has no timeline: a film of several tracks
  would be one filter graph, rebuilt at each edit.
- **ffmpeg filters to save and a compositor to preview.** Saving is faster,
  but the two would draw scaling, edges and text differently, and every
  feature would be built twice.
- **Qt's painter instead of OpenGL.** It draws anywhere and is about as fast
  at 1080p, but a keyframed effect such as blur, colour or a mask on every
  pixel is what a shader does and a painter cannot.
- **Qt's own OpenGL for `render`.** Qt gave no context without a display, nor
  on `Xvfb` (measured 2026-12-31).
- **One program file, as today.** The recorder must run with Python alone. A
  window, an engine and a compositor in the same file would be read, loaded
  and shipped to people who only record.

## 9. Out of scope

- Titles, zooms, keyframes, colour, layers' opacity and transitions — 1.6.0
  (DEMO-0149, DEMO-0151, DEMO-0154, DEMO-0155, DEMO-0218, DEMO-0221).
- Waveforms, the media library, snapping, groups, versions, notes and track
  switches — 1.5.0 (DEMO-0224, DEMO-0226 to DEMO-0228, DEMO-0508, DEMO-0509).
- Export presets and a queue of exports — DEMO-0158, DEMO-0231.
- Lighter stand-in copies of large videos — DEMO-0230.
- Recording from the editor — DEMO-0229. `demoreel window` stays as it is.
- What a plug-in may do and how it is kept safe — DEMO-0179, which needs its
  own spec.
- The AI panel and which AI services it can use — DEMO-0528, which needs its
  own spec. It will edit through § 4.3 and nothing else.
- The Windows package — DEMO-0364.
- Opening an `edit` script as a project — deferred; not yet queued.

## 10. What checks this

| Rule | What catches a breach |
|------|----------------------|
| INV-1 | `ci.sh` step `the editor: the command line needs no add-on` |
| INV-2 | `ci.sh` step `the editor: the film is what was shown` |
| INV-3 | `ci.sh` step `the editor: the right frame` |
| INV-4 | `ci.sh` step `the editor: a project it cannot read` |
| INV-5 | `ci.sh` step `the editor: one list of commands` |
| INV-6 | `ci.sh` step `the editor: undo` |
| INV-7 | `ci.sh` step `the editor: after a crash`; a power cut itself, **nothing** — a disk that lies about a sync cannot be tested here |
| INV-8 | `ci.sh` step `the editor: two at once` |
| INV-9 | `ci.sh` step `the editor: a project from a stranger` |
| INV-10 | `ci.sh` step `the editor: what it remembers` |
| INV-11 | `ci.sh` step `the editor: closing while a film is saved` |
| INV-12 | Partial: `ci.sh` step `the editor: every clip and control is named and reachable`; what a screen reader says aloud is DEMO-0159's |
| INV-13 | `ci.sh` step `the editor: steps for each common task` |
| INV-14 | Partial: `ci.sh` step `the editor: the window never waits` covers a slow decoder, not every call |
| § 4.8, readable at 1280x720 and at double text size | DEMO-0267's check, on pictures of the window at both |
| § 4.10, Windows | **nothing** until DEMO-0364 — no Windows machine runs the gate |

## 11. Cross-doc impact

- `README.md`: the three commands, the project file and the journal; how to
  share a project; § What it will never do says "will" of things 1.4.0 makes
  true.
- `CLAUDE.md` § State: the add-on beside the one file, and its libraries.
- `docs/specs/DEMO-0068-linux-packages.md`: the second package.
- `docs/specs/DEMO-0086-recording-window.md`: § 4.3's feed serves `render` too,
  with `frames`. The recording window still remembers nothing.
- `docs/specs/DEMO-0060-translation-catalogs.md`: `./ci.sh --pot` reads the
  add-on's files too.
- `packaging/install.sh`: installs the add-on beside the program, as it does
  `po/`.
- `ci.sh`: the linter, the documented-flags check and tab completion reach the
  add-on.

## 12. Cold-eyes loop log

Rows live in `../reviews/DEMO-0142-editor-loop-log.md`.

## 13. Resource cost

- **Libraries:** PySide6 for the window, numpy to mix sound, and libEGL with
  Mesa for `render`. Only the add-on needs them. ffmpeg 6.1 or later, which
  gives each raw picture's time.
- **Memory:** decoded pictures are held to 1 GiB in all, and the ones furthest
  from the playhead go first. A 1080p picture is 3 MB, so that is about 340 of
  them.
- **Processes:** at most 8 decoders at once. A film with more clips on screen
  than that draws them in turns, more slowly.
- **Disk:** the journal, held to § 4.4's limit. No cache in 1.4.0.

## 14. Migration / compatibility

`format` starts at 1. Each release that raises it ships a function from the
one before, and `ci.sh` keeps one project of every format and opens them all.

## 15. Open questions

- **How fast saving is.** The prototype saved three 1080p layers at 17 frames
  a second, copying RGB back and converting it on the processor. § 4.5's
  planes are meant to remove that cost, and nobody has measured them.
  DEMO-0256 does. If a film still takes longer to save than to play, the copy
  is the first place to look.
- **How a raw picture's time reaches the engine on Windows.** On Linux,
  ffmpeg's `-stats_enc_pre` writes it to a second pipe (checked). Windows
  children cannot be given a second pipe by number, so DEMO-0364 finds another
  way, such as a file.
