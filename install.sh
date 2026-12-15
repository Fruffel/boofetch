#!/bin/sh
# boofetch installer: downloads a release, verifies its checksum, installs it.
#
#   curl -fsSL https://raw.githubusercontent.com/Fruffel/boofetch/main/install.sh | sh
#   curl -fsSL .../install.sh | sh -s -- --version v0.2.0 --dir /usr/local/bin
#   curl -fsSL .../install.sh | sh -s -- --uninstall
#
# Env: BOOFETCH_INSTALL_DIR (default ~/.local/bin), BOOFETCH_VERSION (default latest)

set -eu

REPO="Fruffel/boofetch"
DIR="${BOOFETCH_INSTALL_DIR:-$HOME/.local/bin}"
VERSION="${BOOFETCH_VERSION:-latest}"
ALIAS=1
ACTION=install

if [ -t 1 ]; then
  RED=$(printf '\033[38;2;200;16;32m'); DIM=$(printf '\033[38;2;120;70;70m')
  BOLD=$(printf '\033[1m'); RESET=$(printf '\033[0m')
else
  RED=""; DIM=""; BOLD=""; RESET=""
fi

say()  { printf '%s†%s %s\n' "$RED" "$RESET" "$*"; }
info() { printf '%s  %s%s\n' "$DIM" "$*" "$RESET"; }
die()  { printf '%s✗ %s%s\n' "$RED" "$*" "$RESET" >&2; exit 1; }

usage() {
  cat <<EOF
boofetch installer

  --dir DIR        install into DIR (default: ~/.local/bin)
  --version vX.Y.Z install a specific release (default: latest)
  --no-alias       don't create the 'boo' shortcut
  --uninstall      remove boofetch and the 'boo' shortcut
  -h, --help       this
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --dir) [ $# -ge 2 ] || die "--dir needs a value"; DIR="$2"; shift 2 ;;
    --version) [ $# -ge 2 ] || die "--version needs a value"; VERSION="$2"; shift 2 ;;
    --no-alias) ALIAS=0; shift ;;
    --uninstall) ACTION=uninstall; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; die "unknown option: $1" ;;
  esac
done

case "$DIR" in /*) ;; *) die "--dir must be an absolute path (got '$DIR')" ;; esac

if [ "$ACTION" = uninstall ]; then
  removed=0
  if [ -f "$DIR/boofetch" ]; then rm -f "$DIR/boofetch"; say "removed $DIR/boofetch"; removed=1; fi
  if [ -L "$DIR/boo" ] && [ "$(readlink "$DIR/boo")" = boofetch ]; then
    rm -f "$DIR/boo"; say "removed $DIR/boo"
  fi
  [ "$removed" = 1 ] || info "nothing to remove in $DIR"
  info "your config (if any) lives in ${XDG_CONFIG_HOME:-$HOME/.config}/boofetch"
  say "it's gone. for now."
  exit 0
fi

# ── platform ──────────────────────────────────────────────────────────
case "$(uname -s)" in
  Linux) OS=linux ;;
  Darwin) OS=macos ;;
  MINGW*|MSYS*|CYGWIN*) die "on Windows, use PowerShell: irm https://raw.githubusercontent.com/$REPO/main/install.ps1 | iex" ;;
  *) die "no prebuilt binary for $(uname -s); build from source: https://github.com/$REPO#from-source" ;;
esac
case "$(uname -m)" in
  x86_64|amd64) ARCH=x86_64 ;;
  aarch64|arm64) ARCH=aarch64 ;;
  *) ARCH=$(uname -m) ;;
esac
case "$OS-$ARCH" in
  linux-x86_64|linux-aarch64|macos-aarch64) ;;
  macos-x86_64) die "only Apple silicon Macs have a prebuilt binary; on Intel, build from source: https://github.com/$REPO#from-source" ;;
  *) die "no prebuilt binary for $OS $ARCH; build from source: https://github.com/$REPO#from-source" ;;
esac

# ── tools ─────────────────────────────────────────────────────────────
if command -v curl >/dev/null 2>&1; then
  fetch() { curl --proto '=https' --tlsv1.2 -fsSL "$1" -o "$2"; }
  final_url() { curl --proto '=https' --tlsv1.2 -fsSLI -o /dev/null -w '%{url_effective}' "$1"; }
elif command -v wget >/dev/null 2>&1; then
  fetch() { wget -q --https-only "$1" -O "$2"; }
  final_url() { wget -q --https-only --max-redirect=5 -S --spider "$1" 2>&1 | sed -n 's/^ *[Ll]ocation: *//p' | tail -n 1 | tr -d '\r'; }
