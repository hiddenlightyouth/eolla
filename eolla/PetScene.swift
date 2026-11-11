import SwiftUI
import SceneKit

struct PetPalette {
    static let colors: [(id: String, name: LocalizedStringResource, color: NSColor)] = [
        ("grove", "이끼", NSColor(srgbRed: 0.37, green: 0.55, blue: 0.41, alpha: 1)),
        ("blue", "하늘", NSColor(srgbRed: 0.35, green: 0.57, blue: 0.78, alpha: 1)),
        ("clay", "살구", NSColor(srgbRed: 0.75, green: 0.48, blue: 0.35, alpha: 1)),
        ("rose", "장미", NSColor(srgbRed: 0.72, green: 0.43, blue: 0.52, alpha: 1)),
        ("ocean", "바다", NSColor(srgbRed: 0.29, green: 0.59, blue: 0.60, alpha: 1))
    ]
    static func color(_ id: String) -> NSColor { colors.first { $0.id == id }?.color ?? colors[0].color }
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
    // 기본 구도에서 화면 위쪽 끝과 펫 머리 사이의 여백을 화면 높이에 대한 비율로 돌려준다. 말풍선을 머리 가까이에 놓는 데 쓴다.
    static func headroom(modelID: String) -> CGFloat {
        guard let model = models.first(where: { $0.id == modelID }) else { return 0 }
        let hidden: Set<String> = ["crack", "crack2", "peek", "mouth"]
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
    private var key = ""
    private var previousMood: PetMood?
    private var previousReduced: Bool?
    private var palette = ""

    init() {
        scene.background.contents = NSColor.clear
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = 17
        camera.position = SCNVector3(0, 10, 80)
        scene.rootNode.addChildNode(camera)
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 650
        ambient.light?.color = NSColor.white
        scene.rootNode.addChildNode(ambient)
        let light = SCNNode()
        light.light = SCNLight()
        light.light?.type = .directional
        light.light?.intensity = 1100
        light.eulerAngles = SCNVector3(-0.7, -0.5, 0)
        scene.rootNode.addChildNode(light)
        turn.eulerAngles.x = 0.22
        scene.rootNode.addChildNode(turn)
    }

    func update(modelID: String, color: String, mood: PetMood, reduced: Bool, rare: Bool = false) {
        if key != modelID {
            rebuild(modelID)
            key = modelID
            previousMood = nil
            palette = ""
        }
        if palette != color + String(rare) {
            let base = PetPalette.color(color)
            for (slot, material) in materials {
                let tint: NSColor
                switch slot {
                case "belly": tint = base.blended(withFraction: 0.72, of: .white) ?? .white
                case "stripe": tint = rare ? NSColor(srgbRed: 0.93, green: 0.76, blue: 0.39, alpha: 1) : base.blended(withFraction: 0.42, of: .white) ?? base
                case "eye", "mouth": tint = NSColor(srgbRed: 0.08, green: 0.13, blue: 0.14, alpha: 1)
                case "shine": tint = .white
                case "dark": tint = base.blended(withFraction: 0.35, of: .black) ?? base
                default: tint = base
                }
                material.diffuse.contents = tint
            }
            palette = color + String(rare)
        }
        guard previousMood != mood || previousReduced != reduced else { return }
        previousMood = mood
        previousReduced = reduced
        animate(mood, reduced: reduced)
    }

    private func rebuild(_ id: String) {
        body.removeFromParentNode()
        body = SCNNode()
        turn.addChildNode(body)
        parts.removeAll()
        materials.removeAll()
        guard let model = Self.models.first(where: { $0.id == id }) else { return }
        turn.eulerAngles.y = CGFloat(model.yaw)
        for slot in ["body", "belly", "stripe", "dark", "eye", "shine", "mouth"] {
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
        for name in ["frill", "dewlap", "beard", "mouth"] {
            if let node = parts[name], let head = parts["head"] {
                let position = node.position
                node.removeFromParentNode()
                node.position = SCNVector3(position.x - head.position.x, position.y - head.position.y, position.z - head.position.z)
                head.addChildNode(node)
            }
        }
        for name in ["crack", "crack2", "peek", "mouth"] { parts[name]?.isHidden = true }
        let bounds = body.boundingBox
        body.position.x = -(bounds.min.x + bounds.max.x) / 2
        camera.camera?.orthographicScale = id == "egg" ? 15 : 18
        camera.position.y = id == "egg" ? 7 : 10
    }

    private func animate(_ mood: PetMood, reduced: Bool) {
        body.removeAllActions()
        body.eulerAngles = SCNVector3Zero
        body.scale = SCNVector3(1, 1, 1)
        for node in parts.values {
            node.removeAllActions()
            node.eulerAngles = SCNVector3Zero
            node.scale = SCNVector3(1, 1, 1)
        }
        parts["frill"]?.scale = SCNVector3(0.85, 0.85, 1)
        parts["frill"]?.eulerAngles.x = -0.35
        if mood == .sleepy { parts["head"]?.eulerAngles.x = 0.22; body.scale.y = 0.92 }
        if mood == .held { body.eulerAngles.z = 0.16; parts["armL"]?.eulerAngles.z = -0.8; parts["armR"]?.eulerAngles.z = 0.8 }
        guard !reduced else { return }
        if mood == .happy {
            let up = SCNAction.moveBy(x: 0, y: 1.2, z: 0, duration: 0.18)
            up.timingMode = .easeOut
            body.runAction(.sequence([up, up.reversed(), up, up.reversed()]))
            parts["head"]?.runAction(.sequence([.rotateBy(x: 0, y: 0, z: 0.22, duration: 0.3), .wait(duration: 0.6), .rotateTo(x: 0, y: 0, z: 0, duration: 0.3)]))
            if key.contains("frilled") { parts["frill"]?.runAction(.sequence([.scale(to: 1.15, duration: 0.2), .wait(duration: 0.8), .scale(to: 0.85, duration: 0.4)])) }
        } else if key == "egg" {
            body.runAction(.repeatForever(.sequence([.wait(duration: 5), .rotateBy(x: 0, y: 0, z: 0.06, duration: 0.2), .rotateBy(x: 0, y: 0, z: -0.12, duration: 0.3), .rotateTo(x: 0, y: 0, z: 0, duration: 0.2)])))
        } else if mood != .held {
            let breathe = SCNAction.scale(to: mood == .warm ? 1.025 : 1.012, duration: mood == .warm ? 0.5 : 1.8)
            breathe.timingMode = .easeInEaseOut
            body.runAction(.repeatForever(.sequence([breathe, .scale(to: 1, duration: mood == .warm ? 0.5 : 1.8)])))
            if mood == .idle {
                parts["head"]?.runAction(.repeatForever(.sequence([.wait(duration: 5), .rotateTo(x: 0, y: 0.16, z: 0.06, duration: 0.8), .wait(duration: 2), .rotateTo(x: 0, y: -0.12, z: 0, duration: 1), .wait(duration: 3), .rotateTo(x: 0, y: 0, z: 0, duration: 0.8)])))
                parts["tail"]?.runAction(.repeatForever(.sequence([.rotateTo(x: 0, y: 0.05, z: 0, duration: 2), .rotateTo(x: 0, y: -0.05, z: 0, duration: 2)])))
            }
        }
    }
}

struct PetSceneView: NSViewRepresentable {
    var modelID = "egg"
    var color = "grove"
    var mood: PetMood = .idle
    var reducedMotion = false
    var rare = false
    var interaction: DesktopPetController? = nil
    var closeUp = false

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
        return view
    }
    func updateNSView(_ view: SCNView, context: Context) {
        context.coordinator.update(modelID: modelID, color: color, mood: mood, reduced: reducedMotion, rare: rare)
        context.coordinator.camera.camera?.orthographicScale = modelID == "egg" ? (closeUp ? 11 : 15) : 18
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
            let greet = menu.addItem(withTitle: String(localized: "인사하기"), action: #selector(greetPet), keyEquivalent: "")
            greet.target = self
            let hide = menu.addItem(withTitle: String(localized: "잠시 숨기기"), action: #selector(hidePet), keyEquivalent: "")
            hide.target = self
            NSMenu.popUpContextMenu(menu, with: event, for: self)
        }
    }

    @objc private func greetPet() { interaction?.greet() }
    @objc private func hidePet() { interaction?.hide() }
}
