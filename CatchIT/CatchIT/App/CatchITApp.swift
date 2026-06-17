import SwiftUI

@main
struct CatchITApp: App {
    @State private var appState = AppState()

    /// 메뉴바 표시용 NSImage. size를 명시적으로 잡고 template으로 처리.
    /// 컬러 아이콘으로 두려면 `isTemplate = false`로 바꾸면 됨.
    private static let menuBarImage: NSImage = {
        let image = NSImage(resource: .statusBarIcon)
        image.size = NSSize(width: 22, height: 22)
        image.isTemplate = true
        return image
    }()

    var body: some Scene {
        MenuBarExtra {
            FeedView()
                .environment(appState)
                .frame(width: 520, height: 560)
        } label: {
            // MenuBarExtra label에선 SwiftUI .frame이 무시되므로 NSImage.size로 강제.
            // isTemplate=true면 시스템이 단색 처리 + dark/light 자동 대응.
            Image(nsImage: Self.menuBarImage)
                .overlay(alignment: .topTrailing) {
                    if appState.hasNewArticles {
                        Circle()
                            .fill(.red)
                            .frame(width: 5, height: 5)
                            .offset(x: 1, y: -1)
                    }
                }
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsScene()
                .environment(appState)
        }
    }
}
