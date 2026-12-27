#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/../hive_ce_inspector"
flutter pub get
flutter build web --wasm
rm -rf ../hive/extension/devtools/build
cp -r build/web ../hive/extension/devtools/build
dart run devtools_extensions validate --package=../hive
