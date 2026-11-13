// 피그마와 문서용 그림 도구. 사용법은 docs/pet-development.md "그림 도구" 절.
import AppKit
import SceneKit

// 모델 이름에서 종을 찾아 그 종의 첫 털색 이름("종/털색")을 돌려준다. 도마뱀 공용 아기, 꼬마는 볏도마뱀붙이 색.
@MainActor func sceneColor(_ model: String) -> String {
    let parts = model.replacingOccurrences(of: "-walk", with: "").replacingOccurrences(of: "-sleep", with: "").split(separator: "-").map(String.init)
    let species = PetContent.species(parts.last ?? "") != nil ? parts.last! : "gecko"
    return PetContent.species(species)?.colors?.first.map { "\(species)/\($0.id)" } ?? PetPalette.defaultID
}

// 움직임 점검표: 먹기(좋아하는 음식이 떨어진 뒤 0.6초에서 4초까지 다섯 순간)와 걷기(다리가 번갈아 움직이는 세 순간).
// QUIRK=1을 주면 대신 품종 버릇 동작을 다섯 순간(길이의 10%, 30%, 50%, 70%, 90%)으로 찍는다.
// 행은 모델, 열은 순간. 인자: 출력 PNG, 모델들(쉼표). `-D DEBUG`로 컴파일한다.
@main
struct Motion {
    @MainActor static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let models = CommandLine.arguments[2].split(separator: ",").map(String.init)
        let cell = CGSize(width: 260, height: 210)
        let mealTimes = [0.6, 1.4, 2.2, 3.0, 4.0]
        let walkTimes = [0.15, 0.35, 0.55]
        let quirkMode = ProcessInfo.processInfo.environment["QUIRK"] != nil
        let quirkFractions = [0.1, 0.3, 0.5, 0.7, 0.9]
        let labels = quirkMode ? ["앉기"] + quirkFractions.map { "버릇 \(Int($0 * 100))%" } : mealTimes.map { "먹기 \($0)초" } + walkTimes.map { "걷기 \($0)초" }
        let labelW: CGFloat = 190, headH: CGFloat = 40
        let size = NSSize(width: labelW + cell.width * CGFloat(labels.count), height: headH + cell.height * CGFloat(models.count))
        func run(_ seconds: Double, _ c: PetSceneController) {
            let end = Date().addingTimeInterval(seconds)
            while Date() < end {
                let r = SCNRenderer(device: nil, options: nil); r.scene = c.scene; r.pointOfView = c.camera
                _ = r.snapshot(atTime: CACurrentMediaTime(), with: CGSize(width: 8, height: 8), antialiasingMode: .none)
                RunLoop.main.run(until: Date().addingTimeInterval(0.03))
            }
        }
        func shot(_ c: PetSceneController) -> NSImage {
            let r = SCNRenderer(device: nil, options: nil); r.scene = c.scene; r.pointOfView = c.camera
            return r.snapshot(atTime: CACurrentMediaTime(), with: cell, antialiasingMode: .multisampling4X)
        }
        var tiles: [[NSImage]] = []
        for model in models {
            var row: [NSImage] = []
            if quirkMode {
                let q = PetSceneController()
                q.update(modelID: model, color: sceneColor(model), mood: .idle, reduced: false)
                q.frame(scale: PetSceneController.viewScale(model), height: PetSceneController.viewHeight(model))
                run(0.5, q)
                row.append(shot(q))
                let length = PetSceneController.model(model)?.quirk.flatMap { PetSceneController.quirkLength[$0] } ?? 1
                q.playQuirk()
                var last = 0.0
                for f in quirkFractions { run(f * length - last, q); last = f * length; row.append(shot(q)) }
                tiles.append(row)
                continue
            }
            // 종족의 좋아하는 음식(없으면 첫 음식)을 먹인다.
            let species = model.split(separator: "-").last.map(String.init) ?? ""
            let family = PetContent.family(of: species) ?? PetContent.family(model.hasPrefix("cat") ? "cat" : model.hasPrefix("dog") ? "dog" : "lizard")
            let food = family?.diet?.favorites?[species] ?? family?.diet?.eats.first ?? "water"
            let c = PetSceneController()
            c.update(modelID: model, color: sceneColor(model), mood: .idle, reduced: false)
            c.frame(scale: PetSceneController.viewScale(model), height: PetSceneController.viewHeight(model))
            run(0.3, c)
            c.update(modelID: model, color: sceneColor(model), mood: .idle, reduced: false, meal: PetMeal(id: 1, food: food, reaction: .favorite, variant: 0, side: 1))
            var last = 0.0
            for t in mealTimes { run(t - last, c); last = t; row.append(shot(c)) }
            let w = PetSceneController()
            w.update(modelID: model, color: sceneColor(model), mood: .idle, reduced: false)
            w.frame(scale: PetSceneController.viewScale(model), height: PetSceneController.viewHeight(model))
            run(0.3, w)
            w.update(modelID: model, color: sceneColor(model), mood: .idle, reduced: false, walking: 1)
            last = 0
            for t in walkTimes { run(t - last, w); last = t; row.append(shot(w)) }
            tiles.append(row)
        }
        let img = NSImage(size: size); img.lockFocus()
        NSColor(srgbRed: 0.965, green: 0.969, blue: 0.976, alpha: 1).setFill(); NSRect(origin: .zero, size: size).fill()
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 18, weight: .semibold), .foregroundColor: NSColor(white: 0.15, alpha: 1)]
        for (j, s) in labels.enumerated() { (s as NSString).draw(at: NSPoint(x: labelW + CGFloat(j) * cell.width + 12, y: size.height - 30), withAttributes: attrs) }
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
