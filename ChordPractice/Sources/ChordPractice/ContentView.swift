import SwiftUI
import AppKit
import ChordCore

struct ContentView: View {
    @EnvironmentObject private var model: PracticeModel

    var body: some View {
        PageContainer {
            page
        }
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 16) {
            ControlBar()
            Text(model.descriptionText)
                .font(.callout)
                .foregroundStyle(.secondary)

            ProgressionStrip()

            PracticeBar()

            CurrentChordFretboard()

            Divider()

            DiatonicRow()
        }
        .padding(20)
    }
}

// MARK: - 顶部设置

private struct ControlBar: View {
    @EnvironmentObject private var model: PracticeModel

    var body: some View {
        HStack(spacing: 16) {
            Picker("调", selection: $model.tonicPitchClass) {
                ForEach(0..<12, id: \.self) { pc in
                    Text(MusicKey(tonicPitchClass: pc, mode: model.mode).tonic.display).tag(pc)
                }
            }
            .frame(width: 110)

            Picker("调式", selection: $model.mode) {
                ForEach(KeyMode.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 140)

            Picker("进行", selection: $model.templateID) {
                ForEach(model.templates) { Text($0.name).tag($0.id) }
                Divider()
                Text("🎲 随机生成").tag(ProgressionTemplate.randomID)
            }
            .frame(width: 330)

            if model.isRandom {
                Picker("长度", selection: $model.randomLength) {
                    Text("4 个").tag(4)
                    Text("8 个").tag(8)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 100)
            }

            Toggle("七和弦", isOn: Binding(get: { model.effectiveSevenths },
                                         set: { model.useSevenths = $0 }))
                .disabled(model.template?.forcesSevenths ?? false)

            Spacer()

            Button {
                model.regenerate()
            } label: {
                Label(model.isRandom ? "换一个" : "重置", systemImage: "arrow.clockwise")
            }
            .help("⌘R")
        }
    }
}

// MARK: - 和弦进行

private struct ProgressionStrip: View {
    @EnvironmentObject private var model: PracticeModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(model.key.name).font(.title2.bold())
                Text(model.chords.map(\.name).joined(separator: " – "))
                    .font(.title3.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .lineLimit(1)
                Spacer()
                Picker("按法", selection: $model.voicingStyle) {
                    ForEach(VoicingStyle.allCases) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: 260)
                .help("可移动：只用横按 / 封闭指型，不用空弦，并自动挑离上一个和弦最近的把位")
                Picker("第一个和弦", selection: $model.startRootString) {
                    Text("自动").tag(Int?.none)
                    Text("Set 1 · 根音在 6 弦").tag(Int?.some(0))
                    Text("Set 2 · 根音在 5 弦").tag(Int?.some(1))
                }
                .frame(width: 260)
                .disabled(model.voicingStyle != .movable)
                .help("像教材的 Set 1 / Set 2：选第一个和弦的根音在哪根弦，后面的和弦自动挑离它最近的把位")
            }
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: true) {
                    HStack(spacing: 12) {
                        ForEach(Array(model.chords.enumerated()), id: \.offset) { index, chord in
                            ChordCard(index: index, chord: chord)
                                .id(index)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .onChange(of: model.currentIndex) { index in
                    proxy.scrollTo(index, anchor: .center)
                }
            }
        }
    }
}

private struct ChordCard: View {
    @EnvironmentObject private var model: PracticeModel
    let index: Int
    let chord: Chord
    @State private var showDetail = false

    private var isCurrent: Bool { model.isPlaying && model.currentIndex == index }

