import SpriteKit
import CoreGraphics

// MARK: - Texturas geradas em tempo de execução (tudo procedural, exceto os emojis Noto)

enum Tex {
    static func make(_ size: CGFloat, _ draw: (CGContext, CGFloat) -> Void) -> SKTexture {
        let px = Int(size * 2)
        let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: 2, y: 2)
        draw(ctx, size)
        let t = SKTexture(cgImage: ctx.makeImage()!)
        t.filteringMode = .linear
        return t
    }

    /// Brilho radial suave (branco → transparente). Colorido via `color`/`colorBlendFactor`.
    static let glow: SKTexture = make(64) { ctx, s in
        let cs = CGColorSpaceCreateDeviceRGB()
        let g = CGGradient(colorsSpace: cs, colors: [
            CGColor(red: 1, green: 1, blue: 1, alpha: 1),
            CGColor(red: 1, green: 1, blue: 1, alpha: 0.35),
            CGColor(red: 1, green: 1, blue: 1, alpha: 0)] as CFArray, locations: [0, 0.25, 1])!
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: s / 2, y: s / 2), startRadius: 0,
                               endCenter: CGPoint(x: s / 2, y: s / 2), endRadius: s / 2, options: [])
    }

    /// Esfera com volume (luz no canto superior esquerdo).
    static func orb(_ c0: NSColor, _ c1: NSColor) -> SKTexture {
        make(64) { ctx, s in
            let cs = CGColorSpaceCreateDeviceRGB()
            let g = CGGradient(colorsSpace: cs, colors: [c0.cgColor, c1.cgColor] as CFArray, locations: [0, 1])!
            ctx.addEllipse(in: CGRect(x: 1, y: 1, width: s - 2, height: s - 2)); ctx.clip()
            ctx.drawRadialGradient(g, startCenter: CGPoint(x: s * 0.38, y: s * 0.64), startRadius: 0,
                                   endCenter: CGPoint(x: s / 2, y: s / 2), endRadius: s * 0.55, options: [.drawsAfterEndLocation])
        }
    }

    static let spark: SKTexture = make(16) { ctx, s in
        ctx.setFillColor(.white)
        ctx.fillEllipse(in: CGRect(x: s * 0.25, y: s * 0.25, width: s * 0.5, height: s * 0.5))
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
                  blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
    }
}

// MARK: - Paleta

enum Palette {
    static let player = NSColor(hex: 0x3DFFB4)
    static let playerDeep = NSColor(hex: 0x05806A)
    static let enemies: [NSColor] = [NSColor(hex: 0xFF3355), NSColor(hex: 0xB45CFF),
                                     NSColor(hex: 0x9DFF3A), NSColor(hex: 0xFFAA22)]
    static let frightened = NSColor(hex: 0x2B4DFF)
    static let dot = NSColor(hex: 0xFFE7B8)
    static let power = NSColor(hex: 0xFF8AE2)
    /// Cor do labirinto muda a cada rodada (só visual).
    static let mazes: [NSColor] = [NSColor(hex: 0x2E7BFF), NSColor(hex: 0xA040FF), NSColor(hex: 0x00D2C8),
                                   NSColor(hex: 0xFF3D9A), NSColor(hex: 0xFF8A1E), NSColor(hex: 0x52E04A)]
}

// MARK: - Labirinto em "tubos de neon"

