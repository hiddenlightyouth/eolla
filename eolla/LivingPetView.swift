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

#Preview { LivingPetView(modelID: "baby").frame(width: 320, height: 280) }
