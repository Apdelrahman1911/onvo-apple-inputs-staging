"""Render xtool.yml (schema v1) + merged Info.plist & entitlements for Swift apps/ios@9137ea4a."""
import json
import plistlib
import sys
from pathlib import Path


def main() -> None:
    output = sys.argv[1] if len(sys.argv) > 1 else "xtool.yml"
    q = json.dumps
    bundle = "me.onvo.ONVO"
    app_id = f"ONVOTEST00.{bundle}"
    shared_group = f"ONVOTEST00.{bundle}.shared"

    work = Path(".apple-linux")
    work.mkdir(parents=True, exist_ok=True)

    # Merge Info.plist overrides into .apple-linux/Info.plist (v1 schema takes infoPath directly)
    src_info = Path("swift-ref/Sources/App/Info.plist")
    with src_info.open("rb") as f:
        info = plistlib.load(f)
    info.update({
        "CFBundleDisplayName": "ONVO",
        "CFBundleExecutable": "ONVO",
        "CFBundleIdentifier": bundle,
        "CFBundleName": "ONVO",
        "CFBundlePackageType": "APPL",
        "CFBundleShortVersionString": "4.0.0",
        "CFBundleVersion": "14",
        "OnvoSharedGroup": shared_group,
        "ONVO_API_BASE_URL": "https://api.onvo.me/v3",
        "ONVO_WEB_BASE_URL": "https://onvo.me",
        "ONVO_ANALYTICS_V2": "1",
        "ONVO_FB_APP_ID": "",
        "SCSDKClientId": "",
        "SCSDKRedirectUrl": "onvo://snap-redirect",
        "UIApplicationSceneManifest": {"UIApplicationSupportsMultipleScenes": False},
        "UIApplicationSupportsIndirectInputEvents": True,
        "UILaunchScreen": {},
        "UISupportedInterfaceOrientations": ["UIInterfaceOrientationPortrait"],
        "UISupportedInterfaceOrientations~ipad": [
            "UIInterfaceOrientationPortrait",
            "UIInterfaceOrientationPortraitUpsideDown",
            "UIInterfaceOrientationLandscapeLeft",
            "UIInterfaceOrientationLandscapeRight",
        ],
    })
    out_info = work / "Info.plist"
    with out_info.open("wb") as f:
        plistlib.dump(info, f)

    # Simulator entitlements with shared keychain group
    ent = {
        "application-identifier": app_id,
        "keychain-access-groups": [app_id, shared_group],
    }
    out_ent = work / "Onvo.entitlements"
    with out_ent.open("wb") as f:
        plistlib.dump(ent, f)

    text = f"""# Rendered by render-swift-ref-xtool.py (untouched production Swift apps/ios@9137ea4a).
version: 1
bundleID: {q(bundle)}
product: ONVO
skipLSP: true
infoPath: ".apple-linux/Info.plist"
entitlementsPath: ".apple-linux/Onvo.entitlements"
"""
    Path(output).write_text(text, encoding="utf-8")
    print(f"rendered {output} (SwiftPM v1) + .apple-linux/Info.plist + .apple-linux/Onvo.entitlements")


if __name__ == "__main__":
    main()
