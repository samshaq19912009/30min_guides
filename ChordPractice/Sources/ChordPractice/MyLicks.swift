import SwiftUI
import AppKit
import UniformTypeIdentifiers
import ChordCore

/// 自己输入的乐句（例如照着教材抄的）。只保存在这台 Mac 上，不在代码仓库里
struct UserLick: Codable, Identifiable, Hashable {
    var id = UUID()
    var name = ""
    /// 出处 / 章节，例如 "Blues You Can Use · 第 3 课"
    var source = ""
    /// 写谱时的调（主音音高类），默认 A
    var tonicPitchClass = 9
    var isMinor = true
    /// 文字格式的谱，见 LickParser
    var text = ""
    var note = ""
    /// 弹在哪个和弦上：0 = I 级，5 = IV 级，7 = V 级，nil = 整个进行
    var chordOffset: Int? = nil
    /// 导入的伴奏音频（文件名，存在 Application Support/ChordPractice/backings/ 里）
    var backingFile: String? = nil
    /// 伴奏的速度
    var backingBPM: Double? = nil
    /// 伴奏里第 1 小节从第几秒开始（前面是预备拍）
    var backingOffset: Double? = nil

    static let chordChoices: [(offset: Int?, name: String)] = [
        (nil, "整个进行"), (0, "I 级"), (5, "IV 级"), (7, "V 级"),
    ]

    /// 例如 "IV 级（F7）"
    func chordName(offset: Int, keyTonic: Int) -> String {
        let roman = offset == 5 ? "IV" : (offset == 7 ? "V" : "I")
        let root = MusicKey(tonicPitchClass: (keyTonic + offset) % 12, mode: .major).tonic.display
        return "\(roman) 级（\(root)7）"
    }

    var type: PentatonicType { isMinor ? .minor : .major }

    var parsed: LickParser.Result { LickParser.parse(text) }

    var keyName: String {
        PentatonicScale(tonicPitchClass: tonicPitchClass, type: type).tonic.display + (isMinor ? " 小调" : " 大调")
    }

    var lick: Lick? {
        let events = parsed.events
        guard events.contains(where: { $0.string != nil }) else { return nil }
        let blue = isMinor ? 6 : 3
        let usesBlue = events.contains { e in
            guard let s = e.string else { return false }
            let pc = (GuitarVoicing.openStringMIDI[6 - s] + e.fret) % 12
            return ((pc - tonicPitchClass) % 12 + 12) % 12 == blue
        }
        return Lick(id: "user-" + id.uuidString, name: name.isEmpty ? "未命名乐句" : name,
                    detail: note, type: type, usesBlueNote: usesBlue,
                    referenceTonic: tonicPitchClass, events: events, chordOffset: chordOffset)
    }
}

@MainActor
final class MyLicksStore: ObservableObject {
    @Published private(set) var licks: [UserLick] = []

    /// ~/Library/Application Support/ChordPractice/my-licks.json
    let fileURL: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("ChordPractice/my-licks.json")
    }()

    init() {
        if let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode([UserLick].self, from: data) {
            licks = saved
        }
    }

    /// 按出处分组，组内按名字排序
    var groups: [(source: String, licks: [UserLick])] {
        let bySource = Dictionary(grouping: licks) { $0.source.trimmingCharacters(in: .whitespaces) }
        return bySource.keys.sorted { a, b in
            if a.isEmpty != b.isEmpty { return !a.isEmpty }
            return a.localizedStandardCompare(b) == .orderedAscending
        }.map { key in
            (key, bySource[key]!.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending })
        }
    }

    func save(_ lick: UserLick) {
        if let i = licks.firstIndex(where: { $0.id == lick.id }) {
            licks[i] = lick
        } else {
            licks.append(lick)
        }
        persist()
    }

    func delete(_ lick: UserLick) {
        licks.removeAll { $0.id == lick.id }
        persist()
    }

    /// 伴奏音频存放的文件夹
    var backingsFolder: URL { fileURL.deletingLastPathComponent().appendingPathComponent("backings") }

    func backingURL(for lick: UserLick) -> URL? {
        guard let name = lick.backingFile else { return nil }
        let url = backingsFolder.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// 把选中的音频复制一份到 App 自己的文件夹，返回新文件名
    func importBacking(from url: URL) -> String? {
        let name = UUID().uuidString + "." + (url.pathExtension.isEmpty ? "mp3" : url.pathExtension)
        do {
            try FileManager.default.createDirectory(at: backingsFolder, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: url, to: backingsFolder.appendingPathComponent(name))
            return name
        } catch {
            NSLog("导入伴奏失败：\(error)")
            return nil
        }
    }

    func revealInFinder() {
        persist()
        NSWorkspace.shared.activateFileViewerSelecting([fileURL])
    }

    private func persist() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(licks).write(to: fileURL, options: .atomic)
        } catch {
            NSLog("保存我的乐句失败：\(error)")
        }
    }
}

/// 新建 / 编辑一个乐句
struct LickEditor: View {
    @EnvironmentObject var jam: JamModel
    @EnvironmentObject var myLicks: MyLicksStore
    @State var draft: UserLick
    let onSave: (UserLick) -> Void
    let onCancel: () -> Void

    static let example = "e 3:5 3:7 q 2:5 h r | e 2:8 2:5 3:7 3:5 h 4:7~"

