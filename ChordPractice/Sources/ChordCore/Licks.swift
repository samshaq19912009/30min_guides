import Foundation

// MARK: - 乐句库（Lick）

/// 左手技巧
public enum LickTechnique: Hashable, Sendable {
    case none
    /// 推弦：推高几个半音
    case bend(Int)
    /// 推弦后揉弦
    case bendVibrato(Int)
    /// 捶弦（从前一个音捶上来）
    case hammer
    /// 勾弦（从前一个音勾下来）
    case pull
    /// 滑音（从前一个音滑过来）
    case slide
    /// 揉弦
    case vibrato

    public var bendSemitones: Int {
        switch self {
        case .bend(let n), .bendVibrato(let n): return n
        default: return 0
        }
    }

    public var hasVibrato: Bool {
        switch self {
        case .vibrato, .bendVibrato: return true
        default: return false
        }
    }

    /// 捶、勾、滑：右手不拨弦，声音轻一点、连起来
    public var isLegato: Bool { self == .hammer || self == .pull || self == .slide }

    public var chineseName: String? {
        switch self {
        case .none: return nil
        case .bend(let n): return n == 1 ? "推半音" : "推全音"
        case .bendVibrato(let n): return (n == 1 ? "推半音" : "推全音") + "后揉弦"
        case .hammer: return "捶弦"
        case .pull: return "勾弦"
        case .slide: return "滑音"
        case .vibrato: return "揉弦"
        }
    }
}

/// 乐句里的一个事件：一个音或者休止
public struct LickEvent: Hashable, Sendable {
    /// 1 = 高音 E 弦 … 6 = 低音 E 弦；nil = 休止
    public let string: Int?
    public let fret: Int
    /// 时值（拍）
    public let beats: Double
    public let technique: LickTechnique
    /// 和弦 / 双音：同时弹的其他音
    public var extra: [LickChordNote] = []
}

/// 和弦里同时弹的一个音
public struct LickChordNote: Hashable, Sendable {
    /// 1 = 高音 E 弦 … 6 = 低音 E 弦
    public let string: Int
    public let fret: Int
}

/// 移到某个调以后，乐句里的一个事件
public struct PlacedLickNote: Hashable, Sendable {
    /// nil = 休止
    public let note: FretNote?
    public let startBeat: Double
    public let beats: Double
    public let technique: LickTechnique
    /// 六线谱写法，例如 "7"、"7b9"、"h7"、"5~"
    public let tabText: String
    /// 级数，例如 "4"、"4↗5"
    public let label: String
    /// 和弦 / 双音里同时弹的其他音
    public var extraNotes: [FretNote] = []

    public var midi: Int? { note?.midi }
    public var isRest: Bool { note == nil }
}

