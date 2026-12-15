<div align="center">

<img src="assets/demo.gif" alt="boofetch: a dripping BOOFETCH title, a skull weeping blood into a pool, system info decrypting line by line" width="860">

# boofetch

**Your system info, served cursed.**
An animated 80s-horror `fastfetch` that bleeds, drips, pools, glitches and haunts your
terminal. It runs in about 1.5 MB of RAM.

[![release](https://img.shields.io/github/v/release/Fruffel/boofetch?color=a80e1c&labelColor=1a0004&style=flat-square)](https://github.com/Fruffel/boofetch/releases/latest)
[![ci](https://img.shields.io/github/actions/workflow/status/Fruffel/boofetch/ci.yml?branch=main&label=ci&color=a80e1c&labelColor=1a0004&style=flat-square)](https://github.com/Fruffel/boofetch/actions/workflows/ci.yml)
[![license](https://img.shields.io/github/license/Fruffel/boofetch?color=a80e1c&labelColor=1a0004&style=flat-square)](LICENSE)
![linux](https://img.shields.io/badge/linux-x86__64%20%C2%B7%20aarch64-a80e1c?labelColor=1a0004&style=flat-square)

</div>

---

## Summon it

```sh
curl -fsSL https://raw.githubusercontent.com/Fruffel/boofetch/main/install.sh | sh
```

The installer picks the right binary for your CPU and **verifies its SHA-256** against the
release before installing. It puts `boofetch` in `~/.local/bin` and adds a `boo` shortcut.
It never asks for sudo. Feel free to [read it first](install.sh), which is a good habit
with any `curl | sh`.

<details>
<summary><b>Other ways in</b> (pin a version, other dir, mise, manual, from source, uninstall)</summary>

```sh
# pick the version, or the directory, or skip the alias
curl -fsSL https://raw.githubusercontent.com/Fruffel/boofetch/main/install.sh | sh -s -- --version v0.2.0
curl -fsSL https://raw.githubusercontent.com/Fruffel/boofetch/main/install.sh | sh -s -- --dir /usr/local/bin
curl -fsSL https://raw.githubusercontent.com/Fruffel/boofetch/main/install.sh | sh -s -- --no-alias

# with mise
mise use -g github:Fruffel/boofetch

# by hand: grab a tarball from Releases, check it against SHA256SUMS, drop the binary on your PATH
sha256sum -c SHA256SUMS --ignore-missing
tar xzf boofetch-v*-linux-x86_64.tar.gz

# uninstall (your config stays in ~/.config/boofetch)
curl -fsSL https://raw.githubusercontent.com/Fruffel/boofetch/main/install.sh | sh -s -- --uninstall
```

#### From source

```sh
git clone https://github.com/Fruffel/boofetch && cd boofetch
mise install        # the pinned Nim compiler
mise run install    # static, stripped build → ~/.local/bin/boofetch + boo
```

</details>

## Use

```sh
boo                    # the intro, then a slow idle haunt; any key leaves the last frame behind
boo -1                 # stop after the intro (the one for your .bashrc)
boo -t slime           # pick a theme (or: random)
boo --themes           # meet them all
boo --title "SPOOKY"   # make anything bleed: A-Z, 0-9, !
boo -d 1               # shorter intro; the whole timeline compresses
boo -s                 # just the final frame (automatic when piped)
```

After the intro it doesn't just stop. A drop falls from the ceiling now and then, the eyes
breathe, the heart monitor keeps scrolling, lightning cracks every so often, and one letter
of your specs glitches for a single frame. Press any key and it settles, leaving the final
frame in your scrollback with your prompt under it.

## Six ways to die

<div align="center">
<img src="assets/themes.png" alt="all six themes side by side" width="860">
</div>

| theme | vibe | labels you'll meet |
|---|---|---|
| `blood` | 80s slasher. The original. | VICTIM · SOULS · DEMON · TERMINAL *(it's terminal)* |
| `slime` | Toxic waste, zombies, things in drums. Sticky. | PATIENT 0 · BRAAAINS · ROT *rotting* |
| `ectoplasm` | Haunted house. Pale things that run. | MEDIUM · ECTOPLASM · AURA *fading* |
| `vhs` | Video nasty. Neon, tape hiss, banned in 14 distros. | STARRING · TAPE · TRACKING |
| `eldritch` | Cosmic horror. Purple ichor, too many eyes. | CULTIST · MANY EYES · SANITY *slipping* |
| `inferno` | Hellfire. Lava cools as it pools. | SINNER · MAGMA · HEAT *HELLFIRE* |

Each theme has its own palette, labels, moods for your battery and CPU temperature,
taglines, and fluid viscosity. Slime clings, and ectoplasm runs.

### Make it yours

`~/.config/boofetch/config`:

```ini
theme = eldritch      # or random, for a new nightmare every shell
title = BOOFETCH      # what bleeds at the top
duration = 2.8        # intro length in seconds
idle = true           # false = stop after the intro
```

Precedence: config file, then `BOOFETCH_THEME`, then flags.

## Under the floorboards

boofetch is small on purpose.

| | boofetch | fastfetch |
|---|---|---|
| peak memory (RSS) | **~1.5 MB** (same as `/usr/bin/true`) | ~16.5 MB |
| binary | ~900 KB, static, no deps | ~2 MB + libs |
| child processes | **0** | |
| idle CPU | under 1% at 15 fps | n/a |

*Measured on one Arch laptop. Your haunting may vary.*

- **Straight from the source.** Everything is read from `/proc`, `/sys` and `/etc/os-release`.
  One directory scan of the pacman db counts your packages *and* finds your OS, WM and shell
  versions on the way. One streamed pass over `pci.ids` names your GPUs. Flatpak and Homebrew
  are counted too.
- **No allocations in the frame loop.** Each frame is built in a single reused buffer and goes
  out in one `write()`. Colors are only emitted when they change, and lines that didn't change
  since the last frame are skipped entirely.
- **Real(ish) physics.** The skull panel is a falling-sand fluid sim: 30×34 cells, two
  half-block pixels per terminal cell, truecolor. The fluid has viscosity, soaks into the bone
  it touches, and darkens as it dries. Tears are drips that stain the cheekbones and then let
  go. Title drips grow, accelerate, shed drops and eventually evaporate. The heart monitor is
  a braille ECG whose rate follows your load average.
- **Plays nice.** It adapts to the terminal width (with skull, title only, then plain text),
  falls back to a static frame when the terminal is too short or output is piped, quits
  cleanly on Ctrl-C or a resize, and always gives you your cursor back.

Needs Linux and a truecolor terminal. A font with braille and a few symbols (☣ ✧ ♨ ◉) helps;
any Nerd Font will do.

## Contribute a nightmare

New themes are the best PRs: one `Theme(...)` entry in [`src/boofetch.nim`](src/boofetch.nim).
See [CONTRIBUTING.md](CONTRIBUTING.md). Found a real bug that's scarier than the themes?
[Report it privately](SECURITY.md).

<sub>Built in [Nim](https://nim-lang.org). It was originally going to be written in
[Blood](https://blood-lang.org), but that compiler hadn't risen from the grave yet. MIT licensed.</sub>
