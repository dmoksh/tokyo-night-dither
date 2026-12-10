import Cocoa
import ScreenSaver

final class TokyoNightPreferences {
    static let moduleName = "io.github.dmoksh.TokyoNightDither"

    private let defaults: UserDefaults

    init() {
        if let ssDefaults = ScreenSaverDefaults(forModuleWithName: Self.moduleName) {
            self.defaults = ssDefaults
        } else {
            self.defaults = UserDefaults.standard
        }
        defaults.register(defaults: [
            "protagonistMode": 1,      // 0=Man, 1=Woman, 2=Alternate Each Loop
            "paletteMode": 1,          // 0=Cinematic Movie Night, 1=Paper & Ink (B&W), 2=Warm Amber, 3=Fluorescent Mint
            "pixelScale": 2,           // 2=Fine, 3=Classic, 4=Chunky
            "enableAccents": true,
            "enableInkOutlines": true,
            "enableRain": false,
            "showClockBar": false,
            "timeOfDayWarmth": true,
            "slowPace": false
        ])
        if defaults.integer(forKey: "defaultsVersion") < 2 {
            defaults.set(1, forKey: "protagonistMode")
            defaults.set(1, forKey: "paletteMode")
            defaults.set(2, forKey: "pixelScale")
            defaults.set(false, forKey: "enableRain")
            defaults.set(2, forKey: "defaultsVersion")
            defaults.synchronize()
        }
    }

    var protagonistMode: Int {
        get { max(0, min(2, defaults.integer(forKey: "protagonistMode"))) }
        set { defaults.set(newValue, forKey: "protagonistMode"); defaults.synchronize() }
    }

    var paletteMode: Int {
        get { defaults.integer(forKey: "paletteMode") }
        set { defaults.set(newValue, forKey: "paletteMode"); defaults.synchronize() }
    }

    var pixelScale: Int {
        get { max(1, min(6, defaults.integer(forKey: "pixelScale"))) }
        set { defaults.set(newValue, forKey: "pixelScale"); defaults.synchronize() }
    }

    var enableAccents: Bool {
        get { defaults.bool(forKey: "enableAccents") }
        set { defaults.set(newValue, forKey: "enableAccents"); defaults.synchronize() }
    }

    var enableInkOutlines: Bool {
        get { defaults.bool(forKey: "enableInkOutlines") }
        set { defaults.set(newValue, forKey: "enableInkOutlines"); defaults.synchronize() }
    }

    var enableRain: Bool {
        get { defaults.bool(forKey: "enableRain") }
        set { defaults.set(newValue, forKey: "enableRain"); defaults.synchronize() }
    }

    var showClockBar: Bool {
        get { defaults.bool(forKey: "showClockBar") }
        set { defaults.set(newValue, forKey: "showClockBar"); defaults.synchronize() }
    }

    var timeOfDayWarmth: Bool {
        get { defaults.bool(forKey: "timeOfDayWarmth") }
        set { defaults.set(newValue, forKey: "timeOfDayWarmth"); defaults.synchronize() }
    }

    var slowPace: Bool {
        get { defaults.bool(forKey: "slowPace") }
        set { defaults.set(newValue, forKey: "slowPace"); defaults.synchronize() }
    }
}

final class ConfigureSheetController: NSObject {
    let window: NSPanel
    private let prefs: TokyoNightPreferences
    private let onChanged: () -> Void

    private let protagonistPopup = NSPopUpButton()
    private let palettePopup = NSPopUpButton()
    private let pixelPopup = NSPopUpButton()
    private let rainCheckbox = NSButton(checkboxWithTitle: "Dithered Tokyo drizzle outside windows", target: nil, action: nil)
    private let clockCheckbox = NSButton(checkboxWithTitle: "Minimalist retro monospace clock bar", target: nil, action: nil)
    private let todCheckbox = NSButton(checkboxWithTitle: "Shift warmth with macOS time of day", target: nil, action: nil)
    private let accentsCheckbox = NSButton(checkboxWithTitle: "Preserve warm spot accents (stove flame, Tokyo beacon)", target: nil, action: nil)
    private let outlinesCheckbox = NSButton(checkboxWithTitle: "Enhance architectural & kanji ink outlines", target: nil, action: nil)
    private let slowPaceCheckbox = NSButton(checkboxWithTitle: "Extra-slow contemplative pace", target: nil, action: nil)

