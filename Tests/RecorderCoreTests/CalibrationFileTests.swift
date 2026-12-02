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
        #expect(try file.load() == Calibration())
        let razer = Calibration.Microphone(uid: "Razer", name: "Razer", audioInputDelay: 0.004, measured: "2026-12-02")
        let osmo = Calibration.Camera(uniqueID: "Osmo", name: "Osmo", format: "1080×1920 at 30 fps", pictureDelay: 0.185, measured: "2026-12-02")
        try file.save(merging: Calibration(microphones: [razer]))
        try file.save(merging: Calibration(cameras: [osmo]))
        #expect(try file.load() == Calibration(cameras: [osmo], microphones: [razer]))
    }

    @Test func aBrokenFileIsAnErrorNamingTheFile() throws {
        let home = try scratchHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let file = CalibrationFile(homeFolder: home)
        try FileManager.default.createDirectory(at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: file.url)
        let error = #expect(throws: CalibrationFileError.self) { try file.load() }
        #expect(error?.description.contains("calibration.json") == true)
    }
}
