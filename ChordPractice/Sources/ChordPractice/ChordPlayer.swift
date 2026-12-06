import AVFoundation
import AudioToolbox

/// 音色从哪里来
enum SoundSource: Hashable, Codable {
    /// macOS 自带的 General MIDI 音色（program 编号）
    case generalMIDI(UInt8)
    /// GarageBand / Logic 的 EXS 采样乐器，或 .aupreset
    case instrumentFile(String)
    /// SoundFont（.sf2），用第一个音色
    case soundFont(String)
}

/// 播放吉他扫弦、单音和节拍器。默认用系统自带的 General MIDI 音色，也可以换成 GarageBand 等音色
final class ChordPlayer {
    /// 整个 App 共用一个音频引擎
    static let shared = ChordPlayer()

    private let engine = AVAudioEngine()
    private let guitar = AVAudioUnitSampler()
    private let click = AVAudioUnitSampler()
    // 伴奏乐队（即兴 Solo 页面用）：鼓、贝斯、键盘
    private let drums = AVAudioUnitSampler()
    private let bass = AVAudioUnitSampler()
    private let keys = AVAudioUnitSampler()
    private var backingLoaded = false
    private var keysProgram: UInt8?
    private var bassRinging: UInt8?
    private var bassID = 0
    private var keysRinging: [UInt8] = []
    private var keysID = 0
    private var ringing: [UInt8] = []
    private var strumID = 0

    /// macOS 自带的 GM 音色库
    static let soundBank = URL(fileURLWithPath:
        "/System/Library/Components/CoreAudio.component/Contents/Resources/gs_instruments.dls")

    init() {
        for node in [guitar, click, drums, bass, keys] {
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: nil)
        }
        try? engine.start()

