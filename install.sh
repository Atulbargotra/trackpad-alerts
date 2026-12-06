#!/bin/sh
# Install trackpad-alerts: a prebuilt buzz binary plus the opencode plugin.
#
#   curl -fsSL https://raw.githubusercontent.com/Atulbargotra/trackpad-alerts/main/install.sh | sh
#
# No Xcode or Swift needed. Installs into ~/.local/share/trackpad-alerts and
# symlinks the plugin into ~/.config/opencode/plugins.
set -eu

REPO="Atulbargotra/trackpad-alerts"
INSTALL_DIR="${TRACKPAD_ALERTS_DIR:-$HOME/.local/share/trackpad-alerts}"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
PLUGIN_LINK="$CONFIG_DIR/plugins/trackpad-alerts"

say() { printf '%s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

[ "$(uname -s)" = Darwin ] || die "trackpad-alerts only works on macOS; it uses a private trackpad API."

case "$(sw_vers -productVersion 2>/dev/null)" in
  1[1-9].*|2[0-9].*|[3-9][0-9].*) ;;
  *) die "macOS 11 or newer is required." ;;
esac

case "$INSTALL_DIR" in
  ""|/|"$HOME") die "refusing to install into '$INSTALL_DIR'" ;;
esac

say "Finding the latest release of $REPO..."
tag=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" 2>/dev/null |
  sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n 1)
[ -n "$tag" ] || die "no release found at https://github.com/$REPO/releases"

tmp=$(mktemp -d "${TMPDIR:-/tmp}/trackpad-alerts.XXXXXX")
trap 'rm -rf "$tmp"' EXIT INT TERM

say "Downloading $tag..."
curl -fsSL "https://github.com/$REPO/archive/refs/tags/$tag.tar.gz" |
  tar -xz -C "$tmp" --strip-components=1 ||
  die "could not download the source archive"
curl -fsSL -o "$tmp/buzz" "https://github.com/$REPO/releases/download/$tag/buzz" ||
  die "could not download the buzz binary"
chmod +x "$tmp/buzz"
mkdir -p "$tmp/build"
mv "$tmp/buzz" "$tmp/build/buzz"

say "Installing to $INSTALL_DIR..."
rm -rf "$INSTALL_DIR"
mkdir -p "$INSTALL_DIR"
cp -R "$tmp"/. "$INSTALL_DIR"/

mkdir -p "$CONFIG_DIR/plugins"
if [ -e "$PLUGIN_LINK" ] && [ ! -L "$PLUGIN_LINK" ]; then
  die "$PLUGIN_LINK exists and is not a symlink; remove it and run this again"
fi
ln -sfn "$INSTALL_DIR/opencode-plugin/trackpad-alerts" "$PLUGIN_LINK"

say ""
say "Installed $tag"
say "  binary: $INSTALL_DIR/build/buzz"
say "  plugin: $PLUGIN_LINK"
say ""
say "Test it:  $INSTALL_DIR/build/buzz done"
say "Check it: opencode api get /api/plugin   (trackpad-alerts should be active)"
say ""
say "opencode picks the plugin up automatically. If it does not show up, run:"
say "  opencode service restart"
say ""
say "If you previously added the plugin to \"plugins\" in opencode.jsonc, remove"
say "that entry so it is not loaded twice."
