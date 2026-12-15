# Changelog

Each `## vX.Y.Z` section below is published as that release's notes; `scripts/release.sh`
refuses to publish a tag that has no section here.

## v0.5.0

- **`--set-theme NAME`** makes a theme the default. It writes `theme = NAME` into your
  config and leaves every other line alone, and it checks the theme first. Takes a
  built-in, one of yours, a path to a `.theme` file, or `random`.
- **Truly zero allocations in the frame loop.** Removed a hidden per-frame `Theme` copy in
  figure updates and a closure environment allocation in the readout renderer.
- **Narrow-terminal & animation fixes.** Taglines, flash jolts and fallback titles now
  stay within the terminal width instead of wrapping and breaking cursor-up redraws.
- **Signal safety & cleanup.** `SIGINT` exits via async-signal-safe `_exit` on POSIX,
  `SIGWINCH` uses volatile reads/writes, and Windows console state is restored on all
  early-exit CLI flags (`--help`, `--version`, `--check-theme`, etc.).
- **Platform probe & CLI fixes.** Linux terminal detection no longer skips the immediate
  parent process (e.g. `ghostty -e boofetch`); fixed macOS plist/sysctl edge cases and
  Windows UTF-16 surrogate decoding; `--check-theme` now catches empty or duplicate
  `extends` lines; config parsing preserves `#` inside quotes; `-t random` no longer
  double-weights shadowed themes; `-d` is clamped to 0.3–30s.

## v0.4.0

### Who's a good boy? Not this one. A rabid corgi joins the pack.

#### 🐕 `corgi`, a new theme and a new figure
- A rabid corgi, side on and snarling, with one glowing eye. It pants (faster while the
  intro runs), flicks an ear and wiggles its stump now and then.
- It foams at the mouth. The foam pools pale on the floor and dries to a crust, and flies
  buzz around its head.
- The theme speaks dog: OWNER, KENNEL, BONES, LEASH *(it bites)*, ZOOMIES *panting*,
  RABIES *FERAL*, GROWL. Taglines like `SIT. STAY. SEGFAULT.`
- The figure works in any theme: `figure = corgi`.

`boofetch -t corgi`, or `theme = corgi` in your config.

## v0.3.0

### It got out. boofetch now haunts macOS and Windows, every theme has its own monster, and you can make your own.

Same dripping title, same 1.5 MB footprint, now on three operating systems. Each platform gets its own probe that asks the OS directly. None of them start
a single process.

| | how to summon it |
|---|---|
| **Linux** x86_64 · aarch64 | `curl -fsSL https://raw.githubusercontent.com/Fruffel/boofetch/main/install.sh \| sh` |
| **macOS** Apple silicon | `curl -fsSL https://raw.githubusercontent.com/Fruffel/boofetch/main/install.sh \| sh` |
| **Windows** x64 | `irm https://raw.githubusercontent.com/Fruffel/boofetch/main/install.ps1 \| iex` |

All three installers verify the download against `SHA256SUMS` before installing anything,
and none of them need admin rights.

#### 🍎 macOS (Apple silicon)
- Reads everything natively: `sysctl` for the chip and core layout (`Apple M3 Pro (6P+6E)`),
  mach VM stats for memory (counted the way Activity Monitor does), IOKit for the Mac's model
  name, GPU core count and battery, and CoreGraphics for every display with its refresh rate.
- The OS shows with its codename (`macOS 15.1 Sequoia`). Souls are counted across Homebrew
  formulae, casks and `/Applications`.
- The terminal comes from `TERM_PROGRAM`, so Terminal, iTerm2, Ghostty, WezTerm, kitty and
  Alacritty are all recognised.
- Key handling uses `select()`, because macOS's `poll()` can't wait on a tty.

#### 🪟 Windows (x64)
- Registry and Win32 only: the real product name (yes, it says Windows 11 even though the
  registry still says 10), feature update and build, CPU, GPUs, and every monitor with its
  refresh rate. Memory, disk, uptime and battery come from Win32 calls.
- Shell and terminal are found by walking the process tree: PowerShell 7, Windows PowerShell,
  cmd, nushell, Windows Terminal, WezTerm, Alacritty, VS Code and more.
- Souls are installed programs plus Scoop and Chocolatey packages.
- Turns on UTF-8 and ANSI processing in the console at start, and puts your console back
  exactly as it was on exit, including after Ctrl-C.
