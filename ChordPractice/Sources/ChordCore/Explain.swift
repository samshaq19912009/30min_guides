import Foundation

// MARK: - 和弦组成音

/// 和弦里的一个组成音，以及它在和弦里的角色
public struct ChordTone: Hashable, Sendable {
    public let note: NoteName
    /// 距离根音的半音数
    public let semitones: Int
    /// 根音 / 三音 / 五音 / 七音
    public let role: String
    /// 纯一度 / 大三度 / 小三度 / 纯五度 / 减五度 / 小七度 / 大七度
    public let interval: String
    /// 级数写法：1、3、♭3、5、♭5、7、♭7
    public let symbol: String
    /// 指板图上的短标签：R、3、♭3 ……
    public var shortLabel: String { semitones == 0 ? "R" : symbol }
}

extension Chord {
    public var tones: [ChordTone] {
        zip(notes, quality.tones).map { note, tone in
            let (role, interval, symbol) = Self.describe(letterSteps: tone.0, semitones: tone.1)
            return ChordTone(note: note, semitones: tone.1, role: role, interval: interval, symbol: symbol)
        }
    }

    /// 例如 "1 3 5 ♭7"
    public var formula: String { tones.map(\.symbol).joined(separator: " ") }

    public func tone(forPitchClass pc: Int) -> ChordTone? {
        tones.first { $0.note.pitchClass == pc }
    }

    static func describe(letterSteps: Int, semitones: Int) -> (String, String, String) {
        switch (letterSteps, semitones) {
        case (0, _): return ("根音", "纯一度", "1")
        case (2, 3): return ("三音", "小三度", "♭3")
        case (2, 4): return ("三音", "大三度", "3")
        case (4, 6): return ("五音", "减五度", "♭5")
        case (4, 7): return ("五音", "纯五度", "5")
        case (4, 8): return ("五音", "增五度", "♯5")
        case (6, 10): return ("七音", "小七度", "♭7")
        case (6, 11): return ("七音", "大七度", "7")
        case (6, 9): return ("七音", "减七度", "𝄫7")
        case (1, 2): return ("九音", "大九度", "9")
        case (1, 3): return ("九音", "增九度", "♯9")
        default: return ("和弦音", "\(semitones) 个半音", "?")
        }
    }
}

extension ChordQuality {
    public var englishName: String {
        switch self {
        case .major: return "major"
        case .minor: return "minor"
        case .diminished: return "diminished"
        case .dominant7: return "dominant 7th"
        case .major7: return "major 7th"
        case .minor7: return "minor 7th"
        case .halfDiminished7: return "half-diminished 7th"
        case .dominant9: return "dominant 9th"
        case .dominant7Sharp9: return "dominant 7th sharp 9"
        }
    }

    /// 这种和弦听起来是什么感觉
    public var character: String {
        switch self {
        case .major: return "明亮、稳定、开朗。"
        case .minor: return "柔和、忧郁、内省。"
        case .diminished: return "紧张、不稳定，迫切地想要解决。"
        case .dominant7: return "明亮但带紧张感，♭7 让它想往下一个和弦走；布鲁斯的标志声音。"
        case .major7: return "温柔、梦幻、有空气感，常见于爵士、Bossa Nova、City Pop。"
        case .minor7: return "比小三和弦更圆润、更放松，爵士和 R&B 里非常常用。"
        case .halfDiminished7: return "暗淡、悬而未决，最常出现在小调 ii–V–i 的 ii 级。"
        case .dominant9: return "属七和弦再加一个 9 音，更丰满、更“爵士 / 放克”，布鲁斯和 R&B 里常用来代替属七。"
        case .dominant7Sharp9: return "大三度和升九度（听起来像小三度）同时响，又大又小、又亮又脏——著名的“Hendrix 和弦”，布鲁斯摇滚的招牌。"
        }
    }
}

// MARK: - 每根弦弹的是什么

public struct StringDetail: Hashable, Sendable {
    /// 弦号：6 = 最粗的低音 E 弦，1 = 最细的高音 E 弦
    public let stringNumber: Int
    /// 空弦音名
    public let openString: String
    /// nil = 不弹，0 = 空弦
    public let fret: Int?
    public let tone: ChordTone?
    public let midi: Int?
    /// 用哪根手指：1 食指 … 4 小指；0 / nil = 不用按
    public let finger: Int?

    /// 例如 "食指"
    public var fingerName: String? { finger.flatMap { GuitarVoicing.fingerNames[$0] } }

