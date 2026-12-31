# demoreel

**Record a video of an app running, without filming your desktop.**

Install and first recording in your language:
[Afrikaans](docs/quickstart/af.md) ·
[العربية](docs/quickstart/ar.md) ·
[简体中文](docs/quickstart/zh_CN.md) ·
[繁體中文](docs/quickstart/zh_TW.md) ·
[Nederlands](docs/quickstart/nl.md) ·
[Français](docs/quickstart/fr.md) ·
[Deutsch](docs/quickstart/de.md) ·
[עברית](docs/quickstart/he.md) ·
[Italiano](docs/quickstart/it.md) ·
[日本語](docs/quickstart/ja.md) ·
[한국어](docs/quickstart/ko.md) ·
[Polski](docs/quickstart/pl.md) ·
[Português do Brasil](docs/quickstart/pt_BR.md) ·
[Русский](docs/quickstart/ru.md) ·
[Español](docs/quickstart/es.md) ·
[Українська](docs/quickstart/uk.md)

![KCalc, driven by demoreel: a click on its display, then 1234*5678 and Return, then /2 and Return](docs/media/readme-demo.webp)

Made by demoreel itself, with scripted steps, then turned into this looping
picture with ffmpeg:

```sh
demoreel record -o kcalc.mp4 -d 3 -s 800x500 -r 15 --settle 10 --cursor \
  -a 'wait 1' -a 'click 400 80' -a 'type 1234*5678' -a 'key Return' \
  -a 'wait 1' -a 'type /2' -a 'key Return' -- kcalc
ffmpeg -i kcalc.mp4 -c:v libwebp_anim -q:v 80 -loop 0 readme-demo.webp
```

## In plain words

**What it does.** You name an app. demoreel opens it out of sight, records
it, and gives you back a video file of that app, or one picture of it. Nothing
else from your screen gets in: no other windows, no notifications, no
magnifier lens sliding around. It can then trim the video, join clips and add
a line of text.

**Who it is for.** Anyone who needs a short video of a Linux desktop app — for
a project page, an app store listing or a bug report — without setting up a
screen recorder. You can run it yourself at a terminal. It is also built to be
driven by Claude Code, so you can ask for a demo video and get one without
touching a recording tool yourself.

