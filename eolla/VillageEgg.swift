import AppKit
import SceneKit
import simd
import SwiftUI

// 분수 위에 도착한 새 알(docs/feature-village.md). 받을 수 있는 동안 분수 맨 위의 짚 둥지에 앉아 있고 그 위에 팻말이 떠 있다(사용자 요청, 2026-12-28).
// 전에는 오른쪽 위 버튼 밑의 알림 칸이었다. 알이나 팻말을 누르면 알이 폴짝 뛰어내려 지금 펫이 된다(VillageWorld.hop).
// 그리는 스레드에서만 쓴다. 팻말은 화면의 버튼과 같은 판이라 메인 스레드에서 그려 온 그림을 붙인다(VillageEggSign).
nonisolated final class VillageNest: @unchecked Sendable {
    typealias V2 = SIMD2<Float>
    typealias V3 = SIMD3<Float>

    // 팻말의 판과 그 밑의 꼬리. 커서를 올리면 hover로 바뀐다. 두 그림은 크기가 같다.
    struct Sign: @unchecked Sendable {
        struct Look { let board: CGImage, tail: CGImage }
        let idle: Look, hover: Look
        // 판의 크기(pt). 그림에는 둘레로 margin만큼 빈 자리가 더 있다.
        var size: V2 { V2(Float(idle.board.width), Float(idle.board.height)) / 2 - V2(repeating: Self.margin * 2) }
        static let margin: Float = 1
    }
    // 팻말이 놓인 자리(보기의 왼쪽 위에서 센 pt). tail은 꼬리 끝의 가로 자리이고, above면 알이 팻말보다 위에 있어 꼬리가 위로 난다.
    struct Spot { var board: CGRect; var tail: Float; var above: Bool }

    // 둥지가 놓이는 분수 맨 위와 알이 앉는 자리.
    private static let base = VillagePlan.fountain + V3(0, 15, 0)
    static let seat = base + V3(0, 1.5, 0)
    // 알의 몸 가운데와 머리 끝.
    var middle: V3 { Self.seat + V3(0, tall * 0.55, 0) }
    var head: V3 { Self.seat + V3(0, tall + 2, 0) }
    private var tall: Float { (body?.cast.height ?? 13) * VillageSize.base }

    // 둥지와 알, 화면에 붙는 팻말.
    let node = SCNNode()
    let sign = SCNNode()
    private let egg = SCNNode()
    private let board = SCNNode(geometry: SCNPlane(width: 1, height: 1))
    private let tail = SCNNode(geometry: SCNPlane(width: 1, height: 1))
    private let paints = [VillageNest.flat(), VillageNest.flat()]
    private var looks: Sign?

    private(set) var folk: VillageFolk?
    private var body: VillageBody?
    private var grown: Float = 1
    // 받아 간 알이 둥지를 떠날 때까지 남은 시간. 그 뒤에 둥지가 사라진다.
    private var leaving: Float?
    private var glint: Float = 1
    private var veil: Float = 1
    private var shown: Float = 0
    private var hovered = false

    init(shade: VillageShade) {
        let straw = SCNNode(geometry: Self.straw().geometry(shade.solid))
        node.simdPosition = Self.base
        egg.simdPosition = Self.seat - Self.base
        egg.simdScale = V3(repeating: VillageSize.base)
        node.addChildNode(straw)
        node.addChildNode(egg)
        node.isHidden = true
        for (child, paint) in zip([board, tail], paints) {
            child.geometry?.firstMaterial = paint
            child.castsShadow = false
            sign.addChildNode(child)
        }
        // 이름표(61)와 별(70)보다도 앞에 보인다. 꼬리는 판의 테두리를 덮는다.
        board.renderingOrder = 80
        tail.renderingOrder = 81
        sign.isHidden = true
    }

    private static func flat() -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.isDoubleSided = true
        material.readsFromDepthBuffer = false
        material.writesToDepthBuffer = false
        material.blendMode = .alpha
        return material
    }

    // 짚으로 엮은 둥지. 가운데가 움푹하고 가장자리에 짚 몇 가닥이 삐져나온다.
    private static func straw() -> VillageMesh {
        let n = 11, c = Float(n - 1) / 2
        var b = VillageBlocks(n, 3, n, unit: 1.5)
        let straws = [0xE7BE6E, 0xD6A653, 0xF3D492].map { b.paint(.init($0, .plain, .still, grain: 0.03)) }
        for y in 0..<3 {
            for z in 0..<n {
                for x in 0..<n {
                    let r = simd_length(V2(Float(x) - c, Float(z) - c)), pick = VillageNoise.hash(x * 5 + y, z * 3, 71)
                    let (low, high): (Float, Float) = [(0, 5), (3, 5.5), (3.5, 5)][y]
                    guard r >= low, r < high, y < 2 || pick > 0.22 else { continue }
                    b[x, y, z] = straws[Int(VillageNoise.hash(x, z * 7 + y, 72) * 2.99)]
                }
            }
        }
        var mesh = b.mesh()
        for index in 0..<7 {
            let a = Float(index) * 0.9 + 0.3, turn = simd_quatf(angle: a, axis: V3(0, 1, 0)) * simd_quatf(angle: index % 2 == 0 ? 0.22 : -0.16, axis: V3(0, 0, 1))
            mesh.box(at: V3(cos(-a) * 7.4, 3.2 + Float(index % 3) * 0.5, sin(-a) * 7.4), size: V3(4.6, 0.6, 0.6), paint: .init(index % 2 == 0 ? 0xF3D492 : 0xD6A653, .plain, .still, grain: 0), turn: turn)
        }
        return mesh
    }

    // MARK: 알이 오고 가기

    // 알이 앉아 있어 누를 수 있는지. waiting이면 몸을 아직 굽는 중이다.
    var ready: Bool { folk != nil && body != nil && leaving == nil }
    var waiting: Bool { folk != nil && body == nil }
    func holds(_ id: UUID) -> Bool { folk?.id == id && body != nil }

    // 앉을 알이 정해졌다. 몸이 오면 sit으로 앉는다. nil이면 알이 지나갔다.
    func expect(_ next: VillageFolk?) {
        if let next, let folk, folk.id == next.id, folk.looksLike(next), leaving == nil { self.folk = next; return }
        body?.root.removeFromParentNode()
        (folk, body, leaving) = (next, nil, nil)
        node.isHidden = true
    }

    // fresh면 보고 있는 동안 온 알이다. 톡 나타난다.
    func sit(_ cast: VillageCast, fresh: Bool) {
        guard let folk else { return }
        let next = VillageBody(cast)
        next.crack(folk.cracks)
        egg.addChildNode(next.root)
        body = next
        grown = fresh ? 0 : 1
        node.isHidden = false
    }

    // 받아 간 알의 몸이 마을에 섰다. 여기 있던 알은 감추고, 뛰어내릴 때까지만 둥지를 둔다.
    func leave(after wait: Float) {
        egg.isHidden = true
        leaving = wait
    }

    private func clear() {
        expect(nil)
        egg.isHidden = false
        grown = 1
    }

    // MARK: 한 프레임

    // 알은 가끔 흔들리고 둘레에 금빛이 하나씩 떠오른다. away면 주인공을 가리고 있어 비켜난다. 옅게 두면 카메라 코앞이라 유리 덩어리처럼 보인다.
    func step(_ dt: Float, clock: Double, calm: Bool, away: Bool, sparks: VillageSparks) {
        guard folk != nil, let body else { return }
        if let left = leaving {
            leaving = left - dt
            grown = min(1, max(0, 1 + (left - dt) / 0.25))
            if grown <= 0 { clear(); return }
        } else if grown < 1 { grown = min(1, grown + dt / 0.42) }
        let pop = leaving != nil ? grown : grown < 1 ? 1 + 2.4 * pow(grown - 1, 3) + 1.4 * pow(grown - 1, 2) : 1
        node.simdScale = V3(repeating: max(0.01, pop))
        veil = dt == 0 || calm ? (away ? 0 : 1) : min(1, max(0, veil + (away ? -dt : dt) / 0.18))
        if node.isHidden != (veil == 0) { node.isHidden = veil == 0 }
        if abs(Float(node.opacity) - veil) > 0.004 { node.opacity = CGFloat(veil) }
        var cue = VillageCue()
        cue.calm = calm
        body.step(cue, now: calm ? 0 : clock * 1.5, dt: calm ? 0 : dt) { _ in 0 }
        guard !calm, !away, leaving == nil, dt > 0 else { return }
        glint -= dt
        guard glint <= 0 else { return }
        glint = .random(in: 0.45...1.1)
        let a = Float.random(in: 0...(2 * .pi))
        sparks.emit(.star, at: Self.seat + V3(cos(a) * 8.6, .random(in: 2...12), sin(a) * 8.6), speed: V3(0, 5, 0), size: 2.3, life: 0.95)
    }

    // MARK: 팻말

    // 팻말의 꼬리: 가로와, 판에 겹치는 만큼을 뺀 세로(pt).
    static let tail = V2(18, 8)

    // 알의 머리(head)가 화면에 놓인 자리 위에 팻말 자리를 정한다. 창 밖으로 나가지 않고, 같은 세로줄에 놓인 위아래의 글과 버튼(covers) 사이에 둔다. middle은 알의 몸 가운데가 놓인 높이다.
    static func spot(_ size: V2, over head: V2, middle: Float, window: V2, covers: [CGRect]) -> Spot {
        let edge: Float = 12, x = (min(window.x - edge - size.x, max(edge, head.x - size.x / 2))).rounded()
        var top: Float = 44, bottom = window.y - edge
        for cover in covers where Float(cover.maxX) > x - 6 && Float(cover.minX) < x + size.x + 6 {
            if Float(cover.midY) < window.y / 2 { top = max(top, Float(cover.maxY) + 12) } else { bottom = min(bottom, Float(cover.minY) - 12) }
        }
        let y = max(top, min(bottom - size.y, head.y - tail.y - size.y)).rounded()
        return Spot(board: CGRect(x: CGFloat(x), y: CGFloat(y), width: CGFloat(size.x), height: CGFloat(size.y)),
                    tail: min(x + size.x - 20, max(x + 20, head.x)).rounded(), above: middle < y)
    }

    func wear(_ next: Sign) {
        looks = next
        paint()
    }
    func hover(_ on: Bool) {
        guard on != hovered else { return }
        hovered = on
        paint()
    }
    private func paint() {
        guard let looks else { return }
        let look = hovered ? looks.hover : looks.idle
        for (paint, image) in zip(paints, [look.board, look.tail]) { paint.diffuse.contents = image }
    }
    var size: V2? { looks?.size }

    // 화면의 버튼과 같은 빛을 받는다(VillageLight.tint).
    func shine(_ tint: SIMD3<Double>) {
        for paint in paints { paint.multiply.contents = NSColor(srgbRed: tint.x, green: tint.y, blue: tint.z, alpha: 1) }
    }

    // 팻말을 카메라 바로 앞에 화면 크기 그대로 붙인다. 화면의 점에 맞춰 놓아 글이 번지지 않는다. unit은 카메라에서 한 칸 떨어진 곳에서 1pt가 차지하는 길이다.
    func hang(_ spot: Spot?, window: V2, unit: Float, eye: V3, facing: simd_quatf, dt: Float) {
        shown = spot == nil ? 0 : dt == 0 ? 1 : min(1, shown + dt / 0.18)
        let hidden = shown <= 0
        if sign.isHidden != hidden { sign.isHidden = hidden }
        guard let spot else { return }
        let far: Float = 30, scale = unit * far, rise = (1 - VillageActor.ease(shown)) * 8
        func put(_ child: SCNNode, _ rect: CGRect, flip: Bool = false) {
            child.simdPosition = V3((Float(rect.midX) - window.x / 2) * scale, (window.y / 2 - Float(rect.midY) - rise) * scale, 0)
            child.simdScale = V3(Float(rect.width) * scale, Float(rect.height) * scale * (flip ? -1 : 1), 1)
        }
        sign.simdPosition = eye + facing.act(V3(0, 0, -far))
        sign.simdOrientation = facing
        sign.opacity = CGFloat(shown)
        put(board, spot.board.insetBy(dx: -CGFloat(Sign.margin), dy: -CGFloat(Sign.margin)))
        // 꼬리의 첫 줄은 판의 테두리와 겹친다.
        let dot: CGFloat = 1, width = CGFloat(Self.tail.x), height = CGFloat(Self.tail.y) + dot
        put(tail, CGRect(x: CGFloat(spot.tail) - width / 2, y: spot.above ? spot.board.minY - height + dot : spot.board.maxY - dot, width: width, height: height), flip: spot.above)
    }
}

