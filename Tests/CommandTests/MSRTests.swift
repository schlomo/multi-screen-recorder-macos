import Foundation
import Testing

/// Runs the built `msr` with a scratch HOME. Only the commands that raise no
/// permission prompt: `msr settings` and `msr version`.
@Suite struct MSRTests {
    private let home: ScratchFolder

    init() throws {
        home = try ScratchFolder("MSRTests")
    }

    private var settingsFile: URL {
        home.url.appending(path: "Library/Application Support/Multi Screen Recorder/settings.json")
    }

    private func writeSettings(_ text: String) throws {
        try FileManager.default.createDirectory(
            at: settingsFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: settingsFile)
    }

    private func msr(_ arguments: String..., home: String? = nil) async throws -> CommandOutcome {
        try await msr(arguments, home: home)
    }

    private func msr(_ arguments: [String], home: String? = nil) async throws -> CommandOutcome {
        try await run(try buildProducts().appending(path: "msr"), arguments,
                environment: ["HOME": home ?? self.home.url.path(percentEncoded: false)])
    }

    private var settingsFileExists: Bool {
        FileManager.default.fileExists(atPath: settingsFile.path(percentEncoded: false))
    }

    private func savedSettings() throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(contentsOf: settingsFile)) as? [String: Any])
    }

    @Test func settingsPrintsTheDefaultsAndWritesNothing() async throws {
        defer { home.remove() }
        let outcome = try await msr("settings")
        #expect(outcome.status == 0)
        #expect(outcome.output.contains(#""requiredRecordingHours" : 2"#))
        #expect(outcome.output.contains(#""auto" : true"#))
        #expect(outcome.output.contains(#""resolution" : "native""#))
        #expect(outcome.output.contains(#""audioMode" : "wired""#))
        #expect(outcome.errors.isEmpty)
        #expect(!settingsFileExists)
    }

    @Test func aFlagSavesTheEffectiveSettingsWholeAndPrintsThem() async throws {
        defer { home.remove() }
        let outcome = try await msr("settings", "--system-audio", "off")
        #expect(outcome.status == 0)
        #expect(try String(contentsOf: settingsFile, encoding: .utf8) == outcome.output)
        #expect(try savedSettings()["systemAudio"] as? Bool == false)
    }

    @Test func aResolutionFlagSavesAndTurnsAutoOff() async throws {
        defer { home.remove() }
        #expect(try await msr("settings", "--resolution", "1080p").status == 0)
        let saved = try savedSettings()
        #expect(saved["resolution"] as? String == "1080p")
        #expect(saved["auto"] as? Bool == false)
    }

    /// Audio only: `--resolution none` is a value like the others, and `--help` names it.
    @Test func theResolutionNoneSavesAndTheHelpNamesIt() async throws {
        defer { home.remove() }
        #expect(try await msr("settings", "--resolution", "none").status == 0)
        #expect(try savedSettings()["resolution"] as? String == "none")
        let help = try await msr("record", "--help")
        // ArgumentParser wraps the help at 80 columns.
        let words = help.output.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        #expect(words.contains("1080p, 720p or none (audio only: no screen and no camera is recorded)"))
    }

    @Test func anAudioModeFlagSavesAndTurnsAutoOff() async throws {
        defer { home.remove() }
        #expect(try await msr("settings", "--audio-mode", "all-inputs").status == 0)
        let saved = try savedSettings()
        #expect(saved["audioMode"] as? String == "all-inputs")
        #expect(saved["auto"] as? Bool == false)
    }

    @Test func theAutoFlagSavesAutoOn() async throws {
        defer { home.remove() }
        try writeSettings(#"{"auto": false, "resolution": "720p"}"#)
        #expect(try await msr("settings", "--auto").status == 0)
        let saved = try savedSettings()
        #expect(saved["auto"] as? Bool == true)
        #expect(saved["resolution"] as? String == "720p")
    }

    @Test func plainSettingsOnlyShowsAndLeavesTheFileAsItIs() async throws {
        defer { home.remove() }
        let content = #"{"auto": false}"#
        try writeSettings(content)
        #expect(try await msr("settings").output.contains(#""auto" : false"#))
        #expect(try String(contentsOf: settingsFile, encoding: .utf8) == content)
    }

    @Test func saveIsNoLongerAFlag() async throws {
        defer { home.remove() }
        #expect(try await msr("settings", "--save").status == 64)
        #expect(try await msr("settings", "--resolution", "720p", "--save").status == 64)
        #expect(!settingsFileExists)
    }

    @Test(arguments: [["--resolution", "720p"], ["--audio-mode", "none"]])
    func autoWithAChoiceFlagIsAUsageError(choice: [String]) async throws {
        defer { home.remove() }
        let outcome = try await msr(["settings", "--auto"] + choice)
        #expect(outcome.status == 64)
        #expect(outcome.errors.contains("--auto cannot be combined with \(choice[0])"))
        #expect(!settingsFileExists)
    }

    @Test func aSettingsFileWithAnUnknownKeyIsNeverRefused() async throws {
        defer { home.remove() }
        try writeSettings(#"{"agc": true, "resolution": "720p"}"#)
        let outcome = try await msr("settings")
        #expect(outcome.status == 0)
        #expect(outcome.errors == "Settings file: ignored agc (unknown key); using defaults for those.\n")
        #expect(outcome.output.contains(#""resolution" : "720p""#))
    }

    @Test func aBrokenSettingsFileGivesTheDefaultsAndIsSetAside() async throws {
        defer { home.remove() }
        try writeSettings("garbage")
        let outcome = try await msr("settings")
        let aside = try #require(FileManager.default.contentsOfDirectory(at: settingsFile.deletingLastPathComponent(), includingPropertiesForKeys: nil)
            .first { $0.lastPathComponent.hasPrefix("settings.json.set-aside-") })
        #expect(outcome.status == 0)
        #expect(outcome.errors == "Settings file: ignored the whole file (not valid JSON, was set aside as \(settingsFile.deletingLastPathComponent().appending(path: aside.lastPathComponent).path(percentEncoded: false))); using defaults for those.\n")
        #expect(outcome.output.contains(#""auto" : true"#))
        #expect(try String(contentsOf: aside, encoding: .utf8) == "garbage")
    }

    @Test func aSettingsFileWithAnInvalidValueIsNeverRefused() async throws {
        defer { home.remove() }
        try writeSettings(#"{"audioMode": "loud"}"#)
        let outcome = try await msr("settings")
        #expect(outcome.status == 0)
        #expect(outcome.errors.contains("ignored audioMode (invalid value, expected one of none, default-microphone, wired, all-inputs)"))
        #expect(outcome.output.contains(#""audioMode" : "wired""#))
    }

    @Test func aFileOfBeforeAutoModeIsReadWithoutAWord() async throws {
        defer { home.remove() }
        try writeSettings(#"{"resolution": "native", "audioMode": "default-microphone"}"#)
        let outcome = try await msr("settings")
        #expect(outcome.status == 0)
        #expect(outcome.errors.isEmpty)
        #expect(outcome.output.contains(#""audioMode" : "default-microphone""#))
    }

    @Test func aChangeThatCannotBeWrittenExits1NamingTheFile() async throws {
        defer { home.remove() }
        // A plain file where the Library folder must be.
        try Data().write(to: home.url.appending(path: "Library"))
        let outcome = try await msr("settings", "--system-audio", "off")
        #expect(outcome.status == 1)
        #expect(outcome.errors.contains("settings.json"))
        #expect(outcome.errors.contains("cannot be written"))
    }

    @Test func anUnsetHomeExits78() async throws {
        defer { home.remove() }
        let outcome = try await msr("settings", home: "")
        #expect(outcome.status == 78)
        #expect(outcome.errors.contains("HOME is not set"))
    }

    @Test func versionDoesNotReadTheSettings() async throws {
        defer { home.remove() }
        try writeSettings(#"{"agc": true}"#)
        let outcome = try await msr("version")
        #expect(outcome.status == 0)
        #expect(outcome.errors.isEmpty)
        #expect(outcome.output == "development build (not bundled)\n")
    }

    /// `--version` is a global option, as `--debug` is: both are listed in the help, and `msr --version` prints what
    /// `msr version` prints.
    @Test func versionAndDebugAreGlobalOptions() async throws {
        defer { home.remove() }
        let version = try await msr("--version")
        #expect(version.status == 0)
        #expect(version.output == (try await msr("version")).output)
        let help = try await msr("--help")
        // An option's line in OPTIONS, not only a word of the discussion.
        #expect(help.output.contains("\n  --debug"), "\(help.output)")
        #expect(help.output.contains("\n  --version"), "\(help.output)")
    }

    /// With a command that is safe to run should the check fail (D48); `EntryRouteTests` has the other commands.
    @Test func debugAfterTheCommandSaysWhereItGoes() async throws {
        defer { home.remove() }
        let outcome = try await msr("version", "--debug")
        #expect(outcome.status == 64)
        #expect(outcome.errors.contains("--debug goes before the command: msr --debug version"), "\(outcome.errors)")
    }

    @Test func aUsageErrorExits64() async throws {
        defer { home.remove() }
        #expect(try await msr("settings", "--resolution", "999p").status == 64)
    }

    /// The recording the owner's Resolve imported: `recording.json` and the timeline file made from it.
    private func timelineFixture(_ name: String) throws -> Data {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try Data(contentsOf: root.appending(path: "Tests/RecorderLogicTests/Fixtures/resolve-timeline/\(name)"))
    }

    @Test func timelineWritesTheFoldersTimelineFileAndNothingElse() async throws {
        defer { home.remove() }
        let folder = home.url.appending(path: "2026-11-20 12.36.09", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try timelineFixture("recording.json").write(to: folder.appending(path: "recording.json"))
        let other = folder.appending(path: "notes.txt")
        try Data("keep".utf8).write(to: other)
        let outcome = try await msr("timeline", folder.path(percentEncoded: false))
        #expect(outcome.status == 0)
        #expect(outcome.errors.isEmpty)
        let file = folder.appending(path: "2026-11-20 12-36-09.otio")
        #expect(outcome.output == file.path(percentEncoded: false) + "\n")
        #expect(try Data(contentsOf: file) == timelineFixture("2026-11-20 12-36-09.otio"))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).sorted()
            == ["2026-11-20 12-36-09.otio", "notes.txt", "recording.json"])
        #expect(try String(contentsOf: other, encoding: .utf8) == "keep")
    }

    @Test func timelineWithoutARecordingManifestExits1NamingItAndWritesNothing() async throws {
        defer { home.remove() }
        let folder = home.url.appending(path: "2026-11-20 12.36.09", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let outcome = try await msr("timeline", folder.path(percentEncoded: false))
        #expect(outcome.status == 1)
        #expect(outcome.errors.hasPrefix("Error: recording.json in "))
        #expect(outcome.errors.contains("cannot be read"))
        #expect(outcome.output.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).isEmpty)
    }

    @Test func timelineOfAFileWithoutAnEndAndNoMediaExits1NamingTheFile() async throws {
        defer { home.remove() }
        let folder = home.url.appending(path: "2026-11-20 12.36.09", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let unfinished = try String(decoding: timelineFixture("recording.json"), as: UTF8.self)
            .replacing(#""end" : 129.7,"#, with: #""end" : null,"#)
        try Data(unfinished.utf8).write(to: folder.appending(path: "recording.json"))
        let outcome = try await msr("timeline", folder.path(percentEncoded: false))
        #expect(outcome.status == 1)
        #expect(outcome.errors.contains("the length of 2026-11-20 12.36.09 Screen 2 - Wacom One 13T.mov cannot be read"))
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "2026-11-20 12-36-09.otio").path(percentEncoded: false)))
    }
}
