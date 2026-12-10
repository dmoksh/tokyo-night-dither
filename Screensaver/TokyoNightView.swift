import Cocoa
import Metal
import MetalKit
import QuartzCore
import ScreenSaver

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

private struct StorySegment {
    let sceneIndex: Int
    let title: String
    let holdDuration: Double
    let transitionDuration: Double
    let transitionStyle: Int32      // 0 = seamless pixel-locked dissolve, 1 = cinematic Bayer dip-to-ink
    let startPan: SIMD2<Float>
    let endPan: SIMD2<Float>
    let startZoom: Float
    let endZoom: Float
    let triggersFluorescentFlicker: Bool
}

/// Minimalist retro top status/clock bar inspired by classic 1-bit Mac / Clearing header UI.
private final class RetroClockBarView: NSView {
    private let leftLabel = NSTextField(labelWithString: "")
    private let midLabel = NSTextField(labelWithString: "")
    private let rightLabel = NSTextField(labelWithString: "")
    private let dividerA = NSView()
    private let dividerB = NSView()
    private let bottomBorder = NSView()

    private let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f
    }()

    private let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEE MMM d"
        return f
    }()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        setup()
    }

    private func setup() {
        let monoBold = NSFont.monospacedSystemFont(ofSize: 12, weight: .bold)
        let monoReg  = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .medium)

        leftLabel.font = monoBold
        midLabel.font = monoBold
        rightLabel.font = monoReg
        rightLabel.alignment = .right

        for lbl in [leftLabel, midLabel, rightLabel] {
            lbl.lineBreakMode = .byTruncatingTail
            lbl.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }

        for v in [leftLabel, midLabel, rightLabel, dividerA, dividerB, bottomBorder] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        for d in [dividerA, dividerB, bottomBorder] {
            d.wantsLayer = true
        }

        // Use high (non-required) horizontal priorities so legacyScreenSaver's initial
        // 0-width frame never throws an NSGenericException during Auto Layout.
        let horizontalConstraints: [NSLayoutConstraint] = [
            leftLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            dividerA.leadingAnchor.constraint(equalTo: leftLabel.trailingAnchor, constant: 14),
            dividerA.widthAnchor.constraint(equalToConstant: 1),
            midLabel.leadingAnchor.constraint(equalTo: dividerA.trailingAnchor, constant: 14),
            dividerB.leadingAnchor.constraint(equalTo: midLabel.trailingAnchor, constant: 14),
            dividerB.widthAnchor.constraint(equalToConstant: 1),
            rightLabel.leadingAnchor.constraint(greaterThanOrEqualTo: dividerB.trailingAnchor, constant: 14),
            rightLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
        ]
        for c in horizontalConstraints {
            c.priority = .defaultHigh
        }

        NSLayoutConstraint.activate(horizontalConstraints + [
            leftLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            dividerA.topAnchor.constraint(equalTo: topAnchor),
            dividerA.bottomAnchor.constraint(equalTo: bottomAnchor),
            midLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            dividerB.topAnchor.constraint(equalTo: topAnchor),
            dividerB.bottomAnchor.constraint(equalTo: bottomAnchor),
            rightLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            bottomBorder.leadingAnchor.constraint(equalTo: leadingAnchor),
            bottomBorder.trailingAnchor.constraint(equalTo: trailingAnchor),
            bottomBorder.bottomAnchor.constraint(equalTo: bottomAnchor),
            bottomBorder.heightAnchor.constraint(equalToConstant: 1)
        ])
    }

    func update(sceneIndex: Int, totalScenes: Int, sceneTitle: String, protagonistTag: String, paletteMode: Int, rainOn: Bool) {
        let now = Date()
        leftLabel.stringValue = "TOKYO NIGHT // \(protagonistTag)"
        midLabel.stringValue = "\(timeFormatter.string(from: now).uppercased())  ·  \(dateFormatter.string(from: now).uppercased())"
        let rainBadge = rainOn ? "  ·  DRIZZLE" : ""
        rightLabel.stringValue = String(format: "%02d/%02d  %@%@", sceneIndex + 1, totalScenes, sceneTitle.uppercased(), rainBadge)

        let bg: NSColor
        let fg: NSColor
        let line: NSColor

        switch paletteMode {
        case 1: // Paper & Ink
            bg = NSColor(calibratedRed: 0.945, green: 0.929, blue: 0.894, alpha: 0.96)
            fg = NSColor(calibratedRed: 0.075, green: 0.075, blue: 0.082, alpha: 1.0)
            line = fg.withAlphaComponent(0.85)
        case 2: // Warm Amber
            bg = NSColor(calibratedRed: 0.070, green: 0.052, blue: 0.038, alpha: 0.94)
            fg = NSColor(calibratedRed: 0.945, green: 0.768, blue: 0.475, alpha: 1.0)
            line = fg.withAlphaComponent(0.55)
        case 3: // Cool Fluorescent Mint
            bg = NSColor(calibratedRed: 0.052, green: 0.076, blue: 0.080, alpha: 0.94)
            fg = NSColor(calibratedRed: 0.835, green: 0.940, blue: 0.905, alpha: 1.0)
            line = fg.withAlphaComponent(0.55)
        default: // Cinematic Movie Night
            bg = NSColor(calibratedRed: 0.060, green: 0.062, blue: 0.076, alpha: 0.93)
            fg = NSColor(calibratedRed: 0.948, green: 0.886, blue: 0.695, alpha: 1.0)
            line = fg.withAlphaComponent(0.50)
        }

        layer?.backgroundColor = bg.cgColor
        leftLabel.textColor = fg
        midLabel.textColor = fg
        rightLabel.textColor = fg.withAlphaComponent(0.88)
        dividerA.layer?.backgroundColor = line.cgColor
        dividerB.layer?.backgroundColor = line.cgColor
        bottomBorder.layer?.backgroundColor = line.cgColor
    }
}

