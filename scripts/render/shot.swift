// 피그마와 문서용 그림 도구. 사용법은 docs/pet-development.md "그림 도구" 절.
import SwiftUI
import AppKit
import SceneKit

// SwiftUI 화면을 PNG로 (확인용). 3D 장면은 cacheDisplay가 그리지 못하므로 SCNView마다 snapshot을 그 자리에 덧그린다.
@MainActor
func shoot<V: View>(_ view: V, size: NSSize, to path: String, wait: Double = 2) {
    NSApp.setActivationPolicy(.prohibited)
    let hosting = NSHostingView(rootView: view)
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = hosting
    window.appearance = NSAppearance(named: .darkAqua)
    window.backgroundColor = NSColor(red: 0.09, green: 0.10, blue: 0.11, alpha: 1)
    // 화면 밖, 거의 투명하게 띄워 사용자 화면에 보이지 않게 한다.
    window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
    window.alphaValue = 0.01
    window.orderFrontRegardless()
    RunLoop.main.run(until: Date().addingTimeInterval(wait))
    hosting.layoutSubtreeIfNeeded()
    let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds)!
    hosting.cacheDisplay(in: hosting.bounds, to: rep)
    let image = NSImage(size: hosting.bounds.size)
    image.addRepresentation(rep)
    let out = NSImage(size: hosting.bounds.size)
    out.lockFocus()
    NSColor(red: 0.09, green: 0.10, blue: 0.11, alpha: 1).setFill(); NSRect(origin: .zero, size: out.size).fill()
    image.draw(at: .zero, from: .zero, operation: .sourceOver, fraction: 1)
    func walk(_ v: NSView) {
        if let scn = v as? SCNView, !scn.isHiddenOrHasHiddenAncestor, scn.bounds.width > 1 {
            let frame = scn.convert(scn.bounds, to: hosting)
            let flipped = hosting.isFlipped ? NSRect(x: frame.minX, y: hosting.bounds.height - frame.maxY, width: frame.width, height: frame.height) : frame
            scn.snapshot().draw(in: flipped)
        }
        v.subviews.forEach(walk)
    }
    walk(hosting)
    out.unlockFocus()
    try! NSBitmapImageRep(data: out.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}