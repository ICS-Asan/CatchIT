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
