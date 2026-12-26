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

    private var manifest: [String: Any] {
        get throws { try propertyList("echno-ios/PrivacyInfo.xcprivacy") }
    }

    @Test("The app declares it uses no non-exempt encryption")
    func declaresExportCompliance() throws {
        // HTTPS through URLSession and the Keychain are exempt; the app
        // implements no cryptography of its own.
        let plist = try propertyList("Config/Info.plist")
        #expect(plist["ITSAppUsesNonExemptEncryption"] as? Bool == false)
    }

    @Test("The privacy manifest declares no tracking and no tracking domains")
    func declaresNoTracking() throws {
        let manifest = try manifest
        #expect(manifest["NSPrivacyTracking"] as? Bool == false)
        #expect((manifest["NSPrivacyTrackingDomains"] as? [String])?.isEmpty == true)
    }

    @Test("The privacy manifest gives a reason for using UserDefaults")
    func declaresUserDefaults() throws {
        // LastOrganizationPreference uses it. An upload without this is refused.
        let entries = try #require(try manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let defaults = entries.first {
            $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryUserDefaults"
        }
        #expect(defaults?["NSPrivacyAccessedAPITypeReasons"] as? [String] == ["CA92.1"])
    }

    @Test("Every collected data type is linked to the account, not tracked, and has a purpose")
    func collectedDataIsWellFormed() throws {
        let entries = try #require(try manifest["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
        #expect(!entries.isEmpty)
        for entry in entries {
            let type = try #require(entry["NSPrivacyCollectedDataType"] as? String)
            #expect(type.hasPrefix("NSPrivacyCollectedDataType"), "\(type)")
            #expect(entry["NSPrivacyCollectedDataTypeLinked"] as? Bool == true, "\(type)")
            #expect(entry["NSPrivacyCollectedDataTypeTracking"] as? Bool == false, "\(type)")
            let purposes = try #require(entry["NSPrivacyCollectedDataTypePurposes"] as? [String], "\(type)")
            #expect(!purposes.isEmpty, "\(type)")
        }
    }

    @Test("The privacy manifest declares what registration sends")
    func declaresRegistrationData() throws {
        // RegisterView sends name, username, email, phone and gender, and the
        // backend keeps them on the account. Gender has no category of its
        // own, so it is "other data types".
        let entries = try #require(try manifest["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
        let declared = Set(entries.compactMap { $0["NSPrivacyCollectedDataType"] as? String })
        let registration = Set(
            ["Name", "EmailAddress", "PhoneNumber", "UserID", "OtherDataTypes"]
                .map { "NSPrivacyCollectedDataType\($0)" }
        )
        #expect(registration.isSubset(of: declared), "missing \(registration.subtracting(declared).sorted())")
    }
}
