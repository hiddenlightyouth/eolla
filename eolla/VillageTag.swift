import AppKit
import CoreText
import SceneKit
import simd

// 머리 위에 뜨는 이름표(docs/feature-village.md). 이름을 한 번 그림으로 그려 두고 늘 카메라를 보게 세운다. 집과 나무 뒤에 숨은 이웃의 이름은 옅게 비쳐 보이고, 데리고 있는 펫의 이름은 늘 맨 앞에 또렷하게 보인다.
nonisolated final class VillageTag: @unchecked Sendable {
    let node = SCNNode()
    // 가로가 세로의 몇 배인지.
    private var ratio: Float = 3
    private var opacity: Float = 0
    private let font: CTFont
    private let material = SCNMaterial()
    // 같은 이름을 무엇에도 가리지 않게 옅게 한 번 더 그린다. 가리지 않은 데에서는 또렷한 이름이 그 위를 덮고, 가린 데에서는 이것만 남아 펫이 어디 있는지 알려 준다.
    private let ghost = SCNNode()
    private let faint = SCNMaterial()
    private var written: (name: String, main: Bool)?

    // 글꼴은 메인 스레드에서 한 번 만들어 넘긴다. main이면 지금 데리고 있는 펫이다. 글자가 금빛이다.
    init(_ name: String, main: Bool, font: CTFont) {
        self.font = font
        for (child, paint) in [(node, material), (ghost, faint)] {
            let plane = SCNPlane(width: 1, height: 1)
            paint.lightingModel = .constant
            paint.diffuse.mipFilter = .linear
            paint.diffuse.minificationFilter = .linear
            paint.diffuse.maxAnisotropy = 4
            paint.isDoubleSided = true
            paint.writesToDepthBuffer = false
            paint.blendMode = .alpha
            plane.firstMaterial = paint
            child.geometry = plane
            child.castsShadow = false
        }
        faint.readsFromDepthBuffer = false
        faint.transparency = 0.72
        ghost.renderingOrder = 59
        node.addChildNode(ghost)
        node.opacity = 0
        node.isHidden = true
        write(name, main: main)
    }

    // 이름이 바뀌었거나 데리고 다니는 펫이 바뀌면 다시 쓴다.
    func write(_ name: String, main: Bool) {
        if let written, written == (name, main) { return }
        written = (name, main)
        let (image, size) = Self.draw(name, main: main, font: font)
        for paint in [material, faint] { paint.diffuse.contents = image }
        ratio = Float(size.width / max(1, size.height))
        // 깃발이나 가로등이 앞을 지나도 내 펫의 이름은 잘리지 않는다.
        material.readsFromDepthBuffer = !main
        node.renderingOrder = main ? 61 : 60
        ghost.isHidden = main
    }

    // 상자 없이 글자에 짙은 외곽선만 두른다. 화면의 글(petOutline)과 같은 모양이다.
    private static func draw(_ name: String, main: Bool, font: CTFont) -> (CGImage?, CGSize) {
        let scale: CGFloat = 3, edge: CGFloat = 1, margin: CGFloat = 5, limit: CGFloat = 190
        let ink = CGColor(srgbRed: 0.20, green: 0.14, blue: 0.105, alpha: 1)
        // 지금 데리고 있는 펫은 금빛이다.
        let fill = main ? CGColor(srgbRed: 1, green: 0.86, blue: 0.48, alpha: 1) : CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        func line(_ more: [CFString: Any]) -> CTLine {
            let style = [kCTFontAttributeName: font as Any].merging(more) { $1 }
            func make(_ text: String) -> CTLine { CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, style as CFDictionary)) }
            let full = make(name)
            return CTLineGetTypographicBounds(full, nil, nil, nil) > limit ? CTLineCreateTruncatedLine(full, limit, .end, make("…")) ?? full : full
        }
        let text = line([kCTForegroundColorAttributeName: fill])
        // 선 굵기는 글자 크기의 백분율이고, 양수면 테두리만 그린다. 선의 반은 글자 안쪽에 있어 두 배로 준다.
        let around = line([kCTStrokeColorAttributeName: ink, kCTStrokeWidthAttributeName: edge * 2 / CTFontGetSize(font) * 100])
        var ascent: CGFloat = 0, descent: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(text, &ascent, &descent, nil))
        let size = CGSize(width: ceil(width) + margin * 2, height: ceil(ascent + descent) + margin * 2)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return (nil, size) }
        context.scaleBy(x: scale, y: scale)
        context.setLineJoin(.round)
        let start = CGPoint(x: margin, y: margin + descent)
        context.setAlpha(0.88)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.textPosition = start
        CTLineDraw(around, context)
        context.endTransparencyLayer()
        context.setAlpha(1)
        context.textPosition = start
        CTLineDraw(text, context)
        return (context.makeImage(), size)
    }

    // 화면에 보이는 크기(pt). 가까우면 높이 27, 멀면 19다. 가리킨 펫은 조금 크다.
    func size(_ far: Float, marked: Bool) -> SIMD2<Float> {
        let tall = (27 - 8 * min(1, max(0, (far - 130) / 280))) * (marked ? 1.14 : 1)
        return SIMD2(tall * ratio, tall)
    }

    // 머리 위에 놓는다. unit은 카메라에서 한 칸 떨어진 곳에서 화면 1pt가 차지하는 길이다. 섬 끝에 있어도 찾을 수 있게 멀어져도 읽을 만한 크기를 지키고, 멀수록 조금 옅어져 가까운 이름이 먼저 읽힌다.
    // covered면 화면의 글이나 버튼, 더 가까운 이름의 뒤에 있는 것이라 거둔다.
    func place(at point: SIMD3<Float>, eye: SIMD3<Float>, facing: simd_quatf, unit: Float, marked: Bool, covered: Bool, dt: Float) {
        let gap = eye - point, far = simd_length(gap)
        let goal: Float = far < 14 || covered ? 0 : marked || ghost.isHidden ? 1 : 1 - 0.2 * min(1, max(0, (far - 260) / 340))
        opacity += (goal - opacity) * (dt == 0 ? 1 : 1 - exp(-dt / 0.12))
        let hidden = opacity < 0.02
        if node.isHidden != hidden { node.isHidden = hidden }
        guard !hidden else { return }
        node.opacity = CGFloat(opacity)
        let tall = size(far, marked: marked).y * unit * far
        // 귀와 모자에 가려지지 않게 카메라 쪽으로 조금 당긴다.
        node.simdPosition = point + SIMD3(0, tall * 0.5, 0) + gap / max(1, far) * 6
        node.simdOrientation = facing
        node.simdScale = SIMD3(tall * ratio, tall, 1)
    }

    func hide() {
        opacity = 0
        if !node.isHidden { node.isHidden = true }
    }
}

