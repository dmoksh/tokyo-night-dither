#!/usr/bin/env python3
"""Generate the 4 cinematic expansion scenes once Gemini image credits/quota are available:
  1. Cooking close-up (simmering ramen & chopsticks over amber gas flame)
  2. Reading a book while drinking tea (pixel-locked 3rd-floor cutaway)
  3. Jotting down notes at the low table (pixel-locked 3rd-floor cutaway)
  4. Vertical kanji writing close-up (hand writing Japanese vertical columns next to teacup)

Usage:
    GEMINI_API_KEY=... python3 scripts/generate_extra_scenes.py
"""
import base64
import json
import os
import pathlib
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
SCENES_DIR = ROOT / "assets" / "scenes" / "man"
OUT_DIR = ROOT / "assets" / "extra_scenes"
OUT_DIR.mkdir(parents=True, exist_ok=True)

API_KEY = os.environ.get("GEMINI_API_KEY") or os.environ.get("GOOGLE_API_KEY")
MODEL = os.environ.get("GEMINI_IMAGE_MODEL", "gemini-3-pro-image")

EXTRA_SCENES = [
    (
        "scene_cooking_closeup.jpg",
        [SCENES_DIR / "scene_6.jpg"],
        (
            "Generate a wide 16:9 cinematic close-up illustration matching the exact crisp black ink "
            "linework and nocturnal monochrome halftone aesthetic of the attached reference image. "
            "Angled close-up over his compact single-burner Japanese gas stove: a small saucepan simmers "
            "with ramen noodles, sliced green onions, and a soft egg over a glowing warm amber-yellow gas "
            "flame, delicate steam curling upward as his hands (knit sweater cuffs visible) gently stir "
            "with wooden chopsticks. Tiled kitchen backsplash, kettle, soy sauce bottle, and warm yellowish "
            "under-cabinet fluorescent glow behind. NO text, NO borders, NO UI."
        ),
    ),
    (
        "scene_reading_tea.jpg",
        [SCENES_DIR / "scene_8.jpg"],
        (
            "Edit the attached 16:9 Tokyo studio apartment cutaway while keeping 100% pixel-locked room "
            "geometry, walls, kitchen, furniture, coat on hook, closed door, open windows, Tokyo skyline "
            "(with tiny red Tokyo Tower beacon), and warm ceiling + under-cabinet fluorescent lighting. "
            "ONLY CHANGE: Dinner bowl is cleared away (rinsed neatly in the sink). The man sits relaxed "
            "cross-legged on the floor cushion at the low wooden chabudai table holding an open paperback "
            "book in one hand while taking a quiet sip from a steaming ceramic cup of Japanese tea with "
            "the other hand, mail envelope resting beside the book. Cozy, peaceful, nostalgic night."
        ),
    ),
    (
        "scene_jotting_notes.jpg",
        [SCENES_DIR / "scene_8.jpg"],
        (
            "Edit the attached 16:9 Tokyo studio apartment cutaway while keeping 100% pixel-locked room "
            "geometry, walls, kitchen, furniture, coat on hook, closed door, open windows, Tokyo skyline "
            "(with tiny red Tokyo Tower beacon), and warm ceiling + under-cabinet fluorescent lighting. "
            "ONLY CHANGE: Dinner bowl is cleared away. The man leans thoughtfully forward over the low "
            "wooden chabudai table sitting on his floor cushion; his open paperback book rests to one side "
            "beside a warm steaming ceramic teacup, and he holds a pen writing quiet late-night notes into "
            "an open Japanese notebook on the table."
        ),
    ),
    (
        "scene_kanji_closeup.jpg",
        [SCENES_DIR / "scene_8.jpg"],
        (
            "Generate a wide 16:9 intimate cinematic close-up illustration matching the exact crisp black "
            "ink linework and nocturnal monochrome halftone aesthetic of the attached reference image. "
            "Warm cinematic yellowish lamp light falls softly across the low wooden chabudai table. "
            "Over-the-shoulder / top-down angled close-up of the young man's hand (knit sweater cuff visible) "
            "holding a fountain pen writing neat vertical Japanese kanji and hiragana columns (tategaki, "
            "top-to-bottom right-to-left) inside an open cream Japanese ruled notebook / genkouyoushi pad. "
            "Beside the notebook rest his open paperback book and a warm ceramic cup of green tea with "
            "delicate curling wisps of steam. Cozy, quiet, nostalgic Japanese cinema atmosphere. NO UI or borders."
        ),
    ),
]


def encode_image(path: pathlib.Path) -> dict:
    return {
        "inlineData": {
            "mimeType": "image/jpeg",
            "data": base64.b64encode(path.read_bytes()).decode("ascii"),
        }
    }


def main() -> None:
    if not API_KEY:
        raise SystemExit("Set GEMINI_API_KEY to generate the 4 extra scenes.")
    url = (
        f"https://generativelanguage.googleapis.com/v1beta/models/"
        f"{MODEL}:generateContent?key={API_KEY}"
    )
    for name, refs, prompt in EXTRA_SCENES:
        out_path = OUT_DIR / name
        if out_path.exists():
            print(f"[skip] {name}")
            continue
        parts = [encode_image(p) for p in refs if p.exists()] + [{"text": prompt}]
        payload = {
            "contents": [{"role": "user", "parts": parts}],
            "generationConfig": {
                "responseModalities": ["IMAGE"],
                "imageConfig": {"aspectRatio": "16:9"},
            },
        }
        req = urllib.request.Request(
            url,
            data=json.dumps(payload).encode("utf-8"),
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        print(f"[gen] {name}...")
        with urllib.request.urlopen(req, timeout=180) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        for part in data["candidates"][0]["content"]["parts"]:
            inline = part.get("inlineData") or part.get("inline_data")
            if inline and inline.get("data"):
                out_path.write_bytes(base64.b64decode(inline["data"]))
                print(f"[ok]  saved {out_path}")
                break


if __name__ == "__main__":
    main()