else
  die "need curl or wget"
fi
command -v tar >/dev/null 2>&1 || die "need tar"
if command -v sha256sum >/dev/null 2>&1; then SHA="sha256sum"
elif command -v shasum >/dev/null 2>&1; then SHA="shasum -a 256"
else die "need sha256sum or shasum to verify the download"
fi

# ── which release ─────────────────────────────────────────────────────
if [ "$VERSION" = latest ]; then
  url=$(final_url "https://github.com/$REPO/releases/latest") || die "couldn't reach GitHub"
  VERSION=${url##*/}
  case "$VERSION" in v*) ;; *) die "couldn't work out the latest release (got '$VERSION')" ;; esac
fi
case "$VERSION" in v*) ;; *) VERSION="v$VERSION" ;; esac

ASSET="boofetch-$VERSION-$OS-$ARCH"
BASE="https://github.com/$REPO/releases/download/$VERSION"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT INT TERM

say "summoning ${BOLD}boofetch $VERSION${RESET} ($OS $ARCH)"
fetch "$BASE/$ASSET.tar.gz" "$TMP/$ASSET.tar.gz" || die "download failed: $BASE/$ASSET.tar.gz"
fetch "$BASE/SHA256SUMS" "$TMP/SHA256SUMS" || die "download failed: $BASE/SHA256SUMS"

# ── verify ────────────────────────────────────────────────────────────
expected=$(awk -v f="$ASSET.tar.gz" '$2 == f || $2 == "*" f { print $1 }' "$TMP/SHA256SUMS")
[ -n "$expected" ] || die "$ASSET.tar.gz is not listed in SHA256SUMS"
actual=$(cd "$TMP" && $SHA "$ASSET.tar.gz" | awk '{ print $1 }')
[ "$expected" = "$actual" ] || die "checksum mismatch for $ASSET.tar.gz: refusing to install"
info "checksum ok  $actual"

tar xzf "$TMP/$ASSET.tar.gz" -C "$TMP"
"$TMP/$ASSET/boofetch" --version >/dev/null 2>&1 || die "the downloaded binary doesn't run on this machine"

# ── install ───────────────────────────────────────────────────────────
mkdir -p "$DIR" || die "can't create $DIR"
[ -w "$DIR" ] || die "$DIR isn't writable (try --dir, or run with sudo for a system dir)"
cp "$TMP/$ASSET/boofetch" "$DIR/boofetch.tmp"
chmod 755 "$DIR/boofetch.tmp"
mv -f "$DIR/boofetch.tmp" "$DIR/boofetch"
say "installed $DIR/boofetch"

RUN=boofetch
if [ "$ALIAS" = 1 ]; then
  if [ -e "$DIR/boo" ] && ! { [ -L "$DIR/boo" ] && [ "$(readlink "$DIR/boo")" = boofetch ]; }; then
    info "left $DIR/boo alone: something else already lives there"
  elif command -v boo >/dev/null 2>&1 && [ "$(command -v boo)" != "$DIR/boo" ]; then
    info "skipped the 'boo' shortcut: $(command -v boo) already answers to that name"
  else
    ln -sf boofetch "$DIR/boo"
    say "installed $DIR/boo → boofetch"
    RUN=boo
  fi
fi

case ":$PATH:" in
  *":$DIR:"*) ;;
  *) info "$DIR is not on your PATH yet. Add this to your shell rc:"
     info "  export PATH=\"$DIR:\$PATH\"" ;;
esac

printf '\n%s%s  it lives. run: %s%s\n' "$RED" "$BOLD" "$RUN" "$RESET"
info "  themes:  $RUN --themes     ·   set one: echo 'theme = slime' > ~/.config/boofetch/config"
