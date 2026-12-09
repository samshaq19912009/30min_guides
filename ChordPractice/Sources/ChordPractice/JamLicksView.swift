import SwiftUI
import AppKit
import ChordCore

/// 乐句库：当前音阶能用的乐句，带六线谱、试听和问答模式
struct LickLibraryView: View {
    @EnvironmentObject var jam: JamModel
    @EnvironmentObject var chordModel: PracticeModel
    @EnvironmentObject var myLicks: MyLicksStore
    let scale: PentatonicScale
    @State private var editing: UserLick?

    /// 乐句移到哪个调：类型一样就用当前主音；小调乐句放到大调里用关系小调，反之亦然
    private func targetTonic(for lick: Lick) -> Int {
        let pc = scale.tonic.pitchClass
        if lick.type == scale.type { return pc }
        return lick.type == .minor ? (pc + 9) % 12 : (pc + 3) % 12
    }

    private func targetName(for lick: Lick) -> String {
        PentatonicScale(tonicPitchClass: targetTonic(for: lick), type: lick.type).name
    }

    var body: some View {
        let builtIn = Lick.licks(for: scale.type)
        let mine = myLicks.licks.compactMap { u in u.lick.map { (u, $0) } }
        let all = mine.map(\.1) + builtIn + Lick.turnarounds
        let selected = all.first { $0.id == jam.selectedLickID } ?? all.first
        VStack(alignment: .leading, spacing: 14) {
            Text("下面的乐句都已经移到当前的调（\(scale.tonic.display) \(scale.type.displayName)；标“蓝调音”的会用到布鲁斯音阶的那个音）。先跟着示范弹会，再改它的节奏和结尾音，变成你自己的句子。")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let selected {
                lickFretboard(selected)
            }

            myLicksSection

            turnaroundSection

            Text("内置乐句").font(.title3.bold()).padding(.top, 4)
            ForEach(builtIn) { lick in
                LickCard(lick: lick, notes: lick.placed(tonicPitchClass: targetTonic(for: lick)),
                         isSelected: lick.id == selected?.id)
            }

            InfoCard(title: "怎么练乐句") {
                Text("1. 不开伴奏，点“试听”听几遍，再对着六线谱慢慢弹，注意推弦要推到准确的音高。")
                Text("2. 打开伴奏点“试听”：示范会从下一小节的第一拍开始，听它和伴奏怎么配合。")
                Text("3. 打开“问答模式”：示范弹一句，接着空出同样长的时间（至少 2 小节）给你接——先原样模仿，再试着回答一句不一样的。")
                Text("4. 改编：节奏不变换几个音；或者音不变换节奏；或者把最后一个音换成当前和弦的和弦音（看“音阶与目标音”标签）。")
                Text("5. 每次只练一两句，练熟了在即兴里自然地用出来，比背很多句更有用。")
            }
        }
        .sheet(item: $editing) { lick in
            LickEditor(draft: lick,
                       onSave: { myLicks.save($0); jam.selectedLickID = "user-" + $0.id.uuidString; editing = nil },
                       onCancel: { editing = nil })
                .environmentObject(jam)
                .environmentObject(myLicks)
        }
    }

    private var myLicksSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text("我的乐句").font(.title3.bold())
                Text("照着教材输入，只保存在这台 Mac 上").font(.caption).foregroundStyle(.secondary)
                Toggle("示范声音", isOn: $jam.demoSound)
                    .help("关掉以后示范不出声，只有六线谱高亮跟着走，你自己弹")
                Spacer()
                Button {
                    myLicks.revealInFinder()
                } label: {
                    Label("在 Finder 中显示", systemImage: "folder")
                }
                .help("备份或换电脑时，复制这个 my-licks.json 文件就行")
                Button {
                    var new = UserLick()
                    new.tonicPitchClass = scale.tonic.pitchClass
                    new.isMinor = scale.type == .minor
                    new.source = myLicks.licks.last?.source ?? ""
                    editing = new
                } label: {
                    Label("添加乐句", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }
            if myLicks.licks.isEmpty {
                Text("还没有。点“添加乐句”，把书上的六线谱照着格式输进来，就能和内置乐句一样试听、换调、配伴奏练问答。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ForEach(myLicks.groups, id: \.source) { group in
                Text(group.source.isEmpty ? "未分类" : group.source)
                    .font(.headline)
                    .foregroundStyle(.secondary)
                ForEach(group.licks) { u in
                    if let lick = u.lick {
                        LickCard(lick: lick, notes: lick.placed(tonicPitchClass: targetTonic(for: lick)),
                                 isSelected: lick.id == jam.selectedLickID,
                                 subtitle: "原谱 \(u.keyName) → 现在按 \(targetName(for: lick))"
                                    + (u.chordOffset.map { "，弹在 " + u.chordName(offset: $0, keyTonic: targetTonic(for: lick)) + " 上，级数相对这个和弦" } ?? ""),
                                 onEdit: { editing = u },
                                 onDelete: { myLicks.delete(u) },
                                 onPlayWithBacking: myLicks.backingURL(for: u).map { url in
                                     {
                                         jam.playWithBacking(lick, notes: lick.placed(tonicPitchClass: u.tonicPitchClass),
                                                             audio: url, bpm: u.backingBPM ?? 100,
                                                             offset: u.backingOffset ?? 0)
                                     }
                                 })
                    }
                }
            }
        }
    }

    private var turnaroundSection: some View {
        let key = chordModel.key
        let tonic = key.tonic.pitchClass
        let v = MusicKey(tonicPitchClass: (tonic + 7) % 12, mode: .major).tonic.display
        let bars = chordModel.chords.indices.reduce(0.0) { $0 + chordModel.length(at: $1) }
        return VStack(alignment: .leading, spacing: 10) {
            Text("回转乐句（Turnaround）").font(.title3.bold()).padding(.top, 4)
            InfoCard(title: "什么是回转") {
                Text("12 小节布鲁斯的最后两小节（第 11、12 小节）叫“回转”：第 11 小节还在 I 级（\(key.tonic.display)7），第 12 小节到 V 级（\(v)7），把音乐“转”回第 1 小节重新开始。乐手在这里几乎总会弹一句固定的套路，听众一听就知道“要从头来了”。")
                Text("常见的做法：① 一个音不动、另一条线半音往下走（最经典）；② 从 ♭7 半音往下走到 5 级；③ 低音半音往上爬到 V 级；④ 结尾停在 V7 的和弦音或 ♯9 上。下面每种各一句，都已经移到 \(key.tonic.display) 调。")
                if key.mode == .minor {
                    Text("提示：这几句是按大调布鲁斯（I7）写的，小调布鲁斯里 3 级音要换成 ♭3。").foregroundStyle(.orange)
                }
                Text("点“第 11–12 小节自动弹”：放伴奏时，每一轮到最后两小节示范会自动弹这句，你在前 10 小节自由 solo，最后跟着它回到开头。" + (abs(bars - 12) < 0.01 ? "" : "（现在的进行不是 12 小节，会在每轮的最后两小节弹。）"))
            }
            ForEach(Lick.turnarounds) { lick in
                LickCard(lick: lick, notes: lick.placed(tonicPitchClass: tonic),
                         isSelected: lick.id == jam.selectedLickID, isTurnaround: true)
            }
        }
    }

    private func lickFretboard(_ lick: Lick) -> some View {
        let tonic = lick.isTurnaround ? chordModel.key.tonic.pitchClass : targetTonic(for: lick)
        let notes = lick.placed(tonicPitchClass: tonic)
        let fretNotes = notes.compactMap(\.note) + notes.flatMap(\.extraNotes)
        var seen = Set<FretNote>()
        let unique = fretNotes.filter { seen.insert($0).inserted }
        let current: FretNote? = jam.playingLickID == lick.id ? jam.lickStep.flatMap { notes.indices.contains($0) ? notes[$0].note : nil } : nil
        let bg = PentatonicScale(tonicPitchClass: tonic, type: lick.type, includeBlueNote: lick.usesBlueNote)

        return VStack(alignment: .leading, spacing: 6) {
            Text("指板上的「\(lick.name)」").font(.headline)
            FretboardView(backgroundNotes: bg.allNotes,
                          notes: unique,
                          highlighted: current,
                          label: { $0.degree.label == "1" ? "R" : $0.degree.label },
                          onTap: { ChordPlayer.shared.pluck($0.midi) })
                .frame(height: 210)
            HStack(spacing: 16) {
                Text("实心圆 = 这句用到的音，橙圈 = 正在弹的音，空心圆 = 音阶里的其他音")
                Text("级数相对 \(bg.tonic.display)：R = 根音")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}

private struct LickCard: View {
    @EnvironmentObject var jam: JamModel
    @EnvironmentObject var chordModel: PracticeModel
    let lick: Lick
    let notes: [PlacedLickNote]
    let isSelected: Bool
    var subtitle: String? = nil
    var onEdit: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    /// 有导入伴奏音频的乐句：跟伴奏一起放
    var onPlayWithBacking: (() -> Void)? = nil
    var isTurnaround = false

    var body: some View {
        let playing = jam.playingLickID == lick.id
        let isCall = isTurnaround ? jam.turnaroundID == lick.id : jam.callLickID == lick.id
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(lick.name).font(.headline)
                Text("\(lick.bars) 小节").font(.caption).foregroundStyle(.secondary)
                if lick.usesBlueNote {
                    Text("蓝调音").font(.caption2.bold())
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Capsule().fill(Color.purple.opacity(0.2)))
                }
                ForEach(lick.techniques, id: \.self) { t in
                    Text(t).font(.caption2)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Capsule().fill(Color.secondary.opacity(0.15)))
                }
                Spacer()
                Button {
                    if playing { jam.stopLick() } else { jam.playLick(lick, notes: notes) }
                } label: {
                    Label(playing ? "停止" : "试听", systemImage: playing ? "stop.fill" : "play.fill")
                }
                Button {
                    if isTurnaround {
                        jam.toggleTurnaround(lick, notes: notes, chordModel: chordModel)
                    } else {
                        jam.toggleCallResponse(lick, notes: notes, chordModel: chordModel)
                    }
                } label: {
                    if isTurnaround {
                        Label(isCall ? "第 11–12 小节自动弹：开" : "第 11–12 小节自动弹", systemImage: "arrow.uturn.backward")
                    } else {
                        Label(isCall ? "问答模式：开" : "问答模式", systemImage: "bubble.left.and.bubble.right")
                    }
                }
                .tint(isCall ? .orange : nil)
                .buttonStyle(.bordered)
                .help("伴奏时示范弹这句，接着空出同样长的时间给你接")
                if let onPlayWithBacking {
                    Button {
                        if jam.audioLickID == lick.id { jam.stopLick() } else { onPlayWithBacking() }
                    } label: {
                        Label(jam.audioLickID == lick.id ? "停止伴奏" : "跟伴奏播放",
                              systemImage: jam.audioLickID == lick.id ? "stop.circle" : "music.note.list")
                    }
                    .buttonStyle(.borderedProminent)
                    .help("放导入的伴奏音频，六线谱跟着伴奏走")
                }
                if let onEdit {
                    Button(action: onEdit) { Image(systemName: "pencil") }
                        .help("编辑")
                }
                if let onDelete {
                    Button(role: .destructive, action: onDelete) { Image(systemName: "trash") }
                        .help("删除")
                }
            }
            if let subtitle {
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Text(lick.detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            // 长的乐句：播放时六线谱自动跟着滚动
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: true) {
                    TabStaff(notes: notes, current: playing ? jam.lickStep : nil)
                }
                .onChange(of: jam.lickStep) { step in
                    if playing, let step { proxy.scrollTo(step, anchor: .center) }
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 10)
            .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 2))
        .contentShape(Rectangle())
        .onTapGesture { jam.selectedLickID = lick.id }
    }
}

