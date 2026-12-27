import SwiftUI
import AppKit
import Combine

@main
struct eollaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        // 관리 창은 펫이 없는 첫 실행에만 저절로 뜬다. 그 뒤로는 메뉴 막대의 창 열기나 앱을 다시 실행했을 때만 뜬다.
        // 창 메뉴, Mission Control, VoiceOver가 읽는 창 이름이다. 앱 이름과 같은 Eolla로 쓴다.
        Window(Text(verbatim: "Eolla"), id: "home") {
            ContentView().environmentObject(delegate.store)
        }
        .windowStyle(.hiddenTitleBar)
        // 창 크기를 바꿀 수 있다(사용자 요청, 2026-11-14). 처음 크기가 가장 작은 크기다(HabitatStyle.window). 낮은 화면에서는 높이만 더 낮다(PetWindowFit).
        .windowResizability(.contentMinSize)
        .defaultSize(width: HabitatStyle.window.width, height: HabitatStyle.startHeight)
        .defaultLaunchBehavior(delegate.store.current == nil ? .presented : .suppressed)
        .restorationBehavior(.disabled)
        .commands {
            // Cmd+Q는 macOS 표준대로 앱을 끝낸다(App Store 심사). 창만 닫아 메뉴 막대로 보내려면 Cmd+W나 닫기 버튼을 쓴다.
            CommandGroup(before: .appTermination) {
                Button("메뉴 막대로 보내기") { delegate.closeWindows() }
            }
            // 디버그 모드(Cmd+D). 개발 빌드(DEBUG)에서만 있다. App Store판과 TestFlight판에는 메뉴도 창도 없다(App Store 심사 지침 2.3.1).
            #if DEBUG
            CommandGroup(after: .windowArrangement) { DebugCommand() }
            #endif
        }
        MenuBarExtra {
            PetMenuView().environmentObject(delegate.store)
        } label: {
            MenuBarLabel(store: delegate.store, delegate: delegate)
        }
        .menuBarExtraStyle(.menu)
        #if DEBUG
        Window("펫 작업실", id: "pet-lab") { PetLabView() }
            .defaultSize(width: 680, height: 620)
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
            .commands {
                CommandGroup(after: .windowArrangement) { LabCommand() }
            }
        #endif
        // 디버그 창. 개발 빌드(DEBUG)에만 넣는다. 윈도우 메뉴에 저절로 생기는 항목은 뺀다(commandsRemoved).
        #if DEBUG
        Window(Text(verbatim: "디버그"), id: "debug") { DebugPanelView().environmentObject(delegate.store) }
            .commandsRemoved()
            .windowResizability(.contentSize)
            .windowLevel(.floating)
            // 메뉴 막대 창이 오른쪽 위에 열리므로 겹치지 않게 오른쪽 아래에 연다.
            .defaultPosition(.bottomTrailing)
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
        #endif
    }
}

// 메뉴 막대 아이콘. 앱이 켜져 있는 동안 늘 살아 있는 화면이라, 창을 여는 동작을 여기서 AppDelegate에 넘겨 둔다.
// store를 직접 관찰하지 않는다. 관찰하면 기분이 바뀔 때마다(들기, 놓기, 인사) 메뉴 막대 아이콘을 다시 그려서 그 순간 펫의 움직임이 끊긴다.
// 아이콘 종류가 달라질 때와 가끔 움직일 때(MenuBarMotion)만 다시 그린다.
private struct MenuBarLabel: View {
    let store: PetStore
    let delegate: AppDelegate
    @Environment(\.openWindow) private var openWindow
    @State private var icon: MenuBarIcon?
    @State private var tilt: CGFloat = 0
    @State private var lift: CGFloat = 0
    @State private var cap: CGFloat = 1
    // 숨기기와 보이기 전환 동안 그릴 아이콘. 전환이 끝나면 nil로 돌아간다.
    @State private var transition: MenuBarIcon?
    // 도는 전환이 끝난 뒤 보일 아이콘. 전환 도중에 상태가 또 바뀌면 이 값과 견주고 고친다(EOLLA-334).
    // 전에는 아직 바뀌지 않은 icon과 견줘, 숨기는 전환 도중 다시 보이면 바뀐 것이 없다고 보고 전환이 끝나며 빈 껍데기로 남았다.
    @State private var target: MenuBarIcon?
    // 새 알 느낌표. 아이콘 종류처럼 바뀔 때만 다시 그린다.
    @State private var newEgg: Bool?
    @State private var hops = 0
    @State private var player: Task<Void, Never>?

