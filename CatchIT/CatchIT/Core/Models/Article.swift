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
    /// 앱이 이 글을 처음 가져온 시각. 발행일이 없는 글의 정렬·신규 판단 기준으로 사용.
    /// 어댑터는 설정하지 않고 `ArticleProcessing.merge`가 채움. 구버전 캐시에는 없음(nil).
    var firstSeenAt: Date? = nil

    /// 정렬·신규 판단에 쓰는 기준 시각: 발행일 → 처음 본 시각 순.
    var effectiveDate: Date? {
        publishedAt ?? firstSeenAt
    }

    static func makeID(sourceID: Source.ID, url: URL) -> String {
        let raw = "\(sourceID)|\(url.absoluteString)"
        let digest = SHA256.hash(data: Data(raw.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
