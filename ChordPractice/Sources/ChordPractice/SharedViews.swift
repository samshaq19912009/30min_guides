import SwiftUI
import AppKit
import ChordCore

/// 音阶练习的控制条（五声音阶、CAGED 共用）
struct ScalePracticeControls: View {
    let isPlaying: Bool
    let toggle: () -> Void
    @Binding var bpm: Double
    @Binding var notesPerBeat: Int
    @Binding var pattern: ScalePattern
    @Binding var metronomeOn: Bool
    let progress: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 20) {
                Button(action: toggle) {
                    Label(isPlaying ? "停止" : "开始练习", systemImage: isPlaying ? "stop.fill" : "play.fill")
                        .frame(width: 100)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)

                VStack(alignment: .leading, spacing: 2) {
                    Text("速度 \(Int(bpm)) BPM").font(.caption)
                    Slider(value: $bpm, in: 40...200, step: 1).frame(width: 170)
                }

                Picker("节奏", selection: $notesPerBeat) {
                    Text("四分音符").tag(1)
                    Text("八分音符").tag(2)
                    Text("三连音").tag(3)
                    Text("十六分音符").tag(4)
                }
                .frame(width: 170)

                Picker("模进", selection: $pattern) {
                    ForEach(ScalePattern.allCases) { Text($0.displayName).tag($0) }
                }
                .frame(width: 250)

                Toggle("节拍器", isOn: $metronomeOn)

                Spacer()

                if let progress {
                    Text(progress).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 8) {
                Text(pattern.formula).font(.caption.monospaced())
                Text("—").foregroundStyle(.secondary)
                Text(pattern.detail).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// 把练习顺序一个个列出来，正在弹的那个高亮；模进按组分开
struct SequenceStrip: View {
    let notes: [FretNote]
    let groupSize: Int?
    let current: Int?
    let label: (FretNote) -> String

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: true) {
                HStack(spacing: 3) {
                    ForEach(Array(notes.enumerated()), id: \.offset) { i, note in
                        let isCurrent = i == current
                        Text(label(note))
                            .font(.caption.monospaced().bold())
                            .frame(minWidth: 24, minHeight: 22)
                            .padding(.horizontal, 2)
                            .foregroundStyle(isCurrent ? Color.white : (note.isRoot ? Color.accentColor : Color.primary))
                            .background(RoundedRectangle(cornerRadius: 5)
                                .fill(isCurrent ? Color.orange : Color(nsColor: .controlBackgroundColor)))
                            .padding(.trailing, endsGroup(i) ? 8 : 0)
                            .id(i)
                    }
                }
                .padding(.vertical, 4)
            }
            .onChange(of: current) { index in
                if let index { withAnimation(.linear(duration: 0.1)) { proxy.scrollTo(index, anchor: .center) } }
            }
        }
    }

    private func endsGroup(_ i: Int) -> Bool {
        guard let groupSize else {
            // 上行 + 下行：在最高音后面分开
            return i == notes.count / 2
        }
        return (i + 1) % groupSize == 0
    }
}

/// 带标题的讲解卡片
struct InfoCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            content()
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
    }
}

/// 每个练习页面的外层容器。
/// 页面宽度跟着窗口走（窗口太窄时内容左右滚动），内容的大小永远不会反过来影响窗口大小——
/// 避免 macOS 上“内容改变窗口最小尺寸 → 窗口改变内容布局”的约束死循环（会导致程序崩溃）。
struct PageContainer<Content: View>: View {
    var minContentWidth: CGFloat = 940
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { geo in
            ScrollView([.vertical, .horizontal]) {
                content()
                    .frame(width: max(geo.size.width, minContentWidth), alignment: .topLeading)
            }
        }
    }
}
