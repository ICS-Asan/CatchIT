import Foundation

/// 북마크의 디스크 영속화 담당. JSON 단일 파일 (`bookmarks.json`).
/// 동시 호출은 actor가 직렬화.
actor BookmarkStore {
    private let fileName = "bookmarks.json"

    private var fileURL: URL {
        get throws { try AppSupportPath.file(fileName) }
    }

    func load() async -> [Bookmark] {
        do {
            let url = try fileURL
            guard FileManager.default.fileExists(atPath: url.path) else { return [] }
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode([Bookmark].self, from: data)
        } catch {
            // 손상된 파일은 빈 상태로 진행 (UX 우선). 향후 로그 모듈에서 흔적 남길 예정.
            return []
        }
    }

    func save(_ bookmarks: [Bookmark]) async throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(bookmarks)
        let url = try fileURL
        try data.write(to: url, options: .atomic)
    }
}
