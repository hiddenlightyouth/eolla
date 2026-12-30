import AppKit
import SceneKit

extension SCNNode {
    // 동작을 다 마치면 메인 스레드에서 장면에서 뗀다. 스스로 사라지는 노드(하트, 거품, 반짝이, 눈물, 먹이, 맥북 등)는 모두 이것을 쓴다.
    // SCNAction.removeFromParentNode()는 렌더 스레드에서 노드를 떼어, 같은 때 메인 스레드가 같은 부모 아래 형제를 떼면(effects.clear, 자세 이어 주기)
    // 부모의 자식 목록이 어긋나 SCNTransaction.commit에서 앱이 죽었다(EOLLA-325). 노드 떼기는 메인 스레드에서만 한다.
    // 먼저 다른 곳에서 뗐거나 동작을 지웠으면(removeAllActions) 아무 일도 하지 않는다.
    func runThenRemove(_ action: SCNAction) {
        runAction(action) { [weak self] in
            DispatchQueue.main.async { self?.removeFromParentNode() }
        }
    }

    // 여러 장면이 나눠 쓰는 본(하트, 풍선, 음식, 아이템)에서 이 장면만 쓸 노드를 만든다. 꼭짓점 데이터는 같이 쓰고 도형(SCNGeometry)은 새로 만든다.
    // clone()은 도형까지 같이 쓴다. 바탕화면과 관리 창은 렌더 스레드가 따로라, 같은 도형을 두 화면이 동시에 처음 그리면
    // SceneKit이 메모리를 깨뜨려 앱이 죽었다(macOS 27.3에서 재현). 본은 어느 장면에도 직접 붙이지 않는다.
    func sceneCopy() -> SCNNode {
        // flattenedClone은 처음 그릴 때까지 비어 있다. 여기서 미리 합친다. 합치기 전에 sources를 읽으면 빈 값이 굳으므로 elements로만 확인한다.
        enumerateHierarchy { node, _ in
            if node.geometry?.elements.isEmpty == true { Self.merger.prepare(node, shouldAbortBlock: nil) }
        }
        let copy = clone()
        copy.enumerateHierarchy { node, _ in
            guard let shared = node.geometry, !shared.elements.isEmpty, !shared.sources.isEmpty else { return }
            let own = SCNGeometry(sources: shared.sources, elements: shared.elements)
            own.materials = shared.materials
            node.geometry = own
        }
        return copy
    }

    private static let merger = SCNRenderer(device: nil, options: nil)
}

// 펫 위에 겹쳐 보이는 효과(반짝임). 모델이나 종족과 무관하게 위치와 크기만 받아서 동작한다.
// 지금은 부화에 쓰고, 앞으로 단계가 오를 때, 종이 드러날 때, 특별 무늬를 보여 줄 때도 같은 함수를 쓴다.
// 효과 노드는 categoryBitMask를 따로 두어 클릭 판정(PetSCNView.containsPet)에서 빠진다.
// 효과는 늘 펫 앞에 그려지고(깊이 무시), 조명 없이 제 색 그대로 밝게 보인다.
@MainActor
final class PetEffects {
    static let petMask = 1
    static let effectMask = 2
    // 먹이 블록. 조명은 받지만 클릭 판정에서는 빠진다.
    static let foodMask = 4

    let root = SCNNode()
    private let palette: [SCNMaterial]
    // 이 장면 몫으로 만든 하트, 거품, 풍선 본. 장면마다 한 번 만들고(sceneCopy) 그 뒤로는 복제한다.
    private var owned: [ObjectIdentifier: SCNNode] = [:]
    private func own(_ template: SCNNode) -> SCNNode {
        let key = ObjectIdentifier(template), mine = owned[key] ?? template.sceneCopy()
        owned[key] = mine
        return mine.clone()
    }
    // 비와 눈을 처음 뿌린 가운데. 펫이 돌아서거나 자세가 바뀌면 recenterWeather가 이 기준에서 옮긴다.
    private var weatherCenter: CGFloat = 0

    init() {
        root.categoryBitMask = Self.effectMask
        // 따뜻한 흰색, 연한 금색, 연한 분홍. 펫 색과 상관없이 어울리는 파스텔 반짝이다.
        palette = [
            NSColor(srgbRed: 1, green: 0.99, blue: 0.94, alpha: 1),
            NSColor(srgbRed: 1, green: 0.87, blue: 0.52, alpha: 1),
            NSColor(srgbRed: 1, green: 0.80, blue: 0.87, alpha: 1)
        ].map { color in
            let material = SCNMaterial()
            material.lightingModel = .constant
            material.diffuse.contents = color
            material.readsFromDepthBuffer = false
            material.writesToDepthBuffer = false
            return material
        }
    }

