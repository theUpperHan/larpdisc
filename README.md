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

Press **Return** to go live. Your cursor disappears and the trackpads become records. **Esc** brings you back to your normal life.

| Key | Does |
|---|---|
| Fingers | Right or away from you is forward. Left or toward you is backward. Hold still to stop the record. |
| Q / P | Motor on deck A / B |
| Z / `/` (hold) | Cut deck A / B |
| ← → | Crossfader |
| 1–5 / 6–0 | Change the record on deck A / B |
| S | Swap which trackpad is which deck |

Drop a FLAC, WAV, MP3, M4A or AIFF onto a record to scratch it, or click the record's name to choose a file. Only the first 15 minutes load. Copy-protected files, such as Apple Music downloads, won't load.

Scratch enough and you rise from *HAS A SPOTIFY PLAYLIST* to *HEADLINER (IN MY HEAD)*.

## Fine print

- Trackpad input uses Apple's private `MultitouchSupport` framework. A macOS update could break it, and it can't go on the App Store.
- Three- and four-finger system gestures still work while you are live. Scratch with one or two fingers.
- Bluetooth headphones add delay. Use speakers or a wire.
- All built-in sounds are synthesised on launch. The Mac says "I am a real DJ" itself.

`DJLarp --selftest` checks the record physics. `DJLarp --demo` scratches with ghost hands.