- Config lives in `%APPDATA%\boofetch\config`. The installer adds a `boo` alias and puts
  boofetch on your user PATH.
- Looks best in **Windows Terminal**. The classic console works too, if your font has braille.

#### 💀 Every theme has its own monster now
The skull was lonely. Each theme now has its own figure, and each figure moves its own way:

| theme | figure |
|---|---|
| `blood` | the skull, weeping under a rain of blood, as before |
| `slime` | a waste drum with a glowing ☢. It overflows from the lid, gushes from two punctures, and the pool **bubbles** |
| `ectoplasm` | a sheet ghost that **bobs**, ripples its hem, flickers, sometimes nearly fades out, and trails rising wisps |
| `vhs` | a CRT that **powers on** as a line, then shows static and a rolling tracking band, with a face showing through now and then. Neon seeps from under the screen, and the picture tears sideways |
| `eldritch` | a giant eye that **opens, looks around and blinks**, dripping ichor from writhing tentacles |
| `inferno` | a horned demon with flickering fire eyes. Lava spills over its teeth, and **embers** rise from its horns and the pool |

Still about 1.5 MB of memory, and still under 1% CPU while idling, whichever one is on screen.

#### 🎨 Make your own themes
- **A theme is a small text file now.** Put it in `~/.config/boofetch/themes/` (Windows:
  `%APPDATA%\boofetch\themes\`) and use it like any built-in: `-t NAME`, the config file, or
  `random`. Or point `-t` at a `.theme` file anywhere.
- **`--new-theme NAME`** writes a complete, commented copy of the current theme for you to
  edit. **`extends = blood`** lets a theme change just a few things.
- **`--check-theme`** finds mistakes and reports them with line numbers. It catches typos,
  labels that won't fit, bad colors, figures that don't exist and `extends` loops, and
  warns about unreadable text.
- Any theme can use any figure.
- The built-in themes are plain files in [`themes/`](themes), checked when boofetch is built,
  so a new built-in theme is a one-file PR. The whole format is in
  [docs/themes.md](docs/themes.md).
- `scripts/preview.py` renders any theme to a PNG or GIF, including for AI agents
  that can read images. [AGENTS.md](AGENTS.md) walks agents through making a theme.

#### Also new
- Linux now counts **dpkg** packages on Debian, Ubuntu and friends, and finds `pci.ids` in
  either common location.
- `install.sh` recognises Macs and points Windows shells at the PowerShell installer.
- When the `boo` alias couldn't be created, the installer now tells you to run `boofetch` instead.
- The README GIF no longer ends with a stray line from the screen recorder.

#### Not (yet) on every platform
- **FEVER** (CPU temperature) only shows on Linux. macOS and Windows don't expose it without
  admin rights or private APIs, so the line is skipped there.
- **PULSE** follows the load average on Linux and macOS. Windows has no load average, so it
  rests at a calm 66 BPM.
- Intel Macs and 32-bit or ARM Windows don't have prebuilt binaries. They can build from source.

## v0.2.0

### First blood.

The first public release of **boofetch**, an animated 80s-horror system fetch for Linux.

- **A dripping pixel-font title** that bleeds in from the top. Drips grow, accelerate, shed
  drops and eventually dry up so new ones can form. Use `--title` to make anything bleed.
- **A falling-sand fluid sim** in which blood pours over a skull, soaks into the bone, weeps
  from the eye sockets and pools at the bottom, darkening as it dries.
- **System info that decrypts itself** line by line out of glitch static, with labels like
  VICTIM, SOULS, DEMON and TERMINAL *(it's terminal)*.
- **A braille ECG** whose heart rate follows your load average.
- **Six themes:** `blood`, `slime`, `ectoplasm`, `vhs`, `eldritch` and `inferno`. Each has its
  own palette, labels, moods, taglines and fluid viscosity.
- **An idle haunt** after the intro: drops from the ceiling, breathing eyes, lightning and the
  odd glitch, until you press a key. Use `-1` to stop after the intro.
- **Small on purpose:** about 1.5 MB peak RSS, a static binary of about 900 KB, zero child
  processes, and under 1% CPU while idling.
- A checksum-verifying `install.sh`, with a `boo` alias.
