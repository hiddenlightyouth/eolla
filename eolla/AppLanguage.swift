import AppKit

// 앱 언어(설정의 "언어"). 시스템 설정 따르기, 한국어, English 중에서 고른다.
// macOS의 앱별 언어(시스템 설정, 일반, 언어 및 지역, 응용 프로그램)와 같은 자리(이 앱의 AppleLanguages)에 저장하므로 두 곳이 늘 같다.
// 디스코드, 노션, 텔레그램처럼 앱 안에서 고르고, 바꾸면 다시 열어 적용한다. 언어 이름은 늘 그 언어로 적는다.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, ko, en

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: String(localized: "시스템 설정 따르기")
        case .ko: "한국어"
        case .en: "English"
        }
    }

    private static let key = "AppleLanguages"

    // 이 앱에만 정해 둔 언어. 없으면 시스템 설정을 따른다.
    static var chosen: AppLanguage {
        guard let domain = Bundle.main.bundleIdentifier,
              let languages = UserDefaults.standard.persistentDomain(forName: domain)?[key] as? [String],
              let first = languages.first else { return .system }
        return first.hasPrefix("ko") ? .ko : first.hasPrefix("en") ? .en : .system
    }

    // 지금 화면에 쓰이는 언어. 고른 언어는 다시 열어야 적용되므로 둘이 다를 수 있다.
    static var running: AppLanguage {
        Bundle.main.preferredLocalizations.first?.hasPrefix("ko") == true ? .ko : .en
    }

    // 실제로 쓰일 언어. 시스템 설정 따르기는 Mac 전체 언어 목록에서 한국어와 영어 중 먼저 나오는 쪽이다(둘 다 없으면 영어).
    var resolved: AppLanguage {
        guard self == .system else { return self }
        let system = CFPreferencesCopyValue("AppleLanguages" as CFString, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String] ?? Locale.preferredLanguages
        let first = system.first { $0.hasPrefix("ko") || $0.hasPrefix("en") }
        return first?.hasPrefix("ko") == true ? .ko : .en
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
