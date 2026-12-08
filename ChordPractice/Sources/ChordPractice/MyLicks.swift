import SwiftUI
import AppKit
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

    private var syntaxHelp: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("写法：用空格分开。")
            Text("· 音 = 弦:品，例如 3:7。推弦 3:7b9（推到 9 品的音高），捶弦 3:h7，勾弦 3:p5，滑音 3:/7，揉弦 3:7~，推完揉弦 3:7b9~")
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
