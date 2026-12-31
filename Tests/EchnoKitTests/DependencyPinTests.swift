import Foundation
import Testing

// The package's dependencies are pinned by committed Package.resolved
// files, and there are two. SwiftPM writes one at the repository root, read by
// `swift test` and `Scripts/sync-openapi.sh`; Xcode writes its own inside the
// project, read by `xcodebuild` and every build in the IDE. Each tool resolves
// on its own, so they can disagree without either failing — and then the app
// is built against a different swift-openapi-runtime than the one the tests
// ran against, or a different generator than the one that wrote EchnoAPI.

@Suite("Dependency pins")
struct DependencyPinTests {

    private struct Pin: Equatable, CustomStringConvertible {
        let version: String?
        let revision: String
        var description: String { "\(version ?? "unversioned") @ \(revision.prefix(10))" }
    }

    /// Walks up from this file to the repository root, so the test does not
    /// depend on the working directory `swift test` runs in.
    private func repositoryRoot(file: StaticString = #filePath) throws -> URL {
        var directory = URL(fileURLWithPath: "\(file)").deletingLastPathComponent()
        while directory.path != "/" {
            if FileManager.default.fileExists(atPath: directory.appending(path: "Package.swift").path) {
                return directory
            }
            directory.deleteLastPathComponent()
        }
        throw CocoaError(.fileNoSuchFile)
    }

    private func pins(at url: URL) throws -> [String: Pin] {
        let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
        let entries = try #require((raw as? [String: Any])?["pins"] as? [[String: Any]])
        var pins: [String: Pin] = [:]
        for entry in entries {
            let identity = try #require(entry["identity"] as? String)
            let state = try #require(entry["state"] as? [String: Any])
            pins[identity] = Pin(
                version: state["version"] as? String,
                revision: try #require(state["revision"] as? String)
            )
        }
        return pins
    }

    @Test("Xcode and SwiftPM agree on app dependency revisions")
    func lockFilesAgree() throws {
        let root = try repositoryRoot()
        let swiftPM = try pins(at: root.appending(path: "Package.resolved"))
        let xcode = try pins(
            at: root.appending(
                path: "echno-ios.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
            ))

        // Xcode can omit the generator and its transitive dependencies.
        // Require the app graph and compare every pin Xcode actually uses.
        let required: Set<String> = [
            "swift-openapi-runtime", "swift-openapi-urlsession", "swift-http-types", "swift-collections",
        ]
        #expect(required.isSubset(of: xcode.keys))
        #expect(swiftPM["swift-openapi-generator"] != nil)
        for (identity, pin) in xcode {
            #expect(swiftPM[identity] == pin, "Dependency mismatch for \(identity)")
        }
    }
}
