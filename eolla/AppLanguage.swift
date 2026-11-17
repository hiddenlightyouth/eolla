import AppKit

// 앱 언어(설정의 "언어"). 시스템 설정 따르기, 한국어, English, 日本語, 简体中文 중에서 고른다.
// macOS의 앱별 언어(시스템 설정, 일반, 언어 및 지역, 응용 프로그램)와 같은 자리(이 앱의 AppleLanguages)에 저장하므로 두 곳이 늘 같다.
// 노션, 텔레그램처럼 앱 안에서 고르고, 바꾸면 다시 열어 적용한다. 언어 이름은 늘 그 언어로 적는다.
// rawValue는 번역 파일(lproj)과 콘텐츠 JSON의 언어 키와 같다.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, ko, en, ja
    case zhHans = "zh-Hans"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: String(localized: "시스템 설정 따르기")
        case .ko: "한국어"
        case .en: "English"
        case .ja: "日本語"
        case .zhHans: "简体中文"
        }
    }

    private static let key = "AppleLanguages"

    // 실제 언어들. 앞에 있을수록 먼저 맞춰 본다.
    static let languages: [AppLanguage] = [.ko, .en, .ja, .zhHans]

    // macOS 언어 코드("ko-KR", "zh-Hans-CN", "ja")를 앱 언어로 바꾼다. 중국어는 간체만 있어 번체("zh-Hant")는 고르지 않는다.
    static func matching(_ code: String) -> AppLanguage? {
        if code.hasPrefix("zh") { return code.hasPrefix("zh-Hans") || code == "zh" || code.hasPrefix("zh-CN") || code.hasPrefix("zh-SG") ? .zhHans : nil }
        return languages.first { code.hasPrefix($0.rawValue) }
    }

    // 이 앱에만 정해 둔 언어. 없으면 시스템 설정을 따른다.
    static var chosen: AppLanguage {
        guard let domain = Bundle.main.bundleIdentifier,
              let saved = UserDefaults.standard.persistentDomain(forName: domain)?[key] as? [String],
              let first = saved.first else { return .system }
        return matching(first) ?? .system
    }

    // 지금 화면에 쓰이는 언어. 고른 언어는 다시 열어야 적용되므로 둘이 다를 수 있다.
    static var running: AppLanguage {
        Bundle.main.preferredLocalizations.first.flatMap(matching) ?? .en
    }

    // 실제로 쓰일 언어. 시스템 설정 따르기는 Mac 전체 언어 목록에서 앱이 지원하는 언어 중 먼저 나오는 쪽이다(없으면 영어).
    var resolved: AppLanguage {
        guard self == .system else { return self }
        let system = CFPreferencesCopyValue("AppleLanguages" as CFString, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String] ?? Locale.preferredLanguages
        return system.lazy.compactMap(Self.matching).first ?? .en
    }

    func save() {
        if self == .system {
            UserDefaults.standard.removeObject(forKey: Self.key)
        } else {
            UserDefaults.standard.set([rawValue], forKey: Self.key)
        }
    }

    // 지금 상태를 저장한 뒤 새 인스턴스를 띄우고 이 인스턴스를 끝낸다. 새 인스턴스가 저장된 펫을 그대로 읽는다.
    static func relaunch(saving store: PetStore) {
        store.stop()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}
