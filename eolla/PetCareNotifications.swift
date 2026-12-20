import AppKit
import Combine
import UserNotifications

@MainActor
final class PetCareNotifications: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = PetCareNotifications()
    @Published private(set) var denied = false
    @Published private(set) var failed = false
    @Published private(set) var requesting = false
    private static let identifier = "eolla.care"
    private var generation = 0
    // 마지막으로 확인한 권한과 그때(시스템 가동 시간). 허용이 아니면 10분 동안 다시 묻지 않는다.
    // 전에는 거절한 사람도 알림 때가 되면 60초마다 시스템에 권한을 물었다(최적화, EOLLA-41).
    // 관리 창이 앞으로 오면 refresh()가 바로 다시 읽으므로, 설정에서 허용으로 바꾸면 그때부터 보낸다.
    private var status: UNAuthorizationStatus?
    private var statusAt: TimeInterval = 0
    private static let recheck: TimeInterval = 600
    // 보냈을 수 있는 알림이 남아 있는지. 없으면 지우기 호출(XPC)을 건너뛴다.
    // 앱을 켜기 전에 보낸 알림이 알림 센터에 남아 있을 수 있어 처음에는 true다.
    private var mayHaveSent = true
    // 알림을 눌렀을 때 관리 화면을 연다. AppDelegate가 채운다(검증 프로그램은 AppDelegate 없이 빌드한다).
    var onOpen: (() -> Void)?

    // 앱이 시작될 때 바로 연결한다. 알림을 눌러 앱이 다시 켜질 때도 눌림을 받아 관리 화면을 연다(출시 전 점검, 2026-11-17).
    func attach() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().delegate = self
    }

    func refresh() async {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        remember(settings.authorizationStatus)
    }

    private func remember(_ status: UNAuthorizationStatus) {
        self.status = status
        statusAt = ProcessInfo.processInfo.systemUptime
        // @Published는 같은 값을 넣어도 화면을 다시 그리게 하므로 바뀔 때만 쓴다.
        if denied != (status == .denied) { denied = status == .denied }
    }

    // 돌봄 알림은 기본으로 켜져 있다. 아직 답하지 않은 권한만 한 번 묻고, 이미 답했으면 그대로 둔다.
    func authorizeIfNeeded() async {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined { _ = await authorize() } else { remember(settings.authorizationStatus) }
    }

    func authorize() async -> Bool {
        guard !requesting else { return false }
        requesting = true
        defer { requesting = false }
        do {
            let center = UNUserNotificationCenter.current()
            center.delegate = self
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            failed = false
            await refresh()
            return granted
        } catch {
            PetAnalytics.shared.error("notification_permission", error)
            // 시스템 창에서 거절해도 오류로 끝나는 때가 있다(Tahoe 26.6.2 VM, EOLLA-267). 그때 실패로만 두면 설정에
            // "알림을 설정하지 못했습니다"가 떠서, 설정을 다시 열기 전까지 거절 안내(알림 설정 열기)가 보이지 않았다.
            // 권한을 다시 읽어 거절이면 거절 안내를 보이고, 정말 실패했을 때만 실패로 둔다.
            await refresh()
            failed = !denied
            return false
        }
    }

    // 알림을 거절한 사람이 설정에서 누르는 "알림 설정 열기". 시스템 설정의 이 앱 알림 화면을 연다.
    func openSettings() {
        let id = Bundle.main.bundleIdentifier ?? "dev.hidly.eolla"
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") else { return }
        NSWorkspace.shared.open(url)
    }

    func cancel() {
        generation += 1
        guard Bundle.main.bundleIdentifier != nil, mayHaveSent else { return }
        mayHaveSent = false
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.identifier])
        center.removeDeliveredNotifications(withIdentifiers: [Self.identifier])
    }

    func send(name: String, hunger: Bool, thirst: Bool) async -> Bool {
        let version = generation
        let center = UNUserNotificationCenter.current()
        if let status, status != .authorized, ProcessInfo.processInfo.systemUptime - statusAt < Self.recheck { return false }
        let settings = await center.notificationSettings()
        remember(settings.authorizationStatus)
        guard generation == version, settings.authorizationStatus == .authorized else { return false }
        center.delegate = self
        let content = UNMutableNotificationContent()
        content.title = name
        content.body = hunger && thirst
            ? String(localized: "배가 고프고 목도 말라요… 간식이랑 물 주세요…")
            : hunger ? String(localized: "배가 고파요… 간식 하나만 주시면 안 될까요?")
            : String(localized: "목말라요… 물 주세요…")
        content.sound = .default
        do {
            mayHaveSent = true
            try await center.add(UNNotificationRequest(identifier: Self.identifier, content: content, trigger: nil))
            guard generation == version else {
                center.removePendingNotificationRequests(withIdentifiers: [Self.identifier])
                center.removeDeliveredNotifications(withIdentifiers: [Self.identifier])
                return false
            }
            failed = false
            return true
        } catch {
            failed = true
            PetAnalytics.shared.error("notification_send", error)
            return false
        }
    }

    // App Store 새 버전 알림(AppUpdate, EOLLA-234). 돌봄 알림 권한을 같이 쓰고 새로 묻지 않는다. 허용하지 않았으면 보내지 않고 false를 돌려준다.
    // 돌봄 알림을 지울 때(cancel) 지워지지 않게 다른 식별자를 쓴다.
    static let updateIdentifier = "eolla.update"

    func sendUpdate(version: String) async -> Bool {
        guard Bundle.main.bundleIdentifier != nil else { return false }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        remember(settings.authorizationStatus)
        guard settings.authorizationStatus == .authorized else { return false }
        center.delegate = self
        let content = UNMutableNotificationContent()
        content.title = String(localized: "새 버전을 사용할 수 있음")
        content.body = String(localized: "App Store에서 \(version) 버전으로 업데이트할 수 있어요!")
        content.sound = .default
        do {
            try await center.add(UNNotificationRequest(identifier: Self.updateIdentifier, content: content, trigger: nil))
            return true
        } catch {
            PetAnalytics.shared.error("notification_send", error)
            return false
        }
    }

    // 새 선물 알림(PetGiftInbox, EOLLA-292). 돌봄 알림 권한을 같이 쓰고 새로 묻지 않는다. 누르면 아이템 화면을 연다(onGift).
    // 관리자가 보낸 선물은 서버가 같은 문구로 푸시를 보낸다(EOLLA-330, PetPush). 푸시도 apns-collapse-id가 같은 식별자라 이 알림과 바뀐다.
    static let giftIdentifier = "eolla.gift"
    var onGift: (() -> Void)?

    func sendGift() async -> Bool {
        guard Bundle.main.bundleIdentifier != nil else { return false }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        remember(settings.authorizationStatus)
        guard settings.authorizationStatus == .authorized else { return false }
        center.delegate = self
        let content = UNMutableNotificationContent()
        content.title = String(localized: "깜짝 선물이 도착했어요")
        content.body = String(localized: "받은 아이템을 바로 사용해 보세요!")
        content.sound = .default
        do {
            try await center.add(UNNotificationRequest(identifier: Self.giftIdentifier, content: content, trigger: nil))
            return true
        } catch {
            PetAnalytics.shared.error("notification_send", error)
            return false
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // 앱이 앞에 있을 때 온 선물 푸시도 배너로 보이고, 선물함을 바로 새로 받는다(EOLLA-330).
        let userInfo = notification.request.content.userInfo
        if PetPush.isGift(userInfo) {
            let gift = PetPush.giftID(userInfo)
            Task { @MainActor in PetGiftInbox.shared.pushArrived(gift: gift) }
        }
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        let identifier = response.notification.request.identifier
        // 선물 푸시(EOLLA-330)는 식별자 대신 서버가 붙인 데이터로 가린다.
        let gift = PetPush.isGift(response.notification.request.content.userInfo)
        Task { @MainActor in
            // 업데이트 알림을 누르면 App Store를 연다(EOLLA-234). 선물 알림은 아이템 화면을 연다(EOLLA-292). 나머지는 돌봄 알림이라 관리 화면을 연다.
            if identifier == PetCareNotifications.updateIdentifier {
                AppUpdate.shared.openStore(from: "notification")
            } else if identifier == PetCareNotifications.giftIdentifier || gift {
                PetCareNotifications.shared.onGift?()
            } else {
                PetCareNotifications.shared.onOpen?()
            }
        }
        completionHandler()
    }
}
