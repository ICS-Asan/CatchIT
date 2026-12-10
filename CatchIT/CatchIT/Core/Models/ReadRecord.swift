import Foundation

/// 읽은 글 기록. 피드에서 빠진 뒤에도 "읽은 글" 탭에 보이도록 글 스냅샷을 함께 저장.
nonisolated struct ReadRecord: Identifiable, Codable, Hashable, Sendable {
    var id: Article.ID { article.id }
    let article: Article
    let readAt: Date
}

/// 읽은 기록 계산. 저장·적용은 호출 측(AppState) 책임.
nonisolated enum ReadHistory {
    /// "읽은 글" 탭에 남길 최근 기록 수. 현재 피드에 있는 글의 기록은 이와 별개로 유지.
    static let maxRecords = 200

    /// 글을 읽음으로 기록. 이미 있으면 맨 앞으로 옮기고 시각 갱신. 결과는 최근 읽은 순.
    static func recording(_ article: Article, at date: Date, in records: [ReadRecord]) -> [ReadRecord] {
        [ReadRecord(article: article, readAt: date)] + records.filter { $0.id != article.id }
    }

    /// 최근 `limit`개 + 현재 피드에 남아 있는 글(`keeping`)의 기록만 유지.
    /// → 피드에 있는 글의 읽음 표시는 개수와 무관하게 유지되고, 오래된 기록은 정리됨.
    static func pruned(_ records: [ReadRecord], keeping ids: Set<Article.ID>, limit: Int = maxRecords) -> [ReadRecord] {
        records.enumerated()
            .filter { $0.offset < limit || ids.contains($0.element.id) }
            .map(\.element)
    }
}
