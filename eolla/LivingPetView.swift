import SwiftUI
import SceneKit

// 관리 화면의 펫은 바탕화면의 일시적인 행동을 따라 하지 않는다. 도감과 상점은 멈춘 그림(PetPortrait)을 쓴다.
// 가만히 앉아 숨 쉬고, 깜빡이고, 스스로 둘러보다가 가끔 하품이나 기지개를 한다(PetSceneController의 쉬는 동작).
// 몇 초마다 저절로 폴짝 뛰던 동작은 어색하다는 사용자 의견으로 뺐다. 누를 때만 폴짝 뛰며 반긴다.
// 좌우로 끌면 펫을 3D로 돌려 볼 수 있다(EOLLA-281). 누르기와 끌기는 PetSCNView가 나눈다.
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
    // 입은 치장 아이템과 크기(EOLLA-292). 자리마다 하나씩 여럿이다. 관리 창 무대와 아이템 화면의 미리 보기가 준다.
    var outfits: [PetWornOutfit] = []
    var outfitRoom: CGFloat? = nil
    // 누르면 반기는지. 아이템 화면은 끌어 돌리기만 받고 누르기에는 반응하지 않는다(사용자 요청, 2026-12-05).
    var tappable = true
    // 아이템 화면: 스스로 움직이지 않고 돌린 각도를 그대로 둔다. spinResets가 바뀌면 원래 방향으로 되돌린다(PetSceneView.still).
    var still = false
    var spinResets = 0
    var onRotated: ((Bool) -> Void)? = nil
    // 걷기(1, -1)와 달리기(2, -2, 새는 날기), 그때 달리는 방향(PetSceneView.heading). 보물상자에서 펫이 달려올 때 쓴다.
    var walking = 0
    var heading: CGFloat? = nil
    var onEggTap: () -> Void = {}
    @Environment(\.scenePhase) private var scenePhase
    // 관리 창이 화면에 보이면 다른 앱을 쓰는 동안에도 움직인다(사용자 요청, 2026-12-17). 전에는 앱이 뒤로 가면 그 자세로 멈춰
    // 앱이 굳은 것처럼 보였다(2026-11-17에는 바탕화면 펫과 장면 둘을 그리지 않으려고 멈췄다). 창을 닫았거나 다른 창에 다 가려졌거나
    // 앱을 숨겼으면 멈춘다. 값은 관리 창 맨 바깥(ContentView)이 PetWindowVisibility로 읽어 넣는다.
    @Environment(\.petGlassVisible) private var windowVisible
    @State private var mood: PetMood = .idle
    @State private var celebration = 0
    @State private var cheer: Task<Void, Never>?
    // 연달아 누르면 반응이 점점 작아진다(PetStore.greetLevel과 같다).
    @State private var tappedAt = Date.distantPast
    @State private var greets = 0
    @State private var greetLevel = 0

    private var resting: Bool { paused || scenePhase == .background || !windowVisible }

    var body: some View {
        PetSceneView(modelID: modelID, color: color, mood: mood, reducedMotion: calm,
                     rare: rare, egg: egg, celebration: celebration, walking: walking, fit: fit, paused: resting, greets: greets, greetLevel: greetLevel, displayOnly: true, crisp: crisp,
                     onTap: tappable ? { tap() } : nil, spins: interactive, outfits: outfits, outfitRoom: outfitRoom,
                     still: still, spinResets: spinResets, onRotated: onRotated, heading: heading)
            .allowsHitTesting(interactive)
            // 누르면 반기는 펫이라 손가락 커서를 보인다(사용자 요청, 2026-11-17). 돌리기만 되면 손바닥 커서다.
            .pointerStyle(interactive ? (tappable ? .link : .grabIdle) : nil)
            // VoiceOver와 음성 명령에서는 버튼 하나로 보인다. 이름은 부르는 쪽이 accessibilityLabel로 붙인다.
            // 누르기에 반응하지 않으면 버튼이 아닌 그림으로 둔다.
            .accessibilityElement()
            .modifier(PetTapAccessibility(enabled: interactive && tappable, action: tap))
            .onChange(of: modelID) { cheer?.cancel(); mood = .idle }
            .onDisappear { cheer?.cancel(); mood = .idle }
    }

    private func tap() {
        guard interactive, tappable else { return }
        if modelID == "egg" { onEggTap(); return }
        let now = Date()
        greetLevel = now.timeIntervalSince(tappedAt) < 4 ? min(greetLevel + 1, 2) : 0
        tappedAt = now
        guard greetLevel == 0 else { greets += 1; return }
        celebration += 1
        guard !calm, mood == .idle else { return }
        mood = .happy
        cheer = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            mood = .idle
        }
    }
}

private struct PetTapAccessibility: ViewModifier {
    let enabled: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        if enabled {
            content.accessibilityAddTraits(.isButton).accessibilityAction(.default, action)
        } else {
            content.accessibilityAddTraits(.isImage)
        }
    }
}

