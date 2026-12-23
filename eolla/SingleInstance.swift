import AppKit

// Eolla를 한 번에 하나만 켜 둔다(EOLLA-350).
// macOS는 같은 자리의 앱을 다시 열면 켜져 있는 앱을 앞으로 가져오지만, 복사본이 다른 자리에 있으면(Xcode 개발 빌드와 TestFlight 앱, 다운로드 폴더에 남은 앱)
// 하나를 더 켠다. 그러면 바탕화면에 펫이 두 마리가 되고, 두 앱이 같은 저장 기록을 번갈아 덮어쓴다.
// 그래서 새로 켠 앱이 먼저 켜진 앱에게 끝내 달라고 하고, 저장하고 끝난 것을 확인한 뒤에 기록을 읽는다.
// 샌드박스 앱은 NSRunningApplication.terminate()로 다른 앱을 끝낼 수 없어(false를 돌려준다) 분산 알림으로 부탁한다.
@MainActor
enum SingleInstance {
    // 먼저 켜진 앱을 끝내고 이어받았는지. 켜져 있는 앱을 다시 실행했을 때처럼 관리 창을 연다(AppDelegate).
    private(set) static var tookOver = false
    private static let patience: TimeInterval = 3
    private static var observer: NSObjectProtocol?
    private static var request: Notification.Name { Notification.Name((Bundle.main.bundleIdentifier ?? "dev.hidly.eolla") + ".takeOver") }

    // 저장 기록을 읽기 전에(AppDelegate.store를 만들 때) 부른다. 먼저 켜진 앱이 끝날 때까지 기다린다.
    static func takeOver() {
        // Xcode 미리보기도 같은 번들 ID로 뜬다. 쓰고 있는 앱을 끝내지 않게 한다.
        guard ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1", let id = Bundle.main.bundleIdentifier else { return }
        let me = NSRunningApplication.current
        let older = NSRunningApplication.runningApplications(withBundleIdentifier: id).filter { $0.processIdentifier != me.processIdentifier && isOlder($0, than: me) }
        guard !older.isEmpty else { return }
        let deadline = ProcessInfo.processInfo.systemUptime + patience
        while older.contains(where: isRunning) {
            guard ProcessInfo.processInfo.systemUptime < deadline else { yield(to: older.first(where: isRunning)) }
            // 먼저 켜진 앱이 아직 켜지는 중이면 알림을 놓칠 수 있어 끝날 때까지 되풀이해 보낸다.
            DistributedNotificationCenter.default().postNotificationName(request, object: String(me.processIdentifier), userInfo: nil, deliverImmediately: true)
            usleep(50_000)
        }
        tookOver = true
    }

    // 나중에 켠 앱의 부탁을 받으면 보통 종료와 같은 길(applicationWillTerminate)로 저장하고 끝낸다.
    static func listen() {
        guard observer == nil else { return }
        observer = DistributedNotificationCenter.default().addObserver(forName: request, object: nil, queue: .main) { note in
            // 이어받으며 내가 보낸 알림이 늦게 돌아온 것은 무시한다.
            guard note.object as? String != String(ProcessInfo.processInfo.processIdentifier) else { return }
            MainActor.assumeIsolated { NSApp.terminate(nil) }
        }
    }

    // 먼저 켜진 앱이 끝나지 않으면(이 부탁을 모르는 1.2.0 이전 버전, 굳은 앱) 둘을 같이 켜 두지 않고 새로 켠 쪽이 물러난다. 대신 켜져 있는 앱의 관리 창을 연다.
    private static func yield(to app: NSRunningApplication?) -> Never {
        if let url = app?.bundleURL {
            let opened = DispatchSemaphore(value: 0)
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in opened.signal() }
            _ = opened.wait(timeout: .now() + 2)
        }
        exit(0)
    }

    // 두 앱이 거의 동시에 켜져도 서로 끝내지 않게, 먼저 켜진 쪽만 끝낼 상대로 본다.
    private static func isOlder(_ app: NSRunningApplication, than me: NSRunningApplication) -> Bool {
        let theirs = app.launchDate ?? .distantPast, mine = me.launchDate ?? .distantFuture
        return theirs == mine ? app.processIdentifier < me.processIdentifier : theirs < mine
    }

    // NSRunningApplication.isTerminated는 실행 루프가 돌아야 바뀌므로 프로세스를 직접 본다. 샌드박스에서는 살아 있는 앱이면 EPERM이 온다.
    // 오류 값은 errno가 아니라 __error()로 읽는다. Swift의 errno는 libswift_errno.dylib를 꼭 필요로 해서, 그 파일이 없는 초기 macOS 15.0에서는 앱이 켜지지도 못한다.
    private static func isRunning(_ app: NSRunningApplication) -> Bool {
        kill(app.processIdentifier, 0) == 0 || __error().pointee != ESRCH
    }
}
