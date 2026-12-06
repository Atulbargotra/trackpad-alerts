#!/bin/sh
# Install trackpad-alerts: a prebuilt buzz binary plus adapters for the AI
# harnesses you use (opencode, Claude Code, Codex, Gemini CLI).
#
#   curl -fsSL https://raw.githubusercontent.com/Atulbargotra/trackpad-alerts/main/install.sh | sh
#
# No Xcode or Swift needed. Installs into ~/.local/share/trackpad-alerts.
set -eu

REPO="Atulbargotra/trackpad-alerts"
INSTALL_DIR="${TRACKPAD_ALERTS_DIR:-$HOME/.local/share/trackpad-alerts}"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
PLUGIN_LINK="$CONFIG_DIR/plugins/trackpad-alerts"

ALL=0
NO_INPUT=0
HARNESS=""

say() { printf '%s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<EOF
usage: install.sh [--all] [--harness opencode,claude,codex,gemini] [--no-input]

  --all       install for every harness found on this machine
  --harness   install only for these harnesses (comma or space separated)
  --no-input  never prompt; with no --harness this means --all
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --all) ALL=1 ;;
    --no-input) NO_INPUT=1 ;;
    --harness) shift; [ $# -gt 0 ] || die "--harness needs a value"; HARNESS="$HARNESS $1" ;;
    --harness=*) HARNESS="$HARNESS ${1#*=}" ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown option: $1 (try --help)" ;;
  esac
  shift
done

[ "$(uname -s)" = Darwin ] || die "trackpad-alerts only works on macOS; it uses a private trackpad API."

case "$(sw_vers -productVersion 2>/dev/null)" in
  1[1-9].*|2[0-9].*|[3-9][0-9].*) ;;
  *) die "macOS 11 or newer is required." ;;
esac

case "$INSTALL_DIR" in
  ""|/|"$HOME") die "refusing to install into '$INSTALL_DIR'" ;;
esac

# --- download ---------------------------------------------------------------

say "Finding the latest release of $REPO..."
release=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" 2>/dev/null) ||
  die "could not reach the GitHub API"
tag=$(printf '%s' "$release" |
  sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n 1)
[ -n "$tag" ] || die "no release found at https://github.com/$REPO/releases"

# Download the asset through the API: it serves public assets directly and
# avoids the browser download host, which some networks block.
asset=$(printf '%s' "$release" | tr -d '\n' |
  sed -n 's/.*"url": *"[^"]*\/assets\/\([0-9][0-9]*\)"[^}]*"name": *"buzz".*/\1/p' | head -n 1)

tmp=$(mktemp -d "${TMPDIR:-/tmp}/trackpad-alerts.XXXXXX")
trap 'rm -rf "$tmp"' EXIT INT TERM

say "Downloading $tag..."
curl -fsSL "https://github.com/$REPO/archive/refs/tags/$tag.tar.gz" |
  tar -xz -C "$tmp" --strip-components=1 ||
  die "could not download the source archive"
mkdir -p "$tmp/build"
if [ -n "$asset" ]; then
  curl -fsSL -H "Accept: application/octet-stream" \
    -o "$tmp/build/buzz" "https://api.github.com/repos/$REPO/releases/assets/$asset" ||
    die "could not download the buzz binary"
else
  curl -fsSL -o "$tmp/build/buzz" "https://github.com/$REPO/releases/download/$tag/buzz" ||
    die "could not download the buzz binary"
fi
chmod +x "$tmp/build/buzz"

say "Installing to $INSTALL_DIR..."
rm -rf "$INSTALL_DIR"
mkdir -p "$INSTALL_DIR"
cp -R "$tmp"/. "$INSTALL_DIR"/
chmod +x "$INSTALL_DIR/bin/trackpad-alert" "$INSTALL_DIR/build/buzz"
CLI="$INSTALL_DIR/bin/trackpad-alert"
PLUGIN_SRC="$INSTALL_DIR/plugins/trackpad-alerts"
[ -d "$PLUGIN_SRC" ] || PLUGIN_SRC="$INSTALL_DIR/opencode-plugin/trackpad-alerts"

# --- pick harnesses ---------------------------------------------------------

detect() {
  found=""
  { [ -d "${XDG_CONFIG_HOME:-$HOME/.config}/opencode" ] || command -v opencode >/dev/null 2>&1; } &&
    found="$found opencode"
  { [ -d "$HOME/.claude" ] || command -v claude >/dev/null 2>&1; } && found="$found claude"
  { [ -d "$HOME/.codex" ] || command -v codex >/dev/null 2>&1; } && found="$found codex"
  { [ -d "$HOME/.gemini" ] || command -v gemini >/dev/null 2>&1; } && found="$found gemini"
  printf '%s' "$found"
}

