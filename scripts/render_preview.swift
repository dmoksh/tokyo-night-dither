import Cocoa
import Metal
import MetalKit
import ImageIO
import UniformTypeIdentifiers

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

let args = CommandLine.arguments
let root = URL(fileURLWithPath: args.count > 1 ? args[1] : FileManager.default.currentDirectoryPath)
let outSubdir = args.count > 2 ? args[2] : "build/dither_previews"
let outDir = root.appendingPathComponent(outSubdir)
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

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

func loadPack(_ name: String) -> [MTLTexture] {
    var list: [MTLTexture] = []
    for i in 0..<15 {
        let url = root.appendingPathComponent("assets/scenes/\(name)/scene_\(i).jpg")
        if FileManager.default.fileExists(atPath: url.path),
           let tex = try? loader.newTexture(URL: url, options: texOpts) {
            list.append(tex)
        }
    }
    return list
}

let manTextures = loadPack("man")
let womanTextures = loadPack("woman")

let width = 1280
let height = 720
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

func renderSnapshot(textures: [MTLTexture], scene: Int, palette: Int, rain: Float, tod: Float, time: Float, name: String) throws {
    guard scene < textures.count else { return }
    let sp = steamPos(for: scene)
    var uniforms = DitherUniforms(
        viewportAndTexture: SIMD4<Float>(Float(width), Float(height), Float(textures[0].width), Float(textures[0].height)),
        windowRect: SIMD4<Float>(0.365, 0.382, 0.635, 0.625),
        panAndZoomA: SIMD4<Float>(0, 0, 1.0, Float(scene)),
        panAndZoomB: SIMD4<Float>(0, 0, 1.0, Float((scene + 1) % textures.count)),
        anchors: SIMD4<Float>(sp.x, sp.y, 0.500, 0.312),
        timing: SIMD4<Float>(time, 0.0, 2.0, 0.0),
        atmosphere: SIMD4<Float>(rain, tod, 0.0, 0.0),
        flags: SIMD4<Int32>(Int32(palette), 1, 1, 0)
    )

    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = target
    pass.colorAttachments[0].loadAction = .clear
    pass.colorAttachments[0].storeAction = .store

    guard let cmd = queue.makeCommandBuffer(),
          let enc = cmd.makeRenderCommandEncoder(descriptor: pass) else { return }
    enc.setRenderPipelineState(pipeline)
    enc.setFragmentTexture(textures[scene], index: 0)
    enc.setFragmentTexture(textures[(scene + 1) % textures.count], index: 1)
    enc.setFragmentBytes(&uniforms, length: MemoryLayout<DitherUniforms>.stride, index: 0)
    enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    enc.endEncoding()
    cmd.commit()
    cmd.waitUntilCompleted()

    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    target.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)

    for i in stride(from: 0, to: bytes.count, by: 4) {
        let b = bytes[i]
        bytes[i] = bytes[i + 2]
        bytes[i + 2] = b
    }

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let data = Data(bytes)
    guard let provider = CGDataProvider(data: data as CFData),
          let cgImg = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
          ) else { return }

    let outURL = outDir.appendingPathComponent(name)
    guard let dest = CGImageDestinationCreateWithURL(outURL as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
    CGImageDestinationAddImage(dest, cgImg, nil)
    CGImageDestinationFinalize(dest)
    print("Rendered \(outURL.path)")
}

// Interactive stage: 4 palettes x HER & HIS (scene 6 cooking cutaway)
for (pIdx, pName) in [(1, "paper"), (0, "movie"), (2, "amber"), (3, "mint")] {
    if !womanTextures.isEmpty {
        try renderSnapshot(textures: womanTextures, scene: 6, palette: pIdx, rain: 0.0, tod: 0.0, time: 5.2, name: "stage_her_\(pName).png")
    }
    try renderSnapshot(textures: manTextures, scene: 6, palette: pIdx, rain: 0.0, tod: 0.0, time: 5.2, name: "stage_his_\(pName).png")
}

// Storyboard highlights (default 2px Paper & Ink B&W)
let heroPack = womanTextures.count >= 15 ? womanTextures : manTextures
try renderSnapshot(textures: heroPack, scene: 0,  palette: 1, rain: 0.0, tod: 0.0, time: 2.0, name: "story_0_station.png")
try renderSnapshot(textures: heroPack, scene: 2,  palette: 1, rain: 0.0, tod: 0.0, time: 3.0, name: "story_2_mailbox.png")
try renderSnapshot(textures: heroPack, scene: 3,  palette: 1, rain: 0.0, tod: 0.0, time: 4.0, name: "story_3_stairs.png")
try renderSnapshot(textures: heroPack, scene: 7,  palette: 1, rain: 0.0, tod: 0.0, time: 6.0, name: "story_7_ramen.png")
try renderSnapshot(textures: heroPack, scene: 12, palette: 1, rain: 0.0, tod: 0.0, time: 9.0, name: "story_12_kanji.png")
try renderSnapshot(textures: heroPack, scene: 13, palette: 1, rain: 1.0, tod: 0.0, time: 7.5, name: "story_13_rain.png")
