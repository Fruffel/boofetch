# Making a theme

A theme is one small text file. It sets what haunts the left side, the palette, the words
for every label, the moods, and the taglines. boofetch checks it for you and tells you the
line of any mistake.

```sh
boofetch -t slime --new-theme toxic-sludge   # a full copy of slime, ready to edit
$EDITOR "$(boofetch --themes-dir)/toxic-sludge.theme"
boofetch --check-theme toxic-sludge          # any mistakes, with line numbers
boofetch -t toxic-sludge                     # watch it
```

## Where themes live

| where | how you use it |
|---|---|
| `~/.config/boofetch/themes/NAME.theme` (Windows: `%APPDATA%\boofetch\themes\NAME.theme`) | `boofetch -t NAME`, `boofetch --set-theme NAME` to make it the default, or `random` |
| any path | `boofetch -t ./NAME.theme` or `boofetch -t /path/to/NAME.theme` |
| [`themes/`](../themes) in this repo | built in: compiled into the binary |

The file name is the theme's name: lowercase `a-z`, `0-9`, `-` and `_`. If you name one of
yours after a built-in, such as `blood.theme`, yours replaces the built-in. Inside it,
`extends = blood` still means the original.

To share a theme, share the file. Someone else installs it by dropping it in their theme
folder:

```sh
curl -fsSL -o "$(boofetch --themes-dir)/toxic-sludge.theme" https://example.com/toxic-sludge.theme
```

## The format

One `key = value` per line. A line that starts with `#` is a comment. A `#` after the `=` is
part of the value, because colors look like `#a80e1c`. Quotes around a value are optional.
Use them to keep leading or trailing spaces. The file has to be UTF-8.

### Start from another theme: `extends`

```ini
extends = vhs
description = Pastel nightmare.
color.fluid = #ff99cc
tagline = HELLO $USER
```

With `extends`, you only write what you change, and everything else comes from the theme
you name, which can be a built-in or one of yours. Taglines are the exception: if you write
any, they replace the parent's list instead of adding to it. Without `extends`, every key
below is required, and `--check-theme` lists the missing ones.

### Every key

