import Foundation

// MARK: - 伴奏风格（鼓 + 贝斯 + 和弦）

/// 鼓的声音（GM 打击乐音色编号）
public enum DrumVoice: Sendable {
    case kick, snare, sideStick, closedHat, openHat, ride, crash

    public var midi: Int {
        switch self {
        case .kick: return 36
        case .snare: return 38
        case .sideStick: return 37
        case .closedHat: return 42
        case .openHat: return 46
        case .ride: return 51
        case .crash: return 49
        }
    }
}

public struct DrumHit: Hashable, Sendable {
    public let slot: Int
    public let voice: DrumVoice
    public let velocity: Int
}

/// 贝斯弹和弦里的哪个音
public enum BassTone: Character, Sendable {
    case root = "R", third = "3", fifth = "5", sixth = "6", seventh = "7", octave = "8"
}

public struct BassHit: Hashable, Sendable {
    public let slot: Int
    public let tone: BassTone
    /// 持续几格
    public let length: Int
}

/// 和弦乐器怎么弹
public enum CompStyle: Hashable, Sendable {
    /// 用“扫弦节奏”里的某个节奏型
    case strum(String)
    /// 分解和弦：按格子一个音一个音地弹
    case arpeggio
}

public struct BackingStyle: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let detail: String
    public let suggestedBPM: Int
    /// 每拍分几格：2 = 八分音符，4 = 十六分音符
    public let subdivision: Int
    public let swing: Bool
    public let drums: [DrumHit]
    public let bass: [BassHit]
    public let comp: CompStyle

    /// 都是 4/4 拍
    public static let beatsPerBar = 4
    public var slotsPerBar: Int { Self.beatsPerBar * subdivision }

    public var compPattern: StrumPattern? {
        guard case .strum(let id) = comp else { return nil }
        return StrumPattern.all.first { $0.id == id }
    }

    /// 用字符串写鼓谱：X = 重，x = 普通，o = 轻，其他 = 不打
    static func drums(_ pattern: String, _ voice: DrumVoice) -> [DrumHit] {
        pattern.filter { !$0.isWhitespace }.enumerated().compactMap { i, ch in
            switch ch {
            case "X": return DrumHit(slot: i, voice: voice, velocity: 115)
            case "x": return DrumHit(slot: i, voice: voice, velocity: 88)
            case "o": return DrumHit(slot: i, voice: voice, velocity: 55)
            default: return nil
            }
        }
    }

    /// 用字符串写贝斯：R 3 5 6 7 8 = 根音 / 三音 / 五音 / 六音 / 七音 / 高八度根音，
    /// "-" = 延长前一个音，"." = 休止
    static func bass(_ pattern: String) -> [BassHit] {
        let chars = Array(pattern.filter { !$0.isWhitespace })
        return chars.enumerated().compactMap { i, ch in
            guard let tone = BassTone(rawValue: ch) else { return nil }
            var length = 1
            while i + length < chars.count, chars[i + length] == "-" { length += 1 }
            return BassHit(slot: i, tone: tone, length: length)
        }
    }

    public static let all: [BackingStyle] = [
        BackingStyle(
            id: "rock", name: "流行摇滚",
            detail: "直拍八分音符：底鼓在 1、3 拍，军鼓在 2、4 拍，贝斯一直弹八分音符的根音。大多数流行、摇滚歌曲的律动。",
            suggestedBPM: 100, subdivision: 2, swing: false,
            drums: drums("xoxo xoxo", .closedHat) + drums("X--- x-x-", .kick) + drums("--X- --X-", .snare),
            bass: bass("RRRR RRRR"),
            comp: .strum("pop")),
        BackingStyle(
            id: "shuffle", name: "布鲁斯 Shuffle",
            detail: "三连音的“长-短”摇摆。贝斯弹经典的布鲁斯 Boogie（1 3 5 6 ♭7 6 5 3）。配 12 小节布鲁斯，用小调五声 / 布鲁斯音阶来 solo。",
            suggestedBPM: 90, subdivision: 2, swing: true,
            drums: drums("xoxo xoxo", .ride) + drums("x--- x---", .kick) + drums("--X- --X-", .snare),
            bass: bass("R356 7653"),
            comp: .strum("shuffle")),
        BackingStyle(
            id: "ballad", name: "慢板抒情",
            detail: "半速的感觉：军鼓（边击）只在第 3 拍，贝斯弹长音，吉他弹分解和弦。适合练长音、推弦和揉弦，让每个音都唱出来。",
            suggestedBPM: 70, subdivision: 2, swing: false,
            drums: drums("oooo oooo", .closedHat) + drums("x--- -x--", .kick) + drums("---- x---", .sideStick),
            bass: bass("R--- 5---"),
            comp: .arpeggio),
        BackingStyle(
            id: "funk", name: "放克",
            detail: "十六分音符的律动，贝斯短促有弹性（根音 + 高八度）。Solo 时多用短句和休止，节奏比音多更重要。",
            suggestedBPM: 92, subdivision: 4, swing: false,
            drums: drums("xoxo xoxo xoxo xoxo", .closedHat) + drums("X--x ---- --x- ----", .kick)
                + drums("---- X--o ---- X-o-", .snare),
            bass: bass("R..8 ..R. ..5. R.8."),
            comp: .strum("funk")),
    ]
}

