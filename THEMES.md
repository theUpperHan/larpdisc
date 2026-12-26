# Making a LarpDisc theme or pack

A theme is one text file ending in `.larpdisc`. It can change every colour, font, key, record and position on the screen. It's JSON, with comments and trailing commas allowed. Themes hold settings only: nothing in one can run, and opening a stranger's theme can't do anything but look ugly.

The themes that ship with the app are made with this same format. Open [`themes/`](themes) and copy one.

## Start here

Save this as `Pink.larpdisc` and double-click it, or drop it on the window:

```json
{
  "larpdisc": 1,
  "name": "Pink",
  "base": "Blast",
  "colors": { "a": "#ff00aa", "b": "#00d0ff" }
}
```

Anything you leave out comes from `base`. That can be `Takeover` (the default) or any other theme you have, by name.

**The app updates as you save.** Installed themes live in `~/Library/Application Support/LarpDisc/Themes`. Open yours in any editor, save, and the screen changes within a second. Get something wrong and LarpDisc says what, suggests a fix and carries on.

**Don't want to write files?** Press ⌘E. Every setting has a control, and you can drag things around the stage. Save makes the file for you, ready to send to someone.

**N** steps through the two built-in looks and whatever you've added, even while live.

## Colours

`#rgb`, `#rrggbb` or `#rrggbbaa`. A colour can also be the name of another one: `"accent": "a"`.

| Name | Used for |
|---|---|
| `background`, `text`, `line` | The window |
| `a`, `b` | Each deck, and its waveform and keys when lit |
| `litA`, `litB` | Optional. A brighter version for waveforms and lit keys, when the deck colour is too dark to show on the background |
| `onA`, `onB` | Whatever sits on those colours |
| `record`, `needle` | The record |
| `key`, `keyText` | Keys that aren't lit |
| `accent` | Everything shared: auto sync, fader, misprint |

## Fonts

`fonts.display` is for the title, the BPM and the name in the corner. Go wild. `fonts.body` is for keys and controls. The themes that come with the app all leave it plain, because you have to read it in the dark. Yours don't have to. `fonts.wordmark` is optional, for when the name in the corner shouldn't look like the titles.

| Setting | Values |
|---|---|
| `family` | `"system"` or the name of an installed font. Missing fonts fall back. |
| `weight` | `light` `regular` `medium` `semibold` `bold` `heavy` `black` |
| `width` | `compressed` `condensed` `standard` `expanded` |
| `chinese` | Font for Chinese characters. A list works: `"Xingkai SC, Kaiti SC"` uses the first one installed. |
| `letters` | `asis` `upper` `lower` `title` |
| `spacing` | -0.12 to 0.3, as a share of the size |

## The stage

| Setting | Values |
|---|---|
| `stage.scene` | `records`: colour fields and big titles, everything below. `hands`: two trackpads, and the arm draws your scratches. It uses `record` for the pads, `needle` for the arm and the line, and ignores the split, record and title position settings. |
| `stage.line` | What a scratch leaves behind when the scene is `hands`: `ink`, or `lights` on a wire that burn as bright as the sound |
| `stage.bulbs` | Colours for the lights, in order: `"#ff4a3d #ffc83d"` |
| `stage.split` | `fader`: the louder deck takes over the screen. `fixed`: half each. `none` |
| `stage.angle` | 0 to 60 degrees |
| `stage.beats` | Four columns that count the beat |
| `stage.grain`, `stage.halftone`, `stage.snow` | 0 to 1. Snow rides on the records, so scratching stirs it. |
| `record.style` | `disc`, `burst` (drawn from the sound), `cut` (sliced along the angle), `vinyl` |
| `record.ink` | `record` uses that colour. `on` prints the record in the title's colour, so each deck is just two inks. |
| `record.size` | 0.2 to 2.5 times the stage height |
| `record.x`, `record.y` | Centre, as a share of the deck's half. `xB` and `yB` move deck B on its own. |
| `title.size`, `title.lines` | Long names shrink to fit |
| `title.angle`, `title.align` | -90 to 90, `left` or `center` |
| `title.x`, `title.y`, `title.xB`, `title.yB` | As for the record |
| `title.color` | `on`, `deck` or any colour name |
| `title.knockout` | Flips the colour where the title crosses the record |
| `title.misprint` | 0 to 20: a second ink, badly lined up |
| `title.snow` | 0 to 30: snow lying on the letters |
| `title.flourish` | A ribbon under the name |
| `wordmark.text` | What it says in the top left |
| `bpm.size`, `bpm.corner` | `topLeft` `topRight` `bottomLeft` `bottomRight` `outside` `inside` `none` |
| `closeup.bar`, `closeup.space` | Waveform bars |

## Keys

