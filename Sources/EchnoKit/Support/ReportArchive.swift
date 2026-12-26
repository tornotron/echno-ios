import Foundation

/// The crash and hang reports iOS hands the app, kept on this device until
/// someone shares them.
///
/// The newest few only: a report is of use while the version it is about is
/// still installed. Nothing here is sent anywhere.
public struct ReportArchive: Sendable {

    /// How many reports are kept.
    public static let limit = 10

    private let directory: URL

    /// - Parameter directory: Where the reports are kept. Created when the
    ///   first one is saved.
    public init(directory: URL) {
        self.directory = directory
    }

    /// Keeps a report, and drops the oldest beyond ``limit``.
    ///
    /// - Throws: Whatever the file system says when it cannot be written.
    public func save(_ report: Data, at date: Date) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = "echno-report-\(date.ISO8601Format(.iso8601(timeZone: .gmt).dateSeparator(.omitted).timeSeparator(.omitted)))"
        var url = directory.appending(path: "\(name).json")
        // iOS can hand over several at once, for the same second.
        var copy = 2
        while FileManager.default.fileExists(atPath: url.path()) {
            url = directory.appending(path: "\(name)-\(copy).json")
            copy += 1
        }
        try report.write(to: url, options: .atomic)
        for old in reports().dropFirst(Self.limit) {
            try FileManager.default.removeItem(at: old)
        }
    }

    /// The reports kept, newest first. Empty when there are none.
    public func reports() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        // The time is in the name, so the names are in order of time.
        return
            files
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
}