public struct Lick: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let detail: String
    public let type: PentatonicType
    public let usesBlueNote: Bool
    /// 写这个乐句时用的调（主音音高类），换调时整体平移
    let referenceTonic: Int
    public let events: [LickEvent]
    /// 回转乐句：12 小节布鲁斯最后两小节（I → V）用的
    public let isTurnaround: Bool
    /// 这句弹在哪个和弦上：和弦根音比调的主音高几个半音（0 = I 级，5 = IV 级，7 = V 级）；
    /// nil = 整个进行都能用。设了以后，级数按这个和弦的根音来标
    public let chordOffset: Int?

    /// 自己输入的乐句：referenceTonic = 写谱时用的调的主音
    public init(id: String, name: String, detail: String, type: PentatonicType, usesBlueNote: Bool,
                referenceTonic: Int, events: [LickEvent], isTurnaround: Bool = false, chordOffset: Int? = nil) {
        self.isTurnaround = isTurnaround
        self.chordOffset = chordOffset
        self.id = id
        self.name = name
        self.detail = detail
        self.type = type
        self.usesBlueNote = usesBlueNote
        self.referenceTonic = referenceTonic
        self.events = events
    }

    public var totalBeats: Double { events.reduce(0) { $0 + $1.beats } }
    public var bars: Int { Int((totalBeats / 4).rounded(.up)) }

    /// 用到的技巧，例如 ["推全音", "揉弦"]
    public var techniques: [String] {
        var seen = Set<String>()
        return events.compactMap(\.technique.chineseName).filter { seen.insert($0).inserted }
    }

    /// 平移到某个调：选一个让整句落在指板中间（0～17 品）的位置
    public func placed(tonicPitchClass pc: Int) -> [PlacedLickNote] {
        let frets = events.filter { $0.string != nil }.map(\.fret) + events.flatMap { $0.extra.map(\.fret) }
        let low = frets.min() ?? 0, high = frets.max() ?? 0
        let d0 = ((pc - referenceTonic) % 12 + 12) % 12
        let candidates = [d0, d0 - 12].filter { low + $0 >= 0 && high + $0 <= PentatonicScale.maxFret }
        let shift = candidates.contains(0) ? 0 : candidates.min { abs(Double(low + high) / 2 + Double($0) - 7) < abs(Double(low + high) / 2 + Double($1) - 7) } ?? d0

        let scale = PentatonicScale(tonicPitchClass: pc, type: type, includeBlueNote: true)
        // 弹在某个和弦上的乐句：级数相对这个和弦的根音（例如在 F7 上，A 标成 3，E♭ 标成 ♭7）
        let chordRoot = chordOffset.map { MusicKey(tonicPitchClass: (pc + $0) % 12, mode: .major).tonic }
        func degreeOf(_ pitchClass: Int) -> ScaleDegree {
            if let chordRoot { return Self.chromaticDegree(pitchClass, tonic: chordRoot) }
            return scale.degree(forPitchClass: pitchClass) ?? Self.chromaticDegree(pitchClass, tonic: scale.tonic)
        }
        var start = 0.0
        return events.map { e in
            defer { start += e.beats }
            guard let string = e.string else {
                return PlacedLickNote(note: nil, startBeat: start, beats: e.beats, technique: .none,
                                      tabText: "", label: "休")
            }
            let s = 6 - string
            let fret = e.fret + shift
            let midi = GuitarVoicing.openStringMIDI[s] + fret
            let degree = degreeOf(midi % 12)
            let note = FretNote(stringIndex: s, fret: fret, degree: degree)
            var label = degree.label == "1" ? "R" : degree.label
            let bend = e.technique.bendSemitones
            if bend > 0 {
                let target = degreeOf((midi + bend) % 12)
                label += "↗" + (target.label == "1" ? "R" : target.label)
            }
            let tab: String
            switch e.technique {
            case .none: tab = "\(fret)"
            case .bend(let n): tab = "\(fret)b\(fret + n)"
            case .bendVibrato(let n): tab = "\(fret)b\(fret + n)~"
            case .hammer: tab = "h\(fret)"
            case .pull: tab = "p\(fret)"
            case .slide: tab = "/\(fret)"
            case .vibrato: tab = "\(fret)~"
            }
            let extras = e.extra.map { x -> FretNote in
                let xs = 6 - x.string
                let xf = x.fret + shift
                return FretNote(stringIndex: xs, fret: xf, degree: degreeOf((GuitarVoicing.openStringMIDI[xs] + xf) % 12))
            }
            if !extras.isEmpty {
                // 和弦：标出所有音的级数，从低音到高音
                let all = ([note] + extras).sorted { $0.midi < $1.midi }
                label = all.map { $0.degree.label == "1" ? "R" : $0.degree.label }.joined(separator: "·")
            }
            return PlacedLickNote(note: note, startBeat: start, beats: e.beats, technique: e.technique,
                                  tabText: tab, label: label, extraNotes: extras)
        }
    }
}

