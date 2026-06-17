import SwiftUI

struct FeedView: View {
    @Environment(AppState.self) private var appState
    @State private var selection: Selection = .all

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

    enum Selection: Hashable {
        case all
        case source(Source.ID)
        case saved
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 160)
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task {
            await appState.bootstrap()
            appState.markOpened()
        }
        .onAppear {
            // 팝오버가 다시 보일 때도 신규 dot 리셋 (이미 bootstrap 후라면 markOpened만 발화)
            if appState.lastRefreshedAt != nil {
                appState.markOpened()
            }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 헤더 (sticky)
            HStack(spacing: 8) {
                Text("Catch IT").font(.headline)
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
                    sidebarRow("All", systemImage: "tray.full", selection: .all)

                    ForEach(Source.Category.allCases) { category in
                        let sources = appState.enabledSources.filter { $0.category == category }
                        if !sources.isEmpty {
                            Text(category.displayName)
                                .font(.caption2.weight(.semibold))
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
                                    hasError: errorMessage != nil
                                )
                                if let errorMessage {
                                    let displayed = errorMessage.isEmpty ? "Fetch 실패 — 다음 새로고침 시 재시도" : errorMessage
                                    Text(displayed)
                                        .font(.caption2)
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
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 6)
            }

            // 하단 업데이트 시각 (sticky)
            if let lastRefreshedAt = appState.lastRefreshedAt {
                Text("업데이트: \(lastRefreshedAt.formatted(date: .omitted, time: .shortened))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
            }
        }
        .background(Color(NSColor.windowBackgroundColor).opacity(0.5))
    }

    @ViewBuilder
    private func sidebarRow(
        _ title: String,
        systemImage: String,
        selection target: Selection,
        hasError: Bool = false,
        count: Int? = nil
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
                if let count, count > 0 {
                    Text("\(count)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if hasError {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.caption)
                }
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 6)
            .background(selection == target ? Color.accentColor.opacity(0.18) : .clear)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var content: some View {
        let articles = currentArticles
        if articles.isEmpty {
            VStack(spacing: 8) {
                if appState.isRefreshing {
                    ProgressView()
                    Text("불러오는 중…").font(.caption).foregroundStyle(.secondary)
                } else {
                    Image(systemName: "tray").font(.system(size: 28)).foregroundStyle(.secondary)
                    Text(emptyMessage).font(.callout).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(articles) { article in
                        ArticleRow(
                            article: article,
                            sourceName: sourceName(for: article.sourceID),
                            isBookmarked: appState.isBookmarked(article.id),
                            onToggleBookmark: { appState.toggleBookmark(for: article) }
                        )
                        Divider()
                    }
                }
            }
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
        }
    }

    private var emptyMessage: String {
        switch selection {
        case .saved: return "저장한 글이 없습니다"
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
    let isBookmarked: Bool
    let onToggleBookmark: () -> Void

    private var metaText: String {
        guard let publishedAt = article.publishedAt else { return sourceName }
        return "\(sourceName) · \(publishedAt.formatted(.relative(presentation: .named)))"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button {
                NSWorkspace.shared.open(article.url)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(article.title)
                        .font(.callout)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .foregroundStyle(.primary)
                    Text(metaText)
                        .font(.caption2)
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
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

#Preview {
    FeedView()
        .environment(AppState())
        .frame(width: 520, height: 560)
}
