#!/usr/bin/env bash

set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

cd "$PROJECT_DIR"

mkdir -p dist

echo "Building standalone Flexx compiler..."

dart compile exe bin/flexx.dart -o dist/flexx

chmod +x dist/flexx

echo "Compiler generated: $PROJECT_DIR/dist/flexx"

./dist/flexx --version
