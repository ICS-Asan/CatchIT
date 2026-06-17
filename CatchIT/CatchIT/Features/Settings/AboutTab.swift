import AppKit
import SwiftUI

struct AboutTab: View {
    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "v\(v) (\(b))"
    }

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "newspaper.fill")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
            Text("Catch IT")
                .font(.title2.bold())
            Text(version)
                .font(.callout)
                .foregroundStyle(.secondary)
            Text("IT·AI·개발 뉴스를 메뉴바에서 흘끗 확인하기")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Divider().padding(.vertical, 6)

            Button {
                openFeedbackMail()
            } label: {
                Label("피드백 보내기", systemImage: "envelope")
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private func openFeedbackMail() {
        let shortVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        let subject = "[Catch IT v\(shortVersion)] 피드백"
        let body = """


        ---
        앱 버전: \(shortVersion) (\(build))
        macOS: \(osVersion)
        """

        var components = URLComponents()
        components.scheme = "mailto"
        components.path = "carpediem1015@gmail.com"
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: body)
        ]
        guard let url = components.url else { return }
        NSWorkspace.shared.open(url)
    }
}
