import Foundation

/// GitHub Releases API의 latest release 응답 매핑.
nonisolated struct ReleaseInfo: Codable, Hashable, Sendable {
    let tagName: String
    let name: String?
    let body: String?
    let htmlURL: URL
    let publishedAt: Date?

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case publishedAt = "published_at"
    }

    /// "v0.2" → "0.2"
    var versionString: String {
        tagName.hasPrefix("v") ? String(tagName.dropFirst()) : tagName
    }

    var displayTitle: String {
        name?.isEmpty == false ? name! : tagName
    }
}