enum MazeArt {
    /// Une as paredes em formas contínuas e arredondadas (CGPath.union, macOS 14+).
    static func wallPath(_ maze: Maze, tile: CGFloat, rounded: Bool = true, toScene: (Double, Double) -> CGPoint) -> CGPath {
        let inset: CGFloat = (rounded ? 0.22 : 0.3) * tile
        var acc = CGMutablePath()
        func rectAt(_ x: Double, _ y: Double, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            let c = toScene(x, y)
            return CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h)
        }
        let core = tile - 2 * inset
        for t in maze.wallTiles {
            let x = Double(t.x), y = Double(t.y)
            acc.addRect(rectAt(x, y, core, core))
            if maze.isWall(t.x + 1, t.y) { acc.addRect(rectAt(x + 0.5, y, tile, core)) }
            if maze.isWall(t.x, t.y + 1) { acc.addRect(rectAt(x, y + 0.5, core, tile)) }
            if maze.isWall(t.x + 1, t.y), maze.isWall(t.x, t.y + 1), maze.isWall(t.x + 1, t.y + 1) {
                acc.addRect(rectAt(x + 0.5, y + 0.5, tile, tile))
            }
        }
        // Paredes que encostam na borda continuam até a borda (não fecham o túnel).
        var merged: CGPath = acc.copy()!.union(acc.copy()!, using: .winding)
        if rounded {
            let round = merged.copy(strokingWithWidth: 0.14 * tile, lineCap: .round, lineJoin: .round, miterLimit: 1)
            merged = merged.union(round, using: .winding)
        }
        acc = CGMutablePath(); acc.addPath(merged)
        return acc
    }
}

// MARK: - Pixel art procedural (modo RETRÔ) — desenhos originais

enum VisualStyle: String { case neon, retro, emoji }

/// Emojis do Noto Emoji (Google, licença aberta), embutidos no app — não usa a arte da Apple.
enum Emoji {
    private static var cache: [String: SKTexture] = [:]
    static func texture(_ e: String) -> SKTexture {
        if let t = cache[e] { return t }
        let name = "emoji_u" + String(e.unicodeScalars.first!.value, radix: 16)
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "NotoEmoji"),
              let img = NSImage(contentsOf: url),
              let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            fatalError("Imagem ausente no app: NotoEmoji/\(name).png")
        }
        // margem de ~4% por lado, para ocupar o mesmo espaço de antes
        let t = Tex.make(128) { c, n in
            c.interpolationQuality = .high
            c.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n).insetBy(dx: n * 0.04, dy: n * 0.04))
        }
        cache[e] = t
        return t
    }
    static let player = "😀", powered = "🐇", eating = "😋"
    static let enemies = ["💩", "👻", "😈", "💀"]
    static let scared = "🥕", eyes = "👀", power = "💊", bonus = "🍬"
}