private final class MetalCanvasView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
    }

    override func makeBackingLayer() -> CALayer {
        CAMetalLayer()
    }

    var metalLayer: CAMetalLayer? {
        layer as? CAMetalLayer
    }
}

@objc(TokyoNightView)
public final class TokyoNightView: ScreenSaverView {

    private let prefs = TokyoNightPreferences()
    private var configureController: ConfigureSheetController?
    private let metalView = MetalCanvasView(frame: .zero)
    private let clockBar = RetroClockBarView()

    private var metalLayer: CAMetalLayer?
    private var device: MTLDevice?
    private var commandQueue: MTLCommandQueue?
    private var pipelineState: MTLRenderPipelineState?
    private var textures: [MTLTexture] = []          // pack for the current loop
    private var nextLoopTextures: [MTLTexture] = []  // pack for the next loop (differs only in "Alternate Each Loop")
    private var texturePackCache: [String: [MTLTexture]] = [:]
    private var loadedCharacterPrefix: String = ""
    private var nextLoopCharacterPrefix: String = ""
    private var textureSize = SIMD2<Float>(1344, 756)

    private var elapsed: Double = 0.0
    // The shader's clock is (elapsed - shaderTimeBase), rebased while the screen is fully dipped to ink,
    // so it stays small: float32 hashes in the shader collapse once time grows past ~30 minutes.
    private var shaderTimeBase: Double = 0.0
    private let shaderTimeRebaseInterval: Double = 120.0
    private var lastFrameTimestamp: CFTimeInterval = 0.0
    private var manualTimeOffset: Double = 0.0
    private var lastLoopIndex: Int = -1
    private var lastClockUpdateSec: Int = -1

