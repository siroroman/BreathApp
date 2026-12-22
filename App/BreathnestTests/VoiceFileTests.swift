import AVFoundation
import BreathnestKit
import Foundation
import Testing

@testable import Breathnest

@Suite struct VoiceFileTests {
    /// A bundle with empty files of these names, so the lookup is tested apart from what the app ships.
    private func bundle(with names: [String]) throws -> Bundle {
        let folder = FileManager.default.temporaryDirectory.appending(path: "voice-\(UUID().uuidString).bundle")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in names {
            try Data().write(to: folder.appending(path: name))
        }
        return try #require(Bundle(url: folder))
    }

    @Test(arguments: VoiceCue.allCases)
    func everyCueHasABundledEnglishRecording(_ cue: VoiceCue) throws {
        let url = try #require(VoiceFile.url(for: cue, language: "en"))
        let file = try AVAudioFile(forReading: url)
        let seconds = Double(file.length) / file.processingFormat.sampleRate
        #expect(file.processingFormat.channelCount == 1)
        #expect(seconds > 0.2)
        #expect(seconds < 2)
    }

    @Test func theRecordingOfTheAppLanguageIsPlayed() throws {
        let bundle = try bundle(with: ["voice-inhale-en.caf", "voice-inhale-sk.caf"])
        let url = try #require(VoiceFile.url(for: .inhale, language: "sk", in: bundle))
        #expect(url.lastPathComponent == "voice-inhale-sk.caf")
    }

    @Test func aLanguageWithoutRecordingsHearsTheEnglishOnes() throws {
        let bundle = try bundle(with: ["voice-hold-en.caf"])
        let url = try #require(VoiceFile.url(for: .hold, language: "sk", in: bundle))
        #expect(url.lastPathComponent == "voice-hold-en.caf")
    }

    @Test func aCueWithNoRecordingAtAllHasNoFile() throws {
        let bundle = try bundle(with: [])
        #expect(VoiceFile.url(for: .complete, language: "en", in: bundle) == nil)
    }
}
