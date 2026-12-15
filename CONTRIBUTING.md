# Contributing

PRs are welcome, especially **new themes**. A theme is one `Theme(...)` entry in
`src/themes.nim`: a palette, 19 labels (keep them at 9 characters or fewer), battery and
temperature moods, a handful of taglines and a fluid viscosity. Copy an existing one and go wild.

```sh
mise install        # installs the pinned Nim (and zig, for cross builds)
mise run build      # → bin/boofetch
./bin/boofetch -t yourtheme
./bin/boofetch --themes
```

Ground rules:

- No new dependencies and no child processes. Everything is read from `/proc`, `/sys` or small files.
- No allocations in the frame loop.
- Keep it original: no characters, logos or quotes lifted from real films.

There's no CI: the maintainer reviews every PR and builds it locally on all targets
(`mise run dist`). Every change to `main` goes through a reviewed PR.
