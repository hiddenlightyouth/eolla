import SceneKit

// 펫이 같이 일할 때 꺼내는 작은 블록 맥북(PetWork). 음식처럼 펫 색과 상관없는 고유 색이고, 장면에서 펫 키에 맞춰 줄인다.
// 펫이 -x 쪽에 앉아 +x 쪽을 본다고 두고 만든다. 바닥 가운데가 원점, 블록 한 칸이 1이다.
// 1. 바닥판: 가로 4, 세로 6, 두께 0.5. 키보드 칸과 트랙패드가 올라간다
// 2. 뚜껑: 높이 3.3으로 낮게 둔다. 손이 뚜껑 위로 보여야 친다는 게 읽힌다. 먼 쪽 모서리(경첩)를 축으로 열고 닫는다. 안쪽 화면에는 빛나는 코드 줄이 있고, 칠 때마다 길이가 바뀐다
// 3. 화면 빛: 화면에서 펫 쪽으로 푸르스름한 방향광을 비춘다. 점광원(국소 조명)을 쓰면 SceneKit 셰이더가
//    u_lightIndicesBuffer를 묶지 않은 채 그려 디버그 실행의 Metal 검증에서 멈추므로 방향광만 쓴다. 펫(petMask)만 비춘다
// 뚜껑 바깥에는 상표 대신 얼라 알 스티커만 붙인다.
final class PetLaptop {
    let node = SCNNode()
    let lid = SCNNode()
    let light = SCNNode()
    private(set) var lines: [SCNNode] = []
    // 뚜껑 각도(z축). 닫으면 바닥판 위에 눕고, 열면 뒤로 젖혀 선다. 많이 젖혀야 뚜껑 위로 손이 보인다.
    static let closed: CGFloat = .pi / 2
    static let open: CGFloat = -0.42
    static let lineLength: CGFloat = 4.2
    // 화면 빛의 세기. 방향광이라 거리로 약해지지 않으므로 예전 점광원(260)보다 낮게 둔다.
    static let glow: CGFloat = 200

    init() {
        let body = SCNNode()
        add(to: body, color: 0xC9CED6, size: (4, 0.5, 6), at: (0, 0.25, 0))
        // 키보드 칸: 진한 판 위에 밝은 키 블록 세 줄.
        add(to: body, color: 0x3A3F48, size: (2.1, 0.06, 5.2), at: (0.65, 0.53, 0))
        for row in 0..<3 {
            for column in 0..<7 {
                add(to: body, color: 0xE9ECF1, size: (0.5, 0.12, 0.5), at: (CGFloat(row) * 0.62 + 0.03, 0.6, CGFloat(column) * 0.7 - 2.1))
            }
        }
        add(to: body, color: 0xB4BAC4, size: (0.95, 0.04, 2), at: (-1.25, 0.52, 0))
        let merged = body.flattenedClone()
        node.addChildNode(merged)

        // 뚜껑은 경첩(x = 2, y = 0.5)을 원점으로 둔다. 바깥판은 +x 쪽, 화면은 -x 쪽(펫을 보는 면)이다.
        lid.position = SCNVector3(2, 0.5, 0)
        let shell = SCNNode()
        add(to: shell, color: 0xC9CED6, size: (0.35, 3.3, 6), at: (0.175, 1.65, 0))
        add(to: shell, color: 0x23262D, size: (0.04, 3.2, 5.9), at: (-0.01, 1.65, 0))
        // 뚜껑 바깥에는 상표 대신 얼라 알 스티커를 붙인다(메뉴 막대 아이콘과 같은 알). 보는 사람 쪽 면이다.
        for (row, width) in [0.55, 0.95, 1.15, 1.15, 0.95].enumerated() {
            add(to: shell, color: 0xF4EBD6, size: (0.04, 0.27, width), at: (0.37, 2.25 - CGFloat(row) * 0.27, 0))
        }
        add(to: shell, color: 0xC9B48A, size: (0.05, 0.2, 0.2), at: (0.38, 1.85, -0.25))
        add(to: shell, color: 0xC9B48A, size: (0.05, 0.14, 0.14), at: (0.38, 1.45, 0.22))
        lid.addChildNode(shell.flattenedClone())
        let screen = Self.box(size: (0.03, 2.7, 5.3), color: 0x1B2236, glow: 0x0E1426)
        screen.position = SCNVector3(-0.04, 1.7, 0)
        lid.addChildNode(screen)
        // 코드 줄. 왼쪽 끝을 축으로 두어 길이만 바꾼다.
        let colors = [0x7FE0A8, 0xF6C35B, 0x8FB8FF, 0xF08A8A, 0x7FE0A8]
        for (index, color) in colors.enumerated() {
            let line = Self.box(size: (0.03, 0.28, Self.lineLength), color: color, glow: color)
            line.pivot = SCNMatrix4MakeTranslation(0, 0, -Self.lineLength / 2)
            line.position = SCNVector3(-0.06, 2.75 - CGFloat(index) * 0.5, -2.3 + (index % 2 == 1 ? 0.5 : 0))
            line.scale.z = CGFloat.random(in: 0.3...1)
            lid.addChildNode(line)
            lines.append(line)
        }
        node.addChildNode(lid)

        light.light = SCNLight()
        light.light?.type = .directional
        light.light?.color = NSColor(srgbRed: 0.68, green: 0.82, blue: 1, alpha: 1)
        light.light?.intensity = 0
        light.light?.categoryBitMask = PetEffects.petMask
        // 화면 앞에서 펫이 앉는 -x 쪽을 향해 살짝 아래로 비춘다.
        light.position = SCNVector3(-2.5, 2.6, 0)
        light.look(at: SCNVector3(-8, 1.8, 0))
        node.addChildNode(light)
        // 조명은 받되 클릭 판정에서는 빠진다(음식과 같다).
        node.enumerateHierarchy { child, _ in child.categoryBitMask = PetEffects.foodMask }
        light.categoryBitMask = PetEffects.foodMask
    }

    // 칠 때마다 코드 줄 하나의 길이를 바꾼다.
    func scribble() {
        guard let line = lines.randomElement() else { return }
        line.scale.z = line.scale.z > 0.85 ? 0.15 : min(1, line.scale.z + .random(in: 0.15...0.4))
    }

    private func add(to parent: SCNNode, color: Int, size: (CGFloat, CGFloat, CGFloat), at position: (CGFloat, CGFloat, CGFloat)) {
        let node = Self.box(size: size, color: color)
        node.position = SCNVector3(position.0, position.1, position.2)
        parent.addChildNode(node)
    }

    private static var materials: [String: SCNMaterial] = [:]

    private static func box(size: (CGFloat, CGFloat, CGFloat), color: Int, glow: Int? = nil) -> SCNNode {
        let key = "\(color) \(glow ?? -1)"
        let material = materials[key] ?? {
            let material = SCNMaterial()
            material.lightingModel = .lambert
            material.diffuse.contents = rgb(color)
            if let glow { material.emission.contents = rgb(glow) }
            return material
        }()
        materials[key] = material
        let box = SCNBox(width: size.0, height: size.1, length: size.2, chamferRadius: 0)
        box.materials = [material]
        return SCNNode(geometry: box)
    }

    private static func rgb(_ value: Int) -> NSColor {
        NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255, blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}
