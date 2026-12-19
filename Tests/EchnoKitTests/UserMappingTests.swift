import Foundation
import Testing
@testable import EchnoKit
import EchnoAPI

@Suite("User mapping")
struct UserMappingTests {

    @Test("A complete DTO maps to a domain user with no optionals to unwrap")
    func mapsCompleteDTO() throws {
        var raw = Components.Schemas.UserDto()
        raw.id = 42
        raw.name = "Ravi Kumar"
        raw.email = "ravi@echno.in"
        raw.phone = "+911234567890"
        raw.role = .EMPLOYEE
        raw.dateOfBirth = Date(timeIntervalSince1970: 0)
        raw.defaultOrganizationId = 7

        let user = try User(raw)
        #expect(user.id == 42)
        #expect(user.name == "Ravi Kumar")
        #expect(user.email == "ravi@echno.in")
        #expect(user.role == .employee)
        #expect(user.defaultOrganizationID == 7)
    }

    @Test("A null id is refused, naming the DTO and field")
    func refusesNullID() {
        var raw = Components.Schemas.UserDto()
        raw.name = "Ravi Kumar"
        raw.email = "ravi@echno.in"
        #expect(throws: MappingError.missing(field: "id", in: "UserDto")) {
            try User(raw)
        }
    }

    @Test("A null name is refused", arguments: ["name", "email"])
    func refusesNullInvariants(field: String) {
        var raw = Components.Schemas.UserDto()
        raw.id = 42
        raw.name = field == "name" ? nil : "Ravi Kumar"
        raw.email = field == "email" ? nil : "ravi@echno.in"
        #expect(throws: MappingError.missing(field: field, in: "UserDto")) {
            try User(raw)
        }
    }

    @Test("Genuinely optional fields stay optional rather than being invented")
    func keepsRealOptionalsOptional() throws {
        // A user with no default organization is an ordinary state, not a
        // broken row — they have not joined one yet. Requiring it would reject
        // every newly registered account.
        var raw = Components.Schemas.UserDto()
        raw.id = 42
        raw.name = "Ravi Kumar"
        raw.email = "ravi@echno.in"

        let user = try User(raw)
        #expect(user.defaultOrganizationID == nil)
        #expect(user.phone == nil)
        #expect(user.dateOfBirth == nil)
        #expect(user.role == nil)
    }

    @Test("The generated role enum is re-exported as the domain role")
    func reExportsRole() throws {
        // The view layer must never see Components.Schemas.UserDto.rolePayload.
        // UserRole already exists for the registration form; mapping onto it
        // keeps one role type in the app rather than two that drift.
        for generated in Components.Schemas.UserDto.rolePayload.allCases {
            var raw = Components.Schemas.UserDto()
            raw.id = 1; raw.name = "n"; raw.email = "e"
            raw.role = generated
            let mapped = try #require(try User(raw).role)
            #expect(mapped.rawValue == generated.rawValue)
        }
    }

    @Test("Every backend role has a domain case, so none can silently vanish")
    func roleCoverageIsComplete() {
        // If the backend adds a role, this fails here rather than surfacing as
        // a user whose role quietly reads as nil.
        let generated = Set(Components.Schemas.UserDto.rolePayload.allCases.map(\.rawValue))
        let domain = Set(UserRole.allCases.map(\.rawValue))
        #expect(generated == domain)
    }

    @Test("Identity is the id, so SwiftUI diffing survives a field change")
    func identity() throws {
        var raw = Components.Schemas.UserDto()
        raw.id = 42; raw.name = "Ravi Kumar"; raw.email = "ravi@echno.in"
        var renamed = raw
        renamed.name = "Ravi K."

        #expect(try User(raw).id == User(renamed).id)
        #expect(try User(raw) != User(renamed))
    }
}

@Suite("User endpoint selection")
struct UserEndpointTests {

    // The backend now names operations `<Controller>_<method>`, so the web
    // family reads as `UserControllerWeb_…`. It did not always: the old names
    // carried a `_1` suffix that followed document order rather than the /web
    // split. These stay read off openapi.json, so a rename or a reshuffle
    // fails here instead of the app silently calling the wrong controller.
    @Test("Each user operation the app calls is pinned to its path", arguments: [
        ("UserControllerWeb_getCurrentUser", "/api/v1/user/web"),
        ("UserControllerWeb_readAllOrganizationsForCurrentUser", "/api/v1/user/web/{userId}/organizations")
    ])
    func operationsArePinned(operationID: String, path: String) throws {
        let document = try OpenAPIDocumentFixture.load()
        #expect(document.path(forOperation: operationID) == path)
    }

    // Both lookups answer `UserDto` with the same statuses, and both are
    // exempt from tenant scoping, so the schema alone would call them twins.
    // They are not: only the web one links an invitation the caller accepted,
    // turning the account into an employee. On the mobile one an invited
    // user is "not found" for good. When the mobile lookup links too, this
    // fails, and the user service can move to it.
    @Test("The current-user call is the one that links an accepted invitation")
    func currentUserLinksInvitations() throws {
        let document = try OpenAPIDocumentFixture.load()
        let links = { (id: String) in
            document.description(forOperation: id)?.contains("accepted invitation") == true
        }
        #expect(links("UserControllerWeb_getCurrentUser"))
        #expect(!links("UserController_readAnUser"))
    }
}

@Suite("User initials")
struct UserInitialsTests {

    private func user(_ name: String) -> User {
        User(id: 1, name: name, email: "a@b.c")
    }

    @Test("Two words give two initials")
    func twoWords() {
        #expect(user("Ravi Kumar").initials == "RK")
    }

    @Test("One word gives one initial")
    func oneWord() {
        #expect(user("Ravi").initials == "R")
    }

    @Test("More than two words uses the first and last")
    func manyWords() {
        // Middle names are common here; "RKS" reads as a different person than
        // "RS", and the surname is the part people recognise.
        #expect(user("Ravi Kumar Sharma").initials == "RS")
    }

    @Test("Extra whitespace does not become an initial")
    func messyWhitespace() {
        #expect(user("  Ravi   Kumar  ").initials == "RK")
    }

    @Test("A name with no letters yields nothing to show", arguments: [
        "   ", "---", "123", "...", "'", "-- --"
    ])
    func namesWithoutLetters(name: String) {
        // Empty is the signal for the person-glyph fallback. Returning "-" or
        // "1" instead puts punctuation in the avatar, which reads as a
        // rendering fault rather than as "no name on file".
        //
        // Reachable: registration permits hyphens, dots and apostrophes so that
        // "Mary-Jane O'Neill" validates, which also lets "---" through.
        #expect(user(name).initials == "")
    }

    @Test("Punctuation inside a real name does not stop it being used")
    func punctuationWithinNames() {
        #expect(user("Mary-Jane O'Neill").initials == "MO")
        #expect(user("J. R. Smith").initials == "JS")
    }

    @Test("Initials are uppercased regardless of how the name was entered")
    func casing() {
        #expect(user("ravi kumar").initials == "RK")
    }

    @Test("Non-Latin names take whole grapheme clusters")
    func nonLatin() throws {
        // Derived, not hand-written: in Malayalam a consonant plus its vowel
        // sign is one Character, so the initial of കുമാർ is കു and not ക —
        // splitting it would drop the vowel and spell something else.
        let given = "രവി", family = "കുമാർ"
        let expected = String(try #require(given.first)) + String(try #require(family.first))
        #expect(user("\(given) \(family)").initials == expected)
        #expect(expected.count == 2, "two Characters, whatever their scalar count")
    }
}
