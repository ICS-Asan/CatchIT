import AppKit
import SwiftUI

struct GeneralTab: View {
    @Environment(AppState.self) private var appState
    @State private var launchAtLogin: Bool = LaunchAtLogin.isEnabled
    @State private var refreshIntervalSeconds: Int = Preferences.refreshIntervalSeconds
    @State private var launchAtLoginError: String?

    private var appVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0"
    }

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

            Section("업데이트") {
                if let update = appState.availableUpdate {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("\(update.displayTitle) 사용 가능", systemImage: "arrow.down.circle.fill")
                            .foregroundStyle(.green)
                        Text("현재 버전: \(appVersion)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if let publishedAt = update.publishedAt {
                            Text("릴리즈: \(publishedAt.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        HStack {
                            Button {
                                NSWorkspace.shared.open(update.htmlURL)
                            } label: {
                                Label("릴리즈 페이지 열기", systemImage: "arrow.up.right.square")
                            }
                            .buttonStyle(.borderedProminent)
                            Button("앱 종료") { NSApp.terminate(nil) }
                                .buttonStyle(.bordered)
                        }
                        Text("다운로드 후 CatchIT을 종료하고 Applications 폴더에 드래그하세요.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            if appState.lastUpdateCheckedAt != nil && appState.updateCheckError == nil {
                                Label("최신 버전입니다", systemImage: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            } else {
                                Text("현재 버전: \(appVersion)")
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                Task { await appState.checkForUpdates() }
                            } label: {
                                if appState.isCheckingUpdate {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Text("업데이트 확인")
                                }
                            }
                            .disabled(appState.isCheckingUpdate)
                        }
                        HStack(spacing: 8) {
                            Text("현재 버전: \(appVersion)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let checkedAt = appState.lastUpdateCheckedAt {
                                Text("·")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                                Text("마지막 확인: \(checkedAt.formatted(date: .omitted, time: .shortened))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if let error = appState.updateCheckError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}
