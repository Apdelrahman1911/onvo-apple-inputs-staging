"""Render xtool.yml for untouched production Swift ONVO app (apps/ios) on Linux."""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ios_settings import settings  # noqa: E402


def main() -> None:
    output = sys.argv[1] if len(sys.argv) > 1 else "xtool.yml"
    cfg = settings("debug")
    q = json.dumps
    bundle = str(cfg["bundle_id"])
    sources_yaml = "".join(f"    - {q(src)}\n" for src in cfg["sources"])

    text = f"""# Rendered by render-swift-ref-xtool.py (untouched production Swift apps/ios).
version: 2
product: ONVO
bundleID: {q(bundle)}
host:
  moduleName: "onvo"
  deploymentTarget: {q(cfg["floor"])}
  marketingVersion: {q(cfg["marketing"])}
  buildVersion: {q(cfg["build"])}
  sources:
{sources_yaml}  debugSwiftDefines: ["DEBUG"]
  emitDSYM: true
  infoPath: "swift-ref/Sources/App/Info.plist"
  infoOverrides:
    CFBundleDisplayName: "onvo"
    CFBundleShortVersionString: "3.1.1"
    CFBundleVersion: "1"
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
  assetCatalogs: ["swift-ref/Sources/Resources/Assets.xcassets"]
  appIcon: "AppIcon"
  entitlementsPath: {q(cfg["entitlements"])}
  simulatorEntitlementsOverrides:
    application-identifier: {q("ONVOTEST00." + bundle)}
    keychain-access-groups:
      - {q("ONVOTEST00." + bundle)}
frameworks: []
"""
    Path(output).write_text(text, encoding="utf-8")
    print(f"rendered {output} bundle={bundle} floor={cfg['floor']} sources={len(cfg['sources'])}")


if __name__ == "__main__":
    main()
