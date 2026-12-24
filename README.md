# DJ LARP

**Two trackpads. Zero turntables. Full commitment to the bit.**

![DJ LARP](docs/screenshot.png)

Plug a Magic Trackpad into your MacBook. Each trackpad is now a record. Put your fingers on it and go *wikki wikki*.

Got two external trackpads? DJ LARP uses those and leaves the built-in one alone.

Only have one trackpad? The left half is deck A and the right half is deck B. You are still a DJ.

## Run it

Needs macOS 14 or later and Xcode's command line tools.

```bash
./build.sh && open "build/DJ LARP.app"
```

Press **Return** to go live. Deck A starts playing, your cursor disappears and the trackpads become records. **Esc** brings you back to your normal life.

| On a trackpad | Does |
|---|---|
| Tap with one finger | Play or pause that deck |
| Two fingers | Scratch. Right or away from you is forward. Hold still to stop the record. |
| Tap with three fingers | Cue: back to the start point, stopped |
| Four fingers | Nothing. Calm down. |

| Key | Deck A | Deck B |
|---|---|---|
| Play / pause | Q | P |
| Cue (with Shift: set the cue point here) | W | O |
| Sync | E | I |
| Tempo up / down | R / F | U / J |
| Cut the sound (hold) | Z | `/` |
| Pick a record | 1–5 | 6–0 |

**← →** move the crossfader, **↓** centres it. **S** swaps which trackpad is which deck.

**Sync** finds each track's BPM and locks the beats together, and pulls them back after you scratch. Deck B follows deck A by default. Short sounds and tracks without a steady beat show NO BEAT and can't sync.

Drop a FLAC, WAV, MP3, M4A or AIFF onto a record to scratch it, or click the record's name to choose a file. Only the first 15 minutes load. Copy-protected files, such as Apple Music downloads, won't load.

Scratch enough and you rise from *HAS A SPOTIFY PLAYLIST* to *HEADLINER (IN MY HEAD)*.

## Fine print

- Trackpad input uses Apple's private `MultitouchSupport` framework. A macOS update could break it, and it can't go on the App Store.
- While live, DJ LARP asks macOS to turn off Mission Control and app switching. Some system gestures may still get through; turn them off in System Settings > Trackpad if they do.
- Bluetooth headphones add delay. Use speakers or a wire.
- All built-in sounds are synthesised on launch. The Mac says "I am a real DJ" itself.

`DJLarp --selftest` checks the record physics. `DJLarp --demo` scratches with ghost hands.
