import SwiftUI
import AVFoundation
import ChordCore

/// 伴奏里弹和弦的乐器
enum CompInstrument: String, CaseIterable, Identifiable {
    case guitar, piano, electricPiano, organ
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .guitar: return "吉他"
        case .piano: return "钢琴"
        case .electricPiano: return "电钢琴"
        case .organ: return "风琴"
        }
    }
    var gmProgram: UInt8? {
        switch self {
        case .guitar: return nil
        case .piano: return 0
        case .electricPiano: return 4
        case .organ: return 16
        }
    }
}

/// 即兴 Solo 页面下面的三个标签页
enum JamTab: String, CaseIterable, Identifiable {
    case scale, licks, guide
    var id: String { rawValue }
    var title: String {
        switch self {
        case .scale: return "音阶与目标音"
        case .licks: return "乐句库"
        case .guide: return "引导音线"
        }
    }
}

/// 即兴 Solo 页面：放一个“乐队伴奏”（鼓 + 贝斯 + 和弦），按“和弦进行”页面的进行循环
@MainActor
final class JamModel: ObservableObject {
    // MARK: 伴奏设置
    @Published private(set) var styleID = BackingStyle.all[0].id
    @Published var bpm: Double = Double(BackingStyle.all[0].suggestedBPM) { didSet { if isPlaying { scheduleTimer() } } }
    @Published var countIn = true
    @Published var drumsVolume: Double = 0.8 { didSet { applyVolumes() } }
    @Published var bassVolume: Double = 0.85 { didSet { applyVolumes() } }
    @Published var compVolume: Double = 0.6 { didSet { applyVolumes() } }
    @Published var compInstrument: CompInstrument = .guitar {
        didSet {
            player.stopBacking()
            if let p = compInstrument.gmProgram { player.setKeysProgram(p) }
        }
    }

    // MARK: Solo 指南
    @Published var scaleChoiceID: String?
    /// nil = 整个指板
    @Published var position: Int? = 0
    @Published var showNoteNames = true
    /// 没在播放时，点进行里的某个和弦来看它的和弦音
    @Published var selectedChordIndex = 0

    @Published var tab: JamTab = .scale

    // MARK: 乐句库
    @Published var selectedLickID: String?
    /// 正在示范的乐句里的第几个音
    @Published private(set) var lickStep: Int?
    @Published private(set) var playingLickID: String?
    /// 问答模式：伴奏时每 4 小节，前 2 小节示范这句，后 2 小节留给你
    @Published private(set) var callLickID: String?
    private var callNotes: [PlacedLickNote]?
    /// 问答一轮几小节：示范的小节数 × 2，至少 4 小节
    private var callCycleBars = 4
    /// 问答乐句只在这个和弦上弹（根音的音高类）；nil = 按固定小节数轮换
    private var callChordRoot: Int?
    private var pendingLick: (id: String, notes: [PlacedLickNote])?
    /// 每轮最后两小节自动弹的回转乐句
    @Published private(set) var turnaroundID: String?
    private var turnaroundNotes: [PlacedLickNote]?
    private var lickToken = 0

    // MARK: 引导音线
    /// 0 = 线 A，1 = 线 B
    @Published var guideLineIndex = 0 {
        didSet {
            let lines = GuideTones.lines(for: timeline.map(\.chord))
            guideLine = lines.indices.contains(guideLineIndex) ? lines[guideLineIndex].notes.map(\.midi) : []
        }
    }
    /// 伴奏时用吉他弹引导音线
    @Published var playGuideLine = true
    private var guideLine: [Int] = []

    // MARK: 播放状态
    @Published private(set) var isPlaying = false
    @Published private(set) var countInBeat: Int?
    @Published private(set) var currentChordIndex = 0
    /// 当前和弦里的第几拍
    @Published private(set) var currentBeat = 0

    private let player = ChordPlayer.shared
    private var timer: Timer?
    private var tick = 0
    private var countInTicks = 0
    /// 播放开始时抓下来的进行：和弦、按法音高、占几拍
    private var timeline: [(chord: Chord, midi: [Int], beats: Int, start: Int)] = []
    private var totalBeats = 0

    static let ticksPerBeat = 12

    var style: BackingStyle { BackingStyle.all.first { $0.id == styleID } ?? BackingStyle.all[0] }

