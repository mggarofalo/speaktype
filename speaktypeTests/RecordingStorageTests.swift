import XCTest

@testable import speaktype

final class RecordingStorageTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("RecordingStorageTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func writeFile(_ folder: String, _ name: String, _ contents: String) throws -> URL {
        let dir = root.appendingPathComponent(folder)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try Data(contents.utf8).write(to: url)
        return url
    }

    func testSameNameTwiceKeepsBothCopies() throws {
        let first = try writeFile("A", "memo.m4a", "first")
        let second = try writeFile("B", "memo.m4a", "second")
        let recordings = root.appendingPathComponent("Recordings")

        let firstCopy = try RecordingStorage.importCopy(of: first, into: recordings)
        let secondCopy = try RecordingStorage.importCopy(of: second, into: recordings)

        XCTAssertNotEqual(firstCopy, secondCopy)
        XCTAssertEqual(try String(contentsOf: firstCopy, encoding: .utf8), "first")
        XCTAssertEqual(try String(contentsOf: secondCopy, encoding: .utf8), "second")
    }

    func testCopyIsInRecordingsWithImportedPrefixAndOriginalName() throws {
        let source = try writeFile("A", "meeting.mov", "video")
        let recordings = root.appendingPathComponent("Recordings")

        let copy = try RecordingStorage.importCopy(of: source, into: recordings)

        XCTAssertEqual(copy.deletingLastPathComponent().standardizedFileURL,
                       recordings.standardizedFileURL)
        XCTAssertTrue(copy.lastPathComponent.hasPrefix("imported-"))
        XCTAssertTrue(copy.lastPathComponent.hasSuffix("-meeting.mov"))
    }

    func testOriginalIsLeftUntouched() throws {
        let source = try writeFile("A", "memo.m4a", "original")
        let copy = try RecordingStorage.importCopy(
            of: source, into: root.appendingPathComponent("Recordings"))

        try FileManager.default.removeItem(at: copy)

        XCTAssertEqual(try String(contentsOf: source, encoding: .utf8), "original")
    }

    func testLockedSourceGivesDeletableCopy() throws {
        let source = try writeFile("A", "locked.m4a", "audio")
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: source.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: source.path) }

        let copy = try RecordingStorage.importCopy(
            of: source, into: root.appendingPathComponent("Recordings"))

        XCTAssertNoThrow(try FileManager.default.removeItem(at: copy))
    }

    func testShortNameIsKeptWhole() {
        let id = UUID()
        XCTAssertEqual(RecordingStorage.importedFileName(for: "memo.m4a", id: id),
                       "imported-\(id.uuidString)-memo.m4a")
    }

    func testLongNameIsShortenedToFitKeepingExtension() {
        let longName = String(repeating: "語", count: 120) + ".m4a"  // 364 bytes
        let name = RecordingStorage.importedFileName(for: longName)
        XCTAssertLessThanOrEqual(name.utf8.count, RecordingStorage.maxFileNameBytes)
        XCTAssertTrue(name.hasSuffix("語.m4a"))
        XCTAssertTrue(name.hasPrefix("imported-"))
    }

    func testLongNameImports() throws {
        let source = try writeFile("A", String(repeating: "a", count: 240) + ".wav", "audio")
        let copy = try RecordingStorage.importCopy(
            of: source, into: root.appendingPathComponent("Recordings"))
        XCTAssertEqual(try String(contentsOf: copy, encoding: .utf8), "audio")
    }

    func testMissingSourceThrows() {
        let missing = root.appendingPathComponent("nope.m4a")
        XCTAssertThrowsError(try RecordingStorage.importCopy(
            of: missing, into: root.appendingPathComponent("Recordings")))
    }

    func testRecordingsDirectoryIsInApplicationSupport() {
        let dir = RecordingStorage.recordingsDirectory()
        XCTAssertTrue(dir.path.hasSuffix("Application Support/SpeakType/Recordings"))
    }
}

@MainActor
final class FileTranscriptionOutcomeTests: XCTestCase {
    func testTranscriptIsCleaned() {
        XCTAssertEqual(
            FileTranscriptionOutcome.from(rawTranscript: "  hello there [BLANK_AUDIO] "),
            .transcript(WhisperService.normalizedTranscription(from: "  hello there [BLANK_AUDIO] ")))
        XCTAssertEqual(FileTranscriptionOutcome.from(rawTranscript: " hello there "),
                       .transcript("hello there"))
    }

    func testEmptyTranscriptIsNoSpeechFailure() {
        XCTAssertEqual(FileTranscriptionOutcome.from(rawTranscript: "[BLANK_AUDIO]"),
                       .failure("No speech detected"))
    }

    func testImportFailureNamesTheFile() {
        let error = CocoaError(.fileReadNoPermission)
        guard case .failure(let message) = FileTranscriptionOutcome.importFailure(
            fileName: "memo.m4a", error: error) else { return XCTFail("expected failure") }
        XCTAssertTrue(message.hasPrefix("Couldn't import memo.m4a: "))
    }
}
