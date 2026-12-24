# Making a DJ LARP theme

A theme is one text file ending in `.djlarp`. It can change every colour, font, key, record and position on the screen. It's JSON, with comments and trailing commas allowed. Themes hold settings only: nothing in one can run, and opening a stranger's theme can't do anything but look ugly.

The themes that ship with the app are made with this same format. Open [`themes/`](themes) and copy one.

## Start here

Save this as `Pink.djlarp` and double-click it, or drop it on the window:

```json
{
  "djlarp": 1,
  "name": "Pink",
  "base": "Blast",
  "colors": { "a": "#ff00aa", "b": "#00d0ff" }
}
```

Anything you leave out comes from `base`. That can be `Takeover` (the default) or any other theme you have, by name.

**The app updates as you save.** Installed themes live in `~/Library/Application Support/DJ LARP/Themes`. Open yours in any editor, save, and the screen changes within a second. Get something wrong and DJ LARP says what, suggests a fix and carries on.

**Don't want to write files?** Press ⌘E. Every setting has a control, and you can drag things around the stage. Save makes the file for you, ready to send to someone.

**N** steps through your themes, even while live.

## Colours

`#rgb`, `#rrggbb` or `#rrggbbaa`. A colour can also be the name of another one: `"accent": "a"`.

| Name | Used for |
|---|---|
| `background`, `text`, `line` | The window |
| `a`, `b` | Each deck, and its keys when lit |
| `onA`, `onB` | Whatever sits on those colours |
| `record`, `needle` | The record |
| `key`, `keyText` | Keys that aren't lit |
| `accent` | Everything shared: auto sync, fader, misprint |

## Fonts

`fonts.display` is the big one, `fonts.body` the small one.

| Setting | Values |
|---|---|
| `family` | `"system"` or the name of an installed font. Missing fonts fall back. |
| `weight` | `light` `regular` `medium` `semibold` `bold` `heavy` `black` |
| `width` | `compressed` `condensed` `standard` `expanded` |
| `letters` | `asis` `upper` `lower` `title` |
| `spacing` | -0.12 to 0.3, as a share of the size |

## The stage

| Setting | Values |
|---|---|
| `stage.split` | `fader`: the louder deck takes over the screen. `fixed`: half each. `none` |
| `stage.angle` | 0 to 60 degrees |
| `stage.beats` | Four columns that count the beat |
| `stage.grain`, `stage.halftone`, `stage.snow` | 0 to 1. Snow rides on the records, so scratching stirs it. |
| `record.style` | `disc`, `burst` (drawn from the sound), `cut` (sliced along the angle), `vinyl` |
| `record.size` | 0.2 to 2.5 times the stage height |
| `record.x`, `record.y` | Centre, as a share of the deck's half. `xB` and `yB` move deck B on its own. |
| `title.size`, `title.lines` | Long names shrink to fit |
| `title.angle`, `title.align` | -90 to 90, `left` or `center` |
| `title.x`, `title.y`, `title.xB`, `title.yB` | As for the record |
| `title.color` | `on`, `deck` or any colour name |
| `title.knockout` | Flips the colour where the title crosses the record |
| `title.misprint` | 0 to 20: a second ink, badly lined up |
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
| `keys.hints` | Show the keyboard shortcuts |
| `keys.labels` | Rename keys: `{ "echo": "WOOO" }` |
| `keys.colors` | Colour one key: `{ "echo": "#ff8800" }` |
| `meters.style` | `bars`, `knobs`, `text` |
| `fader.style` | `split`, `line`, `handle` |

`rows` decides which keys go where. There are three groups, `keysA`, `keysB` and `keysMix`. Leave keys out, repeat them, reorder them. `"play:2"` is twice as wide.

```json
"rows": {
  "keysA": [["play:2", "cue"], ["pad1", "pad2", "pad3", "pad4"], ["echo"]]
}
```

Keys: `play` `cue` `sync` `pad1` `pad2` `pad3` `pad4` `loop` `half` `double` `key` `slip` `cut` `echo` `mute` `faster` `slower` `next` `autosync` `curve` `record` `live` `swap` `theme`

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

## Have an AI make one

Paste this page into a chat, describe the look you want and ask for a `.djlarp` file.
