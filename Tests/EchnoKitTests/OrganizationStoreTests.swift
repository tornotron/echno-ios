import Foundation
import Testing
@testable import EchnoKit

private struct StubLoader: OrganizationLoading {
    var result: Result<[Organization], any Error>
    func organizations(forUser id: Int64) async throws -> [Organization] { try result.get() }
}

private func org(_ id: Int64, _ name: String = "Org") -> Organization {
    Organization(id: id, name: name)
}

/// A loader whose every call can be held mid-flight, so a test can interleave
/// a join, a sign-out or a second load with one that has already started.
private actor BlockingLoader: OrganizationLoading {
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private let result: [Organization]

    init(answering result: [Organization]) {
        self.result = result
    }

    func organizations(forUser id: Int64) async throws -> [Organization] {
        await withCheckedContinuation { waiting.append($0) }
        return result
    }

    /// Waits until `count` calls are suspended, so the test is not racing the
    /// thing it means to control.
    func waitUntilBlocked(count: Int = 1) async {
        while waiting.count < count { await Task.yield() }
    }

    /// Lets the oldest suspended call return.
    func releaseOldest() {
        guard !waiting.isEmpty else { return }
        waiting.removeFirst().resume()
    }
}

@Suite("Organization selection")
struct OrganizationSelectionTests {

    @Test("The user's default organization is chosen when they belong to it")
    func honoursTheDefault() {
        let chosen = Organization.selection(
            from: [org(1), org(7), org(9)],
            preferring: 7
        )
        #expect(chosen?.id == 7)
    }

    @Test("A single membership is chosen without asking")
    func singleMembershipIsAutomatic() {
        // Nobody should be made to pick from a list of one.
        #expect(Organization.selection(from: [org(1)], preferring: nil)?.id == 1)
    }

    @Test("Several memberships and no usable default means nothing is chosen")
    func ambiguityIsNotResolved() {
        // Deliberately nil rather than "first". X-Organization-Id is a tenant
        // boundary; picking one on the user's behalf means they may file
        // against the wrong site without ever having been asked. The UI has to
        // ask, so the store must be able to say it does not know.
        #expect(Organization.selection(from: [org(1), org(2)], preferring: nil) == nil)
    }

    @Test("A default pointing somewhere the user does not belong is not honoured")
    func staleDefaultIsIgnored() {
        // A stale defaultOrganizationId survives being removed from an org.
        // Trusting it would send the header for a tenant the caller has no
        // membership in — a 403 at best, and at worst a confusing empty app.
        #expect(Organization.selection(from: [org(1), org(2)], preferring: 99) == nil)
    }

    @Test("A stale default still resolves when there is only one membership")
    func staleDefaultFallsBackToTheOnlyOne() {
        #expect(Organization.selection(from: [org(5)], preferring: 99)?.id == 5)
    }

    @Test("No memberships means nothing is chosen")
    func emptyChoosesNothing() {
        #expect(Organization.selection(from: [], preferring: 7) == nil)
    }

    @Test("The organization the user is acting in outranks their profile default")
    func currentOutranksTheDefault() {
        // A reload must not move someone out of the tenant they picked. The
        // default is only a starting point for a session that has not chosen.
        let chosen = Organization.selection(from: [org(1), org(2)], preferring: 1, keeping: 2)
        #expect(chosen?.id == 2)
    }

    @Test("A current organization the user has left is not kept")
    func departedCurrentIsDropped() {
        // Kept only while it is still a membership; otherwise the header would
        // name a tenant the caller no longer belongs to.
        #expect(Organization.selection(from: [org(1), org(2)], preferring: nil, keeping: 9) == nil)
    }
}

@Suite("Organization store")
@MainActor
struct OrganizationStoreTests {

    @Test("A load fills the list and resolves a selection")
    func loadsAndSelects() async {
        let store = OrganizationStore(loader: StubLoader(result: .success([org(7, "Tornotron")])))
        await store.load(forUser: 42, preferring: nil)
        #expect(store.organizations.count == 1)
        #expect(store.selected?.id == 7)
        #expect(store.error == nil)
    }

    @Test("A failure is held for a view to present, not thrown at it")
    func holdsTheFailure() async {
        let store = OrganizationStore(
            loader: StubLoader(result: .failure(APIError(message: "no", status: 500)))
        )
        await store.load(forUser: 42, preferring: nil)
        #expect(store.error != nil)
        #expect(store.organizations.isEmpty)
        #expect(store.selected == nil)
    }

