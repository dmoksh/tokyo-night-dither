# Tokyo Night Dither

A lightweight native macOS screensaver (`TokyoNightDither.saver`) and standalone preview app (`TokyoNightPreview.app`) that renders a 15-scene nocturnal Tokyo story at 24 fps through a single fullscreen Metal fragment shader (`8×8` Bayer 1-bit ordered dithering, rising steam, drifting skyline trains, curtain breeze, CRT glow, and optional slow rain).

**Universal Binary (`arm64` + `x86_64`)** for Apple Silicon and Intel Macs running macOS 13 Ventura or later.

![Tokyo Night Dither - Paper & Ink 1-bit Cutaway](docs/images/stage_her_paper.png)

## Quick Install (macOS 13+)

### Option 1: One-Line Terminal Install (Recommended)

Downloads the latest Universal Binary release, installs it into `~/Library/Screen Savers/`, clears the macOS browser quarantine flag (no paid Apple Developer notarization needed), and opens **System Settings → Screen Saver**:

```bash
curl -fsSL https://dmoksh.github.io/tokyo-night-dither/install.sh | bash
```

### Option 2: Manual Install

1. Download **`TokyoNightDither.saver.zip`** from the [latest GitHub Release](https://github.com/dmoksh/tokyo-night-dither/releases/latest).
2. Unzip it and move `TokyoNightDither.saver` into `~/Library/Screen Savers/` (if you double-click and macOS shows *"Not Opened"*, click **Done**, not Move to Trash).
3. Because this free open-source build is ad-hoc signed rather than notarized with a paid Apple Developer account, run this once to clear quarantine:
   ```bash
   /usr/bin/xattr -dr com.apple.quarantine ~/Library/Screen\ Savers/TokyoNightDither.saver
   ```
   *(Or open **System Settings → Privacy & Security** and click **Open Anyway**.)*
4. Select **System Settings → Screen Saver → Other → Tokyo Night Dither** and click **Options…** to customize.

## Showcase

![Checking mail with sleeping black cat on the curb](docs/images/story_2_mailbox.png)

## 15-Scene Story Sequence (Her & His Editions)

Both **Solo Woman (Her)** — cream trench coat, warm rust-red knit scarf, bright cream cable-knit cardigan, and dark pleated midi skirt — and **Solo Man (His)** — dark wool coat and dark knit sweater — include a complete 15-frame pixel-locked evening:

1. **Station Walk** — Walking past the glowing vending machine and a weathered stone Totoro beneath an elevated Tokyo commuter viaduct.
2. **Reaching Home** *(pixel-locked)* — Advancing down the quiet residential street toward the glowing *apaato* entrance.
3. **Checking Mail** — Pausing under the alcove fluorescent tube while a black cat sleeps curled up on the curb beside a tiny Totoro near the bicycle.
4. **3rd Floor Stairs** — Climbing the exterior metal switchback staircase under a warm stairwell lamp with Tokyo Tower blinking in the distance.
5. **Home in the Dark** *(20 ft cutaway)* — Stepping inside the dimly lit 3rd-floor studio and reaching for the ceiling fluorescent pull-cord.
6. **Lights On** *(pixel-locked)* — Ceiling and under-cabinet fluorescent lights flicker on; coat & scarf hung on the wall hook, envelope on the low table.
7. **Simple Dinner** *(pixel-locked)* — Stirring a simmering ramen pot over a warm gas flame.
8. **Simmering Ramen** *(close-up)* — Lifting steaming noodles, soft egg, and green onions with chopsticks over the flickering flame.
9. **To the Table** *(pixel-locked)* — Carrying the steaming ramen bowl across the tatami to the low *chabudai* table.
10. **Quiet Dinner** *(pixel-locked)* — Enjoying ramen on the floor cushion as the CRT TV flickers softly and Tokyo glows outside.
11. **Book & Tea** *(pixel-locked)* — Dinner cleared; reading a paperback book while sipping steaming Japanese tea.
12. **Evening Notes** *(pixel-locked)* — Leaning over the low table writing late-night notes beside the book and teacup.
13. **Vertical Kanji** *(close-up)* — Writing vertical *tategaki* columns with a fountain pen next to a steaming teacup and carved Totoro desk paperweight.
14. **Midnight Window** *(pixel-locked)* — Standing by the open windows with a final cup of tea overlooking Tokyo Tower.
15. **Lights Out** *(pixel-locked)* — Futon laid out on the tatami, lights and TV off, city skyline glowing quietly outside.

## Options & Defaults

Open **System Settings → Screen Saver → Tokyo Night Dither → Options…**:

| Setting | Default | Choices |
|---------|---------|---------|
| **Character** | Solo Woman (Her) | Solo Woman, Solo Man, Alternate Each Loop |
| **Palette** | Paper & Ink (B&W) | Paper & Ink, Cinematic Movie Night, Warm Amber CRT, Cool Fluorescent Mint |
| **Pixel Size** | Fine (2 px) | Fine (2 px), Classic (3 px), Chunky (4 px) |
| **Tokyo Drizzle** | Off | Gentle diagonal exterior rain outside walls & open windows |
| **Spot Accents** | On | Preserves warm red-orange highlights (scarf, stove flame, vending machine, Tokyo Tower beacon) |
| **Ink Outlines** | On | Subtle architectural & kanji ink edge enhancement |
| **Retro Clock Bar** | Off | Minimalist monospace top bar showing time, date, and scene |
| **Contemplative Pace** | Off | Extra-slow 65% scene pacing |

## Build From Source

Requires Xcode Command Line Tools on macOS:

```bash
# Build Universal Binary (arm64 + x86_64) .saver, .app, and release .zip files
./scripts/build.sh

# Install into ~/Library/Screen Savers/
./scripts/install.sh

# Interactive Preview App (Space: next scene, 1-4: palettes, C: Her/His, R: rain, T: clock, O: options, F: fullscreen)
open build/TokyoNightPreview.app
```

## Efficiency

- Runs at a retro **24 fps** cadence via a single fullscreen Metal fragment shader pass rendered directly at the virtual 1-bit pixel grid (nearest-neighbor upscaled by CoreAnimation — zero video decoding overhead).