| Setting | Values |
|---|---|
| `keys.style` | `cell`, `block`, `outline`, `text` |
| `keys.flow` | `rows` or `columns` |
| `keys.align` | `left` or `center` |
| `keys.slant` | 0 to 45 degrees |
| `keys.radius`, `keys.gap`, `keys.scale` | Corners, space, text size |
| `keys.icons` | Play and pause as symbols instead of words |
| `keys.quiet` | No boxes on the last row until a key is lit |
| `keys.hints` | Show the keyboard shortcuts |
| `keys.labels` | Rename keys: `{ "echo": "WOOO" }` |
| `keys.colors` | Colour one key: `{ "echo": "#ff8800" }` |
| `meters.style` | `bars`, `knobs`, `text` |
| `fader.style` | `split`, `line`, `handle` |

`rows` decides which keys go where. There are three groups, `keysA`, `keysB` and `keysMix`. Leave keys out, repeat them, reorder them. `"play:2"` is twice as wide. `"play:2:1.5"` also makes its row half as tall again.

```json
"rows": {
  "keysA": [["play:2", "cue"], ["pad1", "pad2", "pad3", "pad4"], ["echo"]]
}
```

Keys: `play` `cue` `sync` `pad1` `pad2` `pad3` `pad4` `loop` `half` `double` `key` `slip` `cut` `echo` `mute` `faster` `slower` `next` `autosync` `curve` `record` `live` `pads` `swap` `theme`

Keyboard shortcuts stay the same in every theme, so your hands never have to relearn them.

## Layout

Every part has a frame, `[x, y, width, height]`, on a sheet 1280 wide and 860 tall that stretches with the window. Set a part to `null` to hide it.

```json
"layout": {
  "fader": [24, 618, 1232, 32],
  "wordmark": { "frame": [84, 10, 150, 30], "size": 18, "color": "accent", "align": "right" },
  "rank": null
}
```

Parts: `stage` `wordmark` `hint` `rank` `live` `closeupA` `closeupB` `overviewA` `overviewB` `crateA` `crateB` `tempoA` `tempoB` `keysA` `keysB` `keysMix` `eqA` `eqB` `fader`

`size`, `color` and `align` work on the text parts. Keep the top left 80 by 30 clear for the window buttons.

## Packs: a look that brings its own sounds

A pack is a folder ending in `.larpdiscpack`. Finder shows it as one file. Inside is a theme called `theme.larpdisc` and whatever sound files it uses:

```
Mine.larpdiscpack
  theme.larpdisc
  sounds/song.flac
  sounds/hey.wav
```

The theme gets two more entries. `records` is what goes in the crate. `start` is what's on deck A and B when the pack goes on.

```json
"records": [
  {
    "name": "My Song", "file": "sounds/song.flac", "bpm": 80, "first": 0,
    "pads": [{ "name": "Intro", "at": 0 }, { "name": "Drop", "at": 12 }]
  },
  {
    "name": "My Kit",
    "pads": [{ "name": "Hey", "file": "sounds/hey.wav" }, { "name": "Ho", "file": "sounds/ho.wav", "level": 0.6 }]
  }
],
"start": ["My Song", "My Kit"]
```

- **A song** has one file. Its pads are places in it, in seconds. Leave out `bpm` and LarpDisc works it out. `first` is the first beat, in seconds.
- **A kit** has one file per pad, up to four. `level` is 0.05 to 1.
- `"loud": true` lets a record ignore the automatic levelling.
- FLAC, WAV, MP3, M4A and AIFF all work. Files must be inside the folder.

Take the pack off and its sounds go with it. Double-click a pack to install it, like a theme. To send one to somebody, zip it.

You can also swap one pad without making a pack: right-click a pad on a kit and choose **Put another sound here…**

## Folders: a set with a manifest

The quick way to hand somebody a set. Use an ordinary folder with any name, and put a `manifest.json` in it (`metadata.json` works too):

```
My Set
  manifest.json
  song.flac
  sounds/hey.wav
```

```json
{
  "name": "My Set",
  "look": "Christmas",
  "records": [
    "song.flac",
    { "name": "My Kit", "pads": [{ "name": "Hey", "file": "sounds/hey.wav" }] }
  ],
  "start": ["song", "My Kit"]
}
```

- **`records`** is the only entry you need. It works as it does in a pack, and a plain file name is enough for a song.
- **`name`** is the folder's name if you leave it out.
- **`look`** is `hands` or `Christmas`. Leave it out for `hands`. Colours, fonts and the rest of a theme can go in here too.
- **`start`** is the first two records if you leave it out.

Bring it in with **Help > Import a Folder…** (**⇧⌘O**) or drop it on the window. LarpDisc copies the set, so you can delete the folder afterwards. If a file is missing it says which and imports nothing. Import a set with the same name again and it replaces the old one, which goes to the Trash.

A folder without a manifest works too: its songs just go on the records and in the crate.

## Have an AI make one

Paste this page into a chat, describe the look you want and ask for a `.larpdisc` file.