    func select(_ s: BackingStyle) {
        guard s.id != styleID else { return }
        styleID = s.id
        bpm = Double(s.suggestedBPM)
    }

    /// 界面上要显示哪个和弦的和弦音
    var displayedChordIndex: Int { isPlaying ? currentChordIndex : selectedChordIndex }

    func choice(in guide: SoloGuide) -> SoloScaleChoice {
        let all = guide.choices
        return all.first { $0.id == scaleChoiceID } ?? all[0]
    }

    // MARK: 播放

    func togglePlay(chordModel: PracticeModel) { isPlaying ? stop() : start(chordModel: chordModel) }

    func start(chordModel: PracticeModel) {
        var start = 0
        timeline = chordModel.chords.indices.compactMap { i in
            guard let v = chordModel.voicing(at: i) else { return nil }
            let beats = max(1, Int((chordModel.length(at: i) * Double(BackingStyle.beatsPerBar)).rounded()))
            defer { start += beats }
            return (chordModel.chords[i], v.midiNotes.sorted(), beats, start)
        }
        totalBeats = start
        guard !timeline.isEmpty else { return }
        let lines = GuideTones.lines(for: timeline.map(\.chord))
        guideLine = lines.indices.contains(guideLineIndex) ? lines[guideLineIndex].notes.map(\.midi) : []
        player.stopRinging() // 先停掉还在响的试听和弦
        player.prepareBacking()
        if let p = compInstrument.gmProgram { player.setKeysProgram(p) }
        applyVolumes()
        isPlaying = true
        tick = 0
        countInTicks = countIn ? BackingStyle.beatsPerBar * Self.ticksPerBeat : 0
        currentChordIndex = 0
        currentBeat = 0
        countInBeat = nil
        step()
        scheduleTimer()
    }

    func stop() {
        isPlaying = false
        timer?.invalidate()
        timer = nil
        countInBeat = nil
        pendingLick = nil
        stopLick()
        player.stopBacking()
    }

    private func applyVolumes() {
        player.setBackingVolumes(drums: drumsVolume, bass: bassVolume, keys: compVolume)
    }

