import AppKit
import SceneKit
import simd

// 마을의 하늘과 빛. 이 Mac의 시각을 그대로 따라 새벽, 낮, 노을, 밤이 바뀌고 날씨에 따라 빛이 달라진다(docs/feature-village.md).

// 어느 시각, 어느 날씨의 빛. 색은 모두 sRGB(0에서 1)다.
nonisolated struct VillageLight: Equatable, Sendable {
    // 하늘 꼭대기와 지평선(먼 곳의 안개도 같은 색이다).
    var sky: SIMD3<Float>
    var horizon: SIMD3<Float>
    // 해나 달이 비추는 빛과 온 사방의 빛. 세기는 1이 SceneKit의 1000이다.
    var beam: SIMD3<Float>
    var power: Float
    var around: SIMD3<Float>
    var fill: Float
    // 등불과 창문이 켜진 정도, 별이 보이는 정도.
    var lamps: Float
    var stars: Float
    // 그림자의 짙기, 하늘이 흐려 해와 달이 가려진 정도, 해나 달이 하늘에 나와 있는 정도(뜨고 질 때 0).
    var shade: Float = 0.86
    var veil: Float = 0
    var disc: Float = 1
    // 추운 날 모닥불이 낮에도 둘레를 물들이는 정도. 등불이 켜진 만큼은 등불의 빛(lamps)이 맡는다.
    var hearth: Float = 0

    private static func rgb(_ value: Int) -> SIMD3<Float> { SIMD3(Float((value >> 16) & 255), Float((value >> 8) & 255), Float(value & 255)) / 255 }

    private init(_ sky: Int, _ horizon: Int, _ beam: Int, _ power: Float, _ around: Int, _ fill: Float, lamps: Float = 0, stars: Float = 0) {
        self.sky = Self.rgb(sky)
        self.horizon = Self.rgb(horizon)
        self.beam = Self.rgb(beam)
        self.power = power
        self.around = Self.rgb(around)
        self.fill = fill
        self.lamps = lamps
        self.stars = stars
    }

    // 하루의 빛. 사이 시각은 두 줄을 섞는다. 밤에도 펫이 잘 보이게 달빛을 밝게 둔다.
    private static let day: [(hour: Float, light: VillageLight)] = [
        (0, VillageLight(0x18265A, 0x47619E, 0xA9C2FF, 0.50, 0x8C9FDD, 0.56, lamps: 1, stars: 1)),
        (4.8, VillageLight(0x1C2C62, 0x5068A4, 0xA9C2FF, 0.48, 0x8C9FDD, 0.56, lamps: 1, stars: 1)),
        (5.8, VillageLight(0x5B78BE, 0xF6BFA6, 0xFFC7A0, 0.40, 0xC3B5DA, 0.60, lamps: 0.6, stars: 0.25)),
        (6.8, VillageLight(0x74AEE6, 0xFFE0C2, 0xFFD6A6, 0.72, 0xD9D3E4, 0.56, lamps: 0.1)),
        (8.5, VillageLight(0x63B5EF, 0xD7F0FA, 0xFFF0D2, 0.84, 0xD2E4F6, 0.52)),
        (12.5, VillageLight(0x55AFEF, 0xC9ECFB, 0xFFF7E6, 0.88, 0xD4E7F8, 0.53)),
        (16, VillageLight(0x62B4EC, 0xDDF0F2, 0xFFEFCB, 0.86, 0xD8E2F0, 0.52)),
        (17.6, VillageLight(0x7FA4DE, 0xFFD9AC, 0xFFC78A, 0.80, 0xDCC9D6, 0.54, lamps: 0.15)),
        (18.6, VillageLight(0x6474BE, 0xFFB08C, 0xFFB086, 0.58, 0xCDB6D6, 0.66, lamps: 0.7, stars: 0.1)),
        (19.6, VillageLight(0x2C3C80, 0x9482BC, 0xB0B2EE, 0.46, 0x9CA6DC, 0.62, lamps: 1, stars: 0.7)),
        (21, VillageLight(0x18265A, 0x47619E, 0xA9C2FF, 0.50, 0x8C9FDD, 0.56, lamps: 1, stars: 1)),
        (24, VillageLight(0x18265A, 0x47619E, 0xA9C2FF, 0.50, 0x8C9FDD, 0.56, lamps: 1, stars: 1))
    ]

    static func mix(_ a: VillageLight, _ b: VillageLight, _ t: Float) -> VillageLight {
        var light = a
        light.sky += (b.sky - a.sky) * t
        light.horizon += (b.horizon - a.horizon) * t
        light.beam += (b.beam - a.beam) * t
        light.power += (b.power - a.power) * t
        light.around += (b.around - a.around) * t
        light.fill += (b.fill - a.fill) * t
        light.lamps += (b.lamps - a.lamps) * t
        light.stars += (b.stars - a.stars) * t
        light.shade += (b.shade - a.shade) * t
        light.veil += (b.veil - a.veil) * t
        light.disc += (b.disc - a.disc) * t
        light.hearth += (b.hearth - a.hearth) * t
        return light
    }

    // 두 빛이 눈으로 구별되지 않을 만큼 가까운지. within을 크게 주면 비슷한 때인지 본다.
    func near(_ other: VillageLight, within: Float = 0.002) -> Bool {
        func gap(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float { simd_reduce_max(simd_abs(a - b)) }
        return max(gap(sky, other.sky), gap(horizon, other.horizon), gap(beam, other.beam), gap(around, other.around)) < within
            && max(abs(power - other.power), abs(fill - other.fill), abs(lamps - other.lamps), abs(stars - other.stars), abs(shade - other.shade), abs(veil - other.veil), abs(disc - other.disc), abs(hearth - other.hearth)) < within
    }

    static func at(hour: Float, look: VillageLook) -> VillageLight {
        let hour = min(23.999, max(0, hour))
        let next = day.firstIndex { $0.hour > hour } ?? day.count - 1
        let a = day[max(0, next - 1)], b = day[next]
        var light = mix(a.light, b.light, (hour - a.hour) / max(0.01, b.hour - a.hour))
        // 해와 달이 자리를 바꿀 때 그림자가 한순간에 돌지 않게, 앞뒤 12분 동안 빛을 거두었다가 다시 비춘다.
        let turning = min(1, min(abs(hour - sunrise), abs(hour - sunset)) / 0.2)
        light.disc = turning * turning * (3 - 2 * turning)
        light.fill += light.power * (1 - light.disc) * 0.45
        light.power *= light.disc
        // 날씨는 낮밤의 빛 위에 얹는다. 흐려도 어둡고 무거워지지 않게 사방의 빛을 조금 올린다.
        func veil(_ sky: Int, _ horizon: Int, _ amount: Float, power: Float, fill: Float) {
            // 밤의 구름은 달빛에 푸르다.
            let bright = max(0.24, max(light.horizon.x, max(light.horizon.y, light.horizon.z))), night = min(1, light.stars), dim = SIMD3<Float>(1, 1, 1) + (SIMD3(0.56, 0.66, 0.98) - SIMD3(1, 1, 1)) * night
            light.sky += (rgb(sky) * dim * bright - light.sky) * amount
            light.horizon += (rgb(horizon) * dim * bright - light.horizon) * amount
            light.beam += (SIMD3(repeating: (light.beam.x + light.beam.y + light.beam.z) / 3) - light.beam) * amount * 0.7
            light.power *= power
            light.fill *= fill
            light.stars *= 1 - amount
            light.shade *= 1 - amount * 0.45
            light.veil = amount
        }
        switch look {
        case .clear: break
        case .rain:
            veil(0x8FA5B8, 0xBECBD3, 0.82, power: 0.42, fill: 1.3)
            light.lamps = max(light.lamps, 0.45)
        case .snow: veil(0xB9C9DA, 0xE6EDF4, 0.8, power: 0.6, fill: 1.3)
        case .cold:
            veil(0x9CC7EC, 0xE4F1FA, 0.35, power: 0.94, fill: 1.02)
        case .hot:
            light.horizon += (rgb(0xFFF1CE) * max(light.horizon.x, 0.3) - light.horizon) * 0.5
            light.beam += (rgb(0xFFE3AE) - light.beam) * 0.35 * min(1, light.power)
            light.power *= 1.1
        }
        if look.chilly { light.hearth = 1 - light.lamps }
        return light
    }

    // 해가 있는 쪽. 동쪽에서 떠 남쪽 하늘을 지나 서쪽으로 진다. 밤에는 달이 서남쪽 하늘에 떠 있다.
    static let sunrise: Float = 5.4
    static let sunset: Float = 19.2
    static func daytime(_ hour: Float) -> Bool { hour > sunrise && hour < sunset }
    static func direction(hour: Float) -> SIMD3<Float> {
        if daytime(hour) {
            // 한낮에도 빛이 비스듬히 들어 그림자가 늘 읽히게 높이를 누르고, 정남쪽은 빨리 지나간다.
            let a = (hour - sunrise) / (sunset - sunrise) * .pi, side = cos(a)
            return simd_normalize(SIMD3(side.sign == .minus ? -pow(-side, 0.55) : pow(side, 0.55), 0.34 + sin(a) * 0.72, 0.52))
        }
        return simd_normalize(SIMD3(-0.62, 0.85, 0.5))
    }

    // 온 사방에서 오는 빛(선형 값). 땅과 집의 그늘은 이 빛을 받는다(VillageShade).
    var dome: SIMD3<Float> { VillageColor.linear(around) * fill }
    // 그 빛에서 펫이 받는 몫(선형 값). 푸른 하늘빛을 그대로 받으면 그늘진 배와 옆구리가 잿빛이 되어 바탕화면에서 보던 펫과 달라 보인다.
    // 푸른 기운을 거의 빼고 줄여, 모자란 밝기는 펫만 비추는 빛(VillageStudio)으로 채운다. 밤에는 달빛의 푸른 기운을 조금 남긴다.
    var soft: SIMD3<Float> {
        VillageColor.mix(dome, SIMD3(repeating: VillageColor.luminance(dome)), 0.9 - 0.3 * stars) * (0.6 + 0.35 * stars)
    }

    // 집의 흰 벽이 이 빛에서 보이는 색을 맑은 한낮에 견준 값(sRGB). 마을 위의 버튼(PetPill)이 집의 벽과 같은 쪽으로 물들게 한다.
    // 그대로 따르면 밤에 흰 판이 잿빛으로 탁해지므로 4분의 1만 따른다.
    var tint: SIMD3<Double> {
        func wall(_ light: VillageLight) -> SIMD3<Float> { VillageColor.linear(light.beam) * light.power * 0.7 + light.dome }
        let seen = VillageColor.screen(simd_min(wall(self) / wall(Self.noon), SIMD3(repeating: 1)))
        // 화면의 색 한 단계보다 잘게 바뀌지 않게 해 버튼을 자주 다시 그리지 않는다.
        return SIMD3<Double>(((SIMD3(repeating: 1) + (seen - SIMD3(repeating: 1)) * 0.25) * 255).rounded(.toNearestOrEven)) / 255
    }
    private static let noon = at(hour: 12.5, look: .clear)

    static func color(_ value: SIMD3<Float>) -> NSColor {
        let c = simd_clamp(value, SIMD3(repeating: 0), SIMD3(repeating: 1))
        return NSColor(srgbRed: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)
    }
}

extension SCNLight {
    // 선형 값으로 된 빛을 넣는다. 세기는 1이 1000이다.
    nonisolated func shine(_ value: SIMD3<Float>) {
        let top = max(0.0001, simd_reduce_max(value))
        color = VillageLight.color(VillageColor.screen(value / top))
        intensity = CGFloat(top * 1000)
    }
}

// 한쪽에서 비추는 빛들을 SceneKit이 세는 차례대로 세운다.
// SceneKit은 빛을 메모리 주소에 따라 뒤섞어 세고 그 번호를 셰이더의 글에 적는다. 앱을 켤 때마다 번호가 달라지면 디스크에 남은 셰이더를 쓰지 못해, 첫 장을 그리는 데 0.6초가 더 걸렸다. 빛 하나를 감추기만 해도 번호가 밀려 그 자리에서 셰이더를 새로 만들었다.
// 그래서 마을에서 쓸 빛을 모두 똑같이 먼저 세워 한 점을 그려 보고, 알아낸 차례대로 할 일을 맡긴다. 그 뒤로는 빛을 더하거나 빼거나 감추지 않는다.
nonisolated enum VillageBeams {
    static func line(_ count: Int, in scene: SCNScene) -> [SCNNode] {
        let beams = (0..<count).map { index in
            let beam = SCNNode(), light = SCNLight()
            light.type = .directional
            light.intensity = CGFloat(index + 1) * 1000
            beam.light = light
            scene.rootNode.addChildNode(beam)
            return beam
        }
        let order = order(count, in: scene)
        // 알아내지 못했으면 만든 차례 그대로 쓴다. 보이는 모습은 같고 처음에 조금 더 걸릴 뿐이다.
        return order.sorted() == Array(0..<count) ? order.map { beams[$0] } : beams
    }

    // 빛의 세기에 적어 둔 번호를 재질이 받는 차례대로 한 숫자에 쌓아 그린다. 나누는 수가 2의 거듭제곱이라 자리가 뭉개지지 않는다.
    private static func order(_ count: Int, in scene: SCNScene) -> [Int] {
        guard count <= 8, let device = VillageBuffer.device, let queue = device.makeCommandQueue(), let buffer = queue.makeCommandBuffer(), let result = device.makeBuffer(length: 16, options: .storageModeShared) else { return [] }
        let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba32Float, width: 1, height: 1, mipmapped: false), pass = MTLRenderPassDescriptor()
        (plan.usage, plan.storageMode) = (.renderTarget, .private)
        guard let picture = device.makeTexture(descriptor: plan) else { return [] }
        pass.colorAttachments[0].texture = picture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        let plane = SCNPlane(width: 9, height: 9), paint = SCNMaterial(), board = SCNNode(geometry: plane), eye = SCNNode()
        paint.lightingModel = .lambert
        paint.shaderModifiers = [.lightingModel: "_lightingContribution.diffuse = (_lightingContribution.diffuse + round(_light.intensity.r) - 1.0) / 8.0;"]
        plane.firstMaterial = paint
        eye.camera = SCNCamera()
        eye.simdPosition = SIMD3(0, 0, 3)
        for node in [board, eye] { scene.rootNode.addChildNode(node) }
        SCNTransaction.flush()
        let renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = scene
        renderer.pointOfView = eye
        renderer.render(atTime: 0, viewport: CGRect(x: 0, y: 0, width: 1, height: 1), commandBuffer: buffer, passDescriptor: pass)
        if let copy = buffer.makeBlitCommandEncoder() {
            copy.copy(from: picture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(), sourceSize: MTLSize(width: 1, height: 1, depth: 1), to: result, destinationOffset: 0, destinationBytesPerRow: 16, destinationBytesPerImage: 16)
            copy.endEncoding()
        }
        buffer.commit()
        buffer.waitUntilCompleted()
        for node in [board, eye] { node.removeFromParentNode() }
        // 맨 앞자리가 마지막에 받은 빛이다.
        var value = result.contents().load(as: Float.self), digits: [Int] = []
        guard value.isFinite, value > 0, value < 1 else { return [] }
        for _ in 0..<count {
            value *= 8
            digits.append(Int(value))
            value -= value.rounded(.down)
        }
        return digits.reversed()
    }
}

