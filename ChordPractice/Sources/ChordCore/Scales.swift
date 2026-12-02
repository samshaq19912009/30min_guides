import Foundation

// MARK: - 五声音阶

public enum PentatonicType: String, CaseIterable, Identifiable, Sendable {
    case major, minor

    public var id: String { rawValue }
    public var displayName: String { self == .major ? "大调五声" : "小调五声" }

    /// (字母步数, 半音数, 级数写法)
    var tones: [(Int, Int, String)] {
        switch self {
        case .major: return [(0, 0, "1"), (1, 2, "2"), (2, 4, "3"), (4, 7, "5"), (5, 9, "6")]
        case .minor: return [(0, 0, "1"), (2, 3, "♭3"), (3, 5, "4"), (4, 7, "5"), (6, 10, "♭7")]
        }
    }

    /// 加进去就变成“布鲁斯音阶”的那个蓝调音
    var blueTone: (Int, Int, String) {
        switch self {
        case .major: return (2, 3, "♭3") // 大调布鲁斯音阶：1 2 ♭3 3 5 6
        case .minor: return (4, 6, "♭5") // 小调布鲁斯音阶：1 ♭3 4 ♭5 5 ♭7
        }
    }

    var keyMode: KeyMode { self == .major ? .major : .minor }

    public var character: String {
        switch self {
        case .major:
            return "明亮、开阔、带点乡村味。就是大调音阶去掉 4 和 7 两个“容易冲突”的音，乡村、流行、南方摇滚独奏里非常常用。"
        case .minor:
            return "摇滚和布鲁斯独奏的头号音阶。就是自然小调去掉 2 和 ♭6，怎么弹都不太会错，最适合入门即兴。"
        }
    }
}

/// 音阶里的一个音级
public struct ScaleDegree: Hashable, Sendable {
    public let note: NoteName
    /// 级数写法，例如 "1"、"♭3"
    public let label: String
    public let semitones: Int
    public let isBlue: Bool
}

/// 指板上的一个音
public struct FretNote: Hashable, Sendable {
    /// 0 = 6 弦（低音 E）… 5 = 1 弦（高音 E）
    public let stringIndex: Int
    public let fret: Int
    public let degree: ScaleDegree

    public var stringNumber: Int { 6 - stringIndex }
    public var midi: Int { GuitarVoicing.openStringMIDI[stringIndex] + fret }
    public var isRoot: Bool { degree.semitones == 0 }
}

public struct PentatonicScale: Hashable, Sendable {
    public let tonic: NoteName
    public let type: PentatonicType
    public let includeBlueNote: Bool

    /// 指板图画到第几品
    public static let maxFret = 17
    public static let positionCount = 5

    public init(tonicPitchClass: Int, type: PentatonicType, includeBlueNote: Bool = false) {
        self.tonic = MusicKey(tonicPitchClass: tonicPitchClass, mode: type.keyMode).tonic
        self.type = type
        self.includeBlueNote = includeBlueNote
    }

    public var name: String {
        tonic.display + " " + (includeBlueNote ? (type == .major ? "大调布鲁斯音阶" : "小调布鲁斯音阶") : type.displayName)
    }

    /// 五个音（加上蓝调音时是六个），按音高排列
    public var degrees: [ScaleDegree] {
        var tones = type.tones.map { ($0.0, $0.1, $0.2, false) }
        if includeBlueNote {
            let b = type.blueTone
            tones.append((b.0, b.1, b.2, true))
            tones.sort { $0.1 < $1.1 }
        }
        return tones.map { letterSteps, semitones, label, isBlue in
            ScaleDegree(note: tonic.transposed(letterSteps: letterSteps, semitones: semitones),
                        label: label, semitones: semitones, isBlue: isBlue)
        }
    }

    /// 关系大 / 小调：同一组五个音，换一个主音
    public var relative: PentatonicScale {
        switch type {
        case .minor: return PentatonicScale(tonicPitchClass: (tonic.pitchClass + 3) % 12, type: .major,
                                            includeBlueNote: includeBlueNote)
        case .major: return PentatonicScale(tonicPitchClass: (tonic.pitchClass + 9) % 12, type: .minor,
                                            includeBlueNote: includeBlueNote)
        }
    }

    func degree(forPitchClass pc: Int) -> ScaleDegree? {
        degrees.first { $0.note.pitchClass == pc }
    }

    /// 整个指板上所有的音阶音
    public var allNotes: [FretNote] {
        var result: [FretNote] = []
        for s in 0..<6 {
            for fret in 0...Self.maxFret {
                let pc = (GuitarVoicing.openStringMIDI[s] + fret) % 12
                if let d = degree(forPitchClass: pc) {
                    result.append(FretNote(stringIndex: s, fret: fret, degree: d))
                }
            }
        }
        return result
    }