label() {
  case "$1" in
    opencode) printf 'opencode' ;;
    claude) printf 'Claude Code' ;;
    codex) printf 'Codex' ;;
    gemini) printf 'Gemini CLI (experimental)' ;;
    *) printf '%s' "$1" ;;
  esac
}

ask() {
  if [ "$NO_INPUT" = 1 ]; then
    printf '%s' ""
    return 0
  fi
  if [ -r /dev/tty ]; then
    printf '%s' "$1" >/dev/tty
    answer=""
    read -r answer </dev/tty || true
    printf '%s' "$answer"
    return 0
  fi
  if [ -t 0 ]; then
    printf '%s' "$1"
    answer=""
    read -r answer || true
    printf '%s' "$answer"
    return 0
  fi
  printf '%s' ""
}

detected=$(detect)
selected=""

if [ -n "$HARNESS" ]; then
  selected=$(printf '%s' "$HARNESS" | tr ',' ' ')
elif [ "$ALL" = 1 ] || [ "$NO_INPUT" = 1 ]; then
  selected="$detected"
else
  if [ -z "$detected" ]; then
    say "No supported harness found on this machine."
    say "Re-run with --harness opencode,claude,codex,gemini to choose one anyway."
  else
    say ""
    say "Found:"
    n=0
    for h in $detected; do
      n=$((n + 1))
      say "  $n) $(label "$h")"
    done
    say ""
    answer=$(ask "Enable trackpad alerts for all of them? [Y/n] ")
    case "$answer" in
      ""|y|Y|yes|YES) selected="$detected" ;;
      n|N|no|NO)
        choice=$(ask "Numbers to enable (for example 1 2): ")
        for n in $choice; do
          case "$n" in
            1) selected="$selected opencode" ;;
            2) selected="$selected claude" ;;
            3) selected="$selected codex" ;;
            4) selected="$selected gemini" ;;
            *) warn "ignoring selection '$n'" ;;
          esac
        done
        ;;
      *)
        # Also accept numbers or names typed as the first answer.
        for n in $(printf '%s' "$answer" | tr ',' ' '); do
          case "$n" in
            1|opencode) selected="$selected opencode" ;;
            2|claude) selected="$selected claude" ;;
            3|codex) selected="$selected codex" ;;
            4|gemini) selected="$selected gemini" ;;
            *) warn "ignoring selection '$n'" ;;
          esac
        done
        ;;
    esac
  fi
fi

needs_node=0
for h in $selected; do
  case "$h" in
    claude|codex|gemini) needs_node=1 ;;
    opencode|"") ;;
    *) warn "unknown harness '$h'; skipping" ;;
  esac
done
if [ "$needs_node" = 1 ]; then
  command -v node >/dev/null 2>&1 ||
    die "the Claude Code, Codex and Gemini adapters need Node.js, but 'node' is not on PATH"
fi

# --- wire each harness ------------------------------------------------------

for h in $selected; do
  case "$h" in
    opencode)
      mkdir -p "$CONFIG_DIR/plugins"
      if [ -e "$PLUGIN_LINK" ] && [ ! -L "$PLUGIN_LINK" ]; then
        die "$PLUGIN_LINK exists and is not a symlink; remove it and run this again"
      fi
      ln -sfn "$PLUGIN_SRC" "$PLUGIN_LINK"
      say "opencode: plugin linked at $PLUGIN_LINK"
      if grep -qsE "(plugins|opencode-plugin)/trackpad-alerts" "$CONFIG_DIR/opencode.json" "$CONFIG_DIR/opencode.jsonc"; then
        warn "opencode.json(c) already lists this plugin in \"plugins\"; remove that entry so it is not loaded twice"
      fi
      ;;
    claude|codex|gemini)
      "$CLI" setup "$h"
      ;;
  esac
done

# --- done -------------------------------------------------------------------

say ""
say "Installed $tag"
say "  binary: $INSTALL_DIR/build/buzz"
say "  plugin: $PLUGIN_SRC"
say ""
say "Test it:  $INSTALL_DIR/build/buzz done"
if [ -z "$selected" ]; then
  say "Wire a harness later: $CLI setup opencode|claude|codex|gemini"
fi
say ""
say "opencode picks its plugin up automatically; if it does not show up, run:"
say "  opencode service restart"
say "Claude Code, Codex and Gemini read their config at startup, so restart them."
