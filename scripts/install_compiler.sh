#!/usr/bin/env bash

set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INSTALL_DIR="${HOME}/.local/bin"

echo "========== BUILDING CURRENT COMPILER =========="

bash "$PROJECT_DIR/scripts/build_compiler.sh"

echo "========== INSTALLING COMPILER =========="

mkdir -p "$INSTALL_DIR"

install -m 755 \
    "$PROJECT_DIR/dist/flexx" \
    "$INSTALL_DIR/flexx"

echo "Flexx installed at $INSTALL_DIR/flexx"

echo "========== INSTALLED VERSION =========="

"$INSTALL_DIR/flexx" --version

case ":$PATH:" in
    *":$INSTALL_DIR:"*)
        echo "Flexx is available through PATH."
        ;;
    *)
        echo "Add $INSTALL_DIR to PATH."
        ;;
esac
