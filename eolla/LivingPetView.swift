import SwiftUI

// 관리 화면과 도감은 바탕화면의 일시적인 행동을 따라 하지 않는다.
// 가만히 앉아 숨 쉬고, 깜빡이고, 스스로 둘러보다가 가끔 하품이나 기지개를 한다(PetSceneController의 쉬는 동작).
// 몇 초마다 저절로 폴짝 뛰던 동작은 어색하다는 사용자 의견으로 뺐다. 누를 때만 폴짝 뛰며 반긴다.
struct LivingPetView: View {
    let modelID: String
    var color = PetPalette.defaultID
    var rare = false
    var calm = false
    var interactive = true
    var egg: EggPhase?
    var paused = false
    // 크게 보이는 관리 화면 무대만 4배 안티앨리어싱으로 그린다. 도감의 작은 칸은 2배다.
    var crisp = false
    var fit: (aspect: CGFloat, fill: CGFloat)?
    var onEggTap: () -> Void = {}
    @Environment(\.scenePhase) private var scenePhase
    @State private var mood: PetMood = .idle
    @State private var celebration = 0
    @State private var cheer: Task<Void, Never>?

    private var resting: Bool { paused || scenePhase != .active }

    var body: some View {
        PetSceneView(modelID: modelID, color: color, mood: mood, reducedMotion: calm,
                     rare: rare, egg: egg, celebration: celebration, fit: fit, paused: resting, displayOnly: true, crisp: crisp)
            .allowsHitTesting(interactive)
            .onTapGesture {
                guard interactive else { return }
                if modelID == "egg" { onEggTap(); return }
                celebration += 1
                guard !calm, mood == .idle else { return }
                mood = .happy
                cheer = Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    mood = .idle
                }
            }
            .onChange(of: modelID) { cheer?.cancel(); mood = .idle }
            .onDisappear { cheer?.cancel(); mood = .idle }
    }
}

// 장면이 여럿인 화면(도감, 상점)에서 칸의 장면을 한꺼번에 만들지 않고 차례로 올린다.
// 화면이 펼쳐지는 0.22초 동안 SceneKit 뷰 열몇 개를 한 번에 만들면 그 전환이 끊겼다(2026-11-14).
// opened는 화면을 연 시각, order는 칸의 순서다. 나중에 스크롤로 나타나는 칸은 기다리지 않는다.
struct PetSceneStage<Content: View>: View {
    let opened: Date
    let order: Int
    @ViewBuilder var content: Content
    @State private var ready = false

    var body: some View {
        ZStack { if ready { content.transition(.opacity) } }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task {
                let wait = opened.addingTimeInterval(0.26 + Double(order) * 0.045).timeIntervalSinceNow
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.25)) { ready = true }
            }
    }
}

#Preview { LivingPetView(modelID: "baby").frame(width: 320, height: 280) }
