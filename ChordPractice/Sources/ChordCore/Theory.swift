import Foundation

// MARK: - 音名

public enum Letter: Int, CaseIterable, Sendable {
    case C, D, E, F, G, A, B

    var naturalPitchClass: Int { [0, 2, 4, 5, 7, 9, 11][rawValue] }
    var name: String { ["C", "D", "E", "F", "G", "A", "B"][rawValue] }
}

/// 带正确拼写的音名（例如 F# 大调里是 E# 而不是 F）
public struct NoteName: Hashable, Sendable, CustomStringConvertible {
    public let letter: Letter
    public let accidental: Int // -2 ... +2

    public init(letter: Letter, accidental: Int = 0) {
        self.letter = letter
        self.accidental = accidental
    }

    /// 解析 "C", "F#", "Bb" 这样的字符串
    public init?(_ text: String) {
        guard let first = text.first,
              let letter = Letter.allCases.first(where: { $0.name == String(first) }) else { return nil }
        var acc = 0
        for ch in text.dropFirst() {
            switch ch {
            case "#", "♯": acc += 1
            case "b", "♭": acc -= 1
            default: return nil
            }
        }
        self.init(letter: letter, accidental: acc)
    }

    public var pitchClass: Int { ((letter.naturalPitchClass + accidental) % 12 + 12) % 12 }

    public var description: String {
        let acc: String
        switch accidental {
        case ..<(-1): acc = "bb"
        case -1: acc = "b"
        case 1: acc = "#"
        case 2...: acc = "##"
        default: acc = ""
        }
        return letter.name + acc
    }

    /// 用 ♯ ♭ 符号显示
    public var display: String {
        let acc: String
        switch accidental {
        case ..<(-1): acc = "♭♭"
        case -1: acc = "♭"
        case 1: acc = "♯"
        case 2...: acc = "𝄪"
        default: acc = ""
        }
        return letter.name + acc
    }

    /// 向上移动 `letterSteps` 个字母、`semitones` 个半音，得到拼写正确的音名
    public func transposed(letterSteps: Int, semitones: Int) -> NoteName {
        let newLetter = Letter(rawValue: (letter.rawValue + letterSteps) % 7)!
        let target = (pitchClass + semitones) % 12
        var diff = (target - newLetter.naturalPitchClass) % 12
        if diff > 6 { diff -= 12 }
        if diff < -6 { diff += 12 }
        return NoteName(letter: newLetter, accidental: diff)
    }
}

// MARK: - 调式

public enum KeyMode: String, CaseIterable, Identifiable, Sendable {
    case major, minor

    public var id: String { rawValue }
    public var displayName: String { self == .major ? "大调" : "小调" }

    /// 每个音级相对主音的半音数（小调为自然小调）
    var intervals: [Int] {
        switch self {
        case .major: return [0, 2, 4, 5, 7, 9, 11]
        case .minor: return [0, 2, 3, 5, 7, 8, 10]
        }
    }

    var triadQualities: [ChordQuality] {
        switch self {
        case .major: return [.major, .minor, .minor, .major, .major, .minor, .diminished]
        case .minor: return [.minor, .diminished, .major, .minor, .minor, .major, .major]
        }
    }

    var seventhQualities: [ChordQuality] {
        switch self {
        case .major: return [.major7, .minor7, .minor7, .major7, .dominant7, .minor7, .halfDiminished7]
        case .minor: return [.minor7, .halfDiminished7, .major7, .minor7, .minor7, .major7, .dominant7]
        }
    }

    /// 选择器里列出的 12 个主音（按常用拼写）
    public var tonicNames: [String] {
        switch self {
        case .major: return ["C", "Db", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
        case .minor: return ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "G#", "A", "Bb", "B"]
        }
    }
}

public struct MusicKey: Hashable, Sendable {
    public let tonic: NoteName
    public let mode: KeyMode

    public init(tonic: NoteName, mode: KeyMode) {
        self.tonic = tonic
        self.mode = mode
    }

    /// 根据主音的音高类（0 = C ... 11 = B）创建，自动选用常用拼写
    public init(tonicPitchClass pc: Int, mode: KeyMode) {
        let name = mode.tonicNames.compactMap { NoteName($0) }.first(where: { $0.pitchClass == ((pc % 12) + 12) % 12 })!
        self.init(tonic: name, mode: mode)
    }

    public var name: String { tonic.display + " " + mode.displayName }

    /// 第 degree 级音（0 = 主音）
    public func scaleNote(_ degree: Int) -> NoteName {
        let d = ((degree % 7) + 7) % 7
        return tonic.transposed(letterSteps: d, semitones: mode.intervals[d])
    }

    public var scale: [NoteName] { (0..<7).map(scaleNote) }