extension Lick {
    /// 音阶外的音（自己输入的乐句里可能有）：按和主音的距离起名
    static func chromaticDegree(_ pc: Int, tonic: NoteName) -> ScaleDegree {
        let semitones = ((pc - tonic.pitchClass) % 12 + 12) % 12
        let table: [(Int, String)] = [(0, "1"), (1, "♭2"), (1, "2"), (2, "♭3"), (2, "3"), (3, "4"),
                                      (4, "♭5"), (4, "5"), (5, "♭6"), (5, "6"), (6, "♭7"), (6, "7")]
        let (steps, label) = table[semitones]
        return ScaleDegree(note: tonic.transposed(letterSteps: steps, semitones: semitones),
                           label: label, semitones: semitones, isBlue: false)
    }
}

// MARK: - 自己输入的乐句：文字格式

/// 把一行文字解析成乐句。格式（用空格分开）：
/// - 时值（对后面的音一直有效，直到换一个）：w 全音符、h 二分、q 四分、e 八分（默认）、s 十六分、t 三连音八分；后面加 "." 是附点，例如 q.
/// - 音：弦:品，例如 3:7。技巧：3:7b9 推弦推到 9 品的音高，3:h7 捶弦，3:p5 勾弦，3:/7 滑音，3:7~ 揉弦，3:7b9~ 推完揉弦
/// - 休止：r；小节线 | 会被忽略
public enum LickParser {
    public struct Result: Sendable {
        public let events: [LickEvent]
        public let errors: [String]
        public var totalBeats: Double { events.reduce(0) { $0 + $1.beats } }
    }

    public static func parse(_ text: String) -> Result {
        var events: [LickEvent] = []
        var errors: [String] = []
        var duration = 0.5
        let tokens = text.split(whereSeparator: { $0.isWhitespace || $0 == "," || $0 == "，" }).map(String.init)
        for token in tokens {
            if token == "|" { continue }
            if let d = Self.duration(token) {
                duration = d
                continue
            }
            if token == "r" || token == "R" {
                events.append(LickEvent(string: nil, fret: 0, beats: duration, technique: .none))
                continue
            }
            // 连音线：和前一个音连起来，不重新弹，只是把前一个音拉长
            if token.hasSuffix("=") {
                if let last = events.popLast() {
                    events.append(LickEvent(string: last.string, fret: last.fret, beats: last.beats + duration,
                                            technique: last.technique, extra: last.extra))
                } else {
                    errors.append("“\(token)”前面没有可以连的音")
                }
                continue
            }
            // 和弦 / 双音：用 + 连起来，第一个音可以带技巧
            let parts = token.split(separator: "+").map(String.init)
            if var e = Self.note(parts[0], beats: duration) {
                var ok = true
                for part in parts.dropFirst() {
                    if let x = Self.note(part, beats: duration), let string = x.string {
                        e.extra.append(LickChordNote(string: string, fret: x.fret))
                    } else {
                        ok = false
                    }
                }
                if ok { events.append(e) } else { errors.append("看不懂“\(token)”") }
            } else {
                errors.append("看不懂“\(token)”")
            }
        }
        return Result(events: events, errors: errors)
    }

    static func duration(_ token: String) -> Double? {
        var t = token.lowercased()
        var dotted = false
        if t.hasSuffix(".") {
            dotted = true
            t.removeLast()
        }
        let base: Double
        switch t {
        case "w": base = 4
        case "h": base = 2
        case "q": base = 1
        case "e": base = 0.5
        case "s": base = 0.25
        case "t": base = 1.0 / 3
        case "z": base = 0.125
        default: return nil
        }
        return dotted ? base * 1.5 : base
    }