    var body: some View {
        let shown = icon ?? store.menuBarIcon
        let mark = newEgg ?? store.menuBarNewEgg
        // VoiceOver는 상태 뒤에 "새 알이 도착했어요"를 붙여 읽는다.
        let label = mark ? shown.accessibilityLabel + PetContent.listSeparator + String(localized: "새 알이 도착했어요") : shown.accessibilityLabel
        Image(nsImage: (transition ?? shown).image(tilt: tilt, lift: lift, cap: cap, newEgg: mark)).accessibilityLabel(Text(verbatim: label))
            .onAppear {
                delegate.openHome = { openWindow(id: "home") }
                // 알림을 눌러 앱이 켜지면 창 열기가 준비되기 전에 요청이 올 수 있다. 미뤄 둔 요청을 여기서 연다.
                if delegate.homePending { delegate.homePending = false; openWindow(id: "home") }
                hops = store.menuBarHops
            }
            // objectWillChange는 값이 바뀌기 전에 오므로 다음 차례에 읽는다.
            .onReceive(store.objectWillChange.receive(on: RunLoop.main)) { _ in
                let next = store.menuBarIcon
                if store.menuBarNewEgg != mark { newEgg = store.menuBarNewEgg }
                let settled = target ?? shown
                if next != settled {
                    // 숨길 때는 알이 열려 빈 껍데기가 되고, 다시 보이면 뚜껑이 닫힌 뒤 폴짝 뛴다.
                    if next == .away, settled != .away { change(to: next, through: .leave) }
                    else if settled == .away, next != .away { change(to: next, through: .comeBack) }
                    // 전환 도중에 숨김과 상관없는 것(자기, 부화 대기)만 바뀌면 전환이 끝날 때 그 아이콘으로 둔다.
                    else if target != nil { target = next }
                    else { icon = next }
                }
                if store.menuBarHops != hops {
                    hops = store.menuBarHops
                    // 바탕화면 펫이 폴짝 뛰는 동안은 아이콘을 다시 그리지 않는다(그리는 순간 펫 움직임이 끊길 수 있다). 끝난 뒤에 뛴다.
                    play(.hop, on: next, after: 0.9)
                }
            }
            .onDisappear {
                player?.cancel()
                player = nil
                if let target { icon = target }
                target = nil
                transition = nil
                tilt = 0
                lift = 0
                cap = 1
            }
            // 아이콘 종류가 바뀌면 기다림을 새로 시작한다(부화 대기는 더 자주 움찔한다).
            .task(id: shown) {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(MenuBarMotion.pause(for: shown)))
                    guard !Task.isCancelled else { return }
                    play(shown == .eggReady ? .shiver : .wobble, on: shown)
                }
            }
    }

    // 숨기기와 보이기 전환. 움직임 줄이기에서는 바로 바꾼다.
    private func change(to next: MenuBarIcon, through motion: MenuBarMotion) {
        player?.cancel()
        player = nil
        transition = nil
        tilt = 0
        lift = 0
        cap = 1
        guard !store.reducedMotion else { icon = next; target = nil; return }
        target = next
        player = Task { @MainActor in
            guard !Task.isCancelled else { return }
            transition = .away
            for step in motion.steps {
                guard !Task.isCancelled else { return }
                tilt = step.tilt
                lift = step.lift
                cap = step.cap
                try? await Task.sleep(for: .milliseconds(33))
            }
            guard !Task.isCancelled else { return }
            transition = nil
            tilt = 0
            lift = 0
            cap = 1
            let settled = target ?? next
            icon = settled
            target = nil
            player = nil
            if motion == .comeBack { play(.hop, on: settled) }
        }
    }

    private func play(_ motion: MenuBarMotion, on icon: MenuBarIcon, after delay: Double = 0) {
        guard icon != .away, icon != .asleep, !store.reducedMotion, player == nil else { return }
        player = Task { @MainActor in
            if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
            guard !Task.isCancelled else { return }
            // 펫을 들고 있는 동안은 건너뛴다.
            guard store.mood != .held else { player = nil; return }
            for frame in motion.frames {
                guard !Task.isCancelled else { return }
                tilt = frame.tilt
                lift = frame.lift
                try? await Task.sleep(for: .milliseconds(33))
            }
            guard !Task.isCancelled else { return }
            tilt = 0
            lift = 0
            player = nil
        }
    }
}

