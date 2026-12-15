#!/usr/bin/env bash
# Build, package and publish a release from this machine. No CI involved.
#
#   mise run release v0.3.0          # asks before publishing
#   mise run release v0.3.0 --yes    # doesn't ask
#
# Checks: clean tree, on main and in sync with origin, the version in the source
# matches the tag, and CHANGELOG.md has a "## <tag>" section (which becomes the notes).
set -euo pipefail
cd "$(dirname "$0")/.."

tag=${1:?usage: release.sh vX.Y.Z [--yes]}
yes=${2:-}
die() { echo "✗ $*" >&2; exit 1; }

[[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "tag must look like v1.2.3"
[ -z "$(git status --porcelain)" ] || die "working tree isn't clean"
[ "$(git rev-parse --abbrev-ref HEAD)" = main ] || die "release from main"
git fetch -q origin main
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || die "main isn't in sync with origin/main"
grep -q "Version = \"${tag#v}\"" src/boofetch.nim || die "src/boofetch.nim doesn't say Version = \"${tag#v}\""
git rev-parse -q --verify "refs/tags/$tag" >/dev/null && die "$tag already exists"

./scripts/dist.sh

out=dist/release
mkdir -p "$out"
awk -v tag="## $tag" '$0 == tag { on = 1; next } on && /^## v/ { exit } on' CHANGELOG.md > "$out/notes.md"
[ -s "$out/notes.md" ] || die "CHANGELOG.md has no '## $tag' section"
cat >> "$out/notes.md" <<'MD'

---

**Verify by hand:** `sha256sum -c SHA256SUMS --ignore-missing` (on macOS, `shasum -a 256 -c SHA256SUMS`;
on Windows, `Get-FileHash`). The installers do this for you.
MD

for dir in dist/*/; do
  target=$(basename "$dir")
  [ "$target" = release ] && continue
  name="boofetch-$tag-$target"
  stage="dist/stage/$name"
  mkdir -p "$stage"
  cp LICENSE README.md CHANGELOG.md "$stage/"
  if [ -f "$dir/boofetch.exe" ]; then
    cp "$dir/boofetch.exe" "$stage/"
    (cd dist/stage && zip -qr "../release/$name.zip" "$name")
  else
    cp "$dir/boofetch" "$stage/"
    tar czf "$out/$name.tar.gz" -C dist/stage --owner=0 --group=0 "$name"
  fi
done
(cd "$out" && sha256sum boofetch-* > SHA256SUMS)

echo
cat "$out/SHA256SUMS"
echo
if [ "$yes" != --yes ]; then
  read -r -p "publish $tag to github.com/Fruffel/boofetch? [y/N] " answer
  [ "$answer" = y ] || die "not published; everything is in $out"
fi

git tag -a "$tag" -m "boofetch $tag"
git push -q origin "$tag"
# draft first, then publish: releases are immutable once public
gh release create "$tag" --repo Fruffel/boofetch --draft --verify-tag \
  --title "boofetch $tag" --notes-file "$out/notes.md" \
  "$out"/boofetch-* "$out/SHA256SUMS"
gh release edit "$tag" --repo Fruffel/boofetch --draft=false
echo "† released: https://github.com/Fruffel/boofetch/releases/tag/$tag"
