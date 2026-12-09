import Testing
@testable import ChordCore

struct ChordCoreTests {
    @Test func gMajorScaleAndChords() {
        let key = MusicKey(tonicPitchClass: 7, mode: .major)
        #expect(key.scale.map(\.description) == ["G", "A", "B", "C", "D", "E", "F#"])
        #expect(key.diatonicChords(sevenths: false).map(\.name) == ["G", "Am", "Bm", "C", "D", "Em", "F♯dim"])
        #expect(key.diatonicChords(sevenths: true).map(\.romanNumeral) == ["Imaj7", "ii7", "iii7", "IVmaj7", "V7", "vi7", "viiø7"])
    }

    @Test func spellingUsesCorrectLetters() {
        let fSharp = MusicKey(tonicPitchClass: 6, mode: .major)
        #expect(fSharp.scale.map(\.description) == ["F#", "G#", "A#", "B", "C#", "D#", "E#"])
        let eFlatMinor = MusicKey(tonicPitchClass: 3, mode: .minor)
        #expect(eFlatMinor.scale.map(\.description) == ["Eb", "F", "Gb", "Ab", "Bb", "Cb", "Db"])
    }

    @Test func harmonicMinorDominant() {
        let aMinor = MusicKey(tonicPitchClass: 9, mode: .minor)
        let v = aMinor.chord(for: .harmonicV, sevenths: false)
        #expect(v.name == "E")
        #expect(v.notes.map(\.description) == ["E", "G#", "B"])
        #expect(aMinor.chord(for: .harmonicV, sevenths: true).name == "E7")
    }

    /// 每个调、每个和弦的每种按法都只能包含和弦内音，必须有根音和三音，最低音是根音
    @Test func allVoicingsMatchChordTones() {
        for mode in KeyMode.allCases {
            for pc in 0..<12 {
                let key = MusicKey(tonicPitchClass: pc, mode: mode)
                var chords = key.diatonicChords(sevenths: false) + key.diatonicChords(sevenths: true)
                chords.append(key.chord(for: .harmonicV, sevenths: false))
                for chord in chords {
                    let voicings = GuitarChords.voicings(for: chord)
                    #expect(!voicings.isEmpty, "\(chord.name) 没有按法")
                    let tones = chord.notes.map(\.pitchClass)
                    for v in voicings {
                        let played = Set(v.pitchClasses)
                        #expect(played.isSubset(of: Set(tones)), "\(chord.name) \(v.tabString)")
                        #expect(played.contains(tones[0]) && played.contains(tones[1]), "\(chord.name) \(v.tabString) 缺根音或三音")
                        #expect(v.midiNotes.min()! % 12 == tones[0], "\(chord.name) \(v.tabString) 低音不是根音")
                        let frets = v.frets.compactMap { $0 }
                        #expect(frets.max()! - v.baseFret < 5, "\(chord.name) \(v.tabString) 超出指板图")
                    }
                }
            }
        }
    }

    @Test func bluesTemplates() {
        func chords(_ id: String, _ mode: KeyMode, tonic: Int) -> (names: [String], bars: Double) {
            let t = ProgressionTemplate.all(for: mode).first(where: { $0.id == id })!
            let key = MusicKey(tonicPitchClass: tonic, mode: mode)
            return (t.steps.map { key.chord(for: $0, sevenths: t.forcesSevenths).name },
                    t.steps.reduce(0.0) { $0 + $1.length })
        }
        let standard = chords("blues", .major, tonic: 7)
        #expect(standard.names == ["G7", "G7", "G7", "G7", "C7", "C7", "G7", "G7", "D7", "C7", "G7", "D7"])
        let quick = chords("blues-quick", .major, tonic: 7)
        #expect(quick.names[1] == "C7")
        #expect(quick.bars == 12)
        #expect(chords("blues-8", .major, tonic: 7).bars == 8)
        let jazz = chords("blues-jazz", .major, tonic: 7)
        #expect(jazz.bars == 12)
        #expect(jazz.names == ["G7", "C7", "G7", "Dm7", "G7", "C7", "C7", "G7", "E7", "Am7", "D7", "G7", "E7", "Am7", "D7"])
        let minor = chords("minor-blues", .minor, tonic: 9)
        #expect(minor.bars == 12)
        #expect(minor.names == ["Am7", "Am7", "Am7", "Am7", "Dm7", "Dm7", "Am7", "Am7", "F7", "E7", "Am7", "E7"])
    }

