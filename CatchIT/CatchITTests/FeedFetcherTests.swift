import Foundation
import Testing
@testable import CatchIT

/// 호출 횟수를 세고, 정해진 횟수만큼 실패한 뒤 성공하는 테스트용 어댑터.
private nonisolated final class CountingAdapter: FeedAdapter, @unchecked Sendable {
    let source = Source(
        id: "counting", name: "counting", kind: .rss,
        endpoint: URL(string: "https://example.com")!, isEnabled: true, category: .news
    )
    private let lock = NSLock()
    private var _calls = 0
    private let failures: Int
    private let error: Error

    init(failures: Int, error: Error = URLError(.timedOut)) {
        self.failures = failures
        self.error = error
    }

    var calls: Int { lock.withLock { _calls } }

    func fetch() async throws -> [Article] {
        let n = lock.withLock { _calls += 1; return _calls }
        if n <= failures { throw error }
        return [makeArticle("ok", source: source.id)]
    }
}

struct FeedFetcherTests {
    private let noDelay: [UInt64] = [0, 0, 0, 0]

    @Test func 실패하면_재시도해서_성공한다() async {
        let adapter = CountingAdapter(failures: 2)
        let results = await FeedFetcher(adapters: [adapter], retryDelaysNs: noDelay).fetchAll()
        #expect(adapter.calls == 3)
        #expect((try? results.first?.result.get())?.count == 1)
    }

    @Test func 계속_실패하면_최대_횟수_후_포기한다() async {
        let adapter = CountingAdapter(failures: .max)
        let results = await FeedFetcher(adapters: [adapter], retryDelaysNs: noDelay).fetchAll()
        #expect(adapter.calls == 4)
        #expect((try? results.first?.result.get()) == nil)
    }

    @Test func HTTP_4xx는_재시도하지_않는다() async {
        let adapter = CountingAdapter(failures: .max, error: FeedFetchError.http(404))
        _ = await FeedFetcher(adapters: [adapter], retryDelaysNs: noDelay).fetchAll()
        #expect(adapter.calls == 1)
    }

    @Test func 취소되면_재시도하지_않는다() async {
        let adapter = CountingAdapter(failures: .max)
        // 재시도 대기가 길어도 취소 시 sleep은 즉시 반환됨 → 수정 전엔 4회 연속 호출됐음.
        let fetcher = FeedFetcher(adapters: [adapter], retryDelaysNs: [0, 10_000_000_000, 10_000_000_000, 10_000_000_000])
        let task = Task { await fetcher.fetchAll() }
        task.cancel()
        _ = await task.value
        #expect(adapter.calls <= 1)
    }
}
