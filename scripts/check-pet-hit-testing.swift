import AppKit
import SceneKit

@main
struct PetHitChecks {
    @MainActor static func main() {
        _ = NSApplication.shared
        // 번들의 모든 모델(알, 모든 종족과 단계의 앉기, 걷기, 잠 자세). 개수는 종족이 늘면 바뀌므로 고정하지 않는다.
        precondition(!PetSceneController.modelIDs.isEmpty, "검증 번들에 모델 JSON이 필요합니다")
        let controller = PetSceneController()
        let view = PetSCNView(frame: NSRect(x: 0, y: 0, width: 220, height: 180))
        view.scene = controller.scene
        view.pointOfView = controller.camera
        view.backgroundColor = .clear
        // 왼쪽 거울상의 행렬을 다시 분해하면 y와 z 배율까지 음수가 될 수 있다.
        for roaming in [false, true] {
            for side in [-1, 1] {
                let drinking = PetSceneController()
                drinking.roams = roaming
                drinking.update(modelID: "cat-grown-mainecoon", color: "grove", mood: .idle, reduced: false)
                let head = drinking.scene.rootNode.childNode(withName: "head", recursively: true)!
                let turn = head.parent!.parent!
                turn.eulerAngles = SCNVector3(0.22, CGFloat(side) * 0.8, 0)
                turn.scale = SCNVector3(CGFloat(side), 1, 1)
                let meal = PetMeal(id: 1, food: "water", reaction: .normal, variant: 0, side: side)
                drinking.update(modelID: "cat-grown-mainecoon", color: "grove", mood: .idle, reduced: false, meal: meal)
                precondition(turn.scale.y > 0 && turn.scale.z > 0, "물 마시기 시작 시 상하 반전")
                precondition(drinking.scene.rootNode.childNode(withName: "head", recursively: true) === head, "그릇을 놓을 때 펫 재생성")
                let bowl = drinking.scene.rootNode.childNodes.first { $0.childNodes.first?.categoryBitMask == PetEffects.foodMask }
                // 한곳에 앉아 사는 펫은 남은 자리와 상관없이 보고 있는 쪽(기본 오른쪽)에 그릇을 받는다(EOLLA-308).
                precondition((bowl?.position.x ?? 0) * CGFloat(roaming ? side : 1) > 0, "물그릇 방향")
                drinking.update(modelID: "cat-grown-mainecoon", color: "grove", mood: .idle, reduced: false)
                drinking.stopRendering()
            }
        }
        // 날씨 입자는 들기와 자세 교체에도 같은 노드를 유지한다.
        controller.update(modelID: "baby", color: "grove", mood: .rainy, reduced: false)
        controller.updateWeather(.rain, reduced: false)
        let rain = controller.scene.rootNode.childNode(withName: "weather", recursively: false)
        precondition(rain != nil)
        controller.update(modelID: "baby", color: "grove", mood: .held, reduced: false)
        controller.updateWeather(.rain, reduced: false)
        precondition(controller.scene.rootNode.childNode(withName: "weather", recursively: false) === rain, "들 때 비 유지")
        controller.update(modelID: "baby", color: "grove", mood: .idle, reduced: false, walking: 1)
        controller.updateWeather(.rain, reduced: false)
        precondition(controller.scene.rootNode.childNode(withName: "weather", recursively: false) === rain, "걸을 때 비 유지")
        controller.updateWeather(.snow, reduced: false)
        let snow = controller.scene.rootNode.childNode(withName: "weather", recursively: false)
        precondition(snow != nil && snow !== rain)
        controller.update(modelID: "baby", color: "grove", mood: .held, reduced: false)
        controller.updateWeather(.snow, reduced: false)
        precondition(controller.scene.rootNode.childNode(withName: "weather", recursively: false) === snow, "들 때 눈 유지")
        controller.updateWeather(.snow, reduced: true)
        precondition(controller.scene.rootNode.childNode(withName: "weather", recursively: false) == nil, "움직임 줄이기에서 강수 중지")
        // 배고프거나 목마르면 생각 풍선이 뜨고 눈꼬리가 처진 시무룩한 눈(eyesDroop)이 된다(움직임 줄이기에서는 그대로 떠 있다). 자는 동안과 원하는 것이 없을 때는 아니다.
        func drooping() -> Bool { controller.scene.rootNode.childNode(withName: "eyesDroop", recursively: true)?.isHidden == false }
        controller.update(modelID: "baby", color: "grove", mood: .idle, reduced: true, craving: ["cricket", "water"])
        precondition(controller.effects.hasThought && drooping(), "배고플 때 생각 풍선과 시무룩한 눈")
        controller.update(modelID: "baby", color: "grove", mood: .asleep, reduced: true, craving: ["cricket", "water"])
        precondition(!controller.effects.hasThought && !drooping(), "자는 동안 생각 풍선과 시무룩한 눈 없음")
        controller.update(modelID: "baby", color: "grove", mood: .idle, reduced: true, craving: ["water"])
        precondition(controller.effects.hasThought && drooping(), "깨어나면 다시 생각 풍선과 시무룩한 눈")
        controller.update(modelID: "baby", color: "grove", mood: .idle, reduced: true)
        precondition(!controller.effects.hasThought && !drooping(), "돌본 뒤 생각 풍선과 시무룩한 눈 없음")
        // 알이 깨면 뚜껑이 열려 어두운 속만 보인다. 속에 눈을 두면 알에 눈이 붙은 것처럼 보이고, 금을 남기면 허공에 뜬다(EOLLA-390).
        precondition(PetSceneController.model("egg")?.cells.contains { $0.slot == "eye" } == false, "알에 눈 없음")
        func shows(_ part: String) -> Bool { controller.scene.rootNode.childNode(withName: part, recursively: true)?.isHidden == false }
        controller.update(modelID: "egg", color: "grove", mood: .idle, reduced: true, egg: .ready)
        precondition(shows("crack") && shows("crack2") && !shows("peek"), "깰 준비가 된 알은 금만 보임")
        controller.update(modelID: "egg", color: "grove", mood: .idle, reduced: true, egg: .hatching)
        precondition(!shows("crack") && !shows("crack2") && shows("peek"), "열린 알은 금 없이 속만 보임")
        // 들어 올리거나 다음 단계로 자라는 순간 머리가 보이던 자리에 그대로 있다(EOLLA-392).
        // 전에는 방금 만든 머리를 화면에 그린 값으로 측정해 아기와 꼬마의 몸이 위로 최대 11칸 튀었고, 떠서 헤엄치던 바다거북은 3칸 툭 떨어졌다.
        let drawer = SCNRenderer(device: nil, options: nil)
        // 걷던 펫을 누르고 바로 끌면 걷기를 멈추는 갱신과 들리는 갱신이 한 프레임에 이어서 온다(stops).
        let swaps: [(id: String, next: String?, walking: Int, stops: Bool)] = [
            ("cat-little-ragdoll", nil, 0, false), ("dog-little-poodle", nil, 0, false), ("little", nil, 0, false),
            ("cat-baby-cheese", "cat-little-cheese", 0, false), ("little", "grown-gecko", 0, false),
            ("turtle-grown-coral", nil, 1, false), ("cat-grown-russianblue", nil, 1, true)
        ]
        for (id, next, walking, stops) in swaps {
            let pet = PetSceneController()
            pet.roams = walking != 0
            pet.update(modelID: id, color: "grove", mood: .idle, reduced: false, walking: walking)
            drawer.scene = pet.scene
            drawer.pointOfView = pet.camera
            for _ in 0..<(walking == 0 ? 20 : 60) {
                RunLoop.main.run(until: Date().addingTimeInterval(1.0 / 60))
                _ = drawer.snapshot(atTime: CACurrentMediaTime(), with: CGSize(width: 8, height: 8), antialiasingMode: .none)
            }
            func head() -> SCNVector3 {
                let node = pet.scene.rootNode.childNode(withName: "head", recursively: true)!
                let (lo, hi) = node.geometry!.boundingBox
                return node.convertPosition(SCNVector3((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, (lo.z + hi.z) / 2), to: nil)
            }
            let before = head()
            if stops { pet.update(modelID: id, color: "grove", mood: .idle, reduced: false) }
            pet.update(modelID: next ?? id, color: "grove", mood: next == nil ? .held : .idle, reduced: false)
            let after = head()
            precondition(hypot(after.x - before.x, after.y - before.y) < 0.5, "들어 올리거나 자라는 순간 머리 자리 유지: \(id)")
            pet.stopRendering()
        }
        // 관리 화면은 기분만 바뀔 때 카메라 측정을 반복하지 않는다.
        let display = PetSceneController()
        display.displayOnly = true
        display.update(modelID: "baby", color: "grove", mood: .idle, reduced: true)
        display.fit(aspect: 1.2, fill: 0.8)
        let fittedScale = display.camera.camera!.orthographicScale
        let fittedPosition = display.camera.position
        display.update(modelID: "baby", color: "grove", mood: .happy, reduced: true)
        display.fit(aspect: 1.2, fill: 0.8)
        precondition(display.camera.camera!.orthographicScale == fittedScale && display.camera.position.x == fittedPosition.x && display.camera.position.y == fittedPosition.y, "기분 변경 시 구도 유지")
        display.fit(aspect: 1.2, fill: 0.4)
        precondition(display.camera.camera!.orthographicScale > fittedScale, "크기 변경 시 구도 갱신")
        display.stopRendering()
        precondition(display.scene.isPaused, "장면 해제 시 렌더링 중지")
        // 렌더러를 공유해도 색과 그림자 설정이 다음 그림으로 새지 않아야 한다.
        let portrait = PetPortrait.draw(modelID: "baby", color: "grove")
        precondition(portrait.size == NSSize(width: 308, height: 220), "도감 그림 크기 유지")
        precondition(PetPortrait.draw(modelID: "baby", color: "grove") === portrait, "같은 그림 재사용")
        let otherColor = PetPortrait.draw(modelID: "baby", color: "rose")
        let silhouette = PetPortrait.draw(modelID: "baby", color: "grove", silhouette: true)
        precondition(portrait.tiffRepresentation != otherColor.tiffRepresentation, "다른 색은 다른 그림")
        precondition(portrait.tiffRepresentation != silhouette.tiffRepresentation, "그림자와 실제 색 구분")
        precondition(PetPortrait.draw(modelID: "baby", color: "grove") === portrait, "다른 그림을 그린 뒤에도 캐시 유지")
        // 화면 없는 검증용 타이머도 일시 정지 중에는 자세를 갱신하지 않는다.
        let paused = PetSceneController()
        paused.update(modelID: "baby", color: "grove", mood: .idle, reduced: false)
        paused.pause(true)
        var nodes: [SCNNode] = []
        paused.scene.rootNode.enumerateChildNodes { node, _ in nodes.append(node) }
        let transforms = nodes.map(\.transform)
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        precondition(zip(nodes, transforms).allSatisfy { SCNMatrix4EqualToMatrix4($0.0.transform, $0.1) }, "일시 정지 중 자세 유지")
        paused.stopRendering()
        var rejectedBoundingBoxPoints = 0
        for model in PetSceneController.modelIDs.compactMap(PetSceneController.model) {
            controller.update(modelID: model.id, color: "grove", mood: .idle, reduced: true)
            _ = view.snapshot()
            var hits = 0
            for x in stride(from: 0, to: 220, by: 5) {
                for y in stride(from: 0, to: 180, by: 5) {
                    let point = NSPoint(x: x, y: y)
                    let exact = view.containsPet(at: point)
                    if exact { hits += 1 }
                    let broad = !view.hitTest(point, options: [.boundingBoxOnly: true, .ignoreHiddenNodes: true]).isEmpty
                    if broad && !exact { rejectedBoundingBoxPoints += 1 }
                }
            }
            precondition(hits > 0, "모델의 표면을 선택할 수 없음: \(model.id)")
            for point in [NSPoint(x: 1, y: 1), NSPoint(x: 219, y: 179), NSPoint(x: -1, y: 90)] {
                precondition(!view.containsPet(at: point), "투명 여백이 선택됨: \(model.id)")
            }
            print("Passed: \(model.id), \(hits) surface samples")
        }
        precondition(rejectedBoundingBoxPoints > 0, "사각 경계와 실제 표면의 차이를 확인해야 합니다")
        // 효과 노드(반짝임, 사라지는 알 껍질)는 화면을 가득 덮어도 누를 수 없다.
        let cover = SCNNode(geometry: SCNBox(width: 200, height: 200, length: 1, chamferRadius: 0))
        cover.categoryBitMask = PetEffects.effectMask
        controller.effects.root.addChildNode(cover)
        controller.update(modelID: "egg", color: "grove", mood: .idle, reduced: true)
        _ = view.snapshot()
        precondition(!view.containsPet(at: NSPoint(x: 2, y: 2)), "효과가 클릭을 가로챔")
        cover.removeFromParentNode()
        // 먹이 블록도 누를 수 없다(PetEffects.foodMask).
        let plate = FoodModel.all.first { $0.id == "food-water" }!.node()
        plate.scale = SCNVector3(60, 60, 1)
        controller.scene.rootNode.addChildNode(plate)
        _ = view.snapshot()
        precondition(!view.containsPet(at: NSPoint(x: 2, y: 2)), "먹이가 클릭을 가로챔")
        plate.removeFromParentNode()
        for child in controller.scene.rootNode.childNodes where child.camera == nil && child.light == nil { child.isHidden = true }
        _ = view.snapshot()
        for x in stride(from: 0, to: 220, by: 10) {
            for y in stride(from: 0, to: 180, by: 10) {
                precondition(!view.containsPet(at: NSPoint(x: x, y: y)), "숨긴 모델이 선택됨")
            }
        }
        print("Passed: transparent margins, hidden geometry, effects and food excluded, \(rejectedBoundingBoxPoints) bounding-box false positives rejected")
    }
}
