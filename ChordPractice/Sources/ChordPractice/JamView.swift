import SwiftUI
import AppKit
import ChordCore

/// 即兴 Solo：放乐队伴奏，看当前和弦的和弦音在音阶里的位置
struct JamView: View {
    @EnvironmentObject var jam: JamModel
    @EnvironmentObject var chordModel: PracticeModel

    var body: some View {
        let guide = SoloGuide(key: chordModel.key, chords: chordModel.chords)
        PageContainer {
            VStack(alignment: .leading, spacing: 16) {
                progressionControls
                styleGrid
                playControls
                timeline
                Divider()
                scalePicker(guide)
                Picker("", selection: $jam.tab) {
                    ForEach(JamTab.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 420)
                switch jam.tab {
                case .scale:
                    fretboardSection(guide)
                    Divider()
                    targetNotes(guide)
                    practiceTips
                case .licks:
                    LickLibraryView(scale: jam.choice(in: guide).scale)
                case .guide:
                    GuideToneView()
                }
            }
            .padding(20)
        }
        .onChange(of: chordModel.chords) { _ in
            if jam.isPlaying { jam.stop() }
            jam.clearCallResponse()
            jam.selectedChordIndex = 0
        }
    }

    // MARK: 和弦进行（和“和弦进行”页面共用）

    private var progressionControls: some View {
        HStack(spacing: 16) {
            Picker("调", selection: $chordModel.tonicPitchClass) {
                ForEach(0..<12, id: \.self) { pc in
                    Text(MusicKey(tonicPitchClass: pc, mode: chordModel.mode).tonic.display).tag(pc)
                }
            }
            .frame(width: 110)

            Picker("调式", selection: $chordModel.mode) {
                ForEach(KeyMode.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 140)

            Picker("进行", selection: $chordModel.templateID) {
                ForEach(chordModel.templates) { Text($0.name).tag($0.id) }
                Divider()
                Text("🎲 随机生成").tag(ProgressionTemplate.randomID)
            }
            .frame(width: 330)

            Toggle("七和弦", isOn: Binding(get: { chordModel.effectiveSevenths },
                                         set: { chordModel.useSevenths = $0 }))
                .disabled(chordModel.template?.forcesSevenths ?? false)

            Spacer()
            Text("和“和弦进行”页面共用同一个进行")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: 伴奏风格

    private var styleGrid: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("伴奏风格").font(.headline)
            HStack(alignment: .top, spacing: 10) {
                ForEach(BackingStyle.all) { s in
                    let selected = s.id == jam.style.id
                    Button {
                        if jam.isPlaying { jam.stop() }
                        jam.select(s)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(s.name).font(.callout.bold())
                                Spacer()
                                Text("\(s.suggestedBPM) BPM").font(.caption2).foregroundStyle(.secondary)
                            }
                            Text(s.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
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

    // MARK: 播放控制 + 调音台

    private var playControls: some View {
        HStack(spacing: 20) {
            Button {
                jam.togglePlay(chordModel: chordModel)
            } label: {
                Label(jam.isPlaying ? "停止" : "播放伴奏", systemImage: jam.isPlaying ? "stop.fill" : "play.fill")
                    .frame(width: 110)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)

            VStack(alignment: .leading, spacing: 2) {
                Text("速度 \(Int(jam.bpm)) BPM").font(.caption)
                Slider(value: $jam.bpm, in: 50...180, step: 1).frame(width: 160)
            }

            Toggle("预备拍", isOn: $jam.countIn)
                .help("开始前先敲一小节木鱼，给你准备的时间")

            Picker("和弦乐器", selection: $jam.compInstrument) {
                ForEach(CompInstrument.allCases) { Text($0.displayName).tag($0) }
            }
            .frame(width: 170)
            .help("吉他用左下角选的音色；想听清自己的吉他时，换成钢琴或风琴更好分辨")

            Spacer()

            mixer("鼓", value: $jam.drumsVolume)
            mixer("贝斯", value: $jam.bassVolume)
            mixer("和弦", value: $jam.compVolume)
        }
    }

    private func mixer(_ title: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value.wrappedValue == 0 ? "\(title)（静音）" : title).font(.caption)
            Slider(value: value, in: 0...1).frame(width: 90)
        }
    }

    // MARK: 进行时间线

    private var timeline: some View {
        let chords = chordModel.chords
        let current = jam.displayedChordIndex
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(chordModel.key.name).font(.title2.bold())
                if let c = jam.countInBeat {
                    Text("预备… \(c)").font(.title2.bold().monospacedDigit()).foregroundStyle(.orange)
                } else if jam.isPlaying, !chords.isEmpty {
                    let next = chords[(current + 1) % chords.count]
                    Text("下一个 \(next.name)").foregroundStyle(.secondary)
                } else {
                    Text("没播放时，点一个和弦可以看它的和弦音").font(.caption).foregroundStyle(.secondary)
                }
            }
            ScrollView(.horizontal, showsIndicators: true) {
                HStack(spacing: 6) {
                    ForEach(Array(chords.enumerated()), id: \.offset) { i, chord in
                        timelineBox(index: i, chord: chord, isCurrent: i == current)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func timelineBox(index: Int, chord: Chord, isCurrent: Bool) -> some View {
        let beats = max(1, Int((chordModel.length(at: index) * 4).rounded()))
        return VStack(alignment: .leading, spacing: 3) {
            Text(chord.romanNumeral).font(.caption.monospaced())
                .foregroundStyle(isCurrent ? Color.white.opacity(0.85) : Color.accentColor)
            Text(chord.name).font(.title3.bold())
            Text(chord.notes.map(\.display).joined(separator: " "))
                .font(.caption2.monospaced())
                .foregroundStyle(isCurrent ? Color.white.opacity(0.85) : Color.secondary)
            if let v = chordModel.voicing(at: index) {
                Text(v.tabString)
                    .font(.caption2.monospaced())
                    .foregroundStyle(isCurrent ? Color.white : Color.orange)
                    .help("伴奏和试听弹的就是这个按法（6 弦 → 1 弦）")
            }
            HStack(spacing: 4) {
                ForEach(0..<beats, id: \.self) { b in
                    Circle()
                        .fill(isCurrent && jam.isPlaying && jam.countInBeat == nil && b == jam.currentBeat
                              ? Color.white : (isCurrent ? Color.white.opacity(0.35) : Color.secondary.opacity(0.3)))
                        .frame(width: 7, height: 7)
                }
            }
        }
        .foregroundStyle(isCurrent ? Color.white : Color.primary)
        .padding(8)
        .frame(width: max(CGFloat(beats) * 26, 64), alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8)
            .fill(isCurrent ? Color.accentColor : Color(nsColor: .controlBackgroundColor)))
        .contentShape(Rectangle())
        .onTapGesture {
            guard !jam.isPlaying else { return }
            jam.selectedChordIndex = index
            chordModel.play(chordAt: index)
        }
    }

    // MARK: 用什么音阶

    private func scalePicker(_ guide: SoloGuide) -> some View {
        let choice = jam.choice(in: guide)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Text("Solo 用什么音阶").font(.headline)
                Picker("音阶", selection: Binding(get: { choice.id }, set: { jam.scaleChoiceID = $0; jam.clearCallResponse() })) {
                    ForEach(guide.choices) { c in Text(c.title).tag(c.id) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: CGFloat(guide.choices.count) * 170)
                Spacer()
            }
            Text(choice.reason)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 指板

    private func fretboardSection(_ guide: SoloGuide) -> some View {
        let chords = chordModel.chords
        let scale = jam.choice(in: guide).scale
        let index = min(jam.displayedChordIndex, max(chords.count - 1, 0))
        let chord = chords.isEmpty ? nil : chords[index]
        let data = FretData(guide: guide, scale: scale, chord: chord, position: jam.position)
        let voicing = chords.isEmpty ? nil : chordModel.voicing(at: index)
        let played = (chord != nil && voicing != nil) ? guide.voicingNotes(voicing!, chord: chord!) : []

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                if let chord {
                    Text("现在：\(chord.name)").font(.title3.bold())
                    Text("和弦音 " + chord.tones.map { "\($0.note.display)(\($0.shortLabel))" }.joined(separator: " "))
                        .font(.callout.monospaced())
                        .foregroundStyle(.teal)
                }
                Spacer()
                Picker("把位", selection: $jam.position) {
                    Text("整个指板").tag(Int?.none)
                    ForEach(0..<PentatonicScale.positionCount, id: \.self) { p in
                        Text("把位 \(p + 1)").tag(Int?.some(p))
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 420)
                Picker("圆点", selection: $jam.showNoteNames) {
                    Text("音名").tag(true)
                    Text("级数").tag(false)
                }
                .pickerStyle(.segmented)
                .frame(width: 120)
            }
            HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
            FretboardView(backgroundNotes: data.background,
                          notes: data.notes,
                          highlighted: nil,
                          emphasized: data.chordNotes,
                          label: { n in
                              if jam.showNoteNames { return n.degree.note.display }
                              return n.degree.label
                          },
                          onTap: { ChordPlayer.shared.pluck($0.midi) },
                          fill: { n in
                              if data.chordNotes.contains(n) { return n.isRoot ? .accentColor : .teal }
                              if n.degree.isBlue { return .purple }
                              return Color.primary.opacity(0.45)
                          },
                          played: played)
                .frame(height: 230)
            HStack(spacing: 16) {
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 3).strokeBorder(Color.orange, lineWidth: 2).frame(width: 11, height: 11)
                    Text("橙框 = 点和弦 / 伴奏时弹的按法")
                }
                dot(.accentColor, "当前和弦的根音（R）")
                dot(.teal, "当前和弦的 3、5、7 音 —— 停在这里最好听")
                dot(Color.primary.opacity(0.45), "音阶里的其他音 —— 经过音")
                if scale.includeBlueNote { dot(.purple, "蓝调音") }
                Text("级数：青 / 蓝圆点相对当前和弦，灰圆点相对 \(scale.tonic.display)")
                Text("点指板可以试听")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            }
            if let chord, let voicing {
                voicingPanel(chord: chord, voicing: voicing, index: index)
            }
            }
        }
    }

    /// 点和弦时（以及伴奏里）弹的到底是哪个按法
    private func voicingPanel(chord: Chord, voicing: GuitarVoicing, index: Int) -> some View {
        let count = chordModel.voicings(at: index).count
        return VStack(alignment: .leading, spacing: 6) {
            Text("\(chord.name) 弹的是这个按法").font(.headline)
            Text(voicing.label).font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 10) {
                ChordDiagramView(voicing: voicing, rootPitchClass: chord.root.pitchClass,
                                 toneLabels: Dictionary(chord.tones.map { ($0.note.pitchClass, $0.shortLabel) },
                                                        uniquingKeysWith: { a, _ in a }))
                    .frame(width: 100, height: 128)
                VStack(alignment: .leading, spacing: 2) {
                    Text(voicing.tabString).font(.callout.monospaced().bold())
                    if let f = voicing.fingerString {
                        Text("指法 \(f)").font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                    ForEach(voicing.details(for: chord).filter { $0.fret != nil }, id: \.stringNumber) { d in
                        Text(d.sentence).font(.caption)
                    }
                }
            }
            HStack {
                Button {
                    chordModel.play(chordAt: index)
                } label: {
                    Label("试听", systemImage: "speaker.wave.2.fill")
                }
                if count > 1 {
                    Button("换一种按法 ›") { chordModel.cycleVoicing(at: index) }
                        .disabled(jam.isPlaying)
                        .help("和“和弦进行”页面共用；伴奏下次播放时用新按法")
                }
            }
            .controlSize(.small)
        }
        .padding(10)
        .frame(width: 260, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
    }

    private func dot(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(text)
        }
    }

    // MARK: 每个和弦的目标音

    private func targetNotes(_ guide: SoloGuide) -> some View {
        let scale = jam.choice(in: guide).scale
        var seen = Set<String>()
        let unique = guide.chords.filter { seen.insert($0.name).inserted }
        return InfoCard(title: "每个和弦瞄准哪些音（用 \(scale.name)）") {
            ForEach(unique, id: \.name) { chord in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(chord.name)
                        .font(.headline)
                        .frame(width: 70, alignment: .leading)
                    Text(guide.tip(for: chord, scale: scale))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var practiceTips: some View {
        InfoCard(title: "怎么跟着和弦进行练 Solo") {
            Text("1. 先只听：放伴奏，跟着哼出每个和弦的根音，感觉每个和弦有多长、什么时候换。每次循环回到开头会有一声镲。")
            Text("2. 只弹根音：每个和弦的第一拍，弹指板上蓝色的 R。能跟上换和弦，后面就都好办了。")
            Text("3. 只弹和弦音：在一个把位里，用青色和蓝色的圆点（R 3 5 7）弹每个和弦的分解和弦；换和弦时找离手指最近的那个和弦音，不要跳把位。")
            Text("4. 用音阶自由弹，但每一句的最后一个音停在青色圆点上，尤其是三音。灰色的音是“路过”的音，青色的音是“停下来”的音——这就是 solo 听起来“跟着和弦走”的秘诀。")
            Text("5. 问答句：两小节弹一句，下两小节休息、听伴奏，像在和乐队对话。一句里只用 3～4 个音也完全可以，节奏和停顿比音多更重要。")
            Text("6. 慢慢来：先用 60～70 BPM；一个把位熟了再换下一个把位，最后试着在两个相邻把位之间连起来弹。")
        }
    }
}

/// 指板上要画的音：音阶音 + 当前和弦的和弦音（和弦音的标签相对和弦）
private struct FretData {
    let notes: [FretNote]
    let background: [FretNote]
    let chordNotes: Set<FretNote>

    init(guide: SoloGuide, scale: PentatonicScale, chord: Chord?, position: Int?) {
        let region = position.map { scale.position($0) } ?? scale.allNotes
        let range = position.map { scale.fretRange(ofPosition: $0) } ?? 0...PentatonicScale.maxFret
        let chordTones = chord.map { guide.chordTonesOnNeck($0) } ?? []
        var chordAt: [Int: FretNote] = [:]
        for n in chordTones { chordAt[n.stringIndex * 100 + n.fret] = n }

        var notes = region.map { chordAt[$0.stringIndex * 100 + $0.fret] ?? $0 }
        // 不在音阶里的和弦音（例如大调里 V 和弦的三音），在这个范围里也标出来
        let scalePCs = Set(scale.degrees.map(\.note.pitchClass))
        notes += chordTones.filter { range.contains($0.fret) && !scalePCs.contains($0.midi % 12) }
        self.notes = notes
        self.chordNotes = Set(notes.filter { chordAt[$0.stringIndex * 100 + $0.fret] == $0 })
        self.background = position == nil ? [] : scale.allNotes
    }
}
