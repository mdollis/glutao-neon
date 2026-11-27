import SpriteKit
import GameController

// MARK: - Regras (fiéis ao Pac-Man do Atari 2600, 1982)
//
// • 8 variações de jogo: 2 velocidades do jogador × 4 velocidades das sentinelas (manual do 2600).
//     Jogos 1–4: jogador lento · Jogos 5–8: jogador rápido (e sentinelas um pouco mais rápidas,
//     o que torna o Jogo 6 o mais difícil, como diz o manual). Jogos 3 e 7: "para crianças".
// • Chave de dificuldade A/B: em B o efeito do energizador e a vitamina duram mais.
// • Pontos: pastilha 1 · energizador 5 · sentinelas 20/40/80/160 em sequência · vitamina 100.
// • A cada rodada as sentinelas ficam mais rápidas; o jogador mantém sempre a mesma velocidade.
// • Vida extra a cada labirinto completo. Túneis nas bordas de cima/baixo.
// • A vitamina aparece periodicamente logo abaixo do ninho.
// • 1 ou 2 jogadores alternando a cada vida perdida (o jogador 1 começa).

struct Rules {
    static let startingLives = 4
    static let maxLives = 9
    static let dotPoints = 1, powerPoints = 5, bonusPoints = 100
    static let enemyPoints = [20, 40, 80, 160]
    static let playerSpeed: [Double] = [6.6, 8.0]            // casas/s: lento, rápido
    static let enemyTiers: [Double] = [6.1, 7.0, 4.2, 5.2]   // jogos 1/5 trote · 2/6 corrida · 3/7 rastejar · 4/8 caminhada
    static let tierNames = ["TROTE", "CORRIDA", "RASTEJANDO", "CAMINHADA"]
    static let enemyRoundStep = 0.25, enemyRoundCap = 2.5
    static let bonusAtDots = [70, 170]

    static func playerSpeed(game: Int) -> Double { playerSpeed[game >= 5 ? 1 : 0] }
    static func enemySpeed(game: Int, round: Int) -> Double {
        let base = enemyTiers[(game - 1) % 4] * (game >= 5 ? 1.18 : 1)
        return base + min(enemyRoundCap, Double(round - 1) * enemyRoundStep)
    }
    static func frightTime(round: Int, difficultyB: Bool) -> Double {
        difficultyB ? max(2, 7.5 - 0.5 * Double(round - 1)) : max(1, 5 - 0.5 * Double(round - 1))
    }
    static func bonusTime(difficultyB: Bool) -> Double { difficultyB ? 10 : 7 }
    // Ciclo caça/recuo do modo FLIPERAMA (segundos): recuo, caça, recuo, caça, ... e depois caça para sempre.
    static func modeSchedule(round: Int) -> [Double] {
        if round == 1 { return [7, 20, 7, 20, 5, 20, 5] }
        if round <= 4 { return [7, 20, 7, 20, 5, 1033, 1.0 / 60] }
        return [5, 20, 5, 20, 5, 1037, 1.0 / 60]
    }
    static let cornerWindow = 0.35          // curva antecipada: até ~1/3 de casa antes/depois do cruzamento
    static let dotStall = 1.0 / 60, powerStall = 3.0 / 60   // o jogador "perde" quadros ao comer
    static func chaseBias(round: Int) -> Double { min(0.92, 0.6 + 0.05 * Double(round - 1)) }
    static func releaseInterval(round: Int) -> Double { max(0.8, 3.5 - 0.35 * Double(round - 1)) }
}

struct Mover {
    var tile: Tile
    var dir: Dir = .none
    var t: Double = 0
    var pos: (x: Double, y: Double) { (Double(tile.x) + Double(dir.dx) * t, Double(tile.y) + Double(dir.dy) * t) }
    /// Casa "ocupada" (a mais próxima do centro).
    func nearest(_ maze: Maze) -> Tile { t < 0.5 ? tile : maze.wrap(tile + dir) }
    mutating func reverse(_ maze: Maze) {
        guard dir != .none else { return }
        tile = maze.wrap(tile + dir); dir = dir.opposite; t = 1 - t
    }
}

final class PlayerState {
    var score = 0
    var lives = Rules.startingLives
    var round = 1
    var dots: Set<Tile> = []
    var powers: Set<Tile> = []
    var eaten = 0
    init(_ maze: Maze) { resetMaze(maze) }
    func resetMaze(_ maze: Maze) {
        dots = Set(maze.dotTiles); powers = Set(maze.powerTiles); eaten = 0
    }
}

final class Enemy {
    enum Mode { case nest, leaving, active, eaten, entering }
    let index: Int
    let node: EnemyNode
    let trail: SKEmitterNode
    var mode: Mode = .nest
    var m = Mover(tile: Tile(x: 15, y: 6))
    var fx = 15.0, fy = 8.5
    var release = 0.0
    var frightened = false
    init(index: Int, node: EnemyNode, trail: SKEmitterNode) { self.index = index; self.node = node; self.trail = trail }
    var pos: (x: Double, y: Double) {
        switch mode { case .nest, .leaving, .entering: return (fx, fy); default: return m.pos }
    }
}

final class GameScene: SKScene {
    enum State { case title, ready, playing, dying, clearing, gameOver }

    let maze = Maze()
    let synth = Synth()
    let tile: CGFloat = 36
    var origin = CGPoint.zero

    // Camadas
    let world = SKEffectNode()
    let mazeLayer = SKNode()
    let dotLayer = SKNode()
    let actorLayer = SKNode()
    let hudLayer = SKNode()
    let overlay = SKNode()
    var background: SKSpriteNode!
    var wallFill: SKShapeNode!
    var wallGlow: SKShapeNode!
    var wallLine: SKShapeNode!

    // Atores
    var playerNode: PlayerNode!
    var playerTrail: SKEmitterNode!
    var player = Mover(tile: Tile(x: 15, y: 13))
    var desired: Dir = .none
    var enemies: [Enemy] = []
    var dotNodes: [Tile: SKSpriteNode] = [:]
    var bonusNode: SKNode!

    // Estado de jogo
    var state: State = .title
    var gamePaused = false
    var stateTimer = 0.0
    var game = max(1, min(8, UserDefaults.standard.integer(forKey: "game") == 0 ? 1 : UserDefaults.standard.integer(forKey: "game")))
    var difficultyB = !UserDefaults.standard.bool(forKey: "diffA")
    var twoPlayers = false
    var players: [PlayerState] = []
    var current = 0
    var frightTimer = 0.0
    var combo = 0
    var bonusTimer = 0.0
    var bonusSpawned = 0
    var elapsed = 0.0
    var hitPause = 0.0
    var lastTime: TimeInterval = 0
    var highScore = UserDefaults.standard.integer(forKey: "highScore")
    var ps: PlayerState { players[current] }
    let pad = Gamepad()