    @Test("Selecting is restricted to organizations the user belongs to")
    func selectionIsRestricted() async {
        // The tenant boundary again: a store that accepts any id is one bad
        // call site away from sending a header nobody is entitled to.
        let store = OrganizationStore(loader: StubLoader(result: .success([org(1), org(2)])))
        await store.load(forUser: 42, preferring: nil)
        store.select(id: 99)
        #expect(store.selected == nil)
        store.select(id: 2)
        #expect(store.selected?.id == 2)
    }

    @Test("A load superseded by a sign-out does not end the next session's load")
    func supersededLoadLeavesLoadingFlagAlone() async {
        // The flag belongs to whichever load is current. A stale load clearing
        // it shows the empty state while the real load is still running.
        let loader = BlockingLoader(answering: [org(1)])
        let store = OrganizationStore(loader: loader)

        let stale = Task { await store.load(forUser: 42, preferring: nil) }
        await loader.waitUntilBlocked()
        store.clear()

        let current = Task { await store.load(forUser: 43, preferring: nil) }
        await loader.waitUntilBlocked(count: 2)

        await loader.releaseOldest()
        await stale.value
        #expect(store.isLoading)

        await loader.releaseOldest()
        await current.value
        #expect(!store.isLoading)
    }

    @Test("Reloading fetches again even when organizations are already held")
    func reloadRefetches() async {
        let store = OrganizationStore(loader: StubLoader(result: .success([org(1), org(2)])))
        await store.load(forUser: 42, preferring: nil)
        #expect(store.organizations.count == 2)

        // `load` is a no-op once filled, which is what pull-to-refresh must
        // not use; `reload` is the call that asks again.
        let refreshed = OrganizationStore(loader: StubLoader(result: .success([org(1), org(2), org(3)])))
        await refreshed.load(forUser: 42, preferring: nil)
        await refreshed.reload(forUser: 42, preferring: nil)
        #expect(refreshed.organizations.count == 3)
    }

    @Test("A reload keeps the organization the user chose")
    func reloadKeepsTheSelection() async {
        // Several memberships and no default resolve to nothing on a fresh
        // load. A pull-to-refresh after the user picked one must not throw
        // their choice away and ask again.
        let store = OrganizationStore(loader: StubLoader(result: .success([org(1), org(2)])))
        await store.load(forUser: 42, preferring: nil)
        store.select(id: 2)

        await store.reload(forUser: 42, preferring: nil)

        #expect(store.selected?.id == 2)
    }

    @Test("Clearing drops the list and the selection together")
    func clearDropsEverything() async {
        let store = OrganizationStore(loader: StubLoader(result: .success([org(1)])))
        await store.load(forUser: 42, preferring: nil)
        store.clear()
        #expect(store.organizations.isEmpty)
        #expect(store.selected == nil)
    }
}

/// A loader that answers each call with the next scripted result, so a test
/// can load successfully and then have a refresh fail.
private actor ScriptedLoader: OrganizationLoading {
    private var results: [Result<[Organization], any Error>]

    init(_ results: Result<[Organization], any Error>...) {
        self.results = results
    }

    func organizations(forUser id: Int64) async throws -> [Organization] {
        try results.removeFirst().get()
    }
}

/// What a signed-in user sees before the app proper: Android's organization
/// picker, which the app cannot get past without a tenant to act in.
@Suite("Organization gate")
@MainActor
struct OrganizationGateTests {

    private let failure = APIError(message: "no", status: 500)

    @Test("Before the memberships have loaded, the gate waits")
    func waitsForTheFirstLoad() {
        // Not "join": an empty list that has not been fetched yet is not the
        // same as having no memberships, and showing the join screen for a
        // moment on every launch would be a lie.
        let store = OrganizationStore(loader: StubLoader(result: .success([])))
        #expect(store.gate(profileFailed: false) == .loading)
    }

    @Test("One membership opens the app without asking")
    func singleMembershipIsReady() async {
        let store = OrganizationStore(loader: StubLoader(result: .success([org(1)])))
        await store.load(forUser: 42, preferring: nil)
        #expect(store.gate(profileFailed: false) == .ready)
    }

    @Test("Several memberships and no choice ask the user to choose")
    func ambiguityAsks() async {
        let store = OrganizationStore(loader: StubLoader(result: .success([org(1), org(2)])))
        await store.load(forUser: 42, preferring: nil)
        #expect(store.gate(profileFailed: false) == .choose)
    }

