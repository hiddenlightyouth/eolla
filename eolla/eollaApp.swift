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
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(delegate.store.current == nil ? .presented : .suppressed)
        .restorationBehavior(.disabled)
        .commands {
            // Cmd+Q는 macOS 표준대로 앱을 끝낸다(App Store 심사). 창만 닫아 메뉴 막대로 보내려면 Cmd+W나 닫기 버튼을 쓴다.
            CommandGroup(before: .appTermination) {
                Button("메뉴 막대로 보내기") { delegate.closeWindows() }
            }
        }
        MenuBarExtra {
            PetMenuView().environmentObject(delegate.store)
        } label: {
            MenuBarLabel(store: delegate.store, delegate: delegate)
        }
        .menuBarExtraStyle(.window)
        #if DEBUG
        Window("펫 작업실", id: "pet-lab") { PetLabView() }
            .defaultSize(width: 680, height: 620)
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
            .commands {
                CommandGroup(after: .windowArrangement) { LabCommand(); DebugCommand() }
            }
        Window(Text(verbatim: "디버그"), id: "debug") { DebugPanelView().environmentObject(delegate.store) }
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
        guard !store.reducedMotion else { icon = next; return }
        player = Task { @MainActor in
            transition = .away
            for step in motion.steps {
                tilt = step.tilt
                lift = step.lift
                cap = step.cap
                try? await Task.sleep(for: .milliseconds(33))
            }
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
            // 펫을 들고 있는 동안은 건너뛴다.
            guard store.mood != .held else { player = nil; return }
            for frame in motion.frames {
                tilt = frame.tilt
                lift = frame.lift
                try? await Task.sleep(for: .milliseconds(33))
            }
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

    func showHome() {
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
        showHome()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationWillTerminate(_ notification: Notification) { store.stop() }
}

// 메뉴 막대 창. 펫이 창 뒤에 가려져도 여기서 찾고, 부르고, 돌볼 수 있다.
// 위에서부터 이름과 더보기 메뉴, 펫이 서 있는 무대, 지금 모습을 말로 전하는 한 줄, 상태마다 하나뿐인 주요 동작이다.
// 종료와 창 열기는 더보기 메뉴 안에 둔다. 나이, 단계, 남은 시간 같은 숫자는 보여 주지 않는다(기획안).
// 담백하게: 화면은 무채색이고 색은 펫에게만 있다(PetUI.swift). 글자는 둥근 서체다.
struct PetMenuView: View {
    @EnvironmentObject private var store: PetStore
    @Environment(\.openWindow) private var openWindow

    private static let width: CGFloat = 272
    private static let stageHeight: CGFloat = 176

    var body: some View {
        VStack(spacing: 12) {
            header
            stage
            // 자라는 순간의 문장만 밝고 굵게 한다. 몇 주에 한 번 오는 순간이 평소 문장에 묻히지 않게.
            Text(store.statusLine)
                .petFont(13, store.growthMoment == nil ? .regular : .semibold)
                .foregroundStyle(store.growthMoment == nil ? HabitatStyle.secondary : HabitatStyle.ink)
                .multilineTextAlignment(.center).lineLimit(2)
                .frame(maxWidth: .infinity).frame(height: 36)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.25), value: store.statusLine)
            if store.current == nil || store.isVisible { actions.frame(minHeight: 34) }
            Divider().overlay(HabitatStyle.muted.opacity(0.2))
            quickActions
        }
        .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 14)
        .frame(width: Self.width)
        .background { HabitatSurface() }
        .foregroundStyle(HabitatStyle.ink)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text(store.current == nil ? "eolla" : store.name)
                .petFont(16, .semibold).lineLimit(1).truncationMode(.tail)
                .help(store.name)
            if store.current?.isRare == true {
                Image(systemName: "sparkle").font(.system(size: 11, weight: .bold)).foregroundStyle(HabitatStyle.gold).help("특별 무늬")
            }
            Spacer(minLength: 8)
            Menu {
                Button("만난 친구들") { openHome(page: .collection) }.disabled(store.current == nil)
                Button("도움말") { openHome(page: .help) }
                #if DEBUG
                // 개발용. 메뉴 막대 창을 닫고 디버그 창을 연다(두 창이 겹치지 않게).
                Button { openDebug() } label: { Text(verbatim: "디버그 창") }.keyboardShortcut("d")
                #endif
                Divider()
                Button("종료") { NSApp.terminate(nil) }.keyboardShortcut("q")
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 13, weight: .bold)).frame(width: 28, height: 28).contentShape(Circle())
            }
            .menuStyle(.button).menuIndicator(.hidden).buttonStyle(.plain)
            .foregroundStyle(HabitatStyle.secondary)
            .glassEffect(.regular.interactive(), in: Circle())
            .help("더보기").accessibilityLabel("더보기")
        }
        .frame(height: 28)
    }

    private var quickActions: some View {
        VStack(spacing: 8) {
            if store.current != nil {
                PetSoftButton(title: store.isVisible ? "잠시 숨기기" : "다시 보이기",
                              symbol: store.isVisible ? "eye.slash" : "eye") {
                    store.updatePreferences { $0.visible.toggle() }
                }
                .keyboardShortcut("h")
            }
            HStack(spacing: 8) {
                PetSoftButton(title: "창 열기", symbol: "macwindow") { openHome() }
                    .keyboardShortcut("o")
                PetSoftButton(title: "설정", symbol: "slider.horizontal.3") { openHome(page: .settings) }
                    .keyboardShortcut(",")
            }
        }
    }

    // 펫이 서 있는 무대(PetStageBackground). 단계마다 펫이 차지하는 높이를 키워 자란 게 크기로 보인다.
    // 부화를 기다리는 알과 자라는 순간에는 바닥 빛이 따뜻해진다.
    private var stage: some View {
        ZStack {
            PetStageBackground(warm: warmStage)
            PetSceneView(modelID: store.modelID, color: store.color, mood: store.mood, reducedMotion: store.reducedMotion, rare: store.current?.isRare ?? false,
                         egg: store.eggPhase, celebration: store.celebration, walking: store.walking, meal: store.meal, onMealEnd: store.finishMealOffDesktop, work: store.work, petting: store.petting,
                         fit: ((Self.width - 28) / Self.stageHeight, PetStore.stageFill(store.current?.stage)))
                .onTapGesture { store.greet() }
                // 무대 위에서 커서를 좌우로 문지르면 쓰다듬기다.
                .onContinuousHover { phase in if case .active(let point) = phase { store.rub(x: point.x) } }
                .petCareMenu(store)
                .opacity(store.current == nil ? 0.6 : !store.isVisible ? 0.4 : 1)
                .accessibilityLabel(Text(store.current == nil ? "작은 알" : "\(store.name), \(store.statusLine)"))
                .accessibilityAction(named: Text("인사")) { store.greet() }
        }
        .frame(height: Self.stageHeight)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var warmStage: Bool { store.isEggWaiting || store.hatching || store.growthMoment != nil }

    // 상태마다 주요 동작은 하나다. 자란 펫은 인사, 간식, 물을 같은 무게로 둔다(PetCareRow).
    @ViewBuilder private var actions: some View {
        if store.current == nil {
            PetPrimaryButton(title: "새 알 받기", symbol: "sparkles") { openHome() }
        } else if store.isEggWaiting || store.hatching {
            PetPrimaryButton(title: "깨우기", symbol: "hand.tap") { store.greet() }.disabled(store.hatching)
        } else if store.modelID == "egg" {
            PetSoftButton(title: "쓰다듬기", symbol: "hand.raised") { store.greet() }
        } else if store.growthMoment == .adult, store.meal == nil {
            // 성체가 된 직후에는 새 친구로 이어지는 길을 주요 동작으로 둔다. 돌보기는 펫 우클릭으로 계속 쓸 수 있다.
            PetPrimaryButton(title: "새 알 받기", symbol: "sparkles") { openHome() }
        } else {
            PetCareRow(store: store)
        }
    }

    // 창 열기와 디버그 창: 메뉴 막대 창을 먼저 닫아 새 창과 겹치지 않게 한다.
    private func openHome(page: PetHomePage? = nil) {
        store.homePage = page
        Self.closeMenuBarWindow()
        AppDelegate.shared?.showHome()
    }

    // SwiftUI가 메뉴 막대 창을 따로 닫는 방법을 주지 않아서 창 종류 이름으로 찾는다. 못 찾으면 지금 열쇠 창(메뉴 막대 창)을 닫는다.
    static func closeMenuBarWindow() {
        let extras = NSApp.windows.filter { String(describing: type(of: $0)).contains("MenuBarExtra") && $0.isVisible }
        if extras.isEmpty { NSApp.keyWindow?.close() } else { extras.forEach { $0.close() } }
    }

    #if DEBUG
    private func openDebug() {
        Self.closeMenuBarWindow()
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        openWindow(id: "debug")
        NSApp.activate()
    }
    #endif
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
            Text("실제 친구의 성장과 저장 데이터에는 영향을 주지 않아요.").font(.caption).foregroundStyle(.secondary)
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
