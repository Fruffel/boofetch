# Changelog

Each `## vX.Y.Z` section below is published as that release's notes; `scripts/release.sh`
refuses to publish a tag that has no section here.

## v0.3.0

### It got out. boofetch now haunts macOS and Windows.

Same dripping title, same weeping skull, same 1.5 MB footprint, now on three operating
systems. Each platform gets its own probe that asks the OS directly. None of them start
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

#### Also new
- **Themes live in their own file**, [`src/themes.nim`](src/themes.nim). Adding one is a
  single entry there, and theme PRs are very welcome.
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
