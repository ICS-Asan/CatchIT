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

            VStack(alignment: .leading, spacing: 6) {
                Text("사용 팁").font(.callout.weight(.semibold))
                Label("글에 마우스를 잠시 올려 두면 요약 미리보기", systemImage: "text.bubble")
                Label("⌘F로 지금 보는 탭 안에서 검색", systemImage: "magnifyingglass")
                Label("글을 우클릭해 링크 복사·공유·읽음 표시", systemImage: "contextualmenu.and.cursorarrow")
                Label("파란 점은 지난번에 연 이후 새로 들어온 글", systemImage: "circle.fill")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)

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