    var body: some View {
        let parsed = draft.parsed
        let lick = draft.lick
        VStack(alignment: .leading, spacing: 12) {
            Text(draft.name.isEmpty ? "新乐句" : draft.name).font(.title2.bold())

            Form {
                TextField("名称", text: $draft.name, prompt: Text("例如：Lesson 3 Lick 2"))
                TextField("出处 / 章节", text: $draft.source, prompt: Text("例如：Blues You Can Use · 第 3 课"))
                HStack {
                    Picker("谱上的调", selection: $draft.tonicPitchClass) {
                        ForEach(0..<12, id: \.self) { pc in
                            Text(PentatonicScale(tonicPitchClass: pc, type: draft.type).tonic.display).tag(pc)
                        }
                    }
                    .frame(width: 180)
                    Picker("", selection: $draft.isMinor) {
                        Text("小调 / 布鲁斯").tag(true)
                        Text("大调").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 200)
                }
                Picker("弹在哪个和弦上", selection: $draft.chordOffset) {
                    ForEach(UserLick.chordChoices, id: \.name) { c in Text(c.name).tag(c.offset) }
                }
                .frame(width: 300)
                .help("例如在 12 小节布鲁斯第 5 小节 IV 级上弹的句子：级数会相对 IV 级和弦标，配伴奏时也在 IV 级出现时才弹")
                TextField("备注", text: $draft.note, prompt: Text("要注意的地方（可不填）"))
                backingSection
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("谱（6 弦 = 低音 E，1 弦 = 高音 E）").font(.headline)
                TextEditor(text: $draft.text)
                    .font(.system(.body, design: .monospaced))
                    .frame(height: 80)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.secondary.opacity(0.3)))
                ForEach(parsed.errors, id: \.self) { e in
                    Text(e).font(.caption).foregroundStyle(.red)
                }
                syntaxHelp
            }

            if let lick {
                let notes = lick.placed(tonicPitchClass: draft.tonicPitchClass)
                HStack {
                    Text("预览（\(draft.keyName)，\(String(format: "%g", parsed.totalBeats)) 拍）").font(.headline)
                    Spacer()
                    Button {
                        jam.playLick(lick, notes: notes)
                    } label: {
                        Label("试听", systemImage: "play.fill")
                    }
                }
                ScrollView(.horizontal) {
                    TabStaff(notes: notes, current: jam.playingLickID == lick.id ? jam.lickStep : nil)
                }
            }

            HStack {
                Text("只保存在这台 Mac 上，不会上传").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("取消", role: .cancel) { jam.stopLick(); onCancel() }
                    .keyboardShortcut(.cancelAction)
                Button("保存") { jam.stopLick(); onSave(draft) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(lick == nil || !parsed.errors.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 720)
    }

    /// 伴奏音频：选文件、速度、第 1 小节从第几秒开始
    private var backingSection: some View {
        let bpm = draft.backingBPM ?? 100
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("伴奏音频")
                if let name = draft.backingFile {
                    Text("已导入（\(name.prefix(8))…）").foregroundStyle(.secondary)
                    Button("移除") { draft.backingFile = nil }
                }
                Button("选择音频文件…") { chooseBacking() }
                Spacer()
            }
            if draft.backingFile != nil {
                HStack(spacing: 16) {
                    TextField("速度 BPM", value: Binding(get: { bpm }, set: { draft.backingBPM = $0 }),
                              format: .number)
                        .frame(width: 160)
                    TextField("第 1 小节从第几秒开始", value: Binding(get: { draft.backingOffset ?? 0 },
                                                             set: { draft.backingOffset = $0 }),
                              format: .number.precision(.fractionLength(0...3)))
                        .frame(width: 260)
                    Stepper("开头有 \(Int(((draft.backingOffset ?? 0) * bpm / 60).rounded())) 拍预备拍",
                            onIncrement: { draft.backingOffset = (draft.backingOffset ?? 0) + 60 / bpm },
                            onDecrement: { draft.backingOffset = max(0, (draft.backingOffset ?? 0) - 60 / bpm) })
                }
                Text("例如伴奏开头先敲 4 下预备拍，就把预备拍加到 4，第 1 小节会从第 4 拍之后开始。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func chooseBacking() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.allowsMultipleSelection = false
        panel.message = "选一个伴奏音频（mp3、m4a、wav 等）"
        guard panel.runModal() == .OK, let url = panel.url,
              let name = myLicks.importBacking(from: url) else { return }
        draft.backingFile = name
        if draft.backingBPM == nil {
            // 文件名里有 “104BPM” 这种写法就直接用
            if let m = url.lastPathComponent.range(of: #"(\d{2,3})\s*BPM"#, options: [.regularExpression, .caseInsensitive]) {
                draft.backingBPM = Double(url.lastPathComponent[m].filter(\.isNumber))
            } else {
                draft.backingBPM = 100
            }
        }
    }

    private var syntaxHelp: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("写法：用空格分开。")
            Text("· 音 = 弦:品，例如 3:7。推弦 3:7b9（推到 9 品的音高），捶弦 3:h7，勾弦 3:p5，滑音 3:/7，揉弦 3:7~，推完揉弦 3:7b9~")
            Text("· 和弦 / 双音用 + 连起来，例如 1:7+2:8+3:7；音后面加 = 表示和前一个音用连音线连起来（不重新弹）")
            Text("· 时值写在音前面，对后面的音一直有效：w 全音符，h 二分，q 四分，e 八分（默认），s 十六分，z 三十二分，t 三连音；加点是附点，例如 q.")
            Text("· r = 休止（用当前时值），| = 小节线（只是方便看）")
            HStack(spacing: 6) {
                Text("· 例子：").font(.caption)
                Text(Self.example).font(.caption.monospaced())
                Button("填入") { draft.text = Self.example }
                    .buttonStyle(.link)
                    .font(.caption)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}
