import Cocoa
import Metal
import MetalKit
import Foundation

struct DitherUniforms {
    var viewportAndTexture: SIMD4<Float>
    var windowRect: SIMD4<Float>
    var panAndZoomA: SIMD4<Float>
    var panAndZoomB: SIMD4<Float>
    var anchors: SIMD4<Float>
    var timing: SIMD4<Float>
    var atmosphere: SIMD4<Float>
    var flags: SIMD4<Int32>
}

struct ReelBeat {
    let sceneA: Int
    let sceneB: Int
    let duration: Double
    let transitionDuration: Double
    let transitionStyle: Int32 // 0 = pixel-locked dissolve, 1 = Bayer dip-to-ink
    let startPan: SIMD2<Float>
    let endPan: SIMD2<Float>
    let startZoom: Float
    let endZoom: Float
    let palette: Int32
    let rain: Float
    let flicker: Bool
    let trailingFlicker: Bool
}

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath)
let rawPath = root.appendingPathComponent("build/reel_raw.bgra")

guard let device = MTLCreateSystemDefaultDevice(),
      let queue = device.makeCommandQueue() else {
    fputs("No Metal device available\n", stderr)
    exit(1)
}

let shaderSrc = try String(contentsOf: root.appendingPathComponent("Screensaver/Shaders/DitherShader.metal"), encoding: .utf8)
let library = try device.makeLibrary(source: shaderSrc, options: nil)
let desc = MTLRenderPipelineDescriptor()
desc.vertexFunction = library.makeFunction(name: "vertex_fullscreen")
desc.fragmentFunction = library.makeFunction(name: "fragment_dither")
desc.colorAttachments[0].pixelFormat = .bgra8Unorm
let pipeline = try device.makeRenderPipelineState(descriptor: desc)

let loader = MTKTextureLoader(device: device)
let texOpts: [MTKTextureLoader.Option: Any] = [.SRGB: false]

var textures: [MTLTexture] = []
for i in 0..<15 {
    let url = root.appendingPathComponent("assets/scenes/woman/scene_\(i).jpg")
    textures.append(try loader.newTexture(URL: url, options: texOpts))
}

let width = 1280
let height = 720
let fps = 24

let targetDesc = MTLTextureDescriptor.texture2DDescriptor(
    pixelFormat: .bgra8Unorm,
    width: width,
    height: height,
    mipmapped: false
)
targetDesc.usage = [.renderTarget, .shaderRead]
targetDesc.storageMode = .shared
guard let target = device.makeTexture(descriptor: targetDesc) else { exit(1) }

func steamPos(for scene: Int) -> SIMD2<Float> {
    switch scene {
    case 6:  return SIMD2<Float>(0.283, 0.566)
    case 8:  return SIMD2<Float>(0.396, 0.560)
    case 9:  return SIMD2<Float>(0.478, 0.685)
    case 10: return SIMD2<Float>(0.454, 0.648)
    case 11: return SIMD2<Float>(0.498, 0.692)
    case 13: return SIMD2<Float>(0.458, 0.518)
    default: return SIMD2<Float>(0.283, 0.566)
    }
}

