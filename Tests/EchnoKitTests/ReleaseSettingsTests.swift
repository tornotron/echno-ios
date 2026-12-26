import Foundation
import Testing

// What `.github/workflows/release.yml` hands to `xcodebuild -exportArchive`.
// Nothing reads it until a tag is pushed, so a wrong value would first be
// seen in a release.

@Suite("Release settings")
struct ReleaseSettingsTests {

    private func exportOptions(file: StaticString = #filePath) throws -> [String: Any] {
        let root = URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appending(path: "Config/ExportOptions.plist"))
        let raw = try PropertyListSerialization.propertyList(from: data, format: nil)
        return try #require(raw as? [String: Any])
    }

    @Test("An export uploads to App Store Connect, with its symbols")
    func uploadsWithSymbols() throws {
        let options = try exportOptions()
        #expect(options["method"] as? String == "app-store-connect")
        #expect(options["destination"] as? String == "upload")
        #expect(options["uploadSymbols"] as? Bool == true)
    }

    @Test("Xcode does not pick a build number of its own")
    func keepsTheBuildNumber() throws {
        #expect(try exportOptions()["manageAppVersionAndBuildNumber"] as? Bool == false)
    }
}
