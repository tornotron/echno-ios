import Foundation
import Testing
@testable import EchnoKit

@Suite("Redaction")
struct RedactionTests {

    @Test("A credential never appears whole in a redacted string")
    func neverLeaksWholeValue() {
        let token = "eyJhbGciOiJSUzI1NiJ9.eyJzdWIiOiIxMjM0In0.c2lnbmF0dXJl"
        let redacted = Log.redacted(token)
        #expect(!redacted.contains(token))
        #expect(redacted.count < token.count)
    }

    @Test("Enough survives to tell two credentials apart")
    func staysDistinguishable() {
        let first = Log.redacted("aaaabbbbccccdddd")
        let second = Log.redacted("aaaabbbbccccEEEE")
        #expect(first != second)
    }

    @Test("A value too short to redact safely is replaced entirely")
    func shortValuesFullyMasked() {
        // With 4 visible characters at each end, anything up to 8 characters
        // would be shown in full. Those must be masked, not abbreviated.
        #expect(Log.redacted("short") == "***")
        #expect(Log.redacted("12345678") == "***")
        #expect(Log.redacted("") == "***")
    }

    @Test("The visible window is configurable and respected")
    func honoursVisibleCount() {
        #expect(Log.redacted("abcdefghijklmnop", keeping: 2) == "ab…op")
    }
}
