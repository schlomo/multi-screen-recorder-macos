import Foundation
import Testing
@testable import RecorderCore
import RecorderLogic

@Suite struct CalibrationFileTests {
    private func scratchHome() throws -> URL {
        let home = FileManager.default.temporaryDirectory.appending(path: "calibration-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        return home
    }

    @Test func aMissingFileMeansNothingCalibratedAndASaveMergesIntoTheFile() throws {
        let home = try scratchHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let file = CalibrationFile(homeFolder: home)
        #expect(file.url == home.appending(path: "Library/Application Support/Multi Screen Recorder/calibration.json"))
        #expect(file.load() == .init(calibration: Calibration(), notes: []))
        let razer = Calibration.Microphone(uid: "Razer", name: "Razer", audioInputDelay: 0.004, measured: "2026-12-02")
        let osmo = Calibration.Camera(uniqueID: "Osmo", name: "Osmo", format: "1080×1920 at 30 fps", pictureDelay: 0.185, measured: "2026-12-02")
        try file.save(merging: Calibration(microphones: [razer]))
        try file.save(merging: Calibration(cameras: [osmo]))
        #expect(file.load().calibration == Calibration(cameras: [osmo], microphones: [razer]))
    }

    private func asideFiles(of file: CalibrationFile) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: file.url.deletingLastPathComponent(), includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("calibration.json.set-aside-") }
    }

    @Test func anUnreadableFileIsSetAsideAndCountsAsNoCalibration() throws {
        let home = try scratchHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let file = CalibrationFile(homeFolder: home)
        try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: file.url)
        let read = file.load()
        let aside = try #require(asideFiles(of: file).first)
        #expect(read.calibration == Calibration())
        #expect(read.notes == ["The calibration file could not be read and was set aside as \(file.url.deletingLastPathComponent().appending(path: aside.lastPathComponent).path(percentEncoded: false)); calibrate again."])
        #expect(try String(contentsOf: aside, encoding: .utf8) == "not json")
        #expect(!FileManager.default.fileExists(atPath: file.url.path(percentEncoded: false)))
        #expect(file.load() == .init(calibration: Calibration(), notes: []))
    }

    @Test func aDamagedEntryIsToldOnceTheOriginalSetAsideAndACleanedFileWritten() throws {
        let home = try scratchHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let file = CalibrationFile(homeFolder: home)
        try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let original = #"{"microphones": [{"uid": "R", "name": "Razer", "audioInputDelay": 2, "measured": "d"}]}"#
        try Data(original.utf8).write(to: file.url)
        let first = file.load()
        let aside = try #require(asideFiles(of: file).first)
        #expect(first.notes.count == 2)
        #expect(first.notes.last == "The calibration file as it was is kept as \(file.url.deletingLastPathComponent().appending(path: aside.lastPathComponent).path(percentEncoded: false)).")
        #expect(try String(contentsOf: aside, encoding: .utf8) == original)
        #expect(file.load() == .init(calibration: Calibration(), notes: []))
        #expect(try asideFiles(of: file).count == 1)
    }

    @Test func aCalibrationRunMergesOverADamagedEntryAndNeverRefuses() throws {
        let home = try scratchHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let file = CalibrationFile(homeFolder: home)
        let razer = Calibration.Microphone(uid: "Razer", name: "Razer", audioInputDelay: 0.004, measured: "2026-12-02")
        let bad = Calibration.Camera(uniqueID: "Osmo", name: "Osmo", format: "f", pictureDelay: 2, measured: "d")
        try file.save(merging: Calibration(cameras: [bad], microphones: [razer]))
        let osmo = Calibration.Camera(uniqueID: "Osmo", name: "Osmo", format: "f", pictureDelay: 0.185, measured: "2026-12-03")
        let notes = try file.save(merging: Calibration(cameras: [osmo]))
        #expect(notes.count == 2)
        #expect(file.load() == .init(calibration: Calibration(cameras: [osmo], microphones: [razer]), notes: []))
    }

    @Test func aCalibrationRunOverAnUnreadableFileSetsItAsideAndWritesAFreshOne() throws {
        let home = try scratchHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let file = CalibrationFile(homeFolder: home)
        try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("[1]".utf8).write(to: file.url)
        let razer = Calibration.Microphone(uid: "Razer", name: "Razer", audioInputDelay: 0.004, measured: "2026-12-02")
        try file.save(merging: Calibration(microphones: [razer]))
        #expect(file.load().calibration == Calibration(microphones: [razer]))
        #expect(try asideFiles(of: file).count == 1)
    }

    @Test func anUnknownEntryIsNamedWhenTheFileIsCleaned() throws {
        let home = try scratchHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let file = CalibrationFile(homeFolder: home)
        try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"future": 1, "cameras": [5]}"#.utf8).write(to: file.url)
        let notes = file.load().notes
        #expect(notes.count == 3)
        #expect(notes[1] == "Unknown entry future dropped from the calibration file.")
    }

    /// The folder cannot take the copy: nothing is cleaned, no unknown entry is said dropped, and a save does not overwrite.
    @Test func aDamagedOriginalThatCannotBeSetAsideIsNeitherCleanedNorOverwritten() throws {
        let home = try scratchHome()
        let file = CalibrationFile(homeFolder: home)
        let folder = file.url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let original = #"{"future": 1, "cameras": [5]}"#
        try Data(original.utf8).write(to: file.url)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path(percentEncoded: false))
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path(percentEncoded: false))
            try? FileManager.default.removeItem(at: home)
        }
        let read = file.load()
        #expect(read.notes.count == 2)
        #expect(read.notes.last?.contains("could not be written aside, so it was not cleaned") == true)
        #expect(!read.notes.contains { $0.contains("Unknown entry") })
        let error = #expect(throws: CalibrationFileError.self) { try file.save(merging: Calibration()) }
        #expect(error?.problem.contains("not overwritten") == true)
        #expect(try String(contentsOf: file.url, encoding: .utf8) == original)
    }
}