// 해와 달이 비추는 빛, 그리고 펫이 받는 사방의 빛. 그림자는 카메라 앞쪽만 촘촘히 그린다.
nonisolated final class VillageSun: @unchecked Sendable {
    private let node: SCNNode
    private let around: SCNNode
    // 그림자를 그리는 반지름(칸)과 그림자 그림의 크기.
    static let reach: Float = 270
    private var grain: Float = 1
    private var toward = SIMD3<Float>(0, 1, 0)

    // around는 사방에서 고르게 받는 빛이다.
    init(_ beam: SCNNode, around: SCNNode, size: Int = 2048) {
        (node, self.around) = (beam, around)
        let sun = beam.light!
        sun.castsShadow = true
        sun.shadowMode = .forward
        sun.shadowSampleCount = 8
        sun.shadowRadius = 1.6
        sun.shadowBias = 1.4
        // 저절로 맞추게 두면 카메라가 돌 때마다 그림자 가장자리가 떨린다. 자리를 정해 두고 그림의 한 점 단위로만 옮긴다.
        sun.automaticallyAdjustsShadowProjection = false
        sun.orthographicScale = CGFloat(Self.reach)
        sun.zNear = 40
        sun.zFar = 1400
        around.light?.type = .ambient
        resolution(size)
    }

    // 그림자 그림의 크기. 0이면 그림자를 그리지 않는다(그림이 밀리는 Mac).
    func resolution(_ size: Int) {
        node.light?.castsShadow = size > 0
        guard size > 0 else { return }
        node.light?.shadowMapSize = CGSize(width: size, height: size)
        grain = Self.reach * 2 / Float(size)
    }

    func apply(_ light: VillageLight, toward: SIMD3<Float>) {
        self.toward = toward
        node.light?.color = VillageLight.color(light.beam)
        node.light?.intensity = CGFloat(light.power * 1000)
        node.light?.shadowColor = NSColor(white: 0, alpha: CGFloat(light.shade))
        // 땅과 집은 셰이더가 이 빛을 빼고 하늘빛을 따로 얹으므로 펫만 받는 셈이다.
        around.light?.shine(light.soft)
        // 위쪽을 정해 두어 해가 움직여도 그림자 그림이 돌지 않게 한다.
        let back = toward, right = simd_normalize(simd_cross(SIMD3(0, 1, 0), back)), up = simd_cross(back, right)
        node.simdOrientation = simd_quatf(simd_float3x3(right, up, back))
    }

    // 그림자를 그릴 곳의 한가운데.
    func aim(_ center: SIMD3<Float>) {
        let turn = node.simdOrientation
        var local = turn.inverse.act(center)
        local.x = (local.x / grain).rounded() * grain
        local.y = (local.y / grain).rounded() * grain
        node.simdPosition = turn.act(local) + toward * 700
    }
}

