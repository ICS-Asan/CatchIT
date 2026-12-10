import SwiftUI
import TipKit

@main
struct CatchITApp: App {
    @State private var appState: AppState

    /// 앱 실행 즉시 bootstrap → 팝오버를 열지 않아도 fetch·자동 새로고침·신규 dot 동작.
    /// 유닛 테스트 호스트로 실행될 때는 네트워크·디스크를 건드리지 않도록 건너뜀.
    init() {
        let state = AppState()
        _appState = State(initialValue: state)
        if !Self.isRunningTests {
            Task { await state.bootstrap() }
            // 첫 사용 안내(요약 미리보기 등). 표시 여부는 TipKit이 기기에 저장.
            try? Tips.configure()
        }
    }

    private static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    private static let menuBarIconSize = NSSize(width: 22, height: 22)

    /// 메뉴바 표시용 NSImage. size를 명시적으로 잡고 template으로 처리.
    /// isTemplate=true면 시스템이 단색 처리 + dark/light 자동 대응.
    private static let menuBarImage: NSImage = {
        let image = NSImage(resource: .statusBarIcon)
        image.size = menuBarIconSize
        image.isTemplate = true
        return image
    }()

    /// 신규 글이 있을 때의 아이콘: 아이콘 + 우상단 빨간 점.
    /// template 이미지는 단색으로만 그려져 빨간색을 쓸 수 없으므로 non-template으로 직접 그림.
    /// drawingHandler는 그릴 때마다 호출되어, 그 시점 메뉴바 appearance의 labelColor로
    /// 아이콘을 칠함 → template처럼 dark/light에 맞춰짐.
    private static let menuBarImageWithDot: NSImage = {
        let base = NSImage(resource: .statusBarIcon)
        let size = menuBarIconSize
        let image = NSImage(size: size, flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }

            // 아이콘 실루엣을 labelColor로 칠하기. transparency layer 안에서 sourceAtop을 써야
            // 메뉴바 배경이 아니라 아이콘 픽셀에만 색이 입혀짐.
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            base.draw(in: rect)
            NSColor.labelColor.setFill()
            rect.fill(using: .sourceAtop)
            context.endTransparencyLayer()

            let dotDiameter: CGFloat = 6
            let dotRect = NSRect(
                x: rect.maxX - dotDiameter,
                y: rect.maxY - dotDiameter,
                width: dotDiameter,
                height: dotDiameter
            )
            NSColor.systemRed.setFill()
            NSBezierPath(ovalIn: dotRect).fill()
            return true
        }
        image.isTemplate = false
        return image
    }()

    var body: some Scene {
        MenuBarExtra {
            FeedView()
                .environment(appState)
                .frame(width: appState.textSize.popoverWidth, height: appState.textSize.popoverHeight)
        } label: {
            // MenuBarExtra label은 이미지/텍스트만 상태바 아이템으로 옮겨 그리고
            // .overlay 같은 뷰 합성은 무시함 → 점을 이미지 자체에 포함시켜 교체.
            // SwiftUI .frame도 무시되므로 크기는 NSImage.size로 지정.
            Image(nsImage: appState.hasNewArticles ? Self.menuBarImageWithDot : Self.menuBarImage)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsScene()
                .environment(appState)
        }
    }
}
