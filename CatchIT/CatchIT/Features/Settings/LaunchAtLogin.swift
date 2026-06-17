import Foundation
import ServiceManagement

/// macOS 로그인 시 자동 실행 토글. ServiceManagement SMAppService.mainApp 기반.
/// ADP 미가입 / 무료 Apple ID 빌드에서도 동작.
nonisolated enum LaunchAtLogin {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setEnabled(_ enabled: Bool) async throws {
        let service = SMAppService.mainApp
        if enabled {
            try service.register()
        } else {
            try await service.unregister()
        }
    }
}
