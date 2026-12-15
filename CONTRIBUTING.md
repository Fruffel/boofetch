# Contributing

PRs are welcome, especially **new themes**. A built-in theme is one file in
[`themes/`](themes): a figure, a palette, 19 labels, moods and taglines. The format is in
[docs/themes.md](docs/themes.md).

```sh
mise install                                  # the pinned Nim (and zig, for cross builds)
mise run build && ./bin/boofetch -t slime --new-theme yourtheme
mv "$(./bin/boofetch --themes-dir)/yourtheme.theme" themes/
mise run build                                # checks every built-in theme; fails on any problem
./bin/boofetch -t yourtheme
```

Please add a screenshot to the PR
(`uv run --with pillow scripts/preview.py -t yourtheme --anonymize`) and a row to the
README's theme table. New **figures** are welcome too; see the end of docs/themes.md.

Ground rules:

- No new dependencies and no child processes. Everything is read from `/proc`, `/sys` or small files.
- No allocations in the frame loop.
- Keep it original: no characters, logos or quotes lifted from real films.

There's no CI: the maintainer reviews every PR and builds it locally on all targets
(`mise run dist`). Every change to `main` goes through a reviewed PR.