extension Chord {
    /// 贝斯音高（MIDI）：根音放在 E1（28）到 D♯2（39）之间
    public func bassMIDI(_ tone: BassTone) -> Int {
        let root = 28 + ((root.pitchClass - 4) % 12 + 12) % 12
        let t = quality.tones.map(\.1)
        switch tone {
        case .root: return root
        case .third: return root + t[1]
        case .fifth: return root + t[2]
        case .sixth: return root + 9
        case .seventh: return root + (t.count > 3 ? t[3] : 10)
        case .octave: return root + 12
        }
    }
}

// MARK: - Solo 指南：用什么音阶、瞄准哪些音

/// 推荐的一种 solo 音阶
public struct SoloScaleChoice: Identifiable, Hashable, Sendable {
    public let id: String
    public let scale: PentatonicScale
    public let title: String
    public let reason: String
}

public struct SoloGuide: Sendable {
    public let key: MusicKey
    public let chords: [Chord]

    public init(key: MusicKey, chords: [Chord]) {
        self.key = key
        self.chords = chords
    }

    /// 主和弦是属七和弦（I7）= 布鲁斯
    public var isBlues: Bool {
        chords.contains { $0.degree == 0 && $0.alteration == 0 && $0.quality == .dominant7 }
    }

    public var choices: [SoloScaleChoice] {
        let pc = key.tonic.pitchClass
        let t = key.tonic.display
        let majorPent = PentatonicScale(tonicPitchClass: pc, type: .major)
        let minorPent = PentatonicScale(tonicPitchClass: pc, type: .minor)
        let relative = (key.mode == .major ? majorPent.relative : minorPent.relative).tonic.display

        if isBlues {
            return [
                SoloScaleChoice(id: "blues", scale: PentatonicScale(tonicPitchClass: pc, type: .minor, includeBlueNote: true),
                                title: "\(t) 小调布鲁斯音阶",
                                reason: "布鲁斯 / 摇滚的标准声音。音阶里的 ♭3 和伴奏和弦里的 3 音互相“摩擦”，这就是蓝调味；把 ♭3 稍微推弦往 3 推，最有味道。紫色的 ♭5 是经过音，别停在上面。"),
                SoloScaleChoice(id: "minor", scale: minorPent,
                                title: "\(t) 小调五声",
                                reason: "比布鲁斯音阶少一个 ♭5，更干净。入门第一选择：整个 12 小节都可以用它。"),
                SoloScaleChoice(id: "major", scale: majorPent,
                                title: "\(t) 大调五声",
                                reason: "更甜、更乡村。在 I7 和 V7 上很好听；到 IV7 时音阶里的 3 音会和和弦的 ♭7 冲突，这时换回小调五声——B.B. King 就经常这样混着用。"),
            ]
        }
        switch key.mode {
        case .major:
            return [
                SoloScaleChoice(id: "major", scale: majorPent,
                                title: "\(t) 大调五声",
                                reason: "最稳的选择：大调音阶去掉容易冲突的 4、7，整首歌从头到尾都能用。它和 \(relative) 小调五声是同一组音，所以你会的小调五声把位直接平移就能用。"),
                SoloScaleChoice(id: "major-blues", scale: PentatonicScale(tonicPitchClass: pc, type: .major, includeBlueNote: true),
                                title: "\(t) 大调布鲁斯音阶",
                                reason: "大调五声再加一个 ♭3（紫色）。只把 ♭3 当经过音，从 ♭3 滑或捶到 3，会多一点乡村 / 蓝调味。"),
            ]
        case .minor:
            return [
                SoloScaleChoice(id: "minor", scale: minorPent,
                                title: "\(t) 小调五声",
                                reason: "最稳的选择：自然小调去掉 2 和 ♭6，整首歌都能用，也是摇滚独奏最常用的音阶。"),
                SoloScaleChoice(id: "blues", scale: PentatonicScale(tonicPitchClass: pc, type: .minor, includeBlueNote: true),
                                title: "\(t) 小调布鲁斯音阶",
                                reason: "小调五声加一个 ♭5（紫色），更“脏”更有个性。♭5 是经过音，弹过去就好，别停在上面。"),
            ]
        }
    }

