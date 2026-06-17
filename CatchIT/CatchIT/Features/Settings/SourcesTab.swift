import SwiftUI

struct SourcesTab: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        Form {
            ForEach(Source.Category.allCases) { category in
                let sources = appState.sources.filter { $0.category == category }
                if !sources.isEmpty {
                    Section(category.displayName) {
                        ForEach(sources) { source in
                            Toggle(
                                source.name,
                                isOn: Binding(
                                    get: { source.isEnabled },
                                    set: { _ in appState.toggleSource(source.id) }
                                )
                            )
                        }
                    }
                }
            }
            Section {
                Text("끈 소스는 사이드바와 All 탭에서 숨겨집니다.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
