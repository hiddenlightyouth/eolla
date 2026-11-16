import SwiftUI
import AppKit
import Combine

@main
struct eollaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        // 관리 창은 펫이 없는 첫 실행에만 저절로 뜬다. 그 뒤로는 메뉴 막대의 창 열기나 앱을 다시 실행했을 때만 뜬다.
        Window("eolla", id: "home") {
            ContentView().environmentObject(delegate.store)
        }
        .windowStyle(.hiddenTitleBar)
        // 창 크기를 바꿀 수 있다(사용자 요청, 2026-11-14). 처음 크기가 가장 작은 크기다(HabitatStyle.window).
        .windowResizability(.contentMinSize)
        .defaultSize(width: HabitatStyle.window.width, height: HabitatStyle.window.height)
        .defaultLaunchBehavior(delegate.store.current == nil ? .presented : .suppressed)
        .restorationBehavior(.disabled)
        .commands {
            // Cmd+Q는 macOS 표준대로 앱을 끝낸다(App Store 심사). 창만 닫아 메뉴 막대로 보내려면 Cmd+W나 닫기 버튼을 쓴다.
            CommandGroup(before: .appTermination) {
                Button("메뉴 막대로 보내기") { delegate.closeWindows() }
            }
            // 디버그 모드(Cmd+D). 개발 빌드와 TestFlight에서만 보인다(DebugAccess).
            CommandGroup(after: .windowArrangement) { DebugCommand() }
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
        // 디버그 창. 윈도우 메뉴에 저절로 생기는 항목을 빼서(commandsRemoved) App Store판에서는 열 길이 없다.
        Window(Text(verbatim: "디버그"), id: "debug") { DebugPanelView().environmentObject(delegate.store) }
            .commandsRemoved()
            .windowResizability(.contentSize)
            .windowLevel(.floating)
            // 메뉴 막대 창이 오른쪽 위에 열리므로 겹치지 않게 오른쪽 아래에 연다.
            .defaultPosition(.bottomTrailing)
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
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
    @State private var hops = 0
    @State private var player: Task<Void, Never>?

    var body: some View {
        let shown = icon ?? store.menuBarIcon
        Image(nsImage: (transition ?? shown).image(tilt: tilt, lift: lift, cap: cap)).accessibilityLabel(Text(shown.accessibilityLabel))
            .onAppear {
                delegate.openHome = { openWindow(id: "home") }
                hops = store.menuBarHops
            }
            // objectWillChange는 값이 바뀌기 전에 오므로 다음 차례에 읽는다.
            .onReceive(store.objectWillChange.receive(on: RunLoop.main)) { _ in
                let next = store.menuBarIcon
                if next != shown {
                    // 숨길 때는 알이 열려 빈 껍데기가 되고, 다시 보이면 뚜껑이 닫힌 뒤 폴짝 뛴다.
                    if next == .away, shown != .away { change(to: next, through: .leave) } else if shown == .away, next != .away { change(to: next, through: .comeBack) } else { icon = next }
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
        guard !store.reducedMotion else { icon = next; return }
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
            icon = next
            player = nil
            if motion == .comeBack { play(.hop, on: next) }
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
    let store = PetStore(cloud: .default)
    var openHome: (() -> Void)?
    private var observers: [NSObjectProtocol] = []
    // SwiftUI가 NSApp.delegate 자리를 차지하므로 화면에서는 이 참조로 찾는다.
    private(set) static weak var shared: AppDelegate?

    func applicationWillFinishLaunching(_ notification: Notification) {
        Self.shared = self
        // 펫이 없는 첫 실행에는 온보딩 창이 뜨므로 보통 앱처럼 시작한다.
        if store.current == nil { NSApp.setActivationPolicy(.regular) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        LaunchAtLogin.shared.configureDefault()
        // 사용 통계는 다른 것보다 먼저 켠다(PetAnalytics). 그 전에 생긴 이벤트는 모아 두었다가 보낸다.
        PetAnalytics.shared.start(store: store)
        PetAnalytics.shared.log("app_launch", ["has_pet": store.current != nil, "launched_at_login": LaunchAtLogin.shared.isOn && NSApp.isActive == false])
        PetCareNotifications.shared.onOpen = { [weak self] in
            PetAnalytics.shared.log("care_reminder_opened")
            self?.store.homePage = nil
            self?.showHome(from: "care_reminder")
        }
        BreedShop.shared.start()
        AppUpdate.shared.start()
        Task { await DebugAccess.shared.check() }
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
    }

    func showHome(from source: String = "menu_bar") {
        PetAnalytics.shared.log("home_opened", ["source": source])
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        openHome?()
        NSApp.activate()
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

    var body: some View {
        // App Store에 새 버전이 있으면 맨 위에 알린다(AppUpdate).
        if let version = update.available {
            Button("새 버전 \(version) 업데이트") { menuAction("update"); update.openStore() }
            Divider()
        }
        Button("Eolla 열기") { AppDelegate.shared?.showHome() }
            .keyboardShortcut("o")
        Button(store.isVisible ? "잠시 숨기기" : "다시 보이기") {
            menuAction(store.isVisible ? "hide" : "show")
            store.updatePreferences { $0.visible.toggle() }
        }.disabled(store.current == nil)
        Menu("간식 주기") {
            ForEach(store.foods(.snack)) { food in
                Button(food.localizedName) { menuAction("snack"); store.feed(food.id) }
            }
        }.disabled(store.foods(.snack).isEmpty || store.meal != nil)
        Button("물 주기") {
            menuAction("water")
            if let water = store.foods(.drink).first { store.feed(water.id) }
        }.disabled(store.foods(.drink).isEmpty || store.meal != nil)
        // 펫 바꾸기(docs/feature-friends.md 5절). 펫이 있으면 늘 보인다. 지금 나온 펫에 체크, 쉬는 펫과 다 자란 펫을 최근에 나온 순서로 다섯까지,
        // 문 앞 알이 있으면 "새로운 알 줍기", 마지막에 관리 창의 내 펫 화면으로 가는 "모든 펫 보기…". 한 번 누르면 확인 없이 바로 바꾼다.
        // "우리 집 n/3"은 무슨 뜻인지 바로 알기 어려워 하는 일의 이름으로 바꿨다(사용자 의견, 2026-11-17).
        if let current = store.current {
            Divider()
            Section("펫 바꾸기") {
                Toggle(isOn: .constant(true)) { Text(verbatim: current.name ?? "") }
                    .disabled(true)
                    .accessibilityLabel(Text("\(current.name ?? "") 나와 있음"))
                ForEach(store.recentPets()) { pet in
                    Button(pet.name ?? "") { menuAction("switch_pet"); store.bringOut(id: pet.id, source: "menu") }
                        .accessibilityLabel(Text("\(pet.name ?? "") 표시하기"))
                }
                if store.doorEgg != nil {
                    Button("새로운 알 줍기") { menuAction("take_door_egg"); store.takeDoorEgg() }
                        .disabled(!store.hasRoom)
                }
                Button("모든 펫 보기…") {
                    menuAction("open_my_pets")
                    store.homePage = .pets
                    AppDelegate.shared?.showHome()
                }
            }
        }
        Divider()
        Button("종료") { menuAction("quit"); NSApp.terminate(nil) }.keyboardShortcut("q")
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
                .overlay(alignment: .top) {
                    if model == "egg" && egg == .ready { EggCallBubble(reducedMotion: reduced).padding(.top, 24) }
                }
            if model == "egg" {
                // 부화를 다시 보려면 다른 단계를 골랐다가 hatching을 고른다.
                Picker("알", selection: $egg) {
                    ForEach(EggPhase.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
            }
            ScrollView(.horizontal) {
                HStack {
                    ForEach(PetSceneController.models, id: \.id) { item in
                        Button(item.id) { model = item.id }
                            .buttonStyle(.bordered)
                            .tint(model == item.id ? HabitatStyle.green : .secondary)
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