// 앱은 메뉴 막대와 바탕화면 펫으로 산다(LSUIElement). 창이 열려 있는 동안에만 Dock과 앱 전환기에 나타난다.
// 창을 모두 닫으면 Dock에서 사라지지만 앱은 계속 돈다. 정말 끝내려면 메뉴 막대의 종료를 쓴다.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    // 저장 기록을 읽기 전에 먼저 켜진 Eolla를 끝낸다(EOLLA-350). 순서가 바뀌면 그 앱이 끝나며 저장한 것을 놓친다.
    let store: PetStore = {
        SingleInstance.takeOver()
        return PetStore(cloud: .default)
    }()
    var openHome: (() -> Void)?
    var homePending = false
    private var observers: [NSObjectProtocol] = []
    // SwiftUI가 NSApp.delegate 자리를 차지하므로 화면에서는 이 참조로 찾는다.
    private(set) static weak var shared: AppDelegate?

    func applicationWillFinishLaunching(_ notification: Notification) {
        Self.shared = self
        SingleInstance.listen()
        // 포인터 설명(.help)이 macOS 기본값으로는 너무 늦게 떠서 0.3초로 줄인다(EOLLA-254). 첫 설명이 뜨기 전에 등록해야 한다.
        UserDefaults.standard.register(defaults: ["NSInitialToolTipDelay": 300])
        PetCareNotifications.shared.attach()
        // 펫이 없는 첫 실행에는 온보딩 창이 뜨므로 보통 앱처럼 시작한다.
        if store.current == nil { NSApp.setActivationPolicy(.regular) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 사용 통계는 다른 것보다 먼저 켠다(PetAnalytics). 그 전에 생긴 이벤트는 모아 두었다가 보낸다.
        PetAnalytics.shared.start(store: store)
        PetAnalytics.shared.log("app_launch", ["has_pet": store.current != nil, "launched_at_login": LaunchAtLogin.shared.isOn && NSApp.isActive == false])
        PetCareNotifications.shared.onOpen = { [weak self] in
            PetAnalytics.shared.log("care_reminder_opened")
            self?.store.homePage = nil
            self?.showHome(from: "care_reminder")
        }
        // 상점이 꺼져 있으면(1.0) StoreKit을 시작하지 않는다(BreedShop.enabled).
        if BreedShop.shared.isOpen { BreedShop.shared.start() }
        AppUpdate.shared.start()
        // 받을 선물을 하루에 한 번 서버에 묻고, 새 선물이 있으면 알린다(EOLLA-292). 알림을 누르면 아이템 화면을 열고 하루 규칙과 상관없이 바로 다시 묻는다.
        PetGiftInbox.shared.start(store: store)
        // 관리자 페이지에서 만든 이벤트 목록을 하루에 한 번 받는다(EOLLA-338). 이벤트 화면을 열면 10분마다 다시 받는다.
        PetEventBoard.shared.start(store: store)
        // 공지사항(EOLLA-339). 하루에 한 번 묻는다. 서버가 답하지 않아도 앱은 기다리지 않는다.
        PetNoticeBoard.shared.start()
        // 관리자가 선물을 보내면 서버가 Apple 푸시로 바로 알린다(EOLLA-330). 토큰을 받으면 선물 받는 번호와 함께 서버에 등록한다.
        PetPush.shared.start(store: store)
        PetCareNotifications.shared.onGift = { [weak self] in
            guard let self else { return }
            PetAnalytics.shared.log("gift_notification_opened")
            store.homePage = .items
            showHome(from: "gift_notification")
            Task { await PetGiftInbox.shared.refresh(self.store) }
        }
        // 지난번에 못 보낸 피드백이 있으면 이어서 보낸다(낙관적 처리, EOLLA-213).
        PetFeedbackOutbox.shared.start()
        // TestFlight 여부(DebugAccess.check)는 사용 통계의 배포 경로 표시에만 쓰므로 사용 통계를 켠 사람만 PetAnalytics.begin에서 확인한다.
        // 고르기 전에 실행할 때마다 App Store 거래 정보(AppTransaction)를 묻지 않는다(EOLLA-38 재점검).
        // 튜토리얼(PetGuideView)이 뜰 때 관리 창이 닫혀 있으면 연다.
        store.showHome = { [weak self] source in self?.showHome(from: source) }
        let desktop = DesktopPetController(store: store)
        store.desktop = desktop
        desktop.sync()
        observers.append(NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updatePolicy() }
        })
        observers.append(NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { [weak self] note in
            let window = note.object as? NSWindow
            MainActor.assumeIsolated { self?.updatePolicy(closing: window) }
        })
        if store.current == nil { NSApp.activate() }
        // 켜져 있는 앱을 다시 실행한 것과 같으므로 관리 창을 연다. 펫이 없으면 온보딩 창이 이미 뜬다.
        else if SingleInstance.tookOver { showHome(from: "reopen") }
    }

    // 선물 푸시(EOLLA-330, PetPush). 토큰은 실행할 때마다 오고, 바뀌었을 때만 서버에 다시 등록한다.
    func application(_ application: NSApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PetPush.shared.didRegister(deviceToken)
    }

    func application(_ application: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        PetPush.shared.didFail(error)
    }

    // 앱이 켜져 있을 때 온 푸시. 앞에 있지 않아도 불린다. 선물 푸시면 선물함을 바로 새로 받는다.
    func application(_ application: NSApplication, didReceiveRemoteNotification userInfo: [String: Any]) {
        let userInfo = userInfo as [AnyHashable: Any]
        guard PetPush.isGift(userInfo) else { return }
        PetGiftInbox.shared.pushArrived(gift: PetPush.giftID(userInfo))
    }

    // 관리 창과 Debug 창. 바탕화면 펫(NSPanel)과 메뉴 막대 창은 세지 않는다.
    private func isAppWindow(_ window: NSWindow) -> Bool {
        !(window is NSPanel) && window.styleMask.contains(.titled) && window.canBecomeMain
            && window.level.rawValue <= NSWindow.Level.floating.rawValue && (window.isVisible || window.isMiniaturized)
    }

    private func updatePolicy(closing: NSWindow? = nil) {
        let open = NSApp.windows.contains { $0 !== closing && isAppWindow($0) }
        let policy: NSApplication.ActivationPolicy = open ? .regular : .accessory
        if NSApp.activationPolicy() != policy { NSApp.setActivationPolicy(policy) }
        // 창이 모두 닫히면 도감과 상점이 풀어 둔 모델과 그림을 그리던 렌더러를 비운다.
        // 그려 둔 그림(NSCache)도 버린다. 상점이 품종 아홉의 세 단계와 털색을 돌려 쓰게 되면서 한도를 112MiB로 올렸기 때문에
        // 메뉴 막대로만 사는 동안 쥐고 있지 않는다. 펼쳐 둔 화면(상점, 이벤트 등)도 닫아 보이지 않는 채로 타임라인이 돌지 않게 한다(출시 전 점검, 2026-11-18).
        if !open {
            PetSceneController.trimCaches(keeping: store.modelID)
            PetPortrait.releaseRenderer()
            PetPortrait.clearCache()
            if store.homePage != nil { store.homePage = nil }
        }
    }

    func showHome(from source: String = "menu_bar") {
        PetAnalytics.shared.log("home_opened", ["source": source])
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        if let openHome { openHome() } else { homePending = true }
        NSApp.activate()
    }

    // 메뉴 막대의 "피드백 보내기". 관리 창의 다른 화면 위에 피드백 화면을 펼친다.
    func showFeedback() {
        store.homePage = .feedback
        showHome(from: "feedback")
    }

    func closeWindows() {
        for window in NSApp.windows where isAppWindow(window) { window.close() }
    }

    // 켜져 있는 앱을 Finder나 Spotlight에서 다시 실행하면 관리 창을 연다.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if NSApp.windows.contains(where: { $0.isMiniaturized && isAppWindow($0) }) { return true }
        showHome(from: "reopen")
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationWillTerminate(_ notification: Notification) {
        store.stop()
        PetAnalytics.shared.stop()
    }
}

