// 피그마와 문서용 그림 도구. 사용법은 docs/pet-development.md "그림 도구" 절.
import AppKit
import SceneKit

// 모델 이름에서 종을 찾아 그 종의 첫 털색 이름("종/털색")을 돌려준다. 도마뱀 공용 아기, 꼬마는 볏도마뱀붙이 색.
@MainActor func sceneColor(_ model: String) -> String {
    let parts = model.replacingOccurrences(of: "-walk", with: "").replacingOccurrences(of: "-sleep", with: "").split(separator: "-").map(String.init)
    let species = PetContent.species(parts.last ?? "") != nil ? parts.last! : "gecko"
    return PetContent.species(species)?.colors?.first.map { "\(species)/\($0.id)" } ?? PetPalette.defaultID
}

// 모션 점검표. 행은 모델, 열은 상태. 인자: 출력 PNG, 모델들(쉼표).
@main
struct Audit {
    @MainActor static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let models = CommandLine.arguments[2].split(separator: ",").map(String.init)
        let cell = CGSize(width: 300, height: 230)
        let states: [(String, PetMood, Int, PetWork?)] = [("앉기", .idle, 0, nil), ("걷기", .idle, 1, nil), ("졸기", .sleepy, 0, nil), ("푹 자기", .asleep, 0, nil), ("들림", .held, 0, nil), ("인사", .happy, 0, nil), ("더위", .warm, 0, nil), ("낯가림", .shy, 0, nil), ("맥북", .idle, 0, .typing)]
        let labelW: CGFloat = 190, headH: CGFloat = 40
        let size = NSSize(width: labelW + cell.width * CGFloat(states.count), height: headH + cell.height * CGFloat(models.count))
        func spin(_ s: Double, _ c: PetSceneController) {
            for _ in 0..<Int(s * 10) { let r = SCNRenderer(device: nil, options: nil); r.scene = c.scene; r.pointOfView = c.camera; _ = r.snapshot(atTime: CACurrentMediaTime(), with: CGSize(width: 8, height: 8), antialiasingMode: .none); RunLoop.main.run(until: Date().addingTimeInterval(0.1)) }
        }
        var tiles: [[NSImage]] = []
        for model in models {
            var row: [NSImage] = []
            for (_, mood, walking, work) in states {
                let c = PetSceneController()
                c.update(modelID: model, color: sceneColor(model), mood: .idle, reduced: false)
                c.frame(scale: PetSceneController.viewScale(model), height: PetSceneController.viewHeight(model))
                spin(0.2, c)
                c.update(modelID: model, color: sceneColor(model), mood: mood, reduced: false, walking: walking, work: work)
                c.frame(scale: PetSceneController.viewScale(model), height: PetSceneController.viewHeight(model))
                spin(mood == .happy ? 0.25 : 1.1, c)
                let r = SCNRenderer(device: nil, options: nil); r.scene = c.scene; r.pointOfView = c.camera
                row.append(r.snapshot(atTime: CACurrentMediaTime(), with: cell, antialiasingMode: .multisampling4X))
            }
            tiles.append(row)
        }
        let img = NSImage(size: size); img.lockFocus()
        NSColor(srgbRed: 0.965, green: 0.969, blue: 0.976, alpha: 1).setFill(); NSRect(origin: .zero, size: size).fill()
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 18, weight: .semibold), .foregroundColor: NSColor(white: 0.15, alpha: 1)]
        for (j, s) in states.enumerated() { (s.0 as NSString).draw(at: NSPoint(x: labelW + CGFloat(j) * cell.width + 12, y: size.height - 30), withAttributes: attrs) }
        for (i, model) in models.enumerated() {
            let y = size.height - headH - CGFloat(i + 1) * cell.height
            (model as NSString).draw(at: NSPoint(x: 12, y: y + cell.height / 2), withAttributes: attrs)
            for (j, tile) in tiles[i].enumerated() {
                tile.draw(in: NSRect(x: labelW + CGFloat(j) * cell.width, y: y, width: cell.width, height: cell.height))
                NSColor(white: 0, alpha: 0.08).setStroke(); NSBezierPath(rect: NSRect(x: labelW + CGFloat(j) * cell.width, y: y, width: cell.width, height: cell.height)).stroke()
            }
        }
        img.unlockFocus()
        try! NSBitmapImageRep(data: img.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
    }
}