    // Opções (salvas entre sessões)
    enum AIMode { case arcade, atari }
    var aiMode: AIMode = UserDefaults.standard.bool(forKey: "aiAtari") ? .atari : .arcade
    var style: VisualStyle = VisualStyle(rawValue: UserDefaults.standard.string(forKey: "style") ?? "")
        ?? (UserDefaults.standard.bool(forKey: "retro") ? .retro : .neon)

    // Movimento estilo fliperama
    var stall = 0.0
    var cornerOffset = CGVector.zero      // em casas; decai até zero (suaviza a curva antecipada)
    var chompDist = 0.0
    var lastPlayerPos = (x: 0.0, y: 0.0)

    // Ciclo caça/recuo
    var scatter = true
    var modeIndex = 0
    var modeClock = 0.0
    var retroWalls: SKShapeNode!
    var scanlines: SKSpriteNode!

    // HUD
    var scoreLabel: [SKLabelNode] = []
    var highLabel: SKLabelNode!
    var infoLabel: SKLabelNode!
    var livesNode = SKNode()
    var centerLabel: SKLabelNode!
    var subLabel: SKLabelNode!
    var titleNode = SKNode()
    var titleOptions: SKLabelNode!
    var titleDemo: [SKNode] = []
    var selfTest = false

    // MARK: - Montagem

    override func didMove(to view: SKView) {
        backgroundColor = .black
        let mw = CGFloat(maze.w) * tile, mh = CGFloat(maze.h) * tile
        origin = CGPoint(x: (size.width - mw) / 2, y: 18)

        background = SKSpriteNode(color: .black, size: size)
        background.anchorPoint = .zero
        background.zPosition = -10
        let shader = SKShader(source: Self.backgroundShader)
        shader.uniforms = [SKUniform(name: "u_tint", vectorFloat3: SIMD3<Float>(0.18, 0.48, 1.0))]
        background.shader = shader
        addChild(background)

        world.filter = CIFilter(name: "CIBloom", parameters: [kCIInputRadiusKey: 9.0, kCIInputIntensityKey: 0.85])
        world.shouldEnableEffects = true
        world.shouldCenterFilter = false
        addChild(world)
        for (i, l) in [mazeLayer, dotLayer, actorLayer, hudLayer, overlay].enumerated() {
            l.zPosition = CGFloat(i * 10); world.addChild(l)
        }

        let path = MazeArt.wallPath(maze, tile: tile) { [unowned self] x, y in self.scenePoint(x, y) }
        wallFill = SKShapeNode(path: path); wallFill.lineWidth = 0
        wallGlow = SKShapeNode(path: path); wallGlow.fillColor = .clear; wallGlow.lineWidth = 7; wallGlow.alpha = 0.28
        wallLine = SKShapeNode(path: path); wallLine.fillColor = .clear; wallLine.lineWidth = 2.4
        for n in [wallFill!, wallGlow!, wallLine!] { n.isAntialiased = true; mazeLayer.addChild(n) }
        let rpath = MazeArt.wallPath(maze, tile: tile, rounded: false) { [unowned self] x, y in self.scenePoint(x, y) }
        retroWalls = SKShapeNode(path: rpath); retroWalls.fillColor = .clear; retroWalls.lineWidth = 3
        retroWalls.isAntialiased = false; retroWalls.lineJoin = .miter
        mazeLayer.addChild(retroWalls)
        scanlines = SKSpriteNode(color: .black, size: size)
        scanlines.anchorPoint = .zero; scanlines.zPosition = 500
        scanlines.shader = SKShader(source: """
        void main() {
            float l = step(0.5, fract(v_tex_coord.y * 266.0));
            vec2 d = (v_tex_coord - 0.5) * vec2(1.6, 1.0);
            float vig = smoothstep(0.55, 1.15, length(d));
            gl_FragColor = vec4(0.0, 0.0, 0.0, l * 0.22 + vig * 0.55);
        }
        """)
        addChild(scanlines)
        setMazeColor(Palette.mazes[0])

        playerNode = PlayerNode(tile: tile)
        playerTrail = FX.trail(color: Palette.player, target: actorLayer)
        playerTrail.zPosition = -1
        actorLayer.addChild(playerTrail)
        actorLayer.addChild(playerNode)

        for i in 0..<4 {
            let n = EnemyNode(tile: tile, color: Palette.enemies[i], emoji: Emoji.enemies[i])
            let tr = FX.trail(color: Palette.enemies[i], target: actorLayer)
            tr.particleBirthRate = 40; tr.zPosition = -1
            actorLayer.addChild(tr); actorLayer.addChild(n)
            enemies.append(Enemy(index: i, node: n, trail: tr))
        }

        bonusNode = makeBonus()
        bonusNode.position = scenePoint(Double(maze.bonusTile.x), Double(maze.bonusTile.y))
        bonusNode.isHidden = true
        actorLayer.addChild(bonusNode)

        buildHUD(mazeTop: origin.y + mh)
        buildTitle()
        players = [PlayerState(maze)]
        applyStyle()
        resetActors()
        showTitle()
    }

    static let backgroundShader = """
    void main() {
        vec2 uv = v_tex_coord;
        float t = u_time;
        vec2 p = uv * vec2(40.0, 25.0) + vec2(0.0, t * 0.15);
        vec2 g = abs(fract(p) - 0.5);
        float line = smoothstep(0.46, 0.5, max(g.x, g.y));
        float d = length((uv - 0.5) * vec2(1.6, 1.0));
        float vig = smoothstep(1.05, 0.15, d);
        float pulse = 0.75 + 0.25 * sin(t * 0.7 + uv.x * 3.0);
        vec3 base = mix(vec3(0.010, 0.008, 0.030), vec3(0.030, 0.012, 0.070), uv.y);
        vec3 col = base + u_tint * line * 0.09 * pulse * vig + u_tint * 0.05 * vig * vig;
        gl_FragColor = vec4(col, 1.0);
    }
    """

