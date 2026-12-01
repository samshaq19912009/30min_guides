import Foundation

/// 和弦进行中的一步：级数（0 = I 级）+ 可选的和弦性质覆盖（比如小调里的大 V 级）
public struct ProgressionStep: Hashable, Sendable {
    public let degree: Int
    public let triadOverride: ChordQuality?
    public let seventhOverride: ChordQuality?

    public init(_ degree: Int, triad: ChordQuality? = nil, seventh: ChordQuality? = nil) {
        self.degree = degree
        self.triadOverride = triad
        self.seventhOverride = seventh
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
        .init(id: "blues", name: "12小节布鲁斯",
              detail: "I–I–I–I–IV–IV–I–I–V–IV–I–V，全部用属七和弦。", mode: .major,
              steps: [0, 0, 0, 0, 3, 3, 0, 0, 4, 3, 0, 4].map {
                  ProgressionStep($0, triad: .dominant7, seventh: .dominant7)
              }),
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
