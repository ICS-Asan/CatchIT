import SwiftUI

struct GeneralTab: View {
    @Environment(AppState.self) private var appState
    @State private var launchAtLogin: Bool = LaunchAtLogin.isEnabled
    @State private var refreshIntervalSeconds: Int = Preferences.refreshIntervalSeconds
    @State private var launchAtLoginError: String?

    var body: some View {
        Form {
            Section {
                Toggle("로그인 시 자동 실행", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        Task {
                            do {
                                try await LaunchAtLogin.setEnabled(newValue)
                                launchAtLoginError = nil
                            } catch {
                                launchAtLoginError = error.localizedDescription
                                launchAtLogin = LaunchAtLogin.isEnabled
                            }
                        }
                    }
                if let launchAtLoginError {
                    Text(launchAtLoginError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section {
                Picker("새로고침 주기", selection: $refreshIntervalSeconds) {
                    Text("15분").tag(900)
                    Text("30분").tag(1800)
                    Text("1시간").tag(3600)
                }
                .onChange(of: refreshIntervalSeconds) { _, newValue in
                    appState.setRefreshIntervalSeconds(newValue)
                }
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}