    func scenePoint(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: origin.x + (CGFloat(x) + 0.5) * tile, y: origin.y + (CGFloat(maze.h) - CGFloat(y) - 0.5) * tile)
    }

    func setMazeColor(_ c: NSColor) {
        retroWalls?.strokeColor = c
        wallFill.fillColor = c.withAlphaComponent(0.13)
        wallGlow.strokeColor = c
        wallLine.strokeColor = c.blended(withFraction: 0.35, of: .white) ?? c
        let ci = c.usingColorSpace(.sRGB) ?? c
        background.shader?.uniforms.first?.vectorFloat3Value =
            SIMD3<Float>(Float(ci.redComponent), Float(ci.greenComponent), Float(ci.blueComponent))
    }

    func applyStyle() {
        let retro = style == .retro
        wallFill.isHidden = retro; wallGlow.isHidden = retro; wallLine.isHidden = retro
        retroWalls.isHidden = !retro
        world.shouldEnableEffects = !retro
        background.shader = retro ? nil : background.shader ?? nil
        if retro { background.color = .black; background.shader = nil } else if background.shader == nil {
            let sh = SKShader(source: Self.backgroundShader)
            sh.uniforms = [SKUniform(name: "u_tint", vectorFloat3: SIMD3<Float>(0.18, 0.48, 1.0))]
            background.shader = sh
        }
        scanlines.isHidden = !retro
        playerNode.setStyle(style)
        for e in enemies { e.node.setStyle(style) }
        for n in titleDemo { (n as? PlayerNode)?.setStyle(style); (n as? EnemyNode)?.setStyle(style) }
        if titleOptions != nil { refreshTitle() }
        bonusNeon.isHidden = style != .neon; bonusRetro.isHidden = style != .retro
        bonusNode.children[2].isHidden = style != .emoji
        layoutDots(); refreshHUD()
        if !selfTest { UserDefaults.standard.set(style.rawValue, forKey: "style") }
    }

    var bonusNeon: SKNode { bonusNode.children[0] }
    var bonusRetro: SKNode { bonusNode.children[1] }

    func makeBonus() -> SKNode {
        let n = SKNode()
        let halo = SKSpriteNode(texture: Tex.glow, size: CGSize(width: tile * 2.4, height: tile * 2.4))
        halo.colorBlendFactor = 1; halo.color = NSColor(hex: 0xFFD040); halo.blendMode = .add; halo.alpha = 0.6
        let pill = SKShapeNode(rectOf: CGSize(width: tile * 0.85, height: tile * 0.42), cornerRadius: tile * 0.21)
        pill.fillColor = NSColor(hex: 0xFF9A1E); pill.strokeColor = NSColor(hex: 0xFFF0C0); pill.lineWidth = 2
        let half = SKShapeNode(rectOf: CGSize(width: tile * 0.42, height: tile * 0.42), cornerRadius: tile * 0.21)
        half.fillColor = NSColor(hex: 0xFFF2D0); half.strokeColor = .clear; half.position.x = tile * 0.21
        pill.addChild(half)
        let neonPart = SKNode(); neonPart.addChild(halo); neonPart.addChild(pill)
        let px = tile * 0.96 / 15
        let retroPart = SKSpriteNode(texture: Pixel.bonus, size: CGSize(width: px * 15, height: px * 15))
        retroPart.run(.repeatForever(.sequence([.wait(forDuration: 0.25), .run { [weak retroPart] in
            retroPart?.xScale *= -1 }])))
        let emojiPart = SKSpriteNode(texture: Emoji.texture(Emoji.bonus), size: CGSize(width: tile * 1.2, height: tile * 1.2))
        emojiPart.run(.repeatForever(.sequence([.rotate(toAngle: 0.25, duration: 0.3), .rotate(toAngle: -0.25, duration: 0.3)])))
        n.addChild(neonPart); n.addChild(retroPart); n.addChild(emojiPart)
        pill.run(.repeatForever(.rotate(byAngle: .pi * 2, duration: 2.2)))
        halo.run(.repeatForever(.sequence([.scale(to: 1.25, duration: 0.4), .scale(to: 0.9, duration: 0.4)])))
        return n
    }

    func label(_ text: String, size: CGFloat, color: NSColor = .white, bold: Bool = true) -> SKLabelNode {
        let l = SKLabelNode(fontNamed: bold ? "Menlo-Bold" : "Menlo")
        l.text = text; l.fontSize = size; l.fontColor = color
        l.verticalAlignmentMode = .center
        return l
    }

    func buildHUD(mazeTop: CGFloat) {
        let y = mazeTop + (size.height - mazeTop) / 2
        for i in 0..<2 {
            let l = label("", size: 24, color: Palette.player)
            l.horizontalAlignmentMode = i == 0 ? .left : .right
            l.position = CGPoint(x: i == 0 ? origin.x : size.width - origin.x, y: y + 12)
            hudLayer.addChild(l); scoreLabel.append(l)
        }
        highLabel = label("", size: 20, color: NSColor(hex: 0xFFD27A))
        highLabel.position = CGPoint(x: size.width / 2, y: y + 12)
        infoLabel = label("", size: 13, color: NSColor(white: 0.75, alpha: 1), bold: false)
        infoLabel.position = CGPoint(x: size.width / 2, y: y - 14)
        hudLayer.addChild(highLabel); hudLayer.addChild(infoLabel)
        livesNode.position = CGPoint(x: origin.x + 6, y: y - 14)
        hudLayer.addChild(livesNode)

        let c = scenePoint(15, 11)
        centerLabel = label("", size: 26, color: NSColor(hex: 0xFFE14D))
        centerLabel.position = c
        subLabel = label("", size: 18, color: Palette.player)
        subLabel.position = scenePoint(15, 6)
        overlay.addChild(centerLabel); overlay.addChild(subLabel)
    }

    func buildTitle() {
        let panel = SKShapeNode(rectOf: CGSize(width: 820, height: 470), cornerRadius: 28)
        panel.fillColor = NSColor(white: 0, alpha: 0.82)
        panel.strokeColor = NSColor(hex: 0x3DFFB4, alpha: 0.6); panel.lineWidth = 2
        titleNode.addChild(panel)
        let t = label("GLUTÃO NEON", size: 68, color: Palette.player)
        t.position = CGPoint(x: 0, y: 160)
        t.run(.repeatForever(.sequence([.scale(to: 1.04, duration: 0.9), .scale(to: 1.0, duration: 0.9)])))
        titleNode.addChild(t)
        let s = label("um labirinto de perseguição · regras clássicas do Atari 2600", size: 15,
                      color: NSColor(white: 0.8, alpha: 1), bold: false)
        s.position = CGPoint(x: 0, y: 108)
        titleNode.addChild(s)
        titleOptions = label("", size: 20)
        titleOptions.numberOfLines = 0
        titleOptions.position = CGPoint(x: 0, y: 0)
        titleNode.addChild(titleOptions)
        let help = label("ENTER/✕ começar  ←/→ jogo  ↑/↓ jogadores  D/▢ dificuldade  I/○ IA  V/SHARE visual  M/△ som\n"
                         + "Setas/WASD/DualShock movem · ESC/OPTIONS pausa · ⌘F tela cheia · ⌘Q sair",
                         size: 13, color: NSColor(white: 0.7, alpha: 1), bold: false)
        help.numberOfLines = 0
        help.position = CGPoint(x: 0, y: -185)
        titleNode.addChild(help)
        // demonstração dos personagens (com nomes e personalidades do modo FLIPERAMA)
        let demo = PlayerNode(tile: tile); demo.position = CGPoint(x: -230, y: -100)
        demo.run(.repeatForever(.customAction(withDuration: 10) { n, t in
            (n as? PlayerNode)?.update(dir: .right, chomp: abs(sin(Double(t) * 7)), time: Double(t))
        }))
        titleNode.addChild(demo); titleDemo.append(demo)
        let names = ["BRASA\ntímida", "AMETISTA\nembosca", "LIMA\nflanqueia", "ÂMBAR\npersegue"]
        for i in 0..<4 {
            let e = EnemyNode(tile: tile, color: Palette.enemies[i], emoji: Emoji.enemies[i])
            e.position = CGPoint(x: -120 + CGFloat(i) * 110, y: -92)
            e.run(.repeatForever(.customAction(withDuration: 10) { n, t in
                (n as? EnemyNode)?.update(move: CGVector(dx: -1, dy: 0), time: Double(t), phase: Double(i), tremble: false)
            }))
            titleNode.addChild(e); titleDemo.append(e)
            let l = label(names[i], size: 11, color: Palette.enemies[i], bold: false)
            l.numberOfLines = 0; l.position = CGPoint(x: e.position.x, y: -132)
            titleNode.addChild(l)
        }
        titleNode.position = CGPoint(x: size.width / 2, y: origin.y + CGFloat(maze.h) * tile / 2)
        titleNode.zPosition = 100
        overlay.addChild(titleNode)
    }

    func refreshTitle() {
        saveOptions()
        let tier = Rules.tierNames[(game - 1) % 4]
        let spd = game >= 5 ? "RÁPIDO" : "LENTO"
        let kids = (game == 3 || game == 7) ? "  (infantil)" : (game == 6 ? "  (o mais difícil)" : "")
        titleOptions.text = "JOGO  ◀ \(game) ▶\(kids)\n"
            + "Jogador \(spd) · Sentinelas: \(tier)\n"
            + "\(twoPlayers ? "2 JOGADORES" : "1 JOGADOR")   ·   DIFICULDADE \(difficultyB ? "B (fácil)" : "A (difícil)")\n"
            + "IA \(aiMode == .arcade ? "FLIPERAMA (personalidades)" : "ATARI 2600")   ·   VISUAL \(style == .neon ? "NEON" : style == .retro ? "RETRÔ" : "EMOJI")"
    }

    // MARK: - Fluxo de estados

    func showTitle() {
        state = .title
        synth.setLoop(.none)
        titleNode.isHidden = false
        centerLabel.text = ""; subLabel.text = ""
        refreshTitle(); refreshHUD()
    }

    func startGame() {
        titleNode.isHidden = true
        players = (0..<(twoPlayers ? 2 : 1)).map { _ in PlayerState(maze) }
        current = 0
        setMazeColor(Palette.mazes[0])
        layoutDots(); resetActors(); refreshHUD()
        synth.start()
        enterReady(duration: 4.2)
    }

    func enterReady(duration: Double) {
        state = .ready; stateTimer = duration
        synth.setLoop(.none)
        centerLabel.text = "PRONTO!"
        subLabel.text = twoPlayers ? "JOGADOR \(current + 1)" : ""
        playerNode.isHidden = false; playerNode.setScale(1); playerNode.zRotation = 0; playerNode.alpha = 1
        for e in enemies { e.node.isHidden = false }
    }

    func resetActors() {
        player = Mover(tile: maze.playerStart, dir: .none, t: 0)
        desired = .none
        stall = 0; cornerOffset = .zero
        scatter = aiMode == .arcade; modeIndex = 0; modeClock = 0
        frightTimer = 0; combo = 0
        bonusTimer = 0; bonusNode.isHidden = true
        let interval = Rules.releaseInterval(round: ps.round)
        for e in enemies {
            e.frightened = false
            if e.index == 0 {
                e.mode = .active
                e.m = Mover(tile: maze.outsideDoor, dir: .left, t: 0)
            } else {
                e.mode = .nest
                e.fx = maze.nestSlots[e.index - 1]; e.fy = 8.5
                e.release = Double(e.index) * interval
            }
        }
        syncNodes(dt: 0)
        playerTrail.resetSimulation()
        for e in enemies { e.trail.resetSimulation() }
    }

    func layoutDots() {
        dotLayer.removeAllChildren(); dotNodes = [:]
        let retro = style == .retro
        let px = tile * 0.96 / 15
        for t in ps.dots {
            let s = retro ? SKSpriteNode(color: Palette.dot, size: CGSize(width: px * 2, height: px * 2))
                          : SKSpriteNode(texture: Tex.glow, size: CGSize(width: tile * 0.42, height: tile * 0.42))
            if !retro { s.color = Palette.dot; s.colorBlendFactor = 1; s.blendMode = .add }
            s.position = scenePoint(Double(t.x), Double(t.y))
            dotLayer.addChild(s); dotNodes[t] = s
        }
        for t in ps.powers {
            if style == .emoji {   // energizador 💊
                let s = SKSpriteNode(texture: Emoji.texture(Emoji.power), size: CGSize(width: tile * 1.1, height: tile * 1.1))
                s.position = scenePoint(Double(t.x), Double(t.y))
                s.run(.repeatForever(.group([
                    .sequence([.scale(to: 0.8, duration: 0.25), .scale(to: 1.05, duration: 0.25)]),
                    .sequence([.rotate(toAngle: 0.35, duration: 0.5), .rotate(toAngle: -0.35, duration: 0.5)])])))
                dotLayer.addChild(s); dotNodes[t] = s
                continue
            }
            if retro {   // energizador retrô: círculo de pixels piscando
                let s = SKSpriteNode(texture: Pixel.power, size: CGSize(width: px * 15, height: px * 15))
                s.position = scenePoint(Double(t.x), Double(t.y))
                s.run(.repeatForever(.sequence([.wait(forDuration: 0.17), .hide(), .wait(forDuration: 0.17), .unhide()])))
                dotLayer.addChild(s); dotNodes[t] = s
                continue
            }
            let s = SKSpriteNode(texture: Tex.glow, size: CGSize(width: tile * 1.15, height: tile * 1.15))
            s.color = Palette.power; s.colorBlendFactor = 1; s.blendMode = .add
            s.position = scenePoint(Double(t.x), Double(t.y))
            s.run(.repeatForever(.sequence([.scale(to: 0.7, duration: 0.25), .scale(to: 1.0, duration: 0.25)])))
            let core = SKShapeNode(circleOfRadius: tile * 0.17)
            core.fillColor = NSColor(hex: 0xFFE6F8); core.strokeColor = .clear
            s.addChild(core)
            dotLayer.addChild(s); dotNodes[t] = s
        }
        setMazeColor(Palette.mazes[(ps.round - 1) % Palette.mazes.count])
    }

    func refreshHUD() {
        for i in 0..<2 {
            if i < players.count {
                let p = players[i]
                scoreLabel[i].text = "\(i + 1)UP  \(p.score)"
                scoreLabel[i].alpha = (i == current || state == .title) ? 1 : 0.45
            } else { scoreLabel[i].text = "" }
        }
        highLabel.text = "RECORDE \(max(highScore, players.map(\.score).max() ?? 0))"
        let rnd = players.isEmpty ? 1 : ps.round
        infoLabel.text = "RODADA \(rnd)   ·   JOGO \(game)   ·   DIFICULDADE \(difficultyB ? "B" : "A")   ·   IA \(aiMode == .arcade ? "FLIPERAMA" : "2600")"
            + (synth.muted ? "   ·   SEM SOM" : "")
        livesNode.removeAllChildren()
        let reserves = state == .title ? 0 : max(0, ps.lives - 1)
        for i in 0..<reserves {
            let o = style == .emoji
                ? SKSpriteNode(texture: Emoji.texture(Emoji.player), size: CGSize(width: 20, height: 20))
                : SKSpriteNode(texture: Tex.orb(NSColor(hex: 0xD8FFF0), Palette.playerDeep), size: CGSize(width: 18, height: 18))
            o.position = CGPoint(x: CGFloat(i) * 24, y: 0)
            livesNode.addChild(o)
        }
    }

    // MARK: - Laço principal

    override func update(_ currentTime: TimeInterval) {
        var dt = lastTime == 0 ? 0 : currentTime - lastTime
        lastTime = currentTime
        dt = min(dt, 1.0 / 20)
        pollController()
        if gamePaused { return }
        if hitPause > 0 { hitPause -= dt; return }
        elapsed += dt

        switch state {
        case .title:
            syncNodes(dt: dt)
        case .ready:
            stateTimer -= dt
            syncNodes(dt: dt)
            if stateTimer <= 0 {
                state = .playing; centerLabel.text = ""; subLabel.text = ""
            }
        case .playing:
            // sub-passos fixos: simulação estável em qualquer taxa de quadros (até 120 Hz no ProMotion)
            var remaining = dt
            while remaining > 0 && state == .playing {
                let h = min(remaining, 1.0 / 240)
                simulate(h)
                remaining -= h
            }
            syncNodes(dt: dt)
        case .dying:
            stateTimer -= dt
            if stateTimer <= 0 { afterDeath() }
        case .clearing:
            stateTimer -= dt
            let phase = Int(stateTimer * 6)
            setMazeColor(phase % 2 == 0 ? .white : Palette.mazes[(ps.round - 1) % Palette.mazes.count])
            if stateTimer <= 0 { nextRound() }
        case .gameOver:
            stateTimer -= dt
            if stateTimer <= 0 { showTitle() }
        }
    }

    func simulate(_ dt: Double) {
        // energizador
        if frightTimer > 0 {
            frightTimer -= dt
            if frightTimer <= 0 { for e in enemies { e.frightened = false } }
        }
        if bonusTimer > 0 {
            bonusTimer -= dt
            if bonusTimer <= 0 { bonusNode.isHidden = true }
        }

        // ciclo caça/recuo (modo FLIPERAMA) — o relógio para enquanto as sentinelas estão vulneráveis
        if aiMode == .arcade && frightTimer <= 0 {
            let sched = Rules.modeSchedule(round: ps.round)
            if modeIndex < sched.count {
                modeClock += dt
                if modeClock >= sched[modeIndex] {
                    modeClock = 0; modeIndex += 1
                    scatter = modeIndex % 2 == 0
                    for e in enemies where e.mode == .active { e.m.reverse(maze) }   // todas dão meia-volta na troca
                }
            }
        }

        // jogador (velocidade constante por toda a partida, como no 2600)
        if stall > 0 {
            stall -= dt          // "engasga" um quadro a cada pastilha, como no fliperama
        } else {
            if desired != .none, desired == player.dir.opposite { player.reverse(maze) }
            corner()
            step(&player, dist: Rules.playerSpeed(game: game) * dt) { [unowned self] t, cur in
                if self.desired != .none, self.maze.open(t + self.desired) { return self.desired }
                if cur != .none, self.maze.open(t + cur) { return cur }
                return .none
            }
        }
        eatAt(player.nearest(maze))
        if state != .playing { return }

        // sentinelas
        let base = Rules.enemySpeed(game: game, round: ps.round)
        let anyEyes = enemies.contains { $0.mode == .eaten || $0.mode == .entering }
        for e in enemies {
            switch e.mode {
            case .nest:
                e.fy = 8.5 + 0.28 * sin(elapsed * 5 + Double(e.index))
                e.release -= dt
                if e.release <= 0 { e.mode = .leaving }
            case .leaving:
                let v = 3.5 * dt
                if abs(e.fx - 15) > 0.01 {
                    e.fx += max(-v, min(v, 15 - e.fx))
                } else {
                    e.fx = 15; e.fy -= v
                    if e.fy <= 6 {
                        e.mode = .active
                        e.m = Mover(tile: maze.outsideDoor, dir: Bool.random() ? .left : .right, t: 0)
                    }
                }
            case .entering:
                e.fy += 9 * dt
                if e.fy >= 8.5 { e.fy = 8.5; e.frightened = false; e.mode = .leaving }
            case .eaten:
                step(&e.m, dist: 13 * dt) { [unowned self] t, _ in
                    if t == self.maze.outsideDoor { return .none }
                    var best = Dir.none, bd = Int.max
                    for d in Dir.moves {
                        let n = self.maze.wrap(t + d)
                        guard self.maze.open(n) else { continue }
                        let v = self.maze.homeDistance[n.y][n.x]
                        if v < bd { bd = v; best = d }
                    }
                    return best
                }
                if e.m.tile == maze.outsideDoor && e.m.t == 0 {
                    e.mode = .entering; e.fx = 15; e.fy = 6
                }
            case .active:
                var spd = e.frightened ? base * 0.55 : base
                if maze.isTunnel(e.m.tile) { spd *= 0.6 }
                var mv = e.m   // cópia: a IA lê posições de outras sentinelas durante a decisão
                step(&mv, dist: spd * dt) { [unowned self] t, cur in self.chooseDir(e, at: t, cur: cur) }
                e.m = mv
            }
        }
        synth.setLoop(anyEyes ? .eyes : (frightTimer > 0 ? .frightened : .alarm))
        pad.setLight(frightTimer > 0 ? Palette.frightened : Palette.player)

        // colisões
        let pp = player.pos
        for e in enemies where e.mode == .active {
            let ep = e.pos
            let dx = ep.x - pp.x, dy = ep.y - pp.y
            if dx * dx + dy * dy < 0.6 * 0.6 {
                if e.frightened { eatEnemy(e) } else { die(); return }
            }
        }
    }

    /// Movimento casa-a-casa com decisão em cada centro de casa.
    func step(_ m: inout Mover, dist: Double, choose: (Tile, Dir) -> Dir) {
        var d = dist, guardN = 0
        while d > 1e-9 && guardN < 6 {
            guardN += 1
            if m.dir == .none {
                let nd = choose(m.tile, .none)
                if nd == .none { return }
                m.dir = nd; m.t = 0
            }
            let rem = 1 - m.t
            if d < rem { m.t += d; return }
            d -= rem
            m.tile = maze.wrap(m.tile + m.dir); m.t = 0
            m.dir = choose(m.tile, m.dir)
        }
    }

    /// IA estilo 2600: perseguição com boa dose de imprevisibilidade (sem personalidades distintas).
    /// Curva antecipada: virar um pouco antes (ou logo depois) do cruzamento, sem parar.
    func corner() {
        guard desired != .none, player.dir != .none, desired != player.dir, desired != player.dir.opposite else { return }
        let before = player.pos
        let next = maze.wrap(player.tile + player.dir)
        if player.t >= 1 - Rules.cornerWindow, maze.open(next + desired) {
            player = Mover(tile: next, dir: desired, t: 0)
        } else if player.t <= Rules.cornerWindow, maze.open(player.tile + desired) {
            player = Mover(tile: player.tile, dir: desired, t: 0)
        } else { return }
        let after = player.pos
        if abs(before.x - after.x) < 2 && abs(before.y - after.y) < 2 {   // ignora salto de túnel
            cornerOffset.dx += CGFloat(before.x - after.x); cornerOffset.dy += CGFloat(before.y - after.y)
        }
    }

    /// Alvo de cada sentinela no modo FLIPERAMA (personalidades).
    func arcadeTarget(_ e: Enemy) -> (Double, Double) {
        let p = player.nearest(maze), d = player.dir
        if scatter {
            let corners: [(Double, Double)] = [(Double(maze.w - 3), -3), (2, -3), (Double(maze.w - 1), Double(maze.h + 2)), (0, Double(maze.h + 2))]
            return corners[e.index]
        }
        switch e.index {
        case 0:   // Brasa: persegue de longe, mas foge para o canto dela quando chega perto (tímida)
            let q = e.pos
            let dist2 = pow(q.x - Double(p.x), 2) + pow(q.y - Double(p.y), 2)
            return dist2 > 64 ? (Double(p.x), Double(p.y)) : (Double(maze.w - 3), -3)
        case 1:   // Ametista: mira 4 casas à sua frente (emboscada)
            return (Double(p.x + 4 * d.dx), Double(p.y + 4 * d.dy))
        case 2:   // Lima: flanqueia usando a posição da perseguidora (Âmbar)
            let v = (Double(p.x + 2 * d.dx), Double(p.y + 2 * d.dy))
            let r = enemies[3].pos
            return (2 * v.0 - r.x, 2 * v.1 - r.y)
        default:  // Âmbar: vai direto em você
            return (Double(p.x), Double(p.y))
        }
    }

    func chooseDir(_ e: Enemy, at t: Tile, cur: Dir) -> Dir {
        var opts = Dir.moves.filter { $0 != cur.opposite && maze.open(t + $0) }
        if opts.isEmpty { opts = [cur.opposite] }
        if opts.count == 1 { return opts[0] }
        if aiMode == .arcade {
            if e.frightened { return opts.randomElement()! }
            let tg = arcadeTarget(e)
            // menor distância em linha reta; empate: cima, esquerda, baixo, direita
            return opts.min { a, b in
                let na = t + a, nb = t + b
                let da = pow(Double(na.x) - tg.0, 2) + pow(Double(na.y) - tg.1, 2)
                let db = pow(Double(nb.x) - tg.0, 2) + pow(Double(nb.y) - tg.1, 2)
                return da < db
            }!
        }
        let target = player.nearest(maze)
        func dist(_ d: Dir) -> Double {
            let n = t + d
            let dx = Double(n.x - target.x), dy = Double(n.y - target.y)
            return dx * dx + dy * dy
        }
        if e.frightened {
            return Double.random(in: 0..<1) < 0.5 ? opts.max { dist($0) < dist($1) }! : opts.randomElement()!
        }
        let bias = Rules.chaseBias(round: ps.round) - Double(e.index) * 0.06
        return Double.random(in: 0..<1) < bias ? opts.min { dist($0) < dist($1) }! : opts.randomElement()!
    }

    // MARK: - Eventos

    func eatAt(_ t: Tile) {
        if ps.dots.remove(t) != nil {
            addScore(Rules.dotPoints)
            ps.eaten += 1
            stall = Rules.dotStall
            synth.dot()
            if let n = dotNodes.removeValue(forKey: t) {
                n.removeAllActions(); n.run(.sequence([.group([.scale(to: 2.2, duration: 0.12), .fadeOut(withDuration: 0.12)]), .removeFromParent()]))
            }
            checkBonusSpawn()
        } else if ps.powers.remove(t) != nil {
            addScore(Rules.powerPoints)
            ps.eaten += 1
            stall = Rules.powerStall
            synth.power()
            pad.rumble(intensity: 0.5, sharpness: 0.5, duration: 0.12)
            if let n = dotNodes.removeValue(forKey: t) { n.removeFromParent() }
            spawnBurst(at: t, color: Palette.power, count: 40, speed: 160)
            frightTimer = Rules.frightTime(round: ps.round, difficultyB: difficultyB)
            combo = 0
            for e in enemies where e.mode != .eaten && e.mode != .entering {
                e.frightened = true
                if e.mode == .active { e.m.reverse(maze) }
            }
            checkBonusSpawn()
        }
        if !bonusNode.isHidden, t == maze.bonusTile {
            bonusNode.isHidden = true; bonusTimer = 0
            addScore(Rules.bonusPoints)
            synth.bonus()
            spawnBurst(at: t, color: NSColor(hex: 0xFFB030), count: 50, speed: 180)
            popup("\(Rules.bonusPoints)", at: t, color: NSColor(hex: 0xFFD27A))
        }
        if ps.dots.isEmpty && ps.powers.isEmpty { roundCleared() }
    }

    func checkBonusSpawn() {
        if Rules.bonusAtDots.contains(ps.eaten) {
            bonusNode.isHidden = false
            bonusNode.setScale(0.1); bonusNode.run(.scale(to: 1, duration: 0.25))
            bonusTimer = Rules.bonusTime(difficultyB: difficultyB)
        }
    }

    func eatEnemy(_ e: Enemy) {
        let pts = Rules.enemyPoints[min(combo, 3)]
        combo += 1
        addScore(pts)
        e.frightened = false
        e.mode = .eaten
        synth.eatEnemy()
        pad.rumble(intensity: 0.8, sharpness: 0.9, duration: 0.15)
        let ep = e.m.nearest(maze)
        spawnBurst(at: ep, color: Palette.frightened, count: 60, speed: 220)
        popup("\(pts)", at: ep, color: NSColor(hex: 0x8FD8FF))
        hitPause = 0.35   // pequena pausa dramática ao comer uma sentinela
    }

    func addScore(_ p: Int) {
        ps.score += p
        if ps.score > highScore {
            highScore = ps.score
            if !selfTest { UserDefaults.standard.set(highScore, forKey: "highScore") }
        }
        refreshHUD()
    }

    func die() {
        state = .dying; stateTimer = 2.4
        synth.setLoop(.none); synth.death()
        pad.rumble(intensity: 1, sharpness: 0.3, duration: 0.6); pad.flashLight(.red)
        bonusNode.isHidden = true
        var moves: [SKAction] = []
        for i in 0..<8 {
            let dx: CGFloat = i % 2 == 0 ? 9 : -9
            let dy: CGFloat = i % 3 == 0 ? 5 : -5
            moves.append(SKAction.moveBy(x: dx, y: dy, duration: 0.04))
        }
        moves.append(SKAction.move(to: .zero, duration: 0.05))
        let shake = SKAction.sequence(moves)
        world.run(shake)
        run(.sequence([.wait(forDuration: 0.5), .run { [weak self] in
            guard let self else { return }
            for e in self.enemies { e.node.isHidden = true }
            self.playerNode.run(.group([.rotate(byAngle: .pi * 4, duration: 1.2), .scale(to: 0.05, duration: 1.2)]))
            let p = self.player.nearest(self.maze)
            self.spawnBurst(at: p, color: Palette.player, count: 120, speed: 260, life: 1.2)
            self.run(.wait(forDuration: 1.1)) { [weak self] in
                guard let self else { return }
                self.playerNode.isHidden = true
                self.spawnBurst(at: p, color: .white, count: 60, speed: 340, life: 0.6)
            }
        }]))
    }

    func afterDeath() {
        ps.lives -= 1
        let next = (current + 1) % players.count
        if players.count == 2 && players[next].lives > 0 {
            if ps.lives == 0 { flash("JOGADOR \(current + 1)  —  FIM DE JOGO") }
            current = next
            layoutDots()
        } else if ps.lives <= 0 {
            state = .gameOver; stateTimer = 4
            centerLabel.text = "FIM DE JOGO"; subLabel.text = twoPlayers ? "" : "PONTOS \(ps.score)"
            synth.setLoop(.none)
            refreshHUD()
            return
        }
        resetActors(); refreshHUD()
        enterReady(duration: 2.0)
    }

    func roundCleared() {
        state = .clearing; stateTimer = 2.4
        synth.setLoop(.none); synth.clear()
        bonusNode.isHidden = true
        for e in enemies { e.node.isHidden = true }
    }

    func nextRound() {
        ps.round += 1
        if ps.lives < Rules.maxLives {
            ps.lives += 1                    // vida extra por labirinto completo (regra do 2600)
            synth.extraLife()
            flash("+1 VIDA")
        }
        ps.resetMaze(maze)
        layoutDots(); resetActors(); refreshHUD()
        enterReady(duration: 2.0)
    }

    func flash(_ text: String) {
        let l = label(text, size: 22, color: NSColor(hex: 0xFFE14D))
        l.position = scenePoint(15, 15.5); l.zPosition = 50
        overlay.addChild(l)
        l.run(.sequence([.wait(forDuration: 1.6), .fadeOut(withDuration: 0.4), .removeFromParent()]))
    }

    func spawnBurst(at t: Tile, color: NSColor, count: Int, speed: CGFloat, life: CGFloat = 0.7) {
        let b = FX.burst(color: color, count: count, speed: speed, life: life)
        b.position = scenePoint(Double(t.x), Double(t.y)); b.zPosition = 20
        actorLayer.addChild(b)
        b.run(.sequence([.wait(forDuration: Double(life) * 2), .removeFromParent()]))
    }

    func popup(_ text: String, at t: Tile, color: NSColor) {
        let l = label(text, size: 20, color: color)
        l.position = scenePoint(Double(t.x), Double(t.y)); l.zPosition = 60
        overlay.addChild(l)
        l.run(.sequence([.group([.moveBy(x: 0, y: 34, duration: 0.9), .sequence([.wait(forDuration: 0.5), .fadeOut(withDuration: 0.4)])]),
                         .removeFromParent()]))
    }

    // MARK: - Desenho

    func edgeAlpha(_ y: Double) -> CGFloat {
        let over = max(0, -y, y - Double(maze.h - 1))
        return CGFloat(max(0, 1 - over * 2))
    }

    func syncNodes(dt: Double) {
        if state == .title, let n = pad.name { infoLabel.text = "CONTROLE: \(n.uppercased())" }
        let retro = style == .retro
        let pp = player.pos
        // boca acompanha a distância andada (abre/fecha ~2× por casa)
        let moved = abs(pp.x - lastPlayerPos.x) + abs(pp.y - lastPlayerPos.y)
        if moved < 1 { chompDist += moved }
        lastPlayerPos = pp
        let k = CGFloat(exp(-dt * 28))
        cornerOffset = CGVector(dx: cornerOffset.dx * k, dy: cornerOffset.dy * k)
        playerNode.position = scenePoint(pp.x + Double(cornerOffset.dx), pp.y + Double(cornerOffset.dy))
        playerNode.alpha = state == .dying ? playerNode.alpha : edgeAlpha(pp.y)
        if state != .dying {
            let moving = state == .playing && player.dir != .none
            let chomp = moving ? abs(sin(chompDist * .pi * 2)) : (state == .playing ? 0.5 : 0.3)
            playerNode.powered = frightTimer > 0
            playerNode.update(dir: player.dir == .none ? desired : player.dir, chomp: chomp, time: elapsed)
        }
        playerTrail.position = playerNode.position
        playerTrail.particleBirthRate = (!retro && state == .playing && player.dir != .none) ? 70 : 0

        let flashing = frightTimer > 0 && frightTimer < 2 && Int(frightTimer * 8) % 2 == 0
        for e in enemies {
            let p = e.pos
            e.node.position = scenePoint(p.x, p.y)
            e.node.alpha = edgeAlpha(p.y)
            let look: EnemyNode.Look = (e.mode == .eaten || e.mode == .entering) ? .eyes : (e.frightened ? .frightened : .normal)
            e.node.setLook(look, flashWhite: flashing)
            // olhos apontam para onde a sentinela está indo
            let dir: Dir
            switch e.mode {
            case .active, .eaten: dir = e.m.dir
            case .leaving: dir = abs(e.fx - 15) > 0.01 ? (e.fx < 15 ? .right : .left) : .up
            case .entering: dir = .down
            case .nest: dir = sin(elapsed * 5 + Double(e.index)) > 0 ? .down : .up
            }
            let v = CGVector(dx: CGFloat(dir.dx), dy: CGFloat(-dir.dy))
            e.node.update(move: v, time: elapsed, phase: Double(e.index) * 1.7,
                          tremble: look == .frightened && state == .playing)
            e.trail.position = e.node.position
            e.trail.particleColor = look == .frightened ? Palette.frightened : (look == .eyes ? .white : e.node.baseColor)
            e.trail.particleBirthRate = (!retro && state == .playing && !e.node.isHidden) ? (look == .eyes ? 90 : 35) : 0
        }
        if !bonusNode.isHidden && bonusTimer > 0 && bonusTimer < 2 {
            bonusNode.alpha = Int(bonusTimer * 8) % 2 == 0 ? 1 : 0.3
        } else { bonusNode.alpha = 1 }
    }

    // MARK: - Entrada

    func direction(for event: NSEvent) -> Dir? {
        switch event.keyCode {
        case 123: return .left
        case 124: return .right
        case 125: return .down
        case 126: return .up
        default: break
        }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "a": return .left
        case "d" where state != .title: return .right
        case "w": return .up
        case "s": return .down
        default: return nil
        }
    }

    override func keyDown(with event: NSEvent) {
        let ch = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if ch == "m" { synth.muted.toggle(); refreshHUD(); return }
        if ch == "v" { toggleStyle(); return }
        if state == .title {
            switch event.keyCode {
            case 123: game = game == 1 ? 8 : game - 1; synth.click()
            case 124: game = game == 8 ? 1 : game + 1; synth.click()
            case 125, 126: twoPlayers.toggle(); synth.click()
            case 36, 49, 76: startGame(); return
            default:
                if ch == "d" { difficultyB.toggle(); synth.click() }
                if ch == "i" { toggleAI() }
                if let n = Int(ch), (1...8).contains(n) { game = n; synth.click() }
            }
            refreshTitle(); refreshHUD()
            return
        }
        if event.keyCode == 53 || ch == "p" {
            if state == .gameOver { showTitle(); return }
            togglePause()
            return
        }
        if gamePaused && ch == "q" { gamePaused = false; showTitle(); return }
        if let d = direction(for: event) { desired = d }
    }

    func pollController() { pad.poll(self) }

    func toggleStyle() {
        style = style == .neon ? .retro : (style == .retro ? .emoji : .neon)
        synth.click(); applyStyle()
    }
    func toggleAI() {
        aiMode = aiMode == .arcade ? .atari : .arcade
        UserDefaults.standard.set(aiMode == .atari, forKey: "aiAtari")
        synth.click(); refreshTitle(); refreshHUD()
    }
    func saveOptions() {
        guard !selfTest else { return }
        UserDefaults.standard.set(game, forKey: "game")
        UserDefaults.standard.set(!difficultyB, forKey: "diffA")
    }

    func togglePause() {
        gamePaused.toggle()
        if gamePaused { synth.setLoop(.none) }
        centerLabel.text = gamePaused ? "PAUSA" : (state == .ready ? "PRONTO!" : "")
        subLabel.text = gamePaused ? "ESC/OPTIONS continua  ·  Q/○ volta ao título" : ""
    }
}

