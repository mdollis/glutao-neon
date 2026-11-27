import Foundation

/// Labirinto original, horizontal (mais largo que alto) como no Atari 2600.
/// Gerado e validado por tools/maze.py (sem becos sem saída, sem áreas 2x2 abertas).
/// Legenda: # parede · . pastilha · o energizador · espaço = corredor vazio
///          T túnel (dá a volta em cima/embaixo, como no 2600) · - porta do ninho · N ninho
let mazeLayout: [String] = [
    "#####T###################T#####",
    "#o...........................o#",
    "#.###.#######.###.#######.###.#",
    "#.###.#######.###.#######.###.#",
    "#.............................#",
    "#####.#.### ####### ###.#.#####",
    "#####.#.###         ###.#.#####",
    "#.......### ###-### ###.......#",
    "#.#.#.##### #NNNNN# #####.#.#.#",
    "#...#.##### #NNNNN# #####.#...#",
    "###.#.##### ####### #####.#.###",
    "###.#.###             ###.#.###",
    "###.#.###.###########.###.#.###",
    "#.............................#",
    "#.#.#.#.#.#.###.###.#.#.#.#.#.#",
    "#.#.........###.###.........#.#",
    "#.###.###.#####.#####.###.###.#",
    "#o...........................o#",
    "#####T###################T#####",
]

struct Tile: Hashable {
    var x: Int
    var y: Int
    static func + (a: Tile, d: Dir) -> Tile { Tile(x: a.x + d.dx, y: a.y + d.dy) }
}

enum Dir: CaseIterable {
    case none, up, down, left, right
    var dx: Int { self == .left ? -1 : (self == .right ? 1 : 0) }
    var dy: Int { self == .up ? -1 : (self == .down ? 1 : 0) }   // y cresce para baixo na grade
    var opposite: Dir {
        switch self {
        case .up: return .down
        case .down: return .up
        case .left: return .right
        case .right: return .left
        case .none: return .none
        }
    }
    static let moves: [Dir] = [.up, .left, .down, .right]
}

final class Maze {
    let w: Int
    let h: Int
    private let cells: [[Character]]

    let doorTile = Tile(x: 15, y: 7)
    let outsideDoor = Tile(x: 15, y: 6)       // onde as sentinelas saem do ninho
    let nestCenter = Tile(x: 15, y: 8)
    let bonusTile = Tile(x: 15, y: 11)        // "vitamina" aparece logo abaixo do ninho, como no 2600
    let playerStart = Tile(x: 15, y: 13)
    let nestSlots: [Double] = [13.5, 15, 16.5] // posições x dentro do ninho

    /// Distância (BFS) de cada casa até a saída do ninho — guia os "olhos" de volta para casa.
    private(set) var homeDistance: [[Int]] = []

    init() {
        cells = mazeLayout.map { Array($0) }
        h = cells.count
        w = cells[0].count
        homeDistance = bfs(from: outsideDoor)
    }

    func char(_ t: Tile) -> Character {
        let t = wrap(t)
        guard t.y >= 0, t.y < h, t.x >= 0, t.x < w else { return "#" }
        return cells[t.y][t.x]
    }

    func wrap(_ t: Tile) -> Tile { Tile(x: (t.x % w + w) % w, y: (t.y % h + h) % h) }

    /// Casa transitável para o jogador e para sentinelas ativas.
    func open(_ t: Tile) -> Bool {
        let c = char(t)
        return c != "#" && c != "N" && c != "-"
    }

    func isTunnel(_ t: Tile) -> Bool { char(t) == "T" }

    var dotTiles: [Tile] { tiles { $0 == "." } }
    var powerTiles: [Tile] { tiles { $0 == "o" } }
    var wallTiles: [Tile] { tiles { $0 == "#" } }

    private func tiles(_ pred: (Character) -> Bool) -> [Tile] {
        var r: [Tile] = []
        for y in 0..<h { for x in 0..<w where pred(cells[y][x]) { r.append(Tile(x: x, y: y)) } }
        return r
    }

    func isWall(_ x: Int, _ y: Int) -> Bool {
        guard x >= 0, x < w, y >= 0, y < h else { return false }
        return cells[y][x] == "#"
    }

    private func bfs(from start: Tile) -> [[Int]] {
        var d = Array(repeating: Array(repeating: Int.max, count: w), count: h)
        d[start.y][start.x] = 0
        var q = [start]; var i = 0
        while i < q.count {
            let t = q[i]; i += 1
            for m in Dir.moves {
                let n = wrap(t + m)
                if open(n), d[n.y][n.x] == Int.max {
                    d[n.y][n.x] = d[t.y][t.x] + 1
                    q.append(n)
                }
            }
        }
        return d
    }
}
