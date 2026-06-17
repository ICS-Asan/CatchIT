import Foundation

nonisolated struct Source: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let name: String
    let kind: Kind
    let endpoint: URL
    var isEnabled: Bool
    let category: Category

    enum Kind: String, Codable, Sendable {
        case rss
        case htmlScrape
    }

    enum Category: String, Codable, Sendable, CaseIterable, Identifiable {
        case news
        case ai
        case techBlog

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .news: return "News"
            case .ai: return "AI"
            case .techBlog: return "Tech Blogs"
            }
        }
    }
}
