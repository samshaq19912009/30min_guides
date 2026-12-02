import Foundation

// MARK: - 扫弦节奏型

/// 一个格子里右手做什么。右手始终在上下摆动：正拍（偶数格）向下，反拍（奇数格）向上。
public enum Stroke: Hashable, Sendable {
    case down(accent: Bool)
    case up(accent: Bool)
    /// 切音 / 闷音（X）：右手掌侧压住琴弦扫出“嚓”的打击声
    case mute
    /// 空扫：手照样摆动，但不碰弦
    case miss

    public var isAccent: Bool {
        switch self {
        case .down(let a), .up(let a): return a
        default: return false
        }
    }

    public var symbol: String {
        switch self {
        case .down: return "↓"
        case .up: return "↑"
        case .mute: return "X"
        case .miss: return "·"
        }
    }
}

public struct StrumPattern: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let style: String
    public let detail: String
    /// 每小节几拍（4/4 或 3/4）
    public let beatsPerBar: Int
    /// 每拍分几格：2 = 八分音符，4 = 十六分音符
    public let subdivision: Int
    public let strokes: [Stroke]
    /// 默认是否摇摆（shuffle）
    public let swingByDefault: Bool
    public let suggestedBPM: Int

    /// 用字符串写节奏型：d / u = 下 / 上，大写 = 重音，x = 切音，- = 空扫
    init(id: String, name: String, style: String, detail: String, beatsPerBar: Int = 4,
         subdivision: Int = 2, pattern: String, swing: Bool = false, bpm: Int) {
        self.id = id
        self.name = name
        self.style = style
        self.detail = detail
        self.beatsPerBar = beatsPerBar
        self.subdivision = subdivision
        self.swingByDefault = swing
        self.suggestedBPM = bpm
        self.strokes = pattern.filter { !$0.isWhitespace }.enumerated().map { i, ch in
            let downbeat = i % 2 == 0
            switch ch {
            case "d", "D", "u", "U":
                let accent = ch.isUppercase
                return downbeat ? .down(accent: accent) : .up(accent: accent)
            case "x", "X": return .mute
            default: return .miss
            }
        }
    }

    /// 读法，例如 "1 & 2 & 3 & 4 &" 或 "1 e & a 2 e & a …"
    public var countLabels: [String] {
        let sub = subdivision == 4 ? ["e", "&", "a"] : ["&"]
        return (1...beatsPerBar).flatMap { beat in [String(beat)] + sub }
    }

    /// 一行文字写法：空扫用空格
    public var notation: String {
        strokes.map { $0 == .miss ? " " : $0.symbol }.joined()
    }

    /// 方向是否和手的自然摆动一致（正拍向下、反拍向上）
    public var followsPendulum: Bool {
        strokes.enumerated().allSatisfy { i, s in
            switch s {
            case .down: return i % 2 == 0
            case .up: return i % 2 == 1
            default: return true
            }
        }
    }

    public static let all: [StrumPattern] = [
        StrumPattern(id: "quarters", name: "四分音符全下扫", style: "入门",
                     detail: "每拍扫一下，全部向下。先保证换和弦时节奏不断，再学别的节奏型。手仍然在反拍向上空扫，保持钟摆。",
                     pattern: "D- d- d- d-", bpm: 70),
        StrumPattern(id: "eighths", name: "八分音符上下扫", style: "入门",
                     detail: "正拍向下、反拍向上，一拍两下。所有扫弦节奏型都是在这个基础上“空掉”一些格子。",
                     pattern: "Du du du du", bpm: 70),
        StrumPattern(id: "folk", name: "民谣经典：下 下上 上下上", style: "民谣 / 流行",
                     detail: "弹唱里最常见的节奏型。第 3 拍的正拍空扫（手向下但不碰弦），所以听起来是 ↓ ↓↑ ↑↓↑。",
                     pattern: "D- du -u du", bpm: 85),
        StrumPattern(id: "pop", name: "流行：下 下 下上 下上", style: "流行 / 摇滚",
                     detail: "前两拍只扫正拍，后两拍加入反拍，推进感更强，很多流行摇滚歌都用。",
                     pattern: "D- d- du du", bpm: 95),
        StrumPattern(id: "chuck", name: "切音：下 切 下上 切上", style: "流行 / 弹唱",
                     detail: "第 2、4 拍用切音（右手掌侧压弦扫出“嚓”），像加了军鼓，一把吉他就能撑起节奏。",
                     pattern: "D- x- du xu", bpm: 90),
        StrumPattern(id: "reggae", name: "反拍（Ska / Reggae）", style: "雷鬼 / Ska",
                     detail: "只在反拍向上短促地扫，正拍空扫。扫完马上用左手放松压弦把声音切断，越短越有味道。",
                     pattern: "-U -U -U -U", bpm: 80),
        StrumPattern(id: "shuffle", name: "布鲁斯 Shuffle", style: "布鲁斯",
                     detail: "八分音符上下扫，但用三连音的“长-短”摇摆感：下扫占三连音的前两份，上扫只占最后一份。配合和弦进行里的 12 小节布鲁斯练。",
                     pattern: "Du du Du du", swing: true, bpm: 90),
        StrumPattern(id: "waltz", name: "华尔兹 3/4：下 下上 下上", style: "3/4 拍",
                     detail: "三拍子：第 1 拍重音只扫下，第 2、3 拍加上反拍。“强-弱-弱”的律动。",
                     beatsPerBar: 3, pattern: "D- du du", bpm: 90),
        StrumPattern(id: "funk", name: "十六分 Funk", style: "放克",
                     detail: "十六分音符：手每拍上下摆两次（四格）。大量空扫和切音，只有少数格子真正扫响，重音落在 1 和 3 拍。",
                     subdivision: 4, pattern: "D-xu -udx D-xu -ud-", bpm: 85),
        StrumPattern(id: "sixteenths-pop", name: "十六分流行：下 下上上下", style: "流行 / R&B",
                     detail: "十六分音符的常见弹唱型：每拍“下 · 下上”，第 2、4 拍加切音，律动更细碎。",
                     subdivision: 4, pattern: "D-du x-du D-du x-du", bpm: 75),
    ]
}