    func clear(preservingWeather: Bool = false) {
        for node in root.childNodes where !preservingWeather || node.name != "weather" { node.removeFromParentNode() }
    }

    // 한 번 나왔다 사라지는 효과(반짝임 터짐, 하트, 거품)만 지운다. 이름 붙은 묶음(날씨, 알 둘레 깜빡임, 생각 풍선)은 계속되는 상태라 남긴다.
    // 장면을 멈출 때 부른다. 관리 창이 뒤로 가는 순간 퍼지던 반짝임이 공중에 굳어 남았다(EOLLA-275).
    func clearBursts() {
        for node in root.childNodes where node.name == nil { node.removeFromParentNode() }
    }

    // 중심에서 사방으로 반짝이가 퍼졌다가 돌며 작아져 사라진다. 분수처럼 위쪽으로 더 퍼진다.
    // inset을 주면 중심에서 그만큼 떨어진 둘레에서 시작해 얼굴을 가리지 않는다.
    func burst(at center: SCNVector3, count: Int, distance: ClosedRange<Float> = 6...11, size: CGFloat = 1, delay: TimeInterval = 0, inset: Float = 0) {
        for index in 0..<count {
            let star = sparkle(size: size * CGFloat.random(in: 0.6...1.1), material: palette[index % palette.count])
            let angle = Float(index) / Float(count) * 2 * .pi + Float.random(in: -0.3...0.3)
            star.position = SCNVector3(center.x + CGFloat(cos(angle) * inset), center.y + CGFloat(sin(angle) * inset), center.z)
            star.scale = SCNVector3(0.01, 0.01, 0.01)
            root.addChildNode(star)
            let reach = Float.random(in: distance)
            let dx = CGFloat(cos(angle) * reach)
            let dy = CGFloat(sin(angle) * reach * 0.7 + reach * 0.4)
            let duration = Double.random(in: 0.6...0.95)
            let move = SCNAction.moveBy(x: dx, y: dy, z: 0, duration: duration)
            move.timingMode = .easeOut
            let grow = SCNAction.scale(to: 1, duration: 0.14)
            grow.timingMode = .easeOut
            let shrink = SCNAction.scale(to: 0.01, duration: duration * 0.45)
            shrink.timingMode = .easeIn
            let spin = SCNAction.rotateBy(x: 0, y: 0, z: CGFloat.random(in: -2.2...2.2), duration: duration)
            let start = delay + Double(index) * 0.012 + Double.random(in: 0...0.08)
            star.runThenRemove(.sequence([.wait(duration: start), .group([move, spin, .sequence([grow, .wait(duration: duration * 0.4), shrink])])]))
        }
    }

    // 주변 몇 군데에서 작은 반짝임이 번갈아 깜빡인다. 다른 효과를 부르거나 stopTwinkle 전까지 계속된다.
    func twinkle(around center: SCNVector3, radius: Float, count: Int = 4, size: CGFloat = 0.7) {
        stopTwinkle()
        let holder = SCNNode()
        holder.name = "twinkle"
        holder.categoryBitMask = Self.effectMask
        root.addChildNode(holder)
        for index in 0..<count {
            let angle = Float(index) / Float(count) * 2 * .pi + Float.random(in: -0.4...0.4)
            let star = sparkle(size: size * CGFloat.random(in: 0.8...1.2), material: palette[index % 2])
            star.position = SCNVector3(center.x + CGFloat(cos(angle) * radius), center.y + CGFloat(sin(angle) * radius * 0.9), center.z)
            star.scale = SCNVector3(0.01, 0.01, 0.01)
            holder.addChildNode(star)
            let pop = SCNAction.sequence([.scale(to: 1, duration: 0.18), .scale(to: 0.01, duration: 0.32)])
            star.runAction(.sequence([.wait(duration: Double(index) * 0.45), .repeatForever(.sequence([pop, .wait(duration: 1.4, withRange: 1.2)]))]))
        }
    }

    func stopTwinkle() {
        root.childNode(withName: "twinkle", recursively: false)?.removeFromParentNode()
    }

