import Foundation

actor FeedFetcher {
    struct AdapterResult: Sendable {
        let sourceID: Source.ID
        let result: Result<[Article], Error>
    }

    private let adapters: [FeedAdapter]
    private let retryDelaysNs: [UInt64]

    init(
        adapters: [FeedAdapter],
        // 첫 시도 즉시 + 실패 시 1s / 2s / 4s 대기 후 재시도 (최대 4회)
        retryDelaysNs: [UInt64] = [0, 1_000_000_000, 2_000_000_000, 4_000_000_000]
    ) {
        self.adapters = adapters
        self.retryDelaysNs = retryDelaysNs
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
            // 새로고침이 취소됐으면 재시도하지 않음 (취소 시 sleep이 즉시 반환되어 요청만 반복됨).
            if Task.isCancelled {
                return AdapterResult(sourceID: adapter.source.id, result: .failure(lastError ?? CancellationError()))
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
