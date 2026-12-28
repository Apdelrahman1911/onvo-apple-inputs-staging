#!/usr/bin/env bash
# Build untouched production Swift apps/ios@9137ea4a for arm64 iOS Simulator on Linux via xtool.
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

# Prepare Linux actool-compatible copies of Assets.xcassets and Icons.xcassets
# (rasterizing all SVG imagesets -> @1x/@2x/@3x PNGs) without modifying swift-ref/Sources/.
rm -rf .apple-linux/Assets.xcassets .apple-linux/Icons.xcassets
cp -a swift-ref/Sources/Resources/Assets.xcassets .apple-linux/Assets.xcassets
cp -a swift-ref/Sources/Resources/Icons.xcassets .apple-linux/Icons.xcassets

python3 - <<'PY'
import json
import subprocess
from pathlib import Path

custom_sizes = {
    "OnvoMark.imageset": (64, 64),
    "OnvoWordmark.imageset": (128, 64),
    "GoogleLogo.imageset": (24, 24),
    "XLogo.imageset": (24, 22),
}

rasterized = 0
for catalog in (Path(".apple-linux/Assets.xcassets"), Path(".apple-linux/Icons.xcassets")):
    if not catalog.is_dir():
        continue
    for iset in sorted(catalog.rglob("*.imageset")):
        svgs = list(iset.glob("*.svg"))
        if not svgs:
            continue
        svg = svgs[0]
        cpath = iset / "Contents.json"
        meta = json.loads(cpath.read_text(encoding="utf-8"))
        w1, h1 = custom_sizes.get(iset.name, (24, 24))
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
        rasterized += 1

print(f"Rasterized {rasterized} SVG imagesets across Assets.xcassets + Icons.xcassets")

# Downscale oversized 8333x8196 social_an PNG in temp copy if Pillow is installed
an_png = Path(".apple-linux/Assets.xcassets/social_an.imageset/an.png")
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

# Compile Assets.xcassets + Icons.xcassets into ONVO.app/Assets.car using bundled actool
actool_bin=$(command -v actool || true)
if [[ -n "$actool_bin" ]]; then
  echo "Compiling Assets.xcassets + Icons.xcassets with $actool_bin..."
  "$actool_bin" \
    --compile xtool/ONVO.app \
    --platform iphonesimulator \
    --minimum-deployment-target 17.0 \
    --app-icon AppIcon \
    --output-partial-info-plist .apple-linux/assetcatalog_info.plist \
    .apple-linux/Assets.xcassets .apple-linux/Icons.xcassets
fi

# Bundle all 30 modular Localization/<lang>/*.json tables (read by L.swift from Bundle.onvo)
rm -rf xtool/ONVO.app/Localization
cp -a swift-ref/Sources/Resources/Localization xtool/ONVO.app/Localization

# Bundle Gellix custom fonts (registered in Info.plist UIAppFonts)
cp -f swift-ref/Sources/Resources/Fonts/*.ttf xtool/ONVO.app/

# Bundle OnvoPlay JS runtime scripts if not already inside resource bundle
cp -f swift-ref/Packages/OnvoPlay/Sources/OnvoPlay/Resources/*.js xtool/ONVO.app/ 2>/dev/null || true

rm -rf "$out/ONVO.app"
cp -a xtool/ONVO.app "$out/ONVO.app"
if [[ -f .apple-linux/receipt.json ]]; then
  cp .apple-linux/receipt.json "$out/xtool-receipt.json"
fi

echo "=== ONVO.app bundle contents ==="
ls -la "$out/ONVO.app"
echo "=== Assets.car present? ==="
ls -lh "$out/ONVO.app/Assets.car" || true
echo "=== Localization languages ==="
ls "$out/ONVO.app/Localization" | wc -l
