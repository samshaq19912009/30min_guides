import Foundation

/// 一个吉他和弦按法。frets[0] 是 6 弦（低音 E），frets[5] 是 1 弦（高音 E）；nil 表示不弹。
public struct GuitarVoicing: Hashable, Sendable {
    public struct Barre: Hashable, Sendable {
        public let fret: Int
        public let fromString: Int // frets 数组下标
        public let toString: Int
    }

    public let frets: [Int?]
    public let barre: Barre?
    public let label: String

    public init(frets: [Int?], barre: Barre? = nil, label: String) {
        precondition(frets.count == 6)
        self.frets = frets
        self.barre = barre
        self.label = label
    }

    /// 空弦音高（标准调弦 EADGBE）
    public static let openStringMIDI = [40, 45, 50, 55, 59, 64]
    public static let stringNames = ["E", "A", "D", "G", "B", "E"]

    public var midiNotes: [Int] {
        zip(frets, Self.openStringMIDI).compactMap { fret, open in fret.map { open + $0 } }
    }

    public var pitchClasses: [Int] { midiNotes.map { $0 % 12 } }

    /// 指板图从第几品开始画（1 表示画出琴枕）
    public var baseFret: Int {
        let played = frets.compactMap { $0 }
        guard let maxFret = played.max(), maxFret > 4 else { return 1 }
        return played.filter { $0 > 0 }.min() ?? 1
    }

    /// 六线谱写法，例如 "x32010"；超过 9 品用括号
    public var tabString: String {
        frets.map { fret -> String in
            guard let fret else { return "x" }
            return fret > 9 ? "(\(fret))" : String(fret)
        }.joined()
    }
}

public enum GuitarChords {
    /// 返回所有可用的按法，第一个是推荐按法（优先开放和弦，其次位置最低的横按）
    public static func voicings(for chord: Chord) -> [GuitarVoicing] {
        let pc = chord.root.pitchClass
        var result: [GuitarVoicing] = []
        if let open = openShapes[Key(pc: pc, quality: chord.quality)] {
            result.append(GuitarVoicing(frets: parse(open), label: "开放和弦"))
        }
        var movable: [GuitarVoicing] = []
        if let shape = eShapes[chord.quality] {
            movable.append(contentsOf: place(shape, rootString: 0, pc: pc, label: "6弦根音"))
        }
        if let shape = aShapes[chord.quality] {
            movable.append(contentsOf: place(shape, rootString: 1, pc: pc, label: "5弦根音"))
        }
        movable.sort { ($0.frets.compactMap { $0 }.max() ?? 0) < ($1.frets.compactMap { $0 }.max() ?? 0) }
        for v in movable where !result.contains(where: { $0.frets == v.frets }) {
            result.append(v)
        }
        return result
    }

    // MARK: 数据

    struct Key: Hashable {
        let pc: Int
        let quality: ChordQuality
    }

    /// 常用开放和弦（6 弦 → 1 弦）
    static let openShapes: [Key: String] = [
        Key(pc: 0, quality: .major): "x32010",
        Key(pc: 0, quality: .major7): "x32000",
        Key(pc: 0, quality: .dominant7): "x32310",
        Key(pc: 2, quality: .major): "xx0232",
        Key(pc: 2, quality: .minor): "xx0231",
        Key(pc: 2, quality: .dominant7): "xx0212",
        Key(pc: 2, quality: .major7): "xx0222",
        Key(pc: 2, quality: .minor7): "xx0211",
        Key(pc: 4, quality: .major): "022100",
        Key(pc: 4, quality: .minor): "022000",
        Key(pc: 4, quality: .dominant7): "020100",
        Key(pc: 4, quality: .major7): "021100",
        Key(pc: 4, quality: .minor7): "020000",
        Key(pc: 5, quality: .major7): "xx3210",
        Key(pc: 7, quality: .major): "320003",
        Key(pc: 7, quality: .dominant7): "320001",
        Key(pc: 7, quality: .major7): "320002",
        Key(pc: 9, quality: .major): "x02220",
        Key(pc: 9, quality: .minor): "x02210",
        Key(pc: 9, quality: .dominant7): "x02020",
        Key(pc: 9, quality: .major7): "x02120",
        Key(pc: 9, quality: .minor7): "x02010",
        Key(pc: 11, quality: .dominant7): "x21202",
    ]

    /// 6 弦根音的可移动指型（相对根音品位的偏移）
    static let eShapes: [ChordQuality: [Int?]] = [
        .major: [0, 2, 2, 1, 0, 0],
        .minor: [0, 2, 2, 0, 0, 0],
        .dominant7: [0, 2, 0, 1, 0, 0],
        .major7: [0, nil, 1, 1, 0, nil],
        .minor7: [0, 2, 0, 0, 0, 0],
        .halfDiminished7: [0, nil, 0, 0, -1, nil],
    ]

    /// 5 弦根音的可移动指型
    static let aShapes: [ChordQuality: [Int?]] = [
        .major: [nil, 0, 2, 2, 2, 0],
        .minor: [nil, 0, 2, 2, 1, 0],
        .dominant7: [nil, 0, 2, 0, 2, 0],
        .major7: [nil, 0, 2, 1, 2, 0],
        .minor7: [nil, 0, 2, 0, 1, 0],
        .halfDiminished7: [nil, 0, 1, 0, 1, nil],
        .diminished: [nil, 0, 1, 2, 1, nil],
    ]

    static func parse(_ tab: String) -> [Int?] {
        tab.map { $0 == "x" ? nil : Int(String($0)) }
    }

    /// 把可移动指型放到指板上（必要时上移 12 品）
    static func place(_ shape: [Int?], rootString: Int, pc: Int, label: String) -> [GuitarVoicing] {
        let openPC = GuitarVoicing.openStringMIDI[rootString] % 12
        var root = ((pc - openPC) % 12 + 12) % 12
        let minOffset = shape.compactMap { $0 }.min() ?? 0
        if root + minOffset < 0 { root += 12 }
        // 太高的把位不推荐
        guard root + (shape.compactMap { $0 }.max() ?? 0) <= 15 else { return [] }

        let frets = shape.map { $0.map { root + $0 } }
        var barre: GuitarVoicing.Barre?
        if root > 0, shape[rootString] == 0, shape[5] == 0,
           shape.filter({ $0 == 0 }).count >= 3 {
            barre = .init(fret: root, fromString: rootString, toString: 5)
        }
        return [GuitarVoicing(frets: frets, barre: barre, label: root == 0 ? "开放和弦" : "\(label) · \(root)品")]
    }
}