    var body: some View {
        let options = model.voicings(at: index)
        let choice = model.choice(at: index)

        VStack(spacing: 6) {
            HStack(spacing: 4) {
                Text(chord.romanNumeral)
                    .font(.headline.monospaced())
                if model.length(at: index) < 1 {
                    Text("½")
                        .font(.caption.bold())
                        .padding(.horizontal, 4)
                        .background(Capsule().strokeBorder())
                        .help("半小节")
                }
            }
            .foregroundStyle(isCurrent ? Color.white : Color.accentColor)
            Text(chord.name)
                .font(.system(size: 26, weight: .bold, design: .rounded))
            Text(chord.notes.map(\.display).joined(separator: " "))
                .font(.caption.monospaced())
                .foregroundStyle(isCurrent ? Color.white.opacity(0.85) : Color.secondary)

            if let voicing = model.voicing(at: index) {
                ChordDiagramView(voicing: voicing, rootPitchClass: chord.root.pitchClass,
                                 inverted: isCurrent)
                    .frame(width: 120, height: 150)
                Text(voicing.tabString)
                    .font(.caption.monospaced())
                if let fingering = voicing.fingerString {
                    Text("指法 \(fingering)")
                        .font(.caption.monospaced())
                        .foregroundStyle(isCurrent ? Color.white.opacity(0.85) : Color.secondary)
                }
                Button {
                    model.cycleVoicing(at: index)
                } label: {
                    Text(options.count > 1 ? "\(voicing.label)  \(choice + 1)/\(options.count) ›" : voicing.label)
                        .font(.caption2)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(isCurrent ? Color.white : Color.accentColor)
                .help("换一种按法")
            }
        }
        .foregroundStyle(isCurrent ? Color.white : Color.primary)
        .padding(12)
        .frame(width: 160)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(isCurrent ? Color.accentColor : Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color.secondary.opacity(0.25))
        )
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .onTapGesture {
            model.play(chordAt: index)
            showDetail = true
        }
        .help("点击试听并查看详解")
        .popover(isPresented: $showDetail, arrowEdge: .bottom) {
            ChordDetailView(chord: chord, key: model.key, voicings: model.voicings(at: index),
                            choice: model.choice(at: index),
                            onChoiceChange: { model.voicingChoice[index] = $0 })
                .environmentObject(model)
        }
    }
}

// MARK: - 练习控制

private struct PracticeBar: View {
    @EnvironmentObject private var model: PracticeModel

    var body: some View {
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

            Stepper("每小节 \(model.beatsPerChord) 拍", value: $model.beatsPerChord, in: 1...8)
                .help("每个和弦默认占一小节；标“½”的和弦只弹一半的拍数")

            Toggle("节拍器", isOn: $model.metronomeOn)
            Toggle("吉他声", isOn: $model.guitarSoundOn)

            Spacer()

            if model.isPlaying, !model.chords.isEmpty {
                NowPlaying()
            }
        }
    }
}

private struct NowPlaying: View {
    @EnvironmentObject private var model: PracticeModel

    var body: some View {
        let chords = model.chords
        let current = chords[model.currentIndex % chords.count]
        let next = chords[(model.currentIndex + 1) % chords.count]
        HStack(spacing: 14) {
            HStack(spacing: 5) {
                ForEach(0..<model.beats(at: model.currentIndex), id: \.self) { beat in
                    Circle()
                        .fill(beat == model.currentBeat ? Color.accentColor : Color.secondary.opacity(0.3))
                        .frame(width: beat == 0 ? 12 : 9, height: beat == 0 ? 12 : 9)
                }
            }
            Text(current.name).font(.title2.bold())
            Image(systemName: "arrow.right").foregroundStyle(.secondary)
            Text("下一个 \(next.name)").foregroundStyle(.secondary)
        }
    }
}

// MARK: - 当前和弦在指板上

private struct CurrentChordFretboard: View {
    @EnvironmentObject private var model: PracticeModel
    @State private var showNoteNames = false
    @State private var showAllChordTones = true