    /// 第 index 个把位（0…4）。从 6 弦上第 index 个音级开始，每根弦两个音，按音高从低到高排列；
    /// 打开蓝调音时，蓝调音插在所在的弦上。
    public func position(_ index: Int) -> [FretNote] {
        let open = GuitarVoicing.openStringMIDI
        let core = type.tones.map { tonic.transposed(letterSteps: $0.0, semitones: $0.1).pitchClass }
        let startPC = core[((index % 5) + 5) % 5]
        let startFret = ((startPC - open[0] % 12) % 12 + 12) % 12
        var pitch = open[0] + startFret

        // 从起始音往上取 12 个五声音
        var pitches: [Int] = []
        while pitches.count < 12 {
            if core.contains(pitch % 12) { pitches.append(pitch) }
            pitch += 1
        }
        var notes: [FretNote] = pitches.enumerated().map { i, p in
            let s = i / 2
            return FretNote(stringIndex: s, fret: p - open[s], degree: degree(forPitchClass: p % 12)!)
        }

        if includeBlueNote {
            let bluePC = tonic.transposed(letterSteps: type.blueTone.0, semitones: type.blueTone.1).pitchClass
            for p in pitches.first!...pitches.last! where p % 12 == bluePC {
                // 放在“该弦第一个音 < 蓝调音”的最高那根弦上
                guard let s = (0..<6).last(where: { pitches[$0 * 2] < p }) else { continue }
                notes.append(FretNote(stringIndex: s, fret: p - open[s], degree: degree(forPitchClass: bluePC)!))
            }
            notes.sort { $0.midi < $1.midi }
        }
        return notes
    }

    /// 这个把位覆盖的品位范围
    public func fretRange(ofPosition index: Int) -> ClosedRange<Int> {
        let frets = position(index).map(\.fret)
        return frets.min()!...frets.max()!
    }

    /// 一指一品：把位最低的一品用食指
    public func finger(for note: FretNote, inPosition index: Int) -> Int {
        guard note.fret > 0 else { return 0 }
        let low = max(fretRange(ofPosition: index).lowerBound, 1)
        return min(max(note.fret - low + 1, 1), 4)
    }
}

// MARK: - 练习模式（模进）

/// 音阶练习的模进方式。除了“上行 + 下行”，其余都是把一个小音型（用音阶里的相对位置表示）
/// 一级一级往上挪，到顶后再用同样的音型往下挪。
public enum ScalePattern: String, CaseIterable, Identifiable, Sendable {
    case upDown, threes, threesReverse, fours, foursReturn, skips, skipReturn, sixes

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .upDown: return "上行 + 下行"
        case .threes: return "三音模进 1-2-3"
        case .threesReverse: return "三音模进·反向 3-2-1"
        case .fours: return "四音模进 1-2-3-4"
        case .foursReturn: return "四音回旋 1-2-3-1"
        case .skips: return "隔音跳进 1-3"
        case .skipReturn: return "跳进回落 1-3-2"
        case .sixes: return "六音模进 1-2-3-4-5-6"
        }
    }

    /// 例子：用音阶里的第几个音表示
    public var formula: String {
        switch self {
        case .upDown: return "1 2 3 4 5 … 最高音 … 5 4 3 2 1"
        case .threes: return "1-2-3, 2-3-4, 3-4-5 …"
        case .threesReverse: return "3-2-1, 4-3-2, 5-4-3 …"
        case .fours: return "1-2-3-4, 2-3-4-5, 3-4-5-6 …"
        case .foursReturn: return "1-2-3-1, 2-3-4-2, 3-4-5-3 …"
        case .skips: return "1-3, 2-4, 3-5, 4-6 …"
        case .skipReturn: return "1-3-2, 2-4-3, 3-5-4 …"
        case .sixes: return "1-2-3-4-5-6, 2-3-4-5-6-7 …"
        }
    }

    public var detail: String {
        switch self {
        case .upDown: return "从最低音弹到最高音再弹回来，先把把位记熟。"
        case .threes: return "最经典的模进。每组三个音，每次往上挪一个音；配三连音节奏最顺。"
        case .threesReverse: return "每组三个音倒着弹，整体仍然往上走。和正向模进交替练，手指更灵活。"
        case .fours: return "每组四个音，配八分 / 十六分音符正好一拍一组，适合加速度。"
        case .foursReturn: return "弹三个音再回到起点，像一个小转圈，摇滚独奏里很常见。"
        case .skips: return "每次跳过一个音，听起来更“旋律化”，也能打破只会顺着爬音阶的习惯。"
        case .skipReturn: return "先跳上去再退回一步，跨弦较多，练拨片的精准度。"
        case .sixes: return "每组六个音，配十六分音符三连音或六连音，速弹乐手的常用练习。"
        }
    }

    /// 音型：相对起点的音阶位置。nil 表示“上行 + 下行”
    var offsets: [Int]? {
        switch self {
        case .upDown: return nil
        case .threes: return [0, 1, 2]
        case .threesReverse: return [2, 1, 0]
        case .fours: return [0, 1, 2, 3]
        case .foursReturn: return [0, 1, 2, 0]
        case .skips: return [0, 2]
        case .skipReturn: return [0, 2, 1]
        case .sixes: return [0, 1, 2, 3, 4, 5]
        }
    }

    /// 每组几个音（用来在界面上分组显示）；“上行 + 下行”不分组
    public var groupSize: Int? { offsets?.count }

    /// 把从低到高排好的音排成练习顺序
    public func apply<T>(_ ascending: [T]) -> [T] {
        let n = ascending.count
        guard n > 1 else { return ascending }
        guard let offsets else {
            return ascending + ascending.reversed().dropFirst().dropLast()
        }
        let span = (offsets.max() ?? 0) + 1
        guard n >= span else { return ascending }
        let descending = Array(ascending.reversed())
        var result: [T] = []
        for line in [ascending, descending] {
            for start in 0...(n - span) {
                result += offsets.map { line[start + $0] }
            }
        }
        return result
    }
}
