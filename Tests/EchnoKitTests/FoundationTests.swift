import Foundation
import Testing
@testable import EchnoKit

@Suite("Backend date decoding")
struct DateDecodingTests {

    private struct Wrapper: Decodable { let at: Date }

    private func decode(_ raw: String) throws -> Date {
        let json = Data(#"{"at":"\#(raw)"}"#.utf8)
        return try JSONDecoder.echno.decode(Wrapper.self, from: json).at
    }

    /// Builds the expected instant from components rather than a hand-computed
    /// epoch number — the magic number is exactly the thing most likely to be
    /// wrong, and a wrong constant here would look like a decoder bug.
    private func utc(
        _ year: Int, _ month: Int, _ day: Int,
        _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0
    ) throws -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.second = second
        components.timeZone = TimeZone(secondsFromGMT: 0)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return try #require(calendar.date(from: components))
    }

    @Test("Instant with fractional seconds")
    func fractional() throws {
        let expected = try utc(2026, 9, 6, 14, 23, 5).addingTimeInterval(0.123)
        let date = try decode("2026-09-06T14:23:05.123Z")
        #expect(abs(date.timeIntervalSince(expected)) < 0.001)
    }

    @Test("Instant without fractional seconds")
    func whole() throws {
        let date = try decode("2026-09-06T14:23:05Z")
        #expect(try date == utc(2026, 9, 6, 14, 23, 5))
    }

    @Test("LocalDateTime, no zone, read as UTC")
    func localDateTime() throws {
        let date = try decode("2026-09-06T14:23:05")
        #expect(try date == utc(2026, 9, 6, 14, 23, 5))
    }

    @Test("LocalDate, read as UTC midnight")
    func localDate() throws {
        let date = try decode("2026-09-06")
        #expect(try date == utc(2026, 9, 6))
    }

    @Test("A zoned instant and its unzoned twin agree")
    func zonedAndUnzonedAgree() throws {
        #expect(try decode("2026-09-06T14:23:05Z") == decode("2026-09-06T14:23:05"))
    }

    @Test(
        "A LocalDateTime keeps its fractional seconds, however many digits",
        arguments: ["2026-09-06T14:23:05.1", "2026-09-06T14:23:05.12",
                    "2026-09-06T14:23:05.123", "2026-09-06T14:23:05.123456",
                    "2026-09-06T14:23:05.123456789",
                    // Past the nanosecond precision the backend can emit. Kept
                    // deliberately: the fraction is a decimal, so a longer one
                    // is still an unambiguous instant, and rejecting it would
                    // lose a whole profile over digits below the resolution
                    // anyone can observe. Over-strict date parsing is what
                    // broke this in the first place.
                    "2026-09-06T14:23:05.1234567890"]
    )
    func localDateTimeWithFraction(raw: String) throws {
        // The backend's createdAt and updatedAt are java.time.LocalDateTime,
        // which Jackson writes without a zone and with as many fractional digits
        // as the value has — up to nanoseconds. DateFormatter cannot express a
        // variable-length fraction, so this is parsed in two parts.
        let whole = try utc(2026, 9, 6, 14, 23, 5)
        let parsed = try decode(raw)
        let fraction = Double("0" + raw.drop(while: { $0 != "." })) ?? 0
        #expect(abs(parsed.timeIntervalSince(whole) - fraction) < 0.000_01)
    }

    @Test("A zoned instant with a long fraction is still accepted")
    func zonedWithLongFraction() throws {
        #expect(try decode("2026-09-06T14:23:05.123456789Z")
                .timeIntervalSince(utc(2026, 9, 6, 14, 23, 5)) > 0.12)
    }

    @Test("Digits outside ASCII are not a fraction")
    func nonASCIIFraction() {
        // Character.isNumber is true of Arabic-Indic digits and of vulgar
        // fractions, so the guard says ASCII rather than leaning on Double to
        // reject what it let through.
        #expect(throws: DecodingError.self) { try decode("2026-09-06T14:23:05.١٢٣") }
        #expect(throws: DecodingError.self) { try decode("2026-09-06T14:23:05.½") }
    }

    @Test("An unrecognised format fails loudly")
    func unknownFormat() {
        #expect(throws: DecodingError.self) { try decode("06/09/2026") }
    }

    @Test("A date survives an encode/decode round trip")
    func roundTrip() throws {
        struct Box: Codable { let at: Date }
        let original = try utc(2026, 9, 6, 14, 23, 5)
        let data = try JSONEncoder.echno.encode(Box(at: original))
        let decoded = try JSONDecoder.echno.decode(Box.self, from: data)
        #expect(abs(decoded.at.timeIntervalSince(original)) < 0.001)
    }
}

@Suite("APIError classification")
struct APIErrorTests {

    @Test("Status codes map to the right flags")
    func flags() {
        #expect(APIError(message: "", status: 401).isAuthError)
        #expect(APIError(message: "", status: 403).isAuthError)
        #expect(APIError(message: "", status: 404).isNotFound)
        #expect(APIError(message: "", status: 500).isServerError)
        #expect(!APIError(message: "", status: 200).isServerError)
    }

    @Test("Timeout and network failure stay distinguishable")
    func syntheticStatuses() {
        #expect(APIError.timeout().isTimeout)
        #expect(APIError.network().isNetworkFailure)
        #expect(!APIError.network().isTimeout)
    }

    @Test("A backend error envelope decodes into field errors")
    func envelopeDecoding() throws {
        let json = Data("""
        {"message":"Validation failed","status":400,"errors":{"name":["must not be blank"]}}
        """.utf8)
        let payload = try JSONDecoder.echno.decode(APIErrorPayload.self, from: json)
        #expect(payload.message == "Validation failed")
        #expect(payload.errors?["name"] == ["must not be blank"])
    }
}

@Suite("Token expiry")
struct TokenSetTests {

    @Test("Leeway expires the token early")
    func leeway() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let tokens = TokenSet(
            accessToken: "a",
            refreshToken: "r",
            idToken: nil,
            expiresAt: now.addingTimeInterval(20)
        )
        #expect(tokens.isExpired(now: now, leeway: 30))
        #expect(!tokens.isExpired(now: now, leeway: 5))
    }
}