// macOS 기본 메뉴에서 필요한 동작만 제공한다.
struct PetMenuView: View {
    @EnvironmentObject private var store: PetStore
    @ObservedObject private var update = AppUpdate.shared

    // 하는 일끼리 묶고 항목마다 기호를 붙인다. 줄글만 이어져 있으면 무엇이 무엇인지 구분되지 않았다(사용자 의견, 2026-12-23).
    // 차례: 앱 열기, 켜고 끄는 것(책상, 날씨), 먹이, 숨기기, 앱. macOS 15는 메뉴의 Label에서 기호를 빼므로 labelStyle로 보이게 한다.
    var body: some View {
        Group {
            app
            Divider()
            switches
            Divider()
            food
            Divider()
            hide
            Divider()
            // 피드백 보내기(EOLLA-213). 관리 창을 열고 피드백 화면을 펼친다. 펫이 없는 첫 실행(온보딩)에는 막는다.
            Button { menuAction("feedback"); AppDelegate.shared?.showFeedback() } label: { Label("피드백 보내기", systemImage: "bubble.left") }
                .disabled(store.current == nil)
            Button { menuAction("quit"); NSApp.terminate(nil) } label: { Label("종료", systemImage: "power") }.keyboardShortcut("q")
        }
        .labelStyle(.titleAndIcon)
    }

