import Foundation

/// 마지막 fetch 결과 캐시 — 앱 켜자마자 즉시 화면에 보이게 + 오프라인 폴백.
actor FeedCache {
    private let fileName = "feed-cache.json"

    private var fileURL: URL {
        get throws { try AppSupportPath.file(fileName) }
    }

    func load() async -> [Source.ID: [Article]] {
        do {
            let url = try fileURL
            guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode([Source.ID: [Article]].self, from: data)
        } catch {
            return [:]
        }
    }

    func save(_ articlesBySource: [Source.ID: [Article]]) async throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(articlesBySource)
        let url = try fileURL
        try data.write(to: url, options: .atomic)
    }
}
