import Foundation

/// 읽은 기록의 디스크 영속화. JSON 단일 파일 (`read-history.json`).
/// 동시 호출은 actor가 직렬화.
actor ReadHistoryStore {
    private let fileName = "read-history.json"

    private var fileURL: URL {
        get throws { try AppSupportPath.file(fileName) }
    }

    func load() async -> [ReadRecord] {
        do {
            let url = try fileURL
            guard FileManager.default.fileExists(atPath: url.path) else { return [] }
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode([ReadRecord].self, from: data)
        } catch {
            // 손상된 파일은 빈 기록으로 진행 (읽음 표시만 사라지는 수준이라 UX 우선).
            return []
        }
    }

    func save(_ records: [ReadRecord]) async throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(records)
        let url = try fileURL
        try data.write(to: url, options: .atomic)
    }
}
