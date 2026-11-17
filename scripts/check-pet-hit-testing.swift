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
        // 날씨 입자는 들기와 자세 교체에도 같은 노드를 유지한다.
        controller.update(modelID: "baby", color: "grove", mood: .rainy, reduced: false)
        controller.updateWeather(.rain, reduced: false)
        let rain = controller.effects.root.childNode(withName: "weather", recursively: false)
        precondition(rain != nil)
        controller.update(modelID: "baby", color: "grove", mood: .held, reduced: false)
        controller.updateWeather(.rain, reduced: false)
        precondition(controller.effects.root.childNode(withName: "weather", recursively: false) === rain, "들 때 비 유지")
        controller.update(modelID: "baby", color: "grove", mood: .idle, reduced: false, walking: 1)
        controller.updateWeather(.rain, reduced: false)
        precondition(controller.effects.root.childNode(withName: "weather", recursively: false) === rain, "걸을 때 비 유지")
        controller.updateWeather(.snow, reduced: false)
        let snow = controller.effects.root.childNode(withName: "weather", recursively: false)
        precondition(snow != nil && snow !== rain)
        controller.update(modelID: "baby", color: "grove", mood: .held, reduced: false)
        controller.updateWeather(.snow, reduced: false)
        precondition(controller.effects.root.childNode(withName: "weather", recursively: false) === snow, "들 때 눈 유지")
        controller.updateWeather(.snow, reduced: true)
        precondition(controller.effects.root.childNode(withName: "weather", recursively: false) == nil, "움직임 줄이기에서 강수 중지")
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
