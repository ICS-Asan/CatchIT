import Foundation

/// Anthropic 공식 RSS 없음 → /news 목록 페이지에서 slug+date 추출 후
/// 각 글 페이지의 og:title / og:description 메타로 Article 구성.
/// 직전 결과(`previous`)에 있는 글은 재사용하고 새 글 페이지만 요청 → 평소엔 목록 1회 + 신규 글 수만큼.
nonisolated struct AnthropicAdapter: FeedAdapter {
    let source: Source
    private let previousByURL: [URL: Article]
    private let session: URLSession
    private let listURL = URL(string: "https://www.anthropic.com/news")!
    private static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_0) AppleWebKit/605.1.15 (KHTML, like Gecko) CatchIT/0.1"

    init(source: Source, previous: [Article] = [], session: URLSession = .shared) {
        self.source = source
        self.previousByURL = Dictionary(previous.map { ($0.url, $0) }, uniquingKeysWith: { first, _ in first })
        self.session = session
    }

    func fetch() async throws -> [Article] {
        let listHTML = try await fetchHTML(from: listURL)
        let slugDateMap = extractSlugDateMap(from: listHTML)
        let slugs = Self.recentSlugs(from: slugDateMap, limit: ArticleProcessing.maxArticlesPerSource)

        return try await withThrowingTaskGroup(of: Article?.self) { group in
            for slug in slugs {
                let date = slugDateMap[slug]
                if let url = Self.articleURL(slug: slug), let cached = previousByURL[url] {
                    // 이미 가져온 글: 목록의 날짜만 반영하고 재요청하지 않음.
                    group.addTask {
                        Article(
                            id: cached.id,
                            sourceID: cached.sourceID,
                            title: cached.title,
                            url: cached.url,
                            publishedAt: date ?? cached.publishedAt,
                            summary: cached.summary,
                            firstSeenAt: cached.firstSeenAt
                        )
                    }
                    continue
                }
                group.addTask {
                    try? await fetchArticle(slug: slug, date: date)
                }
            }
            var articles: [Article] = []
            for try await article in group {
                if let article {
                    articles.append(article)
                }
            }
            return articles
        }
    }

    private func fetchHTML(from url: URL) async throws -> String {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw FeedFetchError.http(http.statusCode)
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    /// `<a href="/news/<slug>">` 시작점부터 ~1000자 윈도우 안의 첫 `<time>` 값을 매칭.
    /// 같은 slug가 여러 번 등장하면 첫 매칭의 date를 채택.
    private func extractSlugDateMap(from html: String) -> [String: Date] {
        let pattern = #"<a[^>]+href="/news/([a-z0-9-]+)"[^>]*>[\s\S]{0,1000}?<time[^>]*>([^<]+)</time>"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [:] }
        let range = NSRange(html.startIndex..., in: html)
        let matches = regex.matches(in: html, range: range)
        var map: [String: Date] = [:]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM d, yyyy"
        for match in matches {
            guard match.numberOfRanges >= 3,
                  let slugRange = Range(match.range(at: 1), in: html),
                  let dateRange = Range(match.range(at: 2), in: html) else { continue }
            let slug = String(html[slugRange])
            let dateStr = String(html[dateRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            if map[slug] != nil { continue }
            map[slug] = formatter.date(from: dateStr)
        }
        return map
    }

    /// 날짜 최신순으로 최대 `limit`개 slug (같은 날짜는 slug 이름순으로 고정).
    static func recentSlugs(from map: [String: Date], limit: Int) -> [String] {
        map.sorted { lhs, rhs in
            lhs.value != rhs.value ? lhs.value > rhs.value : lhs.key < rhs.key
        }
        .prefix(limit)
        .map(\.key)
    }

    static func articleURL(slug: String) -> URL? {
        URL(string: "https://www.anthropic.com/news/\(slug)")
    }

    private func fetchArticle(slug: String, date: Date?) async throws -> Article? {
        guard let url = Self.articleURL(slug: slug) else { return nil }
        let html = try await fetchHTML(from: url)
        let title = extractMeta(html: html, property: "og:title") ?? "(untitled)"
        let summary = extractMeta(html: html, property: "og:description")
        return Article(
            id: Article.makeID(sourceID: source.id, url: url),
            sourceID: source.id,
            title: title,
            url: url,
            publishedAt: date,
            summary: summary
        )
    }

    private func extractMeta(html: String, property: String) -> String? {
        let pattern = #"<meta[^>]*property="\#(property)"[^>]*content="([^"]*)""#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(html.startIndex..., in: html)
        guard let match = regex.firstMatch(in: html, range: range),
              match.numberOfRanges >= 2,
              let valueRange = Range(match.range(at: 1), in: html) else { return nil }
        return String(html[valueRange])
            .replacingOccurrences(of: "&#x27;", with: "'")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
    }
}
