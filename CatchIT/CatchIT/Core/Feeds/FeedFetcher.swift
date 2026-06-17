import Foundation

actor FeedFetcher {
    struct AdapterResult: Sendable {
        let sourceID: Source.ID
        let result: Result<[Article], Error>
    }

    private let adapters: [FeedAdapter]
    private let retryDelaysNs: [UInt64]

    init(adapters: [FeedAdapter]) {
        self.adapters = adapters
        // 첫 시도 즉시 + 실패 시 1s / 2s / 4s 대기 후 재시도 (최대 4회)
        self.retryDelaysNs = [0, 1_000_000_000, 2_000_000_000, 4_000_000_000]
    }

    func fetchAll() async -> [AdapterResult] {
        await withTaskGroup(of: AdapterResult.self) { group in
            for adapter in adapters {
                group.addTask { [self] in
                    await fetchOne(adapter: adapter)
                }
            }
            var results: [AdapterResult] = []
            for await result in group {
                results.append(result)
            }
            return results
        }
    }

    private func fetchOne(adapter: FeedAdapter) async -> AdapterResult {
        var lastError: Error?
        for delay in retryDelaysNs {
            if delay > 0 {
                try? await Task.sleep(nanoseconds: delay)
            }
            do {
                let articles = try await adapter.fetch()
                return AdapterResult(sourceID: adapter.source.id, result: .success(articles))
            } catch let error as FeedFetchError {
                if case .http(let code) = error, (400..<500).contains(code) {
                    // 4xx는 재시도해도 결과 같음 — 즉시 실패
                    return AdapterResult(sourceID: adapter.source.id, result: .failure(error))
                }
                lastError = error
            } catch {
                lastError = error
            }
        }
        return AdapterResult(
            sourceID: adapter.source.id,
            result: .failure(lastError ?? FeedFetchError.parse("unknown"))
        )
    }
}
