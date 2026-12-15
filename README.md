<div align="center">

<img src="assets/demo.gif" alt="boofetch: a dripping BOOFETCH title, a skull weeping blood into a pool, system info decrypting line by line" width="860">

# boofetch

**Your system info, served cursed.**
An animated 80s-horror `fastfetch` that bleeds, drips, pools, glitches and haunts your
terminal. Seven themes, seven monsters, and you can make your own. It runs in about 1.5 MB of RAM.

[![release](https://img.shields.io/github/v/release/Fruffel/boofetch?color=a80e1c&labelColor=1a0004&style=flat-square)](https://github.com/Fruffel/boofetch/releases/latest)
[![license](https://img.shields.io/github/license/Fruffel/boofetch?color=a80e1c&labelColor=1a0004&style=flat-square)](LICENSE)
![platforms](https://img.shields.io/badge/linux%20%C2%B7%20macOS%20%C2%B7%20windows-a80e1c?labelColor=1a0004&style=flat-square)

</div>

---

## Summon it

**Linux & macOS**

```sh
curl -fsSL https://raw.githubusercontent.com/Fruffel/boofetch/main/install.sh | sh
```

**Windows** (PowerShell)

```powershell
irm https://raw.githubusercontent.com/Fruffel/boofetch/main/install.ps1 | iex
```

Both installers pick the right binary for your machine and **verify its SHA-256** against the
release before installing. They add a `boo` shortcut and never ask for admin rights. Feel free
to read them first ([install.sh](install.sh), [install.ps1](install.ps1)), which is a good habit
with any piped installer.

| platform | binary | goes to |
|---|---|---|
| Linux x86_64 · aarch64 | static, no dependencies | `~/.local/bin` |
| macOS Apple silicon | native arm64, system frameworks only | `~/.local/bin` |
| Windows x64 (ARM64 via emulation) | static `.exe` | `%LOCALAPPDATA%\Programs\boofetch`, added to your PATH |

<details>
<summary><b>Other ways in</b> (pin a version, other dir, mise, manual, from source, uninstall)</summary>

```sh
# pick the version, or the directory, or skip the alias
curl -fsSL https://raw.githubusercontent.com/Fruffel/boofetch/main/install.sh | sh -s -- --version v0.5.0
curl -fsSL https://raw.githubusercontent.com/Fruffel/boofetch/main/install.sh | sh -s -- --dir /usr/local/bin
curl -fsSL https://raw.githubusercontent.com/Fruffel/boofetch/main/install.sh | sh -s -- --no-alias

# Windows: pick the version, skip the alias, or uninstall
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/Fruffel/boofetch/main/install.ps1))) -Version v0.5.0
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/Fruffel/boofetch/main/install.ps1))) -NoAlias
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/Fruffel/boofetch/main/install.ps1))) -Uninstall

# with mise (any platform)
mise use -g github:Fruffel/boofetch

# by hand: grab an archive from Releases, check it against SHA256SUMS, drop the binary on your PATH
sha256sum -c SHA256SUMS --ignore-missing      # macOS: shasum -a 256 -c SHA256SUMS
tar xzf boofetch-v*-linux-x86_64.tar.gz
# downloaded the macOS one in a browser? clear the quarantine flag first:
xattr -d com.apple.quarantine boofetch

# uninstall (your config stays in ~/.config/boofetch)
curl -fsSL https://raw.githubusercontent.com/Fruffel/boofetch/main/install.sh | sh -s -- --uninstall
```

#### From source

```sh
git clone https://github.com/Fruffel/boofetch && cd boofetch
mise install        # the pinned Nim compiler, plus zig for cross builds
mise run install    # release build → ~/.local/bin/boofetch + boo
mise run dist       # every release target, cross-compiled from one Linux box
```

Cross builds use Nim's own `--os`/`--cpu` switches with `zig cc` as the C compiler. That gets
you a static Linux arm64 binary, a Windows `.exe` and a macOS arm64 binary without any SDK or
system packages. The macOS binary links nothing but libSystem and loads its frameworks at runtime.

Intel Macs and other platforms without a prebuilt binary can build from source this way.

</details>

## Use

```sh
boo                    # the intro, then a slow idle haunt; any key leaves the last frame behind
boo -1                 # stop after the intro (the one for your .bashrc)
boo -t slime           # pick a theme (or: random)
boo --set-theme corgi  # make it the default
boo --themes           # meet them all, yours included
boo -t ./my.theme      # or any theme file
boo --title "SPOOKY"   # make anything bleed: A-Z, 0-9, !
boo -d 1               # shorter intro; the whole timeline compresses
boo -s                 # just the final frame (automatic when piped)
```

After the intro it doesn't just stop. The monster keeps going: the skull weeps, the drum
bubbles, the ghost drifts, the TV flickers, the eye watches you, the demon smoulders and the corgi foams. The
heart monitor keeps scrolling, lightning cracks every so often, and one letter of your specs
glitches for a single frame. Press any key and it settles, leaving the final frame in your
scrollback with your prompt under it.

## Seven ways to die

<div align="center">
<img src="assets/figures.gif" alt="the seven figures idling: a weeping skull, a rabid corgi, a ghost, a tentacled eye, a demon, a bubbling waste drum and a TV full of static" width="640">
<br><br>
<img src="assets/themes.png" alt="all seven themes side by side, with their system readouts" width="860">
</div>

| theme | what haunts it | vibe | labels you'll meet |
|---|---|---|---|
| `blood` | a skull that weeps under a rain of blood | 80s slasher. The original. | VICTIM · SOULS · DEMON · TERMINAL *(it's terminal)* |
| `slime` | a waste drum that overflows, leaks and bubbles | Toxic waste, zombies, things in drums. | PATIENT 0 · BRAAAINS · ROT *rotting* |
| `ectoplasm` | a ghost that bobs, flickers and drips | Haunted house. Pale things that flow. | MEDIUM · ECTOPLASM · AURA *fading* |
| `vhs` | a CRT full of static, with a face in it | Video nasty. Neon, tape hiss, banned in 14 distros. | STARRING · TAPE · TRACKING |
| `eldritch` | an eye that watches you, on writhing tentacles | Cosmic horror. Purple ichor, too many eyes. | CULTIST · MANY EYES · SANITY *slipping* |
| `inferno` | a demon spilling lava, embers rising | Hellfire. Lava that cools as it pools. | SINNER · MAGMA · HEAT *HELLFIRE* |
| `corgi` | a rabid corgi that pants, foams and draws flies | Killer pet. Short legs, long teeth, foaming. | OWNER · BONES · ZOOMIES *panting* |

Each theme has its own figure and animation, palette, labels, moods for your battery and
CPU temperature, taglines, and fluid viscosity. Slime clings, and ectoplasm runs.

### Make your own

A theme is one small text file, and boofetch will start one for you:

```sh
boofetch -t slime --new-theme toxic-sludge     # a full copy of slime in your theme folder
boofetch --check-theme toxic-sludge            # mistakes, with line numbers
boofetch -t toxic-sludge                       # watch it
```

Or start from any theme and change only what you want:

```ini
# ~/.config/boofetch/themes/candy.theme
extends = vhs
figure = ghost
color.fluid = #ff2f92
tagline = SWEET DREAMS, $USER
```

Pick any figure (`skull`, `drum`, `ghost`, `tv`, `eye`, `demon`, `corgi`) and any colors. To share a
theme, share the file: drop someone else's into your theme folder (`boofetch --themes-dir`),
or run one from anywhere with `boofetch -t ./their.theme`. Every key is in
**[docs/themes.md](docs/themes.md)**.

### Config

`~/.config/boofetch/config` (Windows: `%APPDATA%\boofetch\config`). `boofetch --set-theme NAME`
writes the theme line for you and leaves the rest alone.

```ini
theme = eldritch      # one of yours, a path to a .theme file, or random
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
| binary | ~1.1 MB, static, no deps (macOS: 290 KB) | ~2 MB + libs |
| child processes | **0**, on every platform | |
| idle CPU | under 1% at 15 fps | n/a |

*Measured on one Arch laptop. Your haunting may vary.*

- **Straight from the source.** Every platform gets its own probe that asks the OS directly:
  - **Linux:** `/proc`, `/sys` and `/etc/os-release`. One directory scan of the pacman db counts
    your packages *and* finds your OS, WM and shell versions on the way. One streamed pass over
    `pci.ids` names your GPUs. dpkg, Flatpak and Homebrew are counted too.
  - **macOS:** `sysctl`, mach VM stats, IOKit (model name, GPU cores, battery) and CoreGraphics
    (displays and refresh rates).
  - **Windows:** the registry and Win32 (memory, disk, power, displays), plus one process
    snapshot to find your shell and terminal.
- **No allocations in the frame loop.** Each frame is built in a single reused buffer and goes
  out in one `write()`. Colors are only emitted when they change, and lines that didn't change
  since the last frame are skipped entirely.
- **Real(ish) physics.** The left panel is a falling-sand fluid sim: 30×34 cells, two
  half-block pixels per terminal cell, truecolor. The fluid has viscosity, soaks into what it
  touches, and darkens as it dries. Tears are drips that travel through the figure, staining
  it, and pour out the other side. Title drips grow, accelerate, shed drops and eventually
  evaporate. The heart monitor is a braille ECG whose rate follows your load average.
- **Seven monsters, one engine.** Each figure is pixel art plus its own motion: the ghost, the
  corgi and the tentacles are restamped into the sim as they move, so fluid runs off them.
  Embers, bubbles, wisps and flies are a tiny particle layer on top.
- **Themes are text files**, the built-ins included. They're parsed and checked at compile
  time, so a broken built-in theme fails the build, while yours are loaded and checked at run time.
- **Plays nice.** It adapts to the terminal width (with the figure, title only, then plain text),
  falls back to a static frame when the terminal is too short or output is piped, quits
  cleanly on Ctrl-C or a resize, and always gives you your cursor back.

Needs a truecolor terminal. A font with braille and a few symbols (☣ ✧ ♨ ◉) helps;
any Nerd Font will do. On Windows, use **Windows Terminal**. CPU temperature only shows on
Linux, because macOS and Windows keep it behind admin rights.

## Contribute a nightmare

New themes are the best PRs: one file in [`themes/`](themes), described in
[docs/themes.md](docs/themes.md). New figures are welcome too. See
[CONTRIBUTING.md](CONTRIBUTING.md). Working with an AI agent? Point it at
[AGENTS.md](AGENTS.md), which walks it through making a theme, including rendering one to
check its own work.

Found a real bug that's scarier than the themes? [Report it privately](SECURITY.md).

<sub>Built in [Nim](https://nim-lang.org). It was originally going to be written in
[Blood](https://blood-lang.org), but that compiler hadn't risen from the grave yet. MIT licensed.</sub>
