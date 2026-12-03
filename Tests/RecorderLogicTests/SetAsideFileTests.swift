import Foundation
import Testing
@testable import RecorderLogic

@Suite struct SetAsideFileTests {
    private let folder = FileManager.default.temporaryDirectory
        .appending(path: "SetAsideFileTests-\(UUID().uuidString)", directoryHint: .isDirectory)

    private func written(_ text: String, as name: String = "state.json") throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: name)
        try Data(text.utf8).write(to: url)
        return url
    }

    @Test func theFileIsRenamedBesideItWithTheTimeAndKeptWhole() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try written("garbage")
        let aside = try SetAsideFile.setAside(url, at: Date(timeIntervalSince1970: 1_800_000_000))
        #expect(aside.deletingLastPathComponent() == url.deletingLastPathComponent())
        #expect(aside.lastPathComponent.wholeMatch(of: /state\.json\.set-aside-\d{4}-\d{2}-\d{2}-\d{6}/) != nil)
        #expect(!FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
        #expect(try String(contentsOf: aside, encoding: .utf8) == "garbage")
    }

    @Test func theTimestampFormatIsData() {
        #expect(SetAsideFile.timestampFormat == "yyyy-MM-dd-HHmmss")
    }

    @Test func aNameTakenInTheSameSecondGetsANumber() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let names = try (1...3).map { number in
            try SetAsideFile.setAside(try written("copy \(number)"), at: now).lastPathComponent
        }
        #expect(Set(names).count == 3)
        #expect(names[1] == names[0] + "-2")
        #expect(names[2] == names[0] + "-3")
        #expect(try String(contentsOf: folder.appending(path: names[0]), encoding: .utf8) == "copy 1")
    }

    @Test func theOutcomeSaysWhereTheFileWentOrWhyItStayed() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try written("garbage")
        let said = SetAsideFile.saying(url)
        #expect(said.hasPrefix("was set aside as \(folder.path(percentEncoded: false))"))
        #expect(SetAsideFile.saying(url).hasPrefix("could not be set aside"))
    }

    @Test func aDamagedFileIsReplacedByTheCleanedOneAndTheOriginalKept() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try written("original")
        let sentence = SetAsideFile.replacing(url, with: Data("cleaned".utf8), what: "The state file")
        #expect(try String(contentsOf: url, encoding: .utf8) == "cleaned")
        let aside = try #require(FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .first { $0.lastPathComponent.hasPrefix("state.json.set-aside-") })
        #expect(try String(contentsOf: aside, encoding: .utf8) == "original")
        #expect(sentence == "The state file as it was is kept as \(folder.appending(path: aside.lastPathComponent).path(percentEncoded: false)).")
    }

    /// The original is copied aside before the cleaned file goes over the live one; a failed write leaves the live file.
    @Test func aFailedWriteLeavesTheLiveFileAndNamesTheCopy() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        struct Refused: Error {}
        let url = try written("original")
        let sentence = SetAsideFile.replacing(url, with: Data("cleaned".utf8), what: "The state file") { _, _ in throw Refused() }
        #expect(try String(contentsOf: url, encoding: .utf8) == "original")
        let aside = try #require(FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .first { $0.lastPathComponent.hasPrefix("state.json.set-aside-") })
        #expect(try String(contentsOf: aside, encoding: .utf8) == "original")
        #expect(sentence.contains("could not be replaced by a cleaned one"))
        #expect(sentence.contains(folder.appending(path: aside.lastPathComponent).path(percentEncoded: false)))
    }

    @Test func aMissingFileReadsAsNoFileAndAnOpenFailureThrows() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(try SetAsideFile.contents(of: folder.appending(path: "nothing.json")) == nil)
        try FileManager.default.createDirectory(at: folder.appending(path: "dir.json"), withIntermediateDirectories: true)
        #expect(throws: (any Error).self) { try SetAsideFile.contents(of: folder.appending(path: "dir.json")) }
        #expect(try SetAsideFile.contents(of: try written("x")) == Data("x".utf8))
    }
}