    /// 例如 "6弦 第8品 → C（根音）"
    public var sentence: String {
        guard let fret else { return "\(stringNumber)弦 不弹（×）" }
        let position = fret == 0 ? "空弦" : "第\(fret)品"
        guard let tone else { return "\(stringNumber)弦 \(position)" }
        return "\(stringNumber)弦 \(position) → \(tone.note.display)（\(tone.role)）"
    }
}

extension GuitarVoicing {
    public func details(for chord: Chord) -> [StringDetail] {
        frets.enumerated().map { index, fret in
            let midi = fret.map { Self.openStringMIDI[index] + $0 }
            return StringDetail(stringNumber: 6 - index,
                                openString: Self.stringNames[index],
                                fret: fret,
                                tone: midi.flatMap { chord.tone(forPitchClass: $0 % 12) },
                                midi: midi,
                                finger: fingers?[index] ?? nil)
        }
    }
}

// MARK: - 文字讲解

public enum ChordExplainer {
    /// 这个和弦在调里扮演什么角色
    public static func function(of chord: Chord, in key: MusicKey) -> String {
        guard let degree = chord.degree else { return "" }
        let roman = chord.romanNumeral
        let diatonic = key.diatonicQuality(degree: degree, sevenths: chord.quality.tones.count == 4)

        // 根音升降过的调外和弦
        if chord.alteration != 0 {
            switch (key.mode, degree, chord.alteration) {
            case (.major, 1, -1):
                return "\(roman)：三全音替代（tritone sub）。和 V7 共用 3 音和 ♭7 音这两个关键音，可以代替 V7，并且根音半音下行解决到 I。"
            case (.major, 2, -1):
                return "\(roman)：半音经过和弦。从 I7 出发，经 ♭III7 → II7 一路半音下行，爵士和布鲁斯回转里很常见。"
            default:
                return "\(roman)：调外的变化和弦，用来增加色彩。"
            }
        }

        // 九和弦、7♯9：布鲁斯里用来代替属七
        if chord.quality == .dominant9 || chord.quality == .dominant7Sharp9 {
            let color = chord.quality == .dominant9
                ? "在属七和弦上加了 9 音（\(chord.notes[4].display)），声音更丰满"
                : "在属七和弦上加了 ♯9 音（\(chord.notes[4].display)），和三音 \(chord.notes[1].display) 一起响，又大又小，非常“布鲁斯”"
            switch (key.mode, degree) {
            case (.major, 4): return "\(roman)：属和弦，\(color)。放在 12 小节最后一小节，把音乐推回开头的 I 级。"
            case (.major, 0), (.major, 3): return "\(roman)：布鲁斯的做法——I 级、IV 级也用属和弦，\(color)。"
            default: return "\(roman)：属和弦的扩展，\(color)。"
            }
        }

        // 调外 / 特殊用法
        if chord.quality != diatonic {
            switch (key.mode, degree, chord.quality) {
            case (.major, 0, .dominant7), (.major, 3, .dominant7):
                return "\(roman)：布鲁斯的做法——主和弦、下属和弦也用属七和弦，♭7 带出“蓝调”味道。"
            case (.major, 1, .dominant7):
                return "\(roman)：副属和弦（V7/V）。把 ii 级改成属七，强烈地推向 V 级。"
            case (.major, 5, .dominant7):
                return "\(roman)：副属和弦（V7/ii）。把 vi 级改成属七，三音升高半音，强烈地推向下一个 ii 级。"
            case (.major, 4, .minor7):
                return "\(roman)：借来的 ii–V。v7 → I7 相当于 IV 调的 ii–V，把音乐顺势带进 IV 级。"
            case (.minor, 4, .major), (.minor, 4, .dominant7):
                return "\(roman)：和声小调的属和弦。三音是升高的导音（\(chord.notes[1].display)），离主音只差半音，强烈地想解决回 i 级。"
            case (.minor, 5, .dominant7):
                return "\(roman)：小调布鲁斯的 ♭VI7，比 V7 高半音，半音下行进入 V7，制造张力。"
            case (.minor, 0, .minor7), (.minor, 3, .minor7):
                return "\(roman)：小调布鲁斯里主和弦和下属和弦都用小七和弦，声音更圆润。"
            default:
                return "\(roman)：调外和弦（变化和弦），用来增加色彩。"
            }
        }

        switch (key.mode, degree) {
        case (.major, 0): return "\(roman)：主和弦（主功能）。全曲最稳定的“家”，进行通常从这里开始、在这里结束。"
        case (.major, 1): return "\(roman)：下属功能。最常接 V 级，组成经典的 ii–V–I。"
        case (.major, 2): return "\(roman)：主功能（较弱）。和 I 级共用两个音，可以替代 I 级，常作为过渡。"
        case (.major, 3): return "\(roman)：下属和弦。离开“家”的第一步，带来展开、舒展的感觉。"
        case (.major, 4): return "\(roman)：属和弦（属功能）。最有张力的和弦，强烈地想回到 I 级（V → I 就是“终止”）。"
        case (.major, 5): return "\(roman)：关系小调的主和弦（主功能）。I 级的“忧郁版”；V → vi 叫“假终止”。"
        case (.major, 6): return "\(roman)：属功能。和 V7 共用三个音，同样想解决回 I 级，单独使用较少。"
        case (.minor, 0): return "\(roman)：小调主和弦。这首进行的“家”，忧郁而稳定。"
        case (.minor, 1): return "\(roman)：下属功能。小调 ii–V–i 的起点，听起来暗淡、不稳定。"
        case (.minor, 2): return "\(roman)：关系大调的主和弦。在小调里带来一丝明亮。"
        case (.minor, 3): return "\(roman)：下属和弦。小调里很常用，比大调的 IV 级更沉重。"
        case (.minor, 4): return "\(roman)：自然小调的属和弦。因为三音没升高，回到 i 级的力量较弱，更柔和、古朴。"
        case (.minor, 5): return "\(roman)：下属功能。温暖、开阔，小调流行歌的常客（i–VI）。"
        case (.minor, 6): return "\(roman)：属功能的替代。摇滚和流行里常用 VII → i 代替 V → i。"
        default: return roman
        }
    }