    static func note(_ token: String, beats: Double) -> LickEvent? {
        let parts = token.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, let string = Int(parts[0]), (1...6).contains(string) else { return nil }
        var body = Substring(parts[1])
        var technique: LickTechnique = .none
        switch body.first {
        case "h", "H": technique = .hammer; body = body.dropFirst()
        case "p", "P": technique = .pull; body = body.dropFirst()
        case "/", "\\": technique = .slide; body = body.dropFirst()
        default: break
        }
        var vibrato = false
        if body.hasSuffix("~") {
            vibrato = true
            body = body.dropLast()
        }
        let pieces = body.lowercased().split(separator: "b", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard let fret = Int(pieces[0]), (0...24).contains(fret) else { return nil }
        if pieces.count == 2 {
            guard let target = Int(pieces[1]), (1...3).contains(target - fret), technique == .none else { return nil }
            technique = vibrato ? .bendVibrato(target - fret) : .bend(target - fret)
        } else if vibrato, technique == .none {
            technique = .vibrato
        }
        // 捶 / 勾 / 滑进来再揉弦（例如 3:/9~）：保留捶勾滑，揉弦记号接受但不单独记录
        return LickEvent(string: string, fret: fret, beats: beats, technique: technique)
    }
}

// MARK: - 乐句数据

private func n(_ string: Int, _ fret: Int, _ beats: Double, _ t: LickTechnique = .none) -> LickEvent {
    LickEvent(string: string, fret: fret, beats: beats, technique: t)
}

private func rest(_ beats: Double) -> LickEvent {
    LickEvent(string: nil, fret: 0, beats: beats, technique: .none)
}

private let third = 1.0 / 3

extension Lick {
    /// 小调五声乐句：按 A 小调写（第一把位 5～8 品，第二把位 7～10 品）
    static let minorLicks: [Lick] = [
        Lick(id: "m-descend", name: "下行回到根音",
             detail: "最基础的一句：从第一把位最高处顺着音阶往下走，停在 4 弦的根音上揉弦。所有句子的结尾都可以借用它。",
             type: .minor, usesBlueNote: false, referenceTonic: 9,
             events: [n(1, 8, 0.5), n(1, 5, 0.5), n(2, 8, 0.5), n(2, 5, 0.5), n(3, 7, 0.5), n(3, 5, 0.5),
                      n(4, 7, 2, .vibrato), rest(3)]),
        Lick(id: "m-bend45", name: "经典推弦：4 推到 5",
             detail: "3 弦第一把位无名指的 4 级音推全音到 5 级。推弦要推准音高：先在 3 弦往上两品弹一下，听清楚要推到的音。",
             type: .minor, usesBlueNote: false, referenceTonic: 9,
             events: [n(3, 7, 1, .bend(2)), n(2, 5, 0.5), n(2, 8, 0.5), n(1, 5, 2, .vibrato), rest(4)]),
        Lick(id: "m-unison", name: "同音推弦",
             detail: "2 弦 ♭7 推全音到根音，和 1 弦的根音是同一个音高。推完马上弹 1 弦对照，推不准一听就知道。",
             type: .minor, usesBlueNote: false, referenceTonic: 9,
             events: [n(2, 8, 1, .bend(2)), n(1, 5, 0.5), n(2, 8, 0.5), n(2, 5, 1), n(3, 7, 0.5),
                      n(4, 7, 2, .vibrato), rest(2.5)]),
        Lick(id: "m-blues-chromatic", name: "布鲁斯半音下行 5 → ♭5 → 4",
             detail: "布鲁斯音阶最有代表性的一句：5、♭5、4 连着半音往下走。♭5 只是路过，不要停。",
             type: .minor, usesBlueNote: true, referenceTonic: 9,
             events: [n(1, 5, 0.5), n(2, 8, 0.5), n(2, 5, 0.5), n(3, 8, 0.5), n(3, 7, 0.5), n(3, 5, 0.5),
                      n(4, 7, 2, .vibrato), rest(3)]),
        Lick(id: "m-triplets", name: "摇滚三连音循环",
             detail: "1 弦勾弦 + 2 弦，三个音一组不停重复，是摇滚独奏里最常见的“加速”手段。先慢速把三连音弹匀。",
             type: .minor, usesBlueNote: false, referenceTonic: 9,
             events: [n(1, 8, third), n(1, 5, third, .pull), n(2, 8, third),
                      n(1, 8, third), n(1, 5, third, .pull), n(2, 8, third),
                      n(1, 8, third), n(1, 5, third, .pull), n(2, 8, third),
                      n(3, 7, 1, .bendVibrato(2)), n(2, 5, 0.5), n(3, 7, 0.5), n(4, 7, 2, .vibrato), rest(1)]),
        Lick(id: "m-box2", name: "第二把位的高音句",
             detail: "往上移到第二把位（比第一把位高两三品）。1 弦的 4 推到 5，再走回 2 弦，最后停在 5 级音上，留一点没说完的感觉。",
             type: .minor, usesBlueNote: false, referenceTonic: 9,
             events: [n(2, 10, 0.5), n(1, 8, 0.5), n(1, 10, 1, .bend(2)), n(1, 8, 0.5), n(2, 10, 0.5),
                      n(2, 8, 0.5), n(3, 9, 2, .vibrato), rest(2.5)]),
        Lick(id: "m-call", name: "问句 + 答句",
             detail: "前半句往上走、停在 5 级（像在提问），休息两拍，后半句往下走、回到根音（像在回答）。照这个结构自己编句子。",
             type: .minor, usesBlueNote: false, referenceTonic: 9,
             events: [n(3, 5, 0.5), n(3, 7, 0.5), n(2, 5, 1), rest(2),
                      n(2, 8, 0.5), n(2, 5, 0.5), n(3, 7, 0.5), n(3, 5, 0.5), n(4, 7, 2, .vibrato)]),
    ]

