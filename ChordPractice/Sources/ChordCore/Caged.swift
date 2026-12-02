import Foundation

// MARK: - CAGED 系统

/// 五个开放大三和弦（C、A、G、E、D）的形状。把它们平移到指板上，就能在任何调里按出同一个和弦的五种按法，
/// 五个形状首尾相接，正好铺满整条指板。
public enum CagedShape: String, CaseIterable, Identifiable, Sendable {
    case C, A, G, E, D

    public var id: String { rawValue }
    public var name: String { "\(rawValue) 指型" }

    /// 根音在哪根弦（frets 下标：0 = 6 弦）
    public var rootString: Int {
        switch self {
        case .C, .A: return 1
        case .G, .E: return 0
        case .D: return 2
        }
    }

    /// 相对根音品位的偏移（6 弦 → 1 弦）
    var offsets: [Int?] {
        switch self {
        case .C: return [nil, 0, -1, -3, -2, -3]   // 开放 C：x32010
        case .A: return [nil, 0, 2, 2, 2, 0]       // 开放 A：x02220
        case .G: return [0, -1, -3, -3, -3, 0]     // 开放 G：320003
        case .E: return [0, 2, 2, 1, 0, 0]         // 开放 E：022100
        case .D: return [nil, nil, 0, 2, 3, 2]     // 开放 D：xx0232
        }
    }

    public var openChordTab: String {
        switch self {
        case .C: return "x32010"
        case .A: return "x02220"
        case .G: return "320003"
        case .E: return "022100"
        case .D: return "xx0232"
        }
    }

    public var rootStringNumber: Int { 6 - rootString }

    public var tip: String {
        switch self {
        case .C: return "根音在 5 弦，形状往低品方向展开（像开放 C 和弦），整体按起来比较费力，常只用其中三四根弦。"
        case .A: return "根音在 5 弦，就是常见的 5 弦根音横按和弦。"
        case .G: return "根音在 6 弦和 1 弦，形状很宽，完整按很难，实际上常只用高音的三根弦或低音部分。"
        case .E: return "根音在 6 弦，就是最常用的 6 弦根音横按和弦。"
        case .D: return "根音在 4 弦，只用高音四根弦，适合在高把位弹明亮的小和弦。"
        }
    }

    /// CAGED 顺序里的下一个形状（沿着指板往高品走）
    public var next: CagedShape {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }
}

public struct CagedSystem: Hashable, Sendable {
    public let tonic: NoteName

    public init(tonicPitchClass: Int) {
        tonic = MusicKey(tonicPitchClass: tonicPitchClass, mode: .major).tonic
    }

    public var key: MusicKey { MusicKey(tonic: tonic, mode: .major) }

    /// 大调音阶的七个音级（1…7）
    public var scaleDegrees: [ScaleDegree] {
        let intervals = [0, 2, 4, 5, 7, 9, 11]
        return (0..<7).map { i in
            ScaleDegree(note: tonic.transposed(letterSteps: i, semitones: intervals[i]),
                        label: String(i + 1), semitones: intervals[i], isBlue: false)
        }
    }

    /// 主和弦的三个音（1、3、5）
    public var chordDegrees: [ScaleDegree] { scaleDegrees.enumerated().filter { [0, 2, 4].contains($0.offset) }.map(\.element) }

    func degree(forPitchClass pc: Int) -> ScaleDegree? { scaleDegrees.first { $0.note.pitchClass == pc } }

    /// 这个形状的和弦按法（6 弦 → 1 弦）
    public func chordFrets(_ shape: CagedShape) -> [Int?] {
        let open = GuitarVoicing.openStringMIDI
        var root = ((tonic.pitchClass - open[shape.rootString] % 12) % 12 + 12) % 12
        let lowest = shape.offsets.compactMap { $0 }.min() ?? 0
        if root + lowest < 0 { root += 12 }
        return shape.offsets.map { $0.map { root + $0 } }
    }

    public func chordVoicing(_ shape: CagedShape) -> GuitarVoicing {
        GuitarVoicing(frets: chordFrets(shape), label: shape.name)
    }

