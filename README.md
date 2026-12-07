# vision

Full-screen image and video playback from a Linux virtual console, a YHWH Shaddai shell, or an X11 desktop. `vision` uses mpv for playback and provides the same keyboard-driven overlay for seek, volume, playlist, and track controls.

## Run

Use Bash and mpv 0.40 or later with Lua and support for either DRM or X11. Run `./vision` from the active Linux console, its Shaddai shell, or an X11 session such as Benammon. You can also link the launcher into a directory on your `PATH`.

```sh
mkdir -p ~/.local/bin
ln -s "$HOME/src/root/src/the-third-mountain/vision/vision" ~/.local/bin/vision
```

```sh
./vision                                  # Open a file or URL interactively
./vision 'movie.mkv'                       # Play a video
./vision 'cover.png' 'photos/'             # View a still and queue a directory
./vision --slideshow 4 --shuffle 'photos/' # Advance stills every four seconds
./vision --playlist 'watch.m3u'            # Open a playlist
./vision 'https://example.org/movie.mp4'   # Play a direct media URL
```

Stills stay open until you move to another item. In a mixed queue, videos advance when they finish and stills wait for input. Use `--slideshow` to advance stills automatically.

## Controls

| Key | Action |
| --- | --- |
| `Space` | Play or pause |
| `s` | Stop playback and keep the playlist |
| `n` / `p` | Next or previous item |
| `←` / `→` | Seek 10 seconds, or browse stills at normal zoom |
| `Shift+←` / `Shift+→` | Seek 3 seconds |
| `Ctrl+←` / `Ctrl+→` | Seek 60 seconds |
| `↑` / `↓` or `Ctrl+↑` / `Ctrl+↓` | Change volume in video playback |
| Scroll up / down over the video | Raise / lower volume |
| `m` | Toggle mute |
| `+` / `-` / `=` | Change or reset playback speed, or zoom or reset a still |
| Arrow keys on a zoomed still | Pan |
| `f` | Toggle fit and fill |
| `r` | Rotate the picture |
| `e` / `E` | Step forward or backward one frame |
| `v` / `b` / `j` | Toggle subtitles, cycle audio tracks, or cycle subtitle tracks |
| `V` / `B` | Load a subtitle or audio file |
| `o` / `O` | Open or queue a path or URL. Use Tab to complete local paths |
| `l` / `t` | Choose a playlist item or track |
| `g` | Jump to a playback time |
| `i` / `Tab` / `?` | Show media info, playback controls, or keyboard help |
| `Shift+s` | Save a PNG frame in the launch directory |
| `Esc` | Dismiss the overlay |
| `q` | Quit |

Modifier keys depend on the console keymap. Plain arrows provide seek and volume on virtual consoles that send the same sequence for modified arrows.

## Options

| Option | Purpose |
| --- | --- |
| `--software` | Use software rendering on the current display |
| `--device PATH` | Select a KMS card such as `/dev/dri/card1` |
| `--connector NAME` | Select an output such as `HDMI-A-1` |
| `--mode MODE` | Set a display mode such as `preferred` or `1920x1080@60` |
| `--check` | Inspect the console and playback setup |
| `--loop` / `--shuffle` | Repeat or shuffle the queue |
| `--slideshow SECONDS` | Set how long each still remains on screen |
| `--start TIME` | Start at a time such as `01:20` |
| `--playlist FILE` | Load a playlist file |
| `--mute` | Start muted |
| `--sub-file FILE` / `--audio-file FILE` | Load external subtitles or audio |
| `--hwdec MODE` | Set mpv’s hardware decoding mode |
| `--log-file FILE` | Write an mpv diagnostic log |
| `--help` / `--version` | Print usage or version information |

## Display troubleshooting

On a Linux console, the session needs access to the DRM card and permission to become DRM master. Run `vision --check` to see the detected host console, display backend, and available renderers. For software rendering, run `vision --software movie.mkv`.

In Shaddai, `q` returns to the shell and restores the graphical workspace. Quit playback before switching VTs when you started `vision` from a Shaddai pane. mpv needs a direct console for VT switching during playback.

Use `--device` and `--connector` to choose the card and monitor on multi-GPU or multi-display systems. mpv can list connectors and modes with `mpv --no-config --drm-connector=help` and `mpv --no-config --drm-mode=help`. [mpv video output documentation](https://mpv.io/manual/stable/#video-output-drivers)
