import AppKit
import Combine
import Security
import UserNotifications

// 선물 푸시(EOLLA-330, docs/pet-development.md 작업 기록 "2026-12-14 선물 푸시").
// 관리자가 선물을 보내면 서버가 Apple 푸시(APNs)로 바로 알린다. 전에는 앱이 하루에 한 번만 서버에 물어(PetGiftInbox) 알림이 하루 가까이 늦었다.
// 앱은 이 Mac의 기기 토큰을 선물 받는 번호들과 함께 서버에 등록한다(POST /v1/devices, 계약 원본은 eolla-server의 docs/api.md).
// 등록은 알림을 허용했고 선물 받는 번호가 있을 때만 하고, 토큰과 번호와 환경이 바뀌었거나 마지막 등록에서 7일이 지났을 때만 다시 한다.
// 설정의 "선물 알림"을 끄면 Apple 푸시 등록을 풀어 바로 오지 않게 하고, 토큰도 더 보내지 않는다(App Store 심사 지침 4.5.4, EOLLA-346).
// 서버에 남은 토큰은 다시 등록하지 않으므로 60일 안에 지워진다.
// 푸시를 받지 못한 선물(등록 전에 보냈거나 보내지 못한 것)은 지금처럼 하루 한 번 확인이 알린다. 서버가 푸시한 선물에는 pushedAt이 붙어 다시 알리지 않는다.
@MainActor
final class PetPush: ObservableObject {
    static let shared = PetPush()

    // 디버그 패널이 보인다.
    @Published private(set) var token: String?
    @Published private(set) var registeredAt: Date?
    @Published private(set) var failure: String?

    // 설정의 "선물 알림". 끄면 선물 푸시와 하루 한 번 확인의 알림을 모두 보내지 않는다. 푸시 토큰이 Mac마다 달라 이 Mac에만 저장한다.
    @Published var alertsEnabled = UserDefaults.standard.object(forKey: PetPush.alertsKey) as? Bool ?? true {
        didSet {
            guard alertsEnabled != oldValue else { return }
            UserDefaults.standard.set(alertsEnabled, forKey: Self.alertsKey)
            if alertsEnabled {
                register()
            } else {
                NSApp.unregisterForRemoteNotifications()
                token = nil
                forgetRegistration()
            }
        }
    }
    private static let alertsKey = "gifts.alerts"

    private weak var store: PetStore?
    private var sending = false
    private static let registeredKey = "push.registered"
    static let refresh: TimeInterval = 7 * 24 * 3600

    // 마지막으로 서버에 등록한 값. 같으면 7일 동안 다시 보내지 않는다.
    private struct Registration: Codable {
        let token: String
        let users: [String]
        let environment: String
        let at: Date
    }

    init() {
        registeredAt = Self.saved?.at
    }

    // 앱이 켜질 때 부른다. 토큰은 AppDelegate의 didRegisterForRemoteNotificationsWithDeviceToken으로 온다.
    // 서명에 푸시 권한이 없으면(검증 프로그램 등) 등록을 시도하지 않는다.
    func start(store: PetStore) {
        self.store = store
        register()
    }

    private func register() {
        guard alertsEnabled, Bundle.main.bundleIdentifier != nil, Self.environment != nil else { return }
        NSApp.registerForRemoteNotifications()
    }

    func didRegister(_ deviceToken: Data) {
        // 등록 응답이 오기 전에 껐으면 쓰지 않는다.
        guard alertsEnabled else { return }
        token = deviceToken.map { String(format: "%02x", $0) }.joined()
        failure = nil
        Task { await sync() }
    }

    func didFail(_ error: any Error) {
        failure = error.localizedDescription
        PetAnalytics.shared.error("push_register", error)
    }

    // 서버에 등록한다. 실패하면 다음 확인(PetGiftInbox.checkIfDue, 1시간마다)에서 다시 한다.
    // force는 디버그 패널의 다시 등록이다(7일 규칙만 건너뛴다).
    func sync(force: Bool = false) async {
        guard alertsEnabled, !sending, let token, let environment = Self.environment, let store else { return }
        let users = Array(store.giftIDs.prefix(10))
        guard !users.isEmpty else { return }
        if !force, let saved = Self.saved, saved.token == token, Set(saved.users) == Set(users), saved.environment == environment,
           saved.at <= Date(), Date().timeIntervalSince(saved.at) < Self.refresh { return }
        // 알림을 허용하지 않았으면 보내도 보이지 않으므로 토큰을 보내지 않는다.
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        guard settings.authorizationStatus == .authorized, alertsEnabled else { return }
        sending = true
        defer { sending = false }
        do throws(PetGiftError) {
            try await PetGifts.registerDevice(token: token, users: users, environment: environment)
            // 보내는 사이에 껐으면 등록한 것으로 기억하지 않는다. 다시 켜면 새로 등록한다.
            guard alertsEnabled else { return }
            let registration = Registration(token: token, users: users, environment: environment, at: Date())
            if let data = try? JSONEncoder().encode(registration) { UserDefaults.standard.set(data, forKey: Self.registeredKey) }
            registeredAt = registration.at
            failure = nil
        } catch {
            failure = "\(error)"
        }
    }

    private static var saved: Registration? {
        guard let data = UserDefaults.standard.data(forKey: registeredKey) else { return nil }
        return try? JSONDecoder().decode(Registration.self, from: data)
    }

    // 이 앱 서명의 푸시 환경. Xcode에서 실행한 개발 빌드는 development, TestFlight와 App Store는 production이다(내보낼 때 Xcode가 바꾼다).
    // 서버는 이 값으로 APNs 주소를 고른다. 서명에 푸시 권한이 없으면 nil이고 푸시를 쓰지 않는다.
    static let environment: String? = {
        guard let task = SecTaskCreateFromSelf(nil),
              let value = SecTaskCopyValueForEntitlement(task, "com.apple.developer.aps-environment" as CFString, nil) as? String,
              value == "production" || value == "development" else { return nil }
        return value
    }()

    // 받은 알림이 선물 푸시인지와 그 선물 id. 서버가 aps 옆에 "eolla": "gift", "gift": "<선물 id>"를 붙인다.
    nonisolated static func isGift(_ userInfo: [AnyHashable: Any]) -> Bool { userInfo["eolla"] as? String == "gift" }
    nonisolated static func giftID(_ userInfo: [AnyHashable: Any]) -> String? { userInfo["gift"] as? String }

    // 등록 기록을 지운다. 다음 확인 때 다시 등록한다.
    private func forgetRegistration() {
        UserDefaults.standard.removeObject(forKey: Self.registeredKey)
        registeredAt = nil
    }
}
