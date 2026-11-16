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
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ZStack {
            // 투명도 줄이기나 대비 증가를 켜면 뒤 화면이 비치지 않는 불투명한 바탕으로 바꿔 글자 대비를 일정하게 둔다.
            if reduceTransparency || contrast == .increased {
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