    /// 大调五声乐句：按 G 大调写（6 弦根音的把位，2～5 品）
    static let majorLicks: [Lick] = [
        Lick(id: "M-hammer", name: "乡村捶弦 2 → 3",
             detail: "从 2 级捶到 3 级，是大调五声最有“乡村味”的一个动作。停在高音的根音上。",
             type: .major, usesBlueNote: false, referenceTonic: 7,
             events: [n(3, 2, 0.5), n(3, 4, 0.5, .hammer), n(2, 3, 0.5), n(2, 5, 0.5), n(1, 3, 2, .vibrato), rest(4)]),
        Lick(id: "M-bend23", name: "推弦 2 → 3",
             detail: "3 弦的 2 级推全音到 3 级。大调里推到 3 级音最“甜”，是乡村和流行独奏的招牌。",
             type: .major, usesBlueNote: false, referenceTonic: 7,
             events: [n(3, 2, 1, .bend(2)), n(2, 3, 0.5), n(3, 4, 0.5), n(4, 5, 2, .vibrato), rest(4)]),
        Lick(id: "M-descend", name: "下行回到根音",
             detail: "顺着大调五声往下走回根音。和小调那句手形不一样，但思路相同：任何一句都可以用它结尾。",
             type: .major, usesBlueNote: false, referenceTonic: 7,
             events: [n(1, 5, 0.5), n(1, 3, 0.5), n(2, 5, 0.5), n(2, 3, 0.5), n(3, 4, 0.5), n(3, 2, 0.5),
                      n(4, 5, 2, .vibrato), rest(3)]),
        Lick(id: "M-blue3", name: "大调布鲁斯 ♭3 → 3",
             detail: "在 2 级和 3 级之间插进 ♭3，用捶弦滑进 3 级。大调里加一点蓝调味，用得少才好听。",
             type: .major, usesBlueNote: true, referenceTonic: 7,
             events: [n(4, 5, 0.5), n(3, 2, 0.5), n(3, 3, 0.5), n(3, 4, 0.5, .hammer), n(2, 3, 1), n(3, 4, 0.5),
                      n(4, 5, 2, .vibrato), rest(2.5)]),
        Lick(id: "M-slide6", name: "滑音到 6 级",
             detail: "2 弦从 5 级滑到 6 级，最后停在 3 级上。停在 3 级比停在根音更“甜”，听起来还没完全结束。",
             type: .major, usesBlueNote: false, referenceTonic: 7,
             events: [n(2, 3, 0.5), n(2, 5, 1, .slide), n(1, 3, 0.5), n(2, 5, 0.5), n(3, 4, 2, .vibrato), rest(3.5)]),
        Lick(id: "M-call", name: "问句 + 答句",
             detail: "前半句往上走、停在 3 级，休息两拍；后半句往下走、回到根音。照这个结构自己编句子。",
             type: .major, usesBlueNote: false, referenceTonic: 7,
             events: [n(4, 5, 0.5), n(3, 2, 0.5), n(3, 4, 1), rest(2),
                      n(2, 5, 0.5), n(2, 3, 0.5), n(3, 4, 0.5), n(3, 2, 0.5), n(4, 5, 2, .vibrato)]),
    ]

