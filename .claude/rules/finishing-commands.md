---
paths:
  - "demoreel"
  - "ci.sh"
---
# The finishing commands

`README.md` § Finishing a recording is their contract. One renderer,
`make_film`, turns a list of scenes into one film; `edit` reads the
scenes from a script and each shortcut builds them from its options. Add a
behaviour to the renderer, never to one shortcut, or the two ways of asking
stop agreeing.

- **The picture is drawn in pieces, and the sound in one graph after it.**
  Drawn by one ffmpeg, 24 windowed scenes at 1600x1000 peaked at 4.6 GB; in
  pieces of about `PIECE_SCENES` they peak at 1.13 GB (measured 2026-10-30).
  The last ffmpeg
  joins the pieces with `-c:v copy`, so each frame is encoded once. Never let
  it encode them again.
- **A piece starts on the frame its scene starts on in the whole film.**
  `xfade` rounds its offset to the nearest frame, half a frame up, and a cut
  starts where the scene before ends. `scene_frames` works that out. A piece
  placed by adding up seconds came out a frame off at its joins, against
  the sound. `ci.sh` compares a film in pieces with the same film in one.
- **A crossfade over a join is drawn in the later piece.** That piece starts
  with the last frames of the scene before, from where the crossfade begins,
  and the earlier piece stops there. A clip is read and drawn only from there
  where `late_start` allows it: not with a ring or a hold, nor from a file whose
  frames `is_steady` cannot place exactly. So an effect that counts frames
  (`n`, `on`) must add `skip`, or it starts over in the crossfade. `ci.sh` compares the two ways of drawing.
- **A zoom scales its whole clip to twice the size, the still part included.**
  Scaling the part before the zoom once is about a fifth cheaper, but small text
  is then sharp until the zoom starts and softens on that frame: up to 64 levels
  of 255 (measured 2026-12-23, DEMO-0484).
- **A `split` is frame for frame by number.** Each slice takes
  `settb=1/first_rate,setpts=N`, so `hstack` pairs frame N with frame N whatever
  the files' timestamps say. Do not change it to the `PTS-STARTPTS` a clip uses,
  and do not drop the `settb`: files of 1/15360 and 1/90000 paired their last frame
  wrongly without it. Each slice has its own `-ss` and `-t`, the first slice's frame
  numbers over its own rate. One `fps`, after the `hstack`, so a change of rate drops
  the same frame from every slice. `tpad` gives that `fps` a frame past the last, and
  the scene's `trim` takes it off. The contract is `docs/specs/DEMO-0285-split-scene.md`.
- **A `split` weighs its slices in `film_pieces`.** `PIECE_SCENES` counts decoders:
  `scene_weight` is 1 for a clip or a card, and a split's number of slices. A film
  with no split is cut as before, and `ci.sh` holds that with a literal.
- **A ring costs only its half second.** Each `ring` is one frame drawn by `geq`,
  repeated by `loop`, cut by `trim` to its half second and started at its moment
  by its timestamps; its `overlay` takes `eof_action=pass`, so the clip goes on
  without it. Do not make it a stream as long as its scene, switched by `enable`:
  each ring would then scale a frame for every frame of the scene. It goes in
  before the clip's `fps`, so before anything scales it, and a `tpad` after the
  last ring gives that `fps` a frame to spare, as on a `split`. The contract is
  `docs/specs/DEMO-0286-trailer-effects.md`.
- **A piece's frames are counted, because ffmpeg's exit status is not
  enough.** Out of memory, it logged a scaler error, wrote 9 frames of 25 and
  exited 0 (measured 2026-10-30, under `ulimit -v`). `run_film_ffmpeg` compares
  the count in the file's index with the count planned.
- **A sound line starts after a finite stretch of `anullsrc`.** Filling
  the gap with `aresample` held it all in memory.
  Followed by `atrim` and mixed, `adelay` lost its delay or kept it according
  to the order ffmpeg asked for frames in: a sound at 1.5 played at 0 once the
  sound had a graph of its own.

- **Every stream in the filter graph must end.** An input that never ends is
  buffered without limit by whatever is waiting for it. An animated `.png` read
  with `-ignore_loop 0`, sitting behind another scene in a `concat`, took
  ffmpeg to 14 GB in six minutes on this machine (2026-09-30). So each scene is
  cut with `trim=end_frame`, a card's picture is read once and repeated by the
  `loop` filter, which makes a frame only when one is wanted, the output has
  its own `-t`, and `memory_cap` limits that ffmpeg's memory. Never loop a
  picture at the demuxer (`-ignore_loop 0`, `-loop 1`, `-stream_loop`), and do
  not remove any of them: each covers a mistake in the others. The sound has
  the same bounds: a scene's sound is cut with `atrim`, a silent one is
  `anullsrc` with its `duration` set, music is repeated by `aloop` with an
  `atrim` after it, never by `-stream_loop`, and a `sound` line's file is
  padded and cut to the film's length with `apad` and `atrim`.
- **A film adds up its scenes in whole frames.** `trim=end_frame` keeps whole
  frames, so a scene lasts its frame count over the rate, not its `length`.
  `begins`, `total`, the `xfade` offsets and the plan all use that. Adding up
  `length` misplaces a crossfaded scene's picture against its sound by up to
  half a frame for each scene before it.
- **`amix` takes `normalize=0`.** Its default divides each input by the
  number of inputs, so the music and the clips would not sit at the levels
  the caller set (DEMO-0177).
