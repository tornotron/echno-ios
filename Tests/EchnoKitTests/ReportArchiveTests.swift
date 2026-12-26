import Foundation
import Testing
@testable import EchnoKit

@Suite("Report archive")
struct ReportArchiveTests {

    private let directory = FileManager.default.temporaryDirectory.appending(path: "reports-\(UUID().uuidString)")
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func contents(_ archive: ReportArchive) throws -> [String] {
        try archive.reports().map { String(decoding: try Data(contentsOf: $0), as: UTF8.self) }
    }

    @Test("Nothing saved is no reports, not an error")
    func startsEmpty() {
        #expect(ReportArchive(directory: directory).reports().isEmpty)
    }

    @Test("Reports come back newest first")
    func newestFirst() throws {
        let archive = ReportArchive(directory: directory)
        try archive.save(Data("older".utf8), at: start)
        try archive.save(Data("newer".utf8), at: start.addingTimeInterval(60))
        #expect(try contents(archive) == ["newer", "older"])
    }

    @Test("Two reports of the same second are both kept")
    func sameSecond() throws {
        let archive = ReportArchive(directory: directory)
        try archive.save(Data("one".utf8), at: start)
        try archive.save(Data("two".utf8), at: start)
        #expect(try Set(contents(archive)) == ["one", "two"])
    }

    @Test("Only the newest reports are kept")
    func dropsTheOldest() throws {
        let archive = ReportArchive(directory: directory)
        let all = ReportArchive.limit + 3
        for index in 0..<all {
            try archive.save(Data("\(index)".utf8), at: start.addingTimeInterval(Double(index)))
        }
        #expect(try contents(archive) == (3..<all).reversed().map { "\($0)" })
    }
}
