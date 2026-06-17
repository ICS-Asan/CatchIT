import CryptoKit
import Foundation

nonisolated struct Article: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let sourceID: Source.ID
    let title: String
    let url: URL
    /// 소스 RSS/HTML에 발행 시각이 없을 수 있어 옵셔널 (예: 요즘IT, 우아한형제들).
    let publishedAt: Date?
    let summary: String?

    static func makeID(sourceID: Source.ID, url: URL) -> String {
        let raw = "\(sourceID)|\(url.absoluteString)"
        let digest = SHA256.hash(data: Data(raw.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