    @ViewBuilder private var app: some View {
        Button { AppDelegate.shared?.showHome() } label: { Label("Eolla 열기", systemImage: "macwindow") }
            .keyboardShortcut("o")
        // App Store에 새 버전이 있으면 Eolla 열기 바로 아래에 알린다(AppUpdate, EOLLA-273).
        // 메뉴를 열면 처음 눈이 가는 자리라 맨 위보다 잘 보인다. 누르면 App Store의 이 앱 페이지를 연다.
        if update.available != nil {
            Button {
                menuAction("update"); update.openStore(from: "menu_bar")
            } label: {
                Label("새 버전 사용 가능", systemImage: "arrow.down.circle.fill")
            }
        }
    }

    // 키보드에 반응하기(EOLLA-355). 켜면 펫이 책상을 펴고 같이 친다. 설정과 펫 우클릭 메뉴의 같은 이름 항목과 같은 값을 쓴다. 알일 때는 꺼 둔다.
    // EOLLA-252에서 뺀 항목이다. 그때는 저절로 나오는 기능이라 필요 없었고, 지금은 직접 켜고 끈다.
    @ViewBuilder private var switches: some View {
        Toggle(isOn: Binding(get: { store.habitat.preferences.workDesk == true }, set: { on in
            menuAction(on ? "work_together_on" : "work_together_off")
            store.setWorkDesk(on, from: "menu_bar")
        })) { Label("키보드에 반응하기", systemImage: "keyboard") }
        .disabled(store.current.map { $0.stage != .egg } != true)
        // 날씨 반응을 설정 화면을 열지 않고 바로 켜고 끈다(EOLLA-290). 메뉴 막대 메뉴에서 Toggle은 체크 표시 줄로 보인다.
        // 설정의 "날씨에 반응하기"와 같은 값을 쓴다. 펫이 없는 첫 실행에는 꺼 둔다.
        Toggle(isOn: Binding(get: { store.habitat.preferences.weather != false }, set: { on in
            menuAction(on ? "weather_on" : "weather_off")
            store.setWeather(on)
        })) { Label("날씨에 반응하기", systemImage: "cloud.sun") }
        .disabled(store.current == nil)
    }

