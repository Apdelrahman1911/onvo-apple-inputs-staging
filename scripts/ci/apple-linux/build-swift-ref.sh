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

# Prepare Linux actool-compatible copy of Assets.xcassets (rasterize SVG imagesets -> @1x/@2x/@3x PNG)
# without modifying a single file under swift-ref/Sources/.
rm -rf .apple-linux/Assets.xcassets
cp -a swift-ref/Sources/Resources/Assets.xcassets .apple-linux/Assets.xcassets
python3 - <<'PY'
import json
import subprocess
from pathlib import Path

root = Path(".apple-linux/Assets.xcassets")
# Base 1x point sizes matching SwiftUI usage (height 54/38 for wordmark, 24 for logos)
svg_sizes = {
    "OnvoMark.imageset": (64, 64),
    "OnvoWordmark.imageset": (128, 64),
    "GoogleLogo.imageset": (24, 24),
    "XLogo.imageset": (24, 22),
}

for imageset_name, (w1, h1) in svg_sizes.items():
    iset = root / imageset_name
    if not iset.is_dir():
        continue
    cpath = iset / "Contents.json"
    meta = json.loads(cpath.read_text(encoding="utf-8"))
    svgs = list(iset.glob("*.svg"))
    if not svgs:
        continue
    svg = svgs[0]
    stem = svg.stem
    images = []
    for scale in (1, 2, 3):
        png_name = f"{stem}@{scale}x.png"
        subprocess.run(
            ["rsvg-convert", "-w", str(w1 * scale), "-h", str(h1 * scale), "-o", str(iset / png_name), str(svg)],
            check=True,
        )
        images.append({"filename": png_name, "idiom": "universal", "scale": f"{scale}x"})
    svg.unlink()
    props = meta.get("properties") or {}
    props.pop("preserves-vector-representation", None)
    new_meta = {"images": images, "info": {"author": "xcode", "version": 1}}
    if props:
        new_meta["properties"] = props
    cpath.write_text(json.dumps(new_meta, indent=2) + "\n", encoding="utf-8")
    print(f"Rasterized {imageset_name} ({svg.name} -> @1x/@2x/@3x PNG)")

# Downscale oversized 8333x8196 social_an PNG in temp copy if Pillow is installed
an_png = root / "social_an.imageset/an.png"
if an_png.is_file():
    try:
        from PIL import Image
        Image.MAX_IMAGE_PIXELS = None
        im = Image.open(an_png)
        if max(im.size) > 512:
            im.thumbnail((256, 256), Image.Resampling.LANCZOS)
            im.save(an_png, format="PNG")
            print(f"Resized temp social_an.png to {im.size}")
    except Exception as exc:
        print(f"Skipped social_an resize: {exc}")
PY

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
ls -lh "$out/ONVO.app/Assets.car"
