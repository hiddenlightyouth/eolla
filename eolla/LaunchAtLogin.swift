import Combine
import Foundation
import ServiceManagement

// 로그인 항목은 이 Mac의 시스템 설정을 기준으로 읽는다. 펫 저장이나 iCloud에 넣지 않는다.
@MainActor
final class LaunchAtLogin: ObservableObject {
    static let shared = LaunchAtLogin()
    private static let configuredKey = "eolla.launchAtLogin.configured"

    @Published private(set) var status = SMAppService.mainApp.status
    @Published private(set) var failed = false

    var isOn: Bool { status == .enabled || status == .requiresApproval }
    var needsApproval: Bool { status == .requiresApproval }

    // 최초 실행에만 기본 등록한다. 실패해도 반복 등록하지 않고 설정에서 다시 시도하게 한다.
    func configureDefault() {
        guard !UserDefaults.standard.bool(forKey: Self.configuredKey) else { return }
        UserDefaults.standard.set(true, forKey: Self.configuredKey)
        refresh()
        guard status == .notRegistered else { return }
        setEnabled(true)
    }

    func refresh() {
        status = SMAppService.mainApp.status
    }

    func setEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(true, forKey: Self.configuredKey)
        failed = false
        refresh()
        guard enabled != isOn else { return }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            failed = true
            PetAnalytics.shared.error("launch_at_login", error)
        }
        // 실패하거나 승인을 기다리는 경우에도 실제 시스템 상태를 보여 준다.
        refresh()
    }

    func openSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
