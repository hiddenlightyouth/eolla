import SwiftUI
import SceneKit

// 펫 색 아홉 가지. 원본 시안의 여섯 색에 노랑, 갈색, 회색을 더했다. 색이 확실하게 자기주장을 하는 쪽을 골랐다.
// 펫에는 이 색을 그대로 칠하지 않고 PetTint 규칙(원본 시안의 paint)으로 몸, 줄무늬, 배를 같은 색상의 단계로 칠한다.
struct PetPalette {
    static let colors: [(id: String, name: LocalizedStringResource, color: NSColor)] = [
        ("blue", "파랑", hex(0x2E90FA)),
        ("iris", "보라", hex(0x7A5AF8)),
        ("rose", "분홍", hex(0xEE46BC)),
        ("ember", "주황", hex(0xEF6820)),
        ("butter", "노랑", hex(0xF0A70A)),
        ("grove", "초록", hex(0x16B364)),
        ("ocean", "청록", hex(0x0BA5C0)),
        ("cocoa", "갈색", hex(0xA8683F)),
        ("slate", "회색", hex(0x5B6573))
    ]
    static let defaultID = "grove"
    // 이전 버전에서 쓰던 색 이름을 지금 팔레트의 가장 가까운 색으로 읽는다. 모르는 값은 기본색이다.
    static func resolve(_ id: String) -> String {
        let legacy = ["clay": "ember", "sage": "grove", "mint": "ocean", "sky": "blue", "lavender": "iris", "peach": "rose", "apricot": "ember"]
        let known = legacy[id] ?? id
        return colors.contains { $0.id == known } ? known : defaultID
    }
    static func color(_ id: String) -> NSColor { colors.first { $0.id == resolve(id) }?.color ?? colors[0].color }
    static func random() -> String { colors.randomElement()!.id }

    private static func hex(_ value: Int) -> NSColor {
        NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255, blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}

// 팔레트 색 하나에서 부위별 색을 만든다. 어느 색이든 같은 비율이라 한 가족으로 보인다.
struct PetTint {
    let body, stripe, belly, shell, dark, eye, mouth, ground: NSColor

    // tone은 종마다 다른 몸 톤(채도 배율 s, 밝기 더하기 l)이다. 예: 코모도는 채도를 낮추고 조금 어둡게.
    init(_ id: String, tone: [String: Float]? = nil) {
        var (h, s, l) = Self.hsl(PetPalette.color(id))
        s = min(1, s * CGFloat(tone?["s"] ?? 1))
        l += CGFloat(tone?["l"] ?? 0)
        // 몸은 중간 밝기로 눌러 일러스트처럼 차분하게 한다. 원본 시안은 three.js의 톤 보정 덕분에 더 차분했으므로,
        // SceneKit에서 같은 인상이 나도록 채도를 조금 더 덜어 낸다.
        // 노랑은 같은 밝기로 누르면 겨자색처럼 탁해져서 밝게 둔다.
        // 회색(채도가 낮은 색)은 채도를 덜어 내면 색이 빠진 것처럼 보여서 오히려 조금 더하고, 밝기는 다른 색과 같은 중간 밝기로 둔다.
        let yellow = h > 0.1 && h < 0.17 && s > 0.5
        let gray = s < 0.25
        body = Self.color(h, s * 0.72 * (yellow ? 0.8 : gray ? 1.5 : 0.7), yellow ? 0.56 : min(0.54, max(0.44, l - 0.06)))
        stripe = Self.color(h, s * 0.62 * 0.8, 0.7)
        belly = Self.color(h, min(1, s * 0.85) * 0.62, 0.79)
        // 알 껍질은 배보다 조금 진한 같은 색상의 파스텔이다.
        shell = Self.color(h, s * 0.62, 0.8)
        dark = Self.color(h, s * 0.6, 0.3)
        eye = Self.color(h, 0.45, 0.1)
        mouth = Self.color(h, 0.45, 0.14)
        ground = Self.color(h, s * 0.55, 0.32)
    }

    private static func hsl(_ color: NSColor) -> (CGFloat, CGFloat, CGFloat) {
        let c = color.usingColorSpace(.sRGB) ?? color
        let r = c.redComponent, g = c.greenComponent, b = c.blueComponent
        let high = max(r, g, b), low = min(r, g, b)
        let l = (high + low) / 2
        guard high != low else { return (0, 0, l) }
        let d = high - low
        let s = l > 0.5 ? d / (2 - high - low) : d / (high + low)
        let h: CGFloat
        switch high {
        case r: h = ((g - b) / d + (g < b ? 6 : 0)) / 6
        case g: h = ((b - r) / d + 2) / 6
        default: h = ((r - g) / d + 4) / 6
        }
        return (h, s, l)
    }

    private static func color(_ h: CGFloat, _ s: CGFloat, _ l: CGFloat) -> NSColor {
        let s = min(1, max(0, s)), l = min(1, max(0, l))
        let q = l < 0.5 ? l * (1 + s) : l + s - l * s
        let p = 2 * l - q
        func channel(_ t: CGFloat) -> CGFloat {
            let t = t < 0 ? t + 1 : t > 1 ? t - 1 : t
            if t < 1 / 6 { return p + (q - p) * 6 * t }
            if t < 1 / 2 { return q }
            if t < 2 / 3 { return p + (q - p) * (2 / 3 - t) * 6 }
            return p
        }
        return NSColor(srgbRed: channel(h + 1 / 3), green: channel(h), blue: channel(h - 1 / 3), alpha: 1)
    }
}

// 먹이 블록 모델(food-models.json). 펫과 달리 칸마다 고유 색(c, 16진수)을 가진다.
struct FoodModel: Decodable {
    struct Cell: Decodable {
        let p: [Float]
        let s: [Float]
        let c: String
    }
    let id: String
    let cells: [Cell]

