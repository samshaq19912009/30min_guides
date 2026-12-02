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

// MARK: - 练习模式

public enum ScalePattern: String, CaseIterable, Identifiable, Sendable {
    case upDown, threes, fours

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .upDown: return "上行 + 下行"
        case .threes: return "三音一组"
        case .fours: return "四音一组"
        }
    }

    public var detail: String {
        switch self {
        case .upDown: return "从最低音弹到最高音再弹回来，先把把位记熟。"
        case .threes: return "1-2-3、2-3-4、3-4-5……每次往上挪一个音，下行同理。练手指独立性和乐句感。"
        case .fours: return "1-2-3-4、2-3-4-5……比三音一组更长，适合加快速度。"
        }
    }

    /// 把从低到高排好的音排成练习顺序
    public func apply<T>(_ ascending: [T]) -> [T] {
        let n = ascending.count
        guard n > 1 else { return ascending }
        switch self {
        case .upDown:
            return ascending + ascending.reversed().dropFirst().dropLast()
        case .threes, .fours:
            let size = self == .threes ? 3 : 4
            guard n >= size else { return ascending }
            var up: [T] = []
            for i in 0...(n - size) { up += ascending[i..<(i + size)] }
            let desc = Array(ascending.reversed())
            var down: [T] = []
            for i in 0...(n - size) { down += desc[i..<(i + size)] }
            return up + down
        }
    }
}
