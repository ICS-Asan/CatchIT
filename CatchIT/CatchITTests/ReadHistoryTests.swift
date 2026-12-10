import Foundation
import Testing
@testable import CatchIT

struct ReadHistoryTests {
    private let t0 = Date(timeIntervalSince1970: 1_000)

    @Test func 읽은_글은_맨_앞에_기록된다() {
        var records: [ReadRecord] = []
        records = ReadHistory.recording(makeArticle("a"), at: t0, in: records)
        records = ReadHistory.recording(makeArticle("b"), at: t0.addingTimeInterval(1), in: records)
        #expect(records.map(\.article.title) == ["b", "a"])
    }

    @Test func 다시_읽으면_중복없이_맨_앞으로_옮기고_시각을_갱신한다() {
        var records = ReadHistory.recording(makeArticle("a"), at: t0, in: [])
        records = ReadHistory.recording(makeArticle("b"), at: t0.addingTimeInterval(1), in: records)
        records = ReadHistory.recording(makeArticle("a"), at: t0.addingTimeInterval(2), in: records)
        #expect(records.map(\.article.title) == ["a", "b"])
        #expect(records.first?.readAt == t0.addingTimeInterval(2))
    }

    @Test func 상한을_넘는_오래된_기록은_정리된다() {
        let records = (0..<5).map { ReadRecord(article: makeArticle("n\($0)"), readAt: t0) }
        let pruned = ReadHistory.pruned(records, keeping: [], limit: 3)
        #expect(pruned.map(\.article.title) == ["n0", "n1", "n2"])
    }

    @Test func 현재_피드에_있는_글의_기록은_상한과_무관하게_유지된다() {
        let records = (0..<5).map { ReadRecord(article: makeArticle("n\($0)"), readAt: t0) }
        let inFeed = makeArticle("n4").id
        let pruned = ReadHistory.pruned(records, keeping: [inFeed], limit: 3)
        #expect(pruned.map(\.article.title) == ["n0", "n1", "n2", "n4"])
    }
}

struct NewArticleBaselineTests {
    private let baseline = Date(timeIntervalSince1970: 10_000)

    @Test func 소스의_첫_수집분은_새_글이_아니다() {
        // 설치 직후: 마지막 오픈 기록 없음, 첫 수집분의 firstSeenAt == baseline
        let first = makeArticle("first", firstSeen: baseline)
        #expect(!ArticleProcessing.isNew(first, since: .distantPast, baseline: baseline))
    }

    @Test func 첫_수집_이후에_들어온_글은_새_글이다() {
        let later = makeArticle("later", firstSeen: baseline.addingTimeInterval(1800))
        #expect(ArticleProcessing.isNew(later, since: .distantPast, baseline: baseline))
    }

    @Test func 마지막_오픈_이전에_들어온_글은_기준선과_무관하게_새_글이_아니다() {
        let opened = baseline.addingTimeInterval(3600)
        let seen = makeArticle("seen", firstSeen: baseline.addingTimeInterval(1800))
        #expect(!ArticleProcessing.isNew(seen, since: opened, baseline: baseline))
    }
}
