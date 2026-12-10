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
    /// 이번에 팝오버를 열기 직전의 lastOpenedAt. 글 목록의 "새 글" 표시 기준.
    /// 열자마자 lastOpenedAt이 갱신돼도 열어 둔 동안은 표시가 유지되고, 다음에 열 때 사라짐.
    private(set) var newMarkerCutoff: Date = Preferences.lastOpenedAt ?? .distantPast
    /// 소스별 첫 수집 시각. 첫 수집분은 새 글로 치지 않음.
    private var sourceBaselineAt: [Source.ID: Date] = Preferences.sourceBaselineAt
    /// 최근 읽은 순. 읽음 표시와 "읽은 글" 탭에 사용.
    private(set) var readHistory: [ReadRecord] = [] {
        didSet { readIDs = Set(readHistory.map(\.id)) }
    }
    private(set) var readIDs: Set<Article.ID> = []
    var refreshIntervalSeconds: Int = Preferences.refreshIntervalSeconds
    var textSize: TextSize = Preferences.textSize {
        didSet { Preferences.textSize = textSize }
    }
    var isRefreshing: Bool = false
    var lastErrorBySource: [Source.ID: String] = [:]
    var lastRefreshedAt: Date?

    // 업데이트
    var availableUpdate: ReleaseInfo?
    var isCheckingUpdate: Bool = false
    var updateCheckError: String?
    var lastUpdateCheckedAt: Date?

    private let bookmarkStore = BookmarkStore()
    private let readHistoryStore = ReadHistoryStore()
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

    /// 메뉴바 dot: 마지막으로 연 뒤 새로 들어온 글이 있는지.
    var hasNewArticles: Bool {
        enabledSources.contains { source in
            ArticleProcessing.containsNew(
                articlesBySource[source.id] ?? [],
                since: lastOpenedAt,
                baseline: sourceBaselineAt[source.id]
            )
        }
    }

    /// 글 목록의 "새 글" 표시: 이번에 열기 전 마지막 오픈 이후 들어온 글.
    func isNew(_ article: Article) -> Bool {
        ArticleProcessing.isNew(article, since: newMarkerCutoff, baseline: sourceBaselineAt[article.sourceID])
    }

    func newCount(for sourceID: Source.ID) -> Int {
        (articlesBySource[sourceID] ?? []).filter(isNew).count
    }

    var newCountAll: Int {
        enabledSources.reduce(0) { $0 + newCount(for: $1.id) }
    }

    func isRead(_ articleID: Article.ID) -> Bool {
        readIDs.contains(articleID)
    }

    nonisolated static var currentAppVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0"
    }

    /// 앱 실행 시 1회 (CatchITApp.init). load 끝난 후 refresh를 별도 Task로 시작 → view lifecycle과 분리.
    func bootstrap() async {
        // await 전에 표시해 중복 호출이 겹쳐도 한 번만 실행.
        guard !didBootstrap else { return }
        didBootstrap = true

        applyEnabledPreferences()

        let cached = await feedCache.load()
        if !cached.isEmpty {
            articlesBySource = cached
        }
        bookmarks = await bookmarkStore.load()
        readHistory = await readHistoryStore.load()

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
            if UpdateChecker.isNewer(latest.versionString, than: Self.currentAppVersion) {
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
    /// 앱 업데이트 확인도 하루에 한 번 함께 수행 (앱을 며칠씩 켜 두는 경우 대비).
    private func checkAndRefreshIfDue() {
        let interval = TimeInterval(refreshIntervalSeconds)
        let last = lastRefreshedAt ?? .distantPast
        if Date().timeIntervalSince(last) >= interval {
            refreshIfIdle()
        }
        let updateCheckInterval: TimeInterval = 24 * 60 * 60
        if Date().timeIntervalSince(lastUpdateCheckedAt ?? .distantPast) >= updateCheckInterval {
            Task { await self.checkForUpdates() }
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
                let previous = articlesBySource[entry.sourceID] ?? []
                if previous.isEmpty {
                    // 첫 수집(설치 직후·소스를 다시 켠 직후): 이번 글들은 새 글로 치지 않음.
                    sourceBaselineAt[entry.sourceID] = now
                }
                articlesBySource[entry.sourceID] = ArticleProcessing.merge(
                    fresh: articles,
                    previous: previous,
                    now: now
                )
                lastErrorBySource.removeValue(forKey: entry.sourceID)
            case .failure(let error):
                // 의도된 cancel은 사용자 에러 메시지에서 제외.
                if Self.isCancellationError(error) { continue }
                lastErrorBySource[entry.sourceID] = error.localizedDescription
            }
        }
        Preferences.sourceBaselineAt = sourceBaselineAt
        lastRefreshedAt = Date()
        isRefreshing = false
        currentRefreshTask = nil
        pruneReadHistory()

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
            appVersion: Self.currentAppVersion,
            bookmarks: bookmarks,
            sourceEnabled: Dictionary(uniqueKeysWithValues: sources.map { ($0.id, $0.isEnabled) }),
            preferences: BackupBundle.PreferencesSnapshot(refreshIntervalSeconds: refreshIntervalSeconds)
        )
    }

    func importBundle(_ bundle: BackupBundle, strategy: ImportStrategy) async {
        switch strategy {
        case .merge:
            bookmarks = BackupMerge.bookmarks(existing: bookmarks, incoming: bundle.bookmarks)
            Preferences.sourceEnabled = BackupMerge.sourceEnabled(
                existing: Preferences.sourceEnabled,
                incoming: bundle.sourceEnabled
            )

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

    /// 팝오버가 열릴 때. 새 글 표시 기준을 직전 오픈 시각으로 고정한 뒤 오픈 시각 갱신.
    func markOpened() {
        newMarkerCutoff = lastOpenedAt
        lastOpenedAt = Date()
        Preferences.lastOpenedAt = lastOpenedAt
    }

    /// 글을 열었을 때 읽음으로 기록.
    func markRead(_ article: Article) {
        let recorded = ReadHistory.recording(article, at: Date(), in: readHistory)
        readHistory = ReadHistory.pruned(recorded, keeping: currentFeedIDs)
        saveReadHistory()
    }

    /// 우클릭 "안 읽음으로 표시": 기록에서 빼서 흐림 해제 + 읽은 글 탭에서도 제거.
    func markUnread(_ articleID: Article.ID) {
        guard readIDs.contains(articleID) else { return }
        readHistory.removeAll { $0.id == articleID }
        saveReadHistory()
    }

    func clearReadHistory() {
        readHistory = []
        saveReadHistory()
    }

    private var currentFeedIDs: Set<Article.ID> {
        Set(articlesBySource.values.joined().map(\.id))
    }

    /// 새로고침 후: 최근 기록 + 현재 피드에 남아 있는 글의 기록만 유지. 바뀐 경우에만 저장.
    private func pruneReadHistory() {
        let pruned = ReadHistory.pruned(readHistory, keeping: currentFeedIDs)
        guard pruned.count != readHistory.count else { return }
        readHistory = pruned
        saveReadHistory()
    }

    private func saveReadHistory() {
        let snapshot = readHistory
        Task.detached(priority: .utility) { [readHistoryStore] in
            try? await readHistoryStore.save(snapshot)
        }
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