    public func diatonicQuality(degree: Int, sevenths: Bool) -> ChordQuality {
        sevenths ? mode.seventhQualities[degree] : mode.triadQualities[degree]
    }

    public func chord(for step: ProgressionStep, sevenths: Bool) -> Chord {
        let quality: ChordQuality
        if sevenths {
            quality = step.seventhOverride ?? diatonicQuality(degree: step.degree, sevenths: true)
        } else {
            quality = step.triadOverride ?? diatonicQuality(degree: step.degree, sevenths: false)
        }
        let natural = scaleNote(step.degree)
        let root = NoteName(letter: natural.letter, accidental: natural.accidental + step.alteration)
        return Chord(root: root, quality: quality, degree: step.degree, alteration: step.alteration)
    }

    public func diatonicChords(sevenths: Bool) -> [Chord] {
        (0..<7).map { chord(for: ProgressionStep($0), sevenths: sevenths) }
    }
}

// MARK: - 和弦

public enum ChordQuality: String, CaseIterable, Sendable {
    case major, minor, diminished, dominant7, major7, minor7, halfDiminished7, dominant9, dominant7Sharp9

    public var suffix: String {
        switch self {
        case .major: return ""
        case .minor: return "m"
        case .diminished: return "dim"
        case .dominant7: return "7"
        case .major7: return "maj7"
        case .minor7: return "m7"
        case .halfDiminished7: return "m7♭5"
        case .dominant9: return "9"
        case .dominant7Sharp9: return "7♯9"
        }
    }

    public var chineseName: String {
        switch self {
        case .major: return "大三和弦"
        case .minor: return "小三和弦"
        case .diminished: return "减三和弦"
        case .dominant7: return "属七和弦"
        case .major7: return "大七和弦"
        case .minor7: return "小七和弦"
        case .halfDiminished7: return "半减七和弦"
        case .dominant9: return "属九和弦"
        case .dominant7Sharp9: return "属七升九和弦"
        }
    }

    /// (字母步数, 半音数)，从根音开始
    var tones: [(Int, Int)] {
        switch self {
        case .major: return [(0, 0), (2, 4), (4, 7)]
        case .minor: return [(0, 0), (2, 3), (4, 7)]
        case .diminished: return [(0, 0), (2, 3), (4, 6)]
        case .dominant7: return [(0, 0), (2, 4), (4, 7), (6, 10)]
        case .major7: return [(0, 0), (2, 4), (4, 7), (6, 11)]
        case .minor7: return [(0, 0), (2, 3), (4, 7), (6, 10)]
        case .halfDiminished7: return [(0, 0), (2, 3), (4, 6), (6, 10)]
        // 九音写在最后（比根音高一个八度多一个全音）
        case .dominant9: return [(0, 0), (2, 4), (4, 7), (6, 10), (1, 2)]
        case .dominant7Sharp9: return [(0, 0), (2, 4), (4, 7), (6, 10), (1, 3)]
        }
    }

    var isMajorFamily: Bool { self == .major || self == .major7 || isDominant }

    /// 属七、属九、属七升九：布鲁斯里 I、IV、V 都可以用
    public var isDominant: Bool { self == .dominant7 || self == .dominant9 || self == .dominant7Sharp9 }
}

public struct Chord: Hashable, Sendable {
    public let root: NoteName
    public let quality: ChordQuality
    /// 在调内的级数（0 = I 级），用于显示罗马数字
    public let degree: Int?
    /// 相对调内音的升降：-1 = ♭（例如 ♭II7、♭III7），+1 = ♯
    public let alteration: Int

    public init(root: NoteName, quality: ChordQuality, degree: Int? = nil, alteration: Int = 0) {
        self.root = root
        self.quality = quality
        self.degree = degree
        self.alteration = alteration
    }

    public var name: String { root.display + quality.suffix }

    public var notes: [NoteName] {
        quality.tones.map { root.transposed(letterSteps: $0.0, semitones: $0.1) }
    }

    public var pitchClasses: Set<Int> { Set(notes.map(\.pitchClass)) }

    /// 例如 I、vi、V7、viiø7
    public var romanNumeral: String {
        guard let degree else { return "" }
        let numerals = ["I", "II", "III", "IV", "V", "VI", "VII"]
        let prefix = alteration < 0 ? "♭" : (alteration > 0 ? "♯" : "")
        let base = prefix + (quality.isMajorFamily ? numerals[degree] : numerals[degree].lowercased())
        switch quality {
        case .major, .minor: return base
        case .diminished: return base + "°"
        case .dominant7, .minor7: return base + "7"
        case .major7: return base + "maj7"
        case .halfDiminished7: return base + "ø7"
        case .dominant9: return base + "9"
        case .dominant7Sharp9: return base + "7♯9"
        }
    }
}
