import Foundation

/// 一个吉他和弦按法。frets[0] 是 6 弦（低音 E），frets[5] 是 1 弦（高音 E）；nil 表示不弹。
public struct GuitarVoicing: Hashable, Sendable {
    public struct Barre: Hashable, Sendable {
        public let fret: Int
        public let fromString: Int // frets 数组下标
        public let toString: Int
    }

    public let frets: [Int?]
    /// 每根弦用哪根手指：1 食指、2 中指、3 无名指、4 小指；0 = 空弦；nil = 不弹
    public let fingers: [Int?]?
    public let barre: Barre?
    public let label: String
    /// 根音所在的弦（frets 下标，0 = 6 弦）；无根音按法里是“隐含”的根音弦
    public let rootString: Int?

    public init(frets: [Int?], fingers: [Int?]? = nil, label: String, rootString: Int? = nil) {
        precondition(frets.count == 6)
        self.frets = frets
        self.fingers = fingers
        self.label = label
        self.rootString = rootString
        self.barre = Self.findBarre(frets: frets, fingers: fingers)
    }

    /// 食指同时按住同一品的两根以上的弦，就是横按
    static func findBarre(frets: [Int?], fingers: [Int?]?) -> Barre? {
        guard let fingers else { return nil }
        let indexFinger = frets.indices.filter { fingers[$0] == 1 }
        guard indexFinger.count >= 2,
              let fret = frets[indexFinger[0]], fret > 0,
              indexFinger.allSatisfy({ frets[$0] == fret }) else { return nil }
        return Barre(fret: fret, fromString: indexFinger.first!, toString: indexFinger.last!)
    }

    /// 空弦音高（标准调弦 EADGBE）
    public static let openStringMIDI = [40, 45, 50, 55, 59, 64]
    public static let stringNames = ["E", "A", "D", "G", "B", "E"]
    public static let fingerNames = [1: "食指", 2: "中指", 3: "无名指", 4: "小指"]

    public var midiNotes: [Int] {
        zip(frets, Self.openStringMIDI).compactMap { fret, open in fret.map { open + $0 } }
    }

    public var pitchClasses: [Int] { midiNotes.map { $0 % 12 } }

    /// 用到空弦吗
    public var usesOpenStrings: Bool { frets.contains(0) }

    /// 把位：按弦的最低品（全空弦时为 0）
    public var position: Int { frets.compactMap { $0 }.filter { $0 > 0 }.min() ?? 0 }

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

    /// 和教材一样，只写按弦的手指，例如 "1 3 1 2 1 1"
    public var fingerString: String? {
        guard let fingers else { return nil }
        let used = fingers.compactMap { $0 }.filter { $0 > 0 }
        return used.isEmpty ? nil : used.map(String.init).joined(separator: " ")
    }
}

/// 按法风格
public enum VoicingStyle: String, CaseIterable, Identifiable, Sendable {
    /// 只用可移动的封闭指型（不碰空弦），换调只要整体平移
    case movable
    /// 优先用开放和弦
    case open

    public var id: String { rawValue }
    public var displayName: String { self == .movable ? "可移动（横按）" : "开放和弦优先" }
}

public enum GuitarChords {
    /// 返回所有可用的按法。开放和弦风格下第一个是开放和弦；可移动风格下按把位从低到高排列，且都不用空弦
    public static func voicings(for chord: Chord, style: VoicingStyle = .open) -> [GuitarVoicing] {
        let pc = chord.root.pitchClass
        var result: [GuitarVoicing] = []
        if style == .open, let open = openShapes[Key(pc: pc, quality: chord.quality)] {
            result.append(GuitarVoicing(frets: parse(open.tab), fingers: parse(open.fingers), label: "开放和弦"))
        }
        var movable: [GuitarVoicing] = []
        for shape in shapes[chord.quality] ?? [] {
            movable.append(contentsOf: place(shape, pc: pc, style: style))
        }
        movable.sort { ($0.position, $0.frets.compactMap { $0 }.max() ?? 0) < ($1.position, $1.frets.compactMap { $0 }.max() ?? 0) }
        for v in movable where !result.contains(where: { $0.frets == v.frets }) {
            result.append(v)
        }
        return result
    }

    /// 推荐按法：开放和弦风格取第一个；可移动风格取最靠近 `near` 品的
    public static func preferredVoicing(for chord: Chord, style: VoicingStyle, near: Int = 5) -> GuitarVoicing? {
        let options = voicings(for: chord, style: style)
        guard style == .movable else { return options.first }
        return closest(in: options, to: near)
    }

