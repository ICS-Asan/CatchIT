import SwiftUI

struct SettingsScene: View {
    var body: some View {
        TabView {
            GeneralTab()
                .tabItem { Label("일반", systemImage: "gear") }
            SourcesTab()
                .tabItem { Label("소스", systemImage: "newspaper") }
            BackupTab()
                .tabItem { Label("백업", systemImage: "arrow.up.arrow.down.square") }
            AboutTab()
                .tabItem { Label("정보", systemImage: "info.circle") }
        }
        .frame(width: 480, height: 460)
    }
}

#Preview {
    SettingsScene()
        .environment(AppState())
}