    var body: some View {
        let chords = model.chords
        if !chords.isEmpty {
            let index = model.displayedIndex
            let chord = chords[index]
            let guide = SoloGuide(key: model.key, chords: chords)
            let voicing = model.voicing(at: index)
            let played = voicing.map { guide.voicingNotes($0, chord: chord) } ?? []
            let allTones = showAllChordTones ? guide.chordTonesOnNeck(chord) : []

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("指板上的 \(chord.name)").font(.headline)
                    Text("\(chord.romanNumeral) · \(chord.quality.chineseName) · " +
                         chord.tones.map { "\($0.note.display)(\($0.shortLabel))" }.joined(separator: " "))
                        .font(.callout.monospaced())
                        .foregroundStyle(.secondary)
                    Text(model.isPlaying ? "跟着播放走" : "点上面的和弦卡片切换")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Toggle("显示整个指板上的和弦音", isOn: $showAllChordTones)
                    Picker("圆点", selection: $showNoteNames) {
                        Text("级数").tag(false)
                        Text("音名").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 110)
                }
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        FretboardView(backgroundNotes: allTones,
                                      notes: played,
                                      highlighted: nil,
                                      label: { showNoteNames ? $0.degree.note.display : $0.degree.label },
                                      onTap: { ChordPlayer.shared.pluck($0.midi) },
                                      fill: { $0.isRoot ? .accentColor : .teal })
                            .frame(height: 200)
                        HStack(spacing: 16) {
                            legendDot(.accentColor, "根音（R）")
                            legendDot(.teal, "三音、五音、七音")
                            if showAllChordTones {
                                HStack(spacing: 4) {
                                    Circle().strokeBorder(Color.primary.opacity(0.3), lineWidth: 1.2).frame(width: 10, height: 10)
                                    Text("同一个和弦音在指板上的其他位置")
                                }
                            }
                            Text("实心圆 = 这个按法实际弹的音；点指板上的音可以试听")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    if let voicing {
                        playedNotesList(chord: chord, voicing: voicing)
                    }
                }
            }
        }
    }

    private func playedNotesList(chord: Chord, voicing: GuitarVoicing) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("弹的音（6 弦 → 1 弦）").font(.subheadline.bold())
            Text("\(voicing.tabString)　\(voicing.label)")
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
            ForEach(voicing.details(for: chord), id: \.stringNumber) { d in
                HStack(spacing: 6) {
                    Text(d.sentence)
                        .foregroundStyle(d.fret == nil ? Color.secondary : Color.primary)
                    if let finger = d.fingerName, d.fret != nil {
                        Text(finger).foregroundStyle(.secondary)
                    }
                }
                .font(.callout)
            }
            let low = voicing.midiNotes.min().map(Self.noteName) ?? ""
            let high = voicing.midiNotes.max().map(Self.noteName) ?? ""
            Text("从低到高共 \(voicing.midiNotes.count) 个音，最低 \(low)，最高 \(high)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 2)
        }
        .padding(10)
        .frame(width: 290, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
    }

    /// MIDI → 带八度的音名，例如 45 → A2
    private static func noteName(_ midi: Int) -> String {
        let names = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
        return names[midi % 12] + String(midi / 12 - 1)
    }

    private func legendDot(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(text)
        }
    }
}

// MARK: - 调内和弦

private struct DiatonicRow: View {
    @EnvironmentObject private var model: PracticeModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(model.key.name) 调内和弦").font(.headline)
                Text("音阶：" + model.key.scale.map(\.display).joined(separator: " "))
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(model.diatonicChords.enumerated()), id: \.offset) { _, chord in
                        DiatonicTile(chord: chord)
                    }
                }
            }
        }
    }
}

private struct DiatonicTile: View {
    @EnvironmentObject private var model: PracticeModel
    let chord: Chord
    @State private var showDetail = false

    var body: some View {
        VStack(spacing: 4) {
            Text(chord.romanNumeral).font(.caption.monospaced()).foregroundStyle(Color.accentColor)
            Text(chord.name).font(.headline)
            if let v = model.preferredVoicing(for: chord) {
                ChordDiagramView(voicing: v, rootPitchClass: chord.root.pitchClass)
                    .frame(width: 84, height: 105)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 10)
            .fill(Color(nsColor: .controlBackgroundColor)))
        .contentShape(Rectangle())
        .onTapGesture {
            model.play(chord)
            showDetail = true
        }
        .help("点击试听并查看 \(chord.name) 的详解")
        .popover(isPresented: $showDetail, arrowEdge: .top) {
            ChordDetailView(chord: chord, key: model.key,
                            voicings: GuitarChords.voicings(for: chord, style: model.voicingStyle),
                            choice: model.preferredVoicing(for: chord).flatMap {
                                GuitarChords.voicings(for: chord, style: model.voicingStyle).firstIndex(of: $0)
                            } ?? 0)
                .environmentObject(model)
        }
    }
}
