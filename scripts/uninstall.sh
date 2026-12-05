#!/usr/bin/env bash

set -euo pipefail

DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
BIN_DIR="$HOME/.local/bin"

echo "This removes the user-level Flexx installation."
echo "Your projects and source files will be retained."

read -r -p "Continue? [y/N] " answer

case "$answer" in
    y|Y|yes|YES)
        ;;
    *)
        echo "Uninstallation cancelled."
        exit 0
        ;;
esac

rm -f -- "$BIN_DIR/flexx"
rm -f -- "$BIN_DIR/flexx-studio"
rm -f -- "$DATA_HOME/applications/flexx-studio.desktop"

rm -rf -- "$DATA_HOME/flexx-studio"

echo "Flexx uninstalled successfully."
