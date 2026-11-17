import Combine
import Foundation
import ServiceManagement

// 로그인 항목은 이 Mac의 시스템 설정을 기준으로 읽는다. 펫 저장이나 iCloud에 넣지 않는다.
// 사용자가 고르기 전에는 등록하지 않는다. 온보딩의 "Mac을 켤 때 함께 시작할까요?"와 설정의 토글에서만 켠다
// (App Store 심사 지침 2.4.5(iii), 사용자 결정 2026-11-17. 예전에는 첫 실행에 저절로 등록했다).
@MainActor
final class LaunchAtLogin: ObservableObject {
    static let shared = LaunchAtLogin()

    @Published private(set) var status = SMAppService.mainApp.status
    @Published private(set) var failed = false

    var isOn: Bool { status == .enabled || status == .requiresApproval }
    var needsApproval: Bool { status == .requiresApproval }

    func refresh() {
        status = SMAppService.mainApp.status
    }

    func setEnabled(_ enabled: Bool) {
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
