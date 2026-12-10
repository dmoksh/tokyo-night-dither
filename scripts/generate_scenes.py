#!/usr/bin/env python3
"""Generate the 5-scene Tokyo night storyboard using Gemini image generation.

Uses the user's reference screenshot to match the crisp architectural ink &
ordered-halftone illustration sensibility, then chains the 3rd-floor apartment
cutaway frames so camera framing and room layout remain locked across scenes.
"""
import base64
import json
import os
import pathlib
import sys
import time
import urllib.error
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets" / "raw_scenes"
OUT_DIR.mkdir(parents=True, exist_ok=True)

REF_IMAGE = pathlib.Path(
    os.environ.get("REF_IMAGE", str(ROOT / "assets" / "reference.jpg"))
)

API_KEY = os.environ.get("GEMINI_API_KEY") or os.environ.get("GOOGLE_API_KEY")
if not API_KEY:
    raise SystemExit("GEMINI_API_KEY not set")

MODEL = os.environ.get("GEMINI_IMAGE_MODEL", "gemini-3-pro-image")


def encode_image(path: pathlib.Path) -> dict:
    data = path.read_bytes()
    mime = "image/png" if path.suffix.lower() == ".png" else "image/jpeg"
    return {
        "inlineData": {
            "mimeType": mime,
            "data": base64.b64encode(data).decode("ascii"),
        }
    }


def generate_image(
    prompt: str,
    out_path: pathlib.Path,
    ref_paths: list[pathlib.Path],
    aspect_ratio: str = "16:9",
) -> None:
    if out_path.exists() and "--force" not in sys.argv:
        print(f"[skip] {out_path.name} already exists")
        return

    parts = [encode_image(p) for p in ref_paths if p.exists()]
    parts.append({"text": prompt})

    payload = {
        "contents": [{"role": "user", "parts": parts}],
        "generationConfig": {
            "responseModalities": ["IMAGE"],
            "imageConfig": {
                "aspectRatio": aspect_ratio,
                "imageSize": "2K",
            },
        },
    }

    url = (
        f"https://generativelanguage.googleapis.com/v1beta/models/"
        f"{MODEL}:generateContent?key={API_KEY}"
    )

    body = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(
        url,
        data=body,
        headers={"Content-Type": "application/json"},
        method="POST",
    )

    for attempt in range(1, 4):
        try:
            print(f"[gen] {out_path.name} (attempt {attempt}, model={MODEL})...")
            with urllib.request.urlopen(req, timeout=180) as resp:
                result = json.loads(resp.read().decode("utf-8"))

            candidates = result.get("candidates", [])
            for cand in candidates:
                for part in cand.get("content", {}).get("parts", []):
                    inline = part.get("inlineData") or part.get("inline_data")
                    if inline and inline.get("data"):
                        img_bytes = base64.b64decode(inline["data"])
                        out_path.write_bytes(img_bytes)
                        print(f"[ok]  saved {out_path.name} ({len(img_bytes) // 1024} KB)")
                        return

            raise RuntimeError(f"No image returned in response: {json.dumps(result)[:500]}")
        except urllib.error.HTTPError as e:
            err_body = e.read().decode("utf-8", errors="replace")
            print(f"[err] HTTP {e.code}: {err_body[:400]}")
            if e.code == 400 and "imageSize" in err_body:
                # Retry without imageSize if unsupported
                payload["generationConfig"]["imageConfig"].pop("imageSize", None)
                req = urllib.request.Request(
                    url,
                    data=json.dumps(payload).encode("utf-8"),
                    headers={"Content-Type": "application/json"},
                    method="POST",
                )
                continue
            if attempt < 3:
                time.sleep(3 * attempt)
            else:
                raise
        except Exception as e:
            print(f"[err] {e}")
            if attempt < 3:
                time.sleep(3 * attempt)
            else:
                raise


STYLE_BIBLE = (
    "Art style inspired by the attached reference image's crisp black architectural ink linework, "
    "minimalist 1-bit monochrome halftone/dither sensibility, and quiet graphic elegance — adapted for a "
    "COZY, NOSTALGIC NIGHTTIME SCENE. "
    "Use a stark, high-contrast nocturnal monochrome palette: deep ink-black night shadows (#111216) "
    "and warm off-white/pale-cream highlights (#EAE5D9) with crisp ink outlines and subtle stipple/halftone shading, "
    "PLUS ONLY 1–2 tiny tasteful warm amber-orange or soft red-orange glowing light accents (like a tiny stove flame, "
    "a vending machine glow, or a distant Tokyo Tower red beacon — just as sparingly as the single tiny red flag in the reference). "
    "NO UI bars, NO text, NO borders, NO watermarks, NO numbers, NO floating grid tiles."
)

