import GameController
import CoreHaptics
import AppKit

/// Suporte a controles: DualShock 4, DualSense, Xbox e qualquer controle MFi (GameController.framework).
/// DualShock: D-pad/analógico esquerdo movem · ✕ começa/continua · OPTIONS pausa
///            ▢ dificuldade A/B · ○ IA · SHARE visual · △ som · L1/R1 trocam o jogo no título · luz e vibração reagem ao jogo.
final class Gamepad {
    private var prevDir: Dir = .none
    private var prev: [String: Bool] = [:]
    private var haptics: CHHapticEngine?
    private var lightColor: NSColor?
    private var flashUntil = Date.distantPast
    private weak var connected: GCController?

    init() {
        NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] n in
            guard let c = n.object as? GCController else { return }
            self?.attach(c)
        }
        NotificationCenter.default.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            self?.haptics = nil; self?.connected = nil
        }
        GCController.startWirelessControllerDiscovery {}
        if let c = GCController.controllers().first { attach(c) }
    }

    private func attach(_ c: GCController) {
        connected = c
        lightColor = nil
        haptics = c.haptics?.createEngine(withLocality: .default)
        haptics?.isAutoShutdownEnabled = true
        try? haptics?.start()
    }

    var controller: GCController? { connected ?? GCController.current ?? GCController.controllers().first }
    var name: String? { controller?.vendorName }

    /// Detecta a borda de subida de um botão (pressionou agora).
    private func pressed(_ key: String, _ b: GCControllerButtonInput?) -> Bool {
        let now = b?.isPressed ?? false
        defer { prev[key] = now }
        return now && !(prev[key] ?? false)
    }

    func poll(_ g: GameScene) {
        guard let c = controller, let p = c.extendedGamepad else { return }
        if connected == nil { attach(c) }
        let x = p.dpad.xAxis.value + p.leftThumbstick.xAxis.value
        let y = p.dpad.yAxis.value + p.leftThumbstick.yAxis.value
        var d = Dir.none
        if abs(x) > 0.45 || abs(y) > 0.45 { d = abs(x) > abs(y) ? (x > 0 ? .right : .left) : (y > 0 ? .up : .down) }
        let newDir = d != prevDir
        prevDir = d

        let cross = pressed("a", p.buttonA)
        let square = pressed("x", p.buttonX)
        let triangle = pressed("y", p.buttonY)
        let circle = pressed("b", p.buttonB)
        let options = pressed("menu", p.buttonMenu)
        let l1 = pressed("l1", p.leftShoulder)
        let r1 = pressed("r1", p.rightShoulder)
        let share = pressed("share", p.buttonOptions)
        if share { g.toggleStyle() }

        if triangle { g.synth.muted.toggle(); g.refreshHUD() }

        switch g.state {
        case .title:
            var changed = false
            if newDir && d == .left || l1 { g.game = g.game == 1 ? 8 : g.game - 1; changed = true }
            if newDir && d == .right || r1 { g.game = g.game == 8 ? 1 : g.game + 1; changed = true }
            if newDir && (d == .up || d == .down) { g.twoPlayers.toggle(); changed = true }
            if square { g.difficultyB.toggle(); changed = true }
            if circle { g.toggleAI() }
            if changed { g.synth.click(); g.refreshTitle(); g.refreshHUD() }
            if cross || options { g.startGame() }
        case .gameOver:
            if cross || options { g.showTitle() }
        default:
            if options || (g.gamePaused && cross) { g.togglePause() }
            if g.gamePaused && circle { g.gamePaused = false; g.showTitle(); return }
            if d != .none && !g.gamePaused { g.desired = d }
        }

        if Date() > flashUntil, let want = lightColor { applyLight(want) }
    }

    // MARK: luz (barra de LED do DualShock / DualSense)
    func setLight(_ c: NSColor) {
        guard lightColor != c else { return }
        lightColor = c
        if Date() > flashUntil { applyLight(c) }
    }
    func flashLight(_ c: NSColor) {
        flashUntil = Date().addingTimeInterval(1.2)
        applyLight(c)
    }
    private func applyLight(_ c: NSColor) {
        guard let light = controller?.light, let rgb = c.usingColorSpace(.sRGB) else { return }
        light.color = GCColor(red: Float(rgb.redComponent), green: Float(rgb.greenComponent), blue: Float(rgb.blueComponent))
    }

    // MARK: vibração
    func rumble(intensity: Float, sharpness: Float, duration: Double) {
        guard let h = haptics else { return }
        let ev = CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)],
            relativeTime: 0, duration: duration)
        if let pattern = try? CHHapticPattern(events: [ev], parameters: []),
           let player = try? h.makePlayer(with: pattern) {
            try? h.start()
            try? player.start(atTime: CHHapticTimeImmediate)
        }
    }
}