// 20.0-second seamless showcase reel (480 frames @ 24fps):
// Station walk -> Mailbox & sleeping cat -> Dark studio -> Fluorescent flicker ON -> Cooking ->
// Ramen close-up -> Vertical kanji close-up -> Midnight window w/ gentle drizzle + 4-palette flip -> loop!
let beats: [ReelBeat] = [
    // 0.0 - 2.6s: Station walk (pixel-locked 0 -> 1)
    ReelBeat(sceneA: 0, sceneB: 1, duration: 2.6, transitionDuration: 0.75, transitionStyle: 0,
             startPan: SIMD2(-0.014, 0.002), endPan: SIMD2(0.008, -0.001), startZoom: 1.035, endZoom: 1.045,
             palette: 1, rain: 0.0, flicker: false, trailingFlicker: false),
    // 2.6 - 3.6s: Arrive at entrance -> dip-to-ink to mailbox
    ReelBeat(sceneA: 1, sceneB: 2, duration: 1.1, transitionDuration: 0.65, transitionStyle: 1,
             startPan: SIMD2(0.008, -0.001), endPan: SIMD2(0.014, -0.002), startZoom: 1.045, endZoom: 1.050,
             palette: 1, rain: 0.0, flicker: false, trailingFlicker: false),
    // 3.7 - 5.9s: Checking mail w/ sleeping cat -> dip-to-ink to dark studio
    ReelBeat(sceneA: 2, sceneB: 4, duration: 2.2, transitionDuration: 0.65, transitionStyle: 1,
             startPan: SIMD2(-0.005, 0.003), endPan: SIMD2(0.005, -0.003), startZoom: 1.022, endZoom: 1.032,
             palette: 1, rain: 0.0, flicker: false, trailingFlicker: false),
    // 5.9 - 7.4s: Home in the dark -> fluorescent lights flicker ON (pixel-locked 4 -> 5)
    ReelBeat(sceneA: 4, sceneB: 5, duration: 1.5, transitionDuration: 0.60, transitionStyle: 0,
             startPan: SIMD2(0, 0), endPan: SIMD2(0, 0), startZoom: 1.004, endZoom: 1.006,
             palette: 1, rain: 0.0, flicker: true, trailingFlicker: false),
    // 7.4 - 8.7s: Lights on -> walks to stove (pixel-locked 5 -> 6)
    ReelBeat(sceneA: 5, sceneB: 6, duration: 1.3, transitionDuration: 0.60, transitionStyle: 0,
             startPan: SIMD2(0, 0), endPan: SIMD2(0, 0), startZoom: 1.006, endZoom: 1.008,
             palette: 1, rain: 0.0, flicker: false, trailingFlicker: true),
    // 8.7 - 10.6s: Cooking ramen cutaway -> dip-to-ink to ramen close-up
    ReelBeat(sceneA: 6, sceneB: 7, duration: 1.9, transitionDuration: 0.65, transitionStyle: 1,
             startPan: SIMD2(0, 0), endPan: SIMD2(0, 0), startZoom: 1.008, endZoom: 1.012,
             palette: 1, rain: 0.0, flicker: false, trailingFlicker: false),
    // 10.6 - 12.8s: Simmering ramen close-up -> dip-to-ink to vertical kanji close-up
    ReelBeat(sceneA: 7, sceneB: 12, duration: 2.2, transitionDuration: 0.65, transitionStyle: 1,
             startPan: SIMD2(-0.005, 0.002), endPan: SIMD2(0.005, -0.002), startZoom: 1.018, endZoom: 1.034,
             palette: 1, rain: 0.0, flicker: false, trailingFlicker: false),
    // 12.8 - 15.0s: Vertical kanji close-up -> dip-to-ink to midnight window w/ slow drizzle
    ReelBeat(sceneA: 12, sceneB: 13, duration: 2.2, transitionDuration: 0.65, transitionStyle: 1,
             startPan: SIMD2(-0.004, -0.002), endPan: SIMD2(0.005, 0.003), startZoom: 1.016, endZoom: 1.034,
             palette: 1, rain: 0.0, flicker: false, trailingFlicker: false),
    // 15.0 - 16.5s: Midnight window + slow rain — Paper & Ink (palette 1)
    ReelBeat(sceneA: 13, sceneB: 13, duration: 1.5, transitionDuration: 0.0, transitionStyle: 0,
             startPan: SIMD2(0, 0), endPan: SIMD2(0, 0), startZoom: 1.005, endZoom: 1.007,
             palette: 1, rain: 1.0, flicker: false, trailingFlicker: false),
    // 16.5 - 17.6s: Palette flip -> Cinematic Movie Night (palette 0)
    ReelBeat(sceneA: 13, sceneB: 13, duration: 1.1, transitionDuration: 0.0, transitionStyle: 0,
             startPan: SIMD2(0, 0), endPan: SIMD2(0, 0), startZoom: 1.007, endZoom: 1.008,
             palette: 0, rain: 1.0, flicker: false, trailingFlicker: false),
    // 17.6 - 18.6s: Palette flip -> Warm Amber CRT (palette 2)
    ReelBeat(sceneA: 13, sceneB: 13, duration: 1.0, transitionDuration: 0.0, transitionStyle: 0,
             startPan: SIMD2(0, 0), endPan: SIMD2(0, 0), startZoom: 1.008, endZoom: 1.009,
             palette: 2, rain: 1.0, flicker: false, trailingFlicker: false),
    // 18.6 - 20.0s: Palette flip -> Cool Fluorescent Mint (palette 3) + dip-to-ink back to scene 0
    ReelBeat(sceneA: 13, sceneB: 0, duration: 1.4, transitionDuration: 0.70, transitionStyle: 1,
             startPan: SIMD2(0, 0), endPan: SIMD2(0, 0), startZoom: 1.009, endZoom: 1.010,
             palette: 3, rain: 1.0, flicker: false, trailingFlicker: false),
]

