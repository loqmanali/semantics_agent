#!/bin/sh
# spec: B3, B4 — build the debug .app for one arm into apps/<arm>/ (run once per arm).
# Usage: bench/build.sh marionette|tapir|bridge|semantics|package
set -e
ARM=$1; HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$HERE/save"
cd "$HERE/../bench_app"
flutter build macos --debug --dart-define=BENCH_ARM="$ARM" --dart-define=BENCH_SAVE_LOG="$HERE/save/$ARM.jsonl"
rm -rf "$HERE/apps/$ARM" && mkdir -p "$HERE/apps/$ARM"
cp -R build/macos/Build/Products/Debug/bench_app.app "$HERE/apps/$ARM/"