    /// 和弦音落在整条指板上的位置，标签是相对这个和弦的（R、3、♭3、5、♭7…）
    public func chordTonesOnNeck(_ chord: Chord) -> [FretNote] {
        let tones = chord.tones
        var result: [FretNote] = []
        for s in 0..<6 {
            for fret in 0...PentatonicScale.maxFret {
                let pc = (GuitarVoicing.openStringMIDI[s] + fret) % 12
                if let tone = tones.first(where: { $0.note.pitchClass == pc }) {
                    let degree = ScaleDegree(note: tone.note, label: tone.shortLabel,
                                             semitones: tone.semitones, isBlue: false)
                    result.append(FretNote(stringIndex: s, fret: fret, degree: degree))
                }
            }
        }
        return result
    }

    /// 一个按法实际弹响的音（6 弦 → 1 弦），标签相对和弦
    public func voicingNotes(_ voicing: GuitarVoicing, chord: Chord) -> [FretNote] {
        voicing.frets.enumerated().compactMap { s, fret in
            guard let fret else { return nil }
            let pc = (GuitarVoicing.openStringMIDI[s] + fret) % 12
            guard let tone = chord.tone(forPitchClass: pc) else { return nil }
            return FretNote(stringIndex: s, fret: fret,
                            degree: ScaleDegree(note: tone.note, label: tone.shortLabel,
                                                semitones: tone.semitones, isBlue: false))
        }
    }

    /// 和弦音里，不在音阶里的那些
    public func tonesOutside(_ chord: Chord, scale: PentatonicScale) -> [ChordTone] {
        let pcs = Set(scale.degrees.map(\.note.pitchClass))
        return chord.tones.filter { !pcs.contains($0.note.pitchClass) }
    }

    /// 在这个和弦上 solo 的一句提示
    public func tip(for chord: Chord, scale: PentatonicScale) -> String {
        let tones = chord.tones
        let third = tones.first { $0.role == "三音" }
        let outside = tonesOutside(chord, scale: scale)
        var parts: [String] = []
        let targets = tones.filter { t in !outside.contains(t) }
        if !targets.isEmpty {
            parts.append("目标音 " + targets.map { "\($0.note.display)（\($0.shortLabel)）" }.joined(separator: "、"))
        }
        if let third, !outside.contains(third) {
            parts.append("落在三音 \(third.note.display) 上最能听出“换和弦了”")
        }
        if !outside.isEmpty {
            let names = outside.map { "\($0.note.display)（\($0.shortLabel)）" }.joined(separator: "、")
            if scale.type == .minor, chord.quality.isMajorFamily, let third, outside.contains(third) {
                parts.append("\(names) 不在音阶里：从 \(third.note.transposed(letterSteps: 0, semitones: -1).display) 推弦半音推到 \(third.note.display)，就是经典的蓝调推弦")
            } else {
                parts.append("\(names) 不在音阶里，但它是和弦音：这一小节可以特意弹它，听起来会很“贴”和弦")
            }
        }
        return parts.joined(separator: "；") + "。"
    }
}
