import Foundation
import Testing
@testable import EchnoKit

// A body that will not decode is described in a log anyone can read, such as one
// collected from the phone. A `DecodingError` carries the value that failed, so
// the description is built from the field and the kind of failure instead.

private struct Person: Decodable {
    let name: String
    let dateOfBirth: Date
}

@Suite("Describing a body that would not decode")
struct DecodingSummaryTests {

    private func summary(of json: String) throws -> String {
        let error = #expect(throws: DecodingError.self) {
            _ = try JSONDecoder.echno.decode([Person].self, from: Data(json.utf8))
        }
        return ResponseBody.summary(of: try #require(error))
    }

    @Test("A date that will not parse is named, and its value is not")
    func hidesTheValue() throws {
        let summary = try summary(of: #"[{"name": "Ravi", "dateOfBirth": "14/08/1991"}]"#)
        #expect(!summary.contains("1991"))
        #expect(summary.contains("dateOfBirth"))
    }

    @Test("A missing field is named, with the place it was missing from")
    func namesAMissingField() throws {
        let summary = try summary(of: #"[{"dateOfBirth": "1991-08-14"}]"#)
        #expect(summary == "missing name at 0")
    }

    @Test("A value of the wrong type names the type that was expected")
    func namesTheExpectedType() throws {
        let summary = try summary(of: #"[{"name": 7, "dateOfBirth": "1991-08-14"}]"#)
        #expect(summary == "expected String at 0.name")
    }

    @Test("A body that is not JSON is unreadable at the top level")
    func notJSON() throws {
        #expect(try summary(of: "<html>") == "unreadable value at the top level")
    }

    @Test("Any other error is described by its domain and code, never its address")
    func otherErrors() {
        // A failed request carries its URL, and a URL can carry a search.
        let error = URLError(.badURL, userInfo: [NSURLErrorFailingURLStringErrorKey: "https://example.invalid/?search=Ravi"])
        #expect(ResponseBody.summary(of: error) == "\(NSURLErrorDomain) \(URLError.Code.badURL.rawValue)")
    }
}
