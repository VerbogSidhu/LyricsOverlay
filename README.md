# Lyrics Overlay

A tiny menu bar app for macOS that shows the lyrics of whatever Apple Music is playing, one line at a time, in a see-through panel pinned to the top-right corner of your screen. It floats over every Space and full-screen apps, never steals focus, and lets clicks pass straight through it.

Lyrics come from [LRCLIB](https://lrclib.net), a free community database of time-synced lyrics (no account or API key). Apple Music doesn't share its own lyrics with other apps, so this is the next best source.

## Build and run

You need macOS 14 or later and Xcode (Xcode 26 gets you the Liquid Glass look on Tahoe; older Xcode builds fine and falls back to a frosted panel).

```bash
cd LyricsOverlay
./build-app.sh
open "build/Lyrics Overlay.app"
```

Drag `build/Lyrics Overlay.app` into `/Applications` if you want to keep it. A quote bubble icon appears in the menu bar. There's no Dock icon.

## First run: the Music permission

1. Open the app. The card shows up straight away in the top-right corner ("Waiting for Apple Music" until the first song plays).
2. macOS asks: "Lyrics Overlay wants access to control Music." Click **Allow**. If no prompt shows, open the menu bar icon and pick **Allow Access to Music…**.
3. Play a song. The card shows the title, then the lyrics.

After that first ask, Lyrics Overlay appears in System Settings > Privacy & Security > Automation, with Music under it. If you clicked Don't Allow, turn Music on there. Without the permission it still shows lyrics, but timing starts from when the song started, so seeking throws it off.

You can also reset the answer and get the prompt again:

```bash
tccutil reset AppleEvents dev.lyricsoverlay.app
```

## Signing

`build-app.sh` signs the app ad hoc, which is fine for your own Mac. Each rebuild changes that signature, so macOS may ask for the Music permission again, or quietly keep blocking it. Run the `tccutil` line above if lyrics stop appearing after a rebuild.

To keep the permission across rebuilds, sign with your Apple Development certificate instead:

```bash
security find-identity -v -p codesigning     # copy the "Apple Development: …" name
SIGN_ID="Apple Development: Your Name (TEAMID)" ./build-app.sh
```

## yabai

The overlay is a non-activating floating panel, so yabai normally leaves it alone. If yabai ever tiles it, add this to your `.yabairc`:

```bash
yabai -m rule --add app="^Lyrics ?Overlay$" manage=off
```

## What it looks like

A glass card in the top-right corner with the current lyric in bold, right-aligned, and the next line under it, smaller and dimmer. The card is exactly as wide as the text: a short line makes a small card, and a long line wraps onto two even lines (at most 380pt wide).

Everything moves on springs, the way Apple Music's lyrics do. When the song reaches the next line, the old line drifts up and blurs away, the next line grows into its place, the new upcoming line rises in from below, and the card reshapes on the same spring. Intros and instrumental breaks show three softly breathing dots. If Reduce Motion is on in System Settings, lines simply crossfade.

## Menu bar options

The menu is a plain Mac menu, built when you click the icon, so it stays still while lyrics play.

- **Show Lyrics** hides or shows the overlay.
- **Hide When Paused**: on by default. The card blurs away about half a second after Music pauses, stops or quits (a quick pause and play doesn't flicker) and springs back the moment it plays.
- **Show Next Line** adds the upcoming line under the current one, smaller and dimmer.
- **Text Size**: Small, Medium (default) or Large.
- **Style**: Liquid Glass (default on Tahoe), Frosted, or Text Only (white text with a soft shadow, no card).
- **Lyrics Timing**: show this song's lines 0.5s earlier or later, or reset. Saved per song.
- **Reload Lyrics** fetches the lyrics for the current song again.
- **Lock Position**: on by default, so clicks pass straight through. Turn it off to drag the card anywhere; it remembers the spot. **Move to Top Right** puts it back.
- **Open at Login**, **Troubleshooting** (Open Log File, Clear Lyrics Cache, Open Automation Settings) and **Quit**.

## If something's off

Open the menu bar icon and pick **Open Log File** (it's `~/Library/Logs/LyricsOverlay.log`). It records the permission answer, Music errors, every song change, each LRCLIB request with its status, and where the panel sits on screen.

The app reads Music's playback position three ways, in order: ScriptingBridge, a full AppleScript, then a one-line AppleScript. The log line "Reading Music position with …" says which one is working, and "Reader failed: …" lines give the exact error for each one that didn't. If all three fail, the card says "Music isn't answering, timing may drift" and the lyrics run on a clock started when the song began.

## Your own LRC files

Drop `.lrc` files into `~/Music/Lyrics/`, named `Artist - Title.lrc` or `Title.lrc`, matching what Music shows. They win over LRCLIB, so you can fix a bad sync or add songs LRCLIB doesn't have.

## How it works

| File | Job |
| --- | --- |
| `MusicBridge.swift` | Reads Music's player state, track and position (ScriptingBridge first, AppleScript as backups), with short timeouts, and never launches Music. |
| `LyricsController.swift` | Asks Music for its position twice a second on a background queue (never the main thread, so animations can't stall), corrects for the time Music takes to answer, keeps a smooth monotonic clock between polls, and fires a precise timer at the exact moment each line starts. |
| `LyricsProvider.swift` | Local `.lrc` first, then a disk cache, then LRCLIB: exact match, then without the album, then a search with "(feat. …)" and "- Remastered" stripped. |
| `LRCParser.swift` | Parses LRC timestamps, `[offset:]` tags and word-level tags. Plain, unsynced lyrics get spread across the song and labelled "approximate timing". |
| `OverlayPanel.swift` | The borderless, transparent, always-on-top `NSPanel`, pinned top-right on the screen with the menu bar. |
| `OverlayView.swift` | The SwiftUI card. Measures each line with the same system font so the card is exactly as wide as the text, and splits long lines into two even ones. |
| `LyricsOverlayApp.swift` | App entry and the menu bar menu (AppKit `NSMenu`, rebuilt only when it opens). |

The lyrics cache lives in `~/Library/Caches/LyricsOverlay/lyrics`.

Editing in Xcode: `open Package.swift` works for editing, but build with `./build-app.sh`, because running the bare executable from Xcode skips the Info.plist that holds the Music permission text.
