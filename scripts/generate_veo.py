#!/usr/bin/env python3
"""Optional helper to generate Tokyo night clips with Google Veo once enabled on GEMINI_API_KEY.

Usage:
    GEMINI_API_KEY=... python3 scripts/generate_veo.py
"""
import json
import os
import pathlib
import time
import urllib.request

API_KEY = os.environ.get("GEMINI_API_KEY") or os.environ.get("GOOGLE_API_KEY")
MODEL = os.environ.get("VEO_MODEL", "veo-3.0-generate-001")
OUT_DIR = pathlib.Path(__file__).resolve().parent.parent / "assets" / "veo_clips"

PROMPT = (
    "Cozy nostalgic Tokyo night architectural cutaway view from 20 feet outside a modest 3rd-floor "
    "studio apartment. High-contrast monochrome ink aesthetic with dim overhead fluorescent lighting "
    "and wide-open windows overlooking Tokyo's night skyline lighting up. A lonely young man comes home, "
    "turns on the dim fluorescent light, and cooks a simple dinner at the compact kitchen stove while "
    "gentle steam rises."
)


def main() -> None:
    if not API_KEY:
        raise SystemExit("Set GEMINI_API_KEY with Veo access enabled.")
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    url = (
        f"https://generativelanguage.googleapis.com/v1beta/models/"
        f"{MODEL}:predictLongRunning?key={API_KEY}"
    )
    payload = {
        "instances": [{"prompt": PROMPT}],
        "parameters": {"aspectRatio": "16:9", "durationSeconds": 8},
    }
    req = urllib.request.Request(
        url,
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=60) as resp:
        op = json.loads(resp.read().decode("utf-8"))
    op_name = op["name"]
    print(f"Started Veo operation: {op_name}")

    poll_url = f"https://generativelanguage.googleapis.com/v1beta/{op_name}?key={API_KEY}"
    while True:
        time.sleep(10)
        with urllib.request.urlopen(poll_url, timeout=60) as resp:
            status = json.loads(resp.read().decode("utf-8"))
        if status.get("done"):
            print("Done:", json.dumps(status, indent=2)[:800])
            break
        print("Still generating...")


if __name__ == "__main__":
    main()