// 펫을 한 번만 그려 둔 멈춘 그림. 도감과 상점처럼 모델이 여럿 놓이는 화면은 움직이는 장면 대신 이것을 쓴다(사용자 결정, 2026-11-14).
// 장면 하나를 만들어 화면 밖에서 그리고 바로 버린다. 그림은 모델과 색마다 기억해 다시 열 때는 그리지 않는다.
struct PetPortrait: View {
    let modelID: String
    var color = PetPalette.defaultID
    var rare = false
    // 도감에서 아직 만나지 못한 종의 그림자.
    var silhouette = false
    // 펫이 그림 높이에서 차지하는 비율. nil이면 바탕화면과 같은 기본 구도로 그린다(그림자 칸).
    var fill: CGFloat? = 0.82
    // 칸의 순서. 처음 그릴 때 한 프레임에 몰리지 않게 조금씩 늦춘다.
    var order = 0
    // 그림이 바뀔 때 새 그림이 나올 때까지 앞 그림을 두고 겹쳐 바꾼다(내 펫의 모습 고르기). 상점은 겹친 그림이 잔상처럼 보여(2026-11-18) 끈다.
    var blend = false
    @State private var rendered: (key: String, image: NSImage)?

    // 재생성할 수 있는 그림은 메모리 압박 때 버린다. 비용은 레티나 RGBA 픽셀 기준이다.
    private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        // 상점은 유료 품종 아홉 칸이 세 단계와 털색 서너 가지를 돌려 써서 그림 93장(장당 약 1MiB)이 필요하다.
        // 한도가 32MiB였을 때는 한 바퀴마다 캐시에서 밀려난 그림을 다시 그렸다(출시 전 점검, 2026-11-18). 창을 닫으면 모두 비운다(clearCache).
        cache.totalCostLimit = 112 * 1024 * 1024
        cache.countLimit = 128
        return cache
    }()
    // 그림을 그리는 화면 밖 렌더러. 처음 그릴 때 만들고, 관리 창이 모두 닫히면 버린다(releaseRenderer).
    // 렌더러는 화면 밖 버퍼 같은 Metal 자원을 계속 쥐고 있어서, 하루 종일 켜 두는 동안 쓰지 않을 때는 놓아 준다(출시 전 점검, 2026-11-17).
    private static var renderer: SCNRenderer?
    // 관리 창이 모두 닫히면 부른다. 메뉴 막대로만 사는 동안 그림을 쥐고 있지 않는다.
    static func clearCache() { cache.removeAllObjects() }
    private static let size = CGSize(width: 308, height: 220)

    static func releaseRenderer() { renderer = nil }

    private var key: String { Self.key(modelID, color, rare, silhouette, fill) }
    private static func key(_ modelID: String, _ color: String, _ rare: Bool, _ silhouette: Bool, _ fill: CGFloat?) -> String {
        "\(modelID)|\(color)|\(rare)|\(silhouette)|\(fill ?? 0)"
    }

    var body: some View {
        // blend면 같은 칸에서 그림이 바뀔 때 새 그림이 나올 때까지 앞 그림을 두고, 둘을 겹쳐 바꾼다.
        // 끄면 앞 그림을 바로 지우고 새 그림을 띄운다. 내 펫 카드에서는 그 사이 칸이 비어 깜빡였다(2026-12-01).
        let fresh = rendered?.key == key ? rendered : nil
        let cached = Self.cache.object(forKey: key as NSString).map { (key: key, image: $0) }
        let shown = blend ? (rendered ?? cached) : (fresh ?? cached)
        ZStack {
            if let shown {
                Image(nsImage: shown.image).resizable().interpolation(.high).scaledToFit()
                    .id(blend ? shown.key : "")
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: key) {
            let changing = blend && rendered != nil
            if let cached = Self.cache.object(forKey: key as NSString) {
                withAnimation(changing ? .easeInOut(duration: 0.28) : nil) { rendered = (key, cached) }
                return
            }
            if !blend { rendered = nil }
            // 처음 그릴 때는 칸 순서대로 늦춘다. blend로 바뀔 때는 바로 그린다.
            if !changing {
                try? await Task.sleep(for: .seconds(0.24 + Double(order) * 0.03))
                guard !Task.isCancelled else { return }
            }
            let drawn = Self.draw(modelID: modelID, color: color, rare: rare, silhouette: silhouette, fill: fill)
            withAnimation(changing ? .easeInOut(duration: 0.28) : .easeOut(duration: 0.2)) { rendered = (key, drawn) }
        }
    }

    static func draw(modelID: String, color: String, rare: Bool = false, silhouette: Bool = false, fill: CGFloat? = 0.82) -> NSImage {
        let key = key(modelID, color, rare, silhouette, fill)
        if let ready = cache.object(forKey: key as NSString) { return ready }
        return autoreleasepool {
            let controller = PetSceneController()
            controller.displayOnly = true
            controller.silhouette = silhouette
            controller.update(modelID: modelID, color: color, mood: .idle, reduced: true, rare: rare)
            if let fill {
                controller.fit(aspect: size.width / size.height, fill: fill)
            } else {
                controller.frame(scale: PetSceneController.viewScale(modelID), height: modelID == "egg" ? nil : PetSceneController.viewHeight(modelID))
            }
            let renderer = Self.renderer ?? SCNRenderer(device: nil, options: nil)
            Self.renderer = renderer
            renderer.scene = controller.scene
            renderer.pointOfView = controller.camera
            defer {
                renderer.pointOfView = nil
                renderer.scene = nil
            }
            // 레티나 화면에서도 또렷하게 두 배로 그린다.
            let pixels = renderer.snapshot(atTime: 0, with: CGSize(width: size.width * 2, height: size.height * 2), antialiasingMode: .multisampling4X)
            let drawn = NSImage(size: size)
            pixels.representations.forEach(drawn.addRepresentation)
            cache.setObject(drawn, forKey: key as NSString, cost: Int(size.width * 2) * Int(size.height * 2) * 4)
            return drawn
        }
    }
}

#Preview { LivingPetView(modelID: "baby").frame(width: 320, height: 280) }
