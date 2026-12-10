import SwiftUI
import TipKit

struct FeedView: View {
    @Environment(AppState.self) private var appState
    @State private var selection: Selection = .all

    /// 검색어. 탭을 옮겨도 유지되고, 선택한 탭 안에서만 거름.
    @State private var searchText = ""
    @FocusState private var isSearchFocused: Bool

    /// 요약 미리보기: 마우스가 올라간 글 → 잠시 머물면 미리보기 표시.
    @State private var hoveredID: Article.ID?
    @State private var previewID: Article.ID?
    @State private var hoverTask: Task<Void, Never>?
    /// 마우스를 누른 글: 다른 글로 옮겨 갈 때까지 미리보기를 띄우지 않음 (우클릭 메뉴·클릭과 겹침 방지).
    @State private var previewSuppressedID: Article.ID?
    @State private var mouseDownMonitor: Any?
    /// 마지막으로 마우스를 누른 창과 위치. 공유 시트를 우클릭한 자리에 띄우는 기준점.
    @State private var lastMouseDown: (window: NSWindow?, location: NSPoint)?
    private let previewTip = SummaryPreviewTip()
    private static let previewDelay: Duration = .milliseconds(500)

    /// settings 윈도우를 메뉴바 팝오버와 같은 `.popUpMenu` level로 raise해서
    /// 둘 다 띄워 두되 settings가 위로 오게 함.
    /// settings 닫으면 자연스럽게 사라지고, 그때까지는 다른 앱 위에도 떠 있게 됨.
    private func bringSettingsWindowToFront() {
        for window in NSApp.windows {
            let identifier = window.identifier?.rawValue ?? ""
            let title = window.title
            let isSettings = identifier.contains("Settings")
                || title.contains("환경설정")
                || title.localizedCaseInsensitiveContains("settings")
            if isSettings {
                window.level = .popUpMenu
                window.collectionBehavior.insert(.moveToActiveSpace)
                window.makeKeyAndOrderFront(nil)
                window.orderFrontRegardless()
            }
        }
    }

    private var textSize: TextSize { appState.textSize }

