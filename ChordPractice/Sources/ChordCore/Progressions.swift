import Foundation

/// 和弦进行中的一步：级数（0 = I 级）+ 可选的和弦性质覆盖（比如小调里的大 V 级）
public struct ProgressionStep: Hashable, Sendable {
    public let degree: Int
    public let triadOverride: ChordQuality?
    public let seventhOverride: ChordQuality?
    /// 占几个“和弦单位”：1 = 一整小节，0.5 = 半小节（一个小节里两个和弦）
    public let length: Double
    /// 根音相对调内音的升降：-1 = ♭（♭II、♭III 这类调外和弦）
    public let alteration: Int

    public init(_ degree: Int, triad: ChordQuality? = nil, seventh: ChordQuality? = nil,
                length: Double = 1, alteration: Int = 0) {
        self.degree = degree
        self.triadOverride = triad
        self.seventhOverride = seventh
        self.length = length
        self.alteration = alteration
    }

    /// 属七和弦（布鲁斯里所有主要和弦都用属七）
    public static func dom7(_ degree: Int, length: Double = 1, alteration: Int = 0) -> ProgressionStep {
        ProgressionStep(degree, triad: .dominant7, seventh: .dominant7, length: length, alteration: alteration)
    }

    /// 小七和弦
    public static func min7(_ degree: Int, length: Double = 1) -> ProgressionStep {
        ProgressionStep(degree, triad: .minor7, seventh: .minor7, length: length)
    }

    /// 和声小调的 V 级（大三 / 属七）
    public static let harmonicV = ProgressionStep(4, triad: .major, seventh: .dominant7)
}

