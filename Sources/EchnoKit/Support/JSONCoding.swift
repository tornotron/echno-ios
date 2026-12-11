import Foundation

// `JSONDecoder`, `JSONEncoder` and `DateFormatter` are `Sendable` in the
// current SDK, so they need no annotation. `ISO8601DateFormatter` is not, and
// Swift 6 rejects it as a shared `static let` — the two below carry
// `nonisolated(unsafe)` to assert what is actually true of them: each is fully
// configured inside its initialiser and only ever read afterwards, which
// Foundation documents as safe for concurrent use.
//
// Building a coder per call would sidestep the annotation but is not free —
// decoding is on the hot path of every list screen. If one of these ever needs
// reconfiguring at runtime it must move behind an actor rather than be mutated
// in place.

/// The single decoder every service uses.
///
/// Do not build per-call decoders: date handling has to be identical everywhere
/// or two modules will disagree about the same timestamp.
extension JSONDecoder {
    public static let echno: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom(EchnoDate.decode)
        return decoder
    }()
}

/// The matching encoder.
extension JSONEncoder {
    public static let echno: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom(EchnoDate.encode)
        return encoder
    }()
}

/// Date handling for the Spring Boot backend.
///
/// The backend is not uniform: `Instant` fields serialise with fractional
/// seconds and a `Z`, `LocalDateTime` fields serialise without a zone, and
/// `LocalDate` fields are a plain `yyyy-MM-dd`. Decoding tries each in turn
/// rather than failing a whole payload on the first mismatch.
public enum EchnoDate {

    /// `2026-09-06T14:23:05.123Z` — `Instant`.
    public nonisolated(unsafe) static let iso8601Fractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    /// `2026-09-06T14:23:05Z` — `Instant` without fractional seconds.
    public nonisolated(unsafe) static let iso8601: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    /// `2026-09-06T14:23:05` — `LocalDateTime`, no zone. Read as UTC.
    ///
    /// The value carries no zone, so UTC is an assumption about the server,
    /// and it holds for every field that reaches the app today. The backend's
    /// `createdAt` and `updatedAt` are written by Hibernate's
    /// `@CreationTimestamp` and `@UpdateTimestamp`, and `approvedAt` and the
    /// like by `LocalDateTime.now()`. Both use the JVM's default zone. The
    /// backend sets neither `user.timezone` nor `TZ`, nor
    /// `hibernate.jdbc.time_zone`, and runs on `eclipse-temurin:21-jre-jammy`.
    /// That image has no zone configured, so the JVM's default is UTC. The
    /// staging deployment's backend environment and compose file set no `TZ`
    /// and mount no `/etc/localtime`. Checked against echno-backend
    /// `57ae7dd4` and echno-deployment `40c0142b`.
    ///
    /// That is a default, not a setting: a `TZ=Asia/Kolkata` on the deployment
    /// would move every timestamp 5 h 30 m with no change to the contract.
    /// The backend is asked to pin it (backend-mobile-api-gaps #23).
    ///
    /// TODO(attendance port): not every `LocalDateTime` is a UTC instant.
    /// Attendance clock events, check-ins and movement records are the site's
    /// wall-clock time, so the backend rejects an offset on them. Read through
    /// this formatter, a 09:00 check-in would show as 14:30 on a phone in
    /// India. Decode those fields as wall-clock date components, not a `Date`,
    /// and send them back without a zone. ``encode(_:_:)`` writes a `Z`, which
    /// the backend rejects for those fields.
    public static let localDateTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter
    }()

    /// `2026-09-06` — `LocalDate`. Read as UTC midnight.
    public static let localDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    static func decode(_ decoder: any Decoder) throws -> Date {
        let raw = try decoder.singleValueContainer().decode(String.self)
        if let date = parse(raw) { return date }
        throw DecodingError.dataCorrupted(
            .init(
                codingPath: decoder.codingPath,
                debugDescription: "Unrecognised date format: \(raw)"
            )
        )
    }

    /// Parses any of the four shapes the backend emits, or `nil`.
    static func parse(_ raw: String) -> Date? {
        if let date = iso8601Fractional.date(from: raw) { return date }
        if let date = iso8601.date(from: raw) { return date }
        if let date = localDateTime.date(from: raw) { return date }
        if let date = localDate.date(from: raw) { return date }
        return unzonedWithFraction(raw)
    }

    /// `2026-09-06T14:23:05.123456789` — a `LocalDateTime` carrying a fraction.
    ///
    /// The backend's `createdAt` and `updatedAt` are `java.time.LocalDateTime`,
    /// which Jackson writes with no zone and with as many fractional digits as
    /// the value happens to have — one to nine, nanoseconds being the limit of
    /// the type. `DateFormatter` cannot express a variable-length fraction:
    /// `SSS` means exactly three, so anything else fails and the whole response
    /// is rejected as corrupt.
    ///
    /// So the fraction is split off and added back as a `TimeInterval`, which
    /// works for any number of digits — including more than nine. That is not
    /// an oversight: nine is what this backend emits today, not a property of
    /// the format, and a decimal fraction stays unambiguous however long it
    /// runs. Rejecting a longer one would lose the whole response over digits
    /// below any resolution that matters, which is the same over-strictness
    /// that broke this to begin with.
    private static func unzonedWithFraction(_ raw: String) -> Date? {
        guard let dot = raw.firstIndex(of: "."), !raw.hasSuffix("Z") else { return nil }
        let digits = raw[raw.index(after: dot)...]
        guard !digits.isEmpty, digits.allSatisfy(\.isASCII), digits.allSatisfy(\.isNumber)
        else { return nil }
        guard let whole = localDateTime.date(from: String(raw[..<dot])) else { return nil }
        // "123" is 0.123 seconds and "123456789" is 0.123456789 — the digits are
        // a decimal fraction, not a count of any fixed unit.
        guard let fraction = Double("0.\(digits)") else { return nil }
        return whole.addingTimeInterval(fraction)
    }

    static func encode(_ date: Date, _ encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(iso8601Fractional.string(from: date))
    }
}