    enum Weather { case rain, snow }

    // 펫 둘레에 비나 눈이 계속 내린다. 다른 날씨를 부르거나 stopWeather 전까지 이어진다.
    // 방울마다 위치와 빠르기가 달라서 같은 모양이 반복돼 보이지 않는다. 바닥(floor)에 닿으면 사라지고 다시 위에서 떨어진다.
    func weather(_ kind: Weather, centerX: CGFloat, floor: CGFloat, top: CGFloat, halfWidth: CGFloat, z: CGFloat) {
        stopWeather()
        weatherCenter = centerX
        let holder = SCNNode()
        holder.name = "weather"
        holder.categoryBitMask = Self.effectMask
        root.addChildNode(holder)
        // 밝은 바탕화면과 어두운 바탕화면 모두에서 보이도록 빗방울은 진한 하늘색, 눈송이는 흰 칸에 연한 파란 테두리를 둔다.
        func flat(_ color: NSColor) -> SCNMaterial {
            let material = SCNMaterial()
            material.lightingModel = .constant
            material.diffuse.contents = color
            material.readsFromDepthBuffer = false
            material.writesToDepthBuffer = false
            return material
        }
        let pieces: [(CGFloat, CGFloat, SCNMaterial)] = kind == .rain
            ? [(0.3, 1.5, flat(NSColor(srgbRed: 0.36, green: 0.63, blue: 0.96, alpha: 1)))]
            : [(1.1, 1.1, flat(NSColor(srgbRed: 0.68, green: 0.79, blue: 0.95, alpha: 1))), (0.72, 0.72, flat(NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)))]
        let count = kind == .rain ? 18 : 12
        for index in 0..<count {
            let drop = SCNNode()
            drop.categoryBitMask = Self.effectMask
            for (order, (width, height, material)) in pieces.enumerated() {
                let box = SCNBox(width: width, height: height, length: 0.1, chamferRadius: 0)
                box.materials = [material]
                let piece = SCNNode(geometry: box)
                piece.categoryBitMask = Self.effectMask
                piece.renderingOrder = 90 + order
                drop.addChildNode(piece)
            }
            // 칸을 고르게 나눈 뒤 조금씩 흔들어 한쪽에 몰리지 않게 한다.
            let height = top - floor
            // 빗방울은 떨어지며 왼쪽으로 기운다. 기우는 거리의 절반만큼 오른쪽에서 시작해 펫 높이에서 가운데가 되게 한다(왼쪽으로 치우쳐 보였다, 2026-11-14).
            let slant = kind == .rain ? height * 0.06 : 0
            let x = centerX - halfWidth + (2 * halfWidth) * (CGFloat(index) + CGFloat.random(in: 0.2...0.8)) / CGFloat(count) + slant / 2
            let fall: SCNAction
            if kind == .rain {
                let duration = Double.random(in: 0.45...0.7)
                fall = .sequence([.move(to: SCNVector3(x, top, z), duration: 0), .unhide(), .moveBy(x: -slant, y: -height, z: 0, duration: duration), .hide(), .wait(duration: 0.2, withRange: 0.3)])
                drop.eulerAngles.z = 0.06
            } else {
                let duration = Double.random(in: 2.6...3.6)
                let sway = SCNAction.sequence([.moveBy(x: 0.6, y: 0, z: 0, duration: duration / 4), .moveBy(x: -0.6, y: 0, z: 0, duration: duration / 4)])
                sway.timingMode = .easeInEaseOut
                fall = .sequence([.move(to: SCNVector3(x, top, z), duration: 0), .unhide(),
                                  .group([.moveBy(x: 0, y: -height, z: 0, duration: duration), .repeat(sway, count: 2), .rotateBy(x: 0, y: 0, z: 1.6, duration: duration)]),
                                  .hide(), .wait(duration: 0.3, withRange: 0.4)])
            }
            drop.isHidden = true
            holder.addChildNode(drop)
            drop.runAction(.sequence([.wait(duration: Double(index) / Double(count) * (kind == .rain ? 0.6 : 3)), .repeatForever(fall)]))
        }
    }

    // 펫이 돌아서거나 자세가 바뀌어 몸의 가운데가 옮겨 가면 비와 눈도 따라 옮긴다.
    func recenterWeather(_ centerX: CGFloat) {
        root.childNode(withName: "weather", recursively: false)?.position.x = centerX - weatherCenter
    }

    func stopWeather() {
        root.childNode(withName: "weather", recursively: false)?.removeFromParentNode()
    }

    // 쓰다듬을 때 머리 위로 떠오르는 블록 하트. 작게 나타나 커지며 살짝 흔들리며 올라가고, 위에서 쏙 작아지며 사라진다.
    // 옅어지게 하면 어두운 바탕에서 회색으로 탁해 보여서, 색은 그대로 두고 크기로 사라지게 한다.
    func heart(at point: SCNVector3, size: CGFloat = 1) {
        let node = own(Self.heartTemplate)
        node.position = point
        node.scale = SCNVector3(0.3 * size, 0.3 * size, 0.3 * size)
        root.addChildNode(node)
        let rise = SCNAction.moveBy(x: CGFloat.random(in: -0.8...0.8), y: 3.6 * size, z: 0, duration: 1.2)
        rise.timingMode = .easeOut
        let grow = SCNAction.scale(to: size, duration: 0.18)
        grow.timingMode = .easeOut
        let sway = SCNAction.sequence([.rotateTo(x: 0, y: 0, z: 0.18, duration: 0.3), .rotateTo(x: 0, y: 0, z: -0.18, duration: 0.3), .rotateTo(x: 0, y: 0, z: 0, duration: 0.3)])
        let shrink = SCNAction.scale(to: 0.01, duration: 0.3)
        shrink.timingMode = .easeIn
        node.runThenRemove(.group([rise, sway, .sequence([grow, .wait(duration: 0.72), shrink])]))
    }

    // 바다거북의 물방울 거품. 작은 블록 거품 다섯이 조금씩 시간 차를 두고 흔들리며 올라가다가 톡 사라진다.
    // 거품은 연한 하늘색 테두리에 왼쪽 위 한 칸만 하얀 윤기를 둔다(하트처럼 깊이와 조명을 무시해 늘 앞에 보인다).
    func bubbles(at point: SCNVector3, size: CGFloat = 1) {
        for i in 0..<5 {
            let node = own(Self.bubbleTemplate)
            let s = size * [0.9, 0.6, 1.1, 0.7, 0.5][i]
            node.position = SCNVector3(point.x + CGFloat.random(in: -1.2...1.2), point.y, point.z)
            node.scale = SCNVector3(0.01, 0.01, 0.01)
            root.addChildNode(node)
            let rise = SCNAction.moveBy(x: CGFloat.random(in: -0.6...0.6), y: (4.5 + CGFloat(i) * 0.4) * size, z: 0, duration: 1.5)
            rise.timingMode = .easeOut
            let wobble = SCNAction.repeat(.sequence([.moveBy(x: 0.25, y: 0, z: 0, duration: 0.25), .moveBy(x: -0.25, y: 0, z: 0, duration: 0.25)]), count: 3)
            let pop = SCNAction.sequence([.scale(to: s * 1.25, duration: 0.08), .scale(to: 0.01, duration: 0.1)])
            node.runThenRemove(.sequence([.wait(duration: Double(i) * 0.16), .scale(to: s, duration: 0.15), .group([rise, wobble]), pop]))
        }
    }

    // 새가 짹짹거릴 때 부리 앞에서 떠오르는 음표. 톡 커지며 나와 까딱이면서 바라보는 쪽(side) 위로 올라가 쏙 작아진다.
    // 잇달아 외치면 음표가 한 줄로 겹쳐 보여, 한 번은 위로(fan -1) 한 번은 옆으로(fan 1) 갈라 띄운다. 옆으로는 room까지만 간다.
    func note(at point: SCNVector3, side: CGFloat, size: CGFloat = 1, fan: CGFloat = 0, room: CGFloat = .infinity) {
        let node = own(Self.noteTemplate)
        node.position = point
        node.scale = SCNVector3(0.01, 0.01, 0.01)
        root.addChildNode(node)
        let out: CGFloat = .random(in: 2.2...4) + 1.9 * fan, up: CGFloat = .random(in: 3.8...5.4) - 1.3 * fan
        let drift = SCNAction.moveBy(x: side * min(room, out * size), y: up * size, z: 0, duration: 1.05)
        drift.timingMode = .easeOut
        let grow = SCNAction.scale(to: size * 1.15, duration: 0.12)
        grow.timingMode = .easeOut
        let sway = SCNAction.sequence([.rotateTo(x: 0, y: 0, z: -0.2 * side, duration: 0.22), .rotateTo(x: 0, y: 0, z: 0.2 * side, duration: 0.3), .rotateTo(x: 0, y: 0, z: -0.1 * side, duration: 0.3)])
        let shrink = SCNAction.scale(to: 0.01, duration: 0.22)
        shrink.timingMode = .easeIn
        node.runThenRemove(.group([drift, sway, .sequence([grow, .scale(to: size, duration: 0.08), .wait(duration: 0.63), shrink])]))
    }

    // 옷을 갈아입는 몸을 덮었다가 흩어지는 구름(PetSceneController.change). 마을의 구름(VillageSparks.cloud)과 같은 그림이고, 둥글게 모여 바깥으로 퍼지며 작아진다.
    // 옅어지게 하면 유리판처럼 보여서 크기로 사라지게 한다. half는 몸의 너비와 높이의 반이고, room은 화면에 보이는 자리다. 바탕화면 펫의 작은 창에서 구름이 네모나게 잘리지 않게 그 안에 머문다.
    func cloud(at center: SCNVector3, half: CGSize, count: Int, room: CGRect) {
        let size = (half.width + half.height) * 0.4
        for index in 0..<count {
            let far = ((CGFloat(index) + 0.6) / CGFloat(count)).squareRoot(), angle = CGFloat(index) * 2.399963, big = size * (1.02 - 0.26 * far)
            let node = own(Self.cloudTemplate)
            let life = 0.42 + 0.05 * Double(index % 5), push = size * (0.6 + 1.5 * far) * life
            let from = CGPoint(x: center.x + cos(angle) * far * half.width, y: center.y + sin(angle) * far * half.height)
            func keep(_ x: CGFloat, _ y: CGFloat, _ gap: CGFloat) -> SCNVector3 {
                SCNVector3(min(max(x, room.minX + gap), room.maxX - gap), min(max(y, room.minY + gap), room.maxY - gap), center.z)
            }
            // 다 커졌을 때는 가장자리에서 반 송이 넘게 떨어지고, 작아지면서 조금 더 다가간다.
            node.position = keep(from.x, from.y, big * 0.58)
            node.scale = SCNVector3(0.01, 0.01, 0.01)
            root.addChildNode(node)
            let drift = SCNAction.move(to: keep(from.x + cos(angle) * push, from.y + sin(angle) * push + size * 0.6 * life, big * 0.42), duration: life)
            let grow = SCNAction.scale(to: big, duration: life * 0.2), shrink = SCNAction.scale(to: 0.01, duration: life * 0.58)
            grow.timingMode = .easeOut
            shrink.timingMode = .easeInEaseOut
            node.runThenRemove(.group([drift, .sequence([grow, .wait(duration: life * 0.22), shrink])]))
        }
    }

    var hasThought: Bool { root.childNode(withName: "thought", recursively: false) != nil }

    // 배고프거나 목마를 때 머리 위에 뜨는 생각 풍선. 안에 픽셀 그림(item, thoughtIcon)을 담는다.
    // point는 풍선 맨 아래 가운데다. 머리 쪽에서 톡 커지며 나타나 살짝 떠 있고, stopThought를 부르면 작아지며 사라진다.
    // 풍선은 꼬리 쪽 머리 위에 뜬다. 작은 점이 머리 쪽을 향하도록 왼쪽에 뜰 때는 판을 뒤집는다(mirrored).
    // animated가 아니면(움직임 줄이기) 움직임 없이 그대로 놓는다.
    func thought(_ item: SCNNode, at point: SCNVector3, size: CGFloat, mirrored: Bool, animated: Bool) {
        root.childNode(withName: "thought", recursively: false)?.removeFromParentNode()
        let holder = SCNNode()
        holder.name = "thought"
        holder.categoryBitMask = Self.effectMask
        holder.position = point
        let pop = SCNNode()
        pop.name = "pop"
        let plate = own(Self.thoughtTemplate)
        plate.name = "plate"
        plate.scale.x = mirrored ? -1 : 1
        pop.addChildNode(plate)
        // 풍선은 열한 줄이고 구름은 위 아홉 줄이다. 그림은 구름 가운데(아래에서 6.5칸)에 둔다.
        item.position = SCNVector3(0, Self.thoughtCell * 6.5, 0.5)
        pop.addChildNode(item)
        pop.scale = SCNVector3(size, size, size)
        holder.addChildNode(pop)
        root.addChildNode(holder)
        thoughtHolder = holder
        thoughtPlate = plate
        guard animated else { return }
        pop.scale = SCNVector3(0.01, 0.01, 0.01)
        let grow = SCNAction.scale(to: size * 1.12, duration: 0.16)
        grow.timingMode = .easeOut
        let float = SCNAction.moveBy(x: 0, y: 0.35, z: 0, duration: 0.9)
        float.timingMode = .easeInEaseOut
        pop.runAction(.sequence([grow, .scale(to: size, duration: 0.1), .repeatForever(.sequence([float, float.reversed()]))]))
    }

    // 펫이 고개를 돌리거나 돌아서면 풍선도 머리를 따라간다.
    // 매 프레임 불리므로 이름으로 찾지 않고 잡아 둔 노드를 쓴다. 값이 같으면 쓰지 않는다.
    func moveThought(x: CGFloat, mirrored: Bool) {
        guard let holder = thoughtHolder, holder.parent != nil else { return }
        if holder.position.x != x { holder.position.x = x }
        let flip: CGFloat = mirrored ? -1 : 1
        if let plate = thoughtPlate, plate.scale.x != flip { plate.scale.x = flip }
    }
    private weak var thoughtHolder: SCNNode?
    private weak var thoughtPlate: SCNNode?

    func stopThought(animated: Bool = false) {
        guard let holder = root.childNode(withName: "thought", recursively: false) else { return }
        guard animated, let pop = holder.childNode(withName: "pop", recursively: false) else { holder.removeFromParentNode(); return }
        // 사라지는 동안 새 풍선과 헷갈리지 않게 이름을 뗀다.
        holder.name = nil
        thoughtHolder = nil
        pop.removeAllActions()
        let shrink = SCNAction.scale(to: 0.01, duration: 0.16)
        shrink.timingMode = .easeIn
        pop.runAction(shrink) { [weak holder] in DispatchQueue.main.async { holder?.removeFromParentNode() } }
    }

    private static let thoughtCell: CGFloat = 1
    // 풍선의 반폭과 높이(크기 1일 때의 장면 단위). 장면이 풍선을 화면 안에 두는 데 쓴다.
    static let thoughtHalf: CGFloat = 5.5
    static let thoughtHeight: CGFloat = 11
    // 11x11 칸 블록 생각 풍선. 위 아홉 줄이 구름이고 왼쪽 아래에 작은 점 하나가 달린다.
    // 밝은 바탕화면과 어두운 바탕화면 모두에서 보이도록 청회색 테두리를 두르고 안은 흰색이다(하늘색이면 먹구름처럼 보였다). 깊이와 조명을 무시해 늘 앞에 보인다.
    private static let thoughtTemplate: SCNNode = {
        let rows = ["..XXXXXXX..", ".XXFFFFFXX.", "XXFFFFFFFXX", "XFFFFFFFFFX", "XFFFFFFFFFX", "XFFFFFFFFFX", "XXFFFFFFFXX", ".XXFFFFFXX.", "..XXXXXXX..", "XX.........", "XX........."]
        let node = pixels(rows, colors: ["X": 0x7C8AA6, "F": 0xFFFFFF], cell: thoughtCell, bottom: true)
        node.renderingOrder = 95
        return node
    }()

    enum ThoughtIcon { case food, water }

    // 풍선에 담는 12x12 픽셀 그림. 배고프면 뼈 달린 고기, 목마르면 물방울이다. 종족이나 음식과 상관없이 같은 그림을 써서 한눈에 알아본다.
    // 입체 먹이 블록을 줄여 담았을 때는 작아서 무엇인지 알아보기 어려웠다(사용자 의견, 2026-11-17).
    func thoughtIcon(_ icon: ThoughtIcon) -> SCNNode {
        let item = SCNNode()
        item.addChildNode(own(icon == .food ? Self.meatIcon : Self.dropIcon))
        return item
    }

    // 뼈 달린 고기: 오른쪽 위에 둥근 살코기, 왼쪽 아래로 뼈가 나온다. K 테두리, M 살, H 윤기, D 그늘, W 뼈, G 뼈 그늘.
    private static let meatIcon: SCNNode = {
        let rows = ["......KKKK..",
                    "....KKHHMMK.",
                    "...KHHMMMMMK",
                    "..KHHMMMMMMK",
                    "..KHMMMMMMDK",
                    "..KMMMMMMMDK",
                    "..KMMMMMMDDK",
                    "..KKMMMDDDK.",
                    ".KWWKDDDKK..",
                    "KWKWGKKK....",
                    "KWWGK.......",
                    ".KKK........"]
        let node = pixels(rows, colors: ["K": 0x5A2A1C, "M": 0xC8623C, "H": 0xEE9A66, "D": 0x9C4426, "W": 0xFFF6E4, "G": 0xDCCDB4], cell: 0.5)
        node.renderingOrder = 97
        return node
    }()

    // 물방울: K 테두리, B 물, L 윤기, S 그늘.
    private static let dropIcon: SCNNode = {
        let rows = [".....KK.....",
                    "....KBBK....",
                    "....KBBK....",
                    "...KLBBBK...",
                    "...KLBBBK...",
                    "..KLLBBBBK..",
                    "..KLBBBBBK..",
                    ".KLLBBBBBBK.",
                    ".KLBBBBBBSK.",
                    ".KBBBBBBSSK.",
                    "..KBBBBSSK..",
                    "...KKKKKK..."]
        let node = pixels(rows, colors: ["K": 0x245C9E, "B": 0x4FA8F0, "L": 0xCDEBFF, "S": 0x2F86D6], cell: 0.5)
        node.renderingOrder = 97
        return node
    }()

    // 8분음표: K 테두리, N 부리와 같은 노랑, H 윤기. 밝은 바탕과 어두운 바탕 모두에서 보이도록 진한 갈색 테두리를 두른다.
    private static let noteTemplate: SCNNode = {
        let rows = ["...KKK...",
                    "...KNNK..",
                    "...KNNNK.",
                    "...KNKNNK",
                    "...KNK.KK",
                    ".KKKNK...",
                    "KNNNNK...",
                    "KNHNNK...",
                    "KNNNNK...",
                    ".KKKK...."]
        let node = pixels(rows, colors: ["K": 0x5A2A1C, "N": 0xF6B73C, "H": 0xFFE9A8], cell: 0.34)
        node.renderingOrder = 96
        return node
    }()

    // 글자 격자를 납작한 픽셀 그림 노드 하나로 만든다. 색마다 재질을 하나씩 두고, 조명과 깊이를 무시해 제 색 그대로 늘 앞에 보인다.
    // bottom이면 맨 아랫줄이 y 0에서 시작하고, 아니면 그림 가운데가 원점이다.
    private static func pixels(_ rows: [String], colors: [Character: Int], cell: CGFloat, bottom: Bool = false) -> SCNNode {
        let materials = colors.mapValues { value in
            let material = SCNMaterial()
            material.lightingModel = .constant
            material.diffuse.contents = NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255, blue: CGFloat(value & 0xFF) / 255, alpha: 1)
            material.readsFromDepthBuffer = false
            material.writesToDepthBuffer = false
            return material
        }
        let group = SCNNode()
        let width = CGFloat(rows[0].count)
        for (row, line) in rows.enumerated() {
            for (column, mark) in line.enumerated() {
                guard let material = materials[mark] else { continue }
                let box = SCNBox(width: cell, height: cell, length: 0.06, chamferRadius: 0)
                box.materials = [material]
                let piece = SCNNode(geometry: box)
                let y = CGFloat(rows.count - 1 - row) + 0.5 - (bottom ? 0 : CGFloat(rows.count) / 2)
                piece.position = SCNVector3((CGFloat(column) + 0.5 - width / 2) * cell, y * cell, 0)
                group.addChildNode(piece)
            }
        }
        let node = group.flattenedClone()
        node.categoryBitMask = effectMask
        return node
    }

    private static let bubbleTemplate: SCNNode = {
        let rows = [".XXX.", "XO..X", "X...X", "X...X", ".XXX."]
        let edge = SCNMaterial(), shine = SCNMaterial(), fill = SCNMaterial()
        for (material, color) in [(edge, NSColor(srgbRed: 0.55, green: 0.78, blue: 0.98, alpha: 1)), (shine, NSColor.white), (fill, NSColor(srgbRed: 0.85, green: 0.94, blue: 1, alpha: 1))] {
            material.lightingModel = .constant
            material.diffuse.contents = color
            material.readsFromDepthBuffer = false
            material.writesToDepthBuffer = false
        }
        let group = SCNNode()
        let cell: CGFloat = 0.2
        for (row, line) in rows.enumerated() {
            for (column, mark) in line.enumerated() {
                let inside = mark == "." && row > 0 && row < rows.count - 1 && column > 0 && column < 4
                guard mark != "." || inside else { continue }
                let box = SCNBox(width: cell, height: cell, length: 0.06, chamferRadius: 0)
                box.materials = [mark == "O" ? shine : mark == "X" ? edge : fill]
                let piece = SCNNode(geometry: box)
                piece.position = SCNVector3((CGFloat(column) - 2) * cell, (2 - CGFloat(row)) * cell, inside ? -0.01 : 0)
                piece.categoryBitMask = PetEffects.effectMask
                piece.renderingOrder = 95
                group.addChildNode(piece)
            }
        }
        group.categoryBitMask = PetEffects.effectMask
        return group
    }()

    // 7x6 칸 블록 하트. 왼쪽 위 한 칸은 밝게 해 윤기를 낸다. 한 번 만들어 복제해 쓴다.
    private static let heartTemplate: SCNNode = {
        let rows = [".XX.XX.", "XOXXXXX", "XXXXXXX", ".XXXXX.", "..XXX..", "...X..."]
        let pink = SCNMaterial(), shine = SCNMaterial()
        for (material, color) in [(pink, NSColor(srgbRed: 1, green: 0.52, blue: 0.68, alpha: 1)), (shine, NSColor(srgbRed: 1, green: 0.86, blue: 0.91, alpha: 1))] {
            material.lightingModel = .constant
            material.diffuse.contents = color
            material.readsFromDepthBuffer = false
            material.writesToDepthBuffer = false
        }
        let group = SCNNode()
        let cell: CGFloat = 0.2
        for (row, line) in rows.enumerated() {
            for (column, mark) in line.enumerated() where mark != "." {
                let box = SCNBox(width: cell, height: cell, length: 0.06, chamferRadius: 0)
                box.materials = [mark == "O" ? shine : pink]
                let piece = SCNNode(geometry: box)
                piece.position = SCNVector3((CGFloat(column) - 3) * cell, (2.5 - CGFloat(row)) * cell, 0)
                group.addChildNode(piece)
            }
        }
        let node = group.flattenedClone()
        node.categoryBitMask = effectMask
        node.renderingOrder = 100
        return node
    }()

    // 너비가 1인 구름 한 송이. 아래쪽은 조금 그늘졌다.
    private static let cloudTemplate: SCNNode = {
        let light = SCNMaterial(), shade = SCNMaterial()
        for (material, color) in [(light, NSColor(srgbRed: 1, green: 0.99, blue: 0.96, alpha: 1)), (shade, NSColor(srgbRed: 0.93, green: 0.92, blue: 0.95, alpha: 1))] {
            material.lightingModel = .constant
            material.diffuse.contents = color
            material.readsFromDepthBuffer = false
            material.writesToDepthBuffer = false
        }
        let group = SCNNode(), rows = VillageSparks.puffy, cell = 1 / CGFloat(rows[0].count)
        for (row, line) in rows.enumerated() {
            for (column, mark) in line.enumerated() where mark != "." {
                let box = SCNBox(width: cell, height: cell, length: 0.06, chamferRadius: 0)
                box.materials = [mark == "+" ? shade : light]
                let piece = SCNNode(geometry: box)
                piece.position = SCNVector3((CGFloat(column) - CGFloat(line.count - 1) / 2) * cell, (CGFloat(rows.count - 1) / 2 - CGFloat(row)) * cell, 0)
                group.addChildNode(piece)
            }
        }
        let node = group.flattenedClone()
        node.categoryBitMask = effectMask
        node.renderingOrder = 96
        return node
    }()

    // 블록 펫과 어울리게 가는 막대 둘을 십자로 겹치고 가운데에 작은 정사각형을 둔 반짝이.
    private func sparkle(size: CGFloat, material: SCNMaterial) -> SCNNode {
        let node = SCNNode()
        node.categoryBitMask = Self.effectMask
        for (width, height) in [(0.34 * size, 1.6 * size), (1.6 * size, 0.34 * size), (0.62 * size, 0.62 * size)] {
            let box = SCNBox(width: width, height: height, length: 0.1, chamferRadius: 0)
            box.materials = [material]
            let piece = SCNNode(geometry: box)
            piece.categoryBitMask = Self.effectMask
            piece.renderingOrder = 100
            node.addChildNode(piece)
        }
        return node
    }
}