    enum Selection: Hashable {
        case all
        case source(Source.ID)
        case saved
        case history
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: textSize.sidebarWidth)
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            // 팝오버가 보일 때마다 신규 dot 리셋. bootstrap은 앱 실행 시 CatchITApp에서 수행.
            appState.markOpened()
            installMouseDownMonitor()
        }
        .onDisappear {
            removeMouseDownMonitor()
            hidePreview()
        }
    }

    /// 클릭·우클릭 순간 미리보기를 숨김. SwiftUI는 우클릭 메뉴가 열리는 시점을 알려주지 않아
    /// 마우스 누름 이벤트를 직접 관찰 (이벤트는 그대로 통과시킴).
    private func installMouseDownMonitor() {
        guard mouseDownMonitor == nil else { return }
        mouseDownMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { event in
            lastMouseDown = (event.window, event.locationInWindow)
            previewSuppressedID = hoveredID
            hidePreview()
            return event
        }
    }

    private func removeMouseDownMonitor() {
        if let mouseDownMonitor {
            NSEvent.removeMonitor(mouseDownMonitor)
        }
        mouseDownMonitor = nil
    }

    private func hidePreview() {
        hoverTask?.cancel()
        previewID = nil
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 헤더 (sticky)
            HStack(spacing: 8) {
                Text("Catch IT").font(.system(size: textSize.body, weight: .semibold))
                Spacer()
                Button {
                    appState.refresh()
                } label: {
                    Image(systemName: appState.isRefreshing ? "arrow.triangle.2.circlepath.circle" : "arrow.clockwise")
                }
                .buttonStyle(.plain)
                .disabled(appState.isRefreshing)
                SettingsLink {
                    Image(systemName: "gearshape")
                }
                .simultaneousGesture(TapGesture().onEnded {
                    NSApp.activate(ignoringOtherApps: true)
                    // SettingsLink가 윈도우 만든 다음 turn에 명시적으로 front raise.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        bringSettingsWindowToFront()
                    }
                })
                .buttonStyle(.plain)
                .help("환경설정")
                Menu {
                    Button("Catch IT 종료") {
                        NSApp.terminate(nil)
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("더 보기")
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 6)

            // 스크롤 영역
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    sidebarRow("All", systemImage: "tray.full", selection: .all, newCount: appState.newCountAll)

                    ForEach(Source.Category.allCases) { category in
                        let sources = appState.enabledSources.filter { $0.category == category }
                        if !sources.isEmpty {
                            Text(category.displayName)
                                .font(.system(size: textSize.caption, weight: .semibold))
                                .textCase(.uppercase)
                                .foregroundStyle(.tertiary)
                                .padding(.top, 10)
                                .padding(.leading, 8)
                                .padding(.bottom, 2)

                            ForEach(sources) { source in
                                let errorMessage = appState.lastErrorBySource[source.id]
                                sidebarRow(
                                    source.name,
                                    systemImage: "newspaper",
                                    selection: .source(source.id),
                                    hasError: errorMessage != nil,
                                    newCount: appState.newCount(for: source.id)
                                )
                                if let errorMessage {
                                    let displayed = errorMessage.isEmpty ? "Fetch 실패 — 다음 새로고침 시 재시도" : errorMessage
                                    Text(displayed)
                                        .font(.system(size: textSize.caption))
                                        .foregroundStyle(.orange)
                                        .lineLimit(2)
                                        .padding(.leading, 28)
                                        .padding(.trailing, 6)
                                        .padding(.bottom, 2)
                                }
                            }
                        }
                    }

                    Divider().padding(.vertical, 6)
                    sidebarRow(
                        "Saved",
                        systemImage: "star.fill",
                        selection: .saved,
                        count: appState.bookmarks.count
                    )
                    sidebarRow("읽은 글", systemImage: "clock.arrow.circlepath", selection: .history)
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 6)
            }

            footer
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
        }
        .background(Color(NSColor.windowBackgroundColor).opacity(0.5))
    }

    /// 하단 (sticky): 앱 업데이트 알림 + 현재 버전 + 뉴스 갱신 시각.
    /// "업데이트"가 앱 업데이트와 헷갈리지 않도록 피드 쪽은 "뉴스 업데이트"로 표기.
    private var footer: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let update = appState.availableUpdate {
                Button {
                    NSWorkspace.shared.open(update.htmlURL)
                } label: {
                    Label("\(update.tagName) 사용 가능", systemImage: "arrow.up.circle.fill")
                        .font(.system(size: textSize.caption + 1, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
                .help("릴리즈 페이지에서 새 버전 받기")
                .padding(.bottom, 2)
            }
            Text("Catch IT v\(AppState.currentAppVersion)")
            if let lastRefreshedAt = appState.lastRefreshedAt {
                Text("뉴스 업데이트 \(lastRefreshedAt.formatted(date: .omitted, time: .shortened))")
            } else if appState.isRefreshing {
                Text("뉴스 불러오는 중…")
            }
        }
        .font(.system(size: textSize.caption))
        .foregroundStyle(.tertiary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func sidebarRow(
        _ title: String,
        systemImage: String,
        selection target: Selection,
        hasError: Bool = false,
        count: Int? = nil,
        newCount: Int = 0
    ) -> some View {
        Button {
            selection = target
        } label: {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .frame(width: 16)
                Text(title)
                    .lineLimit(1)
                Spacer()
                if newCount > 0 {
                    Text("\(newCount)")
                        .font(.system(size: textSize.caption, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .help("새 글 \(newCount)개")
                }
                if let count, count > 0 {
                    Text("\(count)")
                        .font(.system(size: textSize.caption))
                        .foregroundStyle(.secondary)
                }
                if hasError {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.system(size: textSize.caption + 1))
                }
            }
            .font(.system(size: textSize.body))
            .padding(.vertical, 4)
            .padding(.horizontal, 6)
            .background(selection == target ? Color.accentColor.opacity(0.18) : .clear)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var content: some View {
        VStack(spacing: 0) {
            searchBar
            Divider()
            articleList
        }
    }

    /// 항상 보이는 검색창. ⌘F로 바로 입력, 오른쪽 ⓧ로 지움 (Esc는 팝오버 닫기와 헷갈려 쓰지 않음).
    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("검색", text: $searchText)
                .textFieldStyle(.plain)
                .focused($isSearchFocused)
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("검색어 지우기")
            }
        }
        .font(.system(size: textSize.body))
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
        .padding(8)
        .background {
            // ⌘F 단축키 수신용 (보이지 않는 버튼)
            Button("") { isSearchFocused = true }
                .keyboardShortcut("f", modifiers: .command)
                .opacity(0)
                .accessibilityHidden(true)
        }
    }

    private var trimmedQuery: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @ViewBuilder
    private var articleList: some View {
        let articles = ArticleSearch.filter(currentArticles, query: trimmedQuery, sourceName: sourceName(for:))
        let isSearching = !trimmedQuery.isEmpty

        if isSearching {
            Text("\"\(trimmedQuery)\" 검색 결과 \(articles.count)개")
                .font(.system(size: textSize.meta))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            Divider()
        }

        if articles.isEmpty {
            VStack(spacing: 8) {
                if appState.isRefreshing && !isSearching {
                    ProgressView()
                    Text("불러오는 중…").font(.system(size: textSize.meta)).foregroundStyle(.secondary)
                } else {
                    Image(systemName: isSearching ? "magnifyingglass" : "tray")
                        .font(.system(size: 28))
                        .foregroundStyle(.secondary)
                    Text(isSearching ? "검색 결과가 없습니다" : emptyMessage)
                        .font(.system(size: textSize.body))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    TipView(previewTip)
                        .padding(8)
                    ForEach(articles) { article in
                        row(for: article)
                        Divider()
                    }
                }
            }
            .overlayPreferenceValue(RowBoundsKey.self) { anchors in
                GeometryReader { proxy in
                    previewOverlay(anchors: anchors, proxy: proxy, articles: articles)
                }
            }
        }
    }

    private func row(for article: Article) -> some View {
        let isBookmarked = appState.isBookmarked(article.id)
        let isRead = appState.isRead(article.id)
        return ArticleRow(
            article: article,
            sourceName: sourceName(for: article.sourceID),
            isNew: showsNewMarker && appState.isNew(article),
            isRead: showsReadStyle && isRead,
            isBookmarked: isBookmarked,
            textSize: textSize,
            onOpen: { open(article) },
            onToggleBookmark: { appState.toggleBookmark(for: article) },
            onHover: { hovering in hoverChanged(article, hovering: hovering) }
        )
        .anchorPreference(key: RowBoundsKey.self, value: .bounds) { [article.id: $0] }
        .contextMenu {
            Button("열기") { open(article) }
            Divider()
            Button("링크 복사") { copyLink(article) }
            Button("공유…") { share(article) }
            Divider()
            Button(isBookmarked ? "북마크 해제" : "북마크") { appState.toggleBookmark(for: article) }
            if isRead {
                Button("안 읽음으로 표시") { appState.markUnread(article.id) }
            } else {
                Button("읽음으로 표시") { appState.markRead(article) }
            }
        }
    }

    private func open(_ article: Article) {
        appState.markRead(article)
        NSWorkspace.shared.open(article.url)
    }

    /// 시스템 공유 시트(NSSharingServicePicker)를 우클릭한 자리에 띄움.
    /// SwiftUI ShareLink는 메뉴바 창에서 기준 위치를 잡지 못해 동작하지 않음.
    private func share(_ article: Article) {
        guard let window = lastMouseDown?.window ?? NSApp.keyWindow,
              let view = window.contentView else { return }
        let point = view.convert(lastMouseDown?.location ?? .zero, from: nil)
        let anchor = NSRect(x: point.x, y: point.y, width: 1, height: 1)
        // 우클릭 메뉴가 완전히 닫힌 뒤에 띄워야 시트가 바로 사라지지 않음.
        DispatchQueue.main.async {
            let picker = NSSharingServicePicker(items: [article.url])
            picker.show(relativeTo: anchor, of: view, preferredEdge: .maxY)
        }
    }

    private func copyLink(_ article: Article) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(article.url.absoluteString, forType: .string)
    }

    // MARK: 요약 미리보기

    /// 마우스가 글에 잠시 머물면 미리보기. 벗어나면 즉시 숨김.
    private func hoverChanged(_ article: Article, hovering: Bool) {
        hoverTask?.cancel()
        if hovering {
            hoveredID = article.id
            previewID = nil
            guard previewSuppressedID != article.id,
                  SummaryText.preview(from: article.summary, title: article.title) != nil else { return }
            hoverTask = Task { @MainActor in
                try? await Task.sleep(for: Self.previewDelay)
                guard !Task.isCancelled, hoveredID == article.id else { return }
                previewID = article.id
            }
        } else if hoveredID == article.id {
            hoveredID = nil
            previewID = nil
            previewSuppressedID = nil
        }
    }

    /// 마우스가 올라간 글 바로 아래(공간이 없으면 위)에 요약 카드를 띄움.
    /// 별도 창(popover)을 쓰면 메뉴바 창이 포커스를 잃고 닫힐 수 있어 같은 창 안에 overlay로 그림.
    @ViewBuilder
    private func previewOverlay(anchors: [Article.ID: Anchor<CGRect>], proxy: GeometryProxy, articles: [Article]) -> some View {
        if let previewID,
           let anchor = anchors[previewID],
           let article = articles.first(where: { $0.id == previewID }),
           let text = SummaryText.preview(from: article.summary, title: article.title) {
            let rowRect = proxy[anchor]
            let estimatedCardHeight = textSize.summary * 15
            let placeBelow = rowRect.maxY + estimatedCardHeight < proxy.size.height
            VStack(spacing: 0) {
                if placeBelow {
                    Color.clear.frame(height: max(0, rowRect.maxY - 4))
                    SummaryPreviewCard(text: text, fontSize: textSize.summary)
                    Spacer(minLength: 0)
                } else {
                    Spacer(minLength: 0)
                    SummaryPreviewCard(text: text, fontSize: textSize.summary)
                    Color.clear.frame(height: max(0, proxy.size.height - rowRect.minY - 4))
                }
            }
            .padding(.leading, 24)
            .padding(.trailing, 36)
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }

    private var currentArticles: [Article] {
        switch selection {
        case .all:
            return appState.allArticlesSorted
        case .source(let id):
            return appState.articles(for: id)
        case .saved:
            return appState.bookmarks
                .sorted { $0.savedAt > $1.savedAt }
                .map(\.article)
        case .history:
            return appState.readHistory.map(\.article)
        }
    }

    /// 새 글 표시는 피드 탭에서만 (Saved·읽은 글은 피드가 아니라 모음).
    private var showsNewMarker: Bool {
        switch selection {
        case .all, .source: return true
        case .saved, .history: return false
        }
    }

    /// 읽은 글 탭은 전부 읽은 글이라 흐리게 하지 않음.
    private var showsReadStyle: Bool {
        selection != .history
    }

    private var emptyMessage: String {
        switch selection {
        case .saved: return "저장한 글이 없습니다"
        case .history: return "읽은 글이 없습니다"
        default: return "표시할 글이 없습니다"
        }
    }

    private func sourceName(for id: Source.ID) -> String {
        appState.sources.first { $0.id == id }?.name ?? id
    }
}

private struct ArticleRow: View {
    let article: Article
    let sourceName: String
    /// 마지막 오픈 이후 들어온 글 → 파란 점.
    let isNew: Bool
    /// 열어 본 글 → 제목을 흐리게.
    let isRead: Bool
    let isBookmarked: Bool
    let textSize: TextSize
    let onOpen: () -> Void
    let onToggleBookmark: () -> Void
    let onHover: (Bool) -> Void

    @State private var isHovering = false

    private var metaText: String {
        guard let publishedAt = article.publishedAt else { return sourceName }
        return "\(sourceName) · \(publishedAt.formatted(.relative(presentation: .named)))"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            // 새 글 점. 정렬이 흔들리지 않도록 없을 때도 자리는 유지.
            Circle()
                .fill(isNew ? Color.accentColor : .clear)
                .frame(width: 7, height: 7)
                // 제목 첫 줄 가운데에 맞춤
                .padding(.top, (textSize.body * 1.2 - 7) / 2)
                .accessibilityLabel(isNew ? "새 글" : "")

            Button {
                onOpen()
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(article.title)
                        .font(.system(size: textSize.body))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .foregroundStyle(isRead ? .secondary : .primary)
                    Text(metaText)
                        .font(.system(size: textSize.meta))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                onToggleBookmark()
            } label: {
                Image(systemName: isBookmarked ? "star.fill" : "star")
                    .foregroundStyle(isBookmarked ? Color.yellow : Color.secondary)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isBookmarked ? "북마크 해제" : "북마크")
        }
        .padding(.leading, 6)
        .padding(.trailing, 12)
        .padding(.vertical, 8)
        // 마우스를 올리면 배경을 살짝 밝혀 상호작용 가능한 항목임을 표시.
        .background(isHovering ? Color.primary.opacity(0.05) : .clear)
        .onHover { hovering in
            isHovering = hovering
            onHover(hovering)
        }
    }
}

/// 마우스를 올렸을 때 글 아래에 뜨는 요약 카드.
private struct SummaryPreviewCard: View {
    let text: String
    let fontSize: CGFloat

    var body: some View {
        Text(text)
            .font(.system(size: fontSize))
            .foregroundStyle(.primary)
            .lineLimit(8)
            .fixedSize(horizontal: false, vertical: true)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.12)))
            .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
    }
}

/// 글 행의 위치를 미리보기 overlay로 전달.
private struct RowBoundsKey: PreferenceKey {
    static let defaultValue: [Article.ID: Anchor<CGRect>] = [:]
    static func reduce(value: inout [Article.ID: Anchor<CGRect>], nextValue: () -> [Article.ID: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// 첫 사용 시: 요약 미리보기 안내. 사용자가 ⓧ로 닫으면 다시 안 뜸 (TipKit이 기기에 저장).
struct SummaryPreviewTip: Tip {
    var title: Text { Text("요약 미리보기") }
    var message: Text? { Text("글에 마우스를 잠시 올려 두면 요약을 볼 수 있어요.") }
    var image: Image? { Image(systemName: "text.bubble") }
}

#Preview {
    FeedView()
        .environment(AppState())
        .frame(width: 520, height: 560)
}
