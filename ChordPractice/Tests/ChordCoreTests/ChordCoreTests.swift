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
