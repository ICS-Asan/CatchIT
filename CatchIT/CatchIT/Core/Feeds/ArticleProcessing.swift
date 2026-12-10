import Foundation

/// fetch 결과 후처리: 처음 본 시각 이어받기 + 최신순 정렬 + 소스당 개수 상한.
nonisolated enum ArticleProcessing {
    static let maxArticlesPerSource = 50

    /// `since` 이후에 처음 가져온 글인지. 발행일이 아니라 앱에 들어온 시각 기준 →
    /// 발행 후 늦게 피드에 올라온 글도 놓치지 않음.
    /// - `baseline`: 그 소스를 처음 가져온 시각. 첫 수집분(설치 직후, 소스를 다시 켠 직후)은
    ///   이미 있던 글로 보고 신규에서 제외 (첫 수집분의 firstSeenAt == baseline).
    /// - firstSeenAt이 없는 글(구버전 캐시)은 신규 아님.
    static func isNew(_ article: Article, since: Date, baseline: Date? = nil) -> Bool {
        guard let firstSeenAt = article.firstSeenAt else { return false }
        return firstSeenAt > since && firstSeenAt > (baseline ?? .distantPast)
    }

    static func containsNew(_ articles: [Article], since: Date, baseline: Date? = nil) -> Bool {
        articles.contains { isNew($0, since: since, baseline: baseline) }
    }

    /// - `previous`에 있던 글은 그 `firstSeenAt`을 이어받음.
    ///   구버전 캐시처럼 값이 없으면 `.distantPast`로 간주 → 업데이트 직후 기존 글이 신규로 잡히지 않음.
    /// - 처음 보는 글은 `now`를 기록.
    /// - `effectiveDate` 내림차순 정렬(같으면 피드 원래 순서 유지) 후 `limit`개만 남김.
    static func merge(
        fresh: [Article],
        previous: [Article],
        now: Date,
        limit: Int = maxArticlesPerSource
    ) -> [Article] {
        let previousByID = Dictionary(previous.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<Article.ID>()

        let stamped: [Article] = fresh.compactMap { article in
            guard seen.insert(article.id).inserted else { return nil }
            var copy = article
            if let old = previousByID[article.id] {
                copy.firstSeenAt = old.firstSeenAt ?? .distantPast
            } else {
                copy.firstSeenAt = now
            }
            return copy
        }

        return stamped.enumerated()
            .sorted { lhs, rhs in
                let l = lhs.element.effectiveDate ?? .distantPast
                let r = rhs.element.effectiveDate ?? .distantPast
                return l != r ? l > r : lhs.offset < rhs.offset
            }
            .prefix(limit)
            .map(\.element)
    }
}
