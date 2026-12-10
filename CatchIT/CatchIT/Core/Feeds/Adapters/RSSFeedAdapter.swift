import FeedKit
import Foundation
import XMLKit

/// RSS / Atom 양쪽을 처리하는 범용 어댑터.
/// GeekNews (Atom), OpenAI (RSS) 등 표준 피드면 그대로 재사용.
nonisolated struct RSSFeedAdapter: FeedAdapter {
    let source: Source
    private let session: URLSession

    init(source: Source, session: URLSession = .shared) {
        self.source = source
        self.session = session
    }

    func fetch() async throws -> [Article] {
        var request = URLRequest(url: source.endpoint)
        request.timeoutInterval = 15
        request.setValue("CatchIT/0.1", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw FeedFetchError.http(http.statusCode)
        }

        let feed: Feed
        do {
            feed = try Feed(data: data)
        } catch {
            throw FeedFetchError.parse(error.localizedDescription)
        }

        switch feed {
        case .rss(let rss):
            return convert(items: rss.channel?.items ?? [])
        case .atom(let atom):
            return convert(entries: atom.entries ?? [])
        case .json:
            throw FeedFetchError.invalidPayload("JSON Feed는 RSSFeedAdapter에서 지원하지 않음")
        case .rdf:
            throw FeedFetchError.invalidPayload("RDF(RSS 1.0) 피드는 RSSFeedAdapter에서 지원하지 않음")
        }
    }

    private func convert(items: [RSSFeedItem]) -> [Article] {
        items.compactMap { item in
            guard let link = item.link, let url = URL(string: link) else { return nil }
            return Article(
                id: Article.makeID(sourceID: source.id, url: url),
                sourceID: source.id,
                title: item.title ?? "(untitled)",
                url: url,
                publishedAt: item.pubDate,
                // 본문 전체를 넣는 피드도 있어 저장 전에 평문으로 정리·길이 제한 (캐시 크기 억제).
                summary: SummaryText.preview(from: item.description, title: item.title)
            )
        }
    }

    private func convert(entries: [AtomFeedEntry]) -> [Article] {
        entries.compactMap { entry in
            // AtomFeedLink = XMLAttributesElement<AtomFeedLinkAttributes> → href/rel은 attributes 안에 있음.
            // 또한 옵셔널 체인 + first(where:) 조합이 'first' property와 충돌하므로 nil-coalescing으로 풀어 씀.
            let allLinks = entry.links ?? []
            let primary = allLinks.first(where: { $0.attributes?.rel == "alternate" })
                ?? allLinks.first
            guard let href = primary?.attributes?.href, let url = URL(string: href) else { return nil }
            return Article(
                id: Article.makeID(sourceID: source.id, url: url),
                sourceID: source.id,
                title: entry.title ?? "(untitled)",
                url: url,
                publishedAt: entry.published ?? entry.updated,
                // summary가 없으면 content(본문)로 대체. 저장 전에 평문으로 정리·길이 제한.
                summary: SummaryText.preview(from: entry.summary?.text ?? entry.content?.text, title: entry.title)
            )
        }
    }
}
