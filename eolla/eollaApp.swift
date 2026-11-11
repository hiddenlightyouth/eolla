import SwiftUI
import AppKit

@main
struct eollaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store = PetStore(cloud: .default)

    var body: some Scene {
        Window("eolla", id: "home") {
            ContentView().environmentObject(store)
                .onAppear { delegate.connect(store) }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        MenuBarExtra {
            PetMenuView().environmentObject(store)
                .onAppear { delegate.connect(store) }
        } label: {
            Image(nsImage: store.menuBarIcon.image).accessibilityLabel(Text(store.menuBarIcon.accessibilityLabel))
        }
        .menuBarExtraStyle(.window)
        #if DEBUG
        Window("펫 작업실", id: "pet-lab") { PetLabView() }
            .defaultSize(width: 680, height: 620)
            .commands {
                CommandGroup(after: .windowArrangement) { LabCommand(); DebugCommand() }
            }
        Window(Text(verbatim: "디버그"), id: "debug") { DebugPanelView().environmentObject(store) }
            .windowResizability(.contentSize)
            .windowLevel(.floating)
            .defaultPosition(.topTrailing)
        #endif
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var store: PetStore?
    func connect(_ store: PetStore) {
        guard self.store == nil else { return }
        self.store = store
        let desktop = DesktopPetController(store: store)
        store.desktop = desktop
        desktop.sync()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationWillTerminate(_ notification: Notification) { store?.stop() }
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
                .font(.system(size: 13, weight: store.growthMoment == nil ? .regular : .semibold, design: .rounded))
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
                .font(.system(size: 16, weight: .semibold, design: .rounded)).lineLimit(1).truncationMode(.tail)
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
                         egg: store.eggPhase, celebration: store.celebration, meal: store.meal, onMealEnd: store.finishMealOffDesktop,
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

    private func openHome() {
        openWindow(id: "home")
        NSApp.activate()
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
