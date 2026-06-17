import Foundation

/// GitHub Releases API로 최신 버전 확인.
nonisolated struct UpdateChecker: Sendable {
    private let endpoint = URL(string: "https://api.github.com/repos/ICS-Asan/CatchIT/releases/latest")!
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func fetchLatest() async throws -> ReleaseInfo {
        var request = URLRequest(url: endpoint)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("CatchIT/1.0", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw URLError(.badServerResponse, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"])
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { dec in
            let container = try dec.singleValueContainer()
            let raw = try container.decode(String.self)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime]
            return formatter.date(from: raw) ?? Date()
        }
        return try decoder.decode(ReleaseInfo.self, from: data)
    }

    /// remote가 local보다 더 새 버전이면 true.
    /// "0.2" > "0.1" 같은 dot 단위 semantic 비교.
    static func isNewer(_ remote: String, than local: String) -> Bool {
        let r = remote.split(separator: ".").compactMap { Int($0) }
        let l = local.split(separator: ".").compactMap { Int($0) }
        for i in 0..<max(r.count, l.count) {
            let ri = i < r.count ? r[i] : 0
            let li = i < l.count ? l[i] : 0
            if ri != li { return ri > li }
        }
        return false
    }
}
