import SwiftUI
import ChordCore

/// 指板上圆点里显示什么
enum NoteLabelMode: String, CaseIterable, Identifiable {
    case degree, noteName, finger
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .degree: return "级数"
        case .noteName: return "音名"
        case .finger: return "指法"
        }
    }
}

@MainActor
final class ScaleModel: ObservableObject {
    // MARK: 设置
    @Published var tonicPitchClass: Int = 9 { didSet { resetPlayback() } } // 默认 A
    @Published var type: PentatonicType = .minor { didSet { resetPlayback() } }
    @Published var includeBlueNote = false { didSet { resetPlayback() } }
    /// 0…4 = 第几把位
    @Published var position = 0 { didSet { resetPlayback() } }
    @Published var labelMode: NoteLabelMode = .degree
    @Published var showWholeNeck = true

    // MARK: 练习
    @Published var pattern: ScalePattern = .upDown { didSet { resetPlayback() } }
    @Published var bpm: Double = 80 { didSet { if isPlaying { scheduleTimer() } } }
    /// 每拍几个音：1 = 四分音符，2 = 八分音符，3 = 三连音，4 = 十六分音符
    @Published var notesPerBeat = 2 { didSet { if isPlaying { scheduleTimer() } } }
    @Published var metronomeOn = true
    @Published private(set) var isPlaying = false
    @Published private(set) var currentStep: Int?
    /// 最后一次点击或播放的音（用来在指板上高亮）
    @Published private(set) var highlighted: FretNote?

    private let player = ChordPlayer.shared
    private var timer: Timer?
    private var tick = 0

    // MARK: 派生数据

    var scale: PentatonicScale {
        PentatonicScale(tonicPitchClass: tonicPitchClass, type: type, includeBlueNote: includeBlueNote)
    }

    var positionNotes: [FretNote] { scale.position(position) }
    var sequence: [FretNote] { pattern.apply(positionNotes) }

    func tonicName(for pc: Int) -> String {
        PentatonicScale(tonicPitchClass: pc, type: type).tonic.display
    }

    func label(for note: FretNote) -> String {
        switch labelMode {
        case .degree: return note.degree.label == "1" ? "R" : note.degree.label
        case .noteName: return note.degree.note.display
        case .finger:
            let f = scale.finger(for: note, inPosition: position)
            return f == 0 ? "○" : String(f)
        }
    }

    // MARK: 操作

    func play(_ note: FretNote) {
        highlighted = note
        player.pluck(note.midi)
    }

    func togglePlay() { isPlaying ? stop() : start() }

    func start() {
        isPlaying = true
        tick = 0
        currentStep = nil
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
