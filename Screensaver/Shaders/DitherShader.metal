#include <metal_stdlib>
using namespace metal;

struct VertexOut {
    float4 position [[position]];
    float2 uv;
};

struct DitherUniforms {
    float4 viewportAndTexture; // xy = viewportSize, zw = textureSize
    float4 windowRect;         // (minX, minY, maxX, maxY) of open windows in cutaway scenes
    float4 panAndZoomA;        // xy = panOffsetA, z = zoomA, w = sceneIndexA
    float4 panAndZoomB;        // xy = panOffsetB, z = zoomB, w = sceneIndexB
    float4 anchors;            // xy = steamAnchor, zw = ceilingFluorescentAnchor
    float4 timing;             // x = time, y = transition (0..1), z = pixelScale, w = flickerBoost
    float4 atmosphere;         // x = rainAmount (0..1), y = timeOfDayShift (-1..+1), z = reserved, w = reserved
    int4   flags;              // x = paletteMode, y = enableAccents, z = enableInkOutlines, w = transitionStyle
};

// Fullscreen triangle (no vertex buffer required)
vertex VertexOut vertex_fullscreen(uint vid [[vertex_id]]) {
    float2 pos[3] = {
        float2(-1.0, -1.0),
        float2( 3.0, -1.0),
        float2(-1.0,  3.0)
    };
    float2 uv[3] = {
        float2(0.0, 1.0),
        float2(2.0, 1.0),
        float2(0.0, -1.0)
    };
    VertexOut out;
    out.position = float4(pos[vid], 0.0, 1.0);
    out.uv = uv[vid];
    return out;
}

// 8x8 Bayer ordered dithering matrix normalized to [0, 1)
static constant float BAYER_8X8[64] = {
     0.0/64.0, 32.0/64.0,  8.0/64.0, 40.0/64.0,  2.0/64.0, 34.0/64.0, 10.0/64.0, 42.0/64.0,
    48.0/64.0, 16.0/64.0, 56.0/64.0, 24.0/64.0, 50.0/64.0, 18.0/64.0, 58.0/64.0, 26.0/64.0,
    12.0/64.0, 44.0/64.0,  4.0/64.0, 36.0/64.0, 14.0/64.0, 46.0/64.0,  6.0/64.0, 38.0/64.0,
    60.0/64.0, 28.0/64.0, 52.0/64.0, 20.0/64.0, 62.0/64.0, 30.0/64.0, 54.0/64.0, 22.0/64.0,
     3.0/64.0, 35.0/64.0, 11.0/64.0, 43.0/64.0,  1.0/64.0, 33.0/64.0,  9.0/64.0, 41.0/64.0,
    51.0/64.0, 19.0/64.0, 59.0/64.0, 27.0/64.0, 49.0/64.0, 17.0/64.0, 57.0/64.0, 25.0/64.0,
    15.0/64.0, 47.0/64.0,  7.0/64.0, 39.0/64.0, 13.0/64.0, 45.0/64.0,  5.0/64.0, 37.0/64.0,
    63.0/64.0, 31.0/64.0, 55.0/64.0, 23.0/64.0, 61.0/64.0, 29.0/64.0, 53.0/64.0, 21.0/64.0
};

static inline float bayer8(int2 p) {
    return BAYER_8X8[((p.y & 7) * 8) + (p.x & 7)];
}

static inline float hash21(float2 p) {
    p = fract(p * float2(234.34, 435.345));
    p += dot(p, p + 34.23);
    return fract(p.x * p.y);
}

static inline float valueNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i + float2(0.0, 0.0));
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static inline float fbm2(float2 p) {
    float v = 0.0;
    v += 0.58 * valueNoise(p);
    v += 0.30 * valueNoise(p * 2.07 + float2(17.1, 9.2));
    v += 0.12 * valueNoise(p * 4.13 + float2(3.7, 21.4));
    return v;
}