    /// 回转乐句（Turnaround）：按 A 调写，占 12 小节布鲁斯的第 11、12 小节（A7 → E7），
    /// 第 12 小节落在 V 级（E7）上，把音乐送回第 1 小节
    public static let turnarounds: [Lick] = [
        Lick(id: "t-inner", name: "内声半音下行 5 → ♭5 → 4 → 3",
             detail: "最经典的回转：1 弦的根音 A 不动，3 弦从 5 级（E）一品一品往下走到 3 级（C♯），然后第 12 小节弹 E7 的琶音。原本常弹成双音，这里拆开一个一个弹，先把线条听清楚。",
             type: .major, usesBlueNote: true, referenceTonic: 9,
             events: [n(3, 9, 0.5), n(1, 5, 0.5), n(3, 8, 0.5), n(1, 5, 0.5),
                      n(3, 7, 0.5), n(1, 5, 0.5), n(3, 6, 0.5), n(1, 5, 0.5),
                      n(5, 7, 1), n(4, 6, 0.5), n(4, 9, 0.5), n(3, 7, 0.5), n(4, 9, 0.5), n(5, 7, 1, .vibrato)],
             isTurnaround: true),
        Lick(id: "t-b7", name: "♭7 → 6 → ♭6 → 5 下行",
             detail: "从主和弦的 ♭7（G）半音往下走到 5 级（E），正好落在 V 级的根音上；1 弦的 A 当持续音。贝斯也这样往下走时特别“对味”。",
             type: .major, usesBlueNote: false, referenceTonic: 9,
             events: [n(2, 8, 0.5), n(1, 5, 0.5), n(2, 7, 0.5), n(1, 5, 0.5),
                      n(2, 6, 0.5), n(1, 5, 0.5), n(2, 5, 0.5), n(1, 5, 0.5),
                      n(5, 7, 1), n(4, 6, 0.5), n(4, 9, 0.5), n(3, 7, 0.5), n(4, 9, 0.5), n(5, 7, 1, .vibrato)],
             isTurnaround: true),
        Lick(id: "t-walkup", name: "低音上行 A → C♯ → D → D♯ → E",
             detail: "反过来往上走：从根音经过 3 级、4 级、♯4 级，半音爬到 V 级的根音。Boogie、Shuffle 里最常见，像贝斯在“推”着乐队回到开头。",
             type: .major, usesBlueNote: false, referenceTonic: 9,
             events: [n(6, 5, 1), n(5, 4, 1), n(5, 5, 1), n(5, 6, 1),
                      n(5, 7, 1), n(4, 6, 0.5), n(4, 9, 0.5), n(3, 7, 0.5), n(4, 9, 0.5), n(5, 7, 1, .vibrato)],
             isTurnaround: true),
        Lick(id: "t-sharp9", name: "五声下行 + V7♯9 的 ♯9",
             detail: "第 11 小节用小调五声往下走回根音，第 12 小节弹 E7 的根音、3 音、♭7，最后停在 ♯9（G）上揉弦——就是 7♯9 和弦那个又大又小的声音，配“九和弦 / 7♯9”那个布鲁斯进行最合适。",
             type: .major, usesBlueNote: false, referenceTonic: 9,
             events: [n(1, 8, 0.5), n(1, 5, 0.5), n(2, 8, 0.5), n(2, 5, 0.5), n(3, 7, 0.5), n(3, 5, 0.5), n(4, 7, 1),
                      n(5, 7, 1), n(4, 6, 0.5), n(3, 7, 0.5), n(2, 8, 2, .vibrato)],
             isTurnaround: true),
    ]

    public static let all: [Lick] = minorLicks + majorLicks

    public static func licks(for type: PentatonicType) -> [Lick] {
        all.filter { $0.type == type }
    }
}
