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
            // Cmd+Q는 앱을 끝내지 않고 창만 닫아 메뉴 막대로 보낸다. 펫은 바탕화면에 남는다.
            CommandGroup(replacing: .appTermination) {
                Button("메뉴 막대로 보내기") { delegate.closeWindows() }.keyboardShortcut("q")
                Button("완전히 종료") { NSApp.terminate(nil) }.keyboardShortcut("q", modifiers: [.command, .option])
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
            .defaultPosition(.topTrailing)
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
        #endif
    }
}

// 메뉴 막대 아이콘. 앱이 켜져 있는 동안 늘 살아 있는 화면이라, 창을 여는 동작을 여기서 AppDelegate에 넘겨 둔다.
// store를 직접 관찰하지 않는다. 관찰하면 기분이 바뀔 때마다(들기, 놓기, 인사) 메뉴 막대 아이콘을 다시 그려서 그 순간 펫의 움직임이 끊긴다.
// 아이콘 종류가 달라질 때만 다시 그린다.
private struct MenuBarLabel: View {
    let store: PetStore
    let delegate: AppDelegate
    @Environment(\.openWindow) private var openWindow
    @State private var icon: MenuBarIcon?

    var body: some View {
        let shown = icon ?? store.menuBarIcon
        Image(nsImage: shown.image).accessibilityLabel(Text(shown.accessibilityLabel))
            .onAppear { delegate.openHome = { openWindow(id: "home") } }
            // objectWillChange는 값이 바뀌기 전에 오므로 다음 차례에 읽는다.
            .onReceive(store.objectWillChange.receive(on: RunLoop.main)) { _ in
                let next = store.menuBarIcon
                if next != shown { icon = next }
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
            actions.frame(height: 34)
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
                if store.current != nil {
                    Button(store.isVisible ? "잠시 숨기기" : "다시 보이기") { store.updatePreferences { $0.visible.toggle() } }
                        .keyboardShortcut("h")
                }
                Button("창 열기") { openHome() }.keyboardShortcut("o")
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

    // 펫이 서 있는 무대(PetStageBackground). 단계마다 펫이 차지하는 높이를 키워 자란 게 크기로 보인다.
    // 부화를 기다리는 알과 자라는 순간에는 바닥 빛이 따뜻해진다.
    private var stage: some View {
        ZStack {
            PetStageBackground(warm: warmStage)
            PetSceneView(modelID: store.modelID, color: store.color, mood: store.mood, reducedMotion: store.reducedMotion, rare: store.current?.isRare ?? false,
                         egg: store.eggPhase, celebration: store.celebration, walking: store.walking, meal: store.meal, onMealEnd: store.finishMealOffDesktop,
                         fit: ((Self.width - 28) / Self.stageHeight, PetStore.stageFill(store.current?.stage)))
                .onTapGesture { store.greet() }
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
        } else if !store.isVisible {
            PetPrimaryButton(title: "다시 보이기", symbol: "eye") { store.updatePreferences { $0.visible = true } }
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

    private func openHome() { AppDelegate.shared?.showHome() }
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