    @Test("Choosing an organization opens the app")
    func choosingOpens() async {
        let store = OrganizationStore(loader: StubLoader(result: .success([org(1), org(2)])))
        await store.load(forUser: 42, preferring: nil)
        store.select(id: 2)
        #expect(store.gate(profileFailed: false) == .ready)
    }

    @Test("No memberships send the user to join one")
    func noMembershipsJoin() async {
        let store = OrganizationStore(loader: StubLoader(result: .success([])))
        await store.load(forUser: 42, preferring: nil)
        #expect(store.gate(profileFailed: false) == .join)
    }

    @Test("An invitation found on Check Again opens the app")
    func joiningOpens() async {
        // Joining is by an emailed invitation, which the backend links on the
        // next request; Check Again reloads, and the membership is simply there.
        let store = OrganizationStore(loader: ScriptedLoader(.success([]), .success([org(7)])))
        await store.load(forUser: 42, preferring: nil)
        await store.reload(forUser: 42, preferring: nil)
        #expect(store.gate(profileFailed: false) == .ready)
    }

    @Test("A failed first load is shown, not mistaken for having none")
    func failureIsNotEmptiness() async {
        // Mistaking it for "no memberships" would send an established user to
        // the join screen whenever the network dropped.
        let store = OrganizationStore(loader: StubLoader(result: .failure(failure)))
        await store.load(forUser: 42, preferring: nil)
        #expect(store.gate(profileFailed: false) == .failed)
    }

    @Test("A profile that failed to load is a failure, not an endless wait")
    func profileFailureIsShown() {
        // The memberships are fetched by user id, so without the profile they
        // are never asked for, and the gate would wait forever.
        let store = OrganizationStore(loader: StubLoader(result: .success([org(1)])))
        #expect(store.gate(profileFailed: true) == .failed)
    }

    @Test("A failed refresh does not take a working user out of the app")
    func refreshFailureKeepsTheApp() async {
        let store = OrganizationStore(loader: ScriptedLoader(.success([org(1)]), .failure(failure)))
        await store.load(forUser: 42, preferring: nil)
        await store.reload(forUser: 42, preferring: nil)
        #expect(store.error != nil)
        #expect(store.gate(profileFailed: false) == .ready)
    }

    @Test("Signing out puts the gate back to waiting")
    func clearingResets() async {
        // Otherwise the next user's first frame would be the previous user's
        // "choose" or "join" screen.
        let store = OrganizationStore(loader: StubLoader(result: .success([])))
        await store.load(forUser: 42, preferring: nil)
        store.clear()
        #expect(store.gate(profileFailed: false) == .loading)
    }
}

/// Keeps the last organization in memory.
private final class RememberedOrganization: LastOrganizationKeeping, @unchecked Sendable {
    private let lock = NSLock()
    private var id: Organization.ID?
    init(_ id: Organization.ID? = nil) { self.id = id }
    func load() -> Organization.ID? { lock.withLock { id } }
    func save(_ id: Organization.ID?) { lock.withLock { self.id = id } }
}

@Suite("The organization of the last launch")
@MainActor
struct LastOrganizationTests {

    private let two = StubLoader(result: .success([org(1), org(2)]))

    @Test("A launch opens the organization chosen last time, before the profile's default")
    func opensTheLastOne() async {
        let store = OrganizationStore(loader: two, last: RememberedOrganization(2))
        await store.load(forUser: 42, preferring: 1)
        #expect(store.selected?.id == 2)
    }

    @Test("An organization the user has left since is not opened")
    func ignoresOneThatWasLeft() async {
        let store = OrganizationStore(loader: two, last: RememberedOrganization(9))
        await store.load(forUser: 42, preferring: nil)
        #expect(store.selected == nil)
    }

    @Test("Choosing an organization keeps it, and signing out forgets it")
    func keepsAndForgets() async {
        let last = RememberedOrganization()
        let store = OrganizationStore(loader: two, last: last)
        await store.load(forUser: 42, preferring: nil)
        store.select(id: 2)
        #expect(last.load() == 2)
        store.clear()
        #expect(last.load() == nil)
    }

    @Test("The preference survives a launch")
    func preference() throws {
        let suite = "LastOrganizationTests.\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        LastOrganizationPreference(suite: suite).save(7)
        #expect(LastOrganizationPreference(suite: suite).load() == 7)
        LastOrganizationPreference(suite: suite).save(nil)
        #expect(LastOrganizationPreference(suite: suite).load() == nil)
    }
}
