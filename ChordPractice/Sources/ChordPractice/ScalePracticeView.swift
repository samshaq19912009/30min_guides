import SwiftUI
import AppKit
import ChordCore

struct ScalePracticeView: View {
    @EnvironmentObject var model: ScaleModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                controls
                header
                positionPicker
                FretboardView(backgroundNotes: model.showWholeNeck ? model.scale.allNotes : [],
                              notes: model.positionNotes,
                              highlighted: model.highlighted,
                              label: { model.label(for: $0) },
                              onTap: { model.play($0) })
                    .frame(height: 230)
                legend
                practiceBar
                Divider()
                explanation
            }
            .padding(20)
        }
    }

    // MARK: 设置

    private var controls: some View {
        HStack(spacing: 16) {
            Picker("调", selection: $model.tonicPitchClass) {
                ForEach(0..<12, id: \.self) { pc in Text(model.tonicName(for: pc)).tag(pc) }
            }
            .frame(width: 110)

            Picker("音阶", selection: $model.type) {
                ForEach(PentatonicType.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 180)

            Toggle("加蓝调音（布鲁斯音阶）", isOn: $model.includeBlueNote)

            Spacer()

            Picker("圆点显示", selection: $model.labelMode) {
                ForEach(NoteLabelMode.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 230)

            Toggle("显示整个指板", isOn: $model.showWholeNeck)
        }
    }

    private var header: some View {
        let degrees = model.scale.degrees
        return HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(model.scale.name).font(.title2.bold())
            Text(degrees.map(\.note.display).joined(separator: "  "))
                .font(.title3.monospaced())
            Text(degrees.map(\.label).joined(separator: "  "))
                .font(.title3.monospaced())
                .foregroundStyle(.secondary)
        }
    }

    private var positionPicker: some View {
        let range = model.scale.fretRange(ofPosition: model.position)
        return HStack(spacing: 12) {
            Picker("把位", selection: $model.position) {
                ForEach(0..<PentatonicScale.positionCount, id: \.self) { Text("第\($0 + 1)把位").tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 420)
            Text("第 \(range.lowerBound)–\(range.upperBound) 品")
                .font(.callout.monospaced())
                .foregroundStyle(.secondary)
            Spacer()
            Text("点指板上任意一个音可以试听")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var legend: some View {
        HStack(spacing: 16) {
            legendDot(Color.accentColor, "根音（R）")
            legendDot(Color.primary.opacity(0.8), "当前把位的音")
            if model.includeBlueNote { legendDot(.purple, "蓝调音") }
            if model.showWholeNeck {
                HStack(spacing: 4) {
                    Circle().strokeBorder(Color.primary.opacity(0.3), lineWidth: 1.2).frame(width: 10, height: 10)
                    Text("其他把位的音")
                }
            }
            HStack(spacing: 4) {
                Circle().strokeBorder(Color.orange, lineWidth: 2).frame(width: 12, height: 12)
                Text("正在弹的音")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func legendDot(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(text)
        }
    }

    // MARK: 练习

    private var practiceBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 20) {
                Button {
                    model.togglePlay()
                } label: {
                    Label(model.isPlaying ? "停止" : "开始练习",
                          systemImage: model.isPlaying ? "stop.fill" : "play.fill")
                        .frame(width: 100)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)

                VStack(alignment: .leading, spacing: 2) {
                    Text("速度 \(Int(model.bpm)) BPM").font(.caption)
                    Slider(value: $model.bpm, in: 40...200, step: 1).frame(width: 180)
                }

                Picker("节奏", selection: $model.notesPerBeat) {
                    Text("四分音符").tag(1)
                    Text("八分音符").tag(2)
                    Text("三连音").tag(3)
                    Text("十六分音符").tag(4)
                }
                .frame(width: 170)

                Picker("练法", selection: $model.pattern) {
                    ForEach(ScalePattern.allCases) { Text($0.displayName).tag($0) }
                }
                .frame(width: 180)

                Toggle("节拍器", isOn: $model.metronomeOn)

                Spacer()

                if model.isPlaying, let step = model.currentStep {
                    Text("第 \(step + 1) / \(model.sequence.count) 个音")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            Text(model.pattern.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: 讲解

    private var explanation: some View {
        let scale = model.scale
        let relative = scale.relative
        let notes = model.positionNotes
        let range = scale.fretRange(ofPosition: model.position)
        let first = notes.first!
        let lowFinger = max(range.lowerBound, 1)

        return VStack(alignment: .leading, spacing: 14) {
            section("这个音阶") {
                Text(scale.type.character)
                Text("组成音：" + scale.degrees.map { "\($0.note.display)（\($0.label)）" }.joined(separator: "、"))
                if scale.includeBlueNote {
                    Text(scale.type == .minor
                         ? "加上 ♭5 就是小调布鲁斯音阶。♭5 是经过音，一般从 4 或 5 滑过去、不要停留，一弹就有浓浓的布鲁斯味。"
                         : "加上 ♭3 就是大调布鲁斯音阶。♭3 常常推弦或击弦到 3，乡村和布鲁斯摇滚里很常见。")
                }
                Text("和 \(relative.name) 是同一组音（关系\(scale.type == .minor ? "大调" : "小调")）："
                     + "指板上的位置完全一样，只是把 \(relative.tonic.display) 当作主音。")
            }

            section("第\(model.position + 1)把位怎么按") {
                Text("从 6 弦第 \(first.fret) 品的 \(first.degree.note.display)（\(first.degree.label == "1" ? "根音" : first.degree.label)）开始，覆盖第 \(range.lowerBound)–\(range.upperBound) 品，每根弦弹两个音"
                     + (scale.includeBlueNote ? "（加蓝调音的弦是三个音）" : "") + "。")
                Text(range.lowerBound == 0
                     ? "这是开放把位，用到空弦（○），其余的音一指一品。"
                     : "一指一品：食指负责第 \(lowFinger) 品，中指第 \(lowFinger + 1) 品，无名指第 \(lowFinger + 2) 品，小指第 \(lowFinger + 3) 品。把“圆点显示”切到“指法”可以看每个音用哪根手指。")
                let roots = notes.filter(\.isRoot).map { "\($0.stringNumber)弦第\($0.fret)品" }
                Text("这个把位里的根音 \(scale.tonic.display)：\(roots.joined(separator: "、"))。独奏时乐句落在根音上，听起来最“稳”。")
            }

            section("练习建议") {
                Text("1. 先用 60 BPM、四分音符弹“上行 + 下行”，边弹边念出级数，直到不看图也能弹。")
                Text("2. 每个把位熟了以后，打开“显示整个指板”，看相邻把位是怎么首尾相接的：每个把位 6 弦上的第二个音，就是下一个把位的起点。")
                Text("3. 换成“三音一组”“四音一组”，再逐步加到八分音符、十六分音符。")
                Text("4. 回到“和弦进行”页面放一段 \(scale.tonic.display) 调的布鲁斯或流行进行，用这个音阶即兴。")
            }
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
    }
}