let totalDuration = beats.reduce(0.0) { $0 + $1.duration }
let totalFrames = Int((totalDuration * Double(fps)).rounded())
print("Rendering \(totalFrames) frames (\(String(format: "%.1f", totalDuration))s @ \(fps)fps) to \(rawPath.path)...")

FileManager.default.createFile(atPath: rawPath.path, contents: nil)
let outHandle = try FileHandle(forWritingTo: rawPath)
defer { try? outHandle.close() }

var frameBytes = [UInt8](repeating: 0, count: width * height * 4)
let windowRect = SIMD4<Float>(0.365, 0.382, 0.635, 0.625)
let fluorescentAnchor = SIMD2<Float>(0.500, 0.312)

for frame in 0..<totalFrames {
    let t = Double(frame) / Double(fps)
    var localT = t
    var beatIdx = beats.count - 1
    for (i, b) in beats.enumerated() {
        if localT < b.duration {
            beatIdx = i
            break
        }
        localT -= b.duration
    }
    let b = beats[beatIdx]
    let progress = Float(min(1.0, max(0.0, localT / max(0.001, b.duration))))
    let panA = b.startPan + (b.endPan - b.startPan) * progress
    let zoomA = b.startZoom + (b.endZoom - b.startZoom) * progress

    let nextBeat = beats[(beatIdx + 1) % beats.count]
    let panB = (b.transitionStyle == 0) ? panA : nextBeat.startPan
    let zoomB = (b.transitionStyle == 0) ? zoomA : nextBeat.startZoom

    let hold = max(0.0, b.duration - b.transitionDuration)
    var transition: Float = 0.0
    var flickerBoost: Float = 0.0
    if b.transitionDuration > 0.001 && localT > hold {
        let rawT = Float((localT - hold) / b.transitionDuration)
        transition = rawT * rawT * (3.0 - 2.0 * rawT)
        if b.flicker {
            flickerBoost = sin(rawT * .pi)
        }
    }
    if b.trailingFlicker && localT < 0.85 {
        flickerBoost = max(flickerBoost, Float(1.0 - localT / 0.85) * 0.85)
    }

    // Handle palette handoff cleanly at midpoint of final dip-to-ink loop
    let activePalette: Int32 = (beatIdx == beats.count - 1 && transition >= 0.5) ? 1 : b.palette
    let activeRain: Float = (beatIdx == beats.count - 1 && transition >= 0.5) ? 0.0 : b.rain

    let activeScene = (transition > 0.5) ? b.sceneB : b.sceneA
    let sp = steamPos(for: activeScene)

    var uniforms = DitherUniforms(
        viewportAndTexture: SIMD4<Float>(Float(width), Float(height), Float(textures[0].width), Float(textures[0].height)),
        windowRect: windowRect,
        panAndZoomA: SIMD4<Float>(panA.x, panA.y, zoomA, Float(b.sceneA)),
        panAndZoomB: SIMD4<Float>(panB.x, panB.y, zoomB, Float(b.sceneB)),
        anchors: SIMD4<Float>(sp.x, sp.y, fluorescentAnchor.x, fluorescentAnchor.y),
        timing: SIMD4<Float>(Float(t), transition, 1.0, flickerBoost),
        atmosphere: SIMD4<Float>(activeRain, 0.0, 0.0, 0.0),
        flags: SIMD4<Int32>(activePalette, 1, 1, b.transitionStyle)
    )

    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = target
    pass.colorAttachments[0].loadAction = .dontCare
    pass.colorAttachments[0].storeAction = .store

    guard let cmd = queue.makeCommandBuffer(),
          let enc = cmd.makeRenderCommandEncoder(descriptor: pass) else { exit(1) }
    enc.setRenderPipelineState(pipeline)
    enc.setFragmentTexture(textures[b.sceneA], index: 0)
    enc.setFragmentTexture(textures[b.sceneB], index: 1)
    enc.setFragmentBytes(&uniforms, length: MemoryLayout<DitherUniforms>.stride, index: 0)
    enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    enc.endEncoding()
    cmd.commit()
    cmd.waitUntilCompleted()

    target.getBytes(&frameBytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
    try outHandle.write(contentsOf: Data(frameBytes))
}

print("Done rendering raw BGRA frames.")
