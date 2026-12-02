import SwiftUI
import ChordCore

@MainActor
final class StrumModel: ObservableObject {
    @Published private(set) var patternID = "folk"
    @Published var bpm: Double = 85 { didSet { if isPlaying { scheduleTimer() } } }
    @Published var swing = false
    @Published var metronomeOn = true
    /// 跟着“和弦进行”页面的进行换和弦；关掉就一直弹第一个和弦
    @Published var followProgression = true
    @Published private(set) var isPlaying = false
    @Published private(set) var currentSlot: Int?
    @Published private(set) var currentChordIndex = 0

    private let player = ChordPlayer.shared
    private var timer: Timer?
    /// 以 1/12 拍为单位计数（这样直拍、三连音摇摆、十六分音符都能对齐）
    private var tick = 0
    private var chords: [(midi: [Int], beats: Double)] = []

    static let ticksPerBeat = 12

    var pattern: StrumPattern { StrumPattern.all.first { $0.id == patternID } ?? StrumPattern.all[0] }

    func select(_ p: StrumPattern) {
        let wasPlaying = isPlaying
        if wasPlaying { stop() }
        patternID = p.id
        bpm = Double(p.suggestedBPM)
        swing = p.swingByDefault
    }

    /// 每个格子在一拍里的第几个 1/12 拍
    private var slotTicks: [Int] {
        switch (pattern.subdivision, swing) {
        case (4, false): return [0, 3, 6, 9]
        case (4, true): return [0, 4, 6, 10]
        case (_, false): return [0, 6]
        case (_, true): return [0, 8]
        }
    }

    func togglePlay(chordModel: PracticeModel) { isPlaying ? stop() : start(chordModel: chordModel) }

    func start(chordModel: PracticeModel) {
        let count = followProgression ? chordModel.chords.count : min(chordModel.chords.count, 1)
        chords = (0..<count).compactMap { i in
            guard let v = chordModel.voicing(at: i) else { return nil }
            let beats = followProgression ? chordModel.length(at: i) * Double(pattern.beatsPerBar) : Double(pattern.beatsPerBar)
            return (v.midiNotes, beats)
        }
        guard !chords.isEmpty else { return }
        isPlaying = true
        tick = 0
        currentChordIndex = 0
        step()
        scheduleTimer()
    }

    func stop() {
        isPlaying = false
        timer?.invalidate()
        timer = nil
        currentSlot = nil
        player.stopRinging()
    }

    private func scheduleTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: 60.0 / bpm / Double(Self.ticksPerBeat), repeats: true) { [weak self] _ in
            Task { @MainActor in self?.step() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func step() {
        guard isPlaying else { return }
        let p = pattern
        let beat = tick / Self.ticksPerBeat
        let withinBeat = tick % Self.ticksPerBeat
        tick += 1

        if metronomeOn, withinBeat == 0 {
            player.tick(accent: beat % p.beatsPerBar == 0)
        }
        guard let sub = slotTicks.firstIndex(of: withinBeat) else { return }
        let slot = (beat % p.beatsPerBar) * p.subdivision + sub
        currentSlot = slot

        // 现在轮到哪个和弦
        let total = chords.reduce(0) { $0 + $1.beats }
        var t = (Double(beat) + Double(withinBeat) / Double(Self.ticksPerBeat)).truncatingRemainder(dividingBy: total)
        var index = 0
        while index < chords.count - 1, t >= chords[index].beats {
            t -= chords[index].beats
            index += 1
        }
        if currentChordIndex != index { currentChordIndex = index }

        let midi = chords[index].midi
        switch p.strokes[slot] {
        case .down(let accent): player.stroke(midi, up: false, accent: accent)
        case .up(let accent): player.stroke(midi, up: true, accent: accent)
        case .mute: player.chuck(midi)
        case .miss: break
        }
    }
}
