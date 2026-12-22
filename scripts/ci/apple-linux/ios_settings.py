"""Settings helper for Swift reference runner (apps/ios)."""
import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]


def settings(mode: str = "debug") -> dict:
    sources = sorted(
        str(p.relative_to(ROOT))
        for p in (ROOT / "swift-ref/Sources").rglob("*.swift")
    )
    return {
        "bundle_id": "me.onvo.ONVO",
        "floor": "17.0",
        "marketing": "3.1.1",
        "build": "1",
        "sources": sources,
        "entitlements": "swift-ref/Sources/App/Onvo.entitlements",
        "has_assets": (ROOT / "swift-ref/Sources/Resources/Assets.xcassets").is_dir(),
    }


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--mode", default="debug")
    ap.add_argument("--field", default=None)
    args = ap.parse_args()
    cfg = settings(args.mode)
    if args.field:
        print(cfg[args.field])
    else:
        print(json.dumps(cfg, indent=2))


if __name__ == "__main__":
    main()
