#!/usr/bin/env bash
# Harvest slim Apple build & simulator inputs for ONVO's ubuntu-24.04 Apple-on-Linux CI.
#
# Runs ONLY via manual one-time workflow_dispatch (stage-apple-inputs.yml) on a macOS host.
# Produces in OUT_DIR (mode 0700):
#   xcode-sdk-input.tar.zst, XcodeSystemResources.pkg, sdk.sha256, package.sha256, manifest.json
set -euo pipefail
umask 077

out=${1:?usage: harvest-xcode-inputs.sh OUT_DIR [XCODE_APP]}
app=${2:-}

[[ "$(uname -s)" == Darwin ]] || { echo 'Run this on macOS.' >&2; exit 2; }

if [[ -z "$app" ]]; then
  # Prefer Xcode 27.2 if present, otherwise pick the highest installed Xcode_*.app or Xcode.app.
  if [[ -d "/Applications/Xcode_27.2.app" ]]; then
    app="/Applications/Xcode_27.2.app"
  else
    app=$(ls -d /Applications/Xcode_*.app /Applications/Xcode.app 2>/dev/null | sort -V | tail -n 1 || true)
  fi
fi
[[ -n "$app" && -d "$app/Contents/Developer" ]] || { echo "No Xcode app found under /Applications" >&2; exit 2; }

export DEVELOPER_DIR="$app/Contents/Developer"
version_out=$(xcodebuild -version)
echo "Selected Xcode: $app"
echo "$version_out"
xcode_version=$(awk '/^Xcode / {print $2}' <<< "$version_out")
xcode_build=$(awk '/^Build version / {print $3}' <<< "$version_out")
[[ -n "$xcode_version" && -n "$xcode_build" ]] || { echo "Failed to parse xcodebuild -version" >&2; exit 2; }

mkdir -m 700 -p "$out"
out=$(cd "$out" && pwd)

pkg="$app/Contents/Resources/Packages/XcodeSystemResources.pkg"
test -f "$pkg"
pkgutil --check-signature "$pkg" | grep -F 'Status: signed Apple Software'
install -m 600 "$pkg" "$out/XcodeSystemResources.pkg"

cd "$app"
paths=(Contents/Info.plist Contents/version.plist)
for platform in iPhoneOS iPhoneSimulator MacOSX; do
  root="Contents/Developer/Platforms/$platform.platform"
  test -d "$root/Developer/SDKs"
  paths+=("$root/Info.plist" "$root/Developer/SDKs")
  if [[ -d "$root/Library/Application Support" ]]; then
    paths+=("$root/Library/Application Support")
  fi
  for subtree in Library/Frameworks Library/PrivateFrameworks usr/lib; do
    if [[ -d "$root/Developer/$subtree" ]]; then
      paths+=("$root/Developer/$subtree")
    fi
  done
done

agents=Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/Library/Xcode/Agents
if [[ -d "$agents/XCTRunner.app" ]]; then
  paths+=("$agents/XCTRunner.app")
fi
if [[ -f "$agents/xctest" ]]; then
  paths+=("$agents/xctest")
fi

toolchain=Contents/Developer/Toolchains/XcodeDefault.xctoolchain
paths+=("$toolchain/usr/lib/swift")
for subtree in lib/swift_static lib/clang include \
  lib/swift-5.5/iphoneos lib/swift-5.5/iphonesimulator \
  lib/swift-6.2/iphoneos lib/swift-6.2/iphonesimulator \
  lib/swift-5.5/macosx lib/swift-6.2/macosx; do
  if [[ -d "$toolchain/usr/$subtree" ]]; then
    paths+=("$toolchain/usr/$subtree")
  fi
done
if [[ -f "$toolchain/Info.plist" ]]; then
  paths+=("$toolchain/Info.plist")
fi
if [[ -f "$toolchain/usr/bin/swift-plugin-server" ]]; then
  paths+=("$toolchain/usr/bin/swift-plugin-server")
fi

export COPYFILE_DISABLE=1
tar --exclude '*/prebuilt-modules' --exclude '*.dSYM' -cf - "${paths[@]}" |
  zstd -T0 -3 -q -o "$out/xcode-sdk-input.tar.zst"

cd "$out"
shasum -a 256 XcodeSystemResources.pkg > package.sha256
shasum -a 256 xcode-sdk-input.tar.zst > sdk.sha256
cat > manifest.json <<EOF
{
  "schema": 1,
  "xcode_version": "$xcode_version",
  "xcode_build": "$xcode_build",
  "host_arch": "$(uname -m)",
  "package_sha256": "$(awk '{print $1}' package.sha256)",
  "sdk_sha256": "$(awk '{print $1}' sdk.sha256)",
  "staged_at_utc": "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
}
EOF
cat manifest.json