    static let all: [FoodModel] = {
        guard let url = Bundle.main.url(forResource: "food-models", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let models = try? JSONDecoder().decode([FoodModel].self, from: data) else { return [] }
        return models
    }()

    // 같은 색 칸을 한 재질로 묶고 노드 하나로 합친다. 조명은 받되 클릭 판정에서는 빠진다(PetEffects.foodMask).
    func node() -> SCNNode {
        let group = SCNNode()
        var materials: [String: SCNMaterial] = [:]
        for cell in cells {
            let material = materials[cell.c] ?? {
                let material = SCNMaterial()
                material.lightingModel = .lambert
                let value = Int(cell.c, radix: 16) ?? 0
                material.diffuse.contents = NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255, blue: CGFloat(value & 0xFF) / 255, alpha: 1)
                return material
            }()
            materials[cell.c] = material
            let box = SCNBox(width: CGFloat(cell.s[0]), height: CGFloat(cell.s[1]), length: CGFloat(cell.s[2]), chamferRadius: 0)
            box.materials = [material]
            let node = SCNNode(geometry: box)
            node.position = SCNVector3(cell.p[0], cell.p[1], cell.p[2])
            group.addChildNode(node)
        }
        let merged = group.flattenedClone()
        merged.categoryBitMask = PetEffects.foodMask
        return merged
    }
}

struct VoxelModel: Decodable {
    struct Cell: Decodable {
        let p: [Float]
        let s: [Float]
        let slot: String
        let part: String
        let r: [Float]?
    }
    let id: String
    let name: String
    let yaw: Float
    let tone: [String: Float]?
    let pivots: [String: [Float]]
    let cells: [Cell]
}

@MainActor
final class PetSceneController {
    static let models: [VoxelModel] = {
        guard let url = Bundle.main.url(forResource: "pet-models", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let models = try? JSONDecoder().decode([VoxelModel].self, from: data) else { return [] }
        return models
    }()
    static func hasModel(_ id: String) -> Bool { models.contains { $0.id == id } }

    // 기본 구도에서 화면 위쪽 끝과 펫 머리 사이의 여백을 화면 높이에 대한 비율로 돌려준다. 말풍선을 머리 가까이에 놓는 데 쓴다.
    static func headroom(modelID: String) -> CGFloat {
        guard let model = models.first(where: { $0.id == modelID }) else { return 0 }
        let hidden: Set<String> = ["crack", "crack2", "peek", "mouth", "eyesClosed"]
        let cells = model.cells.filter { !hidden.contains($0.part) }
        let xs = cells.flatMap { [$0.p[0] - $0.s[0] / 2, $0.p[0] + $0.s[0] / 2] }
        let center = ((xs.min() ?? 0) + (xs.max() ?? 0)) / 2
        var top = -Float.infinity
        for cell in cells {
            for dx in [-0.5, 0.5] as [Float] {
                for dz in [-0.5, 0.5] as [Float] {
                    let x = cell.p[0] + dx * cell.s[0] - center
                    let y = cell.p[1] + cell.s[1] / 2
                    let z = cell.p[2] + dz * cell.s[2]
                    // 장면과 같은 순서로 yaw를 돌린 뒤 앞으로 0.22 기울인다.
                    let depth = -x * sin(model.yaw) + z * cos(model.yaw)
                    top = max(top, y * cos(0.22) - depth * sin(0.22))
                }
            }
        }
        let scale: Float = modelID == "egg" ? 15 : 18
        let cameraY: Float = modelID == "egg" ? 7 : 10
        return CGFloat(min(1, max(0, (cameraY + scale - top) / (2 * scale))))
    }

    let scene = SCNScene()
    let camera = SCNNode()
    private let turn = SCNNode()
    private var body = SCNNode()
    private var parts: [String: SCNNode] = [:]
    private var materials: [String: SCNMaterial] = [:]
    private var basePositions: [String: SCNVector3] = [:]
    let effects = PetEffects()
    private var key = ""
    private var previousMood: PetMood?
    private var previousReduced: Bool?
    private var previousEgg: EggPhase?
    private var palette = ""
    private var ground = SCNNode()
    private var glow = SCNNode()
    // 부화 연출을 마치고 아기로 바뀌는 순간에만 등장 연출을 한 번 보여 준다.
    private var arriving = false
    private var paint: (color: String, rare: Bool) = (PetPalette.defaultID, false)
    // 도감에서 아직 만나지 못한 종을 그림자처럼 한 색으로 그린다.
    var silhouette = false
    // 먹이 연출. 진행 중인 먹이 번호와 음식 노드, 걸어간 거리(장면 단위)를 둔다.
    private var mealID: Int?
    private var mealTask: Task<Void, Never>?
    private var food: SCNNode?
    // 바탕화면처럼 창이 따라 움직이는 곳에서만 먹이를 향해 걸어간다. 관리 창과 메뉴 막대에서는 제자리에서 먹는다.
    var roams = false
    // 먹이 연출이 끝나거나 취소될 때 부른다. 걸어간 거리(장면 단위, 오른쪽이 +)를 넘겨 바탕화면 창이 그만큼 따라 옮긴다.
    var onMealEnd: ((Int, CGFloat) -> Void)?

    init() {
        scene.background.contents = NSColor.clear
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = 17
        camera.position = SCNVector3(0, 10, 80)
        scene.rootNode.addChildNode(camera)
        // 원본 시안의 조명: 위에서 오는 흰 하늘빛, 앞 위에서 비추는 주광, 왼쪽의 채움 빛, 아래에서 받는 그늘빛.
        // 그늘빛은 회색 대신 몸과 같은 색상의 진한 톤이다(update에서 칠한다). 그늘이 회색이면 칙칙해 보인다.
        addLight(.ambient, intensity: 250)
        addLight(.directional, intensity: 1380, from: SCNVector3(0.35, 1, 0.8))
        addLight(.directional, intensity: 480, from: SCNVector3(-0.8, 0.3, 0.6))
        ground = addLight(.directional, intensity: 520, from: SCNVector3(0, -1, 0.3))
        // 부화처럼 몸이 잠깐 환해지는 순간에 쓴다. 평소에는 꺼져 있다.
        glow = addLight(.ambient, intensity: 0)
        glow.light?.color = Self.glowColor
        turn.eulerAngles.x = 0.22
        scene.rootNode.addChildNode(turn)
        scene.rootNode.addChildNode(effects.root)
    }

    @discardableResult
    private func addLight(_ type: SCNLight.LightType, intensity: CGFloat, from direction: SCNVector3? = nil) -> SCNNode {
        let node = SCNNode()
        node.light = SCNLight()
        node.light?.type = type
        node.light?.intensity = intensity
        node.light?.color = NSColor.white
        // 효과(반짝임)는 조명 없이 제 색으로 그리므로 펫과 먹이만 비춘다.
        node.light?.categoryBitMask = PetEffects.petMask | PetEffects.foodMask
        if let direction {
            node.position = direction
            node.look(at: SCNVector3Zero)
        }
        scene.rootNode.addChildNode(node)
        return node
    }

    // 화면에 담는 범위. 알에서 아기로 바뀔 때는 갑자기 바뀌지 않고 천천히 물러난다.
    // height를 주지 않으면 지금 높이를 그대로 둔다.
    func frame(scale: CGFloat, height: CGFloat? = nil, animated: Bool = false) {
        let height = height ?? camera.position.y
        guard let lens = camera.camera, lens.orthographicScale != scale || camera.position.y != height else { return }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = animated ? 0.45 : 0
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        lens.orthographicScale = scale
        camera.position.y = height
        SCNTransaction.commit()
    }

    // 펫이 화면 높이의 fill만큼 차지하도록 카메라를 맞춘다. 단계마다 fill을 키워 숫자 없이 크기만으로 자란 게 보이게 한다.
    // aspect는 화면의 가로 대 세로 비율이다. 넓은 자세(걷기, 잠)도 가로 85% 안에 들어온다.
    func fit(aspect: CGFloat, fill: CGFloat) {
        let bounds = worldBounds()
        let height = bounds.maxY - bounds.minY, width = bounds.maxX - bounds.minX
        guard height > 0 else { return }
        let scale = max(height / 2 / fill, width / 2 / 0.85 / aspect, 6)
        frame(scale: scale, height: (bounds.minY + bounds.maxY) / 2 + scale * 0.06)
        camera.position.x = (bounds.minX + bounds.maxX) / 2
    }

    // 지금 모델의 가로 가운데, 아래에서 위로 fraction만큼 올라간 곳의 장면 좌표. 효과를 띄울 자리를 잡는다.
    private func anchor(_ fraction: CGFloat) -> SCNVector3 {
        let bounds = worldBounds()
        return SCNVector3((bounds.minX + bounds.maxX) / 2, bounds.minY + (bounds.maxY - bounds.minY) * fraction, bounds.maxZ)
    }

    // 값이 바뀌면 둘레로 반짝임이 퍼진다. 처음 값은 기준으로만 기억한다(화면을 열자마자 터지지 않게).
    private var celebrated: Int?
    func celebrate(_ count: Int, reduced: Bool) {
        defer { celebrated = count }
        guard let celebrated, celebrated != count, !reduced else { return }
        burstAround()
    }

    // 몸 둘레에서 바깥으로 퍼지는 반짝임. 얼굴을 가리지 않는다. 축하와 아기 등장에 같이 쓴다.
    private func burstAround() {
        effects.burst(at: anchor(0.5), count: 14, distance: 4...8, size: 1.1, inset: halfWidth + 1)
    }

    private var halfWidth: Float {
        let bounds = worldBounds()
        return Float(bounds.maxX - bounds.minX) / 2
    }

    func update(modelID: String, color: String, mood: PetMood, reduced: Bool, rare: Bool = false, egg: EggPhase? = nil, walking: Int = 0, meal: PetMeal? = nil) {
        paint = (color, rare)
        if meal?.id != mealID {
            if let meal { startMeal(meal, modelID: modelID, reduced: reduced) } else { endMeal() }
        }
        // 먹는 동안은 먹이 연출이 모델과 동작을 정한다.
        guard mealID == nil else { applyPaint(); return }
        // 푹 잘 때는 잠 자세, 걷는 동안은 걷기 자세 모델로 바꾼다. 그 자세가 없는 모델(알)은 그대로 둔다.
        let shown = mood == .asleep && Self.hasModel(modelID + "-sleep") ? modelID + "-sleep"
            : walking != 0 && mood == .idle && Self.hasModel(modelID + "-walk") ? modelID + "-walk" : modelID
        if key != shown {
            arriving = key == "egg" && previousEgg == .hatching
            rebuild(shown)
            key = shown
            previousMood = nil
            palette = ""
        }
        applyPaint()
        // 걷기 모델은 오른쪽을 보고 만들어져 있다. 왼쪽으로 걸을 때는 반대로 돌린다.
        if shown.hasSuffix("-walk"), let model = Self.models.first(where: { $0.id == shown }) {
            turn.eulerAngles.y = CGFloat(walking < 0 ? -model.yaw : model.yaw)
        }
        let eggPhase = modelID == "egg" ? (egg ?? .calm) : nil
        guard previousMood != mood || previousReduced != reduced || previousEgg != eggPhase || arriving else { return }
        previousMood = mood
        previousReduced = reduced
        previousEgg = eggPhase
        animate(mood, reduced: reduced)
        if let eggPhase { animateEgg(eggPhase, mood: mood, reduced: reduced) }
        if arriving { arrive(reduced: reduced); arriving = false }
    }

    // 지금 모델을 팔레트 색으로 칠한다. 색이나 모델이 바뀌었을 때만 다시 칠한다.
    private func applyPaint() {
        let (color, rare) = paint
        if silhouette {
            guard palette != "silhouette" else { return }
            for material in materials.values {
                material.lightingModel = .constant
                material.diffuse.contents = Self.silhouetteColor
                material.emission.contents = NSColor.black
            }
            palette = "silhouette"
            return
        }
        if palette != color + String(rare) {
            let tint = PetTint(color, tone: Self.models.first { $0.id == key }?.tone)
            let stripe = rare ? NSColor(srgbRed: 0.93, green: 0.76, blue: 0.39, alpha: 1) : tint.stripe
            for (slot, material) in materials {
                let diffuse: NSColor
                switch slot {
                case "belly": diffuse = key == "egg" ? tint.shell : tint.belly
                case "stripe": diffuse = stripe
                case "eye": diffuse = tint.eye
                case "mouth": diffuse = tint.mouth
                case "shine": diffuse = .white
                // 볼과 혀는 펫 색과 상관없는 고정 색이다.
                case "cheek": diffuse = NSColor(srgbRed: 0.96, green: 0.62, blue: 0.67, alpha: 1)
                case "tongue": diffuse = NSColor(srgbRed: 0.9, green: 0.36, blue: 0.45, alpha: 1)
                case "dark": diffuse = tint.dark
                default: diffuse = tint.body
                }
                material.diffuse.contents = diffuse
                // 배와 줄무늬는 정면을 보는 면이 많아 빛을 덜 받아 탁해지므로, 자기 색으로 은은하게 밝힌다. 하이라이트는 늘 흰색이다.
                let lift: CGFloat = slot == "belly" ? 0.16 : slot == "stripe" ? 0.12 : slot == "shine" ? 1 : 0
                material.emission.contents = lift > 0 ? diffuse.blended(withFraction: 1 - lift, of: .black) : NSColor.black
            }
            ground.light?.color = tint.ground
            palette = color + String(rare)
        }
    }

    private func rebuild(_ id: String) {
        effects.clear()
        if arriving {
            // 열린 알 껍질은 바로 지우지 않고 오므라들며 사라지게 둔다. 새 모델의 방향에 끌려 돌지 않도록 장면 기준으로 옮긴다.
            let shell = body
            let world = shell.worldTransform
            shell.removeFromParentNode()
            shell.transform = world
            shell.enumerateHierarchy { node, _ in node.categoryBitMask = PetEffects.effectMask }
            scene.rootNode.addChildNode(shell)
            // 반투명하게 겹치면 블록 안쪽 면이 비쳐 지저분하므로, 투명도 대신 빠르게 오므라들고 반짝임이 그 순간을 가린다.
            let shrink = SCNAction.scale(to: 0.01, duration: 0.16)
            shrink.timingMode = .easeIn
            shell.runAction(.sequence([shrink, .removeFromParentNode()]))
        } else {
            body.removeFromParentNode()
        }
        body = SCNNode()
        turn.addChildNode(body)
        parts.removeAll()
        materials.removeAll()
        guard let model = Self.models.first(where: { $0.id == id }) else { return }
        turn.eulerAngles.y = CGFloat(model.yaw)
        for slot in ["body", "belly", "stripe", "dark", "eye", "shine", "mouth", "cheek", "tongue"] {
            let material = SCNMaterial()
            material.lightingModel = .lambert
            materials[slot] = material
        }
        // 같은 부위의 블록을 합쳐 렌더링 호출을 줄이고 관절 축은 보존한다.
        for (part, cells) in Dictionary(grouping: model.cells, by: \.part) {
            let pivot = model.pivots[part] ?? [0, 0, 0]
            let group = SCNNode()
            for cell in cells {
                let box = SCNBox(width: CGFloat(cell.s[0]), height: CGFloat(cell.s[1]), length: CGFloat(cell.s[2]), chamferRadius: 0)
                box.materials = [materials[cell.slot]!]
                let node = SCNNode(geometry: box)
                node.position = SCNVector3(cell.p[0] - pivot[0], cell.p[1] - pivot[1], cell.p[2] - pivot[2])
                if let r = cell.r { node.eulerAngles = SCNVector3(r[0], r[1], r[2]) }
                group.addChildNode(node)
            }
            let merged = group.flattenedClone()
            merged.name = part
            merged.position = SCNVector3(pivot[0], pivot[1], pivot[2])
            parts[part] = merged
            body.addChildNode(merged)
        }
        // 장식 부위는 머리를 부모로 삼아 고개를 움직일 때 함께 따라간다.
        for name in ["frill", "dewlap", "beard", "mouth", "eyesClosed", "cheek", "tongue"] {
            if let node = parts[name], let head = parts["head"] {
                let position = node.position
                node.removeFromParentNode()
                node.position = SCNVector3(position.x - head.position.x, position.y - head.position.y, position.z - head.position.z)
                head.addChildNode(node)
            }
        }
        for name in ["crack", "crack2", "peek", "mouth", "eyesClosed", "tongue"] { parts[name]?.isHidden = true }
        basePositions = parts.mapValues(\.position)
        let bounds = body.boundingBox
        body.position.x = -(bounds.min.x + bounds.max.x) / 2
        frame(scale: id == "egg" ? 15 : 18, height: id == "egg" ? 7 : 10, animated: arriving)
    }

    private func animate(_ mood: PetMood, reduced: Bool) {
        resetPose()
        if mood == .sleepy { parts["head"]?.eulerAngles.x = 0.22; body.scale.y = 0.92 }
        // 졸거나 잘 때는 눈을 감고, 깨어 있을 때는 몇 초마다 깜빡인다(눈꺼풀이 0.12초 덮였다 사라진다).
        let resting = mood == .sleepy || mood == .asleep
        parts["eyesClosed"]?.isHidden = !resting
        if !reduced, !resting { blink() }
        if mood == .held { body.eulerAngles.z = 0.16; parts["armL"]?.eulerAngles.z = -0.8; parts["armR"]?.eulerAngles.z = 0.8 }
        // 바깥 날씨: 비와 눈은 펫 둘레에 내리고(알도), 비가 오면 고개를 살짝 숙인다. 움직임 줄이기에서는 효과를 띄우지 않는다.
        if mood == .rainy { parts["head"]?.eulerAngles.x = 0.1 }
        guard !reduced else { return }
        if mood == .rainy || mood == .snowy {
            let bounds = worldBounds()
            effects.weather(mood == .rainy ? .rain : .snow, centerX: (bounds.minX + bounds.maxX) / 2, floor: bounds.minY,
                            top: bounds.maxY + 6, halfWidth: (bounds.maxX - bounds.minX) / 2 + 4, z: bounds.maxZ + 2)
        }
        if mood == .happy {
            let up = SCNAction.moveBy(x: 0, y: 1.2, z: 0, duration: 0.18)
            up.timingMode = .easeOut
            body.runAction(.sequence([up, up.reversed(), up, up.reversed()]))
            parts["head"]?.runAction(.sequence([.rotateBy(x: 0, y: 0, z: 0.22, duration: 0.3), .wait(duration: 0.6), .rotateTo(x: 0, y: 0, z: 0, duration: 0.3)]))
            if key.contains("frilled") { parts["frill"]?.runAction(.sequence([.scale(to: 1.15, duration: 0.2), .wait(duration: 0.8), .scale(to: 0.85, duration: 0.4)])) }
        } else if key.hasSuffix("-walk"), mood != .held {
            walkCycle()
        } else if key != "egg", mood != .held {
            // 숨쉬기: 더우면 빠르게, 푹 잘 때는 느리고 깊게.
            let pace: TimeInterval = mood == .warm ? 0.5 : mood == .asleep ? 2.6 : 1.8
            let breathe = SCNAction.scale(to: mood == .warm ? 1.025 : mood == .asleep ? 1.02 : 1.012, duration: pace)
            breathe.timingMode = .easeInEaseOut
            body.runAction(.repeatForever(.sequence([breathe, .scale(to: 1, duration: pace)])))
            if mood == .snowy {
                // 눈: 신나서 가끔 폴짝 뛴다.
                let up = SCNAction.moveBy(x: 0, y: 1, z: 0, duration: 0.16)
                up.timingMode = .easeOut
                body.runAction(.repeatForever(.sequence([.wait(duration: 3.2, withRange: 2), up, up.reversed()])), forKey: "hop")
            }
            if mood == .shy {
                // 낯선 곳: 몸을 조금 웅크리고 고개를 좌우로 빠르게 두리번거린다.
                body.scale.y = 0.95
                parts["head"]?.runAction(.repeatForever(.sequence([.rotateTo(x: 0, y: 0.32, z: 0, duration: 0.25), .wait(duration: 0.6), .rotateTo(x: 0, y: -0.32, z: 0, duration: 0.3), .wait(duration: 0.5), .rotateTo(x: 0, y: 0, z: 0, duration: 0.2), .wait(duration: 1.6, withRange: 1.2)])))
                parts["tail"]?.runAction(.repeatForever(.sequence([.rotateTo(x: 0, y: 0.1, z: 0, duration: 0.5), .rotateTo(x: 0, y: -0.1, z: 0, duration: 0.5)])))
            }
            if mood == .cold {
                // 추움: 몇 초마다 몸을 덜덜 떤다.
                let shake = SCNAction.sequence([.rotateTo(x: 0, y: 0, z: 0.035, duration: 0.05), .rotateTo(x: 0, y: 0, z: -0.035, duration: 0.05)])
                body.runAction(.repeatForever(.sequence([.repeat(shake, count: 6), .rotateTo(x: 0, y: 0, z: 0, duration: 0.05), .wait(duration: 1.8, withRange: 1)])), forKey: "shiver")
            }
            if mood == .idle, key != "egg" { idleMoments() }
            if mood == .idle {
                parts["head"]?.runAction(.repeatForever(.sequence([.wait(duration: 5), .rotateTo(x: 0, y: 0.16, z: 0.06, duration: 0.8), .wait(duration: 2), .rotateTo(x: 0, y: -0.12, z: 0, duration: 1), .wait(duration: 3), .rotateTo(x: 0, y: 0, z: 0, duration: 0.8)])))
                parts["tail"]?.runAction(.repeatForever(.sequence([.rotateTo(x: 0, y: 0.05, z: 0, duration: 2), .rotateTo(x: 0, y: -0.05, z: 0, duration: 2)])))
            }
        }
    }

    // 모든 동작을 멈추고 부위를 기본 자세로 돌린다. 눈은 뜬 상태다.
    private func resetPose() {
        body.removeAllActions()
        body.eulerAngles = SCNVector3Zero
        body.scale = SCNVector3(1, 1, 1)
        body.removeAllAnimations()
        for (name, node) in parts {
            node.removeAllActions()
            node.removeAllAnimations()
            node.eulerAngles = SCNVector3Zero
            node.scale = SCNVector3(1, 1, 1)
            if let base = basePositions[name] { node.position = base }
        }
        glow.light?.removeAllAnimations()
        effects.stopTwinkle()
        effects.stopWeather()
        parts["frill"]?.scale = SCNVector3(0.85, 0.85, 1)
        parts["frill"]?.eulerAngles.x = -0.35
        parts["eyesClosed"]?.isHidden = true
    }

    // 쉬는 동안의 작은 동작 셋(하품, 혀 날름, 기지개). 40에서 90초마다 하나씩, 같은 동작이 이어지지 않는 순서로 돈다.
    // 말풍선 없이 동작만으로 살아 있음을 보인다. 부위 이름(머리, 몸, 팔, 혀, 눈꺼풀)만 쓰므로 모든 종족이 같이 쓴다.
    private func idleMoments() {
        guard let head = parts["head"] else { return }
        let lids = parts["eyesClosed"], tongue = parts["tongue"]
        let yawn = SCNAction.run { _ in
            DispatchQueue.main.async {
                lids?.isHidden = false
                head.runAction(.sequence([.rotateBy(x: -0.22, y: 0, z: 0, duration: 0.4), .wait(duration: 0.7), .rotateBy(x: 0.22, y: 0, z: 0, duration: 0.4)]))
                lids?.runAction(.sequence([.wait(duration: 1.4), .hide()]))
            }
        }
        let flick = SCNAction.run { _ in
            DispatchQueue.main.async {
                guard let tongue else { return }
                let out = SCNAction.sequence([.unhide(), .scale(to: 1, duration: 0.08), .wait(duration: 0.08), .scale(to: 0.1, duration: 0.08), .hide()])
                tongue.scale = SCNVector3(1, 1, 0.1)
                tongue.runAction(.sequence([out, .wait(duration: 0.12), out]))
            }
        }
        let stretch = SCNAction.run { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                let up = SCNAction.scale(to: 1.05, duration: 0.45)
                up.timingMode = .easeInEaseOut
                self.body.runAction(.sequence([up, .wait(duration: 0.4), .scale(to: 1, duration: 0.4)]), forKey: "stretch")
                self.parts["armL"]?.runAction(.sequence([.rotateBy(x: 0, y: 0, z: -0.45, duration: 0.45), .wait(duration: 0.4), .rotateBy(x: 0, y: 0, z: 0.45, duration: 0.4)]))
                self.parts["armR"]?.runAction(.sequence([.rotateBy(x: 0, y: 0, z: 0.45, duration: 0.45), .wait(duration: 0.4), .rotateBy(x: 0, y: 0, z: -0.45, duration: 0.4)]))
            }
        }
        let order = [[yawn, flick, stretch], [flick, stretch, yawn], [stretch, yawn, flick]].randomElement()!
        let steps = order.map { SCNAction.sequence([.wait(duration: 65, withRange: 50), $0]) }
        body.runAction(.repeatForever(.sequence(steps)), forKey: "moments")
    }