static inline float2 aspectFillUV(float2 screenUV, float2 viewportSize, float2 texSize, float2 pan, float zoom) {
    float viewAspect = viewportSize.x / max(viewportSize.y, 1.0);
    float texAspect  = texSize.x / max(texSize.y, 1.0);

    float2 uv = screenUV - 0.5;
    if (viewAspect > texAspect) {
        uv.y *= texAspect / viewAspect;
    } else {
        uv.x *= viewAspect / texAspect;
    }
    uv = uv / max(zoom, 0.5) + 0.5 + pan;
    return clamp(uv, float2(0.001), float2(0.999));
}

static inline float luminance(float3 c) {
    return dot(c, float3(0.299, 0.587, 0.114));
}

// 15-Scene Complete Storyboard:
//  0: Street walk near Tokyo station
//  1: Street walk reaching apartment entrance (pixel-locked to 0)
//  2: Checking mail under fluorescent entrance tube
//  3: Climbing exterior metal stairs to 3rd floor
//  4: Stepping inside dark 3rd-floor studio cutaway
//  5: Fluorescent lights ON, walking toward kitchen (cutaway)
//  6: Cooking simple dinner at stove (cutaway)
//  7: CLOSE-UP #1 — Simmering ramen & chopsticks over flickering amber gas flame
//  8: Walking from kitchen to dining table carrying steaming ramen (cutaway)
//  9: Sitting at low chabudai table enjoying dinner (cutaway)
// 10: Reading paperback book while sipping steaming tea (cutaway)
// 11: Jotting down late-night notes at low table (cutaway)
// 12: CLOSE-UP #2 — Writing vertical Japanese kanji (tategaki) beside steaming teacup
// 13: Standing by open windows gazing over Tokyo with teacup (cutaway)
// 14: Lights OUT — sleeping peacefully on futon bathed in Tokyo skyline light (cutaway)
static inline bool isCutawayScene(int idx) {
    return (idx == 4 || idx == 5 || idx == 6 || (idx >= 8 && idx <= 11) || idx == 13 || idx == 14);
}

static inline bool isLitCutawayScene(int idx) {
    return (idx == 5 || idx == 6 || (idx >= 8 && idx <= 11) || idx == 13);
}

static inline bool hasTVOn(int idx) {
    return (idx >= 9 && idx <= 11) || idx == 13;
}

// Subtle micro-motion UV warp (night breeze billowing open window curtains + stovetop heat shimmer)
static inline float2 applyMicroWarpUV(float2 uv, int sceneIndex, float t) {
    float2 outUV = uv;

    // Gentle Tokyo night breeze rippling the sheer curtains on both sides of the open windows
    if (isCutawayScene(sceneIndex)) {
        bool inLeftCurtain  = (uv.x >= 0.328 && uv.x <= 0.374 && uv.y >= 0.382 && uv.y <= 0.660);
        bool inRightCurtain = (uv.x >= 0.626 && uv.x <= 0.674 && uv.y >= 0.382 && uv.y <= 0.660);
        if (inLeftCurtain || inRightCurtain) {
            float hang = smoothstep(0.385, 0.585, uv.y); // pinned at curtain rod, sways near bottom hem
            float breeze = sin(t * 1.15 + uv.y * 13.0 + (inRightCurtain ? 1.4 : 0.0)) * 0.0022
                         + sin(t * 2.35 + uv.y * 22.0) * 0.0008;
            outUV.x = clamp(outUV.x + breeze * hang, 0.001, 0.999);
        }
    }

    // Tactile rising heat shimmer right above the simmering ramen pot in the cooking close-up
    if (sceneIndex == 7) {
        float2 d = (uv - float2(0.505, 0.36)) * float2(3.6, 4.2);
        float heatMask = exp(-dot(d, d));
        if (heatMask > 0.05) {
            float shimmer = sin(uv.y * 55.0 + t * 5.2) * cos(uv.x * 38.0 - t * 3.1) * 0.0016;
            outUV.x = clamp(outUV.x + shimmer * heatMask, 0.001, 0.999);
        }
    }

    return outUV;
}

