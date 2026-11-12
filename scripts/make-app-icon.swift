import AppKit
import SceneKit

// 열린 알에서 아기 도마뱀이 빼꼼 내다보는 모습을 렌더링해 앱 아이콘 원본(1024 픽셀 PNG)을 만든다.
// 사용법은 docs/pet-development.md를 본다.
@main
struct AppIconMaker {
    static let color = "grove"

    @MainActor static func main() {
        _ = NSApplication.shared
        guard CommandLine.arguments.count > 1 else { fatalError("출력 PNG 경로가 필요합니다") }
        precondition(!PetSceneController.models.isEmpty, "번들에 모델 JSON이 필요합니다")
        let controller = PetSceneController()
        // 움직임 줄이기의 부화 단계는 뚜껑이 열린 모습을 바로 그린다.
        controller.update(modelID: "egg", color: color, mood: .idle, reduced: true, egg: .hatching)
        guard let cap = controller.scene.rootNode.childNode(withName: "cap", recursively: true), let egg = cap.parent else {
            fatalError("알 모델에 cap 부위가 필요합니다")
        }
        // 부화 연출의 눈 대신 아기 머리를 넣는다. 알 속은 어두운 판으로 가린다.
        for name in ["peek", "crack", "crack2"] { egg.childNode(withName: name, recursively: false)?.isHidden = true }
        let tint = PetTint(color)
        let inside = SCNNode(geometry: SCNBox(width: 9, height: 0.1, length: 9, chamferRadius: 0))
        inside.geometry?.materials = [material(tint.mouth)]
        inside.position = SCNVector3(0, 6.55, 0)
        egg.addChildNode(inside)
        let head = babyHead(tint)
        head.position = SCNVector3(0, headLift, 0.6)
        egg.addChildNode(head)
        // 뚜껑은 모자처럼 머리 위에 비스듬히 얹는다.
        cap.position = SCNVector3(0.3, 7 + headLift + 2.9, -0.4)
        cap.eulerAngles = SCNVector3(-0.08, 0, -0.16)

        controller.camera.camera?.orthographicScale = 13.2
        controller.camera.position.y += 1.6
        controller.camera.position.x += 0.4
        let side: CGFloat = 1024
        let renderer = SCNRenderer(device: nil, options: nil)
        renderer.scene = controller.scene
        renderer.pointOfView = controller.camera
        let pet = renderer.snapshot(atTime: 0, with: CGSize(width: side, height: side), antialiasingMode: .multisampling4X)

        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(side), pixelsHigh: Int(side), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = NSSize(width: side, height: side)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        // macOS 아이콘 격자: 1024 캔버스 안의 824 둥근 사각형.
        let plate = NSRect(x: 100, y: 100, width: 824, height: 824)
        let shape = NSBezierPath(roundedRect: plate, xRadius: 186, yRadius: 186)
        shape.addClip()
        NSGradient(starting: NSColor(srgbRed: 0.17, green: 0.19, blue: 0.20, alpha: 1), ending: NSColor(srgbRed: 0.07, green: 0.08, blue: 0.09, alpha: 1))!.draw(in: plate, angle: -90)
        // 알 아래의 옅은 바닥 그림자.
        NSColor.black.withAlphaComponent(0.35).setFill()
        NSBezierPath(ovalIn: NSRect(x: 372, y: shadowY, width: 280, height: 40)).fill()
        pet.draw(in: plate, from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        print("Wrote \(CommandLine.arguments[1])")
    }

    // 아기 머리가 알 가장자리 위로 올라오는 높이. 0이면 눈 아래가 가장자리에 걸린다.
    static let headLift: CGFloat = 1.2
    static let shadowY: CGFloat = 215

    // 아기 모델의 머리와 볼만 떼어 낸 노드. 색은 앱의 PetTint 규칙을 그대로 쓴다.
    @MainActor static func babyHead(_ tint: PetTint) -> SCNNode {
        guard let baby = PetSceneController.model("baby") else { fatalError("baby 모델이 필요합니다") }
        let colors: [String: NSColor] = [
            "body": tint.body, "belly": tint.belly, "stripe": tint.stripe, "eye": tint.eye, "shine": .white,
            "cheek": NSColor(srgbRed: 0.96, green: 0.62, blue: 0.67, alpha: 1)
        ]
        let lift: [String: CGFloat] = ["belly": 0.16, "stripe": 0.12, "shine": 1]
        let order = ["body", "belly", "stripe", "cheek", "eye", "shine"]
        var materials: [String: SCNMaterial] = [:]
        let group = SCNNode()
        for cell in baby.cells where cell.part == "head" || cell.part == "cheek" {
            guard let diffuse = colors[cell.slot] else { continue }
            let shared = materials[cell.slot] ?? material(diffuse, lift: lift[cell.slot] ?? 0)
            materials[cell.slot] = shared
            let grow = CGFloat(order.firstIndex(of: cell.slot) ?? 0) * 0.004
            let box = SCNBox(width: CGFloat(cell.s[0]) + grow, height: CGFloat(cell.s[1]) + grow, length: CGFloat(cell.s[2]) + grow, chamferRadius: 0)
            box.materials = [shared]
            let node = SCNNode(geometry: box)
            node.position = SCNVector3(cell.p[0], cell.p[1], cell.p[2])
            group.addChildNode(node)
        }
        return group.flattenedClone()
    }

    static func material(_ diffuse: NSColor, lift: CGFloat = 0) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .lambert
        material.diffuse.contents = diffuse
        material.emission.contents = lift > 0 ? diffuse.blended(withFraction: 1 - lift, of: .black) : NSColor.black
        return material
    }
}