    public func chordNotes(_ shape: CagedShape) -> [FretNote] {
        chordFrets(shape).enumerated().compactMap { s, fret in
            guard let fret else { return nil }
            let pc = (GuitarVoicing.openStringMIDI[s] + fret) % 12
            return FretNote(stringIndex: s, fret: fret, degree: degree(forPitchClass: pc)!)
        }
    }

    /// 包住这个和弦形状的大调音阶指型：在 5 个品的范围内，每根弦 2–3 个音，音高从低到高不重复。
    public func scalePattern(_ shape: CagedShape) -> [FretNote] {
        let frets = chordFrets(shape)
        let played = frets.compactMap { $0 }
        let low = played.min()!, high = played.max()!
        for start in [low - 1, low, high - 4] where start >= 0 {
            let pattern = buildPattern(from: start, chordFrets: frets)
            if isGood(pattern, chordFrets: frets) { return pattern }
        }
        return buildPattern(from: max(low - 1, 0), chordFrets: frets)
    }

    /// 音阶指型覆盖的品位范围
    public func window(_ shape: CagedShape) -> ClosedRange<Int> {
        let frets = scalePattern(shape).map(\.fret)
        return frets.min()!...frets.max()!
    }

    private func buildPattern(from low: Int, chordFrets: [Int?]) -> [FretNote] {
        let open = GuitarVoicing.openStringMIDI
        // 和弦里的音“认领”自己所在的弦，避免被低一根弦抢走
        var owner: [Int: Int] = [:]
        for (s, f) in chordFrets.enumerated() { if let f { owner[open[s] + f] = s } }
        var result: [FretNote] = []
        var last = -1
        for s in 0..<6 {
            for fret in low...(low + 4) {
                let pitch = open[s] + fret
                guard pitch > last, (owner[pitch] ?? s) == s,
                      let d = degree(forPitchClass: pitch % 12) else { continue }
                result.append(FretNote(stringIndex: s, fret: fret, degree: d))
                last = pitch
            }
        }
        return result
    }

    private func isGood(_ pattern: [FretNote], chordFrets: [Int?]) -> Bool {
        let perString = (0..<6).map { s in pattern.filter { $0.stringIndex == s }.count }
        guard perString.allSatisfy({ (2...3).contains($0) }) else { return false }
        let positions = Set(pattern.map { "\($0.stringIndex)-\($0.fret)" })
        for (s, f) in chordFrets.enumerated() {
            if let f, !positions.contains("\(s)-\(f)") { return false }
        }
        // 最低音到最高音之间的每个音阶音都要有
        let pitches = Set(pattern.map(\.midi))
        let scalePCs = Set(scaleDegrees.map(\.note.pitchClass))
        let lo = pattern.first!.midi, hi = pattern.last!.midi
        return (lo...hi).allSatisfy { !scalePCs.contains($0 % 12) || pitches.contains($0) }
    }

    /// 五个形状按在指板上的位置从低到高排列
    public var shapesUpTheNeck: [CagedShape] {
        CagedShape.allCases.sorted { window($0).lowerBound < window($1).lowerBound }
    }

    /// 整个指板上所有的大调音阶音
    public var allScaleNotes: [FretNote] {
        var result: [FretNote] = []
        for s in 0..<6 {
            for fret in 0...PentatonicScale.maxFret {
                let pc = (GuitarVoicing.openStringMIDI[s] + fret) % 12
                if let d = degree(forPitchClass: pc) { result.append(FretNote(stringIndex: s, fret: fret, degree: d)) }
            }
        }
        return result
    }

    /// 一指一品的指法：窗口最低一品有音就用食指按它，否则食指放在高一品
    public func finger(for note: FretNote, in shape: CagedShape) -> Int {
        guard note.fret > 0 else { return 0 }
        let pattern = scalePattern(shape)
        let low = pattern.map(\.fret).min()!
        let base = low == 0 ? 1 : low
        return min(max(note.fret - base + 1, 1), 4)
    }
}