    // Exact UV coordinates measured on our pixel-locked 20ft cutaway scenes & close-ups
    private let windowRect = SIMD4<Float>(0.365, 0.382, 0.635, 0.625)
    private let fluorescentAnchor = SIMD2<Float>(0.500, 0.312)
    private let stoveSteamAnchor = SIMD2<Float>(0.283, 0.566)
    private let carriedSteamAnchor = SIMD2<Float>(0.396, 0.560)
    private let tableRamenSteamAnchor = SIMD2<Float>(0.478, 0.685)
    private let readingTeaSteamAnchor = SIMD2<Float>(0.454, 0.648)
    private let notesTeaSteamAnchor = SIMD2<Float>(0.498, 0.692)
    private let windowTeaSteamAnchor = SIMD2<Float>(0.458, 0.518)

    // 15-beat complete Tokyo evening cinematic story:
    private let segments: [StorySegment] = [
        StorySegment(sceneIndex: 0,  title: "Station Walk",     holdDuration: 6.0, transitionDuration: 1.1, transitionStyle: 0, startPan: SIMD2(-0.015, 0.002), endPan: SIMD2(0.000, 0.000),  startZoom: 1.036, endZoom: 1.042, triggersFluorescentFlicker: false),
        StorySegment(sceneIndex: 1,  title: "Reaching Home",    holdDuration: 5.0, transitionDuration: 1.5, transitionStyle: 1, startPan: SIMD2(0.000, 0.000),  endPan: SIMD2(0.014, -0.002), startZoom: 1.042, endZoom: 1.050, triggersFluorescentFlicker: false),
        StorySegment(sceneIndex: 2,  title: "Checking Mail",    holdDuration: 6.5, transitionDuration: 1.5, transitionStyle: 1, startPan: SIMD2(-0.006, 0.004), endPan: SIMD2(0.006, -0.004), startZoom: 1.022, endZoom: 1.034, triggersFluorescentFlicker: false),
        StorySegment(sceneIndex: 3,  title: "3rd Floor Stairs", holdDuration: 6.0, transitionDuration: 1.6, transitionStyle: 1, startPan: SIMD2(-0.005, 0.010), endPan: SIMD2(0.005, -0.010), startZoom: 1.024, endZoom: 1.042, triggersFluorescentFlicker: false),
        StorySegment(sceneIndex: 4,  title: "Home in the Dark", holdDuration: 5.0, transitionDuration: 0.85,transitionStyle: 0, startPan: SIMD2(0.0, 0.0),      endPan: SIMD2(0.0, 0.0),      startZoom: 1.004, endZoom: 1.006, triggersFluorescentFlicker: true),
        StorySegment(sceneIndex: 5,  title: "Lights On",        holdDuration: 4.5, transitionDuration: 0.95,transitionStyle: 0, startPan: SIMD2(0.0, 0.0),      endPan: SIMD2(0.0, 0.0),      startZoom: 1.006, endZoom: 1.008, triggersFluorescentFlicker: false),
        StorySegment(sceneIndex: 6,  title: "Simple Dinner",    holdDuration: 6.5, transitionDuration: 1.4, transitionStyle: 1, startPan: SIMD2(0.0, 0.0),      endPan: SIMD2(0.0, 0.0),      startZoom: 1.008, endZoom: 1.012, triggersFluorescentFlicker: false),
        StorySegment(sceneIndex: 7,  title: "Simmering Ramen",  holdDuration: 7.5, transitionDuration: 1.4, transitionStyle: 1, startPan: SIMD2(-0.006, 0.003), endPan: SIMD2(0.006, -0.003), startZoom: 1.018, endZoom: 1.038, triggersFluorescentFlicker: false),
        StorySegment(sceneIndex: 8,  title: "To the Table",     holdDuration: 4.8, transitionDuration: 0.95,transitionStyle: 0, startPan: SIMD2(0.0, 0.0),      endPan: SIMD2(0.0, 0.0),      startZoom: 1.005, endZoom: 1.007, triggersFluorescentFlicker: false),
        StorySegment(sceneIndex: 9,  title: "Quiet Dinner",     holdDuration: 7.5, transitionDuration: 1.05,transitionStyle: 0, startPan: SIMD2(0.0, 0.0),      endPan: SIMD2(0.0, 0.0),      startZoom: 1.007, endZoom: 1.009, triggersFluorescentFlicker: false),
        StorySegment(sceneIndex: 10, title: "Book & Tea",       holdDuration: 7.5, transitionDuration: 1.0, transitionStyle: 0, startPan: SIMD2(0.0, 0.0),      endPan: SIMD2(0.0, 0.0),      startZoom: 1.009, endZoom: 1.011, triggersFluorescentFlicker: false),
        StorySegment(sceneIndex: 11, title: "Evening Notes",    holdDuration: 6.5, transitionDuration: 1.5, transitionStyle: 1, startPan: SIMD2(0.0, 0.0),      endPan: SIMD2(0.0, 0.0),      startZoom: 1.011, endZoom: 1.014, triggersFluorescentFlicker: false),
        StorySegment(sceneIndex: 12, title: "Vertical Kanji",   holdDuration: 8.5, transitionDuration: 1.5, transitionStyle: 1, startPan: SIMD2(-0.005, -0.003),endPan: SIMD2(0.006, 0.004),  startZoom: 1.016, endZoom: 1.040, triggersFluorescentFlicker: false),
        StorySegment(sceneIndex: 13, title: "Midnight Window",  holdDuration: 7.0, transitionDuration: 0.95,transitionStyle: 0, startPan: SIMD2(0.0, 0.0),      endPan: SIMD2(0.0, 0.0),      startZoom: 1.006, endZoom: 1.008, triggersFluorescentFlicker: false),
        StorySegment(sceneIndex: 14, title: "Lights Out",       holdDuration: 8.5, transitionDuration: 2.2, transitionStyle: 1, startPan: SIMD2(0.0, 0.0),      endPan: SIMD2(0.0, 0.0),      startZoom: 1.008, endZoom: 1.004, triggersFluorescentFlicker: false)
    ]

