import Foundation

nonisolated struct Bookmark: Identifiable, Codable, Hashable, Sendable {
    var id: Article.ID { article.id }
    let article: Article
    let savedAt: Date
}
