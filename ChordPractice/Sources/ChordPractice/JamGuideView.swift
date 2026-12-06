import SwiftUI
import AppKit
import ChordCore

/// 引导音线：每个和弦的三音 / 七音，用最小的移动连起来
struct GuideToneView: View {
    @EnvironmentObject var jam: JamModel
    @EnvironmentObject var chordModel: PracticeModel

    var body: some View {
        let chords = chordModel.chords
        let lines = GuideTones.lines(for: chords)
        let hasSevenths = chords.contains { $0.tones.count > 3 }
        VStack(alignment: .leading, spacing: 14) {
            InfoCard(title: "什么是引导音线") {
                Text("决定一个和弦“听起来是什么”的，是它的三音（大还是小）和七音；根音和五音反而没那么重要\(hasSevenths ? "" : "（这里是三和弦，没有七音，就用三音和五音）")。")
                Text("把每个和弦的这两个音找出来，再挑离上一个音最近的那个，连成一条线：相邻和弦之间往往只差一个半音或全音，甚至不用动。沿着这条线弹，哪怕一个和弦只弹一个音，听的人也能清楚地听到和弦在变。")
            }

            if lines.count == 2 {
                HStack(spacing: 14) {
                    Picker("", selection: $jam.guideLineIndex) {
                        Text("线 A：从三音开始").tag(0)
                        Text("线 B：从\(hasSevenths ? "七" : "五")音开始").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 320)
                    Toggle("播放伴奏时用吉他弹这条线", isOn: $jam.playGuideLine)
                    Spacer()
                    Text("一共移动 \(lines[jam.guideLineIndex].totalMotion) 个半音")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                let line = lines[min(jam.guideLineIndex, 1)]
                let other = lines[jam.guideLineIndex == 0 ? 1 : 0]
                lineStrip(line)
                guideFretboard(line: line, other: other)
            }

            InfoCard(title: "怎么练引导音线") {
                Text("1. 放伴奏，打开“用吉他弹这条线”，先听：每换一个和弦，线上的音只挪一点点。")
                Text("2. 关掉吉他示范，自己在每个和弦的第一拍弹线上的那个音，拖满整个和弦。")
                Text("3. 两条线都会了以后，每个和弦弹两个音：先弹线 A 的音，再弹线 B 的音（或者反过来）。")
                Text("4. 用音阶即兴，但规定每个和弦的第一拍必须落在线上的音——中间怎么走都行。这就是 solo“跟着和弦走”的骨架。")
                Text("5. 换一个把位：同样的音在指板上还有别的位置，在“音阶与目标音”里换把位再找一遍。")
            }
        }
    }

    private func lineStrip(_ line: GuideToneLine) -> some View {
        let current = jam.isPlaying ? jam.currentChordIndex : nil
        return ScrollView(.horizontal, showsIndicators: true) {
            HStack(spacing: 4) {
                ForEach(Array(line.notes.enumerated()), id: \.offset) { i, g in
                    if let m = g.motion {
                        Text(GuideTones.describe(motion: m))
                            .font(.caption2)
                            .foregroundStyle(m == 0 ? Color.green : (abs(m) <= 2 ? Color.secondary : Color.orange))
                            .frame(width: 44)
                    }
                    let isCurrent = i == current
                    VStack(spacing: 3) {
                        Text(g.chord.name).font(.headline)
                        Text(g.tone.note.display).font(.title2.bold())
                        Text(g.tone.role + "（\(g.tone.shortLabel)）").font(.caption)
                        Text("\(g.note.stringNumber)弦 \(g.note.fret)品").font(.caption2.monospaced())
                            .foregroundStyle(isCurrent ? Color.white.opacity(0.85) : Color.secondary)
                    }
                    .foregroundStyle(isCurrent ? Color.white : Color.primary)
                    .padding(8)
                    .frame(minWidth: 72)
                    .background(RoundedRectangle(cornerRadius: 8)
                        .fill(isCurrent ? Color.accentColor : Color(nsColor: .controlBackgroundColor)))
                    .contentShape(Rectangle())
                    .onTapGesture { ChordPlayer.shared.pluck(g.midi, duration: 1.2) }
                }
                Text("回到开头 " + GuideTones.describe(motion: line.loopMotion))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 6)
            }
            .padding(.vertical, 4)
        }
    }

    private func guideFretboard(line: GuideToneLine, other: GuideToneLine) -> some View {
        let currentIndex = jam.isPlaying ? jam.currentChordIndex : nil
        var seen = Set<FretNote>()
        let notes = line.notes.map(\.note).filter { seen.insert($0).inserted }
        let current = currentIndex.flatMap { i in line.notes.first { $0.chordIndex == i }?.note }
        return VStack(alignment: .leading, spacing: 6) {
            FretboardView(backgroundNotes: other.notes.map(\.note),
                          notes: notes,
                          highlighted: current,
                          label: { $0.degree.note.display },
                          onTap: { ChordPlayer.shared.pluck($0.midi, duration: 1.2) },
                          fill: { _ in .teal })
                .frame(height: 200)
            Text("青色 = 这条线上的音（按顺序从左到右的和弦依次弹），空心圆 = 另一条线，橙圈 = 伴奏正在弹的和弦对应的音。点圆点或上面的方块可以试听。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