    private func scheduleTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: 60.0 / bpm / Double(Self.ticksPerBeat), repeats: true) { [weak self] _ in
            Task { @MainActor in self?.step() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// 每个格子在一拍里的第几个 1/12 拍（摇摆时反拍往后推）
    private var slotTicks: [Int] {
        switch (style.subdivision, style.swing) {
        case (4, false): return [0, 3, 6, 9]
        case (4, true): return [0, 4, 6, 10]
        case (_, false): return [0, 6]
        case (_, true): return [0, 8]
        }
    }

    private var secondsPerSlot: Double { 60.0 / bpm / Double(style.subdivision) }

    private func step() {
        guard isPlaying else { return }
        let t = tick
        tick += 1

        // 预备拍：一小节木鱼
        if t < countInTicks {
            if t % Self.ticksPerBeat == 0 {
                let beat = t / Self.ticksPerBeat
                countInBeat = BackingStyle.beatsPerBar - beat
                player.tick(accent: beat == 0)
            }
            return
        }
        if countInBeat != nil { countInBeat = nil }

        let local = t - countInTicks
        let beat = local / Self.ticksPerBeat
        guard let sub = slotTicks.firstIndex(of: local % Self.ticksPerBeat) else { return }
        let s = style
        let slot = (beat % BackingStyle.beatsPerBar) * s.subdivision + sub

        // 现在轮到哪个和弦
        let posBeat = beat % totalBeats
        let index = timeline.lastIndex { $0.start <= posBeat } ?? 0
        let entry = timeline[index]
        let chordStarts = sub == 0 && posBeat == entry.start
        if sub == 0 {
            if currentChordIndex != index { currentChordIndex = index }
            currentBeat = posBeat - entry.start
        }

        if sub == 0, beat % BackingStyle.beatsPerBar == 0 { onBarStart(bar: beat / BackingStyle.beatsPerBar) }
        if chordStarts, tab == .guide, playGuideLine, guideLine.indices.contains(index) {
            player.lead(guideLine[index], duration: Double(entry.beats) * 60 / bpm * 0.95, vibrato: true, velocity: 92)
        }

        playDrums(s, slot: slot, loopStart: sub == 0 && posBeat == 0)
        playBass(s, slot: slot, chord: entry.chord, chordStarts: chordStarts)
        playComp(s, slot: slot, midi: entry.midi)
    }

    // MARK: 乐句示范

    /// 试听一个乐句。伴奏在放时，从下一小节的第一拍开始
    /// 示范乐句时出不出声（关掉只看六线谱高亮，自己弹）
    @Published var demoSound = true
    /// 正在放的伴奏音频（自己导入的 mp3 等）
    private var backingAudio: AVAudioPlayer?
    @Published private(set) var audioLickID: String?

    /// 跟导入的伴奏音频一起放：伴奏从头开始，乐句在 offset 秒后按 bpm 开始
    func playWithBacking(_ lick: Lick, notes: [PlacedLickNote], audio url: URL, bpm: Double, offset: Double) {
        if isPlaying { stop() }
        stopLick()
        guard let audio = try? AVAudioPlayer(contentsOf: url) else { return }
        audio.prepareToPlay()
        let lead = 0.15
        audio.play(atTime: audio.deviceCurrentTime + lead)
        backingAudio = audio
        audioLickID = lick.id
        selectedLickID = lick.id
        schedule(lick.id, notes, bpmOverride: bpm, delay: lead + offset)
    }

    func playLick(_ lick: Lick, notes: [PlacedLickNote]) {
        selectedLickID = lick.id
        if isPlaying {
            pendingLick = (lick.id, notes)
        } else {
            schedule(lick.id, notes)
        }
    }

    /// 打开 / 关掉某个乐句的问答模式（需要伴奏在放）
    func toggleCallResponse(_ lick: Lick, notes: [PlacedLickNote], chordModel: PracticeModel) {
        if callLickID == lick.id {
            callLickID = nil
            callNotes = nil
            return
        }
        selectedLickID = lick.id
        callLickID = lick.id
        callNotes = notes
        callChordRoot = lick.chordOffset.map { (chordModel.key.tonic.pitchClass + $0) % 12 }
        let beats = notes.last.map { $0.startBeat + $0.beats } ?? 4
        let bars = Int((beats / Double(BackingStyle.beatsPerBar)).rounded(.up))
        callCycleBars = max(4, bars * 2)
        if !isPlaying { start(chordModel: chordModel) }
    }

    func clearCallResponse() {
        callLickID = nil
        callNotes = nil
        turnaroundID = nil
        turnaroundNotes = nil
    }

    /// 打开 / 关掉“每轮第 11–12 小节自动弹这个回转”（需要伴奏在放）
    func toggleTurnaround(_ lick: Lick, notes: [PlacedLickNote], chordModel: PracticeModel) {
        if turnaroundID == lick.id {
            turnaroundID = nil
            turnaroundNotes = nil
            return
        }
        selectedLickID = lick.id
        turnaroundID = lick.id
        turnaroundNotes = notes
        if !isPlaying { start(chordModel: chordModel) }
    }

    func stopLick() {
        lickToken += 1
        lickStep = nil
        playingLickID = nil
        player.stopLead()
        backingAudio?.stop()
        backingAudio = nil
        audioLickID = nil
    }

    private func onBarStart(bar: Int) {
        let totalBars = totalBeats / BackingStyle.beatsPerBar
        if let notes = turnaroundNotes, let id = turnaroundID, tab == .licks,
           totalBars >= 4, bar % totalBars == totalBars - 2 {
            schedule(id, notes)
        } else if let p = pendingLick {
            pendingLick = nil
            schedule(p.id, p.notes)
        } else if let notes = callNotes, let id = callLickID, tab == .licks {
            if let root = callChordRoot {
                // 进行里每次换到这个和弦（上一小节不是它）时弹
                if chordRoot(atBar: bar) == root, chordRoot(atBar: bar - 1) != root, playingLickID == nil {
                    schedule(id, notes)
                }
            } else if bar % callCycleBars == 0 {
                schedule(id, notes)
            }
        }
    }

    private func chordRoot(atBar bar: Int) -> Int? {
        guard totalBeats > 0, bar >= 0 else { return nil }
        let pos = (bar * BackingStyle.beatsPerBar) % totalBeats
        return timeline.last { $0.start <= pos }?.chord.root.pitchClass
    }

    private func schedule(_ id: String, _ notes: [PlacedLickNote], bpmOverride: Double? = nil, delay: Double = 0) {
        if bpmOverride == nil { stopLick() } else {
            lickToken += 1
            player.stopLead()
        }
        let token = lickToken
        playingLickID = id
        let spb = 60.0 / (bpmOverride ?? bpm)
        let swing = bpmOverride == nil && isPlaying && style.swing
        /// 摇摆时，反拍的八分音符往后推到三连音的第三份
        func time(_ beat: Double) -> Double {
            let whole = beat.rounded(.down)
            let frac = beat - whole
            return (whole + (swing && abs(frac - 0.5) < 0.01 ? 2.0 / 3 : frac)) * spb
        }
        for (i, n) in notes.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay + time(n.startBeat)) { [weak self] in
                guard let self, self.lickToken == token else { return }
                self.lickStep = i
                guard self.demoSound, let midi = n.midi else { return }
                let duration = max(time(n.startBeat + n.beats) - time(n.startBeat), 0.08) * 0.97
                self.player.lead(midi, duration: duration, bend: n.technique.bendSemitones,
                                 vibrato: n.technique.hasVibrato, velocity: n.technique.isLegato ? 72 : 100)
                // 和弦 / 双音的其他音
                for x in n.extraNotes {
                    self.player.pluck(x.midi, duration: duration, velocity: 85)
                }
            }
        }
        let end = delay + time((notes.last?.startBeat ?? 0) + (notes.last?.beats ?? 0))
        DispatchQueue.main.asyncAfter(deadline: .now() + end) { [weak self] in
            guard let self, self.lickToken == token else { return }
            self.lickStep = nil
            self.playingLickID = nil
        }
    }

    private func playDrums(_ s: BackingStyle, slot: Int, loopStart: Bool) {
        guard drumsVolume > 0 else { return }
        for hit in s.drums where hit.slot == slot {
            player.drum(hit.voice.midi, velocity: hit.velocity)
        }
        // 每次从头循环时敲一下镲，提醒你“回到第一个和弦了”
        if loopStart { player.drum(DrumVoice.crash.midi, velocity: 100) }
    }

    private func playBass(_ s: BackingStyle, slot: Int, chord: Chord, chordStarts: Bool) {
        guard bassVolume > 0 else { return }
        if let hit = s.bass.first(where: { $0.slot == slot }) {
            player.playBass(chord.bassMIDI(hit.tone), velocity: hit.slot == 0 ? 105 : 92,
                            duration: Double(hit.length) * secondsPerSlot * 0.92)
        } else if chordStarts,
                  let held = s.bass.last(where: { $0.slot < slot }), held.slot + held.length > slot {
            // 小节中间换和弦，而贝斯正在延长上一个音：换成新和弦的音
            let remaining = held.slot + held.length - slot
            player.playBass(chord.bassMIDI(held.tone), velocity: 95,
                            duration: Double(remaining) * secondsPerSlot * 0.92)
        }
    }

    private func playComp(_ s: BackingStyle, slot: Int, midi: [Int]) {
        guard compVolume > 0, !midi.isEmpty else { return }
        let onKeys = compInstrument.gmProgram != nil
        switch s.comp {
        case .strum:
            guard let p = s.compPattern else { return }
            let stroke = p.strokes[slot % p.strokes.count]
            switch stroke {
            case .down(let accent), .up(let accent):
                let up: Bool
                if case .up = stroke { up = true } else { up = false }
                if onKeys {
                    let notes = up ? Array(midi.suffix(3)) : midi
                    player.playKeys(notes, velocity: accent ? 100 : (up ? 62 : 80),
                                    duration: secondsPerSlot * (up ? 0.9 : 1.8))
                } else {
                    player.stroke(midi, up: up, accent: accent, gain: compVolume * 1.2)
                }
            case .mute:
                if !onKeys { player.chuck(midi) }
            case .miss:
                break
            }
        case .arpeggio:
            // 1 2 3 4 5 4 3 2：从低音往上再回来
            let order = [0, 1, 2, 3, 4, 3, 2, 1]
            let i = min(order[slot % order.count], midi.count - 1)
            if onKeys {
                player.playKeys([midi[i]], velocity: i == 0 ? 85 : 70, duration: secondsPerSlot * 2.5)
            } else {
                player.pluck(midi[i], duration: secondsPerSlot * 3,
                             velocity: Int(Double(i == 0 ? 95 : 80) * min(compVolume * 1.3, 1.2)))
            }
        }
    }
}
