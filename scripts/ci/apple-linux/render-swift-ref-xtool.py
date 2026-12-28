"""Render xtool.yml for untouched production Swift ONVO 4.0 app (apps/ios@9137ea4a) on Linux."""
import json
import sys
from pathlib import Path


def main() -> None:
    output = sys.argv[1] if len(sys.argv) > 1 else "xtool.yml"
    q = json.dumps
    bundle = "me.onvo.ONVO"
    app_id = f"ONVOTEST00.{bundle}"
    shared_group = f"ONVOTEST00.{bundle}.shared"

    text = f"""# Rendered by render-swift-ref-xtool.py (untouched production Swift apps/ios@9137ea4a).
version: 1
bundleID: {q(bundle)}
product: ONVO
infoPath: "swift-ref/Sources/App/Info.plist"
entitlementsPath: "swift-ref/Sources/App/Onvo.entitlements"
infoOverrides:
  CFBundleDisplayName: "ONVO"
  CFBundleShortVersionString: "4.0.0"
  CFBundleVersion: "14"
  OnvoSharedGroup: {q(shared_group)}
  ONVO_API_BASE_URL: "https://api.onvo.me/v3"
  ONVO_FB_APP_ID: ""
  SCSDKClientId: ""
  SCSDKRedirectUrl: "onvo://snap-redirect"
  UIApplicationSceneManifest:
    UIApplicationSupportsMultipleScenes: false
  UIApplicationSupportsIndirectInputEvents: true
  UILaunchScreen: {{}}
  UISupportedInterfaceOrientations:
    - "UIInterfaceOrientationPortrait"
  UISupportedInterfaceOrientations~ipad:
    - "UIInterfaceOrientationPortrait"
    - "UIInterfaceOrientationPortraitUpsideDown"
    - "UIInterfaceOrientationLandscapeLeft"
    - "UIInterfaceOrientationLandscapeRight"
simulatorEntitlementsOverrides:
  application-identifier: {q(app_id)}
  keychain-access-groups:
    - {q(app_id)}
    - {q(shared_group)}
"""
    Path(output).write_text(text, encoding="utf-8")
    print(f"rendered {output} (SwiftPM v1) bundle={bundle}")


if __name__ == "__main__":
    main()
