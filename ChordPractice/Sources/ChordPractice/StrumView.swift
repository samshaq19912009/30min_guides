import SwiftUI
import AppKit
import ChordCore

struct StrumView: View {
    @EnvironmentObject var model: StrumModel
    @EnvironmentObject var chordModel: PracticeModel

    var body: some View {
        PageContainer {
            VStack(alignment: .leading, spacing: 18) {
                patternGrid
                Divider()
                patternDisplay
                controls
                Divider()
                explanation
            }
            .padding(20)
        }
    }

    // MARK: 选节奏型

    private var patternGrid: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("节奏型").font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 10)], spacing: 10) {
                ForEach(StrumPattern.all) { p in
                    let selected = p.id == model.pattern.id
                    Button {
                        model.select(p)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(p.name).font(.callout.bold()).lineLimit(1)
                                Spacer()
                                Text(p.style).font(.caption2).foregroundStyle(.secondary)
                            }
                            Text(p.notation)
                                .font(.system(.title3, design: .monospaced))
                            Text("\(p.beatsPerBar)/4 · \(p.subdivision == 4 ? "十六分" : "八分")音符\(p.swingByDefault ? " · 摇摆" : "") · \(p.suggestedBPM) BPM")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10)
                            .fill(selected ? Color.accentColor.opacity(0.18) : Color(nsColor: .controlBackgroundColor)))
                        .overlay(RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.2), lineWidth: selected ? 2 : 1))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: 大的节奏型显示

    private var patternDisplay: some View {
        let p = model.pattern
        let labels = p.countLabels
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(p.name).font(.title2.bold())
                Text(p.style).foregroundStyle(.secondary)
            }
            HStack(spacing: 0) {
                ForEach(Array(p.strokes.enumerated()), id: \.offset) { i, stroke in
                    slotView(stroke, index: i, label: labels[i], isCurrent: model.currentSlot == i && model.isPlaying)
                        .padding(.trailing, (i + 1) % p.subdivision == 0 && i < p.strokes.count - 1 ? 14 : 2)
                }
            }
            Text("↓ 下扫　↑ 上扫　X 切音　灰色箭头 = 空扫（手照样摆动，但不碰弦）　粗箭头 = 重音")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func slotView(_ stroke: Stroke, index: Int, label: String, isCurrent: Bool) -> some View {
        let downbeat = index % 2 == 0
        let isBeat = index % model.pattern.subdivision == 0
        return VStack(spacing: 6) {
            Group {
                switch stroke {
                case .down, .up:
                    Image(systemName: downbeat ? "arrow.down" : "arrow.up")
                        .font(.system(size: stroke.isAccent ? 34 : 28, weight: stroke.isAccent ? .heavy : .medium))
                case .mute:
                    Image(systemName: "xmark")
                        .font(.system(size: 24, weight: .bold))
                case .miss:
                    Image(systemName: downbeat ? "arrow.down" : "arrow.up")
                        .font(.system(size: 22, weight: .light))
                        .opacity(0.18)
                }
            }
            .frame(width: 44, height: 50)
            Text(label)
                .font(.system(size: 14, weight: isBeat ? .bold : .regular, design: .rounded))
                .foregroundStyle(isBeat ? Color.primary : Color.secondary)
        }
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(isCurrent ? Color.orange.opacity(0.35) : Color.clear))
    }

    // MARK: 控制

    private var controls: some View {
        let chords = chordModel.chords
        let index = min(model.currentChordIndex, max(chords.count - 1, 0))
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 20) {
                Button {
                    model.togglePlay(chordModel: chordModel)
                } label: {
                    Label(model.isPlaying ? "停止" : "开始练习", systemImage: model.isPlaying ? "stop.fill" : "play.fill")
                        .frame(width: 100)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)

                VStack(alignment: .leading, spacing: 2) {
                    Text("速度 \(Int(model.bpm)) BPM").font(.caption)
                    Slider(value: $model.bpm, in: 40...180, step: 1).frame(width: 180)
                }

                Toggle("摇摆（Shuffle）", isOn: $model.swing)
                Toggle("节拍器", isOn: $model.metronomeOn)
                Toggle("跟随和弦进行", isOn: $model.followProgression)
                    .disabled(model.isPlaying)
                    .help("开：按“和弦进行”页面的进行，每小节换一个和弦；关：一直弹第一个和弦")
                Spacer()
            }

            if !chords.isEmpty {
                HStack(alignment: .center, spacing: 16) {
                    if let v = chordModel.voicing(at: model.followProgression ? index : 0) {
                        ChordDiagramView(voicing: v, rootPitchClass: chords[model.followProgression ? index : 0].root.pitchClass)
                            .frame(width: 80, height: 100)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(model.followProgression ? "和弦进行（来自“和弦进行”页面）：" : "只弹一个和弦：")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            ForEach(Array((model.followProgression ? chords : Array(chords.prefix(1))).enumerated()), id: \.offset) { i, chord in
                                Text(chord.name)
                                    .font(.title3.bold())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(RoundedRectangle(cornerRadius: 6)
                                        .fill(model.isPlaying && i == index ? Color.orange.opacity(0.35) : Color.clear))
                            }
                        }
                        Text("想换和弦？去“和弦进行”页面选调、选进行和按法，这里会自动跟上。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: 讲解

    private var explanation: some View {
        let p = model.pattern
        return VStack(alignment: .leading, spacing: 14) {
            InfoCard(title: "这个节奏型") {
                Text(p.detail)
                Text("读法：" + zip(p.countLabels, p.strokes).map { label, s in "\(label)\(s == .miss ? "(空)" : s.symbol)" }.joined(separator: " "))
                    .font(.callout.monospaced())
            }
            InfoCard(title: "扫弦的“钟摆”原则") {
                Text("右手像钟摆一样一直上下摆动，速度均匀：正拍（1、2、3、4）向下，反拍（&）向上\(p.subdivision == 4 ? "；十六分音符时每拍摆两次（1 e & a = 下 上 下 上）" : "")。")
                Text("节奏型只是决定哪几下真正碰到琴弦，其余的“空扫”手照样摆、只是不碰弦。这样无论多复杂的节奏，手的动作都不会乱。")
                Text("换和弦时也不要停手：宁可最后一下扫空弦，也要保持节奏连贯。")
            }
            InfoCard(title: "练习建议") {
                Text("1. 先把速度降到 60 BPM，只扫一个和弦，打开节拍器，嘴里数“1 & 2 & 3 & 4 &”。")
                Text("2. 稳定以后打开“跟随和弦进行”，每小节换一个和弦；换不过来就先把速度再降一点。")
                Text("3. 重音（粗箭头）扫得重一点，其余轻一点，节奏才有律动。")
                Text("4. 试试同一个进行配不同节奏型，听听风格怎么变：民谣、切音、反拍、Shuffle……")
            }
        }
    }
}