SCENES = [
    (
        "scene1_station_walk.png",
        [REF_IMAGE],
        (
            f"{STYLE_BIBLE}\n\n"
            "SCENE 1 — WALKING HOME FROM THE TOKYO TRAIN STATION AT NIGHT:\n"
            "Wide 16:9 atmospheric side-angle architectural illustration of a quiet narrow Tokyo residential street at night. "
            "In the upper-left background, an elevated Tokyo commuter train station platform sits against the dark night sky "
            "with a softly lit train gliding along the viaduct and utility poles with tangled overhead power lines. "
            "Along the quiet street, a lonely young Japanese man in a dark wool coat, hands in pockets, carrying a small "
            "white convenience-store plastic bag, walks slowly from left to right toward a modest 3-story concrete Japanese "
            "apartment building (apaato) in the right distance. "
            "Warm pools of light spill from a streetlamp and a lone glowing street-corner vending machine (tiny subtle warm amber accent). "
            "Nostalgic, quiet, cinematic, crisp black ink lines and strong light-vs-shadow contrast."
        ),
    ),
    (
        "scene2_building_stairs.png",
        [REF_IMAGE, OUT_DIR / "scene1_station_walk.png"],
        (
            f"{STYLE_BIBLE}\n\n"
            "SCENE 2 — CLIMBING TO THE 3RD-FLOOR APARTMENT:\n"
            "Wide 16:9 architectural view from about 20 feet across a quiet Tokyo street looking up at a modest 3-story "
            "concrete Japanese apartment building (apaato) at night, matching the exact crisp ink & high-contrast nocturnal "
            "monochrome style of the second image. "
            "The building has exterior metal stairs and open concrete walkways on each floor, air-conditioner outdoor units, "
            "small balconies, and utility wires crossing the foreground. "
            "On the exterior metal staircase heading up to the 3rd floor, the same lonely young Japanese man in his dark coat "
            "carrying his small convenience-store bag climbs steadily under a dim stairwell bulkhead light. "
            "Behind and around the apartment building, dense Tokyo rooftops and distant high-rise buildings twinkle with tiny "
            "lit windows and a single faint red aviation beacon in the night sky. Quiet, nostalgic, crisp architectural detail."
        ),
    ),
    (
        "scene3_arrive_dark.png",
        [REF_IMAGE, OUT_DIR / "scene2_building_stairs.png"],
        (
            f"{STYLE_BIBLE}\n\n"
            "SCENE 3 — STEPPING INTO THE 3RD-FLOOR TOKYO STUDIO APARTMENT (20 FT WIDE ARCHITECTURAL CUTAWAY):\n"
            "Wide 16:9 architectural cross-section / cutaway view taken from approximately 20 feet outside the 3rd-floor "
            "studio apartment, looking straight into the entire compact studio (front wall removed cleanly so we see both the "
            "kitchen and the living/sleeping area framed by the building's 3rd-floor concrete structure, rooftop edge above, "
            "and hints of the 2nd floor below).\n"
            "INTERIOR LAYOUT (keep crisp and clearly readable):\n"
            "- LEFT SIDE (Kitchen): Compact Japanese kitchenette along the left/back-left wall with a tiny stainless sink, "
            "a single-burner gas stove, a small refrigerator, dish rack, hanging frying pan, and electric kettle.\n"
            "- CENTER-RIGHT (Living/Sleeping Area): Sparse, cozy studio living room with wooden floor/tatami mat, a low "
            "wooden chabudai table with a single floor cushion, a small bookshelf, a small retro TV/radio, coat hook on the wall, "
            "and a small genkan entryway door on the far right.\n"
            "- BACK WALL (Open Windows & Tokyo Skyline): Two large wide-open sliding apartment windows with sheer curtains "
            "gently parted, revealing a sweeping view of Tokyo's night cityscape lighting up across the horizon (densely packed "
            "rooftops, lit apartment windows, distant skyscraper silhouettes, and a tiny red-lit Tokyo Tower spire in the distance).\n"
            "MOMENT & LIGHTING: The apartment is very dimly lit — the overhead fluorescent ceiling tube is still OFF, so only "
            "soft silvery-cream city light spills in through the wide-open windows and the slightly open entryway door on the right. "
            "The lonely young man in his dark coat has just stepped inside the doorway holding his convenience-store bag, pausing "
            "as he reaches up toward the hanging pull-cord for the ceiling fluorescent light. Cozy, nostalgic, deeply atmospheric."
        ),
    ),
    (
        "scene4_cooking_prep.png",
        [OUT_DIR / "scene3_arrive_dark.png", REF_IMAGE],
        (
            f"{STYLE_BIBLE}\n\n"
            "SCENE 4 — FLUORESCENT LIGHT ON, STARTING SIMPLE DINNER (EXACT SAME CAMERA & ROOM AS IMAGE 1):\n"
            "CRITICAL CONTINUITY: Keep the EXACT same camera angle (20 feet outside, wide 16:9 architectural cutaway of the "
            "3rd-floor studio apartment), the EXACT same room geometry, kitchen counter, stove, fridge, low wooden table, "
            "bookshelf, wide-open back windows, curtains, and distant Tokyo skyline from the first attached image.\n"
            "ONLY CHANGE THE LIGHTING, CHARACTER POSITION, AND SMALL DETAILS:\n"
            "1. The overhead rectangular fluorescent ceiling light fixture is now SWITCHED ON — casting a dim, moody, nostalgic "
            "pale-cream fluorescent glow downward across the kitchen and living room, leaving soft deep halftone shadows in the room corners.\n"
            "2. The front entry door on the right is now closed, and the man's dark coat hangs neatly on the wall hook.\n"
            "3. Wearing a simple knit sweater, the lonely man now stands at the compact kitchen stove on the left, leaning slightly "
            "forward as he turns on the gas burner (a tiny warm amber-orange gas flame glows beneath a small saucepan) and preps "
            "a simple solo dinner (noodles/green onions next to the open convenience store bag on the counter).\n"
            "4. Through the two wide-open windows on the back wall, Tokyo's night cityscape has lit up even more warmly with "
            "scattered glowing windows and the tiny red tower beacon in the distance."
        ),
    ),
    (
        "scene5_dinner_steam.png",
        [OUT_DIR / "scene4_cooking_prep.png", REF_IMAGE],
        (
            f"{STYLE_BIBLE}\n\n"
            "SCENE 5 — SIMMERING SIMPLE DINNER & TOKYO LIGHTING UP (EXACT SAME CAMERA & ROOM AS IMAGE 1):\n"
            "CRITICAL CONTINUITY: Keep the EXACT same camera angle (20 feet outside, wide 16:9 architectural cutaway of the "
            "3rd-floor studio apartment), the EXACT same room architecture, kitchen, stove, fridge, low wooden table, bookshelf, "
            "hanging coat, wide-open back windows, and distant Tokyo skyline from the first attached image.\n"
            "ONLY CHANGE THE CHARACTER POSE, COOKING ACTION, AND CITY GLOW:\n"
            "1. Under the dim, cozy overhead fluorescent ceiling light, the man stands peacefully at the small kitchen stove on the "
            "left, gently stirring a simmering pot of ramen/soup with wooden chopsticks. The small gas flame glows warm amber-orange "
            "underneath, and delicate curling wisps of steam rise upward into the dim fluorescent light.\n"
            "2. On the low wooden table in the living area on the right, a single ceramic dinner bowl, chopsticks, and a glass of "
            "tea are now set out waiting for him.\n"
            "3. Through the wide-open windows along the back wall, the night city of Tokyo glows richly and peacefully with "
            "sparkling building windows, a distant illuminated elevated train crossing the skyline, and the tiny red tower beacon.\n"
            "Deeply cozy, quiet, nostalgic, crisp ink linework and high-contrast nocturnal tonal separation."
        ),
    ),
]


def main() -> None:
    for filename, refs, prompt in SCENES:
        generate_image(prompt, OUT_DIR / filename, refs)
    print("\nAll 5 scenes generated!")


if __name__ == "__main__":
    main()
