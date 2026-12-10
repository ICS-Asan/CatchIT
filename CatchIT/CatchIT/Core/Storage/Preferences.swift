import Foundation

/// 작은 설정값(스칼라)을 UserDefaults에 영속화.
/// 큰 데이터(북마크/캐시)는 JSON 파일 사용.
nonisolated enum Preferences {
    private enum Key: String {
        case refreshIntervalSeconds
        case sourceEnabled
        case lastOpenedAt
        case sourceBaselineAt
        case textSize
    }

    private static let defaults = UserDefaults.standard

    static var refreshIntervalSeconds: Int {
        get {
            let value = defaults.integer(forKey: Key.refreshIntervalSeconds.rawValue)
            return value > 0 ? value : 1800
        }
        set { defaults.set(newValue, forKey: Key.refreshIntervalSeconds.rawValue) }
    }

    /// 사용자가 토글한 소스 on/off 상태. 키 = `Source.id`.
    /// 키가 없는 소스는 코드 디폴트(isEnabled) 따름.
    static var sourceEnabled: [String: Bool] {
        get {
            guard let data = defaults.data(forKey: Key.sourceEnabled.rawValue) else { return [:] }
            return (try? JSONDecoder().decode([String: Bool].self, from: data)) ?? [:]
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            defaults.set(data, forKey: Key.sourceEnabled.rawValue)
        }
    }

    /// 소스별 첫 수집 시각. 첫 수집분은 신규 글 표시에서 제외하는 기준선. 키 = `Source.id`.
    static var sourceBaselineAt: [String: Date] {
        get {
            guard let data = defaults.data(forKey: Key.sourceBaselineAt.rawValue) else { return [:] }
            return (try? JSONDecoder().decode([String: Date].self, from: data)) ?? [:]
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            defaults.set(data, forKey: Key.sourceBaselineAt.rawValue)
        }
    }

    /// 팝오버 글자 크기. 화면(배율)에 따라 고르는 값이라 백업에는 넣지 않음.
    static var textSize: TextSize {
        get {
            defaults.string(forKey: Key.textSize.rawValue).flatMap(TextSize.init(rawValue:)) ?? .default
        }
        set { defaults.set(newValue.rawValue, forKey: Key.textSize.rawValue) }
    }

    static var lastOpenedAt: Date? {
        get { defaults.object(forKey: Key.lastOpenedAt.rawValue) as? Date }
        set { defaults.set(newValue, forKey: Key.lastOpenedAt.rawValue) }
    }
}
