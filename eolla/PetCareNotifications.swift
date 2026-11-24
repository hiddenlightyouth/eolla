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
        denied = settings.authorizationStatus == .denied
    }

    // 돌봄 알림은 기본으로 켜져 있다. 아직 답하지 않은 권한만 한 번 묻고, 이미 답했으면 그대로 둔다.
    func authorizeIfNeeded() async {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined { _ = await authorize() } else { denied = settings.authorizationStatus == .denied }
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
            failed = true
            PetAnalytics.shared.error("notification_permission", error)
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
        guard Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.identifier])
        center.removeDeliveredNotifications(withIdentifiers: [Self.identifier])
    }

    func send(name: String, hunger: Bool, thirst: Bool) async -> Bool {
        let version = generation
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard generation == version, settings.authorizationStatus == .authorized else { return false }
        center.delegate = self
        let content = UNMutableNotificationContent()
        content.title = name
        content.body = hunger && thirst
            ? String(localized: "배가 고프고 목도 말라요... 간식이랑 물 주세요...")
            : hunger ? String(localized: "배가 고파요... 간식 하나만 주시면 안 될까요?")
            : String(localized: "목말라요... 물 주세요...")
        content.sound = .default
        do {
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

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        Task { @MainActor in
            PetCareNotifications.shared.onOpen?()
        }
        completionHandler()
    }
}
