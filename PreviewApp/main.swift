import Cocoa

final class PreviewWindow: NSWindow {
    weak var saverView: TokyoNightView?

    override func keyDown(with event: NSEvent) {
        // Never intercept system shortcuts like Cmd+Space, Cmd+Q, etc.
        if !event.modifierFlags.intersection([.command, .control, .option]).isEmpty {
            super.keyDown(with: event)
            return
        }
        guard let chars = event.charactersIgnoringModifiers?.lowercased() else {
            super.keyDown(with: event)
            return
        }
        switch chars {
        case " ":
            saverView?.jumpToNextScene()
        case "1":
            saverView?.setPaletteMode(0)
        case "2":
            saverView?.setPaletteMode(1)
        case "3":
            saverView?.setPaletteMode(2)
        case "4":
            saverView?.setPaletteMode(3)
        case "r":
            saverView?.toggleRain()
        case "t":
            saverView?.toggleClockBar()
        case "c":
            saverView?.cycleProtagonist()
        case "o":
            if let sheet = saverView?.configureSheet {
                beginSheet(sheet)
            }
        case "f":
            toggleFullScreen(nil)
        case "q":
            NSApp.terminate(nil)
        default:
            super.keyDown(with: event)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: PreviewWindow?
    private var saverView: TokyoNightView?
    private var timer: Timer?

    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Hide Tokyo Night Preview", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Tokyo Night Preview", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu

        let windowMenuItem = NSMenuItem()
        mainMenu.addItem(windowMenuItem)

        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenuItem.submenu = windowMenu

        NSApp.mainMenu = mainMenu
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMainMenu()
        let rect = NSRect(x: 0, y: 0, width: 1280, height: 720)
        let win = PreviewWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.collectionBehavior = [.fullScreenPrimary]
        win.title = "Tokyo Night Dither — [Space: Next | 1–4: Palette | R: Rain | T: Clock | C: Character | O: Options | F: Fullscreen]"
        win.center()

        guard let view = TokyoNightView(frame: rect, isPreview: false) else {
            NSApp.terminate(nil)
            return
        }
        view.autoresizingMask = [.width, .height]
        win.contentView = view
        win.saverView = view
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        view.startAnimation()
        let t = Timer.scheduledTimer(withTimeInterval: view.animationTimeInterval, repeats: true) { [weak view] _ in
            view?.animateOneFrame()
        }
        RunLoop.main.add(t, forMode: .common)

        self.window = win
        self.saverView = view
        self.timer = t
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
