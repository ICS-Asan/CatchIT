import Foundation

/// URL별로 미리 정한 응답을 돌려주는 테스트용 URLProtocol. 요청 기록도 남김.
/// 정적 상태를 공유하므로 이걸 쓰는 Suite는 `.serialized`로 실행.
final class StubURLProtocol: URLProtocol {
    struct Stub {
        let status: Int
        let body: Data
    }

    nonisolated(unsafe) private static var stubs: [String: Stub] = [:]
    nonisolated(unsafe) private static var requested: [String] = []
    private static let lock = NSLock()

    static func reset(_ newStubs: [String: Stub] = [:]) {
        lock.withLock {
            stubs = newStubs
            requested = []
        }
    }

    static var requestedURLs: [String] {
        lock.withLock { requested }
    }

    static func makeSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let key = request.url?.absoluteString ?? ""
        let stub = Self.lock.withLock { () -> Stub? in
            Self.requested.append(key)
            return Self.stubs[key]
        }
        let status = stub?.status ?? 404
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: stub?.body ?? Data())
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

extension StubURLProtocol.Stub {
    static func ok(_ text: String) -> Self { .init(status: 200, body: Data(text.utf8)) }
}