    private func blink() {
        guard let lids = parts["eyesClosed"] else { return }
        let blink = SCNAction.sequence([.unhide(), .wait(duration: 0.12), .hide()])
        lids.runAction(.repeatForever(.sequence([.wait(duration: 3.6, withRange: 3.2), blink])))
    }

    static let glowColor = NSColor(srgbRed: 1, green: 0.96, blue: 0.84, alpha: 1)
    // 도감에서 아직 만나지 못한 종의 그림자 색. 관리 창의 어두운 바탕보다 한 단계 밝다.
    static let silhouetteColor = NSColor(white: 0.24, alpha: 1)

    // 모델을 바꾸고 지금 색으로 칠한다.
    private func show(_ id: String) {
        guard key != id else { return }
        rebuild(id)
        key = id
        palette = ""
        previousMood = nil
        applyPaint()
    }

    // 보이는 부위 블록의 장면 기준 범위(화면의 왼쪽, 오른쪽, 아래, 위 끝)와 바닥 가운데 점.
    // 모델을 막 바꾼 직전에는 SCNNode.boundingBox가 아직 0이라 부위마다 도형의 상자를 직접 모은다.
    private func worldBounds() -> (minX: CGFloat, maxX: CGFloat, minY: CGFloat, maxY: CGFloat, maxZ: CGFloat, floor: SCNVector3) {
        var points: [SCNVector3] = []
        for node in parts.values where !node.isHidden {
            guard let (low, high) = node.geometry?.boundingBox else { continue }
            for x in [low.x, high.x] { for y in [low.y, high.y] { for z in [low.z, high.z] { points.append(node.convertPosition(SCNVector3(x, y, z), to: nil)) } } }
        }
        let xs = points.map(\.x), ys = points.map(\.y), zs = points.map(\.z)
        let floor = SCNVector3(((xs.min() ?? 0) + (xs.max() ?? 0)) / 2, ys.min() ?? 0, ((zs.min() ?? 0) + (zs.max() ?? 0)) / 2)
        return (xs.min() ?? 0, xs.max() ?? 0, ys.min() ?? 0, ys.max() ?? 0, zs.max() ?? 0, floor)
    }