    /// 所有模板里的和弦（包括调外的 VI7、v7 等）在 12 个调里都有正确的按法
    @Test func allTemplateChordsHaveVoicings() {
        for mode in KeyMode.allCases {
            for template in ProgressionTemplate.all(for: mode) {
                for pc in 0..<12 {
                    let key = MusicKey(tonicPitchClass: pc, mode: mode)
                    for sevenths in [false, true] {
                        for step in template.steps {
                            let chord = key.chord(for: step, sevenths: sevenths || template.forcesSevenths)
                            let voicings = GuitarChords.voicings(for: chord)
                            #expect(!voicings.isEmpty, "\(template.id) \(chord.name)")
                            for v in voicings {
                                #expect(Set(v.pitchClasses).isSubset(of: chord.pitchClasses), "\(template.id) \(chord.name) \(v.tabString)")
                            }
                        }
                    }
                }
            }
        }
    }

    @Test func stringDetailsExplainEachNote() {
        let c = Chord(root: NoteName("C")!, quality: .major, degree: 3)
        let barre = GuitarChords.voicings(for: c).first(where: { $0.frets[0] == 8 })!
        let details = barre.details(for: c)
        #expect(details[0].sentence == "6弦 第8品 → C（根音）")
        #expect(details[1].sentence == "5弦 第10品 → G（五音）")
        #expect(details[3].sentence == "3弦 第9品 → E（三音）")
        #expect(barre.barre?.fret == 8)

        let open = GuitarChords.voicings(for: c).first!
        let openDetails = open.details(for: c)
        #expect(openDetails[0].sentence == "6弦 不弹（×）")
        #expect(openDetails[5].sentence == "1弦 空弦 → E（三音）")
        #expect(c.formula == "1 3 5")

        let tips = ChordExplainer.playingTips(for: barre, chord: c)
        #expect(tips.contains { $0.contains("食指在第8品横按 6弦到 1弦") })
        #expect(tips.contains { $0.contains("原位和弦") })
    }

    @Test func functionExplanations() {
        let g = MusicKey(tonicPitchClass: 7, mode: .major)
        let d = g.chord(for: ProgressionStep(4), sevenths: false)
        #expect(ChordExplainer.function(of: d, in: g).hasPrefix("V：属和弦"))
        let e7 = g.chord(for: .dom7(5), sevenths: true)
        #expect(ChordExplainer.function(of: e7, in: g).contains("副属和弦"))
        #expect(Chord(root: NoteName("B")!, quality: .halfDiminished7).formula == "1 ♭3 ♭5 ♭7")
    }

    /// 所有按法的每根弦都能找到对应的和弦音
    @Test func everyPlayedStringHasAChordTone() {
        for quality in ChordQuality.allCases {
            for pc in 0..<12 {
                let root = MusicKey(tonicPitchClass: pc, mode: .major).tonic
                let chord = Chord(root: root, quality: quality)
                for v in GuitarChords.voicings(for: chord) {
                    for d in v.details(for: chord) where d.fret != nil {
                        #expect(d.tone != nil, "\(chord.name) \(v.tabString) \(d.stringNumber)弦")
                    }
                }
            }
        }
    }

