import AppKit
import SceneKit

@main
struct PetHitChecks {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(PetSceneController.models.count == 13, "검증 번들에 모델 JSON이 필요합니다")
        let controller = PetSceneController()
        let view = PetSCNView(frame: NSRect(x: 0, y: 0, width: 220, height: 180))
        view.scene = controller.scene
        view.pointOfView = controller.camera
        view.backgroundColor = .clear
        var rejectedBoundingBoxPoints = 0
        for model in PetSceneController.models {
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
        for child in controller.scene.rootNode.childNodes where child.camera == nil && child.light == nil { child.isHidden = true }
        _ = view.snapshot()
        for x in stride(from: 0, to: 220, by: 10) {
            for y in stride(from: 0, to: 180, by: 10) {
                precondition(!view.containsPet(at: NSPoint(x: x, y: y)), "숨긴 모델이 선택됨")
            }
        }
        print("Passed: transparent margins, hidden geometry, \(rejectedBoundingBoxPoints) bounding-box false positives rejected")
    }
}
