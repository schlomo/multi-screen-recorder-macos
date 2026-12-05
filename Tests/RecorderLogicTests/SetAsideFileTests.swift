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
        #expect(said.succeeded)
        #expect(said.sentence.hasPrefix("was set aside as \(folder.path(percentEncoded: false))"))
        let again = SetAsideFile.saying(url)
        #expect(!again.succeeded)
        #expect(again.sentence.hasPrefix("could not be set aside"))
    }

    private func asides() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("state.json.set-aside-") }
    }

    @Test func aDamagedFileIsReplacedByTheCleanedOneAndTheOriginalKept() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try written("original")
        let replacement = SetAsideFile.replacing(url, original: Data("original".utf8), with: Data("cleaned".utf8), what: "The state file")
        #expect(try String(contentsOf: url, encoding: .utf8) == "cleaned")
        let aside = try #require(asides().first)
        #expect(try String(contentsOf: aside, encoding: .utf8) == "original")
        #expect(replacement == .init(
            sentence: "The state file as it was is kept as \(folder.appending(path: aside.lastPathComponent).path(percentEncoded: false)).",
            isCleaned: true))
    }

    @Test func aNameTakenTakesTheNextNumberWithoutOverwriting() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try written("original")
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let first = try SetAsideFile.setAside(try written("first"), at: now)
        try Data("second".utf8).write(to: folder.appending(path: first.lastPathComponent + "-2"))
        _ = SetAsideFile.replacing(url, original: Data("original".utf8), with: Data("cleaned".utf8), what: "The state file", at: now)
        #expect(try String(contentsOf: first, encoding: .utf8) == "first")
        #expect(try String(contentsOf: folder.appending(path: first.lastPathComponent + "-2"), encoding: .utf8) == "second")
        #expect(try String(contentsOf: folder.appending(path: first.lastPathComponent + "-3"), encoding: .utf8) == "original")
    }

    /// A name taken between looking and writing is retried with the next number of the same name, never `-2-2`.
    @Test func aNameTakenWhileWritingTakesTheNextNumberOfTheBaseName() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try written("original")
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let first = try SetAsideFile.setAside(try written("first"), at: now)
        var tried: [String] = []
        var raced = false
        _ = SetAsideFile.replacing(
            url, original: Data("original".utf8), with: Data("cleaned".utf8), what: "The state file", at: now,
            writeAside: { data, location in
                tried.append(location.lastPathComponent)
                if !raced {
                    raced = true
                    throw CocoaError(.fileWriteFileExists)
                }
                try data.write(to: location, options: .withoutOverwriting)
            })
        #expect(tried == [first.lastPathComponent, first.lastPathComponent + "-2"])
        #expect(try String(contentsOf: folder.appending(path: first.lastPathComponent + "-2"), encoding: .utf8) == "original")
        #expect(try String(contentsOf: url, encoding: .utf8) == "cleaned")
    }

    /// A failed write of the live file leaves it, and the sentence names the copy.
    @Test func aFailedWriteLeavesTheLiveFileAndNamesTheCopy() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        struct Refused: Error {}
        let url = try written("original")
        let replacement = SetAsideFile.replacing(url, original: Data("original".utf8), with: Data("cleaned".utf8), what: "The state file") { _, _ in throw Refused() }
        #expect(try String(contentsOf: url, encoding: .utf8) == "original")
        let aside = try #require(asides().first)
        #expect(!replacement.isCleaned)
        #expect(replacement.sentence.contains("could not be replaced by a cleaned one"))
        #expect(replacement.sentence.contains(folder.appending(path: aside.lastPathComponent).path(percentEncoded: false)))
    }

    /// No copy aside, no write over the live file.
    @Test func aFailedAsideWriteMeansNoCleanAndNoWriteOverTheLiveFile() throws {
        let url = try written("original")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path(percentEncoded: false))
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path(percentEncoded: false))
            try? FileManager.default.removeItem(at: folder)
        }
        var written = false
        let replacement = SetAsideFile.replacing(url, original: Data("original".utf8), with: Data("cleaned".utf8), what: "The state file") { _, _ in written = true }
        #expect(!written)
        #expect(!replacement.isCleaned)
        #expect(replacement.sentence.hasPrefix("The state file could not be written aside, so it was not cleaned ("))
        #expect(try String(contentsOf: url, encoding: .utf8) == "original")
    }

    @Test func aMissingFileReadsAsNoFileAndAnOpenFailureThrows() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(try SetAsideFile.contents(of: folder.appending(path: "nothing.json")) == nil)
        try FileManager.default.createDirectory(at: folder.appending(path: "dir.json"), withIntermediateDirectories: true)
        #expect(throws: (any Error).self) { try SetAsideFile.contents(of: folder.appending(path: "dir.json")) }
        #expect(try SetAsideFile.contents(of: try written("x")) == Data("x".utf8))
    }
}
