import Foundation

/// Export / Import 파일 스키마.
/// 호환성 관리는 `schemaVersion`으로.
nonisolated struct BackupBundle: Codable, Sendable {
    let schemaVersion: Int
    let exportedAt: Date
    let appVersion: String
    let bookmarks: [Bookmark]
    let sourceEnabled: [String: Bool]
    let preferences: PreferencesSnapshot

    struct PreferencesSnapshot: Codable, Sendable {
        let refreshIntervalSeconds: Int
    }

    static let currentSchemaVersion = 1
}

nonisolated enum ImportStrategy: Sendable {
    case merge      // 북마크 id 기준 union (savedAt 최신 우선) + 소스 설정 키별 덮어쓰기
    case replace    // 전체 교체
}

/// Import 병합 계산. 저장·적용은 호출 측(AppState) 책임.
nonisolated enum BackupMerge {
    /// id 기준 union. 같은 글이면 savedAt이 더 최신인 쪽 채택. 결과는 savedAt 내림차순.
    static func bookmarks(existing: [Bookmark], incoming: [Bookmark]) -> [Bookmark] {
        var byID = Dictionary(existing.map { ($0.id, $0) }, uniquingKeysWith: { a, b in a.savedAt >= b.savedAt ? a : b })
        for bookmark in incoming where (byID[bookmark.id]?.savedAt ?? .distantPast) < bookmark.savedAt {
            byID[bookmark.id] = bookmark
        }
        return byID.values.sorted { $0.savedAt > $1.savedAt }
    }

    /// 키별로 incoming 값이 우선.
    static func sourceEnabled(existing: [String: Bool], incoming: [String: Bool]) -> [String: Bool] {
        existing.merging(incoming) { _, new in new }
    }
}
