import SwiftUI

// 관리 화면과 도감은 바탕화면의 일시적인 행동을 따라 하지 않는다.
struct LivingPetView: View {
    let modelID: String
    var color = PetPalette.defaultID
    var rare = false
    var calm = false
    var egg: EggPhase?
    var paused = false
    var fit: (aspect: CGFloat, fill: CGFloat)?
    var onEggTap: () -> Void = {}
    @Environment(\.scenePhase) private var scenePhase
    @State private var mood: PetMood = .idle
    @State private var celebration = 0

    private var resting: Bool { paused || scenePhase != .active }

    var body: some View {
        PetSceneView(modelID: modelID, color: color, mood: mood, reducedMotion: calm,
                     rare: rare, egg: egg, celebration: celebration, fit: fit, paused: resting)
            .onTapGesture {
                if modelID == "egg" { onEggTap() }
                else { celebration += 1 }
            }
            .task(id: "\(resting)-\(calm)-\(modelID)") {
                mood = .idle
                guard !resting, !calm, modelID != "egg" else { return }
                while !Task.isCancelled {
                    do {
                        try await Task.sleep(for: .seconds(Double.random(in: 4...8)))
                        mood = .happy
                        try await Task.sleep(for: .seconds(1.8))
                        mood = .idle
                    } catch { return }
                }
            }
    }
}

#Preview { LivingPetView(modelID: "baby").frame(width: 320, height: 280) }