// 펫만 비추는 빛. 바탕화면 펫의 조명(PetSceneController)과 같은 자리(오른쪽 앞 위, 왼쪽 앞, 아래)에서 약하게 비춘다.
// 마을은 해가 드는 쪽만 밝아서, 이 빛이 없으면 그늘진 얼굴과 배가 바탕화면에서 보던 것보다 어둡고 칙칙하다.
// 카메라를 따라 돌아 어느 쪽에서 보아도 보이는 쪽이 어둡지 않다. 땅과 집에는 닿지 않고 그림자도 만들지 않는다.
nonisolated final class VillageStudio: @unchecked Sendable {
    // 이 빛을 받는 것의 이름표. 펫의 몸에 달고, 치장과 음식은 처음부터 달고 있다(PetEffects.foodMask와 같은 값).
    static let mask = 4
    // 오른쪽 앞 위, 왼쪽 앞, 아래의 차례다.
    private let beams: [SCNNode]
    private static let ways = [SIMD3<Float>(0.35, 1, 0.8), SIMD3(-0.8, 0.3, 0.6), SIMD3(0, -1, 0.3)].map { simd_quatf(from: SIMD3(0, 0, -1), to: -simd_normalize($0)) }

    init(_ beams: [SCNNode]) {
        self.beams = beams
        for beam in beams { beam.light?.categoryBitMask = Self.mask }
        face(0)
    }

    // 해를 따라 빛깔이 조금 물들고, 밤과 흐린 날에는 약해진다. 아래에서 되비치는 빛은 늘 따뜻하다.
    // 큰 집 안(home)에서는 해가 들지 않는 만큼 방의 따뜻한 불빛으로 더 비춘다.
    func apply(_ light: VillageLight, home: Float = 0) {
        let night = light.stars, tone = VillageColor.mix(SIMD3(1, 1, 1), VillageColor.linear(light.beam), 0.6 - 0.5 * night)
        func level(_ day: Float, _ dark: Float) -> Float { (day + (dark - day) * night) * (1 - light.veil * 0.3) }
        let warm = VillageColor.mix(SIMD3(1, 0.97, 0.9), SIMD3(1, 0.8, 0.56), light.lamps)
        let glows = [VillageColor.mix(tone * level(0.24, 0.13), warm * 0.62, home), VillageColor.mix(tone * level(0.16, 0.09), warm * 0.4, home), SIMD3(1, 0.78, 0.52) * (level(0.2, 0.1) * (1 - home) + 0.24 * home)]
        for (beam, glow) in zip(beams, glows) { beam.light?.shine(glow) }
    }

    // 카메라가 보는 쪽(VillageWorld.turn)에 맞춘다.
    func face(_ turn: Float) {
        let spin = simd_quatf(angle: turn, axis: SIMD3(0, 1, 0))
        for (beam, way) in zip(beams, Self.ways) { beam.simdOrientation = spin * way }
    }
}

