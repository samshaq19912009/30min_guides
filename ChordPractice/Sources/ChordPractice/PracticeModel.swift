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
    /// 按法风格：默认只用可移动指型（不用空弦）
    @Published var voicingStyle: VoicingStyle = .movable { didSet { voicingChoice = [:] } }
    /// 第一个和弦的根音在哪根弦：nil = 自动，0 = 6 弦（教材 Set 1），1 = 5 弦（Set 2）
    @Published var startRootString: Int? = nil { didSet { voicingChoice = [:] } }

    // MARK: 练习
    @Published var bpm: Double = 80 { didSet { if isPlaying { scheduleTimer() } } }
    @Published var beatsPerChord = 4
    @Published var metronomeOn = true
    @Published var guitarSoundOn = true
    @Published private(set) var isPlaying = false
    @Published private(set) var currentIndex = 0
    @Published private(set) var currentBeat = 0
    /// 没在播放时，指板上显示哪个和弦（最后点的那个）
    @Published var focusIndex = 0

    // MARK: 结果
    @Published private(set) var steps: [ProgressionStep] = []
    /// 每个位置选用第几种按法
    @Published var voicingChoice: [Int: Int] = [:]

    private let player = ChordPlayer.shared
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

    /// 整个进行的按法：每个和弦尽量靠近上一个和弦的把位
    var voiceLeading: [(options: [GuitarVoicing], chosen: Int)] {
        GuitarChords.voiceLead(chords, style: voicingStyle, overrides: voicingChoice,
                               startRootString: startRootString)
    }

    func voicings(at index: Int) -> [GuitarVoicing] {
        let all = voiceLeading
        return all.indices.contains(index) ? all[index].options : []
    }

    /// 第 index 个和弦当前用的是第几种按法
    func choice(at index: Int) -> Int {
        let all = voiceLeading
        return all.indices.contains(index) ? all[index].chosen : 0
    }

    func voicing(at index: Int) -> GuitarVoicing? {
        let all = voiceLeading
        guard all.indices.contains(index), !all[index].options.isEmpty else { return nil }
        return all[index].options[all[index].chosen]
    }

    /// 调内和弦一览等单个和弦用的推荐按法
    func preferredVoicing(for chord: Chord) -> GuitarVoicing? {
        GuitarChords.preferredVoicing(for: chord, style: voicingStyle)
    }

    /// 指板上显示的和弦：播放时跟着走，不播放时是最后点的那个
    var displayedIndex: Int {
        let i = isPlaying ? currentIndex : focusIndex
        return min(max(i, 0), max(steps.count - 1, 0))
    }

    func cycleVoicing(at index: Int) {
        focusIndex = index
        let count = voicings(at: index).count
        guard count > 1 else { return }
        voicingChoice[index] = (choice(at: index) + 1) % count
        if let v = voicing(at: index), guitarSoundOn { player.strum(v.midiNotes, ringFor: Self.auditionSeconds) }
    }

    // MARK: 操作

    func regenerate() {
        if isRandom {
            steps = RandomProgression.generate(mode: mode, length: randomLength)
        } else {
            steps = template?.steps ?? []
        }
        voicingChoice = [:]
        focusIndex = 0
        currentIndex = 0
        currentBeat = 0
    }

    /// 试听的和弦响几秒后自动停
    static let auditionSeconds = 3.0
    private var auditioning: Int?

    /// 点和弦试听。没在练习时：再点一次同一个和弦就停掉，否则 3 秒后自动停
    func play(chordAt index: Int) {
        guard let v = voicing(at: index) else { return }
        if isPlaying {
            player.strum(v.midiNotes)
            return
        }
        focusIndex = index
        if auditioning == index, player.isRinging {
            stopAudition()
            return
        }
        auditioning = index
        player.strum(v.midiNotes, ringFor: Self.auditionSeconds)
    }

    func stopAudition() {
        auditioning = nil
        player.stopRinging()
    }

    func play(voicing: GuitarVoicing) {
        auditioning = nil
        player.strum(voicing.midiNotes, ringFor: Self.auditionSeconds)
    }

    func play(_ chord: Chord) {
        guard let v = preferredVoicing(for: chord) else { return }
        auditioning = nil
        player.strum(v.midiNotes, ringFor: Self.auditionSeconds)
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
