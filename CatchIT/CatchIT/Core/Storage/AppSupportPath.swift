import Foundation

/// `~/Library/Application Support/CatchIT/` (Sandbox 환경에서는 컨테이너 매핑된 동등 경로) 보장.
nonisolated enum AppSupportPath {
    static func directory(create: Bool = true) throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: create
        )
        let dir = base.appendingPathComponent("CatchIT", isDirectory: true)
        if create {
            try FileManager.default.createDirectory(
                at: dir,
                withIntermediateDirectories: true
            )
        }
        return dir
    }

    static func file(_ name: String) throws -> URL {
        try directory().appendingPathComponent(name, isDirectory: false)
    }
}