    init(prefs: TokyoNightPreferences, onChanged: @escaping () -> Void) {
        self.prefs = prefs
        self.onChanged = onChanged

        self.window = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 455, height: 390),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        self.window.title = "Tokyo Night — 1-Bit Dither Options"
        super.init()
        buildUI()
        syncFromPrefs()
    }

    private func buildUI() {
        guard let content = window.contentView else { return }

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 11
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -18)
        ])

        let header = NSTextField(labelWithString: "Tokyo Night — 1-Bit Bayer Dither")
        header.font = NSFont.systemFont(ofSize: 15, weight: .semibold)
        stack.addArrangedSubview(header)

        // Protagonist row
        protagonistPopup.addItems(withTitles: [
            "Solo Man (Tokyo Evening)",
            "Solo Woman (Tokyo Evening)",
            "Alternate Each Loop"
        ])
        protagonistPopup.target = self
        protagonistPopup.action = #selector(settingsChanged)
        stack.addArrangedSubview(makeRow(label: "Character:", control: protagonistPopup))

        // Palette row
        palettePopup.addItems(withTitles: [
            "Cinematic Movie Night (Warm Yellowish Lights)",
            "Paper & Ink (Black & White — Default)",
            "Warm Amber Retro Terminal",
            "Cool Fluorescent Mint"
        ])
        palettePopup.target = self
        palettePopup.action = #selector(settingsChanged)
        stack.addArrangedSubview(makeRow(label: "Palette:", control: palettePopup))

        // Pixel scale row
        pixelPopup.addItems(withTitles: [
            "Fine (2 px — Default)",
            "Classic (3 px)",
            "Chunky (4 px)"
        ])
        pixelPopup.target = self
        pixelPopup.action = #selector(settingsChanged)
        stack.addArrangedSubview(makeRow(label: "Pixel Size:", control: pixelPopup))

        for box in [rainCheckbox, clockCheckbox, todCheckbox, accentsCheckbox, outlinesCheckbox, slowPaceCheckbox] {
            box.target = self
            box.action = #selector(settingsChanged)
            stack.addArrangedSubview(box)
        }

        let buttonRow = NSStackView()
        buttonRow.orientation = .horizontal
        buttonRow.alignment = .centerY
        buttonRow.translatesAutoresizingMaskIntoConstraints = false

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        buttonRow.addArrangedSubview(spacer)

        let doneBtn = NSButton(title: "Done", target: self, action: #selector(closeSheet))
        doneBtn.keyEquivalent = "\r"
        doneBtn.bezelStyle = .rounded
        buttonRow.addArrangedSubview(doneBtn)

        stack.addArrangedSubview(buttonRow)
        buttonRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    private func makeRow(label: String, control: NSView) -> NSStackView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 10

        let lbl = NSTextField(labelWithString: label)
        lbl.alignment = .right
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.widthAnchor.constraint(equalToConstant: 82).isActive = true

        row.addArrangedSubview(lbl)
        row.addArrangedSubview(control)
        return row
    }

    func syncFromPrefs() {
        protagonistPopup.selectItem(at: max(0, min(2, prefs.protagonistMode)))
        palettePopup.selectItem(at: max(0, min(3, prefs.paletteMode)))
        let pxIndex = max(0, min(2, prefs.pixelScale - 2))
        pixelPopup.selectItem(at: pxIndex)
        rainCheckbox.state = prefs.enableRain ? .on : .off
        clockCheckbox.state = prefs.showClockBar ? .on : .off
        todCheckbox.state = prefs.timeOfDayWarmth ? .on : .off
        accentsCheckbox.state = prefs.enableAccents ? .on : .off
        outlinesCheckbox.state = prefs.enableInkOutlines ? .on : .off
        slowPaceCheckbox.state = prefs.slowPace ? .on : .off
    }

    @objc private func settingsChanged() {
        prefs.protagonistMode = protagonistPopup.indexOfSelectedItem
        prefs.paletteMode = palettePopup.indexOfSelectedItem
        prefs.pixelScale = pixelPopup.indexOfSelectedItem + 2
        prefs.enableRain = (rainCheckbox.state == .on)
        prefs.showClockBar = (clockCheckbox.state == .on)
        prefs.timeOfDayWarmth = (todCheckbox.state == .on)
        prefs.enableAccents = (accentsCheckbox.state == .on)
        prefs.enableInkOutlines = (outlinesCheckbox.state == .on)
        prefs.slowPace = (slowPaceCheckbox.state == .on)
        onChanged()
    }

    @objc private func closeSheet() {
        settingsChanged()
        if let parent = window.sheetParent {
            parent.endSheet(window)
        } else {
            window.orderOut(nil)
        }
    }
}