// 잠깐 떠올랐다 사라지는 작은 그림: 반길 때의 하트, 깨어나고 자랄 때의 반짝임, 잘 때의 숨, 먹거나 달릴 때의 부스러기, 물이 튈 때의 방울.
// 노드를 넉넉히 만들어 두고 돌려 쓴다. 그리는 동안 장면에서 노드를 빼지 않는다.
nonisolated final class VillageSparks: @unchecked Sendable {
    typealias V3 = SIMD3<Float>
    enum Kind: CaseIterable { case heart, star, sleep, dust, drop }

    let node = SCNNode()
    private struct Spark { let node: SCNNode; var at = V3.zero, speed = V3.zero; var size: Float = 1, age: Float = 9, life: Float = 1, pull: Float = 0 }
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

    // 글자 그림을 네모로 찍는다. 펫처럼 블록으로 되어 있다.
    private static func shape(_ kind: Kind) -> SCNGeometry {
        let (rows, hex): ([String], Int) = switch kind {
        case .heart: ([".##.##.", "#######", "#######", ".#####.", "..###..", "...#..."], 0xFF7F96)
        case .star: (["..#..", ".###.", "#####", ".###.", "..#.."], 0xFFE08A)
        case .sleep: (["#####", "...#.", "..#..", ".#...", "#####"], 0xF2F6FF)
        case .dust: (["##", "##"], 0xF1E4C8)
        case .drop: (["##", "##"], 0xDDF5FD)
        }
        var positions: [V3] = [], colors: [SIMD4<Float>] = [], indices: [UInt32] = []
        let tint = SIMD4(VillageColor.hex(hex), 1), w = Float(rows[0].count), h = Float(rows.count)
        for (row, line) in rows.enumerated() {
            for (column, mark) in line.enumerated() where mark == "#" {
                let x = (Float(column) - w / 2) / w, y = (h / 2 - Float(row) - 1) / w, s = 1 / w, base = UInt32(positions.count)
                positions += [V3(x, y, 0), V3(x + s, y, 0), V3(x + s, y + s, 0), V3(x, y + s, 0)]
                colors += Array(repeating: tint, count: 4)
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
        if let shape = shapes[kind] { sparks[index].node.geometry = shape }
    }

    func burst(at point: V3, count: Int = 14, reach: Float = 26, scale: Float = 1) {
        for index in 0..<count {
            let a = Float(index) / Float(count) * 2 * .pi, up = 0.4 + Float(index % 3) * 0.35
            emit(.star, at: point, speed: V3(cos(a) * reach, up * reach * 1.5, sin(a) * reach) * scale, size: (2.6 + Float(index % 3) * 0.8) * scale, life: 0.8 + Float(index % 4) * 0.12, pull: 46 * scale)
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
            spark.node.simdScale = V3(repeating: spark.size * min(1, t / 0.14) * (t > 0.75 ? 1 - (t - 0.75) * 1.2 : 1))
            spark.node.opacity = CGFloat(t > 0.6 ? 1 - (t - 0.6) / 0.4 : 1)
        }
    }
}