    // 줄 수 없을 때(알, 먹는 중, 숨김 등)는 꺼진 버튼으로 둔다. 메뉴 막대 메뉴에서는 Menu에 건 .disabled가 먹지 않아
    // 켜진 채로 빈 하위 메뉴가 열렸다(EOLLA-209, Tahoe 26.6.2 VM). 물 주기(Button)는 제대로 꺼졌다.
    @ViewBuilder private var food: some View {
        let snacks = store.foods(.snack)
        if snacks.isEmpty || !store.canFeed {
            Button {} label: { Label("간식 주기", systemImage: "fork.knife") }.disabled(true)
        } else {
            Menu {
                ForEach(snacks) { food in
                    Button(food.localizedName) { menuAction("snack"); store.feed(food.id) }
                }
            } label: {
                Label("간식 주기", systemImage: "fork.knife")
            }
        }
        Button {
            menuAction("water")
            if let water = store.foods(.drink).first { store.feed(water.id) }
        } label: {
            Label("물 주기", systemImage: "drop")
        }.disabled(store.foods(.drink).isEmpty || !store.canFeed)
    }

    // 펫 바꾸기는 메뉴 막대에 두지 않고 관리 창의 "내 펫" 화면에서만 한다. 새 알은 관리 창 첫 화면의 알 도착 칸이 알린다(2026-11-17 사용자 결정).
    private var hide: some View {
        Button {
            menuAction(store.isVisible ? "hide" : "show")
            store.updatePreferences { $0.visible.toggle() }
        } label: {
            Label(store.isVisible ? "잠시 숨기기" : "다시 보이기", systemImage: store.isVisible ? "eye.slash" : "eye")
        }.disabled(store.current == nil)
    }

    // 메뉴 막대에서 무엇을 눌렀는지(사용 통계).
    private func menuAction(_ action: String) {
        PetAnalytics.shared.log("menu_bar_action", ["action": action])
    }
}

#if DEBUG
struct LabCommand: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View { Button("펫 작업실") { openWindow(id: "pet-lab") } }
}

struct PetLabView: View {
    @State private var model = "baby"
    @State private var color = PetPalette.defaultID
    @State private var mood = PetMood.idle
    @State private var reduced = false
    @State private var rare = false
    @State private var egg = EggPhase.calm
    var body: some View {
        VStack(spacing: 20) {
            Text("펫 작업실").font(.title2)
            Text("실제 펫의 성장과 저장 데이터에는 영향을 주지 않아요.").font(.caption).foregroundStyle(.secondary)
            PetSceneView(modelID: model, color: color, mood: mood, reducedMotion: reduced, rare: rare, egg: egg).frame(height: 350)
                .overlay {
                    GeometryReader { geometry in
                        if model == "egg" && egg == .ready { EggCallBubble(reducedMotion: reduced, area: geometry.size, top: 24) }
                    }
                }
            if model == "egg" {
                // 부화를 다시 보려면 다른 단계를 골랐다가 hatching을 고른다.
                Picker("알", selection: $egg) {
                    ForEach(EggPhase.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
            }
            ScrollView(.horizontal) {
                HStack {
                    ForEach(PetSceneController.modelIDs, id: \.self) { id in
                        Button(id) { model = id }
                            .buttonStyle(.bordered)
                            .tint(model == id ? HabitatStyle.green : .secondary)
                    }
                }
            }
            Picker("반응", selection: $mood) {
                ForEach(PetMood.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            HStack {
                Picker("색", selection: $color) {
                    ForEach(PetPalette.colors, id: \.id) { Text($0.name).tag($0.id) }
                }.pickerStyle(.segmented)
                Toggle("특별 무늬", isOn: $rare)
                Toggle("움직임 줄이기", isOn: $reduced)
            }
        }.padding(32).frame(minWidth: 600).background { HabitatSurface() }.preferredColorScheme(.dark).foregroundStyle(HabitatStyle.ink)
    }
}
#Preview("작업실") { PetLabView() }
#Preview("작업실 메뉴") { LabCommand() }
#endif
#Preview("메뉴 막대") { PetMenuView().environmentObject(PetStore(startTimer: false)) }
