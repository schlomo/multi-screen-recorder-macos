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
        #expect(file.load().notes.count == 2)
        let osmo = Calibration.Camera(uniqueID: "Osmo", name: "Osmo", format: "f", pictureDelay: 0.185, measured: "2026-12-03")
        try file.save(merging: Calibration(cameras: [osmo]))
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
}
