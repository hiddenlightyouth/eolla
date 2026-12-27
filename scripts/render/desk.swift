// 피그마와 문서용 그림 도구. 사용법은 docs/pet-development.md "그림 도구" 절.
import AppKit
import SceneKit

// 키보드에 반응하기 점검표(EOLLA-355). 인자: 출력 PNG, 모델들(쉼표), 순간들(쉼표, 기본 rest,left,right,doze).
// rest는 손을 내려놓은 모습, left와 right는 치는 순간, up은 다음 키를 기다리는 순간, doze는 책상 앞에서 조는 모습, still은 움직임 줄이기다.
// 바탕화면 창과 같은 비율(220x180)과 구도로 그린다. LEFT=1이면 왼쪽을 본다. WEAR=아이템 id를 주면 입힌다. ZOOM=1이면 두 배로 그린다.
@main
struct DeskSheet {
    @MainActor static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let env = ProcessInfo.processInfo.environment, args = CommandLine.arguments
        let models = args[2].split(separator: ",").map(String.init)
        let moments = (args.count > 3 ? args[3] : "rest,left,right,doze").split(separator: ",").map(String.init)
        if env["LEFT"] != nil { PetSceneController.debugFacing = -1 }
        let zoom: CGFloat = env["ZOOM"] != nil ? 2 : 1
        let cell = CGSize(width: 220 * zoom, height: 180 * zoom)
        let columns = models.count > 6 ? 2 : 1, rows = (models.count + columns - 1) / columns
        let size = NSSize(width: cell.width * CGFloat(moments.count * columns), height: (cell.height + 14) * CGFloat(rows))
        let image = NSImage(size: size)
        var frames: [(NSImage, NSRect, String)] = []
        // 장면마다 따로 돌므로 한꺼번에 만들고 같이 기다린다.
        var scenes: [(PetSceneController, String, String, Int, Int)] = []
        for (index, model) in models.enumerated() {
            for (column, moment) in moments.enumerated() {
                let c = PetSceneController()
                let base = model.split(separator: "-").last.map(String.init) ?? ""
                let color = PetContent.species(base)?.colors?.first.map { "\(base)/\($0.id)" } ?? (PetContent.species("gecko")?.colors?.first.map { "gecko/\($0.id)" } ?? PetPalette.defaultID)
                if let wear = env["WEAR"] { c.dress(wear.split(separator: "+").compactMap { id in PetOutfits.find(String(id)).map { PetWornOutfit(item: $0.id, size: $0.size) } }) }
                var keys: UInt32 = 0
                let start = CACurrentMediaTime() + 2
                // 치는 순간: 1초에 5번쯤 친다. 멈춘 순간은 치지 않는다.
                c.keyCounter = {
                    guard moment != "rest", moment != "doze", CACurrentMediaTime() > start else { return keys }
                    keys = UInt32((CACurrentMediaTime() - start) * 5)
                    return keys
                }
                let doze = moment == "doze"
                c.update(modelID: model, color: color, mood: doze ? .sleepy : .idle, reduced: moment == "still", work: doze ? .dozing : .desk)
                c.frame(scale: PetSceneController.viewScale(model), height: PetSceneController.viewHeight(model))
                scenes.append((c, model, moment, index, column))
            }
        }
        // 책상을 펴는 동작(SCNAction)은 그려야 진행되므로 작게 그리며 기다린다.
        let renderers = scenes.map { item -> SCNRenderer in
            let r = SCNRenderer(device: nil, options: nil)
            r.scene = item.0.scene
            r.pointOfView = item.0.camera
            return r
        }
        let ready = Date().addingTimeInterval(3.05)
        while Date() < ready {
            for r in renderers { _ = r.snapshot(atTime: CACurrentMediaTime(), with: CGSize(width: 8, height: 8), antialiasingMode: .none) }
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        for (r, (c, model, moment, index, column)) in zip(renderers, scenes) {
            // 치는 순간은 손이 내려간 때와 들린 때를 골라 찍는다.
            if ["left", "right", "up"].contains(moment) {
                let end = Date().addingTimeInterval(1.5)
                while Date() < end {
                    RunLoop.main.run(until: Date().addingTimeInterval(0.008))
                    let phase = c.deskPhase
                    if moment == "left", phase.down, phase.hand == 0, phase.age > 0.05 { break }
                    if moment == "right", phase.down, phase.hand == 1, phase.age > 0.05 { break }
                    if moment == "up", !phase.down, phase.age > 0.16 { break }
                }
            }
            let shot = r.snapshot(atTime: CACurrentMediaTime(), with: CGSize(width: cell.width * 2, height: cell.height * 2), antialiasingMode: .multisampling4X)
            let row = index / columns, group = index % columns
            frames.append((shot, NSRect(x: cell.width * CGFloat(group * moments.count + column), y: size.height - (cell.height + 14) * CGFloat(row + 1), width: cell.width, height: cell.height), "\(model) \(moment)"))
        }
        image.lockFocus()
        NSColor(white: 0.86, alpha: 1).setFill()
        NSRect(origin: .zero, size: size).fill()
        for (shot, rect, label) in frames {
            shot.draw(in: rect)
            NSColor(white: 0.7, alpha: 1).setStroke()
            NSBezierPath.stroke(rect)
            label.draw(at: NSPoint(x: rect.minX + 4, y: rect.maxY), withAttributes: [.font: NSFont.systemFont(ofSize: 9), .foregroundColor: NSColor.black])
        }
        image.unlockFocus()
        try! NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[1]))
    }
}
