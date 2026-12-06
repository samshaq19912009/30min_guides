import SwiftUI
import AppKit
import ChordCore

/// 乐句库：当前音阶能用的乐句，带六线谱、试听和问答模式
struct LickLibraryView: View {
    @EnvironmentObject var jam: JamModel
    @EnvironmentObject var chordModel: PracticeModel
    let scale: PentatonicScale

    var body: some View {
        let licks = Lick.licks(for: scale.type)
        let selected = licks.first { $0.id == jam.selectedLickID } ?? licks.first
        VStack(alignment: .leading, spacing: 14) {
            Text("下面的乐句都已经移到 \(scale.tonic.display) 调，用 \(scale.tonic.display) \(scale.type.displayName)（标“蓝调音”的会用到布鲁斯音阶的那个音）。先跟着示范弹会，再改它的节奏和结尾音，变成你自己的句子。")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let selected {
                lickFretboard(selected)
            }

            ForEach(licks) { lick in
                LickCard(lick: lick, notes: lick.placed(tonicPitchClass: scale.tonic.pitchClass),
                         isSelected: lick.id == selected?.id)
            }

            InfoCard(title: "怎么练乐句") {
                Text("1. 不开伴奏，点“试听”听几遍，再对着六线谱慢慢弹，注意推弦要推到准确的音高。")
                Text("2. 打开伴奏点“试听”：示范会从下一小节的第一拍开始，听它和伴奏怎么配合。")
                Text("3. 打开“问答模式”：每 4 小节，前 2 小节示范弹这句，后 2 小节你来接——先原样模仿，再试着回答一句不一样的。")
                Text("4. 改编：节奏不变换几个音；或者音不变换节奏；或者把最后一个音换成当前和弦的和弦音（看“音阶与目标音”标签）。")
                Text("5. 每次只练一两句，练熟了在即兴里自然地用出来，比背很多句更有用。")
            }
        }
    }

    private func lickFretboard(_ lick: Lick) -> some View {
        let notes = lick.placed(tonicPitchClass: scale.tonic.pitchClass)
        let fretNotes = notes.compactMap(\.note)
        var seen = Set<FretNote>()
        let unique = fretNotes.filter { seen.insert($0).inserted }
        let current: FretNote? = jam.playingLickID == lick.id ? jam.lickStep.flatMap { notes[$0].note } : nil
        let blues = PentatonicScale(tonicPitchClass: scale.tonic.pitchClass, type: scale.type, includeBlueNote: lick.usesBlueNote)

        return VStack(alignment: .leading, spacing: 6) {
            Text("指板上的「\(lick.name)」").font(.headline)
            FretboardView(backgroundNotes: blues.allNotes,
                          notes: unique,
                          highlighted: current,
                          label: { $0.degree.label == "1" ? "R" : $0.degree.label },
                          onTap: { ChordPlayer.shared.pluck($0.midi) })
                .frame(height: 210)
            HStack(spacing: 16) {
                Text("实心圆 = 这句用到的音，橙圈 = 正在弹的音，空心圆 = 音阶里的其他音")
                Text("级数相对 \(scale.tonic.display)：R = 根音")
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

    var body: some View {
        let playing = jam.playingLickID == lick.id
        let isCall = jam.callLickID == lick.id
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
                    jam.toggleCallResponse(lick, notes: notes, chordModel: chordModel)
                } label: {
                    Label(isCall ? "问答模式：开" : "问答模式", systemImage: "bubble.left.and.bubble.right")
                }
                .tint(isCall ? .orange : nil)
                .buttonStyle(.bordered)
                .help("伴奏时每 4 小节：前 2 小节示范这句，后 2 小节你来接")
            }
            Text(lick.detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView(.horizontal, showsIndicators: false) {
                TabStaff(notes: notes, current: playing ? jam.lickStep : nil)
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
                let width = max(n.tabText.count, 1) + 2
                let lines = (1...6).map { string -> String in
                    if let note = n.note, note.stringNumber == string {
                        return "-" + n.tabText + String(repeating: "-", count: width - n.tabText.count - 1)
                    }
                    return String(repeating: "-", count: width)
                }
                column(lines: lines, label: n.label, rhythm: Self.rhythm(n.beats, rest: n.isRest),
                       highlighted: i == current)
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
        case 0.5: base = "♪"
        case 1: base = "♩"
        case 1.5: base = "♩."
        case 2: base = "𝅗𝅥"
        case 4: base = "𝅝"
        default: base = beats == beats.rounded() ? "\(Int(beats))拍" : String(format: "%.1f拍", beats)
        }
        return rest ? "(\(base))" : base
    }
}
