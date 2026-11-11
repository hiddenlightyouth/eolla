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
        MenuBarExtra("eolla", systemImage: "leaf") {
            PetMenuView().environmentObject(store)
                .onAppear { delegate.connect(store) }
        }.menuBarExtraStyle(.window)
        #if DEBUG
        Window("펫 작업실", id: "pet-lab") { PetLabView() }
            .defaultSize(width: 680, height: 620)
            .commands {
                CommandGroup(after: .windowArrangement) { LabCommand() }
            }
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

struct PetMenuView: View {
    @EnvironmentObject private var store: PetStore
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                if store.current == nil {
                    Text(verbatim: "eolla").font(.system(size: 20, weight: .medium, design: .serif))
                } else {
                    Text(store.name).font(.system(size: 16, weight: .medium)).lineLimit(1)
                }
                Spacer()
                HStack(spacing: 4) {
                    if store.current != nil {
                        icon(store.isVisible ? "eye" : "eye.slash", store.isVisible ? "잠시 숨기기" : "바탕화면에 보이기") {
                            store.updatePreferences { $0.visible.toggle() }
                        }
                    }
                    icon("macwindow", "eolla 열기") { openWindow(id: "home"); NSApp.activate() }
                    icon("power", "eolla 종료") { NSApp.terminate(nil) }
                }
                .font(.system(size: 14))
                .foregroundStyle(HabitatStyle.secondary)
                .buttonStyle(.plain)
                .padding(4)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 12))
            }
            PetSceneView(modelID: store.modelID, color: store.color, mood: store.mood, reducedMotion: store.reducedMotion, rare: store.current?.isRare ?? false).frame(height: 150)
                .onTapGesture { store.greet() }
                .opacity(store.current != nil && !store.isVisible ? 0.45 : 1)
            if store.current == nil {
                Text("바탕화면에 알을 놓아 보세요").font(.system(size: 12)).foregroundStyle(HabitatStyle.muted).padding(.bottom, 8)
            }
        }.padding(16).frame(width: 248).background { HabitatSurface() }.foregroundStyle(HabitatStyle.ink).preferredColorScheme(.dark)
    }

    private func icon(_ symbol: String, _ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 32, height: 32).contentShape(Rectangle()) }
            .help(label).accessibilityLabel(label)
    }
}

#if DEBUG
struct LabCommand: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View { Button("펫 작업실") { openWindow(id: "pet-lab") } }
}

struct PetLabView: View {
    @State private var model = "baby"
    @State private var color = "grove"
    @State private var mood = PetMood.idle
    @State private var reduced = false
    @State private var rare = false
    var body: some View {
        VStack(spacing: 20) {
            Text("펫 작업실").font(.title2)
            Text("실제 친구의 성장과 저장 데이터에는 영향을 주지 않아요.").font(.caption).foregroundStyle(.secondary)
            PetSceneView(modelID: model, color: color, mood: mood, reducedMotion: reduced, rare: rare).frame(height: 350)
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