    // 먹이 연출: 음식이 펫 옆에 떨어지고, 펫이 걸어가 먹고, 반응한다. 모두 4초 안팎이다.
    // 부위 이름(머리, 몸, 꼬리, 눈꺼풀)만 쓰므로 모든 종족이 같이 쓴다. 걷기 자세가 없거나 움직임 줄이기면 걷지 않는다.
    private func startMeal(_ meal: PetMeal, modelID: String, reduced: Bool) {
        endMeal()
        guard modelID != "egg", let item = PetFood.find(meal.food), let model = FoodModel.all.first(where: { $0.id == item.model }) else {
            onMealEnd?(meal.id, 0)
            return
        }
        mealID = meal.id
        let side: CGFloat = meal.side < 0 ? -1 : 1
        show(modelID)
        // 음식 크기는 펫 키에 맞춘다. 성체 기준 1.35배(머리 절반 정도), 아기는 그 절반 남짓.
        let sitting = worldBounds()
        let k = 1.35 * min(1, max(0.55, (sitting.maxY - sitting.minY) / 20))
        let walkID = modelID + "-walk"
        let walks = roams && !reduced && Self.hasModel(walkID)
        if walks, let walkModel = Self.models.first(where: { $0.id == walkID }) {
            show(walkID)
            turn.eulerAngles.y = CGFloat(Float(side) * walkModel.yaw)
        }
        resetPose()
        if !reduced { blink() }
        let distance: CGFloat = walks ? 3 : 0
        let bounds = worldBounds()
        let front = side > 0 ? bounds.maxX : bounds.minX
        let node = SCNNode()
        node.addChildNode(model.node())
        node.scale = SCNVector3(k, k, k)
        node.eulerAngles = SCNVector3(0.22, side > 0 ? -0.5 : 0.5, 0)
        node.position = SCNVector3(front + side * (distance + 2.6 * k), bounds.floor.y, bounds.floor.z + 2)
        scene.rootNode.addChildNode(node)
        food = node
        if !reduced {
            node.position.y += 7
            let fall = SCNAction.moveBy(x: 0, y: -7, z: 0, duration: 0.28)
            fall.timingMode = .easeIn
            let hop = SCNAction.moveBy(x: 0, y: 0.8, z: 0, duration: 0.1)
            hop.timingMode = .easeOut
            node.runAction(.sequence([fall, hop, hop.reversed()]))
        }
        let drink = item.kind == .drink
        mealTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let pause = { (seconds: Double) in await self.mealContinues(after: seconds, id: meal.id) }
            guard await pause(reduced ? 0.3 : 0.5) else { return }
            if walks {
                self.walkCycle()
                self.play(self.turn, .moveBy(x: side * distance, y: 0, z: 0, duration: 0.7))
                guard await pause(0.7) else { return }
                self.resetPose()
                self.blink()
            }
            if reduced {
                // 움직임 줄이기: 눈을 감았다 뜨는 것만으로 먹은 것을 알린다.
                self.parts["eyesClosed"]?.isHidden = meal.reaction == .full
                guard await pause(0.8) else { return }
                self.endMeal()
                return
            }
            let head = self.parts["head"]
            if meal.reaction == .full {
                // 배부름: 음식 냄새를 한 번 맡고 고개를 돌린다(또는 배가 볼록). 음식은 먹지 않고 사라진다.
                self.play(head, .sequence([.rotateTo(x: 0.2, y: 0, z: 0, duration: 0.2), .rotateTo(x: 0, y: 0, z: 0, duration: 0.2)]))
                guard await pause(0.45) else { return }
                if meal.variant == 0 {
                    self.play(head, .sequence([.rotateTo(x: -0.05, y: 0.7, z: 0, duration: 0.25), .wait(duration: 0.8), .rotateTo(x: 0, y: 0, z: 0, duration: 0.3)]))
                } else {
                    let puff = SCNAction.scale(to: 1.07, duration: 0.18)
                    puff.timingMode = .easeOut
                    self.play(self.body, .sequence([puff, .scale(to: 1, duration: 0.18), puff, .scale(to: 1, duration: 0.25)]))
                }
                self.parts["eyesClosed"]?.isHidden = false
                self.play(node, .sequence([.wait(duration: 0.5), .scale(to: 0.01, duration: 0.35), .removeFromParentNode()]))
                guard await pause(1.4) else { return }
                self.endMeal()
                return
            }
            // 먹기: 간식은 크게 두 입, 물은 작게 세 번 할짝인다. 한 입마다 음식이 줄어든다.
            let bites = drink ? 3 : 2
            let dip: CGFloat = drink ? 0.3 : 0.42
            let pace = drink ? 0.13 : 0.2
            for bite in 0..<bites {
                self.play(head, .sequence([.rotateTo(x: dip, y: 0, z: 0, duration: pace), .rotateTo(x: 0, y: 0, z: 0, duration: pace)]))
                guard await pause(pace * 2 + 0.06) else { return }
                if !drink { self.play(node, .scale(to: k * (bite == 0 ? 0.62 : 0.01), duration: 0.12)) }
            }
            self.play(node, .sequence([.scale(to: 0.01, duration: drink ? 0.3 : 0.1), .removeFromParentNode()]))
            self.food = nil
            guard await pause(0.15) else { return }
            switch (meal.reaction, meal.variant) {
            case (.favorite, 0):
                // 좋아하는 음식: 폴짝 두 번 뛰고 반짝임이 퍼진다.
                let up = SCNAction.moveBy(x: 0, y: 1.3, z: 0, duration: 0.17)
                up.timingMode = .easeOut
                self.play(self.body, .sequence([up, up.reversed(), up, up.reversed()]))
                self.burstAround()
            case (.favorite, _):
                // 좋아하는 음식: 꼬리를 크게 흔들며 반짝임이 맴돈다.
                self.play(self.parts["tail"], .repeat(.sequence([.rotateTo(x: 0, y: 0.45, z: 0, duration: 0.14), .rotateTo(x: 0, y: -0.45, z: 0, duration: 0.14)]), count: 3))
                self.parts["eyesClosed"]?.isHidden = false
                self.effects.twinkle(around: self.anchor(0.6), radius: self.halfWidth + 1.5, count: 7, size: 0.9)
            case (_, 0):
                // 보통: 눈을 감고 맛있다는 듯 고개를 두 번 끄덕인다.
                self.parts["eyesClosed"]?.isHidden = false
                self.play(head, .sequence([.rotateTo(x: 0.16, y: 0, z: 0, duration: 0.2), .rotateTo(x: 0, y: 0, z: 0, duration: 0.2), .rotateTo(x: 0.16, y: 0, z: 0, duration: 0.2), .rotateTo(x: 0, y: 0, z: 0, duration: 0.2)]))
            default:
                // 보통: 고개를 갸웃하며 음미한다.
                self.parts["eyesClosed"]?.isHidden = false
                self.play(head, .sequence([.rotateTo(x: 0, y: 0, z: 0.24, duration: 0.25), .wait(duration: 0.5), .rotateTo(x: 0, y: 0, z: 0, duration: 0.25)]))
            }
            guard await pause(1.1) else { return }
            self.endMeal()
        }
    }