// MARK: - Autoteste headless (./GlutaoNeon --selftest): um robô joga e o log mostra os eventos.
extension GameScene {
    func runSelfTest(seconds: Double, game g: Int) {
        selfTest = true
        didMove(to: SKView())
        synth.muted = true
        game = g
        startGame()
        var t = 1.0, lastState = state, lastRound = 0, lastLives = 0, maxFright = 0.0
        let step = 1.0 / 120
        var n = 0
        var planned = Tile(x: -1, y: -1)
        while t < seconds && state != .title {
            // robô: em cada centro de casa escolhe a direção com pastilha mais próxima, foge se sentinela perto
            let here = player.dir == .none ? player.tile : maze.wrap(player.tile + player.dir)
            if state == .playing && (here != planned || player.dir == .none) {
                planned = here
                let opts = Dir.moves.filter { maze.open(here + $0) && ($0 != player.dir.opposite || player.dir == .none) }
                func bfsDot(_ from: Tile) -> Int {
                    var seen: Set<Tile> = [here, from]; var q = [(from, 0)]; var i = 0
                    while i < q.count {
                        let (c, d) = q[i]; i += 1
                        if ps.dots.contains(c) || ps.powers.contains(c) { return d }
                        for m in Dir.moves { let nx = maze.wrap(c + m); if maze.open(nx), !seen.contains(nx) { seen.insert(nx); q.append((nx, d + 1)) } }
                    }
                    return 99
                }
                func score(_ d: Dir) -> Double {
                    let n = maze.wrap(here + d)
                    var s = -Double(bfsDot(n)) * 2
                    for e in enemies where e.mode == .active {
                        let p = e.pos; let dd = abs(p.x - Double(n.x)) + abs(p.y - Double(n.y))
                        if e.frightened { s += 30 / (dd + 1) } else if dd < 4 { s -= 200 / (dd + 0.5) }
                    }
                    return s + Double.random(in: 0..<0.5)
                }
                desired = opts.max { score($0) < score($1) } ?? .none
            }
            maxFright = max(maxFright, frightTimer)
            update(t); t += step; n += 1
            if state != lastState {
                print(String(format: "t=%6.1fs  %@ → %@  score=%d lives=%d round=%d dots=%d",
                             t, "\(lastState)", "\(state)", ps.score, ps.lives, ps.round, ps.dots.count + ps.powers.count))
                lastState = state
            }
            if ps.round != lastRound || ps.lives != lastLives { lastRound = ps.round; lastLives = ps.lives }
        }
        print("FIM: frames=\(n) score=\(players.map(\.score)) round=\(players.map(\.round)) maxFright=\(maxFright) state=\(state)")
        print("velocidades: jogador \(Rules.playerSpeed(game: g)) · sentinelas r1 \(Rules.enemySpeed(game: g, round: 1)) r5 \(Rules.enemySpeed(game: g, round: 5))")
    }
}
