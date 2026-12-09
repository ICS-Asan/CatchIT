import Foundation
import Testing
@testable import CatchIT

struct ArticleIDTests {
    @Test func 같은_소스와_URL이면_ID가_같다() {
        let url = URL(string: "https://example.com/a")!
        #expect(Article.makeID(sourceID: "s", url: url) == Article.makeID(sourceID: "s", url: url))
    }

    @Test func 소스가_다르면_ID가_다르다() {
        let url = URL(string: "https://example.com/a")!
        #expect(Article.makeID(sourceID: "a", url: url) != Article.makeID(sourceID: "b", url: url))
    }

    @Test func ID는_SHA256_16진수_64자() {
        let id = Article.makeID(sourceID: "s", url: URL(string: "https://example.com")!)
        #expect(id.count == 64)
        #expect(id.allSatisfy { $0.isHexDigit })
    }
}

func makeArticle(
    _ slug: String,
    source: String = "s",
    published: Date? = nil,
    firstSeen: Date? = nil
) -> Article {
    let url = URL(string: "https://example.com/\(slug)")!
    return Article(
        id: Article.makeID(sourceID: source, url: url),
        sourceID: source,
        title: slug,
        url: url,
        publishedAt: published,
        summary: nil,
        firstSeenAt: firstSeen
    )
}

struct ArticleProcessingTests {
    let now = Date(timeIntervalSince1970: 1_000_000)

    @Test func 처음_보는_글에는_now를_기록한다() {
        let result = ArticleProcessing.merge(fresh: [makeArticle("a")], previous: [], now: now)
        #expect(result.first?.firstSeenAt == now)
    }

    @Test func 이전에_본_글은_firstSeenAt을_이어받는다() {
        let earlier = now.addingTimeInterval(-3600)
        let result = ArticleProcessing.merge(
            fresh: [makeArticle("a")],
            previous: [makeArticle("a", firstSeen: earlier)],
            now: now
        )
        #expect(result.first?.firstSeenAt == earlier)
    }

    @Test func 구버전_캐시의_글은_distantPast로_간주한다() {
        let result = ArticleProcessing.merge(
            fresh: [makeArticle("a")],
            previous: [makeArticle("a", firstSeen: nil)],
            now: now
        )
        #expect(result.first?.firstSeenAt == .distantPast)
    }

    @Test func 최신순으로_정렬하고_발행일이_없으면_처음_본_시각을_쓴다() {
        let old = makeArticle("old", published: now.addingTimeInterval(-7200))
        let undated = makeArticle("undated") // firstSeenAt = now → 가장 최신
        let recent = makeArticle("recent", published: now.addingTimeInterval(-60))
        let result = ArticleProcessing.merge(fresh: [old, undated, recent], previous: [], now: now)
        #expect(result.map(\.title) == ["undated", "recent", "old"])
    }

    @Test func 기준_시각이_같으면_피드_순서를_유지한다() {
        let fresh = (0..<5).map { makeArticle("n\($0)") }
        let result = ArticleProcessing.merge(fresh: fresh, previous: [], now: now)
        #expect(result.map(\.title) == ["n0", "n1", "n2", "n3", "n4"])
    }

    @Test func 상한_개수만큼만_남긴다() {
        let fresh = (0..<80).map { makeArticle("n\($0)", published: now.addingTimeInterval(Double(-$0))) }
        let result = ArticleProcessing.merge(fresh: fresh, previous: [], now: now)
        #expect(result.count == ArticleProcessing.maxArticlesPerSource)
        #expect(result.first?.title == "n0")
    }

    @Test func 중복된_글은_하나만_남긴다() {
        let result = ArticleProcessing.merge(fresh: [makeArticle("a"), makeArticle("a")], previous: [], now: now)
        #expect(result.count == 1)
    }
}