    // 비동기 문맥에서 SCNNode.runAction의 async 버전이 골라지지 않게 감싼다(끝날 때까지 기다리지 않는다).
    private func play(_ node: SCNNode?, _ action: SCNAction) { node?.runAction(action) }

    // 기다린 뒤에도 같은 먹이가 진행 중인지. 취소되거나 끌어서 끝났으면 멈춘다.
    private func mealContinues(after seconds: Double, id: Int) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled && mealID == id
    }

    // 먹이 연출을 끝내거나 취소한다. 걸어간 만큼을 바탕화면 창에 넘기고 앉은 모습으로 돌아간다.
    private func endMeal() {
        mealTask?.cancel()
        mealTask = nil
        food?.removeFromParentNode()
        food = nil
        guard let id = mealID else { return }
        mealID = nil
        let shift = CGFloat(turn.position.x)
        turn.removeAllActions()
        turn.position.x = 0
        if key.hasSuffix("-walk") { show(String(key.dropLast("-walk".count))) }
        resetPose()
        previousMood = nil
        onMealEnd?(id, shift)
    }

    // 걷기 자세의 걸음. 대각선 다리끼리 짝을 지어 번갈아 앞뒤로 흔들고(앞 왼발과 뒤 오른발, 앞 오른발과 뒤 왼발),
    // 몸은 걸음마다 살짝 들썩이고 꼬리는 좌우로 흔들린다. 부위 이름만 쓰므로 다리 넷이 있는 모든 종족이 같이 쓴다.
    private func walkCycle() {
        let step: TimeInterval = 0.22
        func swing(_ forward: Bool) -> SCNAction {
            let angle: CGFloat = forward ? 0.42 : -0.42
            let go = SCNAction.rotateTo(x: angle, y: 0, z: 0, duration: step)
            let back = SCNAction.rotateTo(x: -angle, y: 0, z: 0, duration: step)
            go.timingMode = .easeInEaseOut
            back.timingMode = .easeInEaseOut
            return .repeatForever(.sequence([go, back]))
        }
        for name in ["legFL", "legBR"] { parts[name]?.runAction(swing(true)) }
        for name in ["legFR", "legBL"] { parts[name]?.runAction(swing(false)) }
        let bob = SCNAction.sequence([.moveBy(x: 0, y: 0.35, z: 0, duration: step / 2), .moveBy(x: 0, y: -0.35, z: 0, duration: step / 2)])
        body.runAction(.repeatForever(bob))
        parts["tail"]?.runAction(.repeatForever(.sequence([.rotateTo(x: 0, y: 0.18, z: 0, duration: step * 2), .rotateTo(x: 0, y: -0.18, z: 0, duration: step * 2)])))
        parts["head"]?.runAction(.repeatForever(.sequence([.rotateTo(x: 0.04, y: 0, z: 0, duration: step), .rotateTo(x: -0.04, y: 0, z: 0, duration: step)])))
    }

    // 금은 시간이 지날수록 늘고, 흔들림은 점점 잦고 커진다. 30분부터는 짧게 움찔움찔하며 기다린다.
    private func animateEgg(_ phase: EggPhase, mood: PetMood, reduced: Bool) {
        let order: [EggPhase] = [.calm, .cracked, .cracking, .ready, .hatching]
        let step = order.firstIndex(of: phase) ?? 0
        parts["crack"]?.isHidden = step < 1
        parts["crack2"]?.isHidden = step < 2
        parts["peek"]?.isHidden = phase != .hatching
        if phase == .hatching { hatch(reduced: reduced); return }
        // 누르기 전에 인사하면 기존처럼 폴짝 뛴다. 그동안 흔들림은 쉰다.
        guard !reduced, mood != .happy, mood != .held else { return }
        switch phase {
        case .ready:
            let twitch = SCNAction.sequence([
                .rotateTo(x: 0, y: 0, z: 0.07, duration: 0.05), .rotateTo(x: 0, y: 0, z: -0.07, duration: 0.07),
                .rotateTo(x: 0, y: 0, z: 0.05, duration: 0.06), .rotateTo(x: 0, y: 0, z: 0, duration: 0.06)
            ])
            let squash = SCNAction.sequence([.scale(to: 0.96, duration: 0.08), .scale(to: 1, duration: 0.14)])
            body.runAction(.repeatForever(.sequence([.wait(duration: 0.9, withRange: 0.6), .group([twitch, squash]), .wait(duration: 0.15), twitch])))
            // 알 둘레에서 작은 빛이 번갈아 깜빡이며 곧 무언가 나온다고 알린다.
            effects.twinkle(around: anchor(0.55), radius: halfWidth + 1.6, size: 1.05)
        default:
            let wait: TimeInterval = phase == .calm ? 5 : phase == .cracked ? 3.2 : 1.8
            let angle: CGFloat = phase == .calm ? 0.06 : phase == .cracked ? 0.08 : 0.1
            body.runAction(.repeatForever(.sequence([.wait(duration: wait, withRange: wait * 0.4), .rotateBy(x: 0, y: 0, z: angle, duration: 0.2), .rotateBy(x: 0, y: 0, z: -angle * 2, duration: 0.3), .rotateTo(x: 0, y: 0, z: 0, duration: 0.2)])))
        }
    }

    // 웅크렸다가 빛나며 뚜껑이 튀어 오르고, 안에서 눈이 빼꼼 내다본다. 1.5초 안에 끝난다.
    private func hatch(reduced: Bool) {
        flash(peak: 0.5, duration: reduced ? 0.4 : 1.2)
        let open = SCNVector3(1, 10, -0.5)
        guard let cap = parts["cap"] else { return }
        if reduced {
            cap.position = open
            cap.eulerAngles = SCNVector3(-0.25, 0, -0.45)
            return
        }
        // 웅크림(납작), 튀어 오름(길쭉), 제자리 순서다.
        squash(body, [(1, 1, 1), (1.06, 0.9, 1.06), (0.97, 1.06, 0.97), (1, 1, 1)], times: [0, 0.36, 0.6, 1], duration: 0.5)
        let pop = SCNAction.group([.move(to: open, duration: 0.28), .rotateTo(x: -0.25, y: 0, z: -0.45, duration: 0.28)])
        pop.timingMode = .easeOut
        cap.runAction(.sequence([.wait(duration: 0.18), pop]))
        // 뚜껑이 열리는 순간 반짝이가 크게 퍼지고, 조금 뒤 작은 반짝이가 한 번 더 퍼진다.
        let mouth = anchor(0.72)
        effects.burst(at: mouth, count: 16, distance: 8...14, size: 1.25, delay: 0.2)
        effects.burst(at: mouth, count: 9, distance: 5...9, size: 0.85, delay: 0.55)
        // 눈은 뚜껑이 열린 뒤에 빼꼼 나타난다.
        parts["peek"]?.isHidden = true
        parts["peek"]?.runAction(.sequence([.wait(duration: 0.42), .unhide()]))
    }

    private func squash(_ node: SCNNode, _ scales: [(CGFloat, CGFloat, CGFloat)], times: [NSNumber], duration: TimeInterval) {
        let animation = CAKeyframeAnimation(keyPath: "scale")
        animation.values = scales.map { NSValue(scnVector3: SCNVector3($0.0, $0.1, $0.2)) }
        animation.keyTimes = times
        animation.duration = duration
        animation.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: max(1, scales.count - 1))
        node.addAnimation(SCNAnimation(caAnimation: animation), forKey: "squash")
    }

    // 알에서 막 나온 아기가 작게 튀어나왔다가 제 크기로 자리 잡는다. 빛은 남았다가 사라진다.
    private func arrive(reduced: Bool) {
        flash(peak: 0.4, duration: reduced ? 0.3 : 0.6, rising: false)
        guard !reduced else { return }
        body.removeAllActions()
        body.scale = SCNVector3(0.6, 0.6, 0.6)
        let grow = SCNAction.scale(to: 1.08, duration: 0.22)
        grow.timingMode = .easeOut
        body.runAction(.sequence([grow, .scale(to: 1, duration: 0.16)]))
        burstAround()
    }

    // 따뜻한 빛을 잠깐 더해 몸 전체를 환하게 한다. 빛은 색에 곱해지므로 밝은 껍질은 환해지고 눈과 알 속은 어둡게 남는다.
    private func flash(peak: CGFloat, duration: TimeInterval, rising: Bool = true) {
        let animation = CAKeyframeAnimation(keyPath: "intensity")
        let top = peak * 1600
        animation.values = rising ? [0, top, top, 0] : [top, 0]
        animation.keyTimes = rising ? [0, 0.3, 0.55, 1] : [0, 1]
        animation.duration = duration
        glow.light?.addAnimation(SCNAnimation(caAnimation: animation), forKey: "glow")
    }
}