enum Pixel {
    static let n = 15
    /// Gera uma textura pixel a pixel. Cor em 0xRRGGBBAA; 0 = transparente. Linha 0 = topo.
    static func texture(_ w: Int, _ h: Int, _ px: (Int, Int) -> UInt32) -> SKTexture {
        var data = [UInt8](repeating: 0, count: w * h * 4)
        for y in 0..<h { for x in 0..<w {
            let c = px(x, y); let a = Int(c & 0xff); let i = (y * w + x) * 4
            data[i] = UInt8(Int((c >> 24) & 0xff) * a / 255)
            data[i + 1] = UInt8(Int((c >> 16) & 0xff) * a / 255)
            data[i + 2] = UInt8(Int((c >> 8) & 0xff) * a / 255)
            data[i + 3] = UInt8(a)
        }}
        let img = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                          space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                          provider: CGDataProvider(data: Data(data) as CFData)!, decode: nil,
                          shouldInterpolate: false, intent: .defaultIntent)!
        let t = SKTexture(cgImage: img); t.filteringMode = .nearest
        return t
    }

    private static func inCircle(_ x: Int, _ y: Int, _ r: Double) -> Bool {
        let dx = Double(x) + 0.5 - 7.5, dy = Double(y) + 0.5 - 7.5
        return dx * dx + dy * dy <= r * r
    }

    /// Glutão olhando para a direita; `open` 0…1 abre a boca vertical na frente do corpo.
    static func player(open: Double) -> SKTexture {
        texture(n, n) { x, y in
            guard inCircle(x, y, 7.3) else { return 0 }
            let edge = !inCircle(x + 1, y, 7.3) || !inCircle(x - 1, y, 7.3) || !inCircle(x, y + 1, 7.3) || !inCircle(x, y - 1, 7.3)
            let dy = abs(Double(y) + 0.5 - 7.5)
            let hh = 0.7 + open * 3.6
            if x >= 10 && x <= 13 && dy <= hh - (x == 10 || x == 13 ? 1 : 0) { return 0x032A22FF }
            if edge { return 0x05806AFF }
            let hx = Double(x) + 0.5 - 5, hy = Double(y) + 0.5 - 4.5
            if hx * hx + hy * hy <= 3.2 { return 0xD8FFF0FF }
            return 0x3DFFB4FF
        }
    }
    static let playerFrames: [SKTexture] = [player(open: 0), player(open: 0.5), player(open: 1)]

    /// Sentinela: almofada cristalina com duas antenas (cor aplicada por tinta).
    private static func sentinelShape(_ x: Int, _ y: Int) -> Bool {
        let dx = abs(Double(x) + 0.5 - 7.5), dy = abs(Double(y) + 0.5 - 8.7)
        return pow(dx, 1.7) + pow(dy, 1.7) <= pow(6.6, 1.7)
    }
    private static func antenna(_ x: Int, _ y: Int) -> UInt32? {
        if (x == 5 || x == 9) && (y == 1 || y == 2) { return 0x9A9A9AFF }
        if (x == 4 || x == 10) && y == 0 { return 0xFFFFFFFF }
        if (x == 5 || x == 9) && y == 0 { return 0xFFFFFFFF }
        return nil
    }
    static let sentinel: SKTexture = texture(n, n) { x, y in
        if let a = antenna(x, y) { return a }
        guard sentinelShape(x, y) else { return 0 }
        let edge = !sentinelShape(x + 1, y) || !sentinelShape(x - 1, y) || !sentinelShape(x, y + 1) || !sentinelShape(x, y - 1)
        if edge { return 0x8C8C8CFF }
        if y >= 12 { return 0xC8C8C8FF }
        if (x == 4 || x == 5) && (y == 4 || y == 5) { return 0xFFFFFFFF }
        return 0xEDEDEDFF
    }
    static func sentinelScared(flash: Bool) -> SKTexture {
        texture(n, n) { x, y in
            let body: UInt32 = flash ? 0xF2F2FFFF : 0x2B4DFFFF
            let rim: UInt32 = flash ? 0xB8B8D8FF : 0x14248CFF
            let face: UInt32 = flash ? 0xFF2848FF : 0xFFC8D8FF
            if let a = antenna(x, y) { return a == 0xFFFFFFFF ? face : rim }
            guard sentinelShape(x, y) else { return 0 }
            if !sentinelShape(x + 1, y) || !sentinelShape(x - 1, y) || !sentinelShape(x, y + 1) || !sentinelShape(x, y - 1) { return rim }
            if (x == 5 || x == 9) && (y == 7 || y == 8) { return face }                  // olhinhos assustados
            if x >= 3 && x <= 11 && y == (x % 2 == 0 ? 11 : 12) { return face }           // boca em zigue-zague
            return body
        }
    }
    static let scared = sentinelScared(flash: false)
    static let scaredFlash = sentinelScared(flash: true)

    static let power: SKTexture = texture(n, n) { x, y in inCircle(x, y, 5.2) ? 0xFFD8F4FF : 0 }
    static let bonus: SKTexture = texture(n, n) { x, y in
        let dx = abs(Double(x) + 0.5 - 7.5), dy = abs(Double(y) + 0.5 - 7.5)
        guard dy <= 3.6, dx <= 6.6, !(dx > 4.6 && dy > 2.6) else { return 0 }
        if dy > 2.6 || dx > 5.6 { return 0x8A4A00FF }
        return x < 8 ? 0xFF9A1EFF : 0xFFF2D0FF
    }
}

// MARK: - Personagens originais

