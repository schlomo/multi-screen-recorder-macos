import Foundation
import Testing
@testable import RecorderCore
import RecorderLogic

@Suite struct StateFileTests {
    private func scratchHome() throws -> URL {
        let home = FileManager.default.temporaryDirectory.appending(path: "state-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        return home
    }

    @Test func theFileLivesNextToTheSettingsFile() throws {
        let home = try scratchHome()
        defer { try? FileManager.default.removeItem(at: home) }
        #expect(StateFile(homeFolder: home).url == home.appending(path: "Library/Application Support/Multi Screen Recorder/state.json"))
    }

    @Test func aMissingFileMeansNothingOfferedYet() throws {
        let home = try scratchHome()
        defer { try? FileManager.default.removeItem(at: home) }
        #expect(StateFile(homeFolder: home).load() == .init(state: .empty, notes: []))
    }

    @Test func savedStateIsLoadedAgain() throws {
        let home = try scratchHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let file = StateFile(homeFolder: home)
        let state = AppState(lastOfferedCrashReport: "msr-2026-11-14-212425.ips")
        try file.save(state)
        #expect(file.load().state == state)
    }

    @Test func anUnreadableFileIsSetAsideAndTheAppStartsFresh() throws {
        let home = try scratchHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let file = StateFile(homeFolder: home)
        try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: file.url)
        let read = file.load()
        let aside = try #require(FileManager.default.contentsOfDirectory(at: file.url.deletingLastPathComponent(), includingPropertiesForKeys: nil)
            .first { $0.lastPathComponent.hasPrefix("state.json.set-aside-") })
        #expect(read.state == .empty)
        #expect(read.notes == ["The app's memory of past recordings could not be read and was set aside as \(file.url.deletingLastPathComponent().appending(path: aside.lastPathComponent).path(percentEncoded: false))."])
        #expect(try String(contentsOf: aside, encoding: .utf8) == "not json")
        #expect(file.load() == .init(state: .empty, notes: []))
    }

    @Test func aDamagedEntryIsToldOnceAndTheFileKeepsTheRest() throws {
        let home = try scratchHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let file = StateFile(homeFolder: home)
        try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"lastOfferedCrashReport": "a.ips", "lastRecording": 7}"#.utf8).write(to: file.url)
        let first = file.load()
        #expect(first.state == AppState(lastOfferedCrashReport: "a.ips"))
        let aside = try #require(FileManager.default.contentsOfDirectory(at: file.url.deletingLastPathComponent(), includingPropertiesForKeys: nil)
            .first { $0.lastPathComponent.hasPrefix("state.json.set-aside-") })
        #expect(first.notes.first == "The app's memory of the last recording could not be read and was dropped (it is not an object).")
        #expect(first.notes.last == "The state file as it was is kept as \(file.url.deletingLastPathComponent().appending(path: aside.lastPathComponent).path(percentEncoded: false)).")
        #expect(try String(contentsOf: aside, encoding: .utf8) == #"{"lastOfferedCrashReport": "a.ips", "lastRecording": 7}"#)
        #expect(file.load() == .init(state: AppState(lastOfferedCrashReport: "a.ips"), notes: []))
    }

    @Test func aFailedWriteIsAReadableError() throws {
        let home = try scratchHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let file = StateFile(homeFolder: home)
        // A plain file where the Library folder must be, so the folder cannot be created.
        try Data().write(to: home.appending(path: "Library"))
        let error = #expect(throws: StateFileError.self) { try file.save(.empty) }
        let message = error?.localizedDescription ?? ""
        #expect(message.contains("state.json"))
        #expect(!message.contains("Error Domain="))
    }

    @Test func anUpdateKeepsWhatItDoesNotChange() throws {
        let home = try scratchHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let file = StateFile(homeFolder: home)
        try file.save(AppState(lastOfferedCrashReport: "msr-2026-11-14-212425.ips"))
        try file.update { $0.recorded(folder: "/r", result: .problems, noticeWanted: true) }
        #expect(file.load().state == AppState(
            lastOfferedCrashReport: "msr-2026-11-14-212425.ips",
            lastRecording: AppState.LastRecording(folder: "/r", result: .problems, noticeWanted: true)))
    }

    /// The app saves after its own load, as `update` does: a save never overwrites a damaged original either.
    @Test func aSaveDoesNotOverwriteADamagedOriginalThatCannotBeSetAside() throws {
        let home = try scratchHome()
        let file = StateFile(homeFolder: home)
        let folder = file.url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let original = #"{"lastRecording": 7}"#
        try Data(original.utf8).write(to: file.url)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path(percentEncoded: false))
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path(percentEncoded: false))
            try? FileManager.default.removeItem(at: home)
        }
        #expect(file.load().damagedOriginalRemains)
        let error = #expect(throws: StateFileError.self) { try file.save(AppState(lastOfferedCrashReport: "x")) }
        #expect(error?.problem.contains("not overwritten") == true)
        #expect(try String(contentsOf: file.url, encoding: .utf8) == original)
    }

    @Test func anUpdateDoesNotOverwriteADamagedOriginalThatCannotBeSetAside() throws {
        let home = try scratchHome()
        let file = StateFile(homeFolder: home)
        let folder = file.url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let original = #"{"lastRecording": 7}"#
        try Data(original.utf8).write(to: file.url)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path(percentEncoded: false))
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path(percentEncoded: false))
            try? FileManager.default.removeItem(at: home)
        }
        let error = #expect(throws: StateFileError.self) { try file.update { $0 } }
        #expect(error?.problem.contains("not overwritten") == true)
        #expect(try String(contentsOf: file.url, encoding: .utf8) == original)
    }
}
