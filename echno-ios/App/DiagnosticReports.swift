import EchnoKit
import Foundation
import MetricKit
import os

/// Keeps the crash and hang reports iOS makes about this app.
///
/// iOS hands them over at the next launch, on a thread of its own. That is why
/// this is `nonisolated`: the app target puts everything on the main actor
/// unless told otherwise, and being called off it would stop the app.
///
/// `MetricManager` replaces this API from iOS 27. The app still supports
/// iOS 18, and the old one goes on working.
nonisolated final class DiagnosticReports: NSObject, MXMetricManagerSubscriber, Sendable {

    static let shared = DiagnosticReports()

    /// In Application Support: the system may empty Caches, and a report is
    /// not something to show in Files.
    static let archive = ReportArchive(directory: .applicationSupportDirectory.appending(path: "Reports"))

    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "echno-ios", category: "diagnostics")

    /// Starts listening. Once, at launch, so nothing waiting is missed.
    func start() {
        MXMetricManager.shared.add(self)
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            let crashes = payload.crashDiagnostics?.count ?? 0
            let hangs = payload.hangDiagnostics?.count ?? 0
            log.error("iOS reported \(crashes, privacy: .public) crashes and \(hangs, privacy: .public) hangs")
            do {
                try Self.archive.save(payload.jsonRepresentation(), at: payload.timeStampEnd)
            } catch {
                log.error("A report could not be kept: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
