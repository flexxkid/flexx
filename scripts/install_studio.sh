#!/usr/bin/env bash

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
INSTALL_DIR="$DATA_HOME/flexx-studio"
BIN_DIR="$HOME/.local/bin"
APPLICATIONS="$DATA_HOME/applications"

if [ "$(uname -s)" != "Linux" ]; then
    echo "This installer currently supports Linux."
    exit 1
fi

echo "Building Flexx Studio..."

(
    cd "$ROOT/studio"
    flutter build linux --release
)

BUNDLE="$ROOT/studio/build/linux/x64/release/bundle"

test -x "$BUNDLE/flexx_studio"

mkdir -p "$INSTALL_DIR" "$BIN_DIR" "$APPLICATIONS"

cp -a "$BUNDLE/." "$INSTALL_DIR/"

cat > "$BIN_DIR/flexx-studio" <<'LAUNCHER'
#!/usr/bin/env bash

DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"

exec "$DATA_HOME/flexx-studio/flexx_studio" "$@"
LAUNCHER

chmod 755 "$BIN_DIR/flexx-studio"

cat > "$APPLICATIONS/flexx-studio.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Flexx Studio
Comment=Development environment for the Flexx programming language
Exec="$BIN_DIR/flexx-studio"
Icon=applications-development
Terminal=false
Categories=Development;IDE;
StartupNotify=true
DESKTOP

echo "Flexx Studio installed successfully."
echo "Launch from your applications menu or run flexx-studio."
