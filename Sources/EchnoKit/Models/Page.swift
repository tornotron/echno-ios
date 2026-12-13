import Foundation
import EchnoAPI

/// One page of a list the backend serves in pages.
///
/// The backend answers with Spring's page envelope today (`content`, `number`,
/// `last`, `totalElements`), and is moving every list to one shape of its own
/// (echno-backend#918, echno-ios#13). Mapping it here, once per list, means
/// that move changes these initialisers and nothing that reads a page.
public struct Page<Item: Sendable>: Sendable {
    public let items: [Item]
    /// The page's number, counting from 0.
    public let number: Int
    /// Whether another page follows.
    public let hasMore: Bool
    /// How many items the whole list has, when the backend says.
    public let totalCount: Int?

    public init(items: [Item], number: Int, hasMore: Bool, totalCount: Int?) {
        self.items = items
        self.number = number
        self.hasMore = hasMore
        self.totalCount = totalCount
    }
}

extension Page where Item == ProjectSummary {

    /// Maps a page of project summaries.
    ///
    /// No content is an empty page. A page that does not say whether it is
    /// the last is read as the last: asking for a page that may not exist
    /// would loop on an empty list. Every project is mapped, so one that
    /// breaks an invariant fails the page rather than silently dropping out
    /// of it.
    init(_ dto: Components.Schemas.PageProjectSummaryDto) throws {
        self.init(
            items: try (dto.content ?? []).map(ProjectSummary.init),
            number: Int(dto.number ?? 0),
            hasMore: dto.last == false,
            totalCount: dto.totalElements.map(Int.init)
        )
    }
}