    /// 可移动风格：所有和弦都有按法，不用空弦，指法和按弦一一对应
    @Test func movableVoicingsAvoidOpenStrings() {
        for quality in ChordQuality.allCases {
            for pc in 0..<12 {
                let root = MusicKey(tonicPitchClass: pc, mode: .major).tonic
                let chord = Chord(root: root, quality: quality)
                let voicings = GuitarChords.voicings(for: chord, style: .movable)
                #expect(!voicings.isEmpty, "\(chord.name) 没有可移动按法")
                for v in voicings {
                    let tag = "\(chord.name) \(v.tabString)"
                    #expect(!v.usesOpenStrings, "\(tag) 用了空弦")
                    #expect(Set(v.pitchClasses).isSubset(of: chord.pitchClasses), "\(tag)")
                    // 无根音按法（教材的 9 和弦 x 1 3 2 4 x）不弹根音，其余按法低音都是根音
                    if v.pitchClasses.contains(chord.root.pitchClass) {
                        #expect(v.midiNotes.min()! % 12 == chord.root.pitchClass, "\(tag) 低音不是根音")
                    } else {
                        #expect(quality == .dominant9, "\(tag) 没有根音")
                    }
                    let fingers = v.fingers ?? []
                    for (fret, finger) in zip(v.frets, fingers) {
                        #expect((fret == nil) == (finger == nil), "\(tag) 指法和按弦不对应")
                        if let fret, let finger { #expect(fret > 0 && (1...4).contains(finger), "\(tag)") }
                    }
                    // 食指在最低的品
                    let indexFrets = zip(v.frets, fingers).compactMap { $1 == 1 ? $0 : nil }
                    if !indexFrets.isEmpty { #expect(indexFrets.allSatisfy { $0 == v.position }, "\(tag) 食指不在最低品") }
                }
            }
        }
    }

    /// 和教材一样：G 调 12 小节布鲁斯的 I7 / IV7 / V7 都在同一个把位附近
    @Test func movableBluesStaysInPosition() {
        let g = MusicKey(tonicPitchClass: 7, mode: .major)
        let t = ProgressionTemplate.all(for: .major).first(where: { $0.id == "blues" })!
        let chords = t.steps.map { g.chord(for: $0, sevenths: true) }
        let lead = GuitarChords.voiceLead(chords, style: .movable)
        let chosen = lead.map { $0.options[$0.chosen] }
        #expect(chosen[0].tabString == "353433")            // G7，6弦根音 3品
        #expect(chosen[0].fingerString == "1 3 1 2 1 1")
        #expect(chosen[4].tabString == "x35353")            // C7，5弦根音 3品
        #expect(chosen[4].fingerString == "1 3 1 4 1")
        #expect(chosen[8].tabString == "x5453x")            // D7，教材里的 V7 type 2
        #expect(chosen[8].fingerString == "3 2 4 1")
        let positions = chosen.map(\.position)
        #expect(positions.max()! - positions.min()! <= 2)
    }

    @Test func bookTurnarounds() {
        let g = MusicKey(tonicPitchClass: 7, mode: .major)
        func names(_ id: String) -> [String] {
            let t = ProgressionTemplate.all(for: .major).first(where: { $0.id == id })!
            return t.steps.map { g.chord(for: $0, sevenths: true).name }
        }
        #expect(names("turn-1") == ["G7", "C7", "G7", "D7"])
        #expect(names("turn-2") == ["G7", "Em7", "Am7", "D7"])
        #expect(names("turn-3") == ["G7", "E7", "A7", "D7"])
        #expect(names("turn-4") == ["G7", "B♭7", "A7", "A♭7"])
        let t4 = ProgressionTemplate.all(for: .major).first(where: { $0.id == "turn-4" })!
        #expect(t4.steps.map { g.chord(for: $0, sevenths: true).romanNumeral } == ["I7", "♭III7", "II7", "♭II7"])
        #expect(ChordExplainer.function(of: g.chord(for: t4.steps[3], sevenths: true), in: g).contains("三全音替代"))
    }

    // MARK: 五声音阶

    @Test func aMinorPentatonicBoxOne() {
        let am = PentatonicScale(tonicPitchClass: 9, type: .minor)
        #expect(am.name == "A 小调五声")
        #expect(am.degrees.map(\.note.description) == ["A", "C", "D", "E", "G"])
        #expect(am.degrees.map(\.label) == ["1", "♭3", "4", "5", "♭7"])
        let box = am.position(0)
        #expect(box.map(\.fret) == [5, 8, 5, 7, 5, 7, 5, 7, 5, 8, 5, 8])
        #expect(box.map(\.stringNumber) == [6, 6, 5, 5, 4, 4, 3, 3, 2, 2, 1, 1])
        #expect(am.fretRange(ofPosition: 0) == 5...8)
        #expect(box.filter(\.isRoot).map { "\($0.stringNumber)-\($0.fret)" } == ["6-5", "4-7", "1-5"])
        #expect(box.map { am.finger(for: $0, inPosition: 0) } == [1, 4, 1, 3, 1, 3, 1, 3, 1, 4, 1, 4])
    }

    @Test func relativeMajorAndMinorShareNotes() {
        let am = PentatonicScale(tonicPitchClass: 9, type: .minor)
        #expect(am.relative.name == "C 大调五声")
        #expect(Set(am.degrees.map(\.note)) == Set(am.relative.degrees.map(\.note)))
        let g = PentatonicScale(tonicPitchClass: 7, type: .major)
        #expect(g.degrees.map(\.note.description) == ["G", "A", "B", "D", "E"])
        #expect(g.relative.tonic.description == "E")
    }

    @Test func bluesScaleAddsBlueNote() {
        let am = PentatonicScale(tonicPitchClass: 9, type: .minor, includeBlueNote: true)
        #expect(am.degrees.map(\.note.description) == ["A", "C", "D", "Eb", "E", "G"])
        let blue = am.position(0).filter(\.degree.isBlue).map { "\($0.stringNumber)-\($0.fret)" }
        #expect(blue == ["5-6", "3-8"])
        let c = PentatonicScale(tonicPitchClass: 0, type: .major, includeBlueNote: true)
        #expect(c.degrees.map(\.label) == ["1", "2", "♭3", "3", "5", "6"])
    }

    /// 所有调、所有把位：每根弦两个音、音高递增、跨度不超过 4 品、只含音阶音，相邻把位首尾相接
    @Test func allPentatonicPositionsArePlayable() {
        for type in PentatonicType.allCases {
            for pc in 0..<12 {
                let scale = PentatonicScale(tonicPitchClass: pc, type: type)
                let pcs = Set(scale.degrees.map(\.note.pitchClass))
                for i in 0..<PentatonicScale.positionCount {
                    let box = scale.position(i)
                    let tag = "\(scale.name) 第\(i + 1)把位"
                    #expect(box.count == 12, "\(tag)")
                    #expect(zip(box, box.dropFirst()).allSatisfy { $0.midi < $1.midi }, "\(tag) 音高不是递增")
                    #expect(box.allSatisfy { pcs.contains($0.midi % 12) }, "\(tag) 有音阶外的音")
                    let range = scale.fretRange(ofPosition: i)
                    #expect(range.upperBound - range.lowerBound <= 4 && range.upperBound <= PentatonicScale.maxFret, "\(tag)")
                    let next = scale.position((i + 1) % 5)
                    #expect(box[1].fret % 12 == next[0].fret % 12, "\(tag) 和下一个把位没有接上")
                }
                let blues = PentatonicScale(tonicPitchClass: pc, type: type, includeBlueNote: true)
                for i in 0..<5 {
                    let range = blues.fretRange(ofPosition: i)
                    #expect(range.upperBound - range.lowerBound <= 4, "\(blues.name) 第\(i + 1)把位")
                }
            }
        }
    }

    @Test func practicePatterns() {
        #expect(ScalePattern.upDown.apply([1, 2, 3, 4]) == [1, 2, 3, 4, 3, 2])
        #expect(ScalePattern.threes.apply([1, 2, 3, 4]) == [1, 2, 3, 2, 3, 4, 4, 3, 2, 3, 2, 1])
        #expect(ScalePattern.fours.apply([1, 2, 3, 4, 5]) == [1, 2, 3, 4, 2, 3, 4, 5, 5, 4, 3, 2, 4, 3, 2, 1])
    }

    @Test func scaleSequences() {
        #expect(ScalePattern.skips.apply([1, 2, 3, 4, 5]) == [1, 3, 2, 4, 3, 5, 5, 3, 4, 2, 3, 1])
        #expect(ScalePattern.threesReverse.apply([1, 2, 3, 4]) == [3, 2, 1, 4, 3, 2, 2, 3, 4, 1, 2, 3])
        #expect(ScalePattern.foursReturn.apply([1, 2, 3, 4]) == [1, 2, 3, 1, 2, 3, 4, 2, 4, 3, 2, 4, 3, 2, 1, 3])
        #expect(ScalePattern.skipReturn.apply([1, 2, 3, 4]) == [1, 3, 2, 2, 4, 3, 4, 2, 3, 3, 1, 2])
        #expect(ScalePattern.sixes.apply(Array(1...7)).count == 2 * 2 * 6)
        for p in ScalePattern.allCases {
            let am = PentatonicScale(tonicPitchClass: 9, type: .minor)
            #expect(!p.apply(am.position(0)).isEmpty, "\(p.displayName)")
        }
    }

    // MARK: CAGED

    @Test func cagedShapesInC() {
        let c = CagedSystem(tonicPitchClass: 0)
        #expect(c.chordVoicing(.C).tabString == "x32010")
        #expect(c.chordVoicing(.A).tabString == "x35553")
        #expect(c.chordVoicing(.G).tabString == "875558")
        #expect(c.chordVoicing(.E).tabString == "8(10)(10)988")
        #expect(c.chordVoicing(.D).tabString == "xx(10)(12)(13)(12)")
        #expect(c.shapesUpTheNeck == [.C, .A, .G, .E, .D])
        #expect(c.scaleDegrees.map(\.note.description) == ["C", "D", "E", "F", "G", "A", "B"])
        #expect(c.chordDegrees.map(\.note.description) == ["C", "E", "G"])
    }

    /// 所有调、所有形状：和弦只含 1、3、5，音阶指型每根弦 2–3 个音、包含整个和弦形状、跨度不超过 4 品
    @Test func cagedPatternsForAllKeys() {
        for pc in 0..<12 {
            let sys = CagedSystem(tonicPitchClass: pc)
            let chordPCs = Set(sys.chordDegrees.map(\.note.pitchClass))
            for shape in CagedShape.allCases {
                let tag = "\(sys.tonic.display) \(shape.name)"
                let chord = sys.chordNotes(shape)
                #expect(Set(chord.map { $0.midi % 12 }) == chordPCs, "\(tag) 和弦音不对")
                #expect(chord.min(by: { $0.midi < $1.midi })!.isRoot, "\(tag) 最低音不是根音")
                let pattern = sys.scalePattern(shape)
                let perString = (0..<6).map { s in pattern.filter { $0.stringIndex == s }.count }
                #expect(perString.allSatisfy { (2...3).contains($0) }, "\(tag) \(perString)")
                #expect(Set(chord).isSubset(of: Set(pattern)), "\(tag) 音阶没包住和弦")
                #expect(zip(pattern, pattern.dropFirst()).allSatisfy { $0.midi < $1.midi }, "\(tag)")
                let range = sys.window(shape)
                #expect(range.upperBound - range.lowerBound <= 4 && range.upperBound <= PentatonicScale.maxFret, "\(tag) \(range)")
            }
            #expect(Set(sys.shapesUpTheNeck) == Set(CagedShape.allCases))
        }
    }

    // MARK: 扫弦

    @Test func strumPatterns() {
        for p in StrumPattern.all {
            #expect(p.strokes.count == p.beatsPerBar * p.subdivision, "\(p.name)")
            #expect(p.countLabels.count == p.strokes.count, "\(p.name)")
            #expect(p.followsPendulum, "\(p.name) 方向和钟摆不一致")
        }
        let folk = StrumPattern.all.first(where: { $0.id == "folk" })!
        #expect(folk.notation == "↓ ↓↑ ↑↓↑")
        #expect(folk.countLabels == ["1", "&", "2", "&", "3", "&", "4", "&"])
        let funk = StrumPattern.all.first(where: { $0.id == "funk" })!
        #expect(funk.countLabels.prefix(4) == ["1", "e", "&", "a"])
        #expect(StrumPattern.all.first(where: { $0.id == "waltz" })!.strokes.count == 6)
    }

    @Test func openChordsPreferred() {
        let key = MusicKey(tonicPitchClass: 7, mode: .major)
        let tabs = key.diatonicChords(sevenths: false).map { GuitarChords.voicings(for: $0).first!.tabString }
        #expect(tabs[0] == "320003") // G
        #expect(tabs[3] == "x32010") // C
        #expect(tabs[4] == "xx0232") // D
        #expect(tabs[5] == "022000") // Em
    }

    @Test func randomProgressionsStartOnTonicAndEndOnDominant() {
        for mode in KeyMode.allCases {
            for length in [4, 8] {
                for _ in 0..<200 {
                    let steps = RandomProgression.generate(mode: mode, length: length)
                    #expect(steps.count == length)
                    #expect(steps.first?.degree == 0)
                    #expect([4, 6].contains(steps.last!.degree))
                    for (a, b) in zip(steps, steps.dropFirst()) {
                        #expect(a.degree != b.degree)
                    }
                }
            }
        }
    }

    /// 伴奏风格：鼓谱、贝斯谱长度正确，扫弦节奏型和格子数对得上
    @Test func backingStylesAreConsistent() {
        for style in BackingStyle.all {
            #expect(!style.drums.isEmpty)
            #expect(style.drums.allSatisfy { $0.slot < style.slotsPerBar })
            #expect(style.bass.allSatisfy { $0.slot + $0.length <= style.slotsPerBar })
            if case .strum = style.comp {
                let p = style.compPattern
                #expect(p != nil)
                #expect(p?.subdivision == style.subdivision)
                #expect(p?.beatsPerBar == BackingStyle.beatsPerBar)
            }
        }
        let shuffle = BackingStyle.all.first { $0.id == "shuffle" }!
        #expect(shuffle.bass.map(\.tone) == [.root, .third, .fifth, .sixth, .seventh, .sixth, .fifth, .third])
        let ballad = BackingStyle.all.first { $0.id == "ballad" }!
        #expect(ballad.bass.map(\.length) == [4, 4])
        let funk = BackingStyle.all.first { $0.id == "funk" }!
        #expect(funk.bass.map(\.slot) == [0, 3, 6, 10, 12, 14])
    }

    /// 贝斯音高：A7 的 Boogie = A C# E F# G
    @Test func bassNotes() {
        let a7 = Chord(root: NoteName("A")!, quality: .dominant7)
        #expect(a7.bassMIDI(.root) == 33)
        #expect([BassTone.third, .fifth, .sixth, .seventh].map { a7.bassMIDI($0) } == [37, 40, 42, 43])
        let e = Chord(root: NoteName("E")!, quality: .minor)
        #expect(e.bassMIDI(.root) == 28)
        #expect(e.bassMIDI(.third) == 31)
    }

    /// Solo 指南：大调用大调五声，布鲁斯用小调布鲁斯音阶，小调用小调五声
    @Test func soloScaleChoices() {
        let g = MusicKey(tonicPitchClass: 7, mode: .major)
        let pop = ProgressionTemplate.all(for: .major).first { $0.id == "pop" }!
        let popGuide = SoloGuide(key: g, chords: pop.steps.map { g.chord(for: $0, sevenths: false) })
        #expect(!popGuide.isBlues)
        #expect(popGuide.choices[0].scale.name == "G 大调五声")
        // D 和弦的三音 F# 不在 G 大调五声里
        let d = popGuide.chords.first { $0.name == "D" }!
        #expect(popGuide.tonesOutside(d, scale: popGuide.choices[0].scale).map(\.note.description) == ["F#"])

        let a = MusicKey(tonicPitchClass: 9, mode: .major)
        let blues = ProgressionTemplate.all(for: .major).first { $0.id == "blues" }!
        let bluesGuide = SoloGuide(key: a, chords: blues.steps.map { a.chord(for: $0, sevenths: true) })
        #expect(bluesGuide.isBlues)
        #expect(bluesGuide.choices[0].scale.name == "A 小调布鲁斯音阶")
        let a7 = bluesGuide.chords[0]
        #expect(bluesGuide.tip(for: a7, scale: bluesGuide.choices[0].scale).contains("推弦"))

        let am = MusicKey(tonicPitchClass: 9, mode: .minor)
        #expect(SoloGuide(key: am, chords: am.diatonicChords(sevenths: false)).choices[0].scale.name == "A 小调五声")
    }

    /// 指板上的和弦音标签相对和弦：C 和弦里 E 标成 3
    @Test func chordTonesOnNeck() {
        let key = MusicKey(tonicPitchClass: 0, mode: .major)
        let c = key.diatonicChords(sevenths: false)[0]
        let notes = SoloGuide(key: key, chords: [c]).chordTonesOnNeck(c)
        #expect(notes.allSatisfy { c.pitchClasses.contains($0.midi % 12) })
        let lowE = notes.first { $0.stringIndex == 0 && $0.fret == 0 }!
        #expect(lowE.degree.label == "3")
        let c8 = notes.first { $0.stringIndex == 0 && $0.fret == 8 }!
        #expect(c8.isRoot)
    }

    /// 按法里每个弹响的音都能标出相对和弦的级数：Am 5 弦横按 x02210 → A E A C E
    @Test func voicingNotesAreLabeled() {
        let am = Chord(root: NoteName("A")!, quality: .minor)
        let v = GuitarVoicing(frets: [nil, 0, 2, 2, 1, 0], label: "test")
        let notes = SoloGuide(key: MusicKey(tonicPitchClass: 0, mode: .major), chords: [am]).voicingNotes(v, chord: am)
        #expect(notes.map(\.degree.label) == ["R", "5", "R", "♭3", "5"])
        #expect(notes.map(\.stringNumber) == [5, 4, 3, 2, 1])
    }

    /// 乐句：每个音（包括推弦推到的音）都在对应的布鲁斯音阶里，不超过 2 小节，12 个调都放得下
    @Test func licksStayInScale() {
        for lick in Lick.all {
            #expect(lick.totalBeats > 0 && lick.totalBeats <= 8, "\(lick.id) 长度 \(lick.totalBeats)")
            for pc in 0..<12 {
                let scale = PentatonicScale(tonicPitchClass: pc, type: lick.type, includeBlueNote: true)
                let pcs = Set(scale.degrees.map(\.note.pitchClass))
                let core = Set(PentatonicScale(tonicPitchClass: pc, type: lick.type).degrees.map(\.note.pitchClass))
                let placed = lick.placed(tonicPitchClass: pc)
                for n in placed {
                    guard let note = n.note else { continue }
                    #expect((0...PentatonicScale.maxFret).contains(note.fret), "\(lick.id) in \(pc): fret \(note.fret)")
                    #expect((lick.usesBlueNote ? pcs : core).contains(note.midi % 12), "\(lick.id) in \(pc): \(n.tabText)")
                    let bend = n.technique.bendSemitones
                    if bend > 0 { #expect(core.contains((note.midi + bend) % 12), "\(lick.id) bend \(n.tabText)") }
                }
            }
        }
        #expect(!Lick.licks(for: .minor).isEmpty && !Lick.licks(for: .major).isEmpty)
        // A 小调的 4 推 5：3 弦 7 品推到 9 品
        let bend = Lick.all.first { $0.id == "m-bend45" }!.placed(tonicPitchClass: 9)[0]
        #expect(bend.tabText == "7b9")
        #expect(bend.label == "4↗5")
    }

    /// 引导音线：ii–V–I 里 3、7 音的经典连接 F → F → E 和 C → B → B
    @Test func guideToneLinesForTwoFiveOne() {
        let c = MusicKey(tonicPitchClass: 0, mode: .major)
        let chords = [ProgressionStep.min7(1), .dom7(4), ProgressionStep(0, seventh: .major7)]
            .map { c.chord(for: $0, sevenths: true) }
        #expect(chords.map(\.name) == ["Dm7", "G7", "Cmaj7"])
        let lines = GuideTones.lines(for: chords)
        #expect(lines.count == 2)
        #expect(lines[0].notes.map(\.tone.note.description) == ["F", "F", "E"])
        #expect(lines[1].notes.map(\.tone.note.description) == ["C", "B", "B"])
        for line in lines {
            #expect(line.notes.compactMap(\.motion).allSatisfy { abs($0) <= 2 })
            #expect(line.notes.allSatisfy { $0.note.midi == $0.midi })
        }
    }

    /// 每个模板都能生成两条线，而且每个音都是对应和弦的三音、五音或七音
    @Test func guideToneLinesForAllTemplates() {
        for mode in KeyMode.allCases {
            let key = MusicKey(tonicPitchClass: 7, mode: mode)
            for t in ProgressionTemplate.all(for: mode) {
                let chords = t.steps.map { key.chord(for: $0, sevenths: t.forcesSevenths) }
                let lines = GuideTones.lines(for: chords)
                #expect(lines.count == 2, "\(t.id)")
                for line in lines {
                    #expect(line.notes.count == chords.count)
                    for g in line.notes {
                        #expect(["三音", "五音", "七音"].contains(g.tone.role))
                        #expect(g.chord.pitchClasses.contains(g.midi % 12))
                    }
                }
            }
        }
    }

    /// 自己输入的乐句：文字格式
    @Test func lickParser() {
        let r = LickParser.parse("e 3:5 3:7 q 2:5 h r | e 2:8 2:5 3:7b9~ 3:h7 3:p5 3:/7 t 1:8 q. 4:7~")
        #expect(r.errors.isEmpty)
        #expect(r.events.count == 12)
        #expect(r.events[0] == LickEvent(string: 3, fret: 5, beats: 0.5, technique: .none))
        #expect(r.events[2].beats == 1)
        #expect(r.events[3].string == nil && r.events[3].beats == 2)
        #expect(r.events[6].technique == .bendVibrato(2))
        #expect(r.events[7].technique == .hammer)
        #expect(r.events[8].technique == .pull)
        #expect(r.events[9].technique == .slide)
        #expect(abs(r.events[10].beats - 1.0 / 3) < 0.0001)
        #expect(r.events[11].beats == 1.5 && r.events[11].technique == .vibrato)
        #expect(LickParser.parse("7:3 3:x 3:7b20 hello").errors.count == 4)

        // 写在 A 小调的乐句放到 E 小调：整体平移，标签正确；音阶外的音也能起名
        let lick = Lick(id: "u", name: "u", detail: "", type: .minor, usesBlueNote: false,
                        referenceTonic: 9, events: LickParser.parse("3:7b9 3:8 3:6").events)
        let inA = lick.placed(tonicPitchClass: 9)
        #expect(inA[0].tabText == "7b9")
        #expect(inA[1].label == "♭5")   // 3 弦 8 品 = E♭，布鲁斯音
        #expect(inA[2].label == "3")    // 3 弦 6 品 = C♯，音阶外的音
        #expect(inA[2].note?.degree.note.description == "C#")
        let inE = lick.placed(tonicPitchClass: 4)
        #expect(inE[0].label == "4↗5")
    }

    /// 九和弦 / 7♯9：按法只含和弦音；Set 1、Set 2 在 A 调里和教材的按法一致
    @Test func ninthChordSets() {
        for pc in 0..<12 {
            for q in [ChordQuality.dominant9, .dominant7Sharp9] {
                let chord = Chord(root: MusicKey(tonicPitchClass: pc, mode: .major).tonic, quality: q)
                let voicings = GuitarChords.voicings(for: chord, style: .movable)
                #expect(!voicings.isEmpty)
                for v in voicings {
                    #expect(Set(v.pitchClasses).isSubset(of: chord.pitchClasses), "\(chord.name) \(v.tabString)")
                    #expect(v.pitchClasses.contains(chord.tones[1].note.pitchClass), "\(chord.name) 缺三音")
                    #expect(v.pitchClasses.contains(chord.tones[4].note.pitchClass), "\(chord.name) 缺九音")
                }
            }
        }
        let a = MusicKey(tonicPitchClass: 9, mode: .major)
        let t = ProgressionTemplate.all(for: .major).first { $0.id == "blues-9" }!
        let chords = t.steps.map { a.chord(for: $0, sevenths: true) }
        #expect(chords.map(\.name) == ["A9", "A9", "A9", "A7♯9", "D9", "D9", "A9", "A9", "E9", "D9", "A9", "E7♯9"])
        func frets(_ set: Int) -> [String: [Int?]] {
            let lead = GuitarChords.voiceLead(chords, style: .movable, startRootString: set)
            var result: [String: [Int?]] = [:]
            for (i, c) in chords.enumerated() where result[c.name] == nil {
                result[c.name] = lead[i].options[lead[i].chosen].frets
            }
            return result
        }
        let set1 = frets(0)
        #expect(set1["A9"] == [nil, 4, 5, 4, 5, nil])
        #expect(set1["D9"] == [nil, 5, 4, 5, 5, 5])
        #expect(set1["E9"] == [nil, 7, 6, 7, 7, 7])
        #expect(set1["E7♯9"] == [nil, 7, 6, 7, 8, nil])
        let set2 = frets(1)
        #expect(set2["A9"] == [nil, 12, 11, 12, 12, 12])
        #expect(set2["A7♯9"] == [nil, 12, 11, 12, 13, nil])
        #expect(set2["D9"] == [nil, 9, 10, 9, 10, nil])
        #expect(set2["E9"] == [nil, 11, 12, 11, 12, nil])
        #expect(set2["E7♯9"] == [12, 14, 12, 13, 15, 15])
        #expect(Chord(root: NoteName("E")!, quality: .dominant7Sharp9).notes.map(\.description) == ["E", "G#", "B", "D", "F##"])
    }

    /// 回转乐句：正好 2 小节，第 12 小节里有 V 级的根音，12 个调都放得下
    @Test func turnaroundLicks() {
        #expect(Lick.turnarounds.count >= 3)
        for lick in Lick.turnarounds {
            #expect(lick.isTurnaround)
            #expect(lick.totalBeats == 8, "\(lick.id)")
            #expect(!Lick.licks(for: lick.type).contains(lick))
            for pc in 0..<12 {
                let placed = lick.placed(tonicPitchClass: pc)
                #expect(placed.compactMap(\.note).allSatisfy { (0...PentatonicScale.maxFret).contains($0.fret) })
                let lastBar = placed.filter { $0.startBeat >= 4 }.compactMap(\.midi)
                #expect(lastBar.contains { $0 % 12 == (pc + 7) % 12 }, "\(lick.id) in \(pc)")
            }
        }
        // A 调的内声下行：3 弦 E → E♭ → D → C♯
        let inner = Lick.turnarounds[0].placed(tonicPitchClass: 9)
        #expect(inner.filter { $0.note?.stringNumber == 3 }.prefix(4).map(\.label) == ["5", "♭5", "4", "3"])
    }

    /// 弹在 IV 级上的乐句：级数相对 IV 级和弦的根音
    @Test func licksOverAChord() {
        let events = LickParser.parse("4:7 3:8 2:6 4:8").events   // A E♭ F B♭
        let over4 = Lick(id: "x", name: "x", detail: "", type: .minor, usesBlueNote: false,
                         referenceTonic: 0, events: events, chordOffset: 5)
        #expect(over4.placed(tonicPitchClass: 0).map(\.label) == ["3", "♭7", "R", "4"])
        let plain = Lick(id: "y", name: "y", detail: "", type: .minor, usesBlueNote: false,
                         referenceTonic: 0, events: events)
        #expect(plain.placed(tonicPitchClass: 0).map(\.label) == ["6", "♭3", "4", "♭7"])
    }

    /// 和弦 / 双音（+）和连音线（=）
    @Test func lickChordsAndTies() {
        let r = LickParser.parse("q 1:7+2:8+3:7 e 1:7+2:8+3:7 1:7+2:8+3:7= s 3:7 e. 3:/9~ q 3:9=")
        #expect(r.errors.isEmpty)
        #expect(r.events.count == 4)
        #expect(r.events[0].extra == [LickChordNote(string: 2, fret: 8), LickChordNote(string: 3, fret: 7)])
        #expect(r.events[1].beats == 1)            // 八分 + 连音线八分
        #expect(r.events[3].beats == 1.75)         // 附点八分 + 连音线四分
        #expect(r.events[3].technique == .slide)
        let lick = Lick(id: "g", name: "g", detail: "", type: .major, usesBlueNote: false,
                        referenceTonic: 7, events: r.events)
        let placed = lick.placed(tonicPitchClass: 7)
        #expect(placed[0].extraNotes.map(\.midi).sorted() == [62, 67])   // D G
        #expect(placed[0].label == "5·R·3")                                // D G B
        #expect(placed[3].startBeat == 2.25)
        #expect(LickParser.parse("= 1:7+9:1").errors.count == 2)
    }
}

