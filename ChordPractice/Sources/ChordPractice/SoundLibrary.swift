import SwiftUI

struct SoundOption: Identifiable, Hashable {
    let id: String
    let name: String
    let detail: String
    let source: SoundSource
}

/// 可选音色：系统自带的 GM 音色 + 电脑上找到的 GarageBand / Logic 音色 + SoundFont
@MainActor
final class SoundLibrary: ObservableObject {
    @Published private(set) var garageBand: [SoundOption] = []
    @Published private(set) var soundFonts: [SoundOption] = []
    @Published private(set) var isScanning = false
    @Published private(set) var missingAcousticGuitar = false
    @Published private(set) var message: String?
    @Published private(set) var selectedID: String

    private static let defaultsKey = "selectedSoundID"

    static let builtIn: [SoundOption] = [
        (25, "钢弦木吉他", "民谣吉他"),
        (24, "尼龙弦古典吉他", "古典 / 指弹"),
        (26, "爵士电吉他", "温暖的箱琴电吉他"),
        (27, "清音电吉他", "Clean"),
        (28, "闷音电吉他", "Palm mute"),
        (29, "过载电吉他", "Overdrive"),
        (30, "失真电吉他", "Distortion"),
        (0, "钢琴", "Acoustic Grand Piano"),
        (4, "电钢琴", "Electric Piano"),
    ].map { program, name, detail in
        SoundOption(id: "gm-\(program)", name: name, detail: "系统自带 · \(detail)", source: .generalMIDI(UInt8(program)))
    }

    /// GarageBand / Logic 的采样乐器放在这里
    nonisolated static let instrumentFolders = [
        "/Library/Application Support/Logic/Sampler Instruments",
        "/Library/Application Support/GarageBand/Instrument Library/Sampler/Sampler Instruments",
        NSHomeDirectory() + "/Music/Audio Music Apps/Sampler Instruments",
    ]

    /// SoundFont 的标准位置
    nonisolated static let soundFontFolders = [
        NSHomeDirectory() + "/Library/Audio/Sounds/Banks",
        "/Library/Audio/Sounds/Banks",
    ]

    init() {
        selectedID = UserDefaults.standard.string(forKey: Self.defaultsKey) ?? "gm-25"
    }

    var all: [SoundOption] { Self.builtIn + garageBand + soundFonts }
    var selected: SoundOption? { all.first { $0.id == selectedID } }

    /// 启动时调用：先恢复上次的音色（如果是系统音色），再在后台扫描电脑上的音色
    func start() {
        if let option = Self.builtIn.first(where: { $0.id == selectedID }) {
            apply(option, preview: false)
        }
        scan()
    }

    func select(_ id: String) {
        guard let option = all.first(where: { $0.id == id }) else { return }
        apply(option, preview: true)
    }

    func preview() {
        // C 和弦（5 弦根音横按 3 品）
        ChordPlayer.shared.strum([48, 55, 60, 64, 67])
    }

    private func apply(_ option: SoundOption, preview: Bool) {
        do {
            try ChordPlayer.shared.load(option.source)
            selectedID = option.id
            UserDefaults.standard.set(option.id, forKey: Self.defaultsKey)
            message = nil
            if preview { self.preview() }
        } catch {
            message = "“\(option.name)”加载失败，已保留原来的音色。"
        }
    }

    func scan() {
        guard !isScanning else { return }
        isScanning = true
        Task.detached(priority: .utility) {
            let result = SoundLibrary.discover()
            await MainActor.run {
                self.garageBand = result.instruments
                self.soundFonts = result.soundFonts
                self.missingAcousticGuitar = result.missingAcousticGuitar
                self.isScanning = false
                // 上次选的是 GarageBand / SoundFont 音色：扫描完再恢复
                if let option = (result.instruments + result.soundFonts).first(where: { $0.id == self.selectedID }) {
                    self.apply(option, preview: false)
                }
            }
        }
    }