public struct ProgressionTemplate: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let detail: String
    public let mode: KeyMode
    public let steps: [ProgressionStep]
    /// 爵士 / 布鲁斯等进行默认就用七和弦
    public let forcesSevenths: Bool

    public init(id: String, name: String, detail: String, mode: KeyMode,
                steps: [ProgressionStep], forcesSevenths: Bool = false) {
        self.id = id
        self.name = name
        self.detail = detail
        self.mode = mode
        self.steps = steps
        self.forcesSevenths = forcesSevenths
    }

    public static let randomID = "random"

    public static func all(for mode: KeyMode) -> [ProgressionTemplate] {
        mode == .major ? majorTemplates : minorTemplates
    }

    private static func s(_ degrees: Int...) -> [ProgressionStep] { degrees.map { ProgressionStep($0) } }

    static let majorTemplates: [ProgressionTemplate] = [
        .init(id: "pop", name: "流行 I–V–vi–IV",
              detail: "流行歌里最常用的进行，明亮又带点感动。", mode: .major, steps: s(0, 4, 5, 3)),
        .init(id: "basic", name: "三和弦 I–IV–V–I",
              detail: "布鲁斯、摇滚、民谣的基础，最稳的进行。", mode: .major, steps: s(0, 3, 4, 0)),
        .init(id: "fifties", name: "50年代 I–vi–IV–V",
              detail: "复古、温柔，适合抒情慢歌。", mode: .major, steps: s(0, 5, 3, 4)),
        .init(id: "sad-pop", name: "伤感 vi–IV–I–V",
              detail: "和流行进行用的是同样的和弦，从 vi 开始更忧郁。", mode: .major, steps: s(5, 3, 0, 4)),
        .init(id: "canon", name: "卡农 I–V–vi–iii–IV–I–IV–V",
              detail: "帕赫贝尔《卡农》的进行，温馨，适合婚礼。", mode: .major, steps: s(0, 4, 5, 2, 3, 0, 3, 4)),
        .init(id: "jazz-251", name: "爵士 ii–V–I",
              detail: "爵士乐的核心终止式，默认使用七和弦。", mode: .major,
              steps: s(1, 4, 0, 0), forcesSevenths: true),
        .init(id: "royal", name: "王道 IV–V–iii–vi",
              detail: "日系流行常用的“王道进行”，情绪推进感强。", mode: .major, steps: s(3, 4, 2, 5)),
        .init(id: "blues", name: "布鲁斯 · 12小节（标准）",
              detail: "I7–I7–I7–I7 | IV7–IV7–I7–I7 | V7–IV7–I7–V7。建议每个和弦 4 拍，正好 12 小节一轮。",
              mode: .major, steps: [0, 0, 0, 0, 3, 3, 0, 0, 4, 3, 0, 4].map { ProgressionStep.dom7($0) },
              forcesSevenths: true),
        .init(id: "blues-9", name: "布鲁斯 · 12小节（九和弦 / 7♯9）",
              detail: "I9–I9–I9–I7♯9 | IV9–IV9–I9–I9 | V9–IV9–I9–V7♯9。把属七换成九和弦和 7♯9，声音更丰满。按法选“可移动”，再选 Set 1（I 级根音在 6 弦）或 Set 2（根音在 5 弦），每个和弦都会落在离上一个最近的把位。",
              mode: .major,
              steps: [0, 0, 0].map { ProgressionStep($0, triad: .dominant9, seventh: .dominant9) }
                  + [ProgressionStep(0, triad: .dominant7Sharp9, seventh: .dominant7Sharp9)]
                  + [3, 3, 0, 0, 4, 3, 0].map { ProgressionStep($0, triad: .dominant9, seventh: .dominant9) }
                  + [ProgressionStep(4, triad: .dominant7Sharp9, seventh: .dominant7Sharp9)],
              forcesSevenths: true),
        .init(id: "blues-quick", name: "布鲁斯 · Quick Change",
              detail: "第 2 小节先去 IV7 再回来：I7–IV7–I7–I7 | IV7–IV7–I7–I7 | V7–IV7–I7–V7。实际演奏里最常见。",
              mode: .major, steps: [0, 3, 0, 0, 3, 3, 0, 0, 4, 3, 0, 4].map { ProgressionStep.dom7($0) },
              forcesSevenths: true),
        .init(id: "blues-8", name: "布鲁斯 · 8小节",
              detail: "I7–V7–IV7–IV7 | I7–V7–I7–V7。更短更紧凑，慢布鲁斯常用（如 Key to the Highway 一类）。",
              mode: .major, steps: [0, 4, 3, 3, 0, 4, 0, 4].map { ProgressionStep.dom7($0) },
              forcesSevenths: true),
        .init(id: "blues-jazz", name: "布鲁斯 · 爵士",
              detail: "I7 | IV7 | I7 | v7 I7 | IV7 | IV7 | I7 | VI7 | ii7 | V7 | I7 VI7 | ii7 V7。第 4 小节用 ii–V 进入 IV，结尾是 I–VI–ii–V 回转；标“½”的和弦只占半小节。",
              mode: .major,
              steps: [
                  .dom7(0), .dom7(3), .dom7(0), .min7(4, length: 0.5), .dom7(0, length: 0.5),
                  .dom7(3), .dom7(3), .dom7(0), .dom7(5),
                  .min7(1), .dom7(4), .dom7(0, length: 0.5), .dom7(5, length: 0.5),
                  .min7(1, length: 0.5), .dom7(4, length: 0.5),
              ],
              forcesSevenths: true),
        .init(id: "turn-1", name: "Turnaround · I7–IV7 | I7–V7",
              detail: "12小节布鲁斯最后两小节的回转：每个和弦半小节。用可移动指型时 I7（6弦根音）和 IV7（5弦根音）在同一品。",
              mode: .major,
              steps: [.dom7(0, length: 0.5), .dom7(3, length: 0.5), .dom7(0, length: 0.5), .dom7(4, length: 0.5)],
              forcesSevenths: true),
        .init(id: "turn-2", name: "Turnaround · I7–vi7 | ii7–V7",
              detail: "把回转换成 I–vi–ii–V，带一点爵士味。小写罗马数字是小七和弦。",
              mode: .major,
              steps: [.dom7(0, length: 0.5), .min7(5, length: 0.5), .min7(1, length: 0.5), .dom7(4, length: 0.5)],
              forcesSevenths: true),
        .init(id: "turn-3", name: "Turnaround · I7–VI7 | II7–V7",
              detail: "把 vi、ii 都换成属七（副属和弦），一路沿五度圈推向 V7，张力更强。",
              mode: .major,
              steps: [.dom7(0, length: 0.5), .dom7(5, length: 0.5), .dom7(1, length: 0.5), .dom7(4, length: 0.5)],
              forcesSevenths: true),
        .init(id: "turn-4", name: "Turnaround · I7–♭III7 | II7–♭II7",
              detail: "半音下行的回转：♭III7 → II7 → ♭II7（三全音替代，代替 V7）→ 回到 I7。",
              mode: .major,
              steps: [.dom7(0, length: 0.5), .dom7(2, length: 0.5, alteration: -1),
                      .dom7(1, length: 0.5), .dom7(1, length: 0.5, alteration: -1)],
              forcesSevenths: true),
    ]

    static let minorTemplates: [ProgressionTemplate] = [
        .init(id: "minor-pop", name: "小调流行 i–VI–III–VII",
              detail: "小调流行歌最常见的循环，深情又有力量。", mode: .minor, steps: s(0, 5, 2, 6)),
        .init(id: "minor-basic", name: "小调终止 i–iv–V–i",
              detail: "V 级用和声小调的大三和弦，回到主和弦的感觉更强。", mode: .minor,
              steps: [ProgressionStep(0), ProgressionStep(3), .harmonicV, ProgressionStep(0)]),
        .init(id: "andalusian", name: "安达卢西亚 i–VII–VI–V",
              detail: "弗拉门戈风格的下行进行，戏剧感十足。", mode: .minor,
              steps: [ProgressionStep(0), ProgressionStep(6), ProgressionStep(5), .harmonicV]),
        .init(id: "minor-epic", name: "史诗 i–VI–VII–i",
              detail: "电影配乐 / 摇滚里常见，宏大而坚定。", mode: .minor, steps: s(0, 5, 6, 0)),
        .init(id: "minor-natural", name: "自然小调 i–iv–v–i",
              detail: "全部用自然小调和弦，柔和、古朴。", mode: .minor, steps: s(0, 3, 4, 0)),
        .init(id: "minor-251", name: "小调爵士 iiø7–V7–i7",
              detail: "小调的 ii–V–i，默认使用七和弦。", mode: .minor,
              steps: [ProgressionStep(1), .harmonicV, ProgressionStep(0), ProgressionStep(0)],
              forcesSevenths: true),
        .init(id: "minor-circle", name: "五度圈 i–iv–VII–III–VI–ii°–V–i",
              detail: "沿着五度圈下行，很多经典老歌都用这个。", mode: .minor,
              steps: [ProgressionStep(0), ProgressionStep(3), ProgressionStep(6), ProgressionStep(2),
                      ProgressionStep(5), ProgressionStep(1), .harmonicV, ProgressionStep(0)]),
        .init(id: "minor-blues", name: "布鲁斯 · 小调12小节",
              detail: "i7–i7–i7–i7 | iv7–iv7–i7–i7 | ♭VI7–V7–i7–V7。比大调布鲁斯更暗、更忧郁（如 The Thrill Is Gone 一类）。",
              mode: .minor,
              steps: [.min7(0), .min7(0), .min7(0), .min7(0), .min7(3), .min7(3), .min7(0), .min7(0),
                      .dom7(5), .dom7(4), .min7(0), .dom7(4)],
              forcesSevenths: true),
    ]
}

