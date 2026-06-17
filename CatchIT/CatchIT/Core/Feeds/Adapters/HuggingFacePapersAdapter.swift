import Foundation

/// huggingface.co/api/daily_papers 의 JSON 응답을 Article로 변환.
nonisolated struct HuggingFacePapersAdapter: FeedAdapter {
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

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { dec in
            let container = try dec.singleValueContainer()
            let raw = try container.decode(String.self)
            let withFraction = ISO8601DateFormatter()
            withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let d = withFraction.date(from: raw) { return d }
            let plain = ISO8601DateFormatter()
            plain.formatOptions = [.withInternetDateTime]
            if let d = plain.date(from: raw) { return d }
            return Date()
        }

        let items: [RawItem]
        do {
            items = try decoder.decode([RawItem].self, from: data)
        } catch {
            throw FeedFetchError.parse(error.localizedDescription)
        }

        return items.compactMap { item in
            guard let url = URL(string: "https://huggingface.co/papers/\(item.paper.id)") else {
                return nil
            }
            return Article(
                id: Article.makeID(sourceID: source.id, url: url),
                sourceID: source.id,
                title: item.title,
                url: url,
                publishedAt: item.publishedAt,
                summary: item.summary
            )
        }
    }

    private struct RawItem: Decodable {
        let title: String
        let publishedAt: Date
        let summary: String?
        let paper: Paper

        struct Paper: Decodable {
            let id: String
        }
    }
}