| key | what it is | rules |
|---|---|---|
| `description` | one line in `--themes` | |
| `figure` | what haunts the left side (see [Figures](#figures)) | `skull` `drum` `ghost` `tv` `eye` `demon` `corgi` |
| `separator` | between each label and its value | one character |
| `heart` | next to the heartbeat | one character |
| `awake` | after the uptime: "4h 12m *without sleep*" | |
| `terminal-note` | after the terminal: "ghostty *(it's terminal)*" | |
| `label.user` … `label.pulse` | the 19 labels, listed below | 9 characters at most |
| `battery.charging` `battery.discharging` `battery.full` `battery.idle` | after the battery percentage | |
| `fever.cold` `fever.warm` `fever.hot` | after the CPU temperature: under 50°C, under 75°C, hotter (Linux only) | |
| `tagline` | the line at the bottom; repeat the key for more, and one is picked at random | `$SOULS` = package count, `$USER` = user name (upper case) |
| `color.*` | the palette, listed below | `#rrggbb` |
| `viscosity` | how runny the fluid is | `0` (tar) to `1` (water) |

**Labels:** `label.user`, `label.host` (the machine model), `label.os`, `label.kernel`,
`label.uptime`, `label.packages`, `label.wm`, `label.shell`, `label.terminal`, `label.cpu`,
`label.gpu`, `label.gpu2`, `label.gpu3` (only on machines with that many GPUs),
`label.display`, `label.memory`, `label.disk`, `label.battery`, `label.temperature`,
`label.pulse` (the heartbeat line).

**Colors**, by where they show up:

| key | where |
|---|---|
| `color.title-top`, `color.title-bottom` | the dripping title fades from one to the other |
| `color.wet` | the shine on fresh fluid, drip tips, bubbles, and the brightest part of embers and wisps |
| `color.fluid` | fresh fluid; also the theme's swatch in `--themes` |
| `color.fluid-dry` | fluid once it has fully dried; it darkens toward this over time |
| `color.bone-top`, `color.bone-bottom` | the figure's body fades from one to the other, top to bottom |
| `color.bone-rim` | the figure's lit left edge (and the drum's highlight) |
| `color.eye-dim`, `color.eye-bright` | everything that glows: eyes, the drum's trefoil, the iris, the TV's lights. It pulses or flickers between these |
| `color.label` | the labels |
| `color.separator` | the separator glyph and empty bar segments |
| `color.value` | the values; also the TV's static |
| `color.hot` | `user@host`, the heartbeat, the face on the TV |
| `color.flash` | what lightning tints everything toward |

## Figures

Each figure has its own art and its own motion. Any theme can use any figure.

| figure | what it does |
|---|---|
| `skull` | Fluid rains on it from three streams. It soaks into the bone, the skull weeps from both sockets, and a pool forms below. |
| `drum` | A waste drum with a glowing trefoil. It overflows from the lid and gushes from two punctures, and the pool bubbles. |
| `ghost` | A sheet ghost. It bobs, its hem ripples, it flickers and sometimes nearly fades out. It drips from the hem, and wisps rise off it. |
| `tv` | A CRT on legs. It powers on as a line, then shows static with a rolling tracking band, and a face shows through now and then. Fluid seeps out from under the screen, and the picture tears sideways. |
| `eye` | A huge eye with a slit pupil. It opens, looks around, blinks, and drips from writhing tentacles. |
| `demon` | A horned skull with burning eyes. Lava spills over its teeth, and embers rise from its horns and from the pool. |
| `corgi` | A rabid corgi, side on, snarling. It pants, flicks an ear and wiggles its stump. It foams at the mouth, and flies buzz around its head. |

The figure's colors all come from the palette, so the same figure looks completely
different in another theme. The drum in `slime` is olive with a green trefoil; give it
`color.eye-bright = #ffcc00` and it glows yellow.

## Making it look good

- **Keep the body dark** (`color.bone-*`) and the fluid bright. The fluid is the star.
  The ghost is the exception: a pale sheet reads best.
- **`color.value` needs contrast** on a black terminal. `--check-theme` warns when it's too
  dark.
- **Dried fluid should be darker** than fresh fluid (`color.fluid-dry`). It reads as aging.
- **Labels are 9 characters at most.** Puns welcome.
- **Taglines** under ~60 characters fit everywhere. Make them about computers, in the
  voice of the genre. Keep it original: no lines lifted from real films.
- Check it on a real terminal with `boofetch -t NAME`, and statically with `-s`.

To get a picture of it (for a PR, or for an agent that can read images):

```sh
mise run build
uv run --with pillow scripts/preview.py -t ./toxic-sludge.theme              # the final frame
uv run --with pillow scripts/preview.py -t ./toxic-sludge.theme --sheet 8    # 8 frames, intro to idle
uv run --with pillow scripts/preview.py -t ./toxic-sludge.theme --gif 6      # 6 seconds, animated
```

## Adding a built-in theme

Put the file in [`themes/`](../themes) and rebuild. That's the whole change. Every file in
there is compiled in and checked at build time, and a theme with an error or a warning stops
the build with the line that caused it. Add a row to the theme table in the README too.

## Adding a new figure

Figures live in [`src/figures.nim`](../src/figures.nim). Each one is pixel art (one
character per pixel; the legend is at the top of that file) plus three hooks:

- `setupFigure` places the art and its fluid sources. Spouts pour from a point; tears are
  drips that travel through the body and start pouring once they're out.
- `updateFigure` moves it. Figures that move restamp their art with `unstamp`/`stamp`, and
  can spawn sparks: embers, bubbles and wisps.
- `bodyCol`, `eyeCol` and `screenCol` color it.

Add the figure's name to the `Figure` enum in [`src/themes.nim`](../src/themes.nim) and
to the [Figures](#figures) table above. The canvas is 30 × 34 pixels, and the bottom few
rows are where the pool collects. Keep the frame loop free of allocations: reuse
`stamped`, `sparks` and `glow`.
