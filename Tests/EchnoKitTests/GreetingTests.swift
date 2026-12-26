import Foundation
import Testing
@testable import EchnoKit

@Suite("Greeting")
struct GreetingTests {

    /// Builds a date at a given local hour, so the expectation is derived from
    /// the same calendar the code reads rather than from a fixed timestamp that
    /// would mean a different hour in every zone the app ships to.
    private func at(hour: Int) throws -> Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_700_000_000))
        return try #require(calendar.date(byAdding: .hour, value: hour, to: today))
    }

    @Test(
        "The greeting follows the local hour",
        arguments: [
            (0, "Good Evening"), (4, "Good Evening"), (5, "Good Morning"),
            (11, "Good Morning"), (12, "Good Afternoon"), (16, "Good Afternoon"),
            (17, "Good Evening"), (23, "Good Evening"),
        ]
    )
    func followsTheHour(hour: Int, expected: String) throws {
        #expect(Greeting.phrase(at: try at(hour: hour)) == expected)
    }

    @Test("A first name is used when there is one")
    func usesTheFirstName() throws {
        #expect(Greeting.line(for: "Ravi Kumar", at: try at(hour: 9)) == "Good Morning, Ravi")
    }

    @Test("A name with no usable word greets without one")
    func fallsBackWithoutAName() throws {
        // "---" passes registration's validator, and "Good Morning, ---" reads
        // as a bug. The greeting still works; it just stops short.
        #expect(Greeting.line(for: "---", at: try at(hour: 9)) == "Good Morning")
        #expect(Greeting.line(for: "", at: try at(hour: 9)) == "Good Morning")
    }

    @Test("A single-word name is used whole")
    func singleWordName() throws {
        #expect(Greeting.line(for: "Ravi", at: try at(hour: 14)) == "Good Afternoon, Ravi")
    }
}
