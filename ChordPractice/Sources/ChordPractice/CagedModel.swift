import SwiftUI
import ChordCore

enum CagedDisplay: String, CaseIterable, Identifiable {
    case both, chord, scale
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .both: return "和弦 + 音阶"
        case .chord: return "只看和弦"
        case .scale: return "只看音阶"
        }
    }
}

@MainActor
final class CagedModel: ObservableObject {
    @Published var tonicPitchClass = 0 { didSet { resetPlayback() } } // 默认 C
    /// nil = 一次显示全部五个形状
    @Published var shape: CagedShape? = .E { didSet { resetPlayback() } }
    @Published var display: CagedDisplay = .both
    @Published var labelMode: NoteLabelMode = .degree
    @Published var showWholeNeck = true

    @Published var pattern: ScalePattern = .upDown { didSet { resetPlayback() } }
    @Published var bpm: Double = 80 { didSet { if isPlaying { scheduleTimer() } } }
    @Published var notesPerBeat = 2 { didSet { if isPlaying { scheduleTimer() } } }
    @Published var metronomeOn = true
    @Published private(set) var isPlaying = false
    @Published private(set) var currentStep: Int?
    @Published private(set) var highlighted: FretNote?

    private let player = ChordPlayer.shared
    private var timer: Timer?
    private var tick = 0

    var system: CagedSystem { CagedSystem(tonicPitchClass: tonicPitchClass) }

    func tonicName(for pc: Int) -> String { CagedSystem(tonicPitchClass: pc).tonic.display }

    /// 实心显示的音
    var focusNotes: [FretNote] {
        let sys = system
        guard let shape else {
            var seen = Set<FretNote>()
            return CagedShape.allCases.flatMap { sys.chordNotes($0) }.filter { seen.insert($0).inserted }
        }
        return display == .chord ? sys.chordNotes(shape) : sys.scalePattern(shape)
    }

    /// 在音阶里特别标出来的和弦音
    var emphasizedNotes: Set<FretNote> {
        guard let shape, display == .both else { return [] }
        return Set(system.chordNotes(shape))
    }

    var sequence: [FretNote] {
        guard let shape else { return [] }
        return pattern.apply(system.scalePattern(shape))
    }

    func label(for note: FretNote) -> String {
        switch labelMode {
        case .degree: return note.degree.label == "1" ? "R" : note.degree.label
        case .noteName: return note.degree.note.display
        case .finger:
            guard let shape else { return note.degree.label == "1" ? "R" : note.degree.label }
            let f = system.finger(for: note, in: shape)
            return f == 0 ? "○" : String(f)
        }
    }

    func play(_ note: FretNote) {
        highlighted = note
        player.pluck(note.midi)
    }

    func playChord() {
        guard let shape else { return }
        player.strum(system.chordVoicing(shape).midiNotes)
    }

    func togglePlay() { isPlaying ? stop() : start() }

    func start() {
        guard !sequence.isEmpty else { return }
        isPlaying = true
        tick = 0
        step()
        scheduleTimer()
    }

    func stop() {
        isPlaying = false
        timer?.invalidate()
        timer = nil
        currentStep = nil
    }

    private func resetPlayback() {
        if isPlaying { stop() }
        highlighted = nil
    }

    private func scheduleTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: 60.0 / bpm / Double(notesPerBeat), repeats: true) { [weak self] _ in
            Task { @MainActor in self?.step() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func step() {
        guard isPlaying else { return }
        let seq = sequence
        guard !seq.isEmpty else { return }
        let index = tick % seq.count
        if metronomeOn, tick % notesPerBeat == 0 {
            player.tick(accent: (tick / notesPerBeat) % 4 == 0)
        }
        currentStep = index
        play(seq[index])
        tick += 1
    }
}