/// Olho animado (branco + pupila) — usado nos dois estilos.
final class EyeNode: SKNode {
    let white: SKShapeNode
    let pupil: SKShapeNode
    let reach: CGFloat
    init(w: CGFloat, h: CGFloat, pupil pr: CGFloat, square: Bool) {
        reach = min(w, h) / 2 - pr * 0.9
        white = square ? SKShapeNode(rectOf: CGSize(width: w, height: h)) : SKShapeNode(ellipseOf: CGSize(width: w, height: h))
        white.fillColor = .white; white.strokeColor = .clear; white.isAntialiased = !square
        pupil = square ? SKShapeNode(rectOf: CGSize(width: pr * 2, height: pr * 2)) : SKShapeNode(circleOfRadius: pr)
        pupil.fillColor = NSColor(hex: 0x10122A); pupil.strokeColor = .clear; pupil.isAntialiased = !square
        super.init()
        zPosition = 2; pupil.zPosition = 1
        addChild(white); white.addChild(pupil)
    }
    required init?(coder: NSCoder) { fatalError() }
    func look(_ v: CGVector, snap: CGFloat = 0) {
        let len = max(0.001, hypot(v.dx, v.dy))
        var p = CGPoint(x: v.dx / len * reach, y: v.dy / len * reach)
        if snap > 0 { p = CGPoint(x: (p.x / snap).rounded() * snap, y: (p.y / snap).rounded() * snap) }
        pupil.position = p
    }
}

/// "Glutão": criatura bioluminescente vista de cima — corpo redondo, dois olhos e boca que abre na vertical.
final class PlayerNode: SKNode {
    let neon = SKNode()
    let body: SKSpriteNode
    let face = SKNode()
    let mouth: SKShapeNode
    let halo: SKSpriteNode
    private var eyes: [SKShapeNode] = []
    let retro: SKSpriteNode
    private var retroEyes: [SKSpriteNode] = []
    let emoji = SKSpriteNode(texture: Emoji.texture(Emoji.player))
    var powered = false
    private(set) var style: VisualStyle = .neon
    private var nextBlink = 2.0

    init(tile: CGFloat) {
        let r = tile * 0.47
        halo = SKSpriteNode(texture: Tex.glow, size: CGSize(width: r * 5, height: r * 5))
        halo.color = Palette.player; halo.colorBlendFactor = 1; halo.alpha = 0.45; halo.blendMode = .add
        body = SKSpriteNode(texture: Tex.orb(NSColor(hex: 0xD8FFF0), Palette.playerDeep), size: CGSize(width: r * 2, height: r * 2))
        mouth = SKShapeNode(ellipseOf: CGSize(width: r * 0.6, height: r * 1.3))
        mouth.fillColor = NSColor(hex: 0x032A22); mouth.strokeColor = NSColor(hex: 0x02140F); mouth.lineWidth = 1.5
        mouth.position = CGPoint(x: r * 0.58, y: 0)
        let px = tile * 0.96 / CGFloat(Pixel.n)
        retro = SKSpriteNode(texture: Pixel.playerFrames[0], size: CGSize(width: px * 15, height: px * 15))
        super.init()
        addChild(neon); neon.addChild(halo); neon.addChild(body); body.addChild(face)
        halo.zPosition = -1; face.zPosition = 1
        face.addChild(mouth)
        for s in [-1.0, 1.0] {
            let e = SKShapeNode(ellipseOf: CGSize(width: r * 0.42, height: r * 0.48))
            e.fillColor = .white; e.strokeColor = .clear
            e.position = CGPoint(x: r * 0.05, y: r * 0.45 * s)
            let p = SKShapeNode(circleOfRadius: r * 0.12)
            p.fillColor = NSColor(hex: 0x021512); p.strokeColor = .clear; p.position = CGPoint(x: r * 0.08, y: 0)
            e.zPosition = 1; p.zPosition = 1
            e.addChild(p); face.addChild(e); eyes.append(e)
        }
        emoji.size = CGSize(width: tile * 1.15, height: tile * 1.15)
        addChild(emoji)
        addChild(retro)
        for iy in [3.5, 11.5] {   // olhos 2×2 (pixel) com pupila 1 pixel à frente
            let e = SKSpriteNode(color: .white, size: CGSize(width: px * 2, height: px * 2))
            e.position = CGPoint(x: (6.5 - 7.5) * px, y: (7.5 - iy) * px)
            let p = SKSpriteNode(color: NSColor(hex: 0x021512), size: CGSize(width: px, height: px))
            p.position = CGPoint(x: px * 0.5, y: 0)
            e.zPosition = 1; p.zPosition = 1
            e.addChild(p); retro.addChild(e); retroEyes.append(e)
        }
        setStyle(.neon)
    }
    required init?(coder: NSCoder) { fatalError() }

