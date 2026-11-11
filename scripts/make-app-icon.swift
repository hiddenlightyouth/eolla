import AppKit
import SceneKit

// 알 모델을 렌더링해 앱 아이콘 원본(1024 픽셀 PNG)을 만든다. 사용법은 docs/pet-development.md를 본다.
@main
struct AppIconMaker {
    @MainActor static func main() {
        _ = NSApplication.shared
        guard CommandLine.arguments.count > 1 else { fatalError("출력 PNG 경로가 필요합니다") }
        precondition(!PetSceneController.models.isEmpty, "번들에 모델 JSON이 필요합니다")
        let controller = PetSceneController()
        controller.update(modelID: "egg", color: "grove", mood: .idle, reduced: true)
        controller.camera.camera?.orthographicScale = 12.5
        controller.camera.position.y -= 1.3
        let side: CGFloat = 1024
        let renderer = SCNRenderer(device: nil, options: nil)
        renderer.scene = controller.scene
        renderer.pointOfView = controller.camera
        let egg = renderer.snapshot(atTime: 0, with: CGSize(width: side, height: side), antialiasingMode: .multisampling4X)

        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(side), pixelsHigh: Int(side), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = NSSize(width: side, height: side)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        // macOS 아이콘 격자: 1024 캔버스 안의 824 둥근 사각형.
        let plate = NSRect(x: 100, y: 100, width: 824, height: 824)
        let shape = NSBezierPath(roundedRect: plate, xRadius: 186, yRadius: 186)
        shape.addClip()
        NSGradient(starting: NSColor(srgbRed: 0.17, green: 0.19, blue: 0.20, alpha: 1), ending: NSColor(srgbRed: 0.07, green: 0.08, blue: 0.09, alpha: 1))!.draw(in: plate, angle: -90)
        // 알 아래의 옅은 바닥 그림자.
        NSColor.black.withAlphaComponent(0.35).setFill()
        NSBezierPath(ovalIn: NSRect(x: 372, y: 262, width: 280, height: 40)).fill()
        egg.draw(in: NSRect(x: 100, y: 100, width: 824, height: 824), from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        print("Wrote \(CommandLine.arguments[1])")
    }
}
