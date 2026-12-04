#!/usr/bin/env bash

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

cd "$ROOT"

mkdir -p build/audit

echo "========== FLEXX PRODUCTION AUDIT =========="
date --iso-8601=seconds

echo "========== GIT CHECKPOINT =========="
git status --short --branch
git log -1 --oneline

echo "========== PROJECT VERSIONS =========="
grep '^version:' pubspec.yaml studio/pubspec.yaml

echo "========== COMPILER FORMATTING =========="
dart format \
    --output=none \
    --set-exit-if-changed \
    lib bin test tools

echo "========== COMPILER STATIC ANALYSIS =========="
dart analyze --fatal-infos lib bin test tools

echo "========== PRODUCTION AUDIT TESTS =========="
dart test test/audit --reporter expanded

echo "========== COMPILER REGRESSION TESTS =========="
dart test --reporter compact

echo "========== STUDIO VALIDATION =========="

(
    cd studio

    dart format \
        --output=none \
        --set-exit-if-changed \
        lib test

    flutter analyze --no-fatal-infos

    flutter test --reporter compact
)

echo "========== GIT DIFF VALIDATION =========="
git diff --check

echo "========== PRODUCTION AUDIT CHECK PASSED =========="
