import SwiftUI
import AppKit
import ChordCore

struct CagedView: View {
    @EnvironmentObject var model: CagedModel

    var body: some View {
        PageContainer {
            VStack(alignment: .leading, spacing: 16) {
                controls
                header
                shapePicker
                FretboardView(backgroundNotes: model.showWholeNeck ? model.system.allScaleNotes : [],
                              notes: model.focusNotes,
                              highlighted: model.highlighted,
                              emphasized: model.emphasizedNotes,
                              label: { model.label(for: $0) },
                              onTap: { model.play($0) })
                    .frame(height: 230)
                legend
                if let shape = model.shape {
                    HStack(alignment: .top, spacing: 20) {
                        chordBox(shape)
                        VStack(alignment: .leading, spacing: 10) {
                            ScalePracticeControls(
                                isPlaying: model.isPlaying,
                                toggle: { model.togglePlay() },
                                bpm: $model.bpm,
                                notesPerBeat: $model.notesPerBeat,
                                pattern: $model.pattern,
                                metronomeOn: $model.metronomeOn,
                                progress: model.isPlaying ? model.currentStep.map { "第 \($0 + 1) / \(model.sequence.count) 个音" } : nil)
                            SequenceStrip(notes: model.sequence, groupSize: model.pattern.groupSize,
                                          current: model.currentStep, label: { model.label(for: $0) })
                        }
                    }
                }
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
                ForEach(0..<12, id: \.self) { pc in Text("\(model.tonicName(for: pc)) 大调").tag(pc) }
            }
            .frame(width: 140)

            Picker("显示", selection: $model.display) {
                ForEach(CagedDisplay.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 280)
            .disabled(model.shape == nil)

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
        let degrees = model.system.scaleDegrees
        return HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text("\(model.system.tonic.display) 大调音阶").font(.title2.bold())
            Text(degrees.map(\.note.display).joined(separator: "  ")).font(.title3.monospaced())
            Text("主和弦 \(model.system.tonic.display)：" + model.system.chordDegrees.map(\.note.display).joined(separator: " "))
                .font(.title3)
                .foregroundStyle(.secondary)
        }
    }

    private var shapePicker: some View {
        let order = model.system.shapesUpTheNeck
        return HStack(spacing: 12) {
            Picker("指型", selection: $model.shape) {
                Text("全部五个").tag(CagedShape?.none)
                ForEach(order) { shape in
                    Text(shape.name).tag(CagedShape?.some(shape))
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 520)
            if let shape = model.shape {
                let range = model.system.window(shape)
                Text("第 \(range.lowerBound)–\(range.upperBound) 品").font(.callout.monospaced()).foregroundStyle(.secondary)
            }
            Spacer()
            Text("从左到右 = 沿指板从低品到高品").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var legend: some View {
        HStack(spacing: 16) {
            dot(Color.accentColor, "根音（R）")
            if model.shape != nil && model.display == .both { dot(.teal, "和弦音（3、5）") }
            dot(Color.primary.opacity(0.8), model.shape == nil ? "五个和弦形状" : (model.display == .chord ? "和弦音" : "音阶音"))
            if model.showWholeNeck {
                HStack(spacing: 4) {
                    Circle().strokeBorder(Color.primary.opacity(0.3), lineWidth: 1.2).frame(width: 10, height: 10)
                    Text("其他位置的音阶音")
                }
            }
            Text("点指板上的音可以试听")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func dot(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(text)
        }
    }

    private func chordBox(_ shape: CagedShape) -> some View {
        let voicing = model.system.chordVoicing(shape)
        return VStack(spacing: 6) {
            Text("\(model.system.tonic.display) · \(shape.name)").font(.headline)
            ChordDiagramView(voicing: voicing, rootPitchClass: model.system.tonic.pitchClass)
                .frame(width: 110, height: 140)
            Text(voicing.tabString).font(.caption.monospaced())
            Button {
                model.playChord()
            } label: {
                Label("弹和弦", systemImage: "speaker.wave.2.fill")
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
    }

    // MARK: 讲解

    private var explanation: some View {
        let sys = model.system
        let tonic = sys.tonic.display
        let order = sys.shapesUpTheNeck
        return VStack(alignment: .leading, spacing: 14) {
            InfoCard(title: "什么是 CAGED") {
                Text("C、A、G、E、D 是五个开放大三和弦。把它们的形状平移到指板上，就能在任何调里找到同一个和弦的五种按法；五个形状像拼图一样首尾相接，按 C → A → G → E → D → C 的顺序铺满整条指板。")
                Text("每个和弦形状周围都“包着”一个大调音阶指型。记住五个和弦形状，就等于记住了整条指板上的大调音阶：独奏时围绕和弦音走，旋律最稳。")
                Text("\(tonic) 大调沿着指板从低到高依次是：" + order.map(\.name).joined(separator: " → ") + "。选“全部五个”可以看它们怎么连起来。")
            }

            if let shape = model.shape {
                let frets = sys.chordFrets(shape)
                let rootFret = frets[shape.rootString]!
                let range = sys.window(shape)
                let pattern = sys.scalePattern(shape)
                let perString = (0..<6).reversed().map { s in pattern.filter { $0.stringIndex == s }.count }
                InfoCard(title: "\(tonic) 大调的 \(shape.name)") {
                    Text("就是开放 \(shape.rawValue) 和弦（\(shape.openChordTab)）的形状，平移到根音 \(tonic) 的位置：根音在 \(shape.rootStringNumber) 弦第 \(rootFret) 品。\(shape.tip)")
                    Text("和弦按法：\(sys.chordVoicing(shape).tabString)（6 弦 → 1 弦）。")
                    Text("周围的大调音阶指型在第 \(range.lowerBound)–\(range.upperBound) 品，1 弦到 6 弦每根弦依次是 \(perString.map(String.init).joined(separator: "、")) 个音。一指一品，“圆点显示”切到“指法”可以看每个音用哪根手指。")
                    Text("往高品走，下一个是 \(shape.next.name)：它和 \(shape.name) 共用边界上的几个和弦音，两个指型就是这样接起来的。")
                }
            }

            InfoCard(title: "练习建议") {
                Text("1. 先只看“只看和弦”，在一个调里把五个形状从低到高依次按一遍，边按边说出根音在哪根弦。")
                Text("2. 选一个形状，切到“和弦 + 音阶”，先弹和弦，再用 60 BPM 弹音阶“上行 + 下行”，注意青色的和弦音。")
                Text("3. 熟了以后换成三音模进、四音模进，再换到下一个形状；最后试着在两个相邻形状之间来回连着弹。")
                Text("4. 换一个调：五个形状的顺序不变，只是整体平移。")
            }
        }
    }
}
