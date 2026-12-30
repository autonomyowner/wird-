#!/bin/zsh
# Runs the app against throwaway data and checks swiping, timing, undo and saving. Usage: ./test.sh [screenshot folder]
set -e
cd "${0:A:h}"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export WIRD_DATA_DIR="$T/data" WIRD_SHOTS="${1:-$T}"
mkdir -p "$WIRD_SHOTS"
swiftc -Onone -wmo -DSELFTEST -target "$(uname -m)-apple-macosx14.0" Sources/*.swift Shared/*.swift Widget/Intents.swift Widget/WidgetViews.swift Tools/SelfTest.swift -o "$T/wird-test"
WIRD_PART=clicks "$T/wird-test"
rm -rf "$WIRD_DATA_DIR"
"$T/wird-test"