struct PetSceneView: NSViewRepresentable {
    var modelID = "egg"
    var color = PetPalette.defaultID
    var mood: PetMood = .idle
    var reducedMotion = false
    var rare = false
    var interaction: DesktopPetController? = nil
    var closeUp = false
    var egg: EggPhase? = nil
    var celebration = 0
    var showBounds = false
    var walking = 0
    var meal: PetMeal? = nil
    // 바탕화면이 아닌 곳에서 먹이 연출이 끝났을 때. 바탕화면은 DesktopPetController가 받는다.
    var onMealEnd: ((Int) -> Void)? = nil
    var silhouette = false
    // 화면에 펫을 맞춘다(메뉴 막대 무대). 화면의 가로 대 세로 비율과, 펫이 차지할 높이 비율이다.
    var fit: (aspect: CGFloat, fill: CGFloat)? = nil

    func makeCoordinator() -> PetSceneController { PetSceneController() }
    func makeNSView(context: Context) -> SCNView {
        let view = PetSCNView()
        view.interaction = interaction
        interaction?.attach(view)
        view.backgroundColor = .clear
        view.scene = context.coordinator.scene
        view.pointOfView = context.coordinator.camera
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 30
        view.autoenablesDefaultLighting = false
        context.coordinator.silhouette = silhouette
        if let interaction {
            context.coordinator.roams = true
            context.coordinator.onMealEnd = { [weak interaction] id, shift in interaction?.mealEnded(id, shift: shift) }
        } else if let onMealEnd {
            context.coordinator.onMealEnd = { id, _ in onMealEnd(id) }
        }
        return view
    }
    func updateNSView(_ view: SCNView, context: Context) {
        context.coordinator.update(modelID: modelID, color: color, mood: mood, reduced: reducedMotion, rare: rare, egg: egg, walking: walking, meal: meal)
        context.coordinator.celebrate(celebration, reduced: reducedMotion)
        // 디버그: 부위별 경계 상자. 클릭 판정이 이 상자가 아니라 실제 블록 표면 기준인지 눈으로 비교한다.
        view.debugOptions = showBounds ? [.showBoundingBoxes] : []
        if let fit { context.coordinator.fit(aspect: fit.aspect, fill: fit.fill) } else { context.coordinator.frame(scale: modelID == "egg" ? (closeUp ? 11 : 15) : 18) }
        view.isPlaying = !reducedMotion
        interaction?.refreshMouseRouting()
    }
}

