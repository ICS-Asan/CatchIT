import Foundation

protocol FeedAdapter: Sendable {
    nonisolated var source: Source { get }
    nonisolated func fetch() async throws -> [Article]
}

enum FeedFetchError: Error, LocalizedError {
    case http(Int)
    case parse(String)
    case invalidPayload(String)

    var errorDescription: String? {
        switch self {
        case .http(let code): return "HTTP \(code)"
        case .parse(let message): return "Parse error: \(message)"
        case .invalidPayload(let message): return "Invalid payload: \(message)"
        }
    }
}