    /// 找出电脑上所有能加载的音色（在后台线程运行）
    nonisolated static func discover() -> (instruments: [SoundOption], soundFonts: [SoundOption], missingAcousticGuitar: Bool) {
        let fm = FileManager.default
        var instruments: [SoundOption] = []
        var missingAcoustic = false
        var seenNames = Set<String>()

        for root in instrumentFolders {
            guard let walker = fm.enumerator(atPath: root) else { continue }
            for case let relative as String in walker {
                guard relative.hasSuffix(".exs") || relative.hasSuffix(".aupreset") else { continue }
                // 打击乐对练吉他没用
                if relative.contains("Drum") || relative.contains("Percussion") || relative.hasPrefix("AP v")
                    || (relative as NSString).lastPathComponent.hasPrefix("AP v") { continue }
                let path = root + "/" + relative
                let name = ((relative as NSString).lastPathComponent as NSString).deletingPathExtension
                guard !seenNames.contains(name) else { continue }
                let source = SoundSource.instrumentFile(path)
                guard ChordPlayer.canLoad(source) else {
                    if name.contains("Acoustic Guitar") { missingAcoustic = true }
                    continue
                }
                seenNames.insert(name)
                let folder = ((relative as NSString).deletingLastPathComponent as NSString).lastPathComponent
                let category = folder.replacingOccurrences(of: #"^\d+\s*"#, with: "", options: .regularExpression)
                let app = root.contains("GarageBand") ? "GarageBand" : (root.contains("Logic") ? "Logic / GarageBand" : "用户")
                instruments.append(SoundOption(id: "file-" + path, name: name,
                                               detail: "\(app)\(category.isEmpty ? "" : " · " + category)",
                                               source: source))
            }
        }
        // 吉他、贝斯排前面
        instruments.sort { a, b in
            func rank(_ o: SoundOption) -> Int {
                let text = o.name + o.detail
                if text.contains("Guitar") || text.contains("Strat") { return 0 }
                if text.contains("Bass") { return 1 }
                return 2
            }
            return (rank(a), a.name) < (rank(b), b.name)
        }

        var fonts: [SoundOption] = []
        for root in soundFontFolders {
            guard let files = try? fm.contentsOfDirectory(atPath: root) else { continue }
            for file in files.sorted() where file.lowercased().hasSuffix(".sf2") {
                let path = root + "/" + file
                let source = SoundSource.soundFont(path)
                guard ChordPlayer.canLoad(source) else { continue }
                fonts.append(SoundOption(id: "sf2-" + path, name: (file as NSString).deletingPathExtension,
                                         detail: "SoundFont", source: source))
            }
        }
        return (instruments, fonts, missingAcoustic)
    }
}

/// 侧边栏底部的音色选择
struct SoundPicker: View {
    @EnvironmentObject var library: SoundLibrary

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider()
            HStack {
                Label("音色", systemImage: "guitars").font(.caption.bold())
                Spacer()
                if library.isScanning {
                    ProgressView().controlSize(.mini)
                    Text("扫描中").font(.caption2).foregroundStyle(.secondary)
                }
            }
            Picker("音色", selection: Binding(get: { library.selectedID }, set: { library.select($0) })) {
                Section("系统自带") {
                    ForEach(SoundLibrary.builtIn) { Text($0.name).tag($0.id) }
                }
                if !library.garageBand.isEmpty {
                    Section("GarageBand / Logic") {
                        ForEach(library.garageBand) { Text($0.name).tag($0.id) }
                    }
                }
                if !library.soundFonts.isEmpty {
                    Section("SoundFont") {
                        ForEach(library.soundFonts) { Text($0.name).tag($0.id) }
                    }
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)

            HStack {
                if let option = library.selected {
                    Text(option.detail).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer()
                Button("试听") { library.preview() }
                    .controlSize(.small)
            }
            if let message = library.message {
                Text(message).font(.caption2).foregroundStyle(.red)
            }
            if library.missingAcousticGuitar {
                Text("GarageBand 的 Acoustic Guitar 采样还没下载：打开 GarageBand → 菜单“GarageBand” → “声音资源库” → “下载所有可用声音”，下载完重启本 App 即可使用。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }
}
