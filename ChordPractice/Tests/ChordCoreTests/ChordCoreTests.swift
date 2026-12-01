import XCTest
@testable import ChordCore

final class ChordCoreTests: XCTestCase {
    func testGMajorScaleAndChords() {
        let key = MusicKey(tonicPitchClass: 7, mode: .major)
        XCTAssertEqual(key.scale.map(\.description), ["G", "A", "B", "C", "D", "E", "F#"])
        XCTAssertEqual(key.diatonicChords(sevenths: false).map(\.name),
                       ["G", "Am", "Bm", "C", "D", "Em", "F♯dim"])
        XCTAssertEqual(key.diatonicChords(sevenths: true).map(\.romanNumeral),
                       ["Imaj7", "ii7", "iii7", "IVmaj7", "V7", "vi7", "viiø7"])
    }

    func testSpellingUsesCorrectLetters() {
        let fSharp = MusicKey(tonicPitchClass: 6, mode: .major)
        XCTAssertEqual(fSharp.scale.map(\.description), ["F#", "G#", "A#", "B", "C#", "D#", "E#"])
        let eFlatMinor = MusicKey(tonicPitchClass: 3, mode: .minor)
        XCTAssertEqual(eFlatMinor.scale.map(\.description), ["Eb", "F", "Gb", "Ab", "Bb", "Cb", "Db"])
    }

    func testHarmonicMinorDominant() {
        let aMinor = MusicKey(tonicPitchClass: 9, mode: .minor)
        let v = aMinor.chord(for: .harmonicV, sevenths: false)
        XCTAssertEqual(v.name, "E")
        XCTAssertEqual(v.notes.map(\.description), ["E", "G#", "B"])
        XCTAssertEqual(aMinor.chord(for: .harmonicV, sevenths: true).name, "E7")
    }

    /// 每个调、每个和弦的每种按法都只能包含和弦内音，必须有根音和三音，最低音是根音
    func testAllVoicingsMatchChordTones() {
        for mode in KeyMode.allCases {
            for pc in 0..<12 {
                let key = MusicKey(tonicPitchClass: pc, mode: mode)
                var chords = key.diatonicChords(sevenths: false) + key.diatonicChords(sevenths: true)
                chords.append(key.chord(for: .harmonicV, sevenths: false))
                for chord in chords {
                    let voicings = GuitarChords.voicings(for: chord)
                    XCTAssertFalse(voicings.isEmpty, "\(chord.name) 没有按法")
                    let tones = chord.notes.map(\.pitchClass)
                    for v in voicings {
                        let played = Set(v.pitchClasses)
                        XCTAssertTrue(played.isSubset(of: Set(tones)), "\(chord.name) \(v.tabString)")
                        XCTAssertTrue(played.contains(tones[0]) && played.contains(tones[1]),
                                      "\(chord.name) \(v.tabString) 缺根音或三音")
                        XCTAssertEqual(v.midiNotes.min()! % 12, tones[0], "\(chord.name) \(v.tabString) 低音不是根音")
                        let frets = v.frets.compactMap { $0 }
                        XCTAssertLessThan(frets.max()! - v.baseFret, 5, "\(chord.name) \(v.tabString) 超出指板图")
                    }
                }
            }
        }
    }

    func testBluesTemplates() {
        func chords(_ id: String, _ mode: KeyMode, tonic: Int) -> (names: [String], bars: Double) {
            let t = ProgressionTemplate.all(for: mode).first(where: { $0.id == id })!
            let key = MusicKey(tonicPitchClass: tonic, mode: mode)
            return (t.steps.map { key.chord(for: $0, sevenths: t.forcesSevenths).name },
                    t.steps.reduce(0.0) { $0 + $1.length })
        }
        let standard = chords("blues", .major, tonic: 7)
        XCTAssertEqual(standard.names, ["G7", "G7", "G7", "G7", "C7", "C7", "G7", "G7", "D7", "C7", "G7", "D7"])
        let quick = chords("blues-quick", .major, tonic: 7)
        XCTAssertEqual(quick.names[1], "C7")
        XCTAssertEqual(quick.bars, 12)
        XCTAssertEqual(chords("blues-8", .major, tonic: 7).bars, 8)
        let jazz = chords("blues-jazz", .major, tonic: 7)
        XCTAssertEqual(jazz.bars, 12)
        XCTAssertEqual(jazz.names, ["G7", "C7", "G7", "Dm7", "G7", "C7", "C7", "G7", "E7",
                                    "Am7", "D7", "G7", "E7", "Am7", "D7"])
        let minor = chords("minor-blues", .minor, tonic: 9)
        XCTAssertEqual(minor.bars, 12)
        XCTAssertEqual(minor.names, ["Am7", "Am7", "Am7", "Am7", "Dm7", "Dm7", "Am7", "Am7",
                                     "F7", "E7", "Am7", "E7"])
    }

