import Foundation
import Testing

// F-20: two files App Store Connect reads from the app bundle, and neither is
// checked by the build. Info.plist's export-compliance answer is read on every
// upload, and without it each build waits in TestFlight until someone answers
// the encryption question by hand. The privacy manifest is copied as a plain
// resource: a malformed one builds and installs, and is rejected only at
// upload, or merged into a privacy report that says something it should not.

@Suite("App Store metadata")
struct AppStoreMetadataTests {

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

    private func propertyList(_ path: String) throws -> [String: Any] {
        let data = try Data(contentsOf: repositoryRoot().appending(path: path))
        let raw = try PropertyListSerialization.propertyList(from: data, format: nil)
        return try #require(raw as? [String: Any], "\(path) is not a dictionary")
    }

    @Test("The app declares it uses no non-exempt encryption")
    func declaresExportCompliance() throws {
        // HTTPS through URLSession and the Keychain are exempt; the app
        // implements no cryptography of its own.
        let plist = try propertyList("Config/Info.plist")
        #expect(plist["ITSAppUsesNonExemptEncryption"] as? Bool == false)
    }
}
