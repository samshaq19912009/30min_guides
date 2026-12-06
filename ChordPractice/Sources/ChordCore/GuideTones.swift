import Foundation

// MARK: - 引导音线（Guide Tone Lines）

/// 引导音线上的一个音：某个和弦的三音或七音（三和弦用五音）
public struct GuideNote: Hashable, Sendable {
    public let chordIndex: Int
    public let chord: Chord
    public let tone: ChordTone
    /// 指板上的位置（标签相对和弦：3、♭3、♭7、5）
    public let note: FretNote
    /// 和上一个音相差几个半音（第一个音为 nil）
    public let motion: Int?

    public var midi: Int { note.midi }
}

public struct GuideToneLine: Hashable, Sendable {
    public let notes: [GuideNote]
    /// 最后一个和弦回到第一个和弦时的移动
    public let loopMotion: Int

    /// 一共移动了多少个半音（越小越顺）
    public var totalMotion: Int { notes.compactMap(\.motion).map(abs).reduce(0, +) }
}

public enum GuideTones {
    /// 一个和弦的引导音：三音 + 七音；三和弦没有七音，用五音
    public static func tones(of chord: Chord) -> [ChordTone] {
        let t = chord.tones
        let third = t.first { $0.role == "三音" }
        let other = t.first { $0.role == "七音" } ?? t.first { $0.role == "五音" }
        return [third, other].compactMap { $0 }
    }

    /// 引导音所在的音区：G3～C5，正好在 1～3 弦的中低把位
    static let range = 55...72

    /// 两条线：线 A 从第一个和弦的三音开始，线 B 从七音（或五音）开始；
    /// 之后每个和弦都选离上一个音最近的引导音，线 B 尽量选和线 A 不同的那个
    public static func lines(for chords: [Chord], anchorFret: Int = 7) -> [GuideToneLine] {
        guard !chords.isEmpty else { return [] }
        let first = tones(of: chords[0])
        guard first.count == 2 else { return [] }
        let lineA = build(chords, startTone: first[0], startNear: 62, avoid: nil, anchorFret: anchorFret)
        let lineB = build(chords, startTone: first[1], startNear: 67,
                          avoid: lineA.notes.map(\.tone.note.pitchClass), anchorFret: anchorFret)
        return [lineA, lineB]
    }

    private static func build(_ chords: [Chord], startTone: ChordTone, startNear: Int,
                              avoid: [Int]?, anchorFret: Int) -> GuideToneLine {
        var pitches: [(Int, ChordTone)] = []
        var previous: Int?
        for (i, chord) in chords.enumerated() {
            var options = i == 0 ? [startTone] : tones(of: chord)
            if let avoid, options.count > 1 {
                let filtered = options.filter { $0.note.pitchClass != avoid[i] }
                if !filtered.isEmpty { options = filtered }
            }
            let target = previous ?? startNear
            var best: (Int, ChordTone)?
            for tone in options {
                for midi in range where midi % 12 == tone.note.pitchClass {
                    if best == nil || abs(midi - target) < abs(best!.0 - target) { best = (midi, tone) }
                }
            }
            if let best {
                pitches.append(best)
                previous = best.0
            }
        }

        var notes: [GuideNote] = []
        var anchor = anchorFret
        for (i, (midi, tone)) in pitches.enumerated() {
            let (s, fret) = position(of: midi, near: anchor)
            anchor = fret
            let degree = ScaleDegree(note: tone.note, label: tone.shortLabel, semitones: tone.semitones, isBlue: false)
            notes.append(GuideNote(chordIndex: i, chord: chords[i], tone: tone,
                                   note: FretNote(stringIndex: s, fret: fret, degree: degree),
                                   motion: i == 0 ? nil : midi - pitches[i - 1].0))
        }
        let loop = pitches.count > 1 ? pitches[0].0 - pitches[pitches.count - 1].0 : 0
        return GuideToneLine(notes: notes, loopMotion: loop)
    }

    /// 在指板上找这个音高离 anchor 品最近的位置（同样近时选高音弦）
    static func position(of midi: Int, near anchor: Int) -> (Int, Int) {
        var best: (Int, Int)?
        for s in (0..<6).reversed() {
            let fret = midi - GuitarVoicing.openStringMIDI[s]
            guard (0...PentatonicScale.maxFret).contains(fret) else { continue }
            if best == nil || abs(fret - anchor) < abs(best!.1 - anchor) { best = (s, fret) }
        }
        return best ?? (5, max(0, midi - 64))
    }

    /// 例如 "不动"、"↓半音"、"↑全音"、"↓3 个半音"
    public static func describe(motion: Int) -> String {
        switch motion {
        case 0: return "不动"
        case 1: return "↑半音"
        case -1: return "↓半音"
        case 2: return "↑全音"
        case -2: return "↓全音"
        default: return (motion > 0 ? "↑" : "↓") + "\(abs(motion)) 个半音"
        }
    }
}