    /// 所有模板里的和弦（包括调外的 VI7、v7 等）在 12 个调里都有正确的按法
    func testAllTemplateChordsHaveVoicings() {
        for mode in KeyMode.allCases {
            for template in ProgressionTemplate.all(for: mode) {
                for pc in 0..<12 {
                    let key = MusicKey(tonicPitchClass: pc, mode: mode)
                    for sevenths in [false, true] {
                        for step in template.steps {
                            let chord = key.chord(for: step, sevenths: sevenths || template.forcesSevenths)
                            let voicings = GuitarChords.voicings(for: chord)
                            XCTAssertFalse(voicings.isEmpty, "\(template.id) \(chord.name)")
                            for v in voicings {
                                XCTAssertTrue(Set(v.pitchClasses).isSubset(of: chord.pitchClasses),
                                              "\(template.id) \(chord.name) \(v.tabString)")
                            }
                        }
                    }
                }
            }
        }
    }

    func testStringDetailsExplainEachNote() {
        let c = Chord(root: NoteName("C")!, quality: .major, degree: 3)
        let barre = GuitarChords.voicings(for: c).first(where: { $0.frets[0] == 8 })!
        let details = barre.details(for: c)
        XCTAssertEqual(details[0].sentence, "6弦 第8品 → C（根音）")
        XCTAssertEqual(details[1].sentence, "5弦 第10品 → G（五音）")
        XCTAssertEqual(details[3].sentence, "3弦 第9品 → E（三音）")
        XCTAssertEqual(barre.barre?.fret, 8)

        let open = GuitarChords.voicings(for: c).first!
        let openDetails = open.details(for: c)
        XCTAssertEqual(openDetails[0].sentence, "6弦 不弹（×）")
        XCTAssertEqual(openDetails[5].sentence, "1弦 空弦 → E（三音）")
        XCTAssertEqual(c.formula, "1 3 5")

        let tips = ChordExplainer.playingTips(for: barre, chord: c)
        XCTAssertTrue(tips.contains { $0.contains("食指在第8品横按 6弦到 1弦") })
        XCTAssertTrue(tips.contains { $0.contains("原位和弦") })
    }

    func testFunctionExplanations() {
        let g = MusicKey(tonicPitchClass: 7, mode: .major)
        let d = g.chord(for: ProgressionStep(4), sevenths: false)
        XCTAssertTrue(ChordExplainer.function(of: d, in: g).hasPrefix("V：属和弦"))
        let e7 = g.chord(for: .dom7(5), sevenths: true)
        XCTAssertTrue(ChordExplainer.function(of: e7, in: g).contains("副属和弦"))
        XCTAssertEqual(Chord(root: NoteName("B")!, quality: .halfDiminished7).formula, "1 ♭3 ♭5 ♭7")
    }

    /// 所有按法的每根弦都能找到对应的和弦音
    func testEveryPlayedStringHasAChordTone() {
        for quality in ChordQuality.allCases {
            for pc in 0..<12 {
                let root = MusicKey(tonicPitchClass: pc, mode: .major).tonic
                let chord = Chord(root: root, quality: quality)
                for v in GuitarChords.voicings(for: chord) {
                    for d in v.details(for: chord) where d.fret != nil {
                        XCTAssertNotNil(d.tone, "\(chord.name) \(v.tabString) \(d.stringNumber)弦")
                    }
                }
            }
        }
    }

    func testOpenChordsPreferred() {
        let key = MusicKey(tonicPitchClass: 7, mode: .major)
        let tabs = key.diatonicChords(sevenths: false).map { GuitarChords.voicings(for: $0).first!.tabString }
        XCTAssertEqual(tabs[0], "320003") // G
        XCTAssertEqual(tabs[3], "x32010") // C
        XCTAssertEqual(tabs[4], "xx0232") // D
        XCTAssertEqual(tabs[5], "022000") // Em
    }

    func testRandomProgressionsStartOnTonicAndEndOnDominant() {
        for mode in KeyMode.allCases {
            for length in [4, 8] {
                for _ in 0..<200 {
                    let steps = RandomProgression.generate(mode: mode, length: length)
                    XCTAssertEqual(steps.count, length)
                    XCTAssertEqual(steps.first?.degree, 0)
                    XCTAssertTrue([4, 6].contains(steps.last!.degree))
                    for (a, b) in zip(steps, steps.dropFirst()) {
                        XCTAssertNotEqual(a.degree, b.degree)
                    }
                }
            }
        }
    }
}
