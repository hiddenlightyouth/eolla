import AppKit
import SwiftUI

// 데스크톱의 실제 내용을 창 뒤에서 흐리게 합성한다.
struct HabitatBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = HabitatEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

private final class HabitatEffectView: NSVisualEffectView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        window.isOpaque = false
        window.backgroundColor = .clear
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .darkAqua)
    }
}

struct HabitatSurface: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            if reduceTransparency {
                HabitatStyle.paper
            } else {
                HabitatBackdrop()
                Color.black.opacity(0.62)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

#Preview { HabitatSurface().frame(width: 400, height: 300) }
#Preview("창 뒤 재질") { HabitatBackdrop().frame(width: 400, height: 300) }