// MARK: 팻말과 표시

// 새 알 위에 뜨는 팻말. 화면의 버튼과 같은 블록이고, 커서를 올리면 등불빛이 되며 누르면 할 일을 보인다. 이 그림을 마을 안에 세운다(VillageNest).
struct VillageEggSign: View {
    var hovered = false
    @Environment(\.petGround) private var ground

    var body: some View {
        // 두 글 가운데 긴 쪽에 맞춰 크기를 같게 둔다. 크기가 바뀌면 가장자리에 둔 커서가 들락날락한다.
        PetWhole {
            ZStack {
                Text("새 알이 도착했어요").opacity(hovered ? 0 : 1)
                Text("알 받기").opacity(hovered ? 1 : 0)
            }
            .petFont(14, .medium).lineLimit(1).fixedSize()
        }
        .foregroundStyle(PetPill.color(ground == .plate ? PetPill.deepInk : PetPill.ink))
        .padding(.horizontal, 16).frame(height: 36)
        .background { pill }
    }

    private var pill: PetPill { PetPill(tone: hovered ? .honey : .milk, radius: 13) }

    // 메인 스레드에서 한 번 그려 둔다. 둘레가 잘리지 않게 한 점 넓게 그린다.
    static func drawn(plated: Bool) -> VillageNest.Sign? {
        func draw(_ view: some View) -> CGImage? {
            let renderer = ImageRenderer(content: view.environment(\.petGround, plated ? .plate : .village))
            renderer.scale = 2
            return renderer.cgImage
        }
        func look(_ hovered: Bool) -> VillageNest.Sign.Look? {
            let sign = VillageEggSign(hovered: hovered)
            guard let board = draw(sign.padding(CGFloat(VillageNest.Sign.margin))),
                  let tail = draw(PetSignTail().fill(PetPill.color(sign.pill.paint)).frame(width: CGFloat(VillageNest.tail.x), height: CGFloat(VillageNest.tail.y) + 1)) else { return nil }
            return .init(board: board, tail: tail)
        }
        guard let idle = look(false), let hover = look(true) else { return nil }
        return VillageNest.Sign(idle: idle, hover: hover)
    }
}

// 폭과 높이를 짝수로 올린다. 팻말의 크기가 소수이면 화면의 점과 어긋나 글이 번진다.
private struct PetWhole: Layout {
    private func whole(_ value: CGFloat) -> CGFloat { (value / 2).rounded(.up) * 2 }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(proposal) ?? .zero
        return CGSize(width: whole(size.width), height: whole(size.height))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: proposal)
    }
}

// 팻말 밑의 꼬리. 판에서 부드럽게 흘러나와 끝이 둥글다.
private struct PetSignTail: Shape {
    func path(in rect: CGRect) -> Path {
        let x = rect.midX, tip = rect.maxY
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addCurve(to: CGPoint(x: x + 2, y: tip - 1), control1: CGPoint(x: rect.maxX - 4, y: rect.minY + 1), control2: CGPoint(x: x + 4, y: tip - 3))
        path.addQuadCurve(to: CGPoint(x: x - 2, y: tip - 1), control: CGPoint(x: x, y: tip + 0.6))
        path.addCurve(to: CGPoint(x: rect.minX, y: rect.minY), control1: CGPoint(x: x - 4, y: tip - 3), control2: CGPoint(x: rect.minX + 4, y: rect.minY + 1))
        path.closeSubpath()
        return path
    }
}

// 점박이 알 기호. 새 알이 화면 밖에 있을 때의 표시(VillageEggMark)에 쓴다.
private struct PetEggGlyph: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            var egg = Path()
            egg.move(to: CGPoint(x: w / 2, y: 0))
            egg.addCurve(to: CGPoint(x: w, y: h * 0.62), control1: CGPoint(x: w * 0.78, y: 0), control2: CGPoint(x: w, y: h * 0.36))
            egg.addCurve(to: CGPoint(x: w / 2, y: h), control1: CGPoint(x: w, y: h * 0.86), control2: CGPoint(x: w * 0.78, y: h))
            egg.addCurve(to: CGPoint(x: 0, y: h * 0.62), control1: CGPoint(x: w * 0.22, y: h), control2: CGPoint(x: 0, y: h * 0.86))
            egg.addCurve(to: CGPoint(x: w / 2, y: 0), control1: CGPoint(x: 0, y: h * 0.36), control2: CGPoint(x: w * 0.22, y: 0))
            context.fill(egg, with: .color(PetPill.color(0xE3A048)))
            context.clip(to: egg)
            for (x, y, r) in [(0.36, 0.36, 0.13), (0.72, 0.56, 0.15), (0.3, 0.74, 0.11)] {
                context.fill(Path(ellipseIn: CGRect(x: w * x - w * r, y: h * y - w * r, width: w * r * 2, height: w * r * 2)), with: .color(.white.opacity(0.9)))
            }
        }
        .frame(width: 14, height: 18)
    }
}

// 새 알이 화면 밖에 있으면 창의 왼쪽이나 오른쪽 끝에 뜨는 작은 알약. 누르면 분수 쪽을 바라본다.
// 알이 보이는 동안에는 팻말과 같은 자리에 보이지 않는 버튼을 두어 VoiceOver와 음성 명령과 키보드로도 알을 받는다. 마우스는 마을이 받는다(VillageHost.tap).
struct VillageEggMark: View {
    @ObservedObject private var host = VillageHost.shared
    @Environment(\.petGround) private var ground
    let margin: CGFloat
    private static let size = CGSize(width: 60, height: PetPill.height)

    var body: some View {
        GeometryReader { window in
            // 알이 화면 어디에 있는지는 그리는 스레드가 적어 둔다(VillageWorld.egg).
            TimelineView(.periodic(from: .now, by: 0.2)) { _ in
                let egg = host.world?.egg ?? .init()
                ZStack {
                    if egg.side != 0 {
                        arrow(egg.side).position(x: egg.side < 0 ? margin + Self.size.width / 2 : window.size.width - margin - Self.size.width / 2, y: window.size.height / 2)
                    } else if !egg.spot.isNull {
                        named(Button { host.takeEgg() } label: { Color.clear.frame(width: egg.spot.width, height: egg.spot.height) }.buttonStyle(.plain))
                            .allowsHitTesting(false).position(x: egg.spot.midX, y: egg.spot.midY)
                    }
                }
            }
        }
        .ignoresSafeArea()
    }

    private func arrow(_ side: Int) -> some View {
        named(Button { host.lookAtEgg() } label: {
            HStack(spacing: 7) {
                if side < 0 { chevron("chevron.left") }
                PetEggGlyph()
                if side > 0 { chevron("chevron.right") }
            }
            .frame(width: Self.size.width, height: Self.size.height)
        }
        .buttonStyle(PetPillStyle()).petPointer().help(Text("새 알이 도착했어요")))
        .villageCover("egg")
    }

    private func chevron(_ name: String) -> some View { Image(systemName: name).font(.system(size: 11, weight: .semibold)) }

    // 화살표든 보이지 않는 버튼이든 VoiceOver와 음성 명령에서는 알을 받는 버튼이다. 어디에 있는지 볼 필요 없이 바로 받는다.
    private func named(_ button: some View) -> some View {
        button.accessibilityLabel(Text("새 알이 도착했어요")).accessibilityHint(Text("알 받기"))
            .accessibilityInputLabels([Text("알 받기"), Text("새 알이 도착했어요")])
            .accessibilityAction { host.takeEgg() }
    }
}

#Preview("팻말") {
    VStack(spacing: 20) {
        VillageEggSign()
        VillageEggSign(hovered: true)
        PetEggGlyph()
    }
    .padding(40).background(Color(red: 0.62, green: 0.82, blue: 0.42)).environment(\.petGround, .village)
}