    /// 按这个和弦时的实用提示
    public static func playingTips(for voicing: GuitarVoicing, chord: Chord) -> [String] {
        var tips: [String] = []
        let details = voicing.details(for: chord)
        let played = details.filter { $0.fret != nil }

        if let fingering = voicing.fingerString {
            tips.append("指法（从低音弦到高音弦）：\(fingering)。1 = 食指，2 = 中指，3 = 无名指，4 = 小指。")
        }
        if !voicing.usesOpenStrings {
            tips.append("这是可移动指型：不用空弦，整个手型平移到别的品位就能弹其他调的同类和弦。")
        }
        if let barre = voicing.barre {
            tips.append("用食指在第\(barre.fret)品横按 \(6 - barre.fromString)弦到 \(6 - barre.toString)弦，其余手指按更高的品位。")
        }
        if let lowest = played.min(by: { ($0.midi ?? 0) < ($1.midi ?? 0) }), let tone = lowest.tone {
            if tone.semitones == 0 {
                tips.append("最低音是 \(lowest.stringNumber)弦的 \(tone.note.display)（根音），所以这是原位和弦，听起来最稳。扫弦时从 \(lowest.stringNumber)弦开始扫。")
            } else if played.contains(where: { $0.tone?.semitones == 0 }) {
                tips.append("最低音是 \(tone.note.display)（\(tone.role)），这是转位和弦。")
            }
        }
        let muted = details.filter { $0.fret == nil }.map { "\($0.stringNumber)弦" }
        if !muted.isEmpty {
            tips.append("× 的弦不要弹：\(muted.joined(separator: "、"))。可以从下一根弦开始扫，或者用按弦手指的指腹轻碰把它闷掉。")
        }
        let open = details.filter { $0.fret == 0 }.map { "\($0.stringNumber)弦" }
        if !open.isEmpty {
            tips.append("空弦（○）：\(open.joined(separator: "、"))，注意别被手指碰到，让它自然响。")
        }
        let present = Set(played.compactMap { $0.tone?.semitones })
        let missing = chord.tones.filter { !present.contains($0.semitones) && $0.semitones != 0 }
        if !present.contains(0) {
            tips.append("这是无根音按法：根音 \(chord.root.display) 不弹（通常由贝斯弹），手指留给 3、♭7、9 这些更有颜色的音。")
        }
        if !missing.isEmpty {
            tips.append("这个按法省略了\(missing.map { "\($0.role) \($0.note.display)" }.joined(separator: "、"))，不影响和弦性质，吉他上很常见。")
        }
        return tips
    }
}
