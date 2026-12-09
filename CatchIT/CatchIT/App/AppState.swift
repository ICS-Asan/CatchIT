import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class AppState {
    var sources: [Source] = SourcesRegistry.defaults
    var articlesBySource: [Source.ID: [Article]] = [:]
    var bookmarks: [Bookmark] = []
    var lastOpenedAt: Date = Preferences.lastOpenedAt ?? .distantPast
    var refreshIntervalSeconds: Int = Preferences.refreshIntervalSeconds
    var isRefreshing: Bool = false
    var lastErrorBySource: [Source.ID: String] = [:]
    var lastRefreshedAt: Date?

    // 업데이트
    var availableUpdate: ReleaseInfo?
    var isCheckingUpdate: Bool = false
    var updateCheckError: String?
    var lastUpdateCheckedAt: Date?

    private let bookmarkStore = BookmarkStore()
    private let feedCache = FeedCache()
    private var didBootstrap = false

    private var refreshTask: Task<Void, Never>?
    private var currentRefreshTask: Task<Void, Never>?
    private var refreshGeneration: Int = 0

    var enabledSources: [Source] {
        sources.filter(\.isEnabled)
    }

    var allArticlesSorted: [Article] {
        let fallback = lastRefreshedAt ?? Date()
        return enabledSources
            .flatMap { articlesBySource[$0.id] ?? [] }
            .sorted { ($0.effectiveDate ?? fallback) > ($1.effectiveDate ?? fallback) }
    }

    func articles(for sourceID: Source.ID) -> [Article] {
        let fallback = lastRefreshedAt ?? Date()
        return (articlesBySource[sourceID] ?? [])
            .sorted { ($0.effectiveDate ?? fallback) > ($1.effectiveDate ?? fallback) }
    }

    var bookmarkedIDs: Set<Article.ID> {
        Set(bookmarks.map(\.id))
    }

    func isBookmarked(_ articleID: Article.ID) -> Bool {
        bookmarkedIDs.contains(articleID)
    }

    var hasNewArticles: Bool {
        for source in enabledSources {
            for article in articlesBySource[source.id] ?? [] {
                // 발행일이 없으면 처음 가져온 시각으로 판단.
                if let date = article.effectiveDate, date > lastOpenedAt {
                    return true
                }
            }
        }
        return false
    }

    /// 앱 첫 등장 시 1회. load 끝난 후 refresh를 별도 Task로 시작 → view lifecycle과 분리.
    func bootstrap() async {
        guard !didBootstrap else { return }

        applyEnabledPreferences()

        let cached = await feedCache.load()
        if !cached.isEmpty {
            articlesBySource = cached
        }
        bookmarks = await bookmarkStore.load()

        didBootstrap = true

        setupWakeObserver()
        refresh()
        startAutoRefresh()

        Task { await self.checkForUpdates() }
    }

    /// GitHub Releases에서 최신 버전 확인 후 현재 앱 버전과 비교.
    func checkForUpdates() async {
        guard !isCheckingUpdate else { return }
        isCheckingUpdate = true
        defer { isCheckingUpdate = false }

        do {
            let latest = try await UpdateChecker().fetchLatest()
            let current = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0"
            if UpdateChecker.isNewer(latest.versionString, than: current) {
                availableUpdate = latest
            } else {
                availableUpdate = nil
            }
            updateCheckError = nil
        } catch {
            updateCheckError = error.localizedDescription
        }
        lastUpdateCheckedAt = Date()
    }

    /// 시스템 sleep에서 깨어났을 때 즉시 wall clock 검증 + 필요 시 refresh.
    private func setupWakeObserver() {
        Task { @MainActor [weak self] in
            let stream = NSWorkspace.shared.notificationCenter.notifications(
                named: NSWorkspace.didWakeNotification
            )
            for await _ in stream {
                self?.checkAndRefreshIfDue()
            }
        }
    }

    /// 마지막 refresh로부터 `refreshIntervalSeconds`가 지났으면 새로고침. 아니면 skip.
    private func checkAndRefreshIfDue() {
        let interval = TimeInterval(refreshIntervalSeconds)
        let last = lastRefreshedAt ?? .distantPast
        if Date().timeIntervalSince(last) >= interval {
            refreshIfIdle()
        }
    }

    func applyEnabledPreferences() {
        let stored = Preferences.sourceEnabled
        guard !stored.isEmpty else { return }
        sources = sources.map { source in
            var copy = source
            if let isEnabled = stored[source.id] {
                copy.isEnabled = isEnabled
            }
            return copy
        }
    }

    /// 사용자/시스템 명시 새로고침. 진행 중인 fetch가 있으면 cancel + 새 task 시작.
    /// view lifecycle과 무관한 별도 Task로 실행되어 팝오버가 닫혀도 계속 진행.
    func refresh() {
        currentRefreshTask?.cancel()
        refreshGeneration += 1
        let myGen = refreshGeneration
        isRefreshing = true

        currentRefreshTask = Task { [weak self] in
            await self?.performRefresh(generation: myGen)
        }
    }

    /// 자동 새로고침용. 이미 진행 중이면 skip.
    func refreshIfIdle() {
        // 완료된 Task는 isCancelled == false로 남으므로 Task 참조가 아닌 진행 플래그로 판단.
        if isRefreshing { return }
        refresh()
    }

    private func performRefresh(generation: Int) async {
        let adapters = SourcesRegistry.makeAdapters(for: enabledSources, previous: articlesBySource)
        let fetcher = FeedFetcher(adapters: adapters)
        let results = await fetcher.fetchAll()

        // 더 새로운 refresh가 시작됐으면 결과 폐기.
        guard generation == refreshGeneration else { return }

        let now = Date()
        for entry in results {
            switch entry.result {
            case .success(let articles):
                articlesBySource[entry.sourceID] = ArticleProcessing.merge(
                    fresh: articles,
                    previous: articlesBySource[entry.sourceID] ?? [],
                    now: now
                )
                lastErrorBySource.removeValue(forKey: entry.sourceID)
            case .failure(let error):
                // 의도된 cancel은 사용자 에러 메시지에서 제외.
                if Self.isCancellationError(error) { continue }
                lastErrorBySource[entry.sourceID] = error.localizedDescription
            }
        }
        lastRefreshedAt = Date()
        isRefreshing = false
        currentRefreshTask = nil

        let snapshot = articlesBySource
        Task.detached(priority: .utility) { [feedCache] in
            try? await feedCache.save(snapshot)
        }
    }

    nonisolated private static func isCancellationError(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if let urlError = error as? URLError, urlError.code == .cancelled { return true }
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain, ns.code == NSURLErrorCancelled { return true }
        return false
    }

    func toggleBookmark(for article: Article) {
        if let index = bookmarks.firstIndex(where: { $0.id == article.id }) {
            bookmarks.remove(at: index)
        } else {
            bookmarks.append(Bookmark(article: article, savedAt: Date()))
        }
        let snapshot = bookmarks
        Task.detached(priority: .utility) { [bookmarkStore] in
            try? await bookmarkStore.save(snapshot)
        }
    }

    func toggleSource(_ sourceID: Source.ID) {
        guard let index = sources.firstIndex(where: { $0.id == sourceID }) else { return }
        sources[index].isEnabled.toggle()
        var enabledMap = Preferences.sourceEnabled
        enabledMap[sourceID] = sources[index].isEnabled
        Preferences.sourceEnabled = enabledMap

        if !sources[index].isEnabled {
            articlesBySource.removeValue(forKey: sourceID)
            lastErrorBySource.removeValue(forKey: sourceID)
        } else {
            refresh()
        }
    }

    func makeBackupBundle() -> BackupBundle {
        BackupBundle(
            schemaVersion: BackupBundle.currentSchemaVersion,
            exportedAt: Date(),
            appVersion: (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0",
            bookmarks: bookmarks,
            sourceEnabled: Dictionary(uniqueKeysWithValues: sources.map { ($0.id, $0.isEnabled) }),
            preferences: BackupBundle.PreferencesSnapshot(refreshIntervalSeconds: refreshIntervalSeconds)
        )
    }

    func importBundle(_ bundle: BackupBundle, strategy: ImportStrategy) async {
        switch strategy {
        case .merge:
            var byID: [Article.ID: Bookmark] = Dictionary(uniqueKeysWithValues: bookmarks.map { ($0.id, $0) })
            for incoming in bundle.bookmarks where (byID[incoming.id]?.savedAt ?? .distantPast) < incoming.savedAt {
                byID[incoming.id] = incoming
            }
            bookmarks = Array(byID.values).sorted { $0.savedAt > $1.savedAt }

            var enabledMap = Preferences.sourceEnabled
            for (key, value) in bundle.sourceEnabled {
                enabledMap[key] = value
            }
            Preferences.sourceEnabled = enabledMap

        case .replace:
            bookmarks = bundle.bookmarks.sorted { $0.savedAt > $1.savedAt }
            Preferences.sourceEnabled = bundle.sourceEnabled
        }

        applyEnabledPreferences()
        setRefreshIntervalSeconds(bundle.preferences.refreshIntervalSeconds)

        let snapshot = bookmarks
        Task.detached(priority: .utility) { [bookmarkStore] in
            try? await bookmarkStore.save(snapshot)
        }
    }

    func setRefreshIntervalSeconds(_ seconds: Int) {
        refreshIntervalSeconds = seconds
        Preferences.refreshIntervalSeconds = seconds
        startAutoRefresh()
    }

    func markOpened() {
        lastOpenedAt = Date()
        Preferences.lastOpenedAt = lastOpenedAt
    }

    /// 백그라운드 자동 새로고침 루프. 5분마다 wall clock으로 검증 후 필요 시 refresh.
    /// - 정상 동작: 5분 polling + `lastRefreshedAt` 비교 → 30분 주기 ±5분 정확도
    /// - 시스템 sleep 중: Task 일시 정지 (SuspendingClock). wake 후 polling 재개 +
    ///   `didWakeNotification`이 즉시 검증을 트리거하므로 1초 이내에 catch-up 가능.
    /// - App Nap throttle: polling이 늘어나도 wall clock 기준이라 결과적으로 정확.
    func startAutoRefresh() {
        refreshTask?.cancel()
        refreshTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                try? await Task.sleep(nanoseconds: 300 * 1_000_000_000)
                if Task.isCancelled { break }
                self.checkAndRefreshIfDue()
            }
        }
    }
}