    /// 给一串和弦挑按法：每个和弦尽量靠近上一个和弦的把位（教材里“箭头都指向同一品”）。
    /// `overrides[i]` 是用户手动选的按法下标。
    public static func voiceLead(_ chords: [Chord], style: VoicingStyle, overrides: [Int: Int] = [:],
                                 startNear: Int = 5, startRootString: Int? = nil) -> [(options: [GuitarVoicing], chosen: Int)] {
        var result: [(options: [GuitarVoicing], chosen: Int)] = []
        var previous: GuitarVoicing?
        for (i, chord) in chords.enumerated() {
            let options = voicings(for: chord, style: style)
            var chosen = 0
            if let o = overrides[i], !options.isEmpty {
                chosen = o % options.count
            } else if style == .movable, !options.isEmpty {
                let target = previous?.position ?? startNear
                // 第一个和弦可以指定根音在哪根弦（教材里的 Set 1 / Set 2）
                let pool = i == 0 && startRootString != nil
                    ? options.filter { $0.rootString == startRootString }
                    : options
                let best = closest(in: pool.isEmpty ? options : pool, to: target)!
                chosen = options.firstIndex(of: best) ?? 0
            }
            result.append((options, chosen))
            if !options.isEmpty { previous = options[chosen] }
        }
        return result
    }

    static func closest(in options: [GuitarVoicing], to fret: Int) -> GuitarVoicing? {
        options.min { a, b in
            let da = abs(a.position - fret), db = abs(b.position - fret)
            return da != db ? da < db : a.position < b.position
        }
    }

    // MARK: 数据

    struct Key: Hashable {
        let pc: Int
        let quality: ChordQuality
    }

    /// 常用开放和弦（6 弦 → 1 弦）及指法
    static let openShapes: [Key: (tab: String, fingers: String)] = [
        Key(pc: 0, quality: .major): ("x32010", "x32010"),
        Key(pc: 0, quality: .major7): ("x32000", "x32000"),
        Key(pc: 0, quality: .dominant7): ("x32310", "x32410"),
        Key(pc: 2, quality: .major): ("xx0232", "xx0132"),
        Key(pc: 2, quality: .minor): ("xx0231", "xx0231"),
        Key(pc: 2, quality: .dominant7): ("xx0212", "xx0213"),
        Key(pc: 2, quality: .major7): ("xx0222", "xx0123"),
        Key(pc: 2, quality: .minor7): ("xx0211", "xx0211"),
        Key(pc: 4, quality: .major): ("022100", "023100"),
        Key(pc: 4, quality: .minor): ("022000", "023000"),
        Key(pc: 4, quality: .dominant7): ("020100", "020100"),
        Key(pc: 4, quality: .major7): ("021100", "031200"),
        Key(pc: 4, quality: .minor7): ("020000", "020000"),
        Key(pc: 5, quality: .major7): ("xx3210", "xx3210"),
        Key(pc: 7, quality: .major): ("320003", "210003"),
        Key(pc: 7, quality: .dominant7): ("320001", "320001"),
        Key(pc: 7, quality: .major7): ("320002", "320001"),
        Key(pc: 9, quality: .major): ("x02220", "x01230"),
        Key(pc: 9, quality: .minor): ("x02210", "x02310"),
        Key(pc: 9, quality: .dominant7): ("x02020", "x02030"),
        Key(pc: 9, quality: .major7): ("x02120", "x02130"),
        Key(pc: 9, quality: .minor7): ("x02010", "x02010"),
        Key(pc: 11, quality: .dominant7): ("x21202", "x21304"),
    ]

    /// 可移动指型：根音所在的弦、相对根音品位的偏移、指法
    struct Shape {
        let rootString: Int
        let offsets: [Int?]
        let fingers: [Int?]
        let name: String
    }

