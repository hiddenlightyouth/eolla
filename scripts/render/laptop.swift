// 피그마와 문서용 그림 도구. 사용법은 docs/pet-development.md "그림 도구" 절.
import AppKit
import SceneKit

// 맥북 보기 그림. 인자: 출력 폴더, "모델:작업:이름" 여러 개(작업은 typing, fast, thinking, stretch, open).
// open은 맥북을 막 꺼낸 순간(뚜껑 열기 전)이다. 바탕화면 구도로 352x254 PNG를 그린다.
@main
struct LaptopShots {
    @MainActor static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let out = CommandLine.arguments[1]
        func spin(_ s: Double, _ c: PetSceneController) {
            for _ in 0..<Int(s * 10) { let r = SCNRenderer(device: nil, options: nil); r.scene = c.scene; r.pointOfView = c.camera; _ = r.snapshot(atTime: CACurrentMediaTime(), with: CGSize(width: 8, height: 8), antialiasingMode: .none); RunLoop.main.run(until: Date().addingTimeInterval(0.1)) }
        }
        for item in CommandLine.arguments.dropFirst(2) {
            let p = item.split(separator: ":").map(String.init)
            let model = p[0], open = p[1] == "open", work = PetWork(rawValue: open ? "typing" : p[1])
            let c = PetSceneController()
            c.update(modelID: model, color: "grove", mood: .idle, reduced: false)
            c.frame(scale: PetSceneController.viewScale(model), height: PetSceneController.viewHeight(model))
            spin(0.2, c)
            c.update(modelID: model, color: "grove", mood: .idle, reduced: false, work: work)
            c.frame(scale: PetSceneController.viewScale(model), height: PetSceneController.viewHeight(model))
            spin(open ? 0.12 : 1.5, c)
            let r = SCNRenderer(device: nil, options: nil); r.scene = c.scene; r.pointOfView = c.camera
            let img = r.snapshot(atTime: CACurrentMediaTime(), with: CGSize(width: 704, height: 508), antialiasingMode: .multisampling4X)
            try! NSBitmapImageRep(data: img.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(p[2]).png"))
        }
    }
}
