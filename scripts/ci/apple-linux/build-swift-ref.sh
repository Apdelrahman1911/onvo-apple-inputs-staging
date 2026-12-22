#!/usr/bin/env bash
# Build untouched production Swift apps/ios for arm64 iOS Simulator on Linux via xtool.
set -euo pipefail
umask 022

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo=$(cd "$script_dir/../../.." && pwd)
out=${1:?OUT_DIR}

: "${APPLE_LINUX_ROOT:?}"
export PATH="$PATH:$LLVM_HOME/bin"

cd "$repo"
mkdir -p .apple-linux "$out"
out=$(cd "$out" && pwd)

python3 -I "$script_dir/render-swift-ref-xtool.py" xtool.yml
rm -rf xtool
unset XTOOL_ACTOOL XTOOL_IBTOOL

started=$(date +%s)
xtool dev build --configuration debug --triple arm64-apple-ios-simulator --receipt .apple-linux/receipt.json
echo "xtool_swift_ref_build_seconds=$(( $(date +%s) - started ))"

test -d xtool/ONVO.app
# Bundle en.json / ar.json localization tables (read by L.swift from Bundle.main)
mkdir -p xtool/ONVO.app/Localization
cp swift-ref/Sources/Resources/Localization/en.json xtool/ONVO.app/Localization/en.json
cp swift-ref/Sources/Resources/Localization/ar.json xtool/ONVO.app/Localization/ar.json
cp swift-ref/Sources/Resources/Localization/en.json xtool/ONVO.app/en.json
cp swift-ref/Sources/Resources/Localization/ar.json xtool/ONVO.app/ar.json

rm -rf "$out/ONVO.app"
cp -a xtool/ONVO.app "$out/ONVO.app"
cp .apple-linux/receipt.json "$out/xtool-receipt.json"

echo "=== ONVO.app bundle contents ==="
ls -la "$out/ONVO.app"
echo "=== Assets.car present? ==="
ls -lh "$out/ONVO.app/Assets.car" || echo "NO Assets.car"