/// 六线谱：上面是 1 弦，下面是 6 弦；下面两行是级数和时值
struct TabStaff: View {
    let notes: [PlacedLickNote]
    let current: Int?

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            column(lines: ["e", "B", "G", "D", "A", "E"], label: "级数", rhythm: "节奏", highlighted: false)
            ForEach(Array(notes.enumerated()), id: \.offset) { i, n in
                // 每根弦上写什么：主音写技巧，和弦里的其他音只写品位
                let texts: [Int: String] = {
                    var t: [Int: String] = [:]
                    for x in n.extraNotes { t[x.stringNumber] = "\(x.fret)" }
                    if let note = n.note { t[note.stringNumber] = n.tabText }
                    return t
                }()
                let width = (texts.values.map(\.count).max() ?? 1) + 2
                let lines = (1...6).map { string -> String in
                    if let text = texts[string] {
                        return "-" + text + String(repeating: "-", count: width - text.count - 1)
                    }
                    return String(repeating: "-", count: width)
                }
                column(lines: lines, label: n.label, rhythm: Self.rhythm(n.beats, rest: n.isRest),
                       highlighted: i == current)
                    .id(i)
                // 每小节画一条小节线
                if Self.endsBar(n) {
                    column(lines: Array(repeating: "|", count: 6), label: "", rhythm: "", highlighted: false)
                }
            }
        }
        .font(.system(.body, design: .monospaced))
    }

    private func column(lines: [String], label: String, rhythm: String, highlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line).lineLimit(1).fixedSize()
            }
            Text(label).font(.caption.monospaced().bold()).foregroundStyle(Color.accentColor).padding(.top, 3)
            Text(rhythm).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 1)
        .background(highlighted ? Color.orange.opacity(0.3) : Color.clear)
    }

    private static func endsBar(_ n: PlacedLickNote) -> Bool {
        let end = n.startBeat + n.beats
        return abs(end - (end / 4).rounded() * 4) < 0.01
    }

    private static func rhythm(_ beats: Double, rest: Bool) -> String {
        let base: String
        switch beats {
        case let b where abs(b - 1.0 / 3) < 0.01: base = "³"
        case 0.125: base = "32分"
        case 0.25: base = "16分"
        case 0.375: base = "16分."
        case 0.5: base = "♪"
        case 0.75: base = "♪."
        case 1: base = "♩"
        case 1.5: base = "♩."
        case 2: base = "𝅗𝅥"
        case 4: base = "𝅝"
        default: base = beats == beats.rounded() ? "\(Int(beats))拍" : String(format: "%.1f拍", beats)
        }
        return rest ? "(\(base))" : base
    }
}