    private var activeSegments: [StorySegment] {
        let count = max(1, min(segments.count, textures.count))
        return Array(segments.prefix(count))
    }

    private var totalCycleDuration: Double {
        activeSegments.reduce(0.0) { $0 + $1.holdDuration + $1.transitionDuration }
    }

    public override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        animationTimeInterval = 1.0 / 24.0
        wantsLayer = true
        layer?.backgroundColor = CGColor(red: 0.060, green: 0.062, blue: 0.076, alpha: 1.0)

        guard let mtlDevice = MTLCreateSystemDefaultDevice() else {
            return
        }
        self.device = mtlDevice
        self.commandQueue = mtlDevice.makeCommandQueue()

        metalView.frame = bounds
        metalView.autoresizingMask = [.width, .height]
        addSubview(metalView)

        if let layer = metalView.metalLayer {
            layer.device = mtlDevice
            layer.pixelFormat = .bgra8Unorm
            layer.framebufferOnly = true
            layer.isOpaque = true
            // Nearest-neighbor upscaling lets us render directly on the virtual retro pixel grid (~89% less GPU work!)
            layer.magnificationFilter = .nearest
            layer.minificationFilter = .nearest
            layer.backgroundColor = CGColor(red: 0.060, green: 0.062, blue: 0.076, alpha: 1.0)
            self.metalLayer = layer
        }

