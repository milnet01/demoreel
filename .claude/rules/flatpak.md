---
paths:
  - "demoreel"
  - "ci.sh"
  - "README.md"
---
# Flatpak targets: plain first, three flags as the fallback

A plain `flatpak run <app-id>` records. Under demoreel's empty
`WAYLAND_DISPLAY`, Flatpak gives the sandbox no Wayland socket, so a
`sockets=fallback-x11;wayland` manifest binds X11, and to the private display
named in `DISPLAY`. Measured 2026-10-22 with finbreak and PeaZip (fallback-x11)
and VICE (x11 only), no flags, each drawing. Before DEMO-0281 the made-up name
counted as Wayland present, so fallback-x11 bound nothing and the flags were
required. A Brave Flatpak, which needed `XDG_SESSION_TYPE=x11` as well,
records plain since DEMO-0283, on both backends.

README keeps the three flags as the fallback for an app the plain command does
not bring up:

    demoreel record -o demo.mp4 -- \
      flatpak run --socket=x11 --nosocket=wayland --filesystem=/tmp/.X11-unix <app-id>

`--socket=x11` and `--filesystem=/tmp/.X11-unix` grant X11 to a manifest that
lacks it. `--nosocket=wayland` is a spare guard, kept in the recipe by the
user's decision (2026-10-22): it costs nothing, and holds if demoreel's
environment changes. Do not drop it from the recipe as dead. demoreel no
longer warns about missing flags (DEMO-0284, user's decision 2026-10-22): the
warning fired on plain commands that work.

**Do not swap the flags for `QT_QPA_PLATFORM=xcb`**, which is the fix most search
results suggest. Two reasons, and the first is the one that matters here: it is
Qt-only, so a GTK target ignores it and the tool would need to know each app's
toolkit — per-app knowledge this tool exists not to carry. It is also unstable
across Flatpak releases (OBS issue #11847: works on 30.2.3, fails on 31.0.1,
closed *not planned*). Denying the socket removes the escape route; the env var
merely asks the toolkit not to take it.

The flags belong to the caller's command, not to demoreel. A `--flatpak`
convenience flag would be the first step into the per-app profile registry the
README rules out.