static inline float3 addSteamPlume(
    float3 col,
    float2 uv,
    float2 anchor,
    float t,
    float strength,
    float maxHeight,
    float baseWidth,
    float topWidth
) {
    float dy = anchor.y - uv.y;
    if (dy > -0.005 && dy < maxHeight) {
        float sway = sin(dy * 34.0 - t * 2.1) * (baseWidth * 0.65)
                   + sin(dy * 19.0 - t * 1.3) * (baseWidth * 0.35);
        float dx = uv.x - (anchor.x + sway);
        float width = mix(baseWidth, topWidth, clamp(dy / maxHeight, 0.0, 1.0));
        float plumeMask = exp(-pow(dx / width, 2.0));
        float vertEnv = smoothstep(-0.005, maxHeight * 0.13, dy) * smoothstep(maxHeight, maxHeight * 0.28, dy);

        float2 noiseCoord = float2((uv.x - anchor.x) / max(baseWidth, 0.01) * 0.55, dy * 22.0 + t * 1.35);
        float n = fbm2(noiseCoord);
        float wisp = smoothstep(0.36, 0.78, n) * plumeMask * vertEnv * strength;
        col = clamp(col + float3(wisp * 0.98, wisp * 0.96, wisp * 0.90), 0.0, 1.0);
    }
    return col;
}

// Delicate 1-bit diagonal Tokyo drizzle strictly outside the apartment walls & outside open windows
static inline float computeTokyoRain(float2 uv, int sceneIndex, float4 windowRect, float t, float amount) {
    if (amount <= 0.01) return 0.0;
    // Never rain inside close-ups
    if (sceneIndex == 7 || sceneIndex == 12) return 0.0;

    float mask = 1.0;
    if (sceneIndex == 2) {
        // Keep sheltered concrete mailbox entrance alcove dry
        bool inAlcove = (uv.x > 0.375 && uv.x < 0.615 && uv.y > 0.395 && uv.y < 0.850);
        if (inAlcove) return 0.0;
    } else if (isCutawayScene(sceneIndex)) {
        bool inWindow = (uv.x >= windowRect.x && uv.x <= windowRect.z &&
                         uv.y >= windowRect.y && uv.y <= windowRect.w);
        bool outsideBuilding = (uv.x < 0.102 || uv.x > 0.898 || uv.y < 0.135);
        if (!inWindow && !outsideBuilding) return 0.0;
        mask = inWindow ? 0.65 : 0.95;
    }

    // Two parallax diagonal rain layers (slow, gentle late-night Tokyo drizzle)
    float rain = 0.0;
    for (int layer = 0; layer < 2; layer++) {
        float scaleX = (layer == 0) ? 165.0 : 240.0;
        float scaleY = (layer == 0) ? 14.0  : 20.0;
        float speed  = (layer == 0) ? 1.15  : 0.78;
        float slant  = (layer == 0) ? 0.14  : 0.11;

        float2 p = float2((uv.x + uv.y * slant) * scaleX, (uv.y - t * speed) * scaleY);
        float2 cell = floor(p);
        float2 f = fract(p);
        float h = hash21(cell + float2(float(layer) * 31.7, 0.0));
        if (h > (layer == 0 ? 0.915 : 0.935)) {
            float xDist = abs(f.x - fract(h * 17.3));
            float streak = smoothstep(0.24, 0.0, xDist) * smoothstep(0.0, 0.25, f.y) * smoothstep(1.0, 0.55, f.y);
            rain += streak * (layer == 0 ? 0.38 : 0.26);
        }
    }
    return clamp(rain * mask * amount, 0.0, 0.45);
}