        setupClockBar()
        setupPipeline(device: mtlDevice)
        ensureTexturesLoaded(loopIndex: 0)
        updateDrawableSize()
    }

    private func setupClockBar() {
        clockBar.translatesAutoresizingMaskIntoConstraints = false
        clockBar.isHidden = true
        addSubview(clockBar)
        NSLayoutConstraint.activate([
            clockBar.topAnchor.constraint(equalTo: topAnchor),
            clockBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            clockBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            clockBar.heightAnchor.constraint(equalToConstant: 32)
        ])
    }

    private func resourceBundle() -> Bundle {
        let clsBundle = Bundle(for: TokyoNightView.self)
        if clsBundle.url(forResource: "man_0", withExtension: "jpg") != nil ||
           clsBundle.url(forResource: "scene_0", withExtension: "jpg") != nil {
            return clsBundle
        }
        return Bundle.main
    }

    private func hasWomanAssetPack() -> Bool {
        resourceBundle().url(forResource: "woman_14", withExtension: "jpg") != nil
    }

    private func desiredPrefix(for loopIndex: Int) -> String {
        let mode = prefs.protagonistMode
        if mode == 1 && hasWomanAssetPack() {
            return "woman"
        }
        if mode == 2 && hasWomanAssetPack() {
            return (loopIndex % 2 == 1) ? "woman" : "man"
        }
        return "man"
    }

    /// Selects the packs for this loop and the next one. Both are decoded up front and cached, so
    /// "Alternate Each Loop" never decodes JPEGs mid-animation and the 14 → 0 dip can fade into the next character.
    private func ensureTexturesLoaded(loopIndex: Int) {
        guard device != nil else { return }
        loadedCharacterPrefix = desiredPrefix(for: loopIndex)
        nextLoopCharacterPrefix = desiredPrefix(for: loopIndex + 1)
        textures = texturePack(for: loadedCharacterPrefix)
        nextLoopTextures = texturePack(for: nextLoopCharacterPrefix)
        let packsInUse: Set<String> = [loadedCharacterPrefix, nextLoopCharacterPrefix]
        texturePackCache = texturePackCache.filter { packsInUse.contains($0.key) }
    }

    private func texturePack(for prefix: String) -> [MTLTexture] {
        if let cachedPack = texturePackCache[prefix] {
            return cachedPack
        }
        guard let device else { return [] }

        let bundle = resourceBundle()
        let loader = MTKTextureLoader(device: device)
        let options: [MTKTextureLoader.Option: Any] = [
            .SRGB: false,
            .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue),
            .textureStorageMode: NSNumber(value: MTLStorageMode.private.rawValue)
        ]

        var loaded: [MTLTexture] = []
        for idx in 0..<segments.count {
            // Try character-specific asset first, gracefully falling back to man/legacy naming for any missing frame
            let url = bundle.url(forResource: "\(prefix)_\(idx)", withExtension: "jpg")
                ?? bundle.url(forResource: "man_\(idx)", withExtension: "jpg")
                ?? bundle.url(forResource: "scene_\(idx)", withExtension: "jpg")
            if let fileURL = url, let tex = try? loader.newTexture(URL: fileURL, options: options) {
                loaded.append(tex)
                textureSize = SIMD2<Float>(Float(tex.width), Float(tex.height))
            }
        }
        texturePackCache[prefix] = loaded
        return loaded
    }

    /// Brightness multiplier of the dip-to-ink transition; mirrors `dipDarken` in DitherShader.metal.
    private func inkDipBrightness(transition: Float) -> Float {
        let halfProgress = transition < 0.5 ? transition * 2.0 : (transition - 0.5) * 2.0
        let eased = halfProgress * halfProgress * (3.0 - 2.0 * halfProgress)
        return transition < 0.5 ? 1.0 - eased : eased
    }

    private func setupPipeline(device: MTLDevice) {
        let bundle = resourceBundle()
        var library: MTLLibrary?

        if let metallibURL = bundle.url(forResource: "default", withExtension: "metallib") {
            library = try? device.makeLibrary(URL: metallibURL)
        }
        if library == nil,
           let srcURL = bundle.url(forResource: "DitherShader", withExtension: "metal"),
           let src = try? String(contentsOf: srcURL, encoding: .utf8) {
            library = try? device.makeLibrary(source: src, options: nil)
        }
        guard let lib = library,
              let vert = lib.makeFunction(name: "vertex_fullscreen"),
              let frag = lib.makeFunction(name: "fragment_dither") else {
            return
        }

        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = vert
        desc.fragmentFunction = frag
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm

        pipelineState = try? device.makeRenderPipelineState(descriptor: desc)
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateDrawableSize()
    }

    public override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateDrawableSize()
    }

    public override func layout() {
        super.layout()
        updateDrawableSize()
    }

    private func updateDrawableSize() {
        guard let metalLayer else { return }
        let backingScale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        metalLayer.contentsScale = backingScale

        let basePixelScale = CGFloat(prefs.pixelScale)
        let effectivePixelScale = isPreview ? max(1.0, basePixelScale * 0.5) : basePixelScale

        // Render directly at the virtual 1-bit pixel grid resolution and let CoreAnimation
        // nearest-neighbor upscale cleanly — razor-sharp pixels with ~89% less GPU fill-rate on 5K/6K!
        let virtualW = max(1, Int(((bounds.width * backingScale) / effectivePixelScale).rounded(.up)))
        let virtualH = max(1, Int(((bounds.height * backingScale) / effectivePixelScale).rounded(.up)))
        if Int(metalLayer.drawableSize.width) != virtualW || Int(metalLayer.drawableSize.height) != virtualH {
            metalLayer.drawableSize = CGSize(width: virtualW, height: virtualH)
        }
    }

    public override func startAnimation() {
        super.startAnimation()
        lastFrameTimestamp = CACurrentMediaTime()
        updateDrawableSize()
        renderFrame()
    }

    public override func stopAnimation() {
        super.stopAnimation()
        lastFrameTimestamp = 0.0
    }

    public override func animateOneFrame() {
        let now = CACurrentMediaTime()
        if lastFrameTimestamp > 0 {
            let dt = min(0.25, max(0.0, now - lastFrameTimestamp))
            let pace: Double = prefs.slowPace ? 0.65 : 1.0
            elapsed += dt * pace
        }
        lastFrameTimestamp = now
        renderFrame()
    }

    // Interactive Preview App helpers
    public func jumpToNextScene() {
        let segs = activeSegments
        let total = totalCycleDuration
        let t = (elapsed + manualTimeOffset).truncatingRemainder(dividingBy: total)
        var acc = 0.0
        for seg in segs {
            let segLen = seg.holdDuration + seg.transitionDuration
            if t < acc + segLen {
                let nextStart = acc + segLen
                manualTimeOffset += (nextStart - t) + 0.05
                renderFrame()
                return
            }
            acc += segLen
        }
    }

    public func setPaletteMode(_ mode: Int) {
        prefs.paletteMode = mode
        lastClockUpdateSec = -1
        renderFrame()
    }

    public func setPixelScale(_ px: Int) {
        prefs.pixelScale = px
        updateDrawableSize()
        renderFrame()
    }

    public func toggleRain() {
        prefs.enableRain.toggle()
        lastClockUpdateSec = -1
        renderFrame()
    }

    public func toggleClockBar() {
        prefs.showClockBar.toggle()
        lastClockUpdateSec = -1
        renderFrame()
    }

    public func cycleProtagonist() {
        prefs.protagonistMode = (prefs.protagonistMode + 1) % 3
        ensureTexturesLoaded(loopIndex: max(0, lastLoopIndex))
        lastClockUpdateSec = -1
        renderFrame()
    }

    private func computeTimeOfDayShift() -> Float {
        guard prefs.timeOfDayWarmth else { return 0.0 }
        let comps = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let h = Float(comps.hour ?? 21) + Float(comps.minute ?? 0) / 60.0
        if h >= 17.0 && h < 20.5 {
            // Golden dusk warmth peaking around 18:30
            let norm = 1.0 - abs(h - 18.75) / 1.75
            return max(0.0, min(1.0, norm)) * 0.85
        } else if h >= 23.0 || h < 5.0 {
            // Deep midnight indigo-charcoal contrast
            return -0.75
        }
        return 0.0
    }

    private func steamAnchor(for sceneIndex: Int) -> SIMD2<Float> {
        switch sceneIndex {
        case 6:  return stoveSteamAnchor
        case 8:  return carriedSteamAnchor
        case 9:  return tableRamenSteamAnchor
        case 10: return readingTeaSteamAnchor
        case 11: return notesTeaSteamAnchor
        case 13: return windowTeaSteamAnchor
        default: return stoveSteamAnchor
        }
    }

    public func renderFrame() {
        let totalTime = elapsed + manualTimeOffset
        let total = max(0.1, totalCycleDuration)
        let loopIndex = max(0, Int(floor(totalTime / total)))
        if loopIndex != lastLoopIndex {
            lastLoopIndex = loopIndex
            ensureTexturesLoaded(loopIndex: loopIndex)
        }

        guard window != nil,
              !isHiddenOrHasHiddenAncestor,
              bounds.width >= 1,
              bounds.height >= 1,
              let metalLayer,
              let commandQueue,
              let pipelineState,
              !textures.isEmpty else {
            return
        }
        if metalLayer.drawableSize.width < 1 || metalLayer.drawableSize.height < 1 {
            updateDrawableSize()
        }
        guard let drawable = metalLayer.nextDrawable() else { return }

        let segs = activeSegments
        let cycleTime = totalTime.truncatingRemainder(dividingBy: total)

        var segIndex = 0
        var localTime = cycleTime
        for (i, seg) in segs.enumerated() {
            let len = seg.holdDuration + seg.transitionDuration
            if localTime < len {
                segIndex = i
                break
            }
            localTime -= len
        }

        let segA = segs[segIndex]
        let nextIndex = (segIndex + 1) % segs.count
        let segB = segs[nextIndex]

        let totalA = segA.holdDuration + segA.transitionDuration
        let progressA = Float(min(1.0, max(0.0, localTime / totalA)))
        let panA = segA.startPan + (segA.endPan - segA.startPan) * progressA
        let zoomA = segA.startZoom + (segA.endZoom - segA.startZoom) * progressA

        let panB = (segA.transitionStyle == 0) ? panA : segB.startPan
        let zoomB = (segA.transitionStyle == 0) ? zoomA : segB.startZoom

        var transition: Float = 0.0
        var flickerBoost: Float = 0.0
        if localTime > segA.holdDuration {
            let rawT = Float((localTime - segA.holdDuration) / max(0.001, segA.transitionDuration))
            transition = rawT * rawT * (3.0 - 2.0 * rawT)
            if segA.triggersFluorescentFlicker {
                flickerBoost = sin(rawT * .pi)
            }
        }
        if segA.sceneIndex == 5 && localTime < 1.2 {
            flickerBoost = max(flickerBoost, Float(1.0 - localTime / 1.2) * 0.85)
        }

        // Rebase the shader clock only while the screen is (almost) fully black, so the jump is invisible
        if segA.transitionStyle == 1,
           inkDipBrightness(transition: transition) < 0.05,
           elapsed - shaderTimeBase > shaderTimeRebaseInterval {
            shaderTimeBase = elapsed
        }
        let shaderTime = Float(elapsed - shaderTimeBase)

        // The last segment fades into scene 0 of the *next* loop's pack (another character in "Alternate Each Loop")
        let wrapsToNextLoop = (nextIndex == 0) && !nextLoopTextures.isEmpty
        let texBPack = wrapsToNextLoop ? nextLoopTextures : textures
        let texA = textures[min(segA.sceneIndex, textures.count - 1)]
        let texB = texBPack[min(segB.sceneIndex, texBPack.count - 1)]

        // Update optional minimalist retro clock bar (skip in tiny System Settings thumbnail preview)
        let shouldShowClock = prefs.showClockBar && !isPreview
        if clockBar.isHidden == shouldShowClock {
            clockBar.isHidden = !shouldShowClock
        }
        if shouldShowClock {
            let activeSeg = (transition > 0.5) ? segB : segA
            let secKey = Int(Date().timeIntervalSinceReferenceDate) * 100 + activeSeg.sceneIndex
            if secKey != lastClockUpdateSec {
                lastClockUpdateSec = secKey
                let activePrefix = (transition > 0.5 && wrapsToNextLoop) ? nextLoopCharacterPrefix : loadedCharacterPrefix
                let tag = (activePrefix == "woman") ? "HER EVENING" : "HIS EVENING"
                clockBar.update(
                    sceneIndex: activeSeg.sceneIndex,
                    totalScenes: segs.count,
                    sceneTitle: activeSeg.title,
                    protagonistTag: tag,
                    paletteMode: prefs.paletteMode,
                    rainOn: prefs.enableRain
                )
            }
        }

        let activeSteam: SIMD2<Float>
        if transition > 0.001 && segA.transitionStyle == 0 && segA.sceneIndex >= 8 && segB.sceneIndex >= 8 {
            let sA = steamAnchor(for: segA.sceneIndex)
            let sB = steamAnchor(for: segB.sceneIndex)
            activeSteam = sA + (sB - sA) * transition
        } else {
            let activeScene = (transition > 0.5) ? segB.sceneIndex : segA.sceneIndex
            activeSteam = steamAnchor(for: activeScene)
        }

        // Because drawableSize is already sized to the virtual retro pixel grid (with nearest-neighbor
        // upscaling on CAMetalLayer), pixelScale in the shader is 1.0!
        var uniforms = DitherUniforms(
            viewportAndTexture: SIMD4<Float>(
                Float(metalLayer.drawableSize.width),
                Float(metalLayer.drawableSize.height),
                textureSize.x,
                textureSize.y
            ),
            windowRect: windowRect,
            panAndZoomA: SIMD4<Float>(panA.x, panA.y, zoomA, Float(segA.sceneIndex)),
            panAndZoomB: SIMD4<Float>(panB.x, panB.y, zoomB, Float(segB.sceneIndex)),
            anchors: SIMD4<Float>(activeSteam.x, activeSteam.y, fluorescentAnchor.x, fluorescentAnchor.y),
            timing: SIMD4<Float>(shaderTime, transition, 1.0, flickerBoost),
            atmosphere: SIMD4<Float>(prefs.enableRain ? 1.0 : 0.0, computeTimeOfDayShift(), 0.0, 0.0),
            flags: SIMD4<Int32>(
                Int32(prefs.paletteMode),
                prefs.enableAccents ? 1 : 0,
                prefs.enableInkOutlines ? 1 : 0,
                segA.transitionStyle
            )
        )

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store

        guard let cmdBuf = commandQueue.makeCommandBuffer(),
              let encoder = cmdBuf.makeRenderCommandEncoder(descriptor: pass) else {
            return
        }

        encoder.setRenderPipelineState(pipelineState)
        encoder.setFragmentTexture(texA, index: 0)
        encoder.setFragmentTexture(texB, index: 1)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<DitherUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()

        cmdBuf.present(drawable)
        cmdBuf.commit()
    }

    public override var hasConfigureSheet: Bool { true }

    public override var configureSheet: NSWindow? {
        if configureController == nil {
            configureController = ConfigureSheetController(prefs: prefs) { [weak self] in
                guard let self else { return }
                self.updateDrawableSize()
                self.ensureTexturesLoaded(loopIndex: max(0, self.lastLoopIndex))
                self.lastClockUpdateSec = -1
                self.renderFrame()
            }
        }
        configureController?.syncFromPrefs()
        return configureController?.window
    }
}