    func setStyle(_ s: VisualStyle) {
        style = s; neon.isHidden = s != .neon; retro.isHidden = s != .retro; emoji.isHidden = s != .emoji
    }

    /// `chomp` 0…1 vem da distância percorrida — a boca abre e fecha conforme anda, como no fliperama.
    func update(dir: Dir, chomp: Double, time: TimeInterval) {
        let a: CGFloat? = dir == .none ? nil : (dir == .right ? 0 : dir == .left ? .pi : dir == .up ? .pi / 2 : -.pi / 2)
        // piscar de vez em quando
        var blink: CGFloat = 1
        if time > nextBlink { if time > nextBlink + 0.12 { nextBlink = time + Double.random(in: 2.2...4.5) } else { blink = 0.1 } }
        let open = CGFloat(chomp)
        if style == .neon {
            if let a {
                var d = a - face.zRotation
                while d > .pi { d -= 2 * .pi }; while d < -.pi { d += 2 * .pi }
                face.zRotation += d * 0.45
            }
            mouth.yScale = 0.12 + open * 0.95
            mouth.xScale = 0.55 + open * 0.5
            body.xScale = 1 + 0.07 * (open - 0.5); body.yScale = 1 - 0.07 * (open - 0.5)
            for e in eyes { e.yScale = blink }
            halo.alpha = 0.38 + 0.1 * CGFloat(sin(time * 4))
        } else if style == .emoji {
            // 😀 normal · 😋 de boca aberta enquanto mastiga · 🐇 com o energizador
            let face = powered ? Emoji.powered : (open > 0.6 ? Emoji.eating : Emoji.player)
            emoji.texture = Emoji.texture(face)
            if dir == .left { emoji.xScale = powered ? 1 : -1 } else if dir == .right { emoji.xScale = powered ? -1 : 1 }
            let bounce = 1 + 0.12 * (open - 0.5)
            emoji.yScale = bounce
            emoji.zRotation = dir == .up ? 0.12 * emoji.xScale : (dir == .down ? -0.12 * emoji.xScale : 0)
        } else {
            if let a { retro.zRotation = a }
            retro.texture = Pixel.playerFrames[min(2, Int(open * 2.99))]
            for e in retroEyes { e.yScale = blink }
        }
    }
}

/// "Sentinela": criatura cristalina flutuante, com duas antenas e dois olhos grandes que mostram para onde ela vai.
final class EnemyNode: SKNode {
    let content = SKNode()
    let neon = SKNode()
    let hull: SKShapeNode
    let core: SKSpriteNode
    let halo: SKSpriteNode
    let neonEyes: [EyeNode]
    let retro: SKSpriteNode
    let retroEyes: [EyeNode]
    let baseColor: NSColor
    let emojiChar: String
    let emoji: SKSpriteNode
    private(set) var style: VisualStyle = .neon
    private var look: Look = .normal
    private let px: CGFloat