static inline float3 applyLivingAtmosphere(
    float3 rgb,
    float2 uv,
    int sceneIndex,
    constant DitherUniforms &u
) {
    float t = u.timing.x;
    float2 steamAnchor = u.anchors.xy;
    float2 ceilFluor = u.anchors.zw;
    float flickerBoost = u.timing.w;
    float rainAmount = u.atmosphere.x;
    float3 col = rgb;
    float luma = luminance(col);

    // 1) Exterior street & stairs (scenes 0, 1, 3)
    if (sceneIndex == 0 || sceneIndex == 1 || sceneIndex == 3) {
        if (uv.y < 0.55 && luma > 0.40) {
            float2 cell = floor(uv * float2(180.0, 100.0));
            float h = hash21(cell);
            if (h > 0.70) {
                float tw = 0.88 + 0.18 * sin(t * (0.9 + h * 1.8) + h * 40.0);
                col *= tw;
            }
        }
        // Blinking red railway signal on viaduct in street scenes (0 & 1)
        if (sceneIndex == 0 || sceneIndex == 1) {
            float2 dSig = (uv - float2(0.458, 0.412)) * float2(1.0, 0.56);
            if (length(dSig) < 0.018) {
                float blink = 0.45 + 0.65 * smoothstep(-0.1, 0.35, sin(t * 2.8));
                col *= blink;
            }
        }
        float warmMask = clamp((col.r - max(col.g, col.b)) * 3.0, 0.0, 1.0);
        if (warmMask > 0.1) {
            col *= (0.95 + 0.08 * sin(t * 2.1 + uv.x * 8.0));
        }
        float rain = computeTokyoRain(uv, sceneIndex, u.windowRect, t, rainAmount);
        col = clamp(col + float3(rain), 0.0, 1.0);
        return col;
    }

    // 2) Ground-floor entrance checking mail under overhead fluorescent tube (scene 2)
    if (sceneIndex == 2) {
        float2 dTube = (uv - float2(0.515, 0.445)) * float2(1.05, 1.35);
        float cone = exp(-dot(dTube, dTube) * 4.2);
        float slowBreath = 0.022 * sin(t * 1.6) + 0.012 * sin(t * 4.3);
        float rareWindow = smoothstep(0.95, 1.0, sin(t * 0.55 + 2.3));
        float stutter = rareWindow * (hash21(float2(floor(t * 24.0), 5.0)) - 0.5) * 0.18;
        col = clamp(col * (1.0 + (0.065 + slowBreath + stutter) * cone) + float3(0.020, 0.025, 0.022) * cone, 0.0, 1.0);
        float rain = computeTokyoRain(uv, sceneIndex, u.windowRect, t, rainAmount);
        col = clamp(col + float3(rain), 0.0, 1.0);
        return col;
    }

    // 3) CLOSE-UP #1 — Cooking simmering ramen over gas flame (scene 7)
    if (sceneIndex == 7) {
        float2 dBar = (uv - float2(0.34, 0.12)) * float2(1.3, 1.8);
        float barCone = exp(-dot(dBar, dBar) * 3.0);
        float hum = 0.016 * sin(t * 1.9) + 0.008 * sin(t * 4.7);
        col = clamp(col * (1.0 + (0.04 + hum) * barCone), 0.0, 1.0);

        float2 dFlame = (uv - float2(0.505, 0.755)) * float2(1.4, 2.2);
        float flameDist = length(dFlame);
        if (flameDist < 0.16) {
            float fFlicker = 0.88 + 0.22 * sin(t * 12.5 + sin(t * 5.7) * 1.8);
            float glow = exp(-flameDist * flameDist * 85.0) * 0.28;
            col = clamp(col + float3(glow * 1.20, glow * 0.54, glow * 0.16) * fFlicker, 0.0, 1.0);
        }

        col = addSteamPlume(col, uv, float2(0.510, 0.455), t, 0.30, 0.40, 0.065, 0.135);
        return col;
    }

    // 4) CLOSE-UP #2 — Writing vertical Japanese kanji beside steaming teacup (scene 12)
    if (sceneIndex == 12) {
        float2 dLamp = (uv - float2(0.48, 0.45)) * float2(0.85, 1.0);
        float lampCone = exp(-dot(dLamp, dLamp) * 2.2);
        float slowBreath = 0.015 * sin(t * 1.15) + 0.007 * sin(t * 2.9);
        col = clamp(col * (1.0 + (0.04 + slowBreath) * lampCone), 0.0, 1.0);

        col = addSteamPlume(col, uv, float2(0.672, 0.175), t * 0.85, 0.26, 0.19, 0.028, 0.062);
        return col;
    }

    // 5) 20ft Apartment Cutaway Scenes (4, 5, 6, 8, 9, 10, 11, 13, 14)
    if (isCutawayScene(sceneIndex)) {
        bool inWindow = (uv.x >= u.windowRect.x && uv.x <= u.windowRect.z &&
                         uv.y >= u.windowRect.y && uv.y <= u.windowRect.w);

        if (inWindow) {
            if (luma > 0.24) {
                col = clamp(col * 1.14 + float3(0.03), 0.0, 1.0);
            }
            float2 cityCell = floor(uv * float2(220.0, 130.0));
            float h = hash21(cityCell);
            if (luma > 0.25 && h > 0.62) {
                float pulse = 0.82 + 0.30 * sin(t * (0.7 + h * 1.6) + h * 62.0);
                col *= pulse;
            }
            float redAccent = col.r - max(col.g, col.b);
            if (redAccent > 0.14 && col.r > 0.30) {
                float blink = 0.60 + 0.45 * smoothstep(-0.2, 0.6, sin(t * 2.4));
                col *= blink;
            }
            float winH = max(u.windowRect.w - u.windowRect.y, 0.01);
            float winRelY = (uv.y - u.windowRect.y) / winH;
            float trainBand = exp(-pow((winRelY - 0.76) / 0.022, 2.0));
            if (trainBand > 0.15 && luma < 0.48) {
                float cycle = fract(t * 0.045);
                float trainCenterX = mix(u.windowRect.x - 0.12, u.windowRect.z + 0.12, cycle);
                float dx = uv.x - trainCenterX;
                if (abs(dx) < 0.065) {
                    float cars = smoothstep(0.35, 0.75, sin(dx * 340.0));
                    float env = smoothstep(0.065, 0.045, abs(dx));
                    col += float3(0.36, 0.35, 0.32) * trainBand * cars * env;
                }
            }
        }

        // Subtle late-night CRT TV broadcast flicker on the small retro TV (scenes 8, 9, 10, 11, 13)
        if (hasTVOn(sceneIndex)) {
            bool inTVScreen = (uv.x >= 0.695 && uv.x <= 0.733 && uv.y >= 0.620 && uv.y <= 0.665);
            float tvTick = floor(t * 6.0);
            float tvPulse = 0.88 + 0.22 * hash21(float2(tvTick, 19.0)) + 0.08 * sin(t * 11.3);
            if (inTVScreen) {
                float scan = 0.92 + 0.08 * sin((uv.y - t * 0.35) * 420.0);
                col = clamp(col * tvPulse * scan + float3(0.06) * tvPulse, 0.0, 1.0);
            } else {
                // Tiny soft glow cast on the TV stand & wall beside the CRT screen
                float2 dTV = (uv - float2(0.714, 0.642)) * float2(1.0, 0.7);
                float tvSpill = exp(-dot(dTV, dTV) * 180.0) * 0.06 * tvPulse;
                col = clamp(col + float3(tvSpill), 0.0, 1.0);
            }
        }

        // Rich nostalgic fluorescent lighting inside the lit studio (scenes 5, 6, 8, 9, 10, 11, 13)
        if (isLitCutawayScene(sceneIndex)) {
            bool inInterior = (uv.x > 0.125 && uv.x < 0.875 && uv.y > 0.195 && uv.y < 0.875);
            if (inInterior && !inWindow) {
                float2 dCeil = (uv - ceilFluor) * float2(0.80, 1.25);
                float ceilCone = exp(-dot(dCeil, dCeil) * 2.8);

                float2 dKitchen = (uv - float2(0.205, 0.435)) * float2(2.3, 2.1);
                float kitchenBar = exp(-dot(dKitchen, dKitchen) * 3.4);

                float fluorField = clamp(ceilCone * 0.95 + kitchenBar * 0.75, 0.0, 1.0);

                float slowBreath = 0.018 * sin(t * 1.4) + 0.010 * sin(t * 3.9);
                float rareWindow = smoothstep(0.955, 1.0, sin(t * 0.47 + 1.1));
                float stutter = rareWindow * (hash21(float2(floor(t * 24.0), 3.0)) - 0.5) * 0.17;
                float startFlicker = flickerBoost * (hash21(float2(floor(t * 30.0), 7.0)) > 0.42 ? 0.30 : -0.28);

                float lift = 0.085 * fluorField;
                float modAmount = (slowBreath + stutter + startFlicker) * (0.35 + 0.65 * fluorField);
                col = clamp(col * (1.0 + lift + modAmount) + float3(0.026, 0.032, 0.028) * fluorField, 0.0, 1.0);
            }
        }

        // Warm flickering gas stove glow in wide cooking scene (scene 6)
        if (sceneIndex == 6) {
            float2 dFlame = (uv - (steamAnchor + float2(0.0, 0.026))) * float2(1.8, 1.0);
            float flameDist = length(dFlame);
            if (flameDist < 0.055) {
                float fFlicker = 0.90 + 0.16 * sin(t * 11.0 + sin(t * 5.3));
                float glow = exp(-flameDist * flameDist * 850.0) * 0.24;
                col += float3(glow * 1.18, glow * 0.50, glow * 0.16) * fFlicker;
            }
        }

        // Rising pixel steam wisps (6=stove pot, 8=carried bowl, 9=table ramen, 10=sipping tea, 11=table teacup, 13=window teacup)
        if (sceneIndex == 6 || (sceneIndex >= 8 && sceneIndex <= 11) || sceneIndex == 13) {
            bool isTea = (sceneIndex == 10 || sceneIndex == 11 || sceneIndex == 13);
            float steamStrength = isTea ? 0.22 : ((sceneIndex == 8) ? 0.26 : 0.30);
            float maxHeight     = (sceneIndex == 6) ? 0.18 : (isTea ? 0.11 : 0.14);
            float baseW         = isTea ? 0.010 : 0.014;
            float topW          = isTea ? 0.028 : 0.040;
            col = addSteamPlume(col, uv, steamAnchor, t, steamStrength, maxHeight, baseW, topW);
        }

        // Exterior-only Tokyo drizzle (outside apartment walls & visible through open windows)
        float rain = computeTokyoRain(uv, sceneIndex, u.windowRect, t, rainAmount);
        col = clamp(col + float3(rain), 0.0, 1.0);
    }

    return col;
}

