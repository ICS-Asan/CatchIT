import CoreGraphics

/// 팝오버 글자 크기 (설정 > 일반). 화면 배율이 달라도 사용자가 직접 맞출 수 있게.
/// 글자가 커지면 팝오버도 함께 키워 한 화면에 보이는 글 개수를 비슷하게 유지.
nonisolated enum TextSize: String, CaseIterable, Identifiable, Sendable {
    case small
    case medium
    case large

    static let `default`: TextSize = .medium

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .small: return "작게"
        case .medium: return "보통"
        case .large: return "크게"
        }
    }

    /// 글 제목 · 검색창 · 사이드바 항목
    var body: CGFloat {
        switch self {
        case .small: return 12
        case .medium: return 13
        case .large: return 15
        }
    }

    /// 글의 소스·시간
    var meta: CGFloat {
        switch self {
        case .small: return 10
        case .medium: return 11
        case .large: return 13
        }
    }

    /// 요약 미리보기 카드
    var summary: CGFloat {
        switch self {
        case .small: return 11
        case .medium: return 12
        case .large: return 14
        }
    }

    /// 사이드바 개수·분류 제목·하단 버전 정보 같은 보조 글자
    var caption: CGFloat {
        switch self {
        case .small: return 10
        case .medium: return 10
        case .large: return 12
        }
    }

    var popoverWidth: CGFloat {
        switch self {
        case .small: return 520
        case .medium: return 560
        case .large: return 640
        }
    }

    var popoverHeight: CGFloat {
        switch self {
        case .small: return 560
        case .medium: return 640
        case .large: return 760
        }
    }

    var sidebarWidth: CGFloat {
        switch self {
        case .small, .medium: return 160
        case .large: return 184
        }
    }
}
