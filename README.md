<img src="docs/icon.png" width="96" align="right" alt="">

# LarpDisc

**Two trackpads. Zero turntables. Full commitment to the bit.**

### Two trackpads

[![Manual for two trackpads: connect the second one, open your music and press Return, tap to play, two fingers to scratch, a hand on each](docs/manual-en.png)](docs/manual-en.pdf)

Print it: [English](docs/manual-en.pdf) · [中文](docs/manual-zh.pdf)

### One trackpad

[![Manual for one trackpad: press L to split it down the middle, open your music and press Return, tap to play, two fingers to scratch, a hand on each half](docs/manual-one-en.png)](docs/manual-one-en.pdf)

Print it: [English](docs/manual-one-en.pdf) · [中文](docs/manual-one-zh.pdf)

## What it does

![Two hands scratching, one on each trackpad](docs/default.png)

The two pads on screen are the two pads on your desk. Touch one and the arm draws what your hand does. The line is thick while the record sounds and thin while you cut it. Scratch with both and the two lines run to the middle.

Plug a Magic Trackpad into your MacBook. Each trackpad is now a record. Put your fingers on it and go *wikki wikki*. Got two external trackpads? LarpDisc uses those and leaves the built-in one alone.

![Two hands scratching on one trackpad, split down the middle](docs/one-pad.png)

Only have one trackpad? The left half is one record and the right half is the other. You are still a DJ. This happens by itself when there's just one, and the switch at the top of the window, or **L**, does it when there are two. A finger keeps its side until you lift it, so a long scratch can cross the line.

## Run it

Needs macOS 14 or later and Xcode's command line tools.

```bash
./build.sh && open "build/LarpDisc.app"
```

Press **Return** to go live. Deck A starts, your cursor disappears and the trackpads become records. The app teaches you the rest in five steps. **Esc** brings you back to your normal life.

## On a trackpad

| Fingers | Does |
|---|---|
| Two, moving | Scratch. Right or away from you is forward. Hold still to stop the record. |
| One, tap | Play or pause |
| One, sliding sideways | Filter. Left keeps the bass, right keeps the highs. Lift to let go. |
| Three, tap | Cue: back to the start point, stopped |
| Four | Nothing. Calm down. |

## If you've never done this

Leave **auto sync** on. Whichever record joins second matches the first one's tempo and beat, and snaps back in time after you scratch. Hit **7 8 9 0** for noises. Press **⌘R** to record; the file lands in Music > LarpDisc.

## If you have

| | Deck A | Deck B |
|---|---|---|
| Play / pause | Q | P |
| Cue (Shift: set it here) | W | O |
| Sync | E | I |
| Tempo up / down | R / F | U / J |
| Pads (empty: set it, Shift: clear) | 1–4 | 7–0 |
| Next record | 5 | 6 |
| Loop (Shift: halve it) | D | K |
| Key lock | G | H |
| Slip | T | Y |
| Cut mode | X | `.` |
| Echo (hold) | C | M |
| Mute (hold) | Z | `/` |

**← →** crossfader, **↓** centre, **V** sharp or smooth curve, **B** auto sync, **S** swap trackpads, **L** one trackpad or two.

- **Key lock** changes tempo without changing pitch. On by default, and it steps aside the moment you touch the record. Turn it off for the real turntable pitch bend.
- **Slip** keeps the track running underneath while you scratch. Let go and it carries on from where it would have been.
- **Cut mode** works the fader while your hand is on the record. STAB mutes the pull back, CHOP gates in sixteenths.
- **Pads** land on the same part of the beat, so jumping around never trips the groove.
- Wrong beat or BPM? Click the record's name in the bottom corner to shift or double it.

## Christmas

![Two hands scratching out strings of Christmas lights](docs/christmas.png)

Here the line is a string of lights. It hangs between the two arms and the song runs along it. Scratch, and each bulb burns as bright as the sound you made.

It's the look you get in December. Press **N** to go back to the plain one.

## Themes

There are two: the default and Christmas. Press **N** to switch, or **⌘E** to make your own: colours, fonts, records, key shapes, where everything goes. A theme is a small `.larpdisc` file you can send to people. Double-click one to put it on. [How to make a theme](THEMES.md).

## Your own music

LarpDisc comes with a few sounds it makes up on the spot and no songs. Bring your own: **Help > Import Your Music…** (**⌘O**) takes FLAC, WAV, MP3, M4A and AIFF, as many files as you like. The first two go on the records, the rest wait in the crate, where **5** and **6** flip through them. You can also drop a file straight onto a record.

Got a whole set? **Help > Import a Folder…** (**⇧⌘O**) brings it in at once, or drop the folder on the window. Put a `manifest.json` next to the sounds and you get the names, pads, tempos and look too:

```json
{
  "name": "My Set",
  "look": "Christmas",
  "records": [
    "song.flac",
    { "name": "Shouts", "pads": [{ "name": "Hey", "file": "sounds/hey.wav" }] }
  ]
}
```

Every sound has to be inside the folder. If one is missing, LarpDisc tells you which and imports nothing. [Everything a manifest can say](THEMES.md#folders-a-set-with-a-manifest).

Only the first 15 minutes of a file load. Copy-protected files, such as Apple Music downloads, won't. Your files stay where they are and nothing is uploaded.

Scratch enough and you rise from *Has a Spotify playlist* to *Headliner (in my head)*.

## Fine print

- Trackpad input uses Apple's private `MultitouchSupport` framework. A macOS update could break it, and it can't go on the App Store.
- While live, LarpDisc asks macOS to turn off Mission Control and app switching. Some system gestures may still get through; turn them off in System Settings > Trackpad if they do.
- Bluetooth headphones add delay. Use speakers or a wire.
- The regular sounds are synthesised on launch, and the Mac does its own talking.

`LarpDisc --selftest` checks the record physics. `LarpDisc --demo` scratches with ghost hands.

## License

[MIT](LICENSE). The name and the icon aren't part of it: if you publish your own version, give it its own.
