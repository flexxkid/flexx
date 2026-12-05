#!/usr/bin/env bash

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

cd "$ROOT"

COMPILER="$ROOT/dist/flexx"

if [ ! -x "$COMPILER" ]; then
    bash scripts/build_compiler.sh
fi

TEMP="$(mktemp -d)"

trap 'rm -rf -- "$TEMP"' EXIT

verify_example() {
    local name="$1"
    local source="$2"
    local expected="$3"

    echo "========== $name =========="

    "$COMPILER" check "$source"

    "$COMPILER" run "$source" > "$TEMP/source.txt"

    printf '%s\n' "$expected" > "$TEMP/expected.txt"

    diff -u "$TEMP/expected.txt" "$TEMP/source.txt"

    "$COMPILER" build "$source" -o "$TEMP/program.fxb"

    "$COMPILER" run "$TEMP/program.fxb" > "$TEMP/compiled.txt"

    diff -u "$TEMP/source.txt" "$TEMP/compiled.txt"

    "$COMPILER" optimize \
        "$source" \
        -o "$TEMP/optimized.fxb"

    "$COMPILER" run "$TEMP/optimized.fxb" \
        > "$TEMP/optimized.txt"

    diff -u "$TEMP/source.txt" "$TEMP/optimized.txt"

    cat "$TEMP/source.txt"

    echo "$name: PASS"
}

verify_example \
    "Arcade calculator" \
    "examples/readme/arcade.flexx" \
    $'Bonus unlocked!\nFinal score: 295.0'

verify_example \
    "Adventure inventory" \
    "examples/readme/adventure.flexx" \
    $'Adventure inventory\nCompass\nTorch\nMap\nFood remaining: 4.0\nWater remaining: 3.0\nReady for the next adventure!'

verify_example \
    "Tournament scoreboard" \
    "examples/readme/tournament/main.flexx" \
    $'Phoenix: 13.0\nOrbit: 11.0\nComet: 9.0\nChampion: Phoenix\nTeams processed: 3.0'

echo "========== ALL README EXAMPLES VALIDATED =========="
