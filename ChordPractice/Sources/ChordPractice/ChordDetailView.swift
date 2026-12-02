import SwiftUI
import AppKit
import ChordCore

/// 点击和弦后弹出的详细讲解
struct ChordDetailView: View {
    @EnvironmentObject var model: PracticeModel
    let chord: Chord
    let key: MusicKey
    let voicings: [GuitarVoicing]
    @State var choice: Int
    /// 在弹窗里切换按法时，同步回卡片
    var onChoiceChange: ((Int) -> Void)? = nil

    private var voicing: GuitarVoicing? {
        voicings.isEmpty ? nil : voicings[choice % voicings.count]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                Divider()
                tonesSection
                if let voicing {
                    Divider()
                    voicingSection(voicing)
                }
            }
            .padding(18)
        }
        .frame(width: 520, height: 600)
    }

    // MARK: 标题 + 功能

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(chord.name).font(.system(size: 34, weight: .bold, design: .rounded))
                Text("\(chord.quality.chineseName) · \(chord.root.display) \(chord.quality.englishName)")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                Spacer()
                if let voicing {
                    Button {
                        model.play(voicing: voicing)
                    } label: {
                        Label("试听", systemImage: "speaker.wave.2.fill")
                    }
                }
            }
            Text(chord.quality.character).font(.callout)
            let function = ChordExplainer.function(of: chord, in: key)
            if !function.isEmpty {
                Text("在 \(key.name) 里 —— \(function)")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 组成音

    private var tonesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("组成音").font(.headline)
                Text("公式 \(chord.formula)").font(.callout.monospaced()).foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                ForEach(chord.tones, id: \.self) { tone in
                    VStack(spacing: 2) {
                        Text(tone.note.display).font(.title2.bold())
                        Text(tone.role).font(.caption)
                        Text(tone.interval).font(.caption2).foregroundStyle(.secondary)
                    }
                    .frame(width: 72)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 8)
                        .fill(tone.semitones == 0 ? Color.accentColor.opacity(0.18)
                                                  : Color(nsColor: .controlBackgroundColor)))
                }
            }
        }
    }

    // MARK: 按法讲解

    private func voicingSection(_ voicing: GuitarVoicing) -> some View {
        let details = voicing.details(for: chord)
        var labels: [Int: String] = [:]
        for tone in chord.tones { labels[tone.note.pitchClass] = tone.shortLabel }
        let noteNames = details.map { $0.tone?.note.display ?? ($0.fret == nil ? "×" : "?") }

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("按法").font(.headline)
                Text(voicing.label).foregroundStyle(.secondary)
                Text(voicing.tabString).font(.callout.monospaced()).foregroundStyle(.secondary)
                if let fingering = voicing.fingerString {
                    Text("指法 \(fingering)").font(.callout.monospaced()).foregroundStyle(.secondary)
                }
                Spacer()
                if voicings.count > 1 {
                    Button("上一种") { select(choice + voicings.count - 1) }
                    Text("\(choice % voicings.count + 1)/\(voicings.count)").monospacedDigit()
                    Button("下一种") { select(choice + 1) }
                }
            }

            HStack(alignment: .top, spacing: 18) {
                ChordDiagramView(voicing: voicing, rootPitchClass: chord.root.pitchClass,
                                 toneLabels: labels, stringNoteNames: noteNames)
                    .frame(width: 170, height: 230)

                VStack(alignment: .leading, spacing: 6) {
                    Text("每根弦弹什么").font(.subheadline.bold())
                    ForEach(details, id: \.stringNumber) { d in
                        HStack(spacing: 6) {
                            Circle()
                                .fill(color(for: d))
                                .frame(width: 8, height: 8)
                            Text(d.sentence)
                                .font(.callout)
                                .foregroundStyle(d.fret == nil ? Color.secondary : Color.primary)
                            if let finger = d.fingerName {
                                Text("· \(finger)")
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("演奏提示").font(.subheadline.bold())
                ForEach(ChordExplainer.playingTips(for: voicing, chord: chord), id: \.self) { tip in
                    HStack(alignment: .top, spacing: 6) {
                        Text("•")
                        Text(tip).fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.callout)
                }
            }

            Text("图例：竖线是琴弦（左边是 6 弦），横线是品丝；R = 根音，3 / ♭3 = 三音，5 / ♭5 = 五音，7 / ♭7 = 七音；× = 不弹，○ = 空弦。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func color(for d: StringDetail) -> Color {
        guard let tone = d.tone else { return Color.secondary.opacity(0.3) }
        return tone.semitones == 0 ? Color.accentColor : Color.primary.opacity(0.6)
    }

    private func select(_ index: Int) {
        guard !voicings.isEmpty else { return }
        choice = index % voicings.count
        onChoiceChange?(choice)
        if let voicing { model.play(voicing: voicing) }
    }
}