#Preview { PetSceneView(modelID: "baby").frame(width: 320, height: 280) }

// 바탕화면에서만 네이티브 입력을 처리한다. 다른 화면은 기존 SwiftUI 입력을 사용한다.
final class PetSCNView: SCNView {
    weak var interaction: DesktopPetController?

    func containsPet(at point: NSPoint) -> Bool {
        guard bounds.contains(point), let scene else { return false }
        return !hitTest(point, options: [
            .rootNode: scene.rootNode.presentation,
            .boundingBoxOnly: false,
            .ignoreHiddenNodes: true,
            // 반짝임과 사라지는 알 껍질(PetEffects.effectMask)은 누를 수 없다.
            .categoryBitMask: PetEffects.petMask,
            .searchMode: SCNHitTestSearchMode.any.rawValue
        ]).isEmpty
    }

    override func mouseDown(with event: NSEvent) {
        guard let interaction else { super.mouseDown(with: event); return }
        guard containsPet(at: convert(event.locationInWindow, from: nil)) else {
            interaction.refreshMouseRouting()
            return
        }
        interaction.beginPress(at: NSEvent.mouseLocation)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let interaction else { super.mouseDragged(with: event); return }
        interaction.drag(to: NSEvent.mouseLocation)
    }

    override func mouseUp(with event: NSEvent) {
        guard let interaction else { super.mouseUp(with: event); return }
        interaction.endPress()
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let interaction else { super.rightMouseDown(with: event); return }
        guard containsPet(at: convert(event.locationInWindow, from: nil)) else { return }
        interaction.trackContextMenu {
            let menu = NSMenu()
            let title = interaction.isEggWaiting ? String(localized: "깨우기") : String(localized: "인사")
            let greet = menu.addItem(withTitle: title, action: #selector(greetPet), keyEquivalent: "")
            greet.target = self
            greet.isEnabled = !interaction.isEating
            // 먹이: 간식은 이 펫의 종족이 먹는 음식을 하위 메뉴로 펼치고, 물은 바로 준다. 알과 먹는 중에는 없거나 꺼진다.
            let snacks = interaction.foods(.snack)
            if !snacks.isEmpty {
                let item = menu.addItem(withTitle: String(localized: "간식"), action: nil, keyEquivalent: "")
                let submenu = NSMenu()
                for food in snacks {
                    let entry = submenu.addItem(withTitle: food.localizedName, action: #selector(feedPet(_:)), keyEquivalent: "")
                    entry.target = self
                    entry.representedObject = food.id
                    entry.isEnabled = !interaction.isEating
                }
                item.submenu = submenu
                item.isEnabled = !interaction.isEating
            }
            if let water = interaction.foods(.drink).first {
                let item = menu.addItem(withTitle: String(localized: "물"), action: #selector(feedPet(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = water.id
                item.isEnabled = !interaction.isEating
            }
            menu.autoenablesItems = false
            let hide = menu.addItem(withTitle: String(localized: "잠시 숨기기"), action: #selector(hidePet), keyEquivalent: "")
            hide.target = self
            NSMenu.popUpContextMenu(menu, with: event, for: self)
        }
    }

    @objc private func greetPet() { interaction?.greet() }
    @objc private func feedPet(_ sender: NSMenuItem) { (sender.representedObject as? String).map { interaction?.feed($0) } }
    @objc private func hidePet() { interaction?.hide() }
}