    static let shapes: [ChordQuality: [Shape]] = [
        .major: [
            Shape(rootString: 0, offsets: [0, 2, 2, 1, 0, 0], fingers: [1, 3, 4, 2, 1, 1], name: "6弦根音"),
            Shape(rootString: 1, offsets: [nil, 0, 2, 2, 2, 0], fingers: [nil, 1, 2, 3, 4, 1], name: "5弦根音"),
        ],
        .minor: [
            Shape(rootString: 0, offsets: [0, 2, 2, 0, 0, 0], fingers: [1, 3, 4, 1, 1, 1], name: "6弦根音"),
            Shape(rootString: 1, offsets: [nil, 0, 2, 2, 1, 0], fingers: [nil, 1, 3, 4, 2, 1], name: "5弦根音"),
        ],
        .dominant7: [
            Shape(rootString: 0, offsets: [0, 2, 0, 1, 0, 0], fingers: [1, 3, 1, 2, 1, 1], name: "6弦根音"),
            Shape(rootString: 1, offsets: [nil, 0, 2, 0, 2, 0], fingers: [nil, 1, 3, 1, 4, 1], name: "5弦根音"),
            // 教材里的 “V7 type 2”：x 3 2 4 1 x，不用横按
            Shape(rootString: 1, offsets: [nil, 0, -1, 0, -2, nil], fingers: [nil, 3, 2, 4, 1, nil], name: "5弦根音 type 2"),
        ],
        .dominant9: [
            // 教材 Set 1 的 I9：根音在 6 弦但不弹，x 1 3 2 4 x
            Shape(rootString: 0, offsets: [nil, -1, 0, -1, 0, nil], fingers: [nil, 1, 3, 2, 4, nil], name: "6弦根音（不弹）"),
            // 5 弦根音：x 2 1 3 3 3
            Shape(rootString: 1, offsets: [nil, 0, -1, 0, 0, 0], fingers: [nil, 2, 1, 3, 3, 3], name: "5弦根音"),
        ],
        .dominant7Sharp9: [
            // “Hendrix 和弦”：x 2 1 3 4 x
            Shape(rootString: 1, offsets: [nil, 0, -1, 0, 1, nil], fingers: [nil, 2, 1, 3, 4, nil], name: "5弦根音"),
            // 6 弦根音：1 3 1 2 4 4
            Shape(rootString: 0, offsets: [0, 2, 0, 1, 3, 3], fingers: [1, 3, 1, 2, 4, 4], name: "6弦根音"),
        ],
        .major7: [
            Shape(rootString: 0, offsets: [0, nil, 1, 1, 0, nil], fingers: [2, nil, 3, 4, 1, nil], name: "6弦根音"),
            Shape(rootString: 1, offsets: [nil, 0, 2, 1, 2, 0], fingers: [nil, 1, 3, 2, 4, 1], name: "5弦根音"),
        ],
        .minor7: [
            Shape(rootString: 0, offsets: [0, 2, 0, 0, 0, 0], fingers: [1, 3, 1, 1, 1, 1], name: "6弦根音"),
            Shape(rootString: 1, offsets: [nil, 0, 2, 0, 1, 0], fingers: [nil, 1, 3, 1, 2, 1], name: "5弦根音"),
        ],
        .halfDiminished7: [
            Shape(rootString: 0, offsets: [0, nil, 0, 0, -1, nil], fingers: [2, nil, 3, 4, 1, nil], name: "6弦根音"),
            Shape(rootString: 1, offsets: [nil, 0, 1, 0, 1, nil], fingers: [nil, 1, 3, 2, 4, nil], name: "5弦根音"),
        ],
        .diminished: [
            Shape(rootString: 1, offsets: [nil, 0, 1, 2, 1, nil], fingers: [nil, 1, 2, 4, 3, nil], name: "5弦根音"),
        ],
    ]

    static func parse(_ tab: String) -> [Int?] {
        tab.map { $0 == "x" ? nil : Int(String($0)) }
    }

    /// 把可移动指型放到指板上。可移动风格下不允许空弦，所以 0 品的位置会移到 12 品
    static func place(_ shape: Shape, pc: Int, style: VoicingStyle) -> [GuitarVoicing] {
        let openPC = GuitarVoicing.openStringMIDI[shape.rootString] % 12
        let base = ((pc - openPC) % 12 + 12) % 12
        let played = shape.offsets.compactMap { $0 }
        let lowest = played.min() ?? 0, highest = played.max() ?? 0

        var result: [GuitarVoicing] = []
        for root in [base, base + 12] {
            guard root + lowest >= 0, root + highest <= 15 else { continue }
            let frets = shape.offsets.map { $0.map { root + $0 } }
            let hasOpen = frets.contains(0)
            if style == .movable && hasOpen { continue }
            // 开放和弦风格只要一个位置（低的那个）
            if style == .open && !result.isEmpty { break }
            let fingers: [Int?] = zip(shape.fingers, frets).map { finger, fret in
                guard let fret else { return nil }
                return fret == 0 ? 0 : finger
            }
            let label = hasOpen ? "开放和弦" : "\(shape.name) · \(root)品"
            result.append(GuitarVoicing(frets: frets, fingers: fingers, label: label, rootString: shape.rootString))
        }
        return result
    }
}