static inline void getPalette(
    int mode,
    float todShift,
    thread float3 &darkCol,
    thread float3 &litCol,
    thread float3 &accentCol,
    thread float3 &warmLightCol
) {
    if (mode == 1) {
        // Paper & Ink (classic screenshot light style)
        darkCol      = float3(0.075, 0.075, 0.082);
        litCol       = float3(0.945, 0.929, 0.894);
        accentCol    = float3(0.790, 0.235, 0.195);
        warmLightCol = litCol;
    } else if (mode == 2) {
        // Warm Amber Retro CRT
        darkCol      = float3(0.070, 0.052, 0.038);
        litCol       = float3(0.945, 0.768, 0.475);
        accentCol    = float3(0.990, 0.420, 0.210);
        warmLightCol = float3(0.980, 0.835, 0.540);
    } else if (mode == 3) {
        // Cool Fluorescent Mint
        darkCol      = float3(0.052, 0.076, 0.080);
        litCol       = float3(0.835, 0.940, 0.905);
        accentCol    = float3(0.940, 0.460, 0.310);
        warmLightCol = float3(0.910, 0.935, 0.815);
    } else {
        // Default (0): Cinematic Movie Night with optional live time-of-day warmth modulation
        darkCol      = float3(0.060, 0.062, 0.076);
        litCol       = float3(0.948, 0.886, 0.695);
        accentCol    = float3(0.935, 0.415, 0.240);
        warmLightCol = float3(0.968, 0.825, 0.465);

        if (todShift < -0.01) {
            // Late midnight (23:00–05:00): deeper indigo-charcoal night sky & crisp ivory-yellow lamp contrast
            float k = clamp(-todShift, 0.0, 1.0);
            darkCol = mix(darkCol, float3(0.042, 0.052, 0.092), k);
            litCol  = mix(litCol,  float3(0.922, 0.876, 0.725), k * 0.55);
        } else if (todShift > 0.01) {
            // Golden early evening dusk (17:00–20:00): warmer sunset-gold movie highlights
            float k = clamp(todShift, 0.0, 1.0);
            darkCol      = mix(darkCol,      float3(0.078, 0.060, 0.064), k * 0.65);
            litCol       = mix(litCol,       float3(0.968, 0.865, 0.635), k * 0.65);
            warmLightCol = mix(warmLightCol, float3(0.985, 0.795, 0.410), k * 0.75);
        }
    }
}