**How to try it.** [Install](#install) it, then run these two lines:

```sh
demoreel check
demoreel record -o demo.mp4 -d 10 -- kate
```

The first says whether your machine can record. The second records Kate, a
text editor, for ten seconds into `demo.mp4`. Swap `kate` for any app you
have. [Quick start](#quick-start) goes further. If you would rather press
buttons, `demoreel window` does the same in a window — see
[The window](#the-window).

## What you get

One `.mp4` file by default. Just the app, filling the frame. Or, with `demoreel shot`, one
`.png` picture of it — see [Taking a picture](#taking-a-picture). A video can
then be cut, joined to others and given a line of text — see
[Finishing a recording](#finishing-a-recording).

The video is **silent** unless you ask for the app's own sound with
`--audio` — see [`--audio`](#--audio-the-apps-own-sound). Either way, the app's
sound never plays on your speakers, as long as the `pactl` program is there
(see [Install](#install)). A film made from recordings keeps their
sound, and can have one music track under it and sounds at chosen moments —
see [Sound and music](#sound-and-music).

## Install

From 0.9.0 on, every release carries a package for Debian, Ubuntu, Fedora,
openSUSE and Arch. The package brings the programs demoreel needs to record,
from your distro's own repositories; sound needs one more, under **For sound** below.
It installs the manual page, tab completion (the Tab key finishes a command for
you) and an entry in your applications menu that opens [the window](#the-window).
For any other distro, see [Install from source](#install-from-source).

**To get each new version with your system's updates**, add demoreel's
repository on the openSUSE Build Service instead of downloading a file:
<https://download.opensuse.org/repositories/home:/milnet:/demoreel/>. It has
a folder for openSUSE Tumbleweed and Leap 16.0, Fedora 44 and 45, Debian 12
and 13, Ubuntu 22.04, 24.04 and 26.04, Arch and Mageia 10. The commands are
under [Install from the Build Service](#install-from-the-build-service).

**1. Download the package for your distro** from the
[latest release](https://github.com/milnet01/demoreel/releases/latest): the
`.deb` for Debian and Ubuntu, the `.rpm` for Fedora and openSUSE, or the
`PKGBUILD`, Arch's build recipe.

**2. Install it.** In the folder you downloaded it to, one line for your
distro:

```sh
# Debian and Ubuntu
sudo apt install ./demoreel_*_all.deb
# Fedora
sudo dnf install ./demoreel-*.noarch.rpm
# openSUSE
sudo zypper install --allow-unsigned-rpm ./demoreel-*.noarch.rpm
# Arch
makepkg -si
```

The package is not signed, which is why openSUSE needs
`--allow-unsigned-rpm`.

**On openSUSE and Fedora, the distro's own ffmpeg cannot write the video.** It
leaves out libx264, the part that writes H.264, the usual kind of web video.
Take ffmpeg from Packman on openSUSE,
or from RPM Fusion on Fedora:

```sh
# openSUSE Tumbleweed
sudo zypper addrepo -cfp 90 https://ftp.gwdg.de/pub/linux/misc/packman/suse/openSUSE_Tumbleweed/ packman
sudo zypper install --from packman --allow-vendor-change ffmpeg
# openSUSE Leap 16.0
sudo zypper addrepo -cfp 90 https://ftp.gwdg.de/pub/linux/misc/packman/suse/openSUSE_Leap_16.0/ packman
sudo zypper install --from packman --allow-vendor-change ffmpeg
# Fedora
sudo dnf install https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm
sudo dnf swap ffmpeg-free ffmpeg --allowerasing
```

zypper asks whether to trust Packman's signing key the first time. Answer
`a`, to trust it always.

**3. Check it.**

```sh
demoreel check
```

It records nothing. It says `ready`, or names what is missing and the command
that installs it, or says it could not tell and why.

**To remove it**, use your package manager:

```sh
# Debian and Ubuntu
sudo apt remove demoreel
# Fedora
sudo dnf remove demoreel
# openSUSE
sudo zypper remove demoreel
# Arch
sudo pacman -R demoreel
```

**For apps that need the graphics card**, `--gpu` needs four more programs.
The Debian, Ubuntu, Fedora and openSUSE packages bring them. On Arch, or after
an install from source, install them yourself:

```sh
# openSUSE
sudo zypper install cage xwayland wlr-randr wf-recorder
sudo zypper install --from packman --allow-vendor-change libavcodec62
# Debian and Ubuntu
sudo apt install cage xwayland wlr-randr wf-recorder
# Fedora
sudo dnf install cage xorg-x11-server-Xwayland wlr-randr wf-recorder
# Arch
sudo pacman -S cage xorg-xwayland wlr-randr wf-recorder
# Mageia, which has no package for cage, wlr-randr or wf-recorder
sudo dnf install x11-server-xwayland
```

**On openSUSE, run the `libavcodec62` line however you installed.** It
takes wf-recorder's video library from Packman, added above for ffmpeg.
openSUSE's own build of it has no libx264. If wf-recorder loads a newer
library, `demoreel check` names the package to install instead.

**For sound**, demoreel needs `pactl`. With it, a recorded app's sound never
reaches your speakers, and `--audio` can put that sound in the video:

```sh
# openSUSE
sudo zypper install pulseaudio-utils
# Debian and Ubuntu
sudo apt install pulseaudio-utils
# Fedora and Mageia
sudo dnf install pulseaudio-utils
# Arch
sudo pacman -S libpulse
```

## Quick start

Run `demoreel` from any folder. Without `-o`, the video lands in the folder you
run it from, named after the app and the time.

```sh
# record Kate for 30 seconds, into a file named after the app
demoreel record -- kate

# choose the filename and how long to record
demoreel record -o demo.mp4 -d 20 -- kate

# watch it, in your usual video player
xdg-open demo.mp4

# show the app being used, not just sitting there
demoreel record -o demo.mp4 -d 20 --cursor \
  -a 'wait 2' -a 'click 400 300' -a 'type hello' -a 'key Return' -- myapp

# record until you say stop, rather than for a set time
demoreel record -o demo.mp4 -d 0 -n mydemo -- myapp &

# ...then, in the same or another terminal:
demoreel stop mydemo
```

`stop` works straight away, even on the very next line of a script. If the run
is still starting up, `stop` waits until it is recording and then stops it, so
you always get a video. `stop` then waits for the video to be finished and
checked, and prints its path. If the run fails,
before it records or after it is stopped, `stop` prints no path and exits with
an error. With only one recording running, `demoreel stop` needs no name.

**Ctrl+C does the same for a run in the foreground.** Leave off the `&`, press
Ctrl+C when you have enough, and the video is finished, checked and its path
printed, exactly as with `stop`.

Everything after `--` is the command that starts your app, exactly as you would
type it yourself. demoreel knows nothing about any particular app.

When it finishes it prints one line: the path to your video. Nothing else goes
on that line, so you can safely capture it in a script. Anything the app itself
prints goes to the terminal separately, or to a file with `--app-log`.

At a terminal you also see how long is left, or on a `-d 0` run how long it has
been going, on one line that updates in place. It ends with the video's length
and size. None of this is printed when the output goes to a script or a file.

## Taking a picture

```sh
# one picture of Kate, into a file named after the app
demoreel shot -- kate

# choose the filename, and click something first
demoreel shot -o menu.png -a 'click 40 12' -- myapp

# keep only the top-left 400x300 of the picture
demoreel shot --region 0,0,400,300 -- myapp
```

`shot` runs the app on an invisible screen of its own, as `record` does — see
[How it avoids filming your desktop](#how-it-avoids-filming-your-desktop) — and
sizes the window the same way. It waits for the app to draw, for up to
`--settle` seconds — 10 unless you say otherwise. Then it runs your `-a` steps, saves one `.png`, closes the app,
and prints the path. For three pictures, run it three times.

It takes the options `record` takes, less `-d`, `-r`, `-n`, `--audio` and
`--events`, and adds `--region`. There is nothing to `stop`, so a `shot` has no
name. It keeps its private screen's files in a folder of its own, removed when it succeeds and kept
when it fails, like the logs below, and writes nothing `stop` reads — so it can run beside recordings and other shots. Without
`-o` the name is the app and the time to the second, and a name already taken
when the picture is ready gets a number. The size need not be even; that rule
belongs to video.

`--region x,y,w,h` keeps one rectangle of the picture: its top-left corner at
`x,y`, counted in pixels from the top-left of the screen, and `w` wide by `h`
high. The rectangle must fit inside `--size`, or the run stops before it
starts the app. A smaller picture is a smaller file, and cheaper for a Claude
Code session to read.

The picture is always checked, even if the app has closed itself: an app that
has gone leaves only an empty screen. A picture that is one flat colour fails
the run, and so does not being able to look at the screen at all.

The whole screen is saved in the shot's own folder and checked there, since a
plain rectangle may be what you asked for. Only a picture that passes is cut to
any `--region` and written to `-o`. A failed run prints no path and writes
nothing to `-o`, so a picture already there stays. Its folder keeps the whole
screen for a week. The first shot after that removes it.

## The window

```sh
demoreel window
```

opens a window that records an app the way `demoreel record` does, because it
runs `demoreel record` for you. Type part of an installed application's name
and press Enter, or click it in the list. For an app that is not listed, type
its command or choose its program file. Press Record, and Stop when you have
enough. Then open the video or its folder. Programs that run in a terminal are
not listed, since they have no window of their own to record.

Before you record, you can set the size, the length or "Record until
stopped", the graphics-card mode, the pointer, the app's sound and the folder
to save in. **Add a step** offers examples of
[scripted steps](#scripted-steps), which you can then edit, remove and
reorder. A step that would not run is explained under the list, and Record
waits until it is fixed.

Under the form, the window shows the same recording as a command, with a
button to copy it, each step as an `-a`. The window itself hands the steps
over as `--steps -` does, so text a step types never appears in the list of
running programs. The window remembers nothing between launches, so keep that
command to record the same way again. Errors read as the command line prints
them.

**Send an idea or a problem** opens a new email in your mail program, or a new
issue on GitHub in your web browser, with your words, demoreel's version and your
system filled in. After a recording that failed, **Report this problem** adds the
error, with your home folder shown as `~`. You see all of it first and can delete
any of it, and nothing is posted or mailed until you send it there. By email,
demoreel's author sees your address. On GitHub you need an account. The issue and
your username are public. Opening the page already hands GitHub the text.

It needs PySide6 6.8 or later, the Qt toolkit for Python. Every other command
runs without it. The Debian, Ubuntu, Fedora and openSUSE packages bring it,
and every install, from source too, adds demoreel to your applications menu
to open the window. Without PySide6, `demoreel window` names the package that
installs it. Debian 12 and Ubuntu 22.04 and 24.04 have none, so the window
cannot run there.

## Finishing a recording

A recording is rarely what you publish. `demoreel edit` takes a short script,
a list of scenes in plain words, and makes the finished film from it.
Shortcuts do the one-step jobs without a script, and `motion`, `poster`,
`thumbnail` and `sheet` look at a video without changing it.

Each of these works on video files, not on an app. So it starts no private
screen, takes no `-n` name, and can run beside recordings.

```sh
# see where the picture stops changing in each clip
demoreel motion intro.mp4

# make the film: the script is typed between the two EOF marks, one scene per line
demoreel edit - -o film.mp4 <<'EOF'
clip intro.mp4 from 2 to 29.8 fade-in 1
  text "Opening a file" from 3 to 6

card 3
  text "Saving a file"

clip save.mp4
  text "Now it saves" from 8 to 12

card 6.9 spin.png crossfade 0.5 fade-out 1
  text "The saved file"
EOF

# the still picture a website shows before the film plays
demoreel poster film.mp4 -t 14.9 -o poster.jpg

# the small picture YouTube shows for the film
demoreel thumbnail film.mp4 -t 14.9 --text "Saving a file" -o thumb.jpg
```

What they share:

- **Without `-o`, a command writes to the current folder**, named after the
  file it works from and the time, like `demo-20261030-143000.mp4`. `join` is
  named after its first video, `edit` after its script, or `film` for a script
  typed or piped in instead of a file, and `card` after its picture, or `card` if it has none. A
  name already taken gets a number, so nothing is written over. A picture is a
  `.png`, and `thumbnail`'s a `.jpg`.
- **`-o` may not be one of the files being read.** A command never writes over
  its own input.
- **Every command that writes a video writes an H.264 `.mp4` with its index
  at the front**, so a web page can start playing it before it has all arrived,
  and `-o` must end in `.mp4`; any other ending is refused. So
  one command's output can be another's input. A clip keeps its own sound; a
  film with no sound in its clips and no music has no sound track at all.
  A film keeps no tags or chapters from the files it is made from.
- **The normal output (stdout) carries the finished path and nothing else**, as
  with `record`, so a script can capture the path alone. `motion` writes no
  file, so its report is what it prints there. Everything else these commands
  say goes to the error output (stderr).
- **Times are in seconds and may have a fraction**: `29.8`. A time in a clip is
  counted from the start of that clip's own file, so the numbers `motion`
  prints can be used as they are. `motion` prints a time to a thousandth of a
  second, so wherever a time picks a frame, one within half a thousandth
  before a frame's start means that frame. A time past the end of the file is
  an error, not a guess.
- **Everything is checked before anything is made.** A mistake in the last
  line of a script stops the run at once, and the message names the line.
- **A command that fails leaves nothing at `-o`.** A file already there is
  left as it was.
- **The picture is encoded again each time a video is written, and each encode
  loses a little.** `edit` encodes each frame once however many scenes the film
  has, which is the reason to use it for anything more than one step.
- **A film has limits a person will not reach by accident.** It lasts at most 24
  hours, at most 1000 frames a second, takes its sound from at most 500 files
  (clips that keep their sound, sound lines and the music), and stops if the disk
  beside `-o` falls below 16 MiB free. A film over a limit is refused before
  anything is made, and the message names the limit.
- **A file's name is only a name.** `12:30:05.mp4`, `-report.mp4` and `a%d.png`
  are read as those files. In a shell, a name starting with a dash goes after
  `--`, as in `demoreel motion -- -report.mp4`.
- **They need `ffmpeg` and nothing new**, and read any video it can read, except
  a file that points at other files: a playlist such as an `.m3u8` or an `.mpd`,
  a concat list, or an `.sdp`. Those are refused whatever they are named, since
  what they would put in a film is not what the script names.
  Text also needs an `ffmpeg` built to draw text, and a font on the machine.
  `demoreel check` draws a line of text to find out, and reports the finishing
  commands and their text on lines of their own. Those lines
  never change its exit status, which still says only whether `record` works
  without `--gpu`.

### `edit`: a film from a script

```sh
demoreel edit film.txt -o film.mp4
```

The script is a text file of at most 1 MB, or `-` to read it from standard
input. Each line is
one scene, played in the order written. A blank line, or a line starting with
`#`, is ignored. A `#` anywhere else is an ordinary character. A line with a
NUL byte is refused. A file named in a script is looked for from the folder you run
demoreel in. A line is split into words the way a shell splits one: a name or
a text with a space in it goes in single or double quotes, and inside double
quotes `\"` is a quote mark.

**`clip FILE`** plays a video. After the file name, any of these, in any
order:

- `from 2` and `to 29.8` — keep only that part. Leave one out and that end
  stays where it is. The frame on screen at `from` is the first one kept, and
  the frame on screen at `to` is the last one kept. So `to` set to the `last
  change` that `motion` prints ends the scene on the last new picture. A `to`
  equal to the file's length, as `motion` prints it, is accepted and means the
  last frame.
  Where a file says its sound runs on past its picture, the last picture
  stays on screen until the sound ends, as in a player.
- `fade-in 1` — the scene starts black and the picture arrives over a second.
- `fade-out 1` — the picture goes to black over the scene's last second.
- `fade-at 12` — a fade between two scenes inside one recording. The picture
  goes to black just before that moment and comes back just after. Nothing is
  cut and the scene keeps its length. It may be given more than once. Each half
  takes `fade-length` seconds, half a second unless the line says otherwise.
  You name the moment; demoreel does not guess where a scene changes.
  These scene fades are skipped if their length rounds to zero at four
  decimal places.
- `crossfade 0.5` — fade from the scene before into this one, over half a
  second, where a plain cut would otherwise be. The two scenes overlap for that
  long, so the film is that much shorter than its scenes added together. A
  scene takes a crossfade or a fade-in, not both, and the first scene takes
  no crossfade.
- `crossfade 0.5 wipeleft` — the same overlap, drawn as one of ffmpeg's
  ready-made transitions instead of a fade: wipes, slides, dissolves,
  circles and more. A name demoreel does not know is refused, and the
  message lists every name it takes.
- `sound off` — leave out this clip's own sound; its span is silent.
- `volume -6` — turn this clip's own sound down 6 dB, or up with a number
  above zero, between `-60` and `20`. A clip with no sound refuses it.
- `speed 2` — play the clip twice as fast; `speed 0.5` plays it at half
  speed. It is between `0.25` and `4`. The sound changes speed with the
  picture and stays under it. `from`, `to`, `fade-at` and a text's times are
  still counted in the clip's own file, so they need no working out.
- `hold 2` — keep the clip's last frame on screen for two seconds after it,
  in silence. A freeze frame in the middle of a recording is a clip of one
  frame held: `clip demo.mp4 from 12 to 12 hold 2`.
- `window 80` — play the clip in a window instead of filling the frame: fitted
  into 80% of the room a card leaves its picture, its shape kept, with rounded
  corners and a soft shadow below it, centred on a plain background. It is
  between `20` and `100`. A caption sits on its band under the window.
- `background #202830` — the colour round a window, written `#RRGGBB`, or a
  moving gradient or a drawn background, as on a card. Without it the
  background is `#101418`. A clip with no `window` refuses it. A text with no
  band takes its colour from it, as on a card.
- `push 4` — the window grows steadily as the clip plays, about its own
  middle, until it is 4% larger at the end; its shadow grows with it. It is
  between `0` and `20`, and needs a `window`. The window at its largest must
  still fit the room, so `window 90` takes at most `push 11`.

**`zoom 2`** on its own line under a clip, indented like a text, zooms the
picture to twice its size: inside the window on a clip with a `window`, and
the whole frame on one without. It is above `1` and at most `4`, and a clip
takes one zoom line. A text stays where it is, outside the zoom.

- `x 60` and `y 40` name the point it closes in on, in percent across and
  down the clip's picture. Left out, it is the middle. The view drifts
  towards the point as it closes in, and never past the picture's edge.
- `from 3` and `to 5` say when, in the clip's own file, as a text's times
  do. The zoom starts slowly and slows again as it arrives, and stays zoomed
  after `to`. Left out, it runs over the whole clip.

**`ring 640 400`** on its own line under a clip draws a ring where the pointer
clicked, so a viewer with the sound off sees the click. The two numbers are the
point in the pixels of the clip's own file: the two numbers of the `click`
step, if a scripted step made the click. demoreel draws a ring only where a
script puts one.

```
clip demo.mp4 from 2 to 14
  ring 640 400 at 5.4
```

- `at 5.4` is required: the moment, a time in the clip's own file, as a
  sound's `at` is. It must fall in the clip's own frames, and on a clip with a
  `hold` the ring's whole half second must, since the hold would freeze it.
- The ring is yellow on a dark edge. It grows from 3% to 18.5% of the clip's
  height across, slowing as it grows, and fades out over half a second. A ring
  still showing when its scene ends is cut there.
- It is drawn on the clip before anything scales it, so it stays on its point
  of the picture in a window, under a zoom and at any `speed`. A clip may have
  any number of rings.

A clip's sound fades, cuts and crossfades with its picture.

Nothing takes a piece out of the middle of a clip. To skip a part, use the clip
twice, with a different `from` and `to` each time.

**`split`** starts a scene that plays several videos at once, each as one
vertical slice of the frame, with a border between slices. Frame N of each file
is in frame N of the film, whatever the files' timestamps say, so a difference
you see is one the videos hold.

```
split from 2 to 17 show 3 crossfade 0.5
  slice classic.mp4 label "Classic"
  slice raster.mp4 label "Rasterised"
  slice traced.mp4 label "Ray traced" centre 40
  slice ultra.mp4 label "Ultra" size 3
  slide 2 at 7 over 1.4
  text "Same frame, four renderers" at bottom band off
  sound whoosh.wav at 7
```

- The `split` line takes `from`, `to`, the fades and `crossfade` as a clip does,
  and `from` and `to` apply to every slice. `show 3` is how many slices fill the
  frame, and defaults to all of them. It takes none of `window`, `background`,
  `push`, `speed`, `hold`, `sound` or `volume`, and no `zoom` or `ring` line.
- **`slice FILE`** on its own line adds a video, left to right in the order
  written, 2 to 8 of them. Each must match the first in size, rate and frame
  count, or the film is refused before anything is made. The first counts as a
  first clip does for the film's size and rate.
- `label "WORDS"` on a slice is one line, bold white on a dark box near the top,
  and moves with its slice. `size 3` is its height in percent of the frame's. A
  label too wide for its slice is refused, not clipped.
- `centre 40` on a slice names the point of the video it is centred on, in percent
  across. Left out, it is the middle, so every slice shows the same part of its
  video.
- **`slide 2`** on its own line moves the row, easing in and out, until slice 2 is
  first on the left. `at 7` is required, a time in the videos' own time, and
  `over 1.4` is the seconds it takes, 1.4 unless given. A scene may have any
  number of them, in time order and not overlapping. Each must leave a full set on
  screen, and fall inside the scene.
- A `text` and a `sound` work as on a clip, in the videos' own time. A text stays
  where it is while the row slides. A slice's own sound is not read.

Every slice is decoded for the whole scene, on screen or not, so memory grows with
the slices and their size: five at 2560x1440 used about 1.8 GB. A source on a `/tmp`
held in memory adds its whole size to that, so keep sources on a disk there.

**`card SECONDS`** shows a plain background for that long. It may carry a
picture, text, or both.

- A file name after the seconds puts that picture on the card:
  `card 6.9 spin.png`. It is scaled to fit and centred, never stretched and
  never enlarged. A card too narrow for its picture is refused.
  A see-through picture shows the background through it. An
  animated picture (`.gif`, or an animated `.png`) plays at its own speed and
  starts again when it ends, until the card is over. It is held in memory to
  do that, so a very large animation is refused: make it a video and use it as
  a clip.
- `background #202830` sets the colour, written `#RRGGBB`. Without it the
  background is `#101418`.
- `background #0f766e,#6d28d9,#9f1239` — two to eight colours joined by
  commas — makes a gradient through them that turns slowly instead. It is
  darkened to 38% of its brightness and darker still towards the corners, so
  a text with no band on it is white. It turns at the same speed whatever the
  film's rate, and the same script makes the same film.
- `background record` — one of five drawn backgrounds, each sized to the frame,
  and the same each time the script is made. A text with no band is white on
  all but `paper`, where it is near-black.

  | Name | What it draws |
  |---|---|
  | `record` | a warm gradient, and a vinyl record low on the right that turns slowly, with film grain |
  | `log` | a green gradient, with two columns of faint program output scrolling up, and scanlines |
  | `grid` | a dark sky with a striped sun on the horizon, a neon floor running towards you, and scanlines |
  | `paper` | lined paper with a margin, lit from above; it does not move |
  | `felt` | green baize lit from the middle; it does not move |

  `log` draws text, so it needs what a text needs: an ffmpeg that draws text.
  Its font is `fc-match`'s answer for `monospace`.
- `fade-in`, `fade-out` and `crossfade` work as on a clip.
- `reveal 0.9` brings the picture in over that many seconds: it fades in and
  grows from 82% of its size to the whole, slowing as it arrives. It is for a
  logo at the start or end of a film. A card with no picture refuses it.

**`text "WORDS"`** puts one line of text on the scene above it. Indent it if
you like; the indent is only for your eyes.

- On a clip, the text sits on a dark band across the bottom of the picture, so
  it reads over anything. It is bold and white, and its height is 5% of the
  frame's.
- On a card, the text is the card's title: bold, near the top when the card
  has a picture and in the middle when it has none. Its height is 7% of the
  frame's. Without a band it is white on a dark background and near-black on
  a light one.
- `from 3` and `to 6` say when it shows. On a clip these are times in the
  clip's own file, like the clip's `from` and `to`; on a card they count from
  the card's start. Left out, the text stays for the whole scene.
- `size 4` sets another height, as a percentage of the frame's.
- `font "DejaVu Serif"` draws it in that font family, by the name `fc-list`
  gives it, in the family's regular face and not in bold. Anything after a
  colon is handed to `fc-match` as written, so `font "DejaVu Serif:bold"`
  asks for the family's bold. A family the machine does not have is refused,
  never swapped for another, and so is a general name like `serif`, which is
  no family's name. A face the family does not have, a bold where it has only
  a regular, is drawn in the nearest face it has. A value with a `/` in it is a font file and is used as it is.
- `colour #FFD040` sets the text's colour, written `#RRGGBB`.
- `outline #000000` draws a line of that colour round each letter, and
  `shadow #000000` a shadow of that colour below and to the right of it. How
  thick the line is, and how far off the shadow, follow the text's height.
- `fade-in 0.5` brings the text in over half a second from its `from`, and
  `fade-out 0.5` takes it away over the half second before its `to`. The two
  together may not be longer than the text shows. Its band fades with it,
  which needs an ffmpeg whose text filter can size its own box (`boxw` in
  `ffmpeg -h filter=drawtext`). On one that cannot, a text that fades with
  its band on is refused.
- `slide-in 0.6` brings the text in over 0.6 seconds from its `from` by
  rising into its place from half its height below, slowing as it arrives,
  while it fades in. Its band rises and fades with it, and needs `boxw` as a
  fading band does. A text takes `slide-in` or `fade-in`, not both, and
  `slide-in` with `fade-out` may not be longer than the text shows.
- `band off` takes the dark band away, and `band on` gives a card's text one.
  Text on a band is white unless `colour` says otherwise.
- `x 25 y 80` puts the text's middle at that point, in percent across and
  down the frame, the two given together. Such a text has no band and takes no
  `at`. It stands alone: it is in no stack, moves no other line, and takes no
  room from a card's picture. It must fit inside the frame, or it is refused.
- `at top`, `at middle` or `at bottom` says where it sits. With a band, the
  band runs across the frame there, against the edge at the top or bottom.
  Without one, the text sits a twentieth of the frame's height in from that
  edge. On a card, the picture is fitted into the room left between a text at
  the top and a text at the bottom, and a text in the middle lies over it.
- Text wider than the frame less a twentieth of its width at each side is
  refused, its outline counted.
  Nothing is shrunk without you asking. Unless the line names a font, it is
  the machine's own bold sans, so a line that
  only just fits on one machine may be refused on another. It is found with
  `fc-match`; on a machine without that program the text is drawn in the
  regular weight, and a font asked for by name is refused.
  A font that lacks one of the text's characters, such as a Japanese one, is
  not used: the whole text is drawn in an installed font that has them all, bold
  only where that font's file is, and refused where none has. An emoji that only
  a colour font has is refused. A font the line names is never swapped, so it is
  refused too.
- A text's `from` and `to` use the nearest film frames. It shows on the
  `from` frame and is off on the `to` frame.
- Texts at one place that are on screen at the same time are stacked, one
  line above another in the order the script writes them, so a heading and a
  line under it can share a card and arrive one after another. Texts that
  are on screen together through a third count as one stack. Each line
  keeps its place for as long as the stack lasts, so a line does not move
  when another arrives or leaves. Lines on bands touch; lines without one
  are three tenths of the taller one's height apart. The stack sits where
  one text of its height would, and the picture on a card is fitted below a
  stack at the top. A stack's lines all have a band or none do. A stack or
  single line, including its band, must fit within the frame less a
  twentieth of its height at the top and bottom.
  Texts at different places show together, a title at the top over a
  caption at the bottom.

**The film's picture size and frame rate** are the first clip's. Its size is
measured as displayed, with square pixels, to the nearest even width. `-s` and `-r` set them by hand.
A film with no clip in it, cards only, is 1600x1000 at
30 unless you say, as `record` is. Every other clip is scaled to the film's
size and brought to its frame rate. A clip whose shape differs from the
film's, wider or taller, is refused rather than stretched, unless it plays in
a `window`, where it is fitted with room round it.

**To check a film quickly**, make a draft small and slow: for clips of
1600x1000, `demoreel edit film.txt -o draft.mp4 -s 400x250 -r 10`. Keep the
clips' shape in `-s`, or they are refused. Measured 2026-11-05, a three-scene
film took 7.1 seconds at full size and 2.2 as a draft.

As it starts, `edit` prints the plan on stderr: each scene, and when it starts
and ends in the finished film. A scene lasts its picture's whole frames, so
these times are where its picture and its sound land. Under each scene it
says when that scene's sounds start in the film. With music, the plan
also says what level the music averages and how much it was turned to get
there, and when each `level` line applies.

#### Sound and music

**`music FILE`** lays one music track under the whole film. It is a line of
its own, anywhere among the scenes, and takes no time. A script has at most
one. The file is anything `ffmpeg` reads with sound in it: its first sound
is used, and any picture in it ignored. demoreel makes no music; the file is
yours.

```
music theme.ogg level -32 fade-out 4
  level -45 from 12 to 18
```

- The music repeats to fill the film, with no gap, and stops at its end.
  Repeating holds the whole file's sound in memory, about 23 MB a minute, so
  music that would take more than a quarter of the machine's memory is refused
  unless it is at least as long as the film.
- `level -30` — the level the music averages in the film, in decibels
  (dB) below the loudest a file can hold, between `-60` and `0`; further below
  0 is quieter. It is `-30` unless given: low enough to sit
  under an app's own sound. demoreel measures the file first and turns it to
  that level, whatever its own loudness. The level is an average over the
  whole file, so music with long quiet stretches sounds louder than the number
  suggests.
- `normalise off` — use the file at its own loudness. `level` is then a plain
  change to it, between `-60` and `20`, and `0` unless given.
- `fade-in 1.5` and `fade-out 3` — the music's own fades at the film's start
  and end, those lengths unless given. `0` turns one off. Fades you write that
  are longer together than the film are refused; the default ones shrink to
  fit a short film.
- No level lets the music's loudest moment go above -1 dB. A level that
  would is lowered, and stderr says to what.

**`level DB`** lines, straight after the music line or another `level` line,
make the music softer or louder for a stretch of the film. Indent them if you
like.

- `from 12` and `to 18` are times in the finished film, as the plan prints
  them. Left out, they are the film's start and end.
- The music slides to the new level over the `ramp` seconds before `from`, and
  back over the `ramp` seconds after `to`: `ramp 0.5` unless given. Two
  `level` lines whose stretches overlap, slides counted, are refused.
- The number means what the music line's `level` means: a level to average
  with `normalise on`, a change to the file's own with `normalise off`.

**`sound FILE`** on its own line under a scene plays that sound file once,
such as a click where the pointer clicks. Indent it like a text. A scene may
have any number. The file is anything `ffmpeg` reads with sound in it, and is
yours: demoreel makes no sounds.

```
clip demo.mp4 from 2 to 14
  sound click.wav at 5.4
  sound whoosh.ogg at 9 volume -8
```

- `at 5.4` — when the sound starts. On a clip this is a time in the clip's
  own file, as a text's `from` is, so it stays on its moment when the scenes
  before it change. On a card it counts from the card's start. Left out, it
  is the scene's start. It must fall inside the scene.
- `volume -8` — turn the sound down 8 dB, or up with a number above zero,
  between `-60` and `20`. It plays at its file's own level unless given.
- The sound plays to its end, over the scenes after its own, and is cut where
  the film ends.

The clips' sound, the music and the sounds are mixed at the levels set.
Nothing turns any of them down by itself, and nothing evens out the clips'
sound. If the film's sound reaches full scale, stderr says it may be
distorted, and the film is still made: turn the music, a clip or a sound
down.

### The shortcuts

Each is one scene, or one kind of scene, without writing a script. They take
the script's words as options and do exactly what the script would.

```sh
# cut the ends off: one clip, with from and to
demoreel trim demo.mp4 -o short.mp4 --from 2 --to 18

# text over part of a video: one clip, with its texts
demoreel caption demo.mp4 -o out.mp4 --text 'Opening a file' --from 2 --to 6 \
  --text 'Saving it' --from 8 --to 12

# clips end to end: one clip scene each
demoreel join intro.mp4 demo.mp4 outro.mp4 -o final.mp4 --crossfade 0.5

# one card, the size of the recording it will sit beside
demoreel card -o title.mp4 -d 3 --like demo.mp4 --text 'Saving a file'
```

- `trim` takes `--from`, `--to`, `--fade-in`, `--fade-out`, `--fade-at` and
  `--fade-length`. With only a fade it adds the fade and cuts nothing.
- `caption` takes one or more `--text`. A `--from`, `--to` or `--text-size`
  belongs to the `--text` before it, and one given before the first `--text`
  is refused: `caption` never cuts the video. It also takes `--fade-in` and
  `--fade-out`.
- `join` takes two or more videos. `--crossfade` applies at every join;
  without it each join is a plain cut. `--fade-in` is for the first clip and
  `--fade-out` for the last.
- `card` takes `-d` for its length, 3 seconds unless you say. A picture is given as
  a bare file name, as in the script: `demoreel card -o spin.mp4 -d 6.9
  spin.png`. It also takes `--text`, `--text-size`, `--background`,
  `--fade-in` and `--fade-out`. `--background` takes a colour or a drawn
  background's name, as the script's `background` does. Its size and
  frame rate come from `--like FILE`; `-s` and `-r` set them by hand and win
  over `--like`. With none of them it is 1600x1000 at 30.
- All four take the music line's words: `--music FILE`, `--music-level`,
  `--music-fade-in` and `--music-fade-out`. The last three without
  `--music` are refused. `trim`, `caption` and `join` also take `--no-sound`,
  which is `sound off` on every clip. `trim` with only `--music` or
  `--no-sound` adds that and cuts nothing.

A text's `font`, `colour`, `outline`, `shadow`, `band`, `at`, `x`, `y` and its
own fades are the script's alone, and so are a `ring`, `normalise`, `level` lines and a clip's `volume`,
`speed`, `hold`, `window` and `background`. A shortcut sets a text's words,
times and size.

Chaining shortcuts encodes the picture once per step. For more than one step,
write the script.

### `motion`: how smooth is it, and where does it stand still

```sh
demoreel motion demo.mp4
demoreel motion demo.mp4 --from 30 --to 37 --still 0.7
demoreel motion demo.mp4 --region 0,0,400,60
```

Reads the video and changes nothing. A frame counts as new when the picture has
changed since the last new frame. The test is set to ignore the encoder's own
sharpening of a picture after it changes, so a stuttering video cannot pass as
smooth. Its cost: very faint, slow movement, such as a gradient drifting a
little each frame, is counted only as it adds up. Movement with edges in it,
like text, a pointer or a moving window, is counted frame by frame. The
report:

```
duration: 37.500
frames: 1125
new frames: 412
new frames per second: 10.99
last change: 29.800
still: 12.300 to 16.800 (4.500)
still: 29.800 to 37.500 (7.700)
```

- `duration` — seconds of video looked at.
- `frames` — how many frames that is.
- `new frames` — how many of them are new by that test.
- `new frames per second` — the figure that says whether it is smooth. A file
  can be stored at 30 frames a second and show three new ones.
- `last change` — the time of the last new frame. That is where to cut: a
  clip's `to` keeps the frame at that time.
- `still` — one line for each stretch with no change longer than `--still`
  seconds (1 unless you say). Its start is the time of the last new frame
  before it, its end is the time of the next new frame, or the end of the
  video, and its length is in brackets. No such stretch, no such line.

`--from` and `--to` look at part of the video; the times printed are still
times in the file. `--json` prints the same report as one JSON object, a
format programs read:

```json
{"duration": 37.5, "frames": 1125, "new_frames": 412,
 "new_frames_per_second": 10.99, "last_change": 29.8,
 "still": [{"from": 12.3, "to": 16.8, "seconds": 4.5},
           {"from": 29.8, "to": 37.5, "seconds": 7.7}]}
```

`--region x,y,w,h` looks at one rectangle of the picture and ignores the
rest, in the form `shot --region` takes. A frame is then new when that
rectangle has changed. The report is the same, about that rectangle alone. The
rectangle must fit inside the video, or `motion` stops before reading it.

`motion` never fails a video and never cuts one. Cutting out a still stretch
would hide a real wait, so that stays your decision.

### `poster`: one frame as a picture

```sh
demoreel poster demo.mp4 -t 14.9 -o poster.jpg
```

Saves the frame on screen at `-t`, or `--time`, as a picture. `-t` is
required. `-o` ends in `.png` or `.jpg`. `shot` photographs an app; `poster` photographs the video, so the
picture is a frame of the very file you publish.

### `thumbnail`: a YouTube thumbnail

```sh
demoreel thumbnail demo.mp4 -t 14.9 -o thumb.jpg
demoreel thumbnail demo.mp4 -t 14.9 --text "Saving a file" -o thumb.jpg
```

Saves the frame on screen at `-t` as YouTube asks for a thumbnail: 1280x720,
16:9. The frame is cut to 16:9, never padded: a 16:10 frame loses a strip at
its top and bottom, and a wider one at its sides. Then it is scaled to
1280x720.

- `--text` draws a title of one line, large, near the bottom, in white with
  a dark outline. A title too wide for the picture is refused.
- `-t` is required, and a time past the end is an error. `-o` ends in `.jpg`
  or `.png`.
- YouTube takes a thumbnail of at most 2 MB from a phone, so a bigger
  picture is refused and nothing is written. A `.jpg` nearly always stays well
  under it; a `.png` of a busy frame can go over.

### `sheet`: several frames in one picture

```sh
demoreel sheet demo.mp4 --every 2 -o sheet.png
demoreel sheet demo.mp4 --at 1,4.5,9 --region 0,0,400,60 -o sheet.jpg
demoreel sheet demo.mp4
```

Takes the frames on screen at the moments `--every` or `--at` names, the way
`poster` takes one, and lays them out in rows, in the order asked. Under each
frame is the time that frame appears, to a thousandth of a second. That time
can be given to `poster -t` or a clip's `from`, and picks the same frame.

- `--every SECONDS` takes a frame every so many seconds, from the start.
- `--at` takes the frames at the times listed, separated by commas.
- With neither, it takes 12 frames spread evenly over the video, or every
  frame of a video with fewer. A time past the end is an error.
- `--region x,y,w,h` shows only that rectangle of each frame, in the form
  `shot --region` takes. The rectangle is measured in the frame's displayed pixels.
- `--width` is each frame's width in pixels, at least 80: 320 unless you
  say, or the width of what is shown if that is narrower, but not under 80.
  An odd width is rounded down by one.
- `--columns` is how many frames sit side by side: 4 unless you say.
- A sheet holds at most 100 frames. `-o` ends in `.png` or `.jpg`.

## How it avoids filming your desktop

This is the whole idea, so it is worth a minute.

The obvious approach is to record the screen. That is the wrong approach here,
for two reasons found the hard way.

**It films everything you have open.** Whatever else is on screen, private or
not, ends up in a file that may go on a public pull request.

**It films your accessibility tools.** demoreel's author uses KDE's Magnifier, a
lens that follows the pointer. It is painted onto the screen itself, so any screen
recording catches it. Turning it off is not an option — it is what makes the
screen readable for them, so without it they cannot drive the app for the
recording at all.

Recording a single window would dodge both, because it reads that window
directly rather than the screen. But the recorder has to *ask* the desktop for a
window, and Kooha 2.3.2 does not: it only offers whole screen, virtual screen or
a region. OBS does ask, but clicking through OBS by hand defeats the point of
having Claude Code make the recording.

So demoreel does something different. It builds a **second, invisible screen**
that exists only for this recording — with no desktop on it, no notifications
and no magnifier — starts your app there, and films that. Nothing of your real
session can be in the picture, because your real session is not on that screen.

Other people on the machine cannot look at that screen either. It is locked with
a one-off password (an "auth cookie") that this run holds in a file only you can
read, so a program running as somebody else is refused. It is not a wall against
your own programs: anything running as you can read that file.

**The app cannot list your drives or reach your desktop's services.** It gets
a message bus (D-Bus, how desktop programs talk to each other) of its own,
which ends with the run, and no way to the system's. On your desktop's buses, a
KDE file dialog showed the computer's real drive names. If an app needs your
desktop's services to work, `--desktop-bus` gives them back, and that risk
with them.

### What happens, step by step

1. Create the private screen at the size you asked for.
2. Start your app on it.
3. Wait for the app's window, then resize it to fill the frame.
4. Optionally run your scripted steps — click, type, wait — while recording.
5. Record for the duration you asked for. Halfway through, look at the private
   screen once. If it is still a single flat colour, at least half the video
   is empty, so the run stops there and fails as step 6 describes.
6. Look at the private screen one last time. If the app is still running and
   the screen is a single flat colour, that is an error, not a video — the run
   stops and prints no path, leaving what it recorded at `-o`. If a file is
   already there, that stays as it was, and the message names the hidden file
   beside it that holds this run's video. Both looks
   are skipped if the app closed itself first, or within 2 seconds of a blank
   look: it left an empty screen behind,
   and that recording is fine. With `-d 0` there is no halfway point, so only
   this last look happens. If demoreel cannot look at the screen at all,
   that is an error too, with the same result: it cannot vouch for the video,
   so it does not hand it back.
7. Close the app, remove the private screen, leave one video file behind.

While it records, the video is a hidden file beside `-o`, named
`.demoreel-part-` and some random letters. It moves to `-o` when it is whole, so
nothing is at `-o` until then, and a retake replaces the last take only if it
works. A run killed outright leaves that hidden file behind, and no later run
uses it.

Step 6 matters more than it sounds. A recording of nothing is still a perfectly
valid video file that opens, plays, and reports success — so without that check
you would only find out by watching it.

## The options

| Option | What it does |
|---|---|
| `-o`, `--output` | Where to write the file. Before the app starts, demoreel checks that the folder is writable and the name fits. For a recording, it also checks that ffmpeg can write one H.264 video file with that ending (such as `.mp4` or `.mkv`), with AAC sound for `--audio`. Without `-o`, the file lands in the current folder, named after the app and the time. A link of your own at this path keeps writing to its target, and a `..` after a link goes up from where the link leads, as the system's own tools do. A file of yours replaced keeps its permissions. Another user's link or file on the path is refused, as is anything that is not an ordinary file, and a path holding a line break. |
| `-d`, `--duration` | How many seconds to record, counted from when the scripted steps finish — so a run with `-a` steps lasts longer than this. `-d 0` means "keep going until I say stop, or until the app closes itself, whichever comes first". |
| `-s`, `--size` | The size of the picture, like `1280x800`. Both numbers must be above zero, and even for a video. |
| `-r`, `--framerate` | Frames per second, above zero. |
| `-n`, `--name` | A name for this run, so `demoreel stop` knows which one you mean. Up to 64 plain letters, digits, dots, underscores and hyphens, starting with a letter, a digit or an underscore. |
| `-a`, `--action` | A scripted step. Repeat it; they run in order. |
| `--steps` | Read the scripted steps from a file, one per line, or from standard input with `--steps -`, up to 1 MB. Use it instead of `-a` when a step types something private. |
| `--cursor` | Draw the mouse pointer. Off by default, because with no scripted clicks it just sits in the corner. Not available with `record --gpu`. |
| `--app-log` | Save what the app printed to a file. Another user's link or file on the path is refused; `/dev/null` and a pipe of your own work. |
| `--settle` | Wait for the app to draw something before starting to record. |
| `--gpu` | For apps that need the graphics card. |
| `--audio` | Put the app's own sound in the video. Off by default. `record` only. |
| `--desktop-bus` | Let the app use your desktop's D-Bus. Off by default: the app gets a bus of its own and none to the system, so a file dialog cannot show your drives. |
| `--region` | Keep only one rectangle of the picture, as `x,y,w,h`. Not for `record`: `shot` takes it, see [Taking a picture](#taking-a-picture), and `motion` and `sheet` take it to look at one rectangle of a video. |
| `--startup-timeout` | How long to wait for the app's window to appear. |
| `--events` | For a program that drives the run, such as `demoreel window`. stdout then carries one JSON object per line instead of the bare path: `note`, `recording`, `step`, `time`, `finishing`, and last `done` with the `path`, or `error`. A `note` or `error` holds its message as `text`, as stderr shows it. A `step` says when a scripted step started: its `number`, its `text`, and `at`, the seconds from the video's first frame. A `type` step's `text` is only `type`, so what was typed stays out of a log. `record` only. |

### `--audio`: the app's own sound

Every `record` and `shot` gives the app a private sound output that nothing
plays. So a recorded app is never heard on your speakers, and two recordings
running at once never hear each other. `--audio` records that output into the
video, in step with the picture:

```sh
demoreel record --audio -o demo.mp4 -d 30 -- my-app
```

- **Without `--audio` the video has no sound track at all**, as before.
- **If no private output can be made** — no `pactl`, or no sound server — a
  run without `--audio` goes on and says the app may be heard. A run with
  `--audio` stops before the app starts, and says why. `demoreel check` has an
  `--audio` line that says whether it can record here.
- **A silent track is not an error.** If the app made no sound that reached
  demoreel, the run says so and still hands back the video.
- **It keeps the sound away from your speakers, not from you.** Any program
  you run can list the private output and listen to it, as it can every other
  sound output on your desktop. demoreel adds no other access.
- **An app that picks its sound output by name** escapes the private one,
  and its sound goes where it chose.
- **A Flatpak needs sound permission** in its manifest, usually
  `--socket=pulseaudio`. Without it the app makes no sound, and the track is
  silent.
- **With `--gpu`, the sound comes a little late**: 50 to 132 ms after the
  picture, measured on 2026-10-14. Without `--gpu` they are within 40 ms.
- **The finishing commands keep it.** A film made from an `--audio`
  recording keeps its sound, through cuts and fades — see
  [Sound and music](#sound-and-music).

### Scripted steps

`-a` takes one step at a time, and they run in the order you write them, while
the recording is going. A step with an extra word is refused.
Pointer coordinates must be zero or greater.

- `wait 2` — pause for two seconds
- `move 400 300` — move the pointer there at once. A third number makes it glide
  there over that many seconds, starting and ending gently, as in
  `move 400 300 1`.
- `click 400 300` — click there, or just `click` where it already is. End
  with `right` or `middle` for that button, as in `click 400 300 right` to
  open a menu. The pointer starts in the bottom-right corner, so it lights up
  nothing before your first step.
- `type hello there` — type some text. Everything after `type` and one space is
  typed exactly as written, quotes and spaces included. Only your own shell's
  quoting around the whole step is removed. Stopping the recording cuts typing
  short.
- `key Return` — press a key, or keys together, as in `key ctrl+s`
- `hold w 3` — hold a key down for three seconds, for an app that moves while
  a key is held. It is let go however the step ends, a stop included, unless
  the display itself has stopped answering.
- `drag 200 300 600 300` — press the button at the first point, slide to the
  second over half a second, and let go: a song dragged into order, say, or a
  pane widened. A fifth number sets the seconds, as in
  `drag 200 300 600 300 1`. End with `right` or `middle` to drag with that
  button instead. Like a held key, the button is let go however the step ends.

**Typing something private? Use `--steps`, not `-a`.** Anything you put on the
command line can be read by other people using that computer, for as long as the
command runs. `--steps` reads the same steps from a file, or from standard input
with `--steps -`, so they never appear there. Use one step per line (LF or
CRLF). Blank lines and lines starting with `#` are skipped. It cannot be mixed
with `-a`.

```bash
printf 'wait 2\ntype my secret\nkey Return\n' | demoreel record --steps - -- kate
```

That keeps the text out of demoreel's command line. The shell line above still
holds it, so for a real secret put the steps in a file only you can read.

### Running two recordings at once

That is fine, as long as you give them different names with `-n`. They pick
separate private screens on their own; you never have to think about that part.

Names are the part you do have to think about. Two runs with the same name
cannot record at once: the second one refuses and exits with an error, even if
both start at the same instant. So give concurrent runs different `-n` names.

### `--app-log`: keeping what the app said

Worth using when the app itself tells you whether it drew the *right* thing.

demoreel can tell that *something* was recorded. It cannot tell that an app
quietly fell back to low-detail graphics — that recording is not blank, does not
error, and passes every check here. If your app prints a line proving it loaded
the real thing, keep the log and check it.

Your `--app-log` file is yours: demoreel never removes it. demoreel keeps its
recorder, display and private D-Bus logs on failure and removes them on success.

### `--settle`: skipping a black startup screen

Some apps, especially graphics-heavy ones, sit on a black screen for several
seconds while they warm up. Without this you record that black screen and have
to `trim` it off afterwards, which costs a second encode.

`--settle 20` waits up to twenty seconds for the screen to stop being one flat
colour, then starts recording. If nothing is drawn in that time it says so and
records anyway, leaving the end-of-run check to fail it — subject to the same
exception as step 6, so an app that closes itself still succeeds. If it cannot
look at the screen at all, it stops the run there rather than waiting blind.

It is the same test as the blank check at the end of a run, used as a gate
rather than as a verdict. That is deliberate: one definition of "nothing is on
this screen".

Its honest limit: it waits for *any* change in the picture, not for the app to
be ready. An app that paints a cursor or a border over its black startup screen
counts as drawn. A real `xterm` measures 97.7% uniform, well under the 99.9%
bar, so it is built for a startup screen that is genuinely blank.

### The manual page

`demoreel.1` is the reference: every command, option and step, the exit
statuses, and the files a run keeps. Once installed, read it with
`man demoreel`. In a clone, `man ./demoreel.1` reads it in place.

### Tab completion

`completions/` has scripts for bash, zsh and fish. They complete the
subcommands, every option, the step names after `-a`, and, after
`demoreel stop`, the names of the recordings still running. Everything after
`--` is completed as the app's own command line.

The package and the install from source both install them. fish picks them up
in a new terminal, bash does once the `bash-completion` package is
installed, and zsh does once `compinit` runs in `~/.zshrc`. To use them from a clone that is not installed, turn them on by
hand:

```sh
# bash: add this line to ~/.bashrc
source /path/to/demoreel/completions/demoreel.bash

# zsh: add this line to ~/.zshrc, before compinit runs
fpath=(/path/to/demoreel/completions $fpath)

# fish: run this once
ln -s /path/to/demoreel/completions/demoreel.fish ~/.config/fish/completions/
```

## Apps that need the graphics card

Some apps — 3D, games, anything using OpenGL or Vulkan — cannot draw at all on
the ordinary private screen, because it has no graphics card behind it. You get
a black recording, which demoreel refuses to hand back as long as the app is
still running when the recording ends.

For those, add `--gpu`:

```sh
demoreel record -o demo.mp4 -d 20 -s 1280x800 --gpu -- vkcube
```

This swaps in a different kind of private screen, one that can reach the real
graphics card. Everything else is the same: same sizing, same scripted steps,
same single file out. Privacy is unchanged — it is still a screen of its own,
started fresh for this run, with nothing of your session on it.

The ordinary screen stays the default, because it is lighter and most apps do
not need the card. `--gpu` needs `cage`, `Xwayland`, `wlr-randr` and `xauth`
installed, and `record --gpu` needs `wf-recorder` too; demoreel says so plainly
if any is missing. Mageia packages no `cage`, `wlr-randr` or `wf-recorder`, so
`--gpu` works there only if you build those three yourself, which is untested.

demoreel's messages, and the notes for maintainers below, call each kind of
private screen a *backend*. The default one is a program called `Xvfb`.

**`--gpu` records from the compositor, not from the X screen.** The private
screen is an X screen (`Xwayland`) shown by a small compositor (`cage`). While a
3D app keeps the card busy, the X side's copy of the picture is refreshed only a
few times a second. The compositor's copy is not. So `--gpu` records with
`wf-recorder`, which reads the compositor's copy. Measured on the same 3D app
over the same run: every frame new from the compositor, about one in four from
the X side.

After a `--gpu` run, demoreel still checks how often the middle of the video
changed, and prints a note when it is rarely. A still app repeats frames too, so
the note says "if the app was moving".

**`record --gpu` refuses `--cursor`.** The compositor's copy of the picture
never has the pointer in it, so the option cannot be honoured. demoreel says so
before recording.

`demoreel shot --gpu` still takes its picture from the X screen, so its
`--cursor` still works. One still picture shows no stutter.

The blank check still looks at the X screen. On `record --gpu` that is not
where the video comes from, so demoreel also checks the finished video, at the
same moments as its two looks at the screen and skipped in the same cases. A
flat frame there fails the run as a blank screen does.

## Recording a Flatpak app

Most Flatpak apps record like any other:

```sh
demoreel record -o demo.mp4 -d 20 -- flatpak run io.github.milnet01.finbreak
```

demoreel keeps every app away from your real desktop's display system, and a
Flatpak's sandbox follows suit: it lets the app reach the private screen
instead. Measured with finbreak, PeaZip, VICE and the Brave browser.

If a Flatpak app does not appear in the video, give its own command line three
flags:

```sh
demoreel record -o demo.mp4 -d 20 -- \
  flatpak run --socket=x11 --nosocket=wayland --filesystem=/tmp/.X11-unix \
  io.github.milnet01.finbreak
```

`--socket=x11` and `--filesystem=/tmp/.X11-unix` let the app through to the
private screen even where its own permissions would not. `--nosocket=wayland`
keeps the other display system out of the sandbox, a second time over what
demoreel already does.

You may see `QT_QPA_PLATFORM=xcb` suggested instead. Prefer the flags above.
That setting only works for Qt apps, so a GTK app ignores it — and relying on it
would mean knowing each app's toolkit, which is exactly the per-app knowledge
this tool refuses to carry. It is also unreliable between Flatpak versions: OBS
issue #11847 reports it working on 30.2.3 and failing on 31.0.1, closed as *not
planned*.

This is the case the whole tool was built for. Flathub wants to see the Flatpak
running, not a source checkout.

## Install from the Build Service

The openSUSE Build Service builds each release for the distros
[Install](#install) lists. Your system's updates then bring each new version.
These commands add its repository, trust the key that signs it, and install
demoreel. zypper and dnf show the key and ask first.

**openSUSE Tumbleweed.** On Leap 16.0, put `openSUSE_Leap_16.0` in place of
`openSUSE_Tumbleweed`:

```sh
sudo zypper addrepo https://download.opensuse.org/repositories/home:/milnet:/demoreel/openSUSE_Tumbleweed/home:milnet:demoreel.repo
sudo zypper install demoreel
```

**Fedora.** On Mageia 10, put `Mageia_10` in place of
`Fedora_$(rpm -E %fedora)`:

```sh
sudo curl -fL -o /etc/yum.repos.d/demoreel.repo "https://download.opensuse.org/repositories/home:/milnet:/demoreel/Fedora_$(rpm -E %fedora)/home:milnet:demoreel.repo"
sudo dnf install demoreel
```

**Debian 13.** The first line names your distro's folder: `Debian_12` or
`Debian_13`, or on Ubuntu `xUbuntu_` and its version, such as
`xUbuntu_24.04`. If `curl` is missing, install it first:

```sh
repo=https://download.opensuse.org/repositories/home:/milnet:/demoreel/Debian_13
sudo install -d /etc/apt/keyrings
sudo curl -fL -o /etc/apt/keyrings/demoreel.asc "$repo/Release.key"
echo "deb [signed-by=/etc/apt/keyrings/demoreel.asc] $repo/ /" | sudo tee /etc/apt/sources.list.d/demoreel.list
sudo apt update
sudo apt install demoreel
```

**Arch.** Trust the key, add the repository to `/etc/pacman.conf`, then
install:

```sh
repo=https://download.opensuse.org/repositories/home:/milnet:/demoreel/Arch
curl -fL -o demoreel.key "$repo/x86_64/home_milnet_demoreel_Arch.key"
sudo pacman-key --add demoreel.key
sudo pacman-key --lsign-key "$(gpg --with-colons --show-keys demoreel.key | awk -F: '/^fpr/ {print $10; exit}')"
printf '[home_milnet_demoreel_Arch]\nServer = %s/$arch\n' "$repo" | sudo tee -a /etc/pacman.conf
sudo pacman -Syu demoreel
```

On openSUSE, Fedora and Mageia, ffmpeg still needs its H.264 encoder.
[Install](#install) has the commands for openSUSE and Fedora, and
`demoreel check` names them for Mageia.

## Install from source

This is for a distro with no package, or for the newest code on `main`.

**1. Install the programs it drives.** You need `python3` and `git`, and one
line for your distro:

```sh
# openSUSE
sudo zypper install ffmpeg xdotool xauth xorg-x11-server-Xvfb dbus-1-daemon
# Debian and Ubuntu
sudo apt install ffmpeg xdotool xauth xvfb dbus
# Fedora
sudo dnf install ffmpeg xdotool xorg-x11-xauth xorg-x11-server-Xvfb dbus-daemon
# Arch
sudo pacman -S ffmpeg xdotool xorg-xauth xorg-server-xvfb dbus
# Mageia
sudo dnf install ffmpeg xdotool xauth x11-server-xvfb dbus
```

On openSUSE and Fedora, take ffmpeg from Packman or RPM Fusion, as
[Install](#install) shows. On Mageia, `demoreel check` names the
repositories that have it. `--gpu` and sound need the programs listed there
too.

Text on a card or a caption also needs `fontconfig` and a font, which a
desktop normally has. On a bare system `demoreel check` says when they are
missing.

**2. Get demoreel and install it.**

```sh
git clone https://github.com/milnet01/demoreel.git
cd demoreel
sudo ./packaging/install.sh
```

It installs under `/usr/local`: the `demoreel` command, its translations, the
manual page, tab completion for bash, zsh and fish, and the window's entry in
the applications menu, with its icon. Then run
`demoreel check`, as [Install](#install) shows. The packages install under
`/usr`: every package build, the `.deb` included, passes `PREFIX=/usr` to
`install.sh`, and so does the reference layout `./ci.sh --packages` checks
each package against.

**To update it**, run `git pull` in the `demoreel` folder, then
`sudo ./packaging/install.sh` again.

**To remove it**, in the same folder:

```sh
sudo ./packaging/install.sh --uninstall
```

It removes the `demoreel` command, the folder `/usr/local/share/demoreel/`,
the manual page, the three completion files, the menu entry and its icon, and
a file an earlier
version installed that this one dropped. It also removes files left by an
install that stopped part way. A folder the install made goes once it is
empty. Folders other programs share stay.

## Any Claude Code session must be able to drive it

This is a machine-wide tool, not part of any one project. **Any Claude Code
session, working in any project, must be able to record with it** — that is why
it lives in its own directory rather than inside the app that first needed it.

Four requirements follow, and they are requirements rather than preferences:

- **Callable from anywhere.** It works regardless of which folder you are in,
  and nothing about any particular app is built in; the caller passes the
  command to run.
- **Discoverable without being told.** A session that has never heard of this
  tool still has to find it. A Claude Code skill does that job: a file of
  instructions in `~/.claude/skills/`, which Claude Code loads when a request
  matches its description. The maintainer's is called `record-demo` and is not in
  this repository. On another machine, write one that says to use `demoreel` for
  a request to record an app.
- **Safe to run at the same time as itself.** Two sessions may record at the
  same moment and neither should know about the other. So the private screen is
  *found*, never fixed — a hardcoded one is a collision waiting to happen, where
  the second run either fails or, worse, quietly records the first run's app.
  The screen has to report its own number back (that is what `Xvfb -displayfd`
  does, and `Xwayland -displayfd` on `--gpu`). Scanning for a free number
  is not a substitute: between finding one free and claiming it, another run can
  take it. The `--gpu` compositor's own connection name is found the same way:
  the compositor picks it, and demoreel reads back the name it picked.
  Everything a recording writes is keyed to its name, so simultaneous
  recordings need different `-n` values.
- **Never asks you anything.** No command prompts, opens a dialog or has a "pick
  a window" step. Only the window may ask the person at it. A session runs it,
  waits, and gets a file. Anything needing a human click is a design error here
  — that is exactly what made the existing tools unusable. Filming your real
  screen, once that is built, is the one exception: the desktop may ask your
  permission first.

It also cleans up after every run, including failures. A leftover private screen
holds its slot and slowly spoils the pool for later sessions.

## What it will never do

demoreel began as a small recorder. It is growing into a full video editor, for
any video and not only its own recordings, and 2.0.0 is that editor.
[ROADMAP.md](ROADMAP.md) lists what is planned. What works today is in
[Finishing a recording](#finishing-a-recording).

A feature is built only when it is on the roadmap. Every editing feature works
from a command or a script, so an AI can do whatever a person can. By 2.0.0
each works in the window too.

These limits stay, whatever is added:

- **It never films your real screen or a window on it, your webcam or your
  microphone unless you ask for that one by name, in that run.** In the window,
  that means choosing it again for each recording. A recording is of one app on
  a private display, and that stays the default. The window will say plainly
  that the real screen is about to be filmed. Filming the screen does not record
  the computer's sound: that needs asking for by name too, and `--audio` is only
  ever the recorded app's own. None of the three is built yet.
- **It never cuts anything out of a film on its own.** It may look for cuts and
  suggest them. A cut is made only when you accept it, or when your command or
  script asks for it.
- **It never leaves a program running in the background.** Work you started,
  such as saving a film, may go on while you do something else, and ends when
  it is done. None of it will outlast the window: closing it while a film is
  being saved will ask whether to finish or cancel.
- **No settings file changes what a command does.** Options go on the command
  line. An `edit` script describes one film, and a `--steps` file lists scripted
  steps. A saved project will describe one film too. None of them holds settings
  for demoreel, and none is read unless you name it. The window may offer back a
  project's unsaved work after a crash, and opens it only if you say yes. It
  will also remember what you choose in it, such as a keyboard shortcut, but
  never a choice to film your real screen, webcam or microphone. No command will
  read what it remembers. The one planned exception is your yes to a usage log,
  which is off until you turn it on.
- **No per-app profiles.** demoreel knows nothing about any one app; you pass
  the command to run. The one planned exception is a web address: demoreel will
  open a browser on the private display for it, with an empty profile.
- **No third kind of private screen.** The ordinary one covers ordinary apps and
  `--gpu` covers the ones needing the card. The second was added because the
  first demonstrably could not do the job for Vulkan, not because more choices
  are interesting.

## Things that catch you out

**An app that only allows one copy at a time will not start here.** If a copy is
already running on your real desktop, the new one hands over to it and exits
successfully — so demoreel sees a healthy process that never showed a window.
finbreak, another app by demoreel's author, does exactly this. Close the running copy first. The error
message says so, rather than looking like a demoreel bug. An app that keeps its
one-copy lock under its XDG folders can run beside your copy instead: point
those folders at a temporary one on the app's own command line. finbreak's lock
lives there.

**Recording with fresh settings can make a KDE or Qt app unreadable.** Pointing
`XDG_CONFIG_HOME` at an empty folder keeps your own settings out of the video,
but the app then gets a dark window with dark text. Copy your colour scheme into
that folder first, and the app draws normally:

    mkdir -p /tmp/cfg && cp ~/.config/kdeglobals /tmp/cfg/
    demoreel record -o demo.mp4 -- env XDG_CONFIG_HOME=/tmp/cfg myapp

Checked with `kcalc`: an empty folder gave labels too dark to read, and the
copied `kdeglobals` fixed them.

**A Qt app may print `Failed to create wl_display`.** That is expected. demoreel
gives the app an empty Wayland display name, so it uses the private screen
instead of your real one.

**Nothing manages windows on the private screen.** None is needed to record one
app, and adding one is a dependency for no gain. demoreel gives the app's window
the keyboard itself, which needs no window manager. An app whose dialogs need
arranging may misbehave; if that ever comes up the answer is a minimal window
manager, not more code here.

**An app that cannot use the older display system at all will not work.** Both
kinds of private screen rely on it. This is the honest limit of the design, not
a bug to fix.

**demoreel picks the biggest window on the private screen**, out of the ones
that have a name. Size is what separates a real window from a startup dialog
without knowing anything about the app — pick by search order instead and you
get the dialog about half the time, stretched to fill the frame while the real
window sits behind it.

**An app that names no window at all is not found.** demoreel says so after
waiting, and records anyway, so you get the app at its own size
rather than filling the frame. Nothing is lost but the sizing.

**An app that sets its own size after demoreel has sized it is put back once,
then warned about, never stopped.** demoreel sizes the window before
recording. An app that then picks another size records cropped, or with an
empty band beside it. If the halfway check finds this, demoreel sizes the
window to the frame again and says how far into the video that was; the part
before it may still be cropped. An app that takes its own size again, or a
change found only at the end, gets the warning: it names the size the app
chose, so record again with `-s` set to it. A `-d 0` run has no halfway check,
and `demoreel shot` only warns.

## Constraints already verified on this machine

Checked by running them, not assumed. This section is for maintainers. *This
machine*, here and in the sections below, is the maintainer's: openSUSE
Tumbleweed with a KDE desktop on Wayland.

- `Xvfb`, `xauth`, `xdotool`, `wmctrl`, `ffmpeg` and `xvfb-run` are installed.
  demoreel does not use `xvfb-run`: it starts `Xvfb` itself.
- `Xvfb :99 -screen 0 1600x1000x24` starts, and `xdotool getdisplaygeometry`
  against it returns `1600 1000`. The virtual display works.
- X11 automation is reliable *inside* Xvfb. The usual warning that `xdotool`
  hangs or silently fails under Wayland applies to the user's real session, not
  to a virtual X display, where every client is an X client.
- Unsetting `WAYLAND_DISPLAY` does **not** keep a client off the real
  compositor. Measured with GTK4 on this Wayland session: with the variable
  inherited, no window on `Xvfb`; with it unset, still no window on `Xvfb`;
  with it set to a name that cannot resolve, the window appears. `Xvfb` records
  black in the first two cases and the run otherwise looks entirely successful.
- Setting `WAYLAND_DISPLAY` empty also keeps a client off the real compositor,
  and lets a winit app start. winit reads any non-empty value as "use Wayland"
  and does not fall back, so a made-up name stopped it at start. Measured
  2026-10-22: with the variable empty, the window appears for GTK3, GTK4, Qt,
  SDL, winit and Flatpak apps, and for `vkcube` and `glxgears` on `--gpu`.
  This is why demoreel sets that variable empty rather than unsetting it or
  naming a display. It also removes an inherited `WAYLAND_SOCKET` from every
  process it starts. libwayland reads that variable ahead of
  `WAYLAND_DISPLAY`, and winit reads it when `WAYLAND_DISPLAY` is empty. With
  it set, a winit app stopped at start under the empty value, and `record
  --gpu` failed before recording.
- Chromium, and so Electron, chooses Wayland when `XDG_SESSION_TYPE` is
  `wayland`, and exits when it cannot connect rather than falling back.
  Measured 2026-10-22: a Brave Flatpak stopped at start with "Failed to
  initialize Wayland platform", with or without the three Flatpak flags. With
  `XDG_SESSION_TYPE=x11` it recorded on both backends. demoreel tells every
  app `x11`, which is true of the private display, and names no toolkit.
- A blank frame is measurable, and the margin is wide. On an empty 1280x800
  `Xvfb`, 99.994% of the frame is one grey level; a window only 200x100 brings
  that to 98%. Refusing above 99.9% separates the two without a threshold that
  needs tuning.
- `Xwayland` on a headless `cage` reaches the real GPU: `glxinfo` inside it
  reports `AMD Radeon RX 6600 (radeonsi)` rather than `llvmpipe`, and `vkcube`
  selects the discrete card through the `xcb` surface. `weston`'s headless
  backend was tried and falls back to software here (`Failed to initialize
  glamor`), so `cage` is not an arbitrary pick between the two.
- **The `--gpu` size must be set twice, and in order.** `cage`'s headless
  screen starts at 1280x720, and a full-screen `Xwayland` is scaled into it.
  `wlr-randr` resizes `cage`'s screen, but an `Xwayland` already running keeps
  its first size: resized to 1920x1080, a full-frame window filled only the
  top-left 1280x720. So demoreel resizes `cage`'s screen first, then starts
  `Xwayland` with the same size. Measured that way at 1600x900: a full-frame
  window covered the whole recorded frame, unscaled. `xwfb-run` starts `cage`
  and `Xwayland` together, with no step between, which is why demoreel no longer
  uses it.
- **The compositor's copy of the picture sees every frame; the X side's does
  not.** On a busy 3D app over the same 12 seconds, `wf-recorder` on `cage`
  captured 643 frames, all different. `x11grab` on the X side captured 588, of
  which 156 differed from the one before. The app was drawing about 54 frames a
  second throughout.
- **"The picture changed" is one test, for `motion` and the `--gpu` note
  alike, set where a stuttering video cannot pass as smooth.** x264 improves a
  picture over the frames after it changes. Measured 2026-09-30 on patterns
  with a known number of new frames, encoded as the recorder encodes, counting
  any 8x8 block that moved by more than the threshold: 9 new frames in 90
  scored 44 at 256 and 9 at 640, and 36 in 360 scored 167 and 36. On real
  `--gpu` recordings (2026-10-02) an app drawing about 39% new frames scored
  73% at 256, so the note stayed silent, and 39% at 640. The cost of 640: a
  gradient drifting a little each frame, new in all 360, scored 145, so a
  video of such faint movement can be noted when it is smooth. A moving
  pattern with edges scored 60 of 60 at both. The note never fails a run, so
  a wrong note costs less than a missed stutter.
- **An input that never ends fills the memory.** While the finishing commands
  were built, an animated `.png` read with ffmpeg's own looping, behind
  another scene, took ffmpeg to 14 GB in six minutes. Every stream in a film is
  now cut to its own number of frames, pictures repeat inside the filter graph
  where a frame is made only when wanted, and the ffmpeg that makes a film is
  stopped once it uses more than half the machine's memory. The limit counts
  memory in use, not what ffmpeg reserves: a film of windowed scenes reserved
  4 to 6 GB while using 1.3 GB.
- **`wf-recorder` draws no pointer.** With the pointer moved over the app, none
  of the 39 frames of a recording showed it; `x11grab` on the same X screen drew
  it at that spot. `wf-recorder` has no option to draw one.
- **The private display is private to this run, and that is enforced rather
  than assumed.** Both backends put an `MIT-MAGIC-COOKIE-1` cookie on the
  display. Measured before the cookie existed: a local client with no
  credential read the geometry and grabbed a frame of what was on screen.
  Measured after: the same client is refused, and one holding the run's cookie
  still works. File permissions on the socket are not an alternative — `Xvfb`
  listens on an abstract socket too, which has none. On `--gpu` the compositor
  has a socket of its own, which `wf-recorder` reads the picture through. `cage`
  makes it in your private runtime folder (`/run/user/<uid>` on most machines).
  If none is available, it uses demoreel's private run folder. Only programs
  running as you can reach the socket.
- **The privacy promise is measured, not just argued.** Every other claim here
  has a measurement behind it; this one rested on the reasoning that nothing of
  the user's session is on the display, so nothing of it can be in frame. Tested
  instead: with KDE's Magnifier enabled and a window of one unique colour open
  on the real desktop, both backends recorded and every frame was decoded at
  full resolution. No pixel came within 40 of the marker colour — the closest
  was 135.8 under `Xvfb` and 191.9 under `--gpu` with `wf-recorder`, every
  `--gpu` frame the shaded LunarG cube — and the whole `Xvfb` recording
  measured zero saturation, so nothing coloured reached it at all.
  The detector was shown able to fire: over a clip that really is the marker
  colour, encoded the same way, it matched every pixel.
- **Scripted `-a` actions work on the `--gpu` path**, not only under `Xvfb`.
  Measured: `-a 'click 130 453' -a 'key Down'` against `gtk4-demo` on the
  compositor selected the clicked row and then moved the selection down, both
  visible in the frames. Clicks and keystrokes both arrive; no extra flag, no
  different `DISPLAY`. Worth stating because the failure would have looked like
  a boring app rather than a broken feature.
- **A Wayland-only app is the design's limit.** `--nosocket=wayland` breaks such
  an app rather than redirecting it, and `--gpu` does not rescue it: that
  backend also pushes the app to X11. Its recorder would see a native window,
  but finding the window, sizing it, the scripted steps and the blank check all
  work through X.

## Signs it is working

The four things demoreel must do, each labelled so a roadmap item can name
the one it serves. Each bar lives in the section linked; this list points at
it and does not restate it.

- **S1 — The video shows the app, never a flat colour.** A blank recording
  fails the run instead of being returned. The threshold is under
  [Constraints already verified](#constraints-already-verified-on-this-machine).
- **S2 — Nothing of your real desktop is in the frame.** How:
  [How it avoids filming your desktop](#how-it-avoids-filming-your-desktop).
  The measurement is the privacy entry under
  [Constraints already verified](#constraints-already-verified-on-this-machine).
- **S3 — Any Claude Code session can run it unattended.** The bars are in
  [Any Claude Code session must be able to drive it](#any-claude-code-session-must-be-able-to-drive-it).
- **S4 — A video demoreel recorded is used outside this repository.** This is
  the 1.0 condition in
  [versioning-overrides.md](docs/standards/versioning-overrides.md).

## Status

Working. One file, `demoreel`, Python 3 and the standard library only;
`demoreel window` also needs PySide6.

Verified by recording: a plain app, scripted typing, ending a run early with
`stop`, two concurrent recordings landing on different displays, and every
failure path leaving no stray `Xvfb` behind. Flatpak targets work too.

`--gpu` verified the same way, by looking at the frames: `vkcube` recorded as a
hardware-rendered spinning cube, an ordinary app sized to fill the frame,
a `--gpu` run and an `Xvfb` run side by side on different displays, and no
`cage` or `Xwayland` left running afterwards. It has since been used on a real
target — a hardware ray-traced renderer, recorded headlessly at 1280x800.
Re-checked after `--gpu` moved to recording the compositor: `vkcube` as a shaded
cube filling an 800x600 frame, an H.264 `yuv420p` file with its index at the
front, typed text and a keypress arriving in the app, and no `cage` left
running afterwards.

The finishing commands verified on 2026-09-30 by making films and looking at
their frames:
a title card, a caption on its dark band over a recording, and a picture card
under its title, all in bold type that reads at a glance. A film of four
scenes, one with an animated picture and a crossfade, came out at its planned
length to the frame, 104 frames, using 116 MB of memory. Styled text verified
the same day, by looking at frames and by breaking each part of the code in
turn to see its check fail: a colour, an outline, a shadow, a named font, a
band that fades with its text, and each of the three places.

`--audio` verified on 2026-10-10 on the default backend, by recording and
measuring: a tone from each of `paplay`, `aplay` and `pw-play` reached the
video, and none reached the speakers; a white flash and the beep played with it
landed within 13 ms of each other over four runs; two runs at once did not hear
each other. Each of those checks was broken in turn to see it fail. `--gpu
--audio` verified on 2026-10-14 the same way: all three tones reached the
video and none reached the speakers. Its sound is not yet in step: the beep
landed 50 to 132 ms after the flash over four runs (DEMO-0201, an item in [ROADMAP.md](ROADMAP.md)). The delay is
`wf-recorder`'s: it dates its sound from after it has connected to the sound
server, so the fix is waiting on `wf-recorder`.

`--settle` is checked by the gate against a window that is one flat colour for
four seconds and then draws: without it the blank check fails the run; with it
the picture is there in the first frame.

## Checks

`./ci.sh` is the whole gate. Among its steps: the linter, at the version and
against the ruleset `ci.sh` and `ruff.toml` pin between them; a parse; a check
that every flag this README documents is one the tool accepts; a smoke recording
that samples a frame and fails if the app never reached the picture; its
counterpart, a run made to draw nothing, which must be refused rather than
returned; a run whose scripted `wait`, `type` and `key` must arrive, checked by
having the app itself write back what it received; a `-d 0` run ended with
`stop`; a check that a client with no auth cookie cannot reach the display;
and a run-state directory we do not own, which must be refused. `.github/workflows/ci.yml` installs the
programs and runs that same script, and takes the linter version and the
documentation-only decision from it rather than restating them. Add a check to
`ci.sh`, never to the workflow.

**It needs a few programs beyond demoreel's own**, and names any that is
missing. On Ubuntu 24.04, which GitHub runs it on, these lines install them
all:

```sh
sudo apt install python3 pipx xauth procps groff-base $(./ci.sh --ci-packages)
pipx install "ruff==$(./ci.sh --ruff-version)"
```

**The finishing commands have their own checks, and `./ci.sh --finishing` runs
only those.** They make their inputs with ffmpeg, not by recording, so they
need no display. Each holds one sentence of
[Finishing a recording](#finishing-a-recording): the frames a cut keeps, where
text and fades show, a film's length, what is refused, and that a failure
leaves nothing behind. The full gate runs them too.

**A new option has to be written in several files, and one command lists
them.** `./ci.sh --option-places --zoom poster` names each place an option of
`poster` must appear: the parser, its help in the translation template, the
manual page, the three completion scripts and `poster`'s section of this
README. It marks each present or missing, so run it before the work and again
after. Without a command it checks every command that already takes the
option.

**Some of its steps only run where the machine can run them**, and each says
why when it skips. Two matter most. One records
`--gpu -- vkcube` and needs a graphics card with `cage`, `Xwayland`,
`wf-recorder` and `wlr-randr`, and an ffmpeg library under `wf-recorder` that
has libx264; another
records a real Flatpak, with no flags and with the three, and needs that
application installed. Both skip on GitHub — so the checks GitHub runs
still cover the ordinary backend alone. And a green step is not the same as a
good recording: the check can tell a flat colour from a picture, nothing more,
so a change to either path is still worth *looking* at.

**It also runs the whole gate again on GitHub's Ubuntu**, in a local
`ubuntu:24.04` container with that release's packages, as a normal user on four
cores. On a machine with eight cores or more, that copy runs beside the other
checks on four cores of its own; with fewer, it is the last step. A pass on this machine's newer ffmpeg once failed on GitHub's older one,
and this step is what catches that before a push. Build its image once with
`./ci.sh --parity-build` (it needs `podman`). Without the image the gate still
runs, and its last line counts the Ubuntu step as a skipped part.

It runs before a push, once you have turned on the hook this repository ships.
Do this after cloning:

```sh
git config core.hooksPath .githooks
```

Without it a clone has `ci.sh` and nothing that runs it. The hook gates the
commits being pushed rather than your working tree — those are the same only
when the tree is clean, and an uncommitted fix would turn the run green for
commits that will go red.

On GitHub, a push with only documentation changes since the last passing gate runs
`./ci.sh --docs` instead — the gate-wiring check,
the flag check, the check that every `--help` example parses, the check that
the man page names every option, the readability check, and the checks of the
install lines and the language pages among others. `./ci.sh --docs-glob` is
the only definition of what counts as documentation here, and the gate fails in
*both* modes if the local git config has drifted from it. That check runs before
the documentation mode exits, deliberately: the glob is what selects the mode,
so a check sitting behind that exit could never fire in the mode it guards.

Neither the hook nor the workflow matches against that glob itself. The hook
pipes the changed paths into `./ci.sh --docs-mode`, and the workflow asks
`./ci.sh --github-mode` once for both jobs. On a push, it looks through the
branch's 100 most recent passing push runs and checks from the first whose
commit is an ancestor of the push. A push with no usable passing run gets the
full gate. A pull request still checks from its base commit. A rename counts as
both its old name and its new one, so moving code to a `.md` runs the full gate.

## Languages

Messages on standard error and the text of `--help` follow your language
settings — the `LANGUAGE`, `LC_ALL`, `LC_MESSAGES` and `LANG` variables. The
manual page's ENVIRONMENT section says how they are read. The translations
are in [`po/`](po/), and a language without one is shown in English. Each is in
one of three states: a draft, reviewed (checked thoroughly by machine), or
confirmed (checked by a native speaker). A draft or reviewed language says
which on the last line of `--help`. The manual page itself is in English.

Each language also has a short page, linked at the top of this file: § Install
and § Quick start, translated. Its commands are the ones here, and the gate
fails if they differ. The rest of this README is in English only.

What a script reads never changes with the language: the paths on standard
output, `motion`'s report and `--version`. `LC_ALL=C` gives English whatever
the other settings say.

A draft or reviewed language was written without a native speaker. If you
speak one of these languages, please help:
[CONTRIBUTING.md](CONTRIBUTING.md) says how to suggest a better wording and
how a language becomes confirmed. The gate fails if this list and `po/`
disagree.

| Language | Code | State |
|---|---|---|
| Afrikaans | `af` | reviewed |
| Arabic — العربية | `ar` | reviewed |
| Chinese, Simplified — 简体中文 | `zh_CN` | reviewed |
| Chinese, Traditional — 繁體中文 | `zh_TW` | reviewed |
| Dutch — Nederlands | `nl` | reviewed |
| French — Français | `fr` | reviewed |
| German — Deutsch | `de` | reviewed |
| Hebrew — עברית | `he` | reviewed |
| Italian — Italiano | `it` | reviewed |
| Japanese — 日本語 | `ja` | reviewed |
| Korean — 한국어 | `ko` | reviewed |
| Polish — Polski | `pl` | reviewed |
| Portuguese, Brazil — Português do Brasil | `pt_BR` | reviewed |
| Russian — Русский | `ru` | reviewed |
| Spanish — Español | `es` | reviewed |
| Ukrainian — Українська | `uk` | reviewed |

## Versioning

`demoreel --version` reports the version. It goes before the subcommand, not
after it — it is a flag on demoreel itself rather than on `record`.
[docs/standards/versioning-overrides.md](docs/standards/versioning-overrides.md)
names the surfaces that count as breaking, what reaching 1.0 requires, and how
each release's number is chosen: it is the number the roadmap gave that
release. That file is the only statement of it; this one would drift.

[CHANGELOG.md](CHANGELOG.md) records what each release contains. Each tagged
release has its own section, and changes not yet released sit under
`[Unreleased]`.

## Security

demoreel runs as you, gains no privilege and opens no network listener. The
private display is behind a one-off cookie and the run-state directory is
refused unless you own it. [SECURITY.md](SECURITY.md) names every boundary,
and says how to report anything not listed there.

## Roadmap

[ROADMAP.md](ROADMAP.md) lists what is planned and what is done. Each item has
an id such as `DEMO-0201`, which the other documents use to name it. The file is
generated from a database on the maintainer's machine, so a change made to the
file itself is overwritten. To propose a change,
[open an issue](https://github.com/milnet01/demoreel/issues).

## License

MIT — see [LICENSE](LICENSE).
