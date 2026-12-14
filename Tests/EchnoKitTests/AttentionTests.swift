import Foundation
import Testing
@testable import EchnoKit

private func attention(
    documents: AttentionFigure = .ready(0),
    leave: AttentionFigure = .ready(0),
    attendance: AttentionFigure = .ready(0)
) -> Attention {
    Attention(figures: [.expiringDocuments: documents, .leaveApprovals: leave, .attendanceApprovals: attendance])
}

@Suite("Attention")
struct AttentionTests {

    // MARK: Rows

    @Test("Only a queue with something in it is a row")
    func rowsAreNonEmptyQueues() {
        let rows = attention(documents: .ready(0), leave: .ready(2), attendance: .ready(0)).items
        #expect(rows == [AttentionItem(kind: .leaveApprovals, count: 2)])
    }

    @Test("Rows come documents first, then leave, then attendance")
    func rowOrder() {
        let rows = attention(documents: .ready(1), leave: .ready(1), attendance: .ready(1)).items
        #expect(rows.map(\.kind) == [.expiringDocuments, .leaveApprovals, .attendanceApprovals])
    }

    @Test("A queue the user has no access to is no row, and no failure")
    func noAccessIsSilent() {
        // A role without approvals has no queue: nothing to say about it.
        let summary = attention(leave: .noAccess, attendance: .noAccess)
        #expect(summary.items.isEmpty)
        #expect(!summary.isPartial)
        #expect(summary.isClear)
    }

    // MARK: The state of the whole

    @Test("Clear once every figure is in and none has anything")
    func clear() {
        #expect(attention().isClear)
    }

    @Test("Not clear while a figure is still on its way")
    func loadingIsNotClear() {
        let summary = attention(attendance: .loading)
        #expect(!summary.isClear)
        #expect(summary.isLoading)
    }

    @Test("Not clear when a figure could not be had, and says so")
    func failedIsPartial() {
        let summary = attention(documents: .failed)
        #expect(!summary.isClear)
        #expect(summary.isPartial)
    }

    @Test("Not clear when a queue has something in it")
    func itemsAreNotClear() {
        #expect(!attention(leave: .ready(1)).isClear)
    }

    @Test("Before anything loads every figure is on its way")
    func startsLoading() {
        #expect(Attention().isLoading)
        #expect(AttentionKind.allCases.allSatisfy { Attention().figures[$0] == .loading })
    }

    // MARK: Reading the counts

    @Test("A pending count is read from its count field")
    func pendingCount() throws {
        #expect(try Attention.pendingCount(["count": 4]) == 4)
    }

    @Test("A pending count without its field fails rather than reading as none")
    func pendingCountMissing() {
        #expect(throws: MappingError.self) { try Attention.pendingCount(["total": 4]) }
    }
}