// MARK: - 随机生成

/// 按“主 → 下属 → 属 → 主”的功能和声规则随机生成进行
public enum RandomProgression {
    enum Function { case tonic, subdominant, dominant }

    public static func generate(mode: KeyMode, length: Int = 4) -> [ProgressionStep] {
        var rng = SystemRandomNumberGenerator()
        return generate(mode: mode, length: length, using: &rng)
    }

    public static func generate<G: RandomNumberGenerator>(mode: KeyMode, length: Int,
                                                          using rng: inout G) -> [ProgressionStep] {
        let count = max(2, length)
        var steps = [ProgressionStep(0)]
        var function = Function.tonic

        for i in 1..<count {
            let isLast = i == count - 1
            var next: Function
            if isLast {
                next = .dominant // 结尾落在属功能，循环回 I 级时最自然
            } else {
                switch function {
                case .tonic:
                    next = pick([(.subdominant, 5), (.dominant, 2), (.tonic, 3)], &rng)
                case .subdominant:
                    next = pick([(.dominant, 5), (.subdominant, 2), (.tonic, 3)], &rng)
                case .dominant:
                    next = .tonic
                }
                // 倒数第二个和弦不要是属功能，避免 V–V 结尾
                if i == count - 2 && next == .dominant { next = .subdominant }
            }
            let previous = steps.last!.degree
            let options = chords(for: next, mode: mode).filter { $0.degree != previous }
            let pool = options.isEmpty ? chords(for: next, mode: mode) : options
            steps.append(pool.randomElement(using: &rng)!)
            function = next
        }
        return steps
    }

    static func chords(for function: Function, mode: KeyMode) -> [ProgressionStep] {
        switch (mode, function) {
        case (.major, .tonic): return [ProgressionStep(0), ProgressionStep(5), ProgressionStep(2)]
        case (.major, .subdominant): return [ProgressionStep(3), ProgressionStep(3), ProgressionStep(1)]
        case (.major, .dominant): return [ProgressionStep(4), ProgressionStep(4), ProgressionStep(4), ProgressionStep(6)]
        case (.minor, .tonic): return [ProgressionStep(0), ProgressionStep(5), ProgressionStep(2)]
        case (.minor, .subdominant): return [ProgressionStep(3), ProgressionStep(3), ProgressionStep(1)]
        case (.minor, .dominant): return [.harmonicV, .harmonicV, ProgressionStep(4), ProgressionStep(6)]
        }
    }

    private static func pick<G: RandomNumberGenerator>(_ weighted: [(Function, Int)], _ rng: inout G) -> Function {
        let total = weighted.reduce(0) { $0 + $1.1 }
        var r = Int.random(in: 0..<total, using: &rng)
        for (f, w) in weighted {
            if r < w { return f }
            r -= w
        }
        return weighted[0].0
    }
}