    init(tile: CGFloat, color: NSColor, emoji ch: String = "👻") {
        baseColor = color
        emojiChar = ch
        emoji = SKSpriteNode(texture: Emoji.texture(ch), size: CGSize(width: tile * 1.15, height: tile * 1.15))
        let r = tile * 0.5
        let p = CGMutablePath()
        for i in 0..<6 {
            let a = CGFloat(i) * .pi / 3 + .pi / 6
            let pt = CGPoint(x: cos(a) * r, y: sin(a) * r * 0.92)
            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        p.closeSubpath()
        // antenas
        for s in [-1.0, 1.0] {
            p.move(to: CGPoint(x: r * 0.3 * s, y: r * 0.8)); p.addLine(to: CGPoint(x: r * 0.48 * s, y: r * 1.12))
        }
        hull = SKShapeNode(path: p)
        hull.lineWidth = 2.2; hull.lineJoin = .round; hull.lineCap = .round
        core = SKSpriteNode(texture: Tex.glow, size: CGSize(width: r * 2.2, height: r * 2.2))
        core.colorBlendFactor = 1; core.blendMode = .add
        halo = SKSpriteNode(texture: Tex.glow, size: CGSize(width: r * 4.5, height: r * 4.5))
        halo.colorBlendFactor = 1; halo.blendMode = .add; halo.alpha = 0.35
        neonEyes = [-1.0, 1.0].map { s in
            let e = EyeNode(w: r * 0.62, h: r * 0.74, pupil: r * 0.16, square: false)
            e.position = CGPoint(x: r * 0.33 * s, y: r * 0.1); return e
        }
        let unit = tile * 0.96 / CGFloat(Pixel.n)
        px = unit
        retro = SKSpriteNode(texture: Pixel.sentinel, size: CGSize(width: unit * 15, height: unit * 15))
        retro.colorBlendFactor = 1
        retroEyes = [5.0, 10.0].map { ix in
            let e = EyeNode(w: unit * 4, h: unit * 4, pupil: unit, square: true)
            e.position = CGPoint(x: (ix - 7.5) * unit, y: 0); return e
        }
        super.init()
        addChild(content)
        content.addChild(neon)
        neon.addChild(halo); neon.addChild(hull); neon.addChild(core)
        halo.zPosition = -1; core.zPosition = 0.5
        for e in neonEyes { neon.addChild(e) }
        content.addChild(retro)
        for e in retroEyes { retro.addChild(e) }
        content.addChild(emoji)
        setStyle(.neon)
        setLook(.normal, flashWhite: false)
    }
    required init?(coder: NSCoder) { fatalError() }

    enum Look { case normal, frightened, eyes }

    func setStyle(_ s: VisualStyle) {
        style = s; neon.isHidden = s != .neon; retro.isHidden = s != .retro; emoji.isHidden = s != .emoji
        let l = look; look = .eyes; setLook(l, flashWhite: false)
    }

    func setLook(_ l: Look, flashWhite: Bool) {
        look = l
        let c: NSColor
        switch l {
        case .normal: c = baseColor
        case .frightened: c = flashWhite ? NSColor(hex: 0xF4F4FF) : Palette.frightened
        case .eyes: c = .clear
        }
        let showBody = l != .eyes
        // neon
        hull.isHidden = !showBody; core.isHidden = !showBody; halo.isHidden = !showBody
        hull.fillColor = c.withAlphaComponent(0.55)
        hull.strokeColor = c.blended(withFraction: 0.45, of: .white) ?? c
        core.color = c; halo.color = c
        for e in neonEyes {
            e.isHidden = l == .frightened
        }
        if l == .frightened {
            // rosto assustado em neon: olhinhos e boca tremida desenhados no casco
            hull.strokeColor = flashWhite ? NSColor(hex: 0xFF4060) : NSColor(hex: 0xC8D4FF)
        }
        // retrô
        switch l {
        case .normal: retro.texture = Pixel.sentinel; retro.color = baseColor; retro.colorBlendFactor = 1; retro.alpha = 1
        case .frightened: retro.texture = flashWhite ? Pixel.scaredFlash : Pixel.scared; retro.colorBlendFactor = 0; retro.alpha = 1
        case .eyes: retro.alpha = 1
        }
        retro.texture = l == .eyes ? nil : retro.texture
        retro.color = l == .eyes ? .clear : retro.color
        for e in retroEyes { e.isHidden = l == .frightened }
        // emoji: 🥕 vulnerável (pisca no fim) · 👀 voltando para o ninho
        switch l {
        case .normal: emoji.texture = Emoji.texture(emojiChar); emoji.alpha = 1
        case .frightened: emoji.texture = Emoji.texture(Emoji.scared); emoji.alpha = flashWhite ? 0.35 : 1
        case .eyes: emoji.texture = Emoji.texture(Emoji.eyes); emoji.alpha = 1
        }
        scaredFace.isHidden = !(l == .frightened && style == .neon)
        scaredFace.strokeColor = flashWhite ? NSColor(hex: 0xFF2848) : NSColor(hex: 0xFFC8D8)
    }

    private lazy var scaredFace: SKShapeNode = {
        let r = px * 7
        let p = CGMutablePath()
        p.addEllipse(in: CGRect(x: -r * 0.42, y: r * 0.12, width: r * 0.16, height: r * 0.16))
        p.addEllipse(in: CGRect(x: r * 0.26, y: r * 0.12, width: r * 0.16, height: r * 0.16))
        p.move(to: CGPoint(x: -r * 0.5, y: -r * 0.3))
        for i in 1...6 { p.addLine(to: CGPoint(x: -r * 0.5 + CGFloat(i) * r / 6, y: -r * 0.3 + (i % 2 == 0 ? 0 : -r * 0.14))) }
        let n = SKShapeNode(path: p); n.lineWidth = 2; n.fillColor = .clear; n.lineCap = .round; n.zPosition = 2
        neon.addChild(n); return n
    }()

    /// `move` = direção em que anda (os olhos apontam para lá). `tremble` = tremedeira quando vulnerável.
    func update(move: CGVector, time: TimeInterval, phase: Double, tremble: Bool) {
        hull.zRotation = CGFloat(sin(time * 1.3 + phase) * 0.12)
        for e in neonEyes { e.look(move) }
        for e in retroEyes { e.look(move, snap: px) }
        core.alpha = 0.6 + 0.25 * CGFloat(sin(time * 6 + phase))
        // flutuar
        let bob = CGFloat(sin(time * 5 + phase)) * (style == .retro ? 0 : (style == .emoji ? 2.5 : 1.5))
        if style == .emoji {
            emoji.zRotation = CGFloat(sin(time * 4 + phase)) * 0.12
            if move.dx != 0 { emoji.xScale = move.dx < 0 ? 1 : -1 }   // vira para o lado em que anda
        }
        if tremble {
            content.position = CGPoint(x: CGFloat.random(in: -1.6...1.6), y: CGFloat.random(in: -1.2...1.2) + bob)
        } else {
            content.position = CGPoint(x: 0, y: bob)
        }
        // no retrô, as antenas "piscam" alternando 2 quadros (escala 1 px) — animação de 2 quadros estilo 8 bits
        if style == .retro { retro.yScale = Int(time * 6 + phase) % 2 == 0 ? 1 : 1.04 }
    }
}

// MARK: - Partículas

enum FX {
    static func burst(color: NSColor, count: Int, speed: CGFloat, life: CGFloat, scale: CGFloat = 0.5) -> SKEmitterNode {
        let e = SKEmitterNode()
        e.particleTexture = Tex.glow
        e.numParticlesToEmit = count
        e.particleBirthRate = CGFloat(count) * 60
        e.particleLifetime = life; e.particleLifetimeRange = life * 0.5
        e.emissionAngleRange = .pi * 2
        e.particleSpeed = speed; e.particleSpeedRange = speed * 0.7
        e.particleAlphaSpeed = -1 / life
        e.particleScale = scale; e.particleScaleRange = scale * 0.5; e.particleScaleSpeed = -scale / life
        e.particleColor = color; e.particleColorBlendFactor = 1
        e.particleBlendMode = .add
        e.xAcceleration = 0; e.yAcceleration = 0
        return e
    }

    static func trail(color: NSColor, target: SKNode) -> SKEmitterNode {
        let e = SKEmitterNode()
        e.particleTexture = Tex.glow
        e.particleBirthRate = 70
        e.particleLifetime = 0.45
        e.particleScale = 0.35; e.particleScaleSpeed = -0.7
        e.particleAlpha = 0.5; e.particleAlphaSpeed = -1.1
        e.particleColor = color; e.particleColorBlendFactor = 1
        e.particleBlendMode = .add
        e.particlePositionRange = CGVector(dx: 6, dy: 6)
        e.targetNode = target
        return e
    }
}
