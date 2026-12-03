import Foundation
import Testing
@testable import RecorderLogic

@Suite struct UnreadableFileTests {
    private let folder = FileManager.default.temporaryDirectory
        .appending(path: "UnreadableFileTests-\(UUID().uuidString)", directoryHint: .isDirectory)

    private func written(_ text: String, as name: String = "state.json") throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: name)
        try Data(text.utf8).write(to: url)
        return url
    }

    @Test func theFileIsRenamedBesideItWithTheTimeAndKeptWhole() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try written("garbage")
        let aside = try UnreadableFile.setAside(url, at: Date(timeIntervalSince1970: 1_800_000_000))
        #expect(aside.deletingLastPathComponent() == url.deletingLastPathComponent())
        #expect(aside.lastPathComponent.wholeMatch(of: /state\.json\.unreadable-\d{4}-\d{2}-\d{2}-\d{6}/) != nil)
        #expect(!FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
        #expect(try String(contentsOf: aside, encoding: .utf8) == "garbage")
    }

    @Test func theTimestampFormatIsData() {
        #expect(UnreadableFile.timestampFormat == "yyyy-MM-dd-HHmmss")
    }

    @Test func theOutcomeSaysWhereTheFileWentOrWhyItStayed() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try written("garbage")
        let said = UnreadableFile.setAsideSaying(url)
        #expect(said.hasPrefix("was set aside as \(folder.path(percentEncoded: false))"))
        #expect(UnreadableFile.setAsideSaying(url).hasPrefix("could not be set aside"))
    }
}
