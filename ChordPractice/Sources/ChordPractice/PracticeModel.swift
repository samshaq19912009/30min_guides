import SwiftUI
import ChordCore

@MainActor
final class PracticeModel: ObservableObject {
    // MARK: 设置
    @Published var tonicPitchClass: Int = 7 { didSet { regenerate() } } // 默认 G
    @Published var mode: KeyMode = .major {
        didSet {
            if oldValue != mode {
                templateID = ProgressionTemplate.all(for: mode).first!.id // 会触发 regenerate
            }
        }
    }
    @Published var templateID: String = "pop" { didSet { regenerate() } }
    @Published var useSevenths = false
    @Published var randomLength = 4 { didSet { if isRandom { regenerate() } } }

    // MARK: 练习
    @Published var bpm: Double = 80 { didSet { if isPlaying { scheduleTimer() } } }
    @Published var beatsPerChord = 4
    @Published var metronomeOn = true
    @Published var guitarSoundOn = true
    @Published private(set) var isPlaying = false
    @Published private(set) var currentIndex = 0
    @Published private(set) var currentBeat = 0

    // MARK: 结果
    @Published private(set) var steps: [ProgressionStep] = []
    /// 每个位置选用第几种按法
    @Published var voicingChoice: [Int: Int] = [:]

    private let player = ChordPlayer()
    private var timer: Timer?

    init() {
        steps = ProgressionTemplate.all(for: mode).first { $0.id == templateID }?.steps ?? []
    }

    // MARK: 派生数据

    var key: MusicKey { MusicKey(tonicPitchClass: tonicPitchClass, mode: mode) }
    var templates: [ProgressionTemplate] { ProgressionTemplate.all(for: mode) }
    var isRandom: Bool { templateID == ProgressionTemplate.randomID }
    var template: ProgressionTemplate? { templates.first { $0.id == templateID } }
    var effectiveSevenths: Bool { useSevenths || (template?.forcesSevenths ?? false) }

    var chords: [Chord] { steps.map { key.chord(for: $0, sevenths: effectiveSevenths) } }
    var diatonicChords: [Chord] { key.diatonicChords(sevenths: effectiveSevenths) }

    var descriptionText: String {
        if isRandom { return "按“主 → 下属 → 属”的功能和声规则随机生成，每次点“换一个”都不一样。" }
        return template?.detail ?? ""
    }

    /// 第 index 个和弦实际弹几拍（半小节的和弦弹一半）
    func beats(at index: Int) -> Int {
        guard steps.indices.contains(index) else { return beatsPerChord }
        return max(1, Int((Double(beatsPerChord) * steps[index].length).rounded()))
    }

    func length(at index: Int) -> Double {
        steps.indices.contains(index) ? steps[index].length : 1
    }

    func voicings(at index: Int) -> [GuitarVoicing] {
        let all = chords
        guard all.indices.contains(index) else { return [] }
        return GuitarChords.voicings(for: all[index])
    }

    func voicing(at index: Int) -> GuitarVoicing? {
        let options = voicings(at: index)
        guard !options.isEmpty else { return nil }
        return options[(voicingChoice[index] ?? 0) % options.count]
    }

    func cycleVoicing(at index: Int) {
        let count = voicings(at: index).count
        guard count > 1 else { return }
        voicingChoice[index] = ((voicingChoice[index] ?? 0) + 1) % count
        if let v = voicing(at: index), guitarSoundOn { player.strum(v.midiNotes) }
    }

    // MARK: 操作

    func regenerate() {
        if isRandom {
            steps = RandomProgression.generate(mode: mode, length: randomLength)
        } else {
            steps = template?.steps ?? []
        }
        voicingChoice = [:]
        currentIndex = 0
        currentBeat = 0
    }

    func play(chordAt index: Int) {
        guard let v = voicing(at: index) else { return }
        player.strum(v.midiNotes)
    }

    func play(voicing: GuitarVoicing) {
        player.strum(voicing.midiNotes)
    }

    func play(_ chord: Chord) {
        guard let v = GuitarChords.voicings(for: chord).first else { return }
        player.strum(v.midiNotes)
    }

    func togglePlay() { isPlaying ? stop() : start() }

    func start() {
        guard !steps.isEmpty else { return }
        isPlaying = true
        currentIndex = 0
        currentBeat = 0
        onBeat()
        scheduleTimer()
    }

    func stop() {
        isPlaying = false
        timer?.invalidate()
        timer = nil
        currentBeat = 0
        player.stopRinging()
    }

    private func scheduleTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: 60.0 / bpm, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.advance() }
        }
        RunLoop.main.add(t, forMode: .common) // 拖动滑块时也不停
        timer = t
    }

    private func advance() {
        guard isPlaying else { return }
        currentBeat += 1
        if currentBeat >= beats(at: currentIndex) {
            currentBeat = 0
            currentIndex = (currentIndex + 1) % max(steps.count, 1)
        }
        onBeat()
    }

    private func onBeat() {
        let isChange = currentBeat == 0
        if metronomeOn { player.tick(accent: isChange) }
        if isChange, guitarSoundOn { play(chordAt: currentIndex) }
    }
}
