// Capturas 2880×1800 sem janela nem áudio, com o código real do jogo. Use tools/capturas.sh.
import AppKit
import SpriteKit
import Metal
func fail(_ m: String) -> Never { print(m); exit(1) }
let out = CommandLine.arguments[1], W = 2880, H = 1800
let dev = MTLCreateSystemDefaultDevice()!, queue = dev.makeCommandQueue()!
func tex(_ f: MTLPixelFormat, _ u: MTLTextureUsage, _ m: MTLStorageMode) -> MTLTexture {
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: W, height: H, mipmapped: false)
    d.usage = u; d.storageMode = m; return dev.makeTexture(descriptor: d)! }
let color = tex(.bgra8Unorm, [.renderTarget, .shaderRead], .shared), depth = tex(.depth32Float_stencil8, .renderTarget, .private)
func shoot(_ r: SKRenderer, _ name: String?) {
    let p = MTLRenderPassDescriptor()
    p.colorAttachments[0].texture = color; p.colorAttachments[0].loadAction = .clear; p.colorAttachments[0].storeAction = .store
    p.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
    p.depthAttachment.texture = depth; p.stencilAttachment.texture = depth
    let b = queue.makeCommandBuffer()!
    r.render(withViewport: CGRect(x: 0, y: 0, width: W, height: H), commandBuffer: b, renderPassDescriptor: p)
    b.commit(); b.waitUntilCompleted()
    guard let name else { return }
    var buf = [UInt8](repeating: 0, count: W * H * 4)
    color.getBytes(&buf, bytesPerRow: W * 4, from: MTLRegionMake2D(0, 0, W, H), mipmapLevel: 0)
    let img = buf.withUnsafeMutableBytes { CGContext(data: $0.baseAddress, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!.makeImage()! }
    try! NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
    print(name) }
func robot(_ g: GameScene) {
    let here = g.player.dir == .none ? g.player.tile : g.maze.wrap(g.player.tile + g.player.dir)
    let opts = Dir.moves.filter { g.maze.open(g.maze.wrap(here + $0)) && ($0 != g.player.dir.opposite || g.player.dir == .none) }
    func food(_ f: Tile) -> Int { var seen: Set<Tile> = [here, f], q = [(f, 0)], i = 0
        while i < q.count { let (c, d) = q[i]; i += 1; if g.ps.dots.contains(c) || g.ps.powers.contains(c) { return d }
            for m in Dir.moves { let n = g.maze.wrap(c + m); if g.maze.open(n), seen.insert(n).inserted { q.append((n, d + 1)) } } }
        return 99 }
    func score(_ d: Dir) -> Double { let n = g.maze.wrap(here + d); var s = -2 * Double(food(n))
        for e in g.enemies where e.mode == .active { let k = abs(e.pos.x - Double(n.x)) + abs(e.pos.y - Double(n.y))
            if e.frightened { s += 30 / (k + 1) } else if k < 4 { s -= 200 / (k + 0.5) } }
        return s }
    g.desired = opts.max { score($0) < score($1) } ?? .none }
func run(_ style: VisualStyle, _ kind: String, _ name: String) {
    for _ in 0..<6 {   // tenta de novo se a partida não chegar ao momento desejado
        let g = GameScene(size: CGSize(width: 1280, height: 800)); g.selfTest = true
        g.didMove(to: SKView()); g.synth.muted = true
        g.style = style; g.applyStyle()
        let r = SKRenderer(device: dev); r.scene = g
        g.game = kind == "titulo" ? 1 : 6; g.difficultyB = true; g.highScore = 0; g.aiMode = .arcade
        g.showTitle()
        if kind != "titulo" { g.startGame() }
        var t = 1.0, played = 0.0
        while t < 60 {
            if g.state == .playing { played += 1 / 60.0; robot(g) }
            r.update(atTime: t); if Int(t * 60) % 3 == 0 { shoot(r, nil) }
            t += 1 / 60.0
            let hit = kind == "titulo" ? t > 4 : kind == "jogo" ? (g.state == .playing && played > 9 && g.frightTimer <= 0)
                : (g.state == .playing && g.frightTimer > 1.5 && played > 2 && g.enemies.filter { $0.mode == .active && $0.frightened }.count >= 2)
            if hit { g.infoLabel.text = g.infoLabel.text?.replacingOccurrences(of: " · SEM SOM", with: "").replacingOccurrences(of: #"\s+·\s+SEM SOM"#, with: "", options: .regularExpression)
                shoot(r, name); return }
            if g.state == .gameOver { break }
        }
    }
    fail("não capturou \(name)") }
NSApplication.shared.setActivationPolicy(.prohibited)
run(.neon, "titulo", "1-titulo"); run(.neon, "jogo", "2-neon"); run(.neon, "poder", "3-neon-energizador")
run(.retro, "jogo", "4-retro"); run(.emoji, "poder", "5-emoji")
