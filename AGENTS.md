# boofetch: notes for agents

An animated 80s-horror system fetch in Nim. One static binary of about 1 MB that runs in
about 1.5 MB of RAM and starts no processes. Linux, macOS (Apple silicon) and Windows.

## Build and run

```sh
mise install                 # pinned Nim, plus zig for cross builds
mise run build               # → bin/boofetch for this machine
./bin/boofetch -t slime      # animated; any key exits
./bin/boofetch -s -t slime   # one static frame (also what you get when stdout is piped)
mise run dist                # all four release targets into dist/, cross-compiled with zig
```

There's no CI and no test suite. Before you call something done, build it, run every
built-in theme with `-s`, and run `--check-theme` on any theme you touched. For changes to
the platform code, `mise run dist` has to build all four targets.

## Where things are

| path | what |
|---|---|
| `src/boofetch.nim` | CLI, the readout, the fluid sim, rendering, the main loop |
| `src/figures.nim` | the figures (skull, drum, ghost, tv, eye, demon, corgi): art, motion, coloring. Included by boofetch.nim |
| `src/themes.nim` | the `.theme` format: parser, validator, writer, built-in loading |
| `themes/*.theme` | the built-in themes, compiled in and validated at build time |
| `src/sysinfo*.nim` | one system probe per OS, all filling one `SysInfo` |
| `src/term.nim` | raw keys, console modes, resize, writes (POSIX and Windows) |
| `docs/themes.md` | **the theme format, every key, every figure.** Read this before touching a theme |
| `scripts/preview.py` | renders boofetch to PNG/GIF without a terminal |
| `scripts/dist.sh`, `scripts/release.sh` | local cross builds and releases |

## Making a theme

When someone asks for a new theme, this is the whole job:

1. Read [`docs/themes.md`](docs/themes.md).
2. Pick a figure that fits the idea: `skull`, `drum`, `ghost`, `tv`, `eye`, `demon` or `corgi`.
3. Write the file. A built-in goes in `themes/NAME.theme`; for the user's own, run
   `bin/boofetch --themes-dir` to find their folder. The quickest start is
   `bin/boofetch -t CLOSEST --new-theme NAME`, which writes a full copy of a theme to edit.
   For a small variation, write `extends = CLOSEST` plus just the keys that change.
4. Check it: `bin/boofetch --check-theme path/to/NAME.theme`. Fix every error and warning.
   For a built-in, `mise run build` does the same checks and fails on any problem.
5. Look at it. If you can read images, render it and look at the frames:
   `uv run --with pillow scripts/preview.py -t path/to/NAME.theme --sheet 8 -o /tmp/NAME.png`.
   Check that the values are readable, the fluid stands out from the figure's body, and the
   dried fluid is darker than the fresh. Otherwise, run `bin/boofetch -s -t path/to/NAME.theme`.
6. For a built-in theme, add a row to the theme table in `README.md` and mention it in
   `CHANGELOG.md`.

Things to get right:

- Labels are 9 characters at most, and `separator` and `heart` are a single character each.
- Write all 19 labels in the theme's voice, not just a few of them.
- Taglines are about computers, in the genre's voice, under about 60 characters, and
  original: no quotes or characters from real films. `$USER` and `$SOULS` get filled in.
- Colors are `#rrggbb`. Keep the body dark and the fluid bright. The ghost is the
  exception: a pale sheet reads best.

## Rules for code

- No child processes and no new dependencies. System info comes from files and OS APIs.
- No allocations in the frame loop: reuse the scene's buffers (`buf`, `stamped`,
  `sparks`, `glow`).
- Each frame goes out in one write, and unchanged lines are skipped. Keep it that way.
- Windows C bindings use the exact Windows types (`DWORD = culong`, `HKEY`), because clang
  rejects close-enough types.
- macOS frameworks are loaded at run time (`dynlib`), not linked, so the build needs no
  Apple SDK.
- Commits and PRs: the user's git identity is set in the repo. Don't add a name or email of
  your own.