fragment float4 fragment_dither(
    VertexOut in [[stage_in]],
    texture2d<float> texA [[texture(0)]],
    texture2d<float> texB [[texture(1)]],
    constant DitherUniforms &u [[buffer(0)]]
) {
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);

    float2 viewportSize      = max(u.viewportAndTexture.xy, float2(1.0));
    float2 textureSize       = max(u.viewportAndTexture.zw, float2(1.0));
    float  t                 = u.timing.x;
    float  transition        = clamp(u.timing.y, 0.0, 1.0);
    float  scale             = max(u.timing.z, 1.0);
    int    sceneIndexA       = int(round(u.panAndZoomA.w));
    int    sceneIndexB       = int(round(u.panAndZoomB.w));
    int    paletteMode       = u.flags.x;
    int    enableAccents     = u.flags.y;
    int    enableInkOutlines = u.flags.z;
    int    transitionStyle   = u.flags.w;

    int2 vCoord = int2(floor(in.position.xy / scale));
    float2 quantizedScreenUV = ((float2(vCoord) + 0.5) * scale) / viewportSize;
    float bayer = bayer8(vCoord);

    float dipDarken = 1.0;
    bool useB = false;

    if (transition > 0.001) {
        if (transitionStyle == 1) {
            if (transition < 0.5) {
                useB = false;
                float f = transition * 2.0;
                dipDarken = 1.0 - (f * f * (3.0 - 2.0 * f));
            } else {
                useB = true;
                float f = (transition - 0.5) * 2.0;
                dipDarken = f * f * (3.0 - 2.0 * f);
            }
        } else {
            useB = (bayer < transition);
        }
    }

    float2 rawUVA = aspectFillUV(quantizedScreenUV, viewportSize, textureSize, u.panAndZoomA.xy, u.panAndZoomA.z);
    float2 rawUVB = aspectFillUV(quantizedScreenUV, viewportSize, textureSize, u.panAndZoomB.xy, u.panAndZoomB.z);
    float2 uvA = applyMicroWarpUV(rawUVA, sceneIndexA, t);
    float2 uvB = applyMicroWarpUV(rawUVB, sceneIndexB, t);

    float3 rgb;
    float3 baseRGB; // raw artwork before atmosphere, used for ink edge detection
    int activeScene;
    float2 activeUV;

    if (transition > 0.001 && transitionStyle == 0) {
        float3 rawA = texA.sample(s, uvA).rgb;
        float3 rawB = texB.sample(s, uvB).rgb;
        baseRGB = mix(rawA, rawB, transition);
        float3 colA = applyLivingAtmosphere(rawA, uvA, sceneIndexA, u);
        float3 colB = applyLivingAtmosphere(rawB, uvB, sceneIndexB, u);
        rgb = mix(colA, colB, transition);
        activeScene = (transition < 0.5) ? sceneIndexA : sceneIndexB;
        activeUV = (transition < 0.5) ? uvA : uvB;
    } else {
        activeScene = useB ? sceneIndexB : sceneIndexA;
        activeUV = useB ? uvB : uvA;
        baseRGB = useB ? texB.sample(s, uvB).rgb : texA.sample(s, uvA).rgb;
        rgb = applyLivingAtmosphere(baseRGB, activeUV, activeScene, u);
    }

    // Optional crisp architectural/penwork ink edge detection
    float inkEdge = 0.0;
    if (enableInkOutlines != 0) {
        float2 stepUV = (scale / viewportSize) * 1.15;
        float3 cR, cD;
        if (transition > 0.001 && transitionStyle == 0) {
            cR = mix(texA.sample(s, uvA + float2(stepUV.x, 0.0)).rgb, texB.sample(s, uvB + float2(stepUV.x, 0.0)).rgb, transition);
            cD = mix(texA.sample(s, uvA + float2(0.0, stepUV.y)).rgb, texB.sample(s, uvB + float2(0.0, stepUV.y)).rgb, transition);
        } else {
            cR = useB ? texB.sample(s, uvB + float2(stepUV.x, 0.0)).rgb : texA.sample(s, uvA + float2(stepUV.x, 0.0)).rgb;
            cD = useB ? texB.sample(s, uvB + float2(0.0, stepUV.y)).rgb : texA.sample(s, uvA + float2(0.0, stepUV.y)).rgb;
        }
        // Compare raw artwork to raw neighbours so lighting, steam & rain never read as "edges"
        float lC = luminance(baseRGB);
        float grad = abs(lC - luminance(cR)) + abs(lC - luminance(cD));
        float edgeStrength = (activeScene == 12) ? 0.36 : ((activeScene == 7) ? 0.18 : 0.24);
        inkEdge = smoothstep(0.11, 0.38, grad) * edgeStrength;
    }

    float luma = luminance(rgb);
    if (paletteMode == 1) {
        luma = clamp(smoothstep(0.085, 0.90, pow(luma, 0.84)), 0.0, 1.0);
    } else {
        luma = clamp(smoothstep(0.095, 0.92, pow(luma, 0.94)), 0.0, 1.0);
    }
    luma = clamp((luma - inkEdge) * dipDarken, 0.0, 1.0);

    float3 darkCol, litCol, accentCol, warmLightCol;
    getPalette(paletteMode, u.atmosphere.y, darkCol, litCol, accentCol, warmLightCol);

    // Cinematic yellowish movie-lamp warmth concentrated around lamps, flames & bright interior pools
    float lampGlow = 0.0;
    if (paletteMode == 0) {
        if (activeScene == 2) {
            float2 d = (activeUV - float2(0.515, 0.445)) * float2(1.0, 1.3);
            lampGlow = exp(-dot(d, d) * 3.8);
        } else if (isLitCutawayScene(activeScene)) {
            float2 dC = (activeUV - u.anchors.zw) * float2(0.82, 1.25);
            float2 dK = (activeUV - float2(0.205, 0.435)) * float2(2.2, 2.0);
            lampGlow = clamp(exp(-dot(dC, dC) * 2.6) + exp(-dot(dK, dK) * 3.2) * 0.85, 0.0, 1.0);
        } else if (activeScene == 0 || activeScene == 1) {
            float2 dS = (activeUV - float2(0.335, 0.560)) * float2(2.0, 1.2);
            float2 dD = (activeUV - float2(0.695, 0.760)) * float2(2.5, 2.0);
            lampGlow = clamp(exp(-dot(dS, dS) * 4.5) + exp(-dot(dD, dD) * 5.0) * 0.85, 0.0, 1.0);
        } else if (activeScene == 3) {
            float2 dB = (activeUV - float2(0.335, 0.490)) * float2(2.2, 1.8);
            lampGlow = exp(-dot(dB, dB) * 5.0);
        } else if (activeScene == 7) {
            float2 dBar = (activeUV - float2(0.35, 0.15)) * float2(1.1, 1.4);
            float2 dPot = (activeUV - float2(0.50, 0.65)) * float2(1.3, 1.3);
            lampGlow = clamp(exp(-dot(dBar, dBar) * 2.5) + exp(-dot(dPot, dPot) * 3.0) * 0.85, 0.0, 1.0);
        } else if (activeScene == 12) {
            float2 dN = (activeUV - float2(0.49, 0.48)) * float2(0.85, 1.0);
            lampGlow = exp(-dot(dN, dN) * 2.2);
        }
        lampGlow = clamp(lampGlow * 0.78 + smoothstep(0.66, 0.96, luma) * 0.42, 0.0, 1.0);
    }
    float3 activeLitCol = mix(litCol, warmLightCol, lampGlow);

    float warmChroma = (rgb.r - max(rgb.g, rgb.b)) * dipDarken;
    bool isAccent = (enableAccents != 0) && (warmChroma > 0.14) && (rgb.r * dipDarken > 0.30);

    float threshold = (bayer * 64.0 + 0.5) / 64.0;

    float3 finalCol;
    if (isAccent) {
        float accentStrength = clamp(warmChroma * 2.4 + (rgb.r * dipDarken) * 0.45, 0.0, 1.0);
        if (rgb.r > 0.88 && rgb.g > 0.62 && luma > threshold) {
            finalCol = activeLitCol;
        } else {
            finalCol = (accentStrength > threshold) ? accentCol : darkCol;
        }
    } else {
        finalCol = (luma > threshold) ? activeLitCol : darkCol;
    }

    return float4(finalCol, 1.0);
}
