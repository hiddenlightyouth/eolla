// 피그마와 문서용 그림 도구. 사용법은 docs/pet-development.md "그림 도구" 절.
import AppKit
import SceneKit
// 인자: 출력 폴더, "모델:색" 여러 개. 투명 배경 400x400.
@main
struct One {
    @MainActor static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let out = CommandLine.arguments[1]
        let cell = CGSize(width: 400, height: 400)
        for item in CommandLine.arguments.dropFirst(2) {
            // 색 이름에 콜론이 들어갈 수 있다(유료 알 "paid:corgi/red"). 그때 파일 이름은 "egg-corgi-red"처럼 붙인다. 색은 "종/털색"으로 준다.
            let p = item.split(separator: ":").map(String.init)
            let color = p.dropFirst().joined(separator: ":")
            let name = p.count > 2 ? "\(p[0])-\(p[2].replacingOccurrences(of: "/", with: "-"))" : p[0]
            let c = PetSceneController()
            c.update(modelID: p[0], color: color, mood: .idle, reduced: true)
            // SCALE가 있으면 모든 모델을 같은 배율로 그린다(단계마다 자라는 크기가 그대로 보이게). 없으면 칸에 맞춰 채운다.
            if let scale = ProcessInfo.processInfo.environment["SCALE"].flatMap(Double.init) { c.frame(scale: CGFloat(scale), height: CGFloat(scale) * 0.42) } else { c.fit(aspect: 1, fill: 0.8) }
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            let r = SCNRenderer(device: nil, options: nil); r.scene = c.scene; r.pointOfView = c.camera
            let img = r.snapshot(atTime: CACurrentMediaTime(), with: cell, antialiasingMode: .multisampling4X)
            try! NSBitmapImageRep(data: img.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
        }
    }
}