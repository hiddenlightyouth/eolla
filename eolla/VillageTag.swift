import AppKit
import CoreText
import SceneKit
import simd

// 이웃의 머리 위에 뜨는 이름표(docs/feature-village.md). 화면의 버튼과 새 알의 팻말처럼 납작한 흰 판에 짙은 글자를 담고, 꼬리가 그 펫을 가리킨다.
// 외곽선을 두른 글자와 짙은 밤색 판은 촌스럽다는 의견을 받아 작은 말풍선으로 바꿨다(사용자 의견, 2026-12-29). 데리고 있는 펫의 이름은 화면 왼쪽 위에 있어 띄우지 않는다.
// 이름을 그림으로 그려 두고 늘 카메라를 보게 세운다. 집과 나무 뒤에 숨은 이웃의 이름은 옅은 판으로 서서히 바뀐다. 판이 반만 가려져 얼룩지지 않게 물건에는 가리지 않고 그린다.
nonisolated final class VillageTag: @unchecked Sendable {
    let node = SCNNode()
    // 눈에 보이는 이웃의 판과 숨은 이웃의 옅은 판. 둘은 크기가 같고 veil만큼 겹쳐 바꾼다.
    private let clear = VillageTag.sheet(), faint = VillageTag.sheet()
    // 가로가 세로의 몇 배인지.
    private var ratio: Float = 3
    private var opacity: Float = 0, veil: Float = 0
    private let font: CTFont
    private var written: (name: String, solid: Bool)?

    // 글자의 크기(pt). 글꼴은 메인 스레드에서 한 번 만들어 넘긴다.
    static let points: CGFloat = 12

    init(_ name: String, solid: Bool = false, font: CTFont) {
        self.font = font
        for child in [clear, faint] { node.addChildNode(child) }
        clear.renderingOrder = 60
        faint.renderingOrder = 59
        node.opacity = 0
        node.isHidden = true
        write(name, solid: solid)
    }

    private static func sheet() -> SCNNode {
        let plane = SCNPlane(width: 1, height: 1), paint = SCNMaterial(), child = SCNNode(geometry: plane)
        paint.lightingModel = .constant
        paint.diffuse.mipFilter = .linear
        paint.diffuse.minificationFilter = .linear
        paint.diffuse.maxAnisotropy = 4
        paint.isDoubleSided = true
        paint.readsFromDepthBuffer = false
        paint.writesToDepthBuffer = false
        paint.blendMode = .alpha
        plane.firstMaterial = paint
        child.castsShadow = false
        return child
    }

    // 이름이 바뀌면 다시 쓴다. solid면 숨어도 비치지 않고 테두리가 짙은 판이다(투명도 줄이기, 대비 증가).
    func write(_ name: String, solid: Bool = false) {
        if let written, written == (name, solid) { return }
        written = (name, solid)
        let (image, size) = Self.draw(name, plate: 1, ink: 1, solid: solid, font: font)
        clear.geometry?.firstMaterial?.diffuse.contents = image
        faint.geometry?.firstMaterial?.diffuse.contents = solid ? image : Self.draw(name, plate: Self.thin, ink: 0.92, solid: false, font: font).0
        ratio = Float(size.width / max(1, size.height))
    }

    // 화면의 버튼과 같은 빛을 받는다(VillageLight.tint). 밤에 혼자 눈부시지 않다.
    func shine(_ tint: SIMD3<Double>) {
        let color = NSColor(srgbRed: tint.x, green: tint.y, blue: tint.z, alpha: 1)
        for child in [clear, faint] { child.geometry?.firstMaterial?.multiply.contents = color }
    }

    // 말풍선 하나를 그린다. 판과 꼬리는 한 덩어리고 그림자는 없다. plate는 판의, ink는 글자의 짙기다. 색은 버튼과 같다(PetPill.ink, deepInk).
    private static func draw(_ name: String, plate: CGFloat, ink: CGFloat, solid: Bool, font: CTFont) -> (CGImage?, CGSize) {
        let scale: CGFloat = 4, limit: CGFloat = 146, side: CGFloat = 8, edge: CGFloat = 1
        func shade(_ hex: UInt32, _ alpha: CGFloat) -> CGColor { CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha) }
        let color = shade(solid ? 0x14110F : 0x332E2B, ink)
        func make(_ text: String) -> CTLine { CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, [kCTFontAttributeName: font, kCTForegroundColorAttributeName: color] as CFDictionary)) }
        let full = make(name), text = CTLineGetTypographicBounds(full, nil, nil, nil) > limit ? CTLineCreateTruncatedLine(full, limit, .end, make("…")) ?? full : full
        let wide = CGFloat(CTLineGetTypographicBounds(text, nil, nil, nil))
        let board = CGRect(x: edge, y: tail + edge, width: max(26, ceil(wide) + side * 2), height: body), size = CGSize(width: board.width + edge * 2, height: tall)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return (nil, size) }
        context.scaleBy(x: scale, y: scale)
        let shape = outline(board)
        context.addPath(shape)
        context.setFillColor(shade(0xFFFFFF, plate))
        context.fillPath()
        // 눈밭과 구름 앞에서도 끝이 보이게 옅은 테두리를 두른다. 버튼의 테두리와 같다(PetPill).
        context.addPath(shape)
        context.setStrokeColor(solid ? shade(0x14110F, 1) : shade(0x1B2A33, 0.12 * plate))
        context.setLineWidth(solid ? 1 : 0.8)
        context.strokePath()
        // 한글과 영문 대문자의 가운데가 판의 가운데에 온다.
        context.textPosition = CGPoint(x: board.midX - wide / 2, y: board.midY - CTFontGetCapHeight(font) / 2)
        CTLineDraw(text, context)
        return (context.makeImage(), size)
    }

    // 둥근 판에서 꼬리가 부드럽게 흘러나온다(새 알의 팻말과 같은 모양).
    private static func outline(_ board: CGRect) -> CGPath {
        let x = board.midX, y = board.minY, tip = CGMutablePath()
        tip.move(to: CGPoint(x: x - 5, y: y + 0.5))
        tip.addLine(to: CGPoint(x: x + 5, y: y + 0.5))
        tip.addCurve(to: CGPoint(x: x + 1, y: y - tail + 0.8), control1: CGPoint(x: x + 2.8, y: y - 0.3), control2: CGPoint(x: x + 2, y: y - tail + 1.8))
        tip.addQuadCurve(to: CGPoint(x: x - 1, y: y - tail + 0.8), control: CGPoint(x: x, y: y - tail - 0.2))
        tip.addCurve(to: CGPoint(x: x - 5, y: y + 0.5), control1: CGPoint(x: x - 2, y: y - tail + 1.8), control2: CGPoint(x: x - 2.8, y: y - 0.3))
        tip.closeSubpath()
        return CGPath(roundedRect: board, cornerWidth: 7.5, cornerHeight: 7.5, transform: nil).union(tip)
    }
    // 판과 꼬리의 높이, 테두리까지 넣은 그림의 높이.
    private static let body: CGFloat = 20, tail: CGFloat = 4, tall = body + tail + 2
    // 숨은 이웃의 판의 짙기. 뒤가 새까맣거나 새하얘도 글자의 대비가 4.5를 넘는다.
    private static let thin: CGFloat = 0.6

    // 화면에 보이는 크기(pt). 멀수록 조금 작아져 가까운 이름이 먼저 읽힌다. 가리킨 펫은 조금 크다.
    func size(_ far: Float, marked: Bool) -> SIMD2<Float> {
        let tall = Float(Self.tall) * (1 - 0.16 * min(1, max(0, (far - 130) / 280))) * (marked ? 1.14 : 1)
        return SIMD2(tall * ratio, tall)
    }

    // 머리 위에 놓는다. unit은 카메라에서 한 칸 떨어진 곳에서 화면 1pt가 차지하는 길이다. 섬 끝에 있어도 찾을 수 있게 멀어져도 읽을 만한 크기를 지킨다.
    // hidden이면 집이나 나무 뒤에 있어 옅은 판으로 바꾸고, covered면 화면의 글이나 버튼, 더 가까운 이름의 뒤에 있거나 데리고 있는 펫이라 거둔다.
    func place(at point: SIMD3<Float>, eye: SIMD3<Float>, facing: simd_quatf, unit: Float, marked: Bool, hidden: Bool, covered: Bool, dt: Float) {
        let gap = eye - point, far = simd_length(gap), pace = dt == 0 ? 1 : 1 - exp(-dt / 0.12)
        opacity += ((far < 14 || covered ? 0 : 1) - opacity) * pace
        let gone = opacity < 0.02
        // 거두어 둔 이름이 다시 나올 때는 바뀌는 모습을 보이지 않는다.
        veil += ((hidden && !marked ? 1 : 0) - veil) * (gone || dt == 0 ? 1 : 1 - exp(-dt / 0.2))
        if node.isHidden != gone { node.isHidden = gone }
        guard !gone else { return }
        node.opacity = CGFloat(opacity)
        for (child, share) in [(clear, 1 - veil), (faint, min(1, veil * 1.6))] {
            child.opacity = CGFloat(share)
            if child.isHidden != (share < 0.02) { child.isHidden = share < 0.02 }
        }
        let tall = size(far, marked: marked).y * unit * far
        node.simdPosition = point + SIMD3(0, tall * 0.5, 0)
        node.simdOrientation = facing
        node.simdScale = SIMD3(tall * ratio, tall, 1)
    }

    func hide() {
        opacity = 0
        if !node.isHidden { node.isHidden = true }
    }
}

// 잠깐 떠올랐다 사라지는 작은 그림: 반길 때의 하트, 깨어나고 자랄 때의 반짝임, 잘 때의 숨, 먹거나 달릴 때의 부스러기, 물이 튈 때의 방울, 옷을 갈아입을 때의 구름.
// 노드를 넉넉히 만들어 두고 돌려 쓴다. 그리는 동안 장면에서 노드를 빼지 않는다.
nonisolated final class VillageSparks: @unchecked Sendable {
    typealias V3 = SIMD3<Float>
    enum Kind: CaseIterable { case heart, star, sleep, dust, drop, cloud }

    let node = SCNNode()
    // melts면 옅어지지 않고 작아지며 사라진다. 큰 구름이 옅어지면 유리판처럼 보인다.
    private struct Spark { let node: SCNNode; var at = V3.zero, speed = V3.zero; var size: Float = 1, age: Float = 9, life: Float = 1, pull: Float = 0; var melts = false }
    private var sparks: [Spark] = []
    private var next = 0
    private let shapes: [Kind: SCNGeometry]

    init() {
        var shapes: [Kind: SCNGeometry] = [:]
        for kind in Kind.allCases { shapes[kind] = Self.shape(kind) }
        self.shapes = shapes
        for _ in 0..<56 {
            let child = SCNNode()
            child.castsShadow = false
            child.isHidden = true
            child.renderingOrder = 70
            node.addChildNode(child)
            sparks.append(Spark(node: child))
        }
    }

    // 한 종류씩 모아 세운 것. 처음 튈 때 멈칫하지 않게 미리 그려 보는 데 쓴다(VillageRehearsal).
    var sample: SCNNode {
        let node = SCNNode()
        for shape in shapes.values { let child = SCNNode(geometry: shape); child.castsShadow = false; node.addChildNode(child) }
        return node
    }

    // 구름 한 송이. 아래쪽(+)은 조금 그늘졌다. 바탕화면 펫의 구름(PetEffects.cloud)도 이 그림을 쓴다.
    static let puffy = [".###.", "#####", "#####", "+###+", ".+++."]

    // 글자 그림을 네모로 찍는다. 펫처럼 블록으로 되어 있다.
    private static func shape(_ kind: Kind) -> SCNGeometry {
        let (rows, hex): ([String], Int) = switch kind {
        case .heart: ([".##.##.", "#######", "#######", ".#####.", "..###..", "...#..."], 0xFF7F96)
        case .star: (["..#..", ".###.", "#####", ".###.", "..#.."], 0xFFE08A)
        case .sleep: (["#####", "...#.", "..#..", ".#...", "#####"], 0xF2F6FF)
        case .dust: (["##", "##"], 0xF1E4C8)
        case .drop: (["##", "##"], 0xDDF5FD)
        case .cloud: (puffy, 0xFFFCF5)
        }
        var positions: [V3] = [], colors: [SIMD4<Float>] = [], indices: [UInt32] = []
        let tint = SIMD4(VillageColor.hex(hex), 1), shade = SIMD4(VillageColor.hex(hex) * V3(0.90, 0.90, 0.96), 1), w = Float(rows[0].count), h = Float(rows.count)
        for (row, line) in rows.enumerated() {
            for (column, mark) in line.enumerated() where mark != "." {
                let x = (Float(column) - w / 2) / w, y = (h / 2 - Float(row) - 1) / w, s = 1 / w, base = UInt32(positions.count)
                positions += [V3(x, y, 0), V3(x + s, y, 0), V3(x + s, y + s, 0), V3(x, y + s, 0)]
                colors += Array(repeating: mark == "+" ? shade : tint, count: 4)
                indices += [base, base + 1, base + 2, base, base + 2, base + 3]
            }
        }
        let geometry = SCNGeometry(sources: [VillageScenery.source(positions, .vertex, 3), VillageScenery.source(colors, .color, 4)], elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.isDoubleSided = true
        material.writesToDepthBuffer = false
        geometry.firstMaterial = material
        return geometry
    }

    func emit(_ kind: Kind, at point: V3, speed: V3, size: Float, life: Float, pull: Float = 0) {
        let index = next
        next = (next + 1) % sparks.count
        sparks[index].at = point
        sparks[index].speed = speed
        sparks[index].size = size
        sparks[index].life = life
        sparks[index].pull = pull
        sparks[index].age = 0
        sparks[index].melts = kind == .cloud
        if let shape = shapes[kind] { sparks[index].node.geometry = shape }
    }

    func burst(at point: V3, count: Int = 14, reach: Float = 26, scale: Float = 1) {
        for index in 0..<count {
            let a = Float(index) / Float(count) * 2 * .pi, up = 0.4 + Float(index % 3) * 0.35
            emit(.star, at: point, speed: V3(cos(a) * reach, up * reach * 1.5, sin(a) * reach) * scale, size: (2.6 + Float(index % 3) * 0.8) * scale, life: 0.8 + Float(index % 4) * 0.12, pull: 46 * scale)
        }
    }

    // 옷을 갈아입는 몸을 덮었다가 흩어지는 구름. at은 몸의 한가운데, half는 보이는 너비와 높이의 반, ahead는 꼬리까지 덮게 카메라(eye) 쪽으로 당기는 거리다. 둥글게 모여 바깥으로 퍼지며 작아진다.
    func cloud(at point: V3, half: SIMD2<Float>, ahead: Float, eye: V3, count: Int) {
        let toward = simd_normalize(eye - point), right = simd_normalize(simd_cross(V3(0, 1, 0), toward)), up = simd_cross(toward, right), size = (half.x + half.y) * 0.41
        for index in 0..<count {
            // 해바라기 씨처럼 고르게 채운다.
            let far = sqrt((Float(index) + 0.6) / Float(count)), a = Float(index) * 2.399963, way = right * cos(a) + up * sin(a)
            let spot = point + toward * (ahead + Float(index % 4) * 0.35) + right * (cos(a) * far * half.x) + up * (sin(a) * far * half.y)
            emit(.cloud, at: spot, speed: way * (size * (0.6 + 1.5 * far)) + V3(0, size * 0.6, 0), size: size * (1.02 - 0.26 * far), life: 0.42 + 0.05 * Float(index % 5))
        }
    }

    // 물에 들어가거나 물고기가 뛰어오른 자리에서 물방울이 튄다.
    func splash(at point: V3, size: Float) {
        for index in 0..<7 {
            let a = Float(index) / 7 * 2 * .pi + point.x, reach = (7 + Float(index % 3) * 4) * size
            emit(.drop, at: point, speed: V3(cos(a) * reach, (19 + Float(index % 2) * 9) * size, sin(a) * reach), size: 1 + 0.6 * size, life: 0.62, pull: 72)
        }
    }

    func step(_ dt: Float, facing: simd_quatf) {
        for index in sparks.indices {
            let spark = sparks[index], live = spark.age < spark.life
            if spark.node.isHidden == live { spark.node.isHidden = !live }
            guard live else { continue }
            let age = spark.age + dt, t = min(1, age / spark.life)
            sparks[index].age = age
            sparks[index].speed.y -= spark.pull * dt
            sparks[index].at += sparks[index].speed * dt
            spark.node.simdPosition = sparks[index].at
            spark.node.simdOrientation = facing
            if spark.melts {
                spark.node.simdScale = V3(repeating: max(0.01, spark.size * VillageActor.ease(t / 0.2) * (1 - VillageActor.ease((t - 0.42) / 0.58))))
                spark.node.opacity = 1
                continue
            }
            spark.node.simdScale = V3(repeating: spark.size * min(1, t / 0.14) * (t > 0.75 ? 1 - (t - 0.75) * 1.2 : 1))
            spark.node.opacity = CGFloat(t > 0.6 ? 1 - (t - 0.6) / 0.4 : 1)
        }
    }
}
