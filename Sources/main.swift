import AppKit
import SpriteKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!

    func applicationDidFinishLaunching(_ note: Notification) {
        let size = CGSize(width: 1280, height: 800)
        window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        window.title = "Glutão Neon"
        window.titlebarAppearsTransparent = true
        window.backgroundColor = .black
        window.contentAspectRatio = size
        window.collectionBehavior = [.fullScreenPrimary]
        window.minSize = NSSize(width: 640, height: 400)

        let view = SKView(frame: NSRect(origin: .zero, size: size))
        view.preferredFramesPerSecond = 120          // ProMotion / monitores de alta taxa
        view.ignoresSiblingOrder = true
        view.shouldCullNonVisibleNodes = true
        let scene = GameScene(size: size)
        scene.scaleMode = .aspectFit
        view.presentScene(scene)
        window.contentView = view
        window.center()
        window.setFrameAutosaveName("GlutaoNeonMain")
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(scene)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

func buildMenu() -> NSMenu {
    let main = NSMenu()
    let appItem = NSMenuItem(); main.addItem(appItem)
    let appMenu = NSMenu()
    appMenu.addItem(withTitle: "Sobre o Glutão Neon", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
    appMenu.addItem(.separator())
    appMenu.addItem(withTitle: "Ocultar", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    appMenu.addItem(withTitle: "Sair do Glutão Neon", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    appItem.submenu = appMenu
    let viewItem = NSMenuItem(); main.addItem(viewItem)
    let viewMenu = NSMenu(title: "Visualizar")
    viewMenu.addItem(withTitle: "Tela Cheia", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
    viewItem.submenu = viewMenu
    return main
}

if let i = CommandLine.arguments.firstIndex(of: "--selftest") {
    let g = CommandLine.arguments.count > i + 1 ? Int(CommandLine.arguments[i + 1]) ?? 1 : 1
    GameScene(size: CGSize(width: 1280, height: 800)).runSelfTest(seconds: 900, game: g)
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.mainMenu = buildMenu()
app.run()