// 하늘에 보이는 것: 그라데이션 돔, 네모난 해와 달, 별, 떠가는 구름. 돔은 카메라를 따라다니고 땅보다 먼저 그린다.
nonisolated final class VillageSky: @unchecked Sendable {
    let node = SCNNode()
    // 구름은 세상에 놓여 천천히 흘러간다.
    let clouds = SCNNode()
    private let dome = SCNNode()
    private let stars = SCNNode()
    private var drift: [(node: SCNNode, speed: Float)] = []
    // 지평선의 낮은 구름. 마을 위로 지나가지 않게 둘레를 천천히 돈다.
    private var ring: [(node: SCNNode, angle: Float, far: Float, speed: Float)] = []
    private let air = VillageSky.flat()
    private let cloudMaterial = SCNMaterial()

    private static let radius: Float = 60

    private static func flat() -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.writesToDepthBuffer = false
        material.readsFromDepthBuffer = false
        material.isDoubleSided = true
        return material
    }

    // 픽셀마다 하늘색을 셈한다. 지평선에서 꼭대기로 갈수록 짙고, 해 둘레가 밝고, 해가 낮으면 그쪽 지평선이 물든다.
    private static let paint = """
    #pragma arguments
    float3 zenith;
    float3 horizon;
    float3 warm;
    float3 toward;
    float low;
    float night;
    float veil;
    #pragma varyings
    float3 way;
    #pragma declaration
    float skyHash(float2 p) { p = fract(p * float2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x); }
    #pragma body
    float3 way = normalize(in.way);
    float up = max(0.0, way.y);
    float3 tone = mix(horizon, zenith, pow(min(1.0, up * 1.25), 0.62));
    float near = max(0.0, dot(way, toward));
    float side = max(0.0, dot(normalize(float3(way.x, 0.0001, way.z)), normalize(float3(toward.x, 0.0001, toward.z))));
    // 낮은 해 쪽의 지평선이 넓게 물든다.
    tone = mix(tone, warm, low * 0.62 * pow(side, 3.0) * exp(-up * 3.2));
    tone += warm * (pow(near, 9.0) * 0.16 + pow(near, 60.0) * 0.26 + pow(near, 420.0) * 0.35) * mix(1.0, 0.5, night) * (1.0 - veil);
    // 네모난 해와 달. 가장자리의 굵기(fwidth)는 이웃한 점과 견주어 셈하므로 조건문 밖에서 구한다. 안에서 구하면 조건이 갈리는 곳에 점선이 생긴다.
    float3 right = normalize(cross(float3(0.0, 1.0, 0.0), toward)), top = cross(toward, right);
    float ahead = dot(way, toward);
    float2 spot = float2(dot(way, right), dot(way, top)) / max(ahead, 0.25);
    float wide = mix(0.074, 0.058, night), box = max(abs(spot.x), abs(spot.y)), edge = fwidth(box);
    if (ahead > 0.5) {
        float body = 1.0 - smoothstep(wide - edge, wide + edge, box);
        float2 grain = floor((spot / wide * 0.5 + 0.5) * 8.0);
        // 달에는 옅은 얼룩이 있다.
        float mark = step(0.72, skyHash(grain + 3.0)) * 0.10 + step(0.9, skyHash(floor(grain / 2.0) + 11.0)) * 0.08;
        float3 face = night > 0.5 ? float3(0.86, 0.92, 1.0) * (1.0 - mark) : float3(1.0, 0.95, 0.76);
        tone = mix(tone, face, body * (1.0 - veil));
    }
    // 넓은 그라데이션에 띠가 지지 않게 아주 옅은 알갱이를 섞는다.
    tone += (skyHash(in.fragmentPosition.xy) - 0.5) / 255.0;
    _output.color = float4(tone, 1.0);

    """
    // 구름의 밑은 그늘져, 해를 등진 쪽에서 보아도 덩어리로 보인다.
    private static let puff = """
    #pragma body
    float puffUp = (scn_frame.inverseViewTransform * float4(_surface.normal, 0.0)).y * 0.5 + 0.5;
    _surface.emission.rgb *= 0.74 + 0.26 * min(1.0, puffUp * 2.0);

    """
    private static let carry = """
    #pragma varyings
    float3 way;
    #pragma body
    out.way = _geometry.position.xyz;

    """

    init() {
        // 땅보다 먼저 그리고 깊이를 남기지 않는다. 안개에 묻히지 않게 카메라 가까이에 둔다.
        let sphere = SCNSphere(radius: CGFloat(Self.radius))
        sphere.segmentCount = 32
        sphere.firstMaterial = air
        air.shaderModifiers = [.geometry: Self.carry, .fragment: Self.paint]
        for key in ["low", "night", "veil"] { air.setValue(NSNumber(value: Float(0)), forKey: key) }
        for key in ["zenith", "horizon", "warm", "toward"] { air.setValue(NSValue(scnVector3: SCNVector3(0, 1, 0)), forKey: key) }
        dome.geometry = sphere
        dome.renderingOrder = -1000
        dome.castsShadow = false
        stars.geometry = Self.starField()
        stars.renderingOrder = -999
        stars.castsShadow = false
        node.addChildNode(dome)
        node.addChildNode(stars)
        cloudMaterial.lightingModel = .lambert
        cloudMaterial.shaderModifiers = [.surface: Self.puff]
        clouds.castsShadow = false
        let shapes = (0..<6).map { Self.cloud($0, cloudMaterial) }
        func hang(_ index: Int, _ at: SIMD3<Float>, _ scale: Float) -> SCNNode {
            let cloud = SCNNode(geometry: shapes[index % 6])
            cloud.simdPosition = at
            cloud.simdScale = SIMD3(repeating: scale)
            cloud.castsShadow = false
            clouds.addChildNode(cloud)
            return cloud
        }
        // 둘레를 고르게 채우고, 멀수록 크고 높게 둔다. 넓은 쪽이 마을을 보게 돌려 놓는다. 섬 위를 지나갈 구름은 멀리서 내려다보는 카메라를 가리지 않게 더 높이 둔다.
        for index in 0..<22 {
            func roll(_ salt: Int) -> Float { VillageNoise.hash(index, salt, 61) }
            let a = (Float(index) / 22 + roll(1) * 0.036) * 2 * .pi, far = roll(2), at = SIMD2(cos(a), sin(a)) * (640 + far * 1500)
            let cloud = hang(index, SIMD3(at.x, 260 + roll(3) * 150 + far * 110 + (abs(at.y) < 450 ? 90 : 0), at.y), 0.8 + roll(4) * 0.5 + far * 1.3)
            cloud.simdEulerAngles.y = (abs(at.x) > abs(at.y) ? 0.5 : 0) * .pi + Float(index % 2) * .pi
            drift.append((cloud, 3 + roll(5) * 4))
        }
        // 지평선 위에 낮게 깔린 구름. 처음 보는 화면에도 하늘에 구름이 걸린다.
        for index in 0..<12 {
            func roll(_ salt: Int) -> Float { VillageNoise.hash(index + 22, salt, 61) }
            let cloud = hang(index + 22, SIMD3(0, 110 + roll(3) * 90, 0), 1.5 + roll(4) * 1.1)
            ring.append((cloud, (Float(index) / 12 + roll(1) * 0.05) * 2 * .pi, 1250 + roll(2) * 550, 3 + roll(5) * 4))
        }
        step(0)
    }

    private static func source<T>(_ values: [T], _ semantic: SCNGeometrySource.Semantic, _ components: Int) -> SCNGeometrySource {
        SCNGeometrySource(data: values.withUnsafeBytes { Data($0) }, semantic: semantic, vectorCount: values.count, usesFloatComponents: true,
                          componentsPerVector: components, bytesPerComponent: 4, dataOffset: 0, dataStride: MemoryLayout<T>.stride)
    }

    // 네모난 별. 작은 별이 많고 큰 별이 드문드문 있다. 비스듬한 띠를 따라 더 촘촘하다.
    private static func starField() -> SCNGeometry {
        var random = VillageRandom(77), positions: [SIMD3<Float>] = [], colors: [SIMD4<Float>] = [], indices: [UInt32] = []
        let band = simd_normalize(SIMD3<Float>(0.5, 0.62, -0.6)), moon = VillageLight.direction(hour: 0)
        var index = 0
        while index < 820 {
            let a = random.unit() * 2 * .pi, up = 0.04 + random.unit() * 0.96, flat = sqrt(1 - up * up), way = SIMD3(cos(a) * flat, up, sin(a) * flat)
            guard simd_dot(way, moon) < 0.994, index % 2 == 0 || abs(simd_dot(way, band)) < 0.16 + random.unit() * 0.1 else { continue }
            index += 1
            let at = way * (radius - 2), right = simd_normalize(simd_cross(SIMD3(0, 1, 0.01), at)), top = simd_normalize(simd_cross(at, right))
            let h: Float = index % 23 == 0 ? 0.2 : index % 5 == 0 ? 0.12 : 0.05 + random.unit() * 0.04, base = UInt32(positions.count), glow = index % 23 == 0 ? 1 : 0.35 + random.unit() * 0.6
            let tint = VillageColor.hex([0xFFFFFF, 0xDCE6FF, 0xFFF1D6, 0xE9E2FF][index % 4]) * glow
            for (x, y) in [(-h, -h), (h, -h), (h, h), (-h, h)] { positions.append(at + right * x + top * y); colors.append(SIMD4(tint, 1)) }
            indices += [base, base + 1, base + 2, base, base + 2, base + 3]
        }
        let geometry = SCNGeometry(sources: [source(positions, .vertex, 3), source(colors, .color, 4)], elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        let material = flat()
        material.blendMode = .add
        geometry.firstMaterial = material
        return geometry
    }

    // 뭉게구름 하나. 둥근 덩어리를 옆으로 이어 붙이고 밑을 평평하게 자른다.
    private static func cloud(_ seed: Int, _ material: SCNMaterial) -> SCNGeometry {
        var random = VillageRandom(UInt64(seed) &* 131 &+ 9)
        let w = 24, h = 9, d = 13, unit: Float = 9
        var b = VillageBlocks(w, h, d, unit: unit), lumps: [(at: SIMD3<Float>, size: SIMD3<Float>)] = []
        let white = b.paint(.init(0xFFFFFF, .plain, .still, grain: 0.012)), count = 4 + Int(random.unit() * 3)
        for index in 0..<count {
            let t = Float(index) / Float(count - 1), big = 1 - abs(t - 0.45) * 1.25
            lumps.append((SIMD3(3 + t * 18, 0.6, 6 + random.range(-1.6, 1.6)), SIMD3(random.range(2.8, 3.8) + big * 2, 2 + big * random.range(3.2, 5.4), random.range(2.6, 3.4) + big * 2)))
        }
        for y in 0..<h {
            for z in 0..<d {
                for x in 0..<w {
                    let p = SIMD3(Float(x) + 0.5, Float(y) + 0.5, Float(z) + 0.5), rough = y == 0 ? 0 : (VillageNoise.hash(x + seed * 31, z * 17 + y, 62) - 0.5) * 0.24
                    if lumps.contains(where: { simd_length_squared((p - $0.at) / $0.size) < 1 + rough }) { b[x, y, z] = white }
                }
            }
        }
        var mesh = b.mesh(floor: true)
        mesh.shadeBelow(from: 0, to: Float(h) * unit * 0.6, floor: 0.86)
        mesh.round(center: SIMD3(0, -unit * 2, 0), amount: 0.55)
        return mesh.geometry(material)
    }

    func apply(_ light: VillageLight, hour: Float) {
        // 해는 낮에, 달은 밤에 뜬다. 빛의 방향과 같은 쪽에 있다.
        let toward = VillageLight.direction(hour: hour), daytime = VillageLight.daytime(hour)
        func set(_ value: SIMD3<Float>, _ key: String) { air.setValue(NSValue(scnVector3: SCNVector3(value)), forKey: key) }
        func set(_ value: Float, _ key: String) { air.setValue(NSNumber(value: value), forKey: key) }
        set(VillageColor.linear(light.sky), "zenith")
        set(VillageColor.linear(light.horizon), "horizon")
        set(VillageColor.linear(simd_min(light.beam * 1.05, SIMD3(repeating: 1))), "warm")
        set(toward, "toward")
        set(daytime ? max(0, 1 - toward.y * 1.75) * min(1, light.power * 1.3) : 0, "low")
        set(daytime ? 0 : 1, "night")
        set(1 - (1 - light.veil) * light.disc, "veil")
        stars.opacity = CGFloat(light.stars)
        stars.isHidden = light.stars < 0.02
        // 구름은 햇빛을 되비쳐 늘 밝다. 노을에는 물들고 밤에는 하늘빛에 잠긴다.
        // 구름도 사방의 빛을 온전히 받는다. 펫에게 맞춰 줄인 만큼을 되돌려 준다.
        let glow = VillageColor.linear(light.horizon * 0.5 + light.beam * light.power * 0.16) + light.dome - light.soft
        cloudMaterial.emission.contents = VillageLight.color(VillageColor.screen(simd_max(glow, SIMD3(repeating: 0))))
    }

    // 구름을 흘려보낸다. 바다 멀리 나가면 반대쪽에서 다시 들어온다.
    func step(_ dt: Float) {
        for cloud in drift {
            var at = cloud.node.simdPosition
            at.x += cloud.speed * dt
            if at.x > 2200 { at.x -= 4400 * ((at.x - 2200) / 4400).rounded(.up) }
            cloud.node.simdPosition = at
        }
        for index in ring.indices {
            ring[index].angle += ring[index].speed / ring[index].far * dt
            let cloud = ring[index], at = SIMD2(cos(cloud.angle), sin(cloud.angle)) * cloud.far
            cloud.node.simdPosition = SIMD3(at.x, cloud.node.simdPosition.y, at.y)
            // 넓은 쪽이 늘 마을을 본다.
            cloud.node.simdEulerAngles.y = -cloud.angle - .pi / 2
        }
    }
}