        if FileManager.default.fileExists(atPath: Self.soundBank.path) {
            // 25 = Acoustic Guitar (steel)
            try? guitar.loadSoundBankInstrument(at: Self.soundBank, program: 25,
                                                bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB),
                                                bankLSB: UInt8(kAUSampler_DefaultBankLSB))
            try? click.loadSoundBankInstrument(at: Self.soundBank, program: 0,
                                               bankMSB: UInt8(kAUSampler_DefaultPercussionBankMSB),
                                               bankLSB: UInt8(kAUSampler_DefaultBankLSB))
        }
    }

    /// 换音色（扫弦、单音都用它；节拍器不变）
    func load(_ source: SoundSource) throws {
        stopRinging()
        try Self.load(source, into: guitar)
        ensureRunning()
    }

    static func load(_ source: SoundSource, into sampler: AVAudioUnitSampler) throws {
        switch source {
        case .generalMIDI(let program):
            guard FileManager.default.fileExists(atPath: soundBank.path) else {
                throw CocoaError(.fileNoSuchFile)
            }
            try sampler.loadSoundBankInstrument(at: soundBank, program: program,
                                                bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB),
                                                bankLSB: UInt8(kAUSampler_DefaultBankLSB))
        case .instrumentFile(let path):
            try sampler.loadInstrument(at: URL(fileURLWithPath: path))
        case .soundFont(let path):
            try sampler.loadSoundBankInstrument(at: URL(fileURLWithPath: path), program: 0,
                                                bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB),
                                                bankLSB: UInt8(kAUSampler_DefaultBankLSB))
        }
    }

    /// 试着在一个临时的采样器里加载，判断这个音色能不能用（不影响正在播放的声音）
    static func canLoad(_ source: SoundSource) -> Bool {
        let engine = AVAudioEngine()
        let sampler = AVAudioUnitSampler()
        engine.attach(sampler)
        engine.connect(sampler, to: engine.mainMixerNode, format: nil)
        return (try? load(source, into: sampler)) != nil
    }

    /// 从低音弦到高音弦依次扫弦
    func strum(_ midiNotes: [Int], spacing: Double = 0.028) {
        ensureRunning()
        stopRinging()
        strumID += 1
        let id = strumID
        let notes = midiNotes.map { UInt8(clamping: $0) }
        ringing = notes
        for (i, note) in notes.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + spacing * Double(i)) { [weak self] in
                guard let self, self.strumID == id else { return }
                self.guitar.startNote(note, withVelocity: i == 0 ? 100 : 85, onChannel: 0)
            }
        }
    }

    /// 扫弦节奏型里的一下：下扫从低音弦到高音弦；上扫主要扫高音的四根弦，力度轻一些
    func stroke(_ midiNotes: [Int], up: Bool, accent: Bool, gain: Double = 1) {
        ensureRunning()
        stopRinging()
        strumID += 1
        let id = strumID
        var notes = midiNotes.map { UInt8(clamping: $0) }
        if up { notes = Array(notes.suffix(4).reversed()) }
        ringing = notes
        let base = accent ? 112 : (up ? 72 : 90)
        for (i, note) in notes.enumerated() {
            let velocity = UInt8(clamping: Int(Double(base - i * 3) * gain))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.011 * Double(i)) { [weak self] in
                guard let self, self.strumID == id else { return }
                self.guitar.startNote(note, withVelocity: velocity, onChannel: 0)
            }
        }
    }

    /// 切音：琴弦被压住，只剩很短的“嚓”声
    func chuck(_ midiNotes: [Int]) {
        ensureRunning()
        stopRinging()
        strumID += 1
        let notes = midiNotes.prefix(5).map { UInt8(clamping: $0) }
        for note in notes { guitar.startNote(note, withVelocity: 45, onChannel: 0) }
        click.startNote(37, withVelocity: 90, onChannel: 9) // GM 打击乐 37 = Side Stick
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.045) { [weak self] in
            guard let self else { return }
            for note in notes { self.guitar.stopNote(note, onChannel: 0) }
            self.click.stopNote(37, onChannel: 9)
        }
    }

    /// 弹单个音（音阶练习用）
    func pluck(_ midi: Int, duration: Double = 0.9, velocity: Int = 100) {
        ensureRunning()
        let note = UInt8(clamping: midi)
        guitar.stopNote(note, onChannel: 0)
        guitar.startNote(note, withVelocity: UInt8(clamping: velocity), onChannel: 0)
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            self?.guitar.stopNote(note, onChannel: 0)
        }
    }

    /// 节拍器：重拍用高音木鱼，弱拍用低音木鱼
    func tick(accent: Bool) {
        ensureRunning()
        let note: UInt8 = accent ? 76 : 77
        click.startNote(note, withVelocity: accent ? 120 : 80, onChannel: 9)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.click.stopNote(note, onChannel: 9)
        }
    }

    // MARK: 伴奏乐队

    /// 第一次用伴奏时才加载鼓和贝斯的音色（GM 音色库）
    func prepareBacking() {
        ensureRunning()
        guard !backingLoaded, FileManager.default.fileExists(atPath: Self.soundBank.path) else { return }
        backingLoaded = true
        try? drums.loadSoundBankInstrument(at: Self.soundBank, program: 0,
                                           bankMSB: UInt8(kAUSampler_DefaultPercussionBankMSB),
                                           bankLSB: UInt8(kAUSampler_DefaultBankLSB))
        // 33 = Electric Bass (finger)
        try? bass.loadSoundBankInstrument(at: Self.soundBank, program: 33,
                                          bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB),
                                          bankLSB: UInt8(kAUSampler_DefaultBankLSB))
    }

    /// 键盘伴奏用哪个 GM 音色（0 = 钢琴，4 = 电钢琴，16 = 风琴）
    func setKeysProgram(_ program: UInt8) {
        guard keysProgram != program else { return }
        stopKeys()
        try? Self.load(.generalMIDI(program), into: keys)
        keysProgram = program
    }

    func setBackingVolumes(drums d: Double, bass b: Double, keys k: Double) {
        drums.volume = Float(d)
        bass.volume = Float(b)
        keys.volume = Float(k)
    }

    func drum(_ note: Int, velocity: Int) {
        let n = UInt8(clamping: note)
        drums.startNote(n, withVelocity: UInt8(clamping: velocity), onChannel: 9)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.drums.stopNote(n, onChannel: 9)
        }
    }

    /// 贝斯：同一时间只响一个音
    func playBass(_ midi: Int, velocity: Int = 100, duration: Double) {
        if let old = bassRinging { bass.stopNote(old, onChannel: 0) }
        let n = UInt8(clamping: midi)
        bass.startNote(n, withVelocity: UInt8(clamping: velocity), onChannel: 0)
        bassRinging = n
        bassID += 1
        let id = bassID
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            guard let self, self.bassID == id else { return }
            self.bass.stopNote(n, onChannel: 0)
            self.bassRinging = nil
        }
    }

    /// 键盘：按下一组音，持续 duration 秒（下一次按下时先松开上一组）
    func playKeys(_ midiNotes: [Int], velocity: Int, duration: Double) {
        stopKeys()
        let notes = midiNotes.map { UInt8(clamping: $0) }
        for n in notes { keys.startNote(n, withVelocity: UInt8(clamping: velocity), onChannel: 0) }
        keysRinging = notes
        keysID += 1
        let id = keysID
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            guard let self, self.keysID == id else { return }
            self.stopKeys()
        }
    }

    private func stopKeys() {
        for n in keysRinging { keys.stopNote(n, onChannel: 0) }
        keysRinging = []
    }

    func stopBacking() {
        if let old = bassRinging { bass.stopNote(old, onChannel: 0) }
        bassRinging = nil
        bassID += 1
        stopKeys()
        keysID += 1
        stopRinging()
    }

    func stopRinging() {
        for note in ringing { guitar.stopNote(note, onChannel: 0) }
        ringing = []
    }

    private func ensureRunning() {
        if !engine.isRunning { try? engine.start() }
    }
}