- **Try a new graph under a memory limit first.** `( ulimit -v 6000000;
  timeout 40 ./demoreel edit ... )` fails a runaway in seconds with "Cannot
  allocate memory". Other sessions share this machine's memory.
- **`concat` hands on a microsecond timebase, and `xfade` refuses inputs whose
  timebases differ.** The `fps` after each `concat` puts the film's back. A
  film with a cut followed by a crossfade fails to start without it. Before
  it, `setpts=N/(rate*TB)` gives each frame the time its number says:
  `concat` counts a one-frame scene as lasting nothing, and stamped the next
  scene's first frame on top of it (DEMO-0291).
- **A steady clip's cut is snapped to its own frames.** The frame on screen at `to`
  is kept, which is what lets `motion`'s `last change` be used as a `to`. The
  seek starts half a frame early and the read ends half a frame late, so
  neither edge turns on how a float rounds. Do not replace that with `-ss` and
  `-t` at the times as given: the last frame is then kept or lost by rounding.
- **A time picks the frame on screen then, with a little slack, in one place.**
  `frame_at` serves a steady clip's `from` and `to`, `poster -t` and `sheet`'s
  times. With uneven frames, `pause_seek` looks up the picture at `from` or
  a still's moment by its own time. `motion` prints three decimals, so a frame
  starting at 1.33333 comes back as 1.333; without
  `TIME_SLACK` a cut there lost frame 40 of a 30-a-second clip (DEMO-0137).
  Do not go back to a bare `floor` or `ceil`, and do not snap in a second
  place.
- **A text shows up to its `to` and not on it**, so captions can sit back to
  back. A clip's `to` is inclusive and a text's is not; both are in README.
- **The bold font is passed as a file.** drawtext's `font` option takes a
  fontconfig pattern and ignores the weight in it: `Sans:bold` drew the regular
  face, measured by width. `text_font_file` asks `fc-match` for the file.
- **`fc-match` never says no, so a named font is checked by family.** Asked
  for a font the machine lacks it answers with another: `Noto Sans Mono` came
  back as Liberation Mono. `text_font_file` compares the family it answers with the
  one asked for and refuses a different one. Do not drop that comparison. A
  hyphen in a family's name is escaped first: unescaped, fontconfig reads it
  as the start of a size.
- **A text's band is the text's own box, and that is how it fades.**
  `drawbox` cannot change with time; drawtext's `boxw` box follows the text's
  `alpha`, as do its outline and shadow (measured on ffmpeg 6.1.1 and 8.1.2).
  An ffmpeg without `boxw` gets `drawbox`, and a fading band is refused there.
  No ffmpeg older than 6.1.1 has been measured.
- **Text is measured by drawing it.** `text_size` draws the line on a black
  strip and reads ffmpeg's `bbox`. The refusal of a too-wide line rests on it,
  and so does `demoreel check`'s text line. The strip is wider than the frame's
  room: narrower, a line too wide for the frame measured as fitting.
- **A film keeps no source's tags or chapters.** ffmpeg copies the first input's
  by default, into a piece and into the film, so both ffmpegs take `NO_TAGS`.
- **A measurement comes from what a file cannot write.** ffmpeg's log repeats a
  file's name and tags, and a name holding a line break makes a whole line that
  starts as a filter's does (measured). So `motion` reads `metadata=print` on
  stdout, after `metadata=delete`, at `-loglevel error`, and `volume_measured`
  takes only what follows the last `n_samples`, which the filter prints as it
  closes. Music loudness uses the last `astats` summary at close, so float
  peaks above full scale survive measurement. Do not go back to reading
  `showinfo`, or a first match.
- **A run of a file someone else made goes through `run_capped`.** It reads both
  pipes as they fill and keeps the last `OUTPUT_KEPT` bytes of each, and
  `run_on_file_capped` adds `memory_cap`. ffmpeg's log reached 300 MB in Python's
  memory on the old read, and a file can make it say more.
- **A file someone else made is read through `media_input` or `probe_input`.**
  They give its absolute path, so its name is no protocol or option, under a
  protocol list and a format list. The format list is `ffmpeg -demuxers` less
  `REFUSED_FORMATS`, since README promises any video ffmpeg can read. Do not
  swap it for `-protocol_whitelist` alone: a playlist opens a file, measured.
  The list of a film's pieces is demoreel's own, and takes neither.
- **A film has its limits in one place.** `check_length`, `FILM_RATE_MOST`,
  `SOUND_INPUTS_MOST` and `music_loop_most` are checked before anything is made, and the disk beside `-o` is watched while it
  is. Each is in README, so a change moves both.
- **"The picture changed" is one test, `NEW_FRAME` (640), for `motion` and
  the `--gpu` note.** Below 640 x264's sharpening after a change counts as new
  frames, so a stuttering video reports as smooth: on real `--gpu` recordings
  256 scored 39% new frames as 73%, and the note stayed silent (DEMO-0134). At
  640 a faint drifting gradient scores low, so the note can fire on a smooth
  video. That is the accepted side: the note never fails a run. So `ci.sh`'s
  stutter fixtures are `testsrc2`, whose movement has edges; `testsrc` moves a
  gradient and scores 39%. Do not lower the threshold for the note alone, and
  do not go back to `testsrc`. The measurements are beside the constant.
- **Everything is written to a `new_part` beside `-o` and moved there by
  `move_into_place` when whole**, which is what makes "a failure leaves nothing
  at `-o`" true. Do not write to `-o` directly, and do not name a part after the
  output: another user could plant that name first, and two runs would share it.
