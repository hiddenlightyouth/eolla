import Foundation
import Metal
import SceneKit
import simd

// 마을(VillageWorld)의 도형을 만드는 곳(docs/feature-village.md).
// 블록마다 노드를 두지 않고 꼭짓점을 직접 쌓아 한 덩어리로 그린다. 색은 꼭짓점에 넣고 재질은 모두가 같은 것을 쓴다.
// 그래서 땅과 집과 나무 수만 칸이 그리기 몇 번에 끝나고, 날씨가 바뀌면 색만 다시 칠한다(VillageLook).
// 여기 있는 것은 모두 계산뿐이라 메인 스레드 밖에서 만든다.

// 색 계산. 장면은 꼭짓점 색을 선형 값으로 보고 빛에 바로 곱하므로, 디자인에서 쓰는 sRGB 값을 선형으로 바꿔 둔다.
nonisolated enum VillageColor {
    static func channel(_ value: Float) -> Float { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
    static func linear(_ color: SIMD3<Float>) -> SIMD3<Float> { SIMD3(channel(color.x), channel(color.y), channel(color.z)) }
    // linear의 반대. 선형 값을 화면의 색(sRGB)으로 되돌린다.
    static func screen(_ color: SIMD3<Float>) -> SIMD3<Float> {
        func back(_ value: Float) -> Float { value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055 }
        return SIMD3(back(color.x), back(color.y), back(color.z))
    }
    static func hex(_ value: Int) -> SIMD3<Float> {
        linear(SIMD3(Float((value >> 16) & 255), Float((value >> 8) & 255), Float(value & 255)) / 255)
    }
    // 화면에서 보이는 밝기에 가까운 값. 색을 옅게 하거나 물들일 때 기준으로 쓴다.
    static func luminance(_ color: SIMD3<Float>) -> Float { simd_dot(color, SIMD3(0.2126, 0.7152, 0.0722)) }
    static func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> { a + (b - a) * t }
}

// 서로 기대지 않는 일을 여러 스레드에 나눠 한꺼번에 한다. 다 끝난 뒤에 돌아온다.
nonisolated enum VillageWork {
    static func each(_ count: Int, _ work: @Sendable (Int) -> Void) { DispatchQueue.concurrentPerform(iterations: count, execute: work) }
    // 수백만 번 도는 자리에 쓴다. 최적화하지 않은 빌드의 for-in은 한 번 돌 때마다 타입을 찾아보느라 셈보다 오래 걸린다.
    @inline(__always) static func loop(_ count: Int, _ body: (Int) -> Void) { var at = 0; while at < count { body(at); at += 1 } }
    // 차례는 번호대로다.
    static func map<Result>(_ count: Int, _ work: @Sendable (Int) -> Result) -> [Result] {
        var out = [Result?](repeating: nil, count: count)
        out.withUnsafeMutableBufferPointer { out in
            nonisolated(unsafe) let out = out.baseAddress!
            each(count) { out[$0] = work($0) }
        }
        return out.map { $0! }
    }
}

// 늘 같은 마을이 나오도록 씨앗으로 정해지는 난수와 잡음.
nonisolated struct VillageRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64
    init(_ seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func unit() -> Float { Float(next() >> 40) / Float(1 << 24) }
    mutating func range(_ low: Float, _ high: Float) -> Float { low + (high - low) * unit() }
}

// 땅을 짓는 동안 수백만 번 부른다. 최적화하지 않은 빌드(Xcode에서 바로 실행)에서도 빠르게 돌도록 32비트 셈을 UInt 하나로 한다.
nonisolated enum VillageNoise {
    // 칸 자리마다 정해진 0에서 1 사이의 값.
    static func hash(_ x: Int, _ y: Int, _ seed: Int = 0) -> Float {
        let low: UInt = 0xFFFF_FFFF
        var h = (UInt(bitPattern: x) &* 0x9E37_79B1 ^ UInt(bitPattern: y) &* 0x85EB_CA77 ^ UInt(bitPattern: seed) &* 0xC2B2_AE3D) & low
        h = (h ^ (h &>> 15)) &* 0x2C1B_3C6D & low
        h = (h ^ (h &>> 12)) &* 0x297A_2D39 & low
        h ^= h &>> 15
        return Float(h &>> 8) / 16_777_216
    }

    // 이웃한 값이 부드럽게 이어지는 잡음(0에서 1).
    static func smooth(_ x: Float, _ y: Float, _ seed: Int = 0) -> Float {
        let i = Int(x.rounded(.down)), k = Int(y.rounded(.down))
        let u = x - Float(i), v = y - Float(k)
        let a = u * u * (3 - 2 * u), b = v * v * (3 - 2 * v)
        let one = hash(i, k, seed), three = hash(i, k + 1, seed)
        let top = one + (hash(i + 1, k, seed) - one) * a, bottom = three + (hash(i + 1, k + 1, seed) - three) * a
        return top + (bottom - top) * b
    }
}

// 면의 결. 한 칸이 1픽셀인 무늬 그림(VillageAtlas)에서 재료마다 자기 자리를 쓴다.
nonisolated enum VillageTile: Int, CaseIterable, Sendable {
    case plain, rock, soil, stone, sand, leaf, roof, bark, ice, petal, birch
}

// 날씨에 따라 색이 바뀌는 방식.
nonisolated enum VillageTone: UInt8, Sendable {
    // 바뀌지 않는다(창틀, 간판, 문).
    case still
    // 풀과 잎. 추우면 바래고 더우면 노래진다. 눈이 오면 위쪽이 덮인다.
    case green
    // 흙, 모래, 돌, 나무, 지붕. 비에 젖으면 짙어지고 눈이 오면 위쪽이 덮인다.
    case matter
    // 꽃. 눈이 오면 파묻혀 거의 보이지 않는다.
    case bloom
    // 지붕. 흙과 같지만 눈이 오면 층층의 옆면까지 덮인다. 낮은 데서 보면 윗면이 거의 보이지 않기 때문이다.
    case roof
}

// 날씨마다의 겉모습.
nonisolated enum VillageLook: String, Sendable, CaseIterable, Codable {
    case clear, rain, snow, cold, hot

    // 펫이 모닥불을 찾는 날씨인지(VillageHearth).
    var chilly: Bool { self == .cold || self == .snow }

    private static let white = VillageColor.hex(0xF4F8FC)

    // base는 맑은 날의 색, up은 하늘을 보는 면인지, open은 위가 트인 정도(나무 밑이면 작다), seed는 면마다 다른 값이다.
    func paint(_ base: SIMD3<Float>, tone: VillageTone, up: Bool, open: Float, seed: Float) -> SIMD3<Float> {
        guard tone != .still else { return base }
        let grey = SIMD3(repeating: VillageColor.luminance(base))
        switch self {
        case .clear:
            return base
        case .rain:
            // 젖은 면은 짙고 선명하다.
            let wet: Float = up ? 0.26 * open : 0.12
            return VillageColor.mix(base, base * base * 1.35, wet) * (1 - wet * 0.35)
        case .snow:
            // 모닥불 곁(open이 0)에는 눈이 앉지 않는다.
            if up { return VillageColor.mix(base, Self.white * (0.94 + 0.06 * seed), tone == .bloom ? 0.8 : min(1, min(0.25, open) + 0.75 * open) * (seed > 0.06 ? 0.96 : 0.6)) }
            return VillageColor.mix(VillageColor.mix(base, grey, tone == .roof ? 0.1 : 0.28), Self.white, tone == .green ? 0.28 : tone == .roof ? (seed > 0.4 ? 0.72 : 0.5) : 0.06)
        case .cold:
            // 서리. 풀빛이 바래고 트인 자리에 하얗게 앉는다.
            let pale = VillageColor.mix(base, grey * SIMD3(1.04, 1.06, 1.1), tone == .green ? 0.42 : 0.2)
            let frost: Float = up && open > 0.5 && seed > 0.55 ? 0.46 : up ? 0.16 : 0
            return VillageColor.mix(pale, Self.white, frost)
        case .hot:
            return tone == .green ? VillageColor.mix(base, base * SIMD3(1.32, 1.02, 0.62) + SIMD3(0.03, 0.02, 0), 0.62) : base * SIMD3(1.05, 1.01, 0.94)
        }
    }
}

// 꼭짓점 하나. 마을은 꼭짓점이 백만 개에 가까워 쌓는 동안에도 값을 줄여 적는다(44바이트).
nonisolated struct VillageVertex: Sendable {
    // 자리, 방향, 무늬 자리, 흔들림, 비켜날 때 함께 움직이는 물건의 번호(VillageThing, 첫 바이트). 그래픽 장치에 이대로 올린다(VillageBuffer).
    struct Frame: Sendable { var place: (Float, Float, Float); var normal: SIMD4<Int8>; var coord: (Float, Float); var bend: (UInt16, UInt16); var mark = SIMD4<UInt8>.zero }
    // 색을 칠할 때 쓰는 값(VillageCoat). shade는 맑은 날의 색과 그 자리가 받는 빛(구석이면 어둡다)이고 0에서 2까지를 두 바이트로 적는다. 따로 두어야 눈이 덮어도 구석의 그늘이 남는다.
    // trait은 날씨에 따라 바뀌는 방식(VillageTone), 위를 보는지, 트인 정도, 면마다 다른 값이다.
    struct Coat: Sendable { var shade: (UInt16, UInt16, UInt16, UInt16); var trait: SIMD4<UInt8> }

    private(set) var frame: Frame
    private(set) var coat: Coat

    // bend는 바람에 흔들리는 정도(x)와 빛이 비쳐 드는 잎인지(y)다. 땅에서는 물에 잠긴 정도(x)다.
    init(_ place: SIMD3<Float>, normal: SIMD3<Float>, shade: SIMD4<Float>, coord: SIMD2<Float>, bend: SIMD2<Float> = .zero, tone: VillageTone, up: Bool, open: Float, seed: Float) {
        frame = Frame(place: (place.x, place.y, place.z), normal: VillageBuffer.small(normal), coord: (coord.x, coord.y), bend: (VillageBuffer.half(bend.x), VillageBuffer.half(bend.y)))
        coat = Coat(shade: Self.pack(shade), trait: SIMD4(tone.rawValue, up ? 1 : 0, Self.byte(open), Self.byte(seed)))
    }

    var place: SIMD3<Float> {
        get { SIMD3(frame.place.0, frame.place.1, frame.place.2) }
        set { frame.place = (newValue.x, newValue.y, newValue.z) }
    }
    var normal: SIMD3<Float> {
        get { SIMD3(Float(frame.normal.x), Float(frame.normal.y), Float(frame.normal.z)) / 127 }
        set { frame.normal = VillageBuffer.small(newValue) }
    }
    var shade: SIMD4<Float> {
        get { coat.color }
        set { coat.shade = Self.pack(newValue) }
    }

    mutating func mark(_ id: UInt8) { frame.mark.x = id }
    // 90도씩(turns) 돌리고 키워 옮긴다.
    mutating func move(turns: Int, scale: Float, by offset: SIMD3<Float>) {
        let (x, y, z) = frame.place, side = frame.normal
        switch turns {
        case 1: frame.place = (z, y, -x); frame.normal = SIMD4(side.z, side.y, -side.x, 0)
        case 2: frame.place = (-x, y, -z); frame.normal = SIMD4(-side.x, side.y, -side.z, 0)
        case 3: frame.place = (-z, y, x); frame.normal = SIMD4(-side.z, side.y, side.x, 0)
        default: break
        }
        frame.place = (frame.place.0 * scale + offset.x, frame.place.1 * scale + offset.y, frame.place.2 * scale + offset.z)
    }
    mutating func bend(_ value: SIMD2<Float>) { frame.bend = (VillageBuffer.half(value.x), VillageBuffer.half(value.y)) }
    mutating func close(_ open: Float) { coat.trait.z = Self.byte(Float(coat.trait.z) / 255 * open) }

    private static func byte(_ value: Float) -> UInt8 { UInt8(min(1, max(0, value)) * 255 + 0.5) }
    private static func pack(_ shade: SIMD4<Float>) -> (UInt16, UInt16, UInt16, UInt16) {
        let scaled = simd_clamp(shade, SIMD4(repeating: 0), SIMD4(repeating: 1.99)) * 32_768 + 0.5
        return (UInt16(scaled.x), UInt16(scaled.y), UInt16(scaled.z), UInt16(scaled.w))
    }
}

nonisolated extension VillageVertex.Coat {
    var color: SIMD4<Float> { SIMD4(Float(shade.0), Float(shade.1), Float(shade.2), Float(shade.3)) / 32_768 }
}

// 꼭짓점을 쌓는 그릇. 길이는 펫의 한 칸이 1이다.
nonisolated struct VillageMesh: Sendable {
    private(set) var vertices: [VillageVertex] = []
    private(set) var indices: [UInt32] = []

    var isEmpty: Bool { indices.isEmpty }
    var triangles: Int { indices.count / 3 }

    // 세모마다 차지한 네모의 낮은 귀퉁이와 높은 귀퉁이, 면이 위를 보는 정도(1이면 윗면, -1이면 아랫면). inward를 주면 면이 보는 쪽의 반대로, 곧 도형의 안쪽으로 그만큼 옮겨서 센다.
    func faces(_ range: Range<Int>? = nil, inward: Float = 0, _ body: (_ low: SIMD3<Float>, _ high: SIMD3<Float>, _ up: Float) -> Void) {
        let range = range ?? 0..<indices.count
        vertices.withUnsafeBufferPointer { vertices in
            indices.withUnsafeBufferPointer { indices in
                VillageWork.loop(range.count / 3) { face in
                    let at = range.lowerBound + face * 3, one = vertices[Int(indices[at])], a = one.place, b = vertices[Int(indices[at + 1])].place, c = vertices[Int(indices[at + 2])].place, shift = one.normal * inward
                    body(simd_min(simd_min(a, b), c) - shift, simd_max(simd_max(a, b), c) - shift, one.normal.y)
                }
            }
        }
    }
    func corners(_ range: Range<Int>? = nil, _ body: (_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>) -> Void) {
        let range = range ?? 0..<indices.count
        vertices.withUnsafeBufferPointer { vertices in
            indices.withUnsafeBufferPointer { indices in
                VillageWork.loop(range.count / 3) { face in
                    let at = range.lowerBound + face * 3
                    body(vertices[Int(indices[at])].place, vertices[Int(indices[at + 1])].place, vertices[Int(indices[at + 2])].place)
                }
            }
        }
    }
    // 세모를 위에서 내려다본 자리(x, z)의 높이. 세모 밖이거나 곧추선 면이면 nil.
    static func height(of a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, at spot: SIMD2<Float>) -> Float? {
        let u = SIMD2(b.x - a.x, b.z - a.z), v = SIMD2(c.x - a.x, c.z - a.z), p = spot - SIMD2(a.x, a.z), area = simd_cross(u, v).z
        guard abs(area) > 1e-4 else { return nil }
        let s = simd_cross(p, v).z / area, t = simd_cross(u, p).z / area
        return s > -1e-3 && t > -1e-3 && s + t < 1.001 ? a.y + (b.y - a.y) * s + (c.y - a.y) * t : nil
    }

    // 면 하나를 칠하는 방법.
    struct Paint: Sendable {
        var color: SIMD3<Float>
        var tile: VillageTile = .plain
        var tone: VillageTone = .matter
        // 면마다 밝기를 조금씩 흔드는 정도. 크면 블록마다 얼룩져 눈이 어지럽다.
        var grain: Float = 0.018

        init(_ hex: Int, _ tile: VillageTile = .plain, _ tone: VillageTone = .matter, grain: Float = 0.018) {
            color = VillageColor.hex(hex)
            self.tile = tile
            self.tone = tone
            self.grain = grain
        }

        init(color: SIMD3<Float>, _ tile: VillageTile = .plain, _ tone: VillageTone = .matter, grain: Float = 0.018) {
            self.color = color
            self.tile = tile
            self.tone = tone
            self.grain = grain
        }
    }

    // 사각형 면 하나. corners는 바깥에서 볼 때 시계 반대 방향이고, light는 꼭짓점마다 받는 빛(구석의 그늘)이다.
    // offset은 무늬 그림에서 쓸 자리(픽셀), span은 면의 가로와 세로 픽셀 수다. 무늬 하나의 폭(64)을 넘는 면은 만들지 않는다.
    mutating func quad(_ corners: (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>, SIMD3<Float>), normal: SIMD3<Float>, paint: Paint,
                       light: SIMD4<Float> = SIMD4(repeating: 1), offset: SIMD2<Float> = .zero, span: SIMD2<Float> = SIMD2(8, 8), open: Float = 1, seed: Float = 0.5) {
        let base = UInt32(vertices.count), tint = paint.color * (1 + (seed - 0.5) * 2 * paint.grain)
        let cell = VillageAtlas.cell(paint.tile), inset: Float = 0.02
        let low = SIMD2(offset.x + inset, offset.y + inset), high = SIMD2(offset.x + span.x - inset, offset.y + span.y - inset)
        for (point, light, spot) in [(corners.0, light.x, SIMD2(low.x, high.y)), (corners.1, light.y, high), (corners.2, light.z, SIMD2(high.x, low.y)), (corners.3, light.w, low)] {
            vertices.append(VillageVertex(point, normal: normal, shade: SIMD4(tint, light), coord: (cell + spot) / VillageAtlas.size, tone: paint.tone, up: normal.y > 0.5, open: open, seed: seed))
        }
        // 그늘이 한쪽 모서리에만 있을 때 대각선을 바꿔 나눠야 그늘이 비스듬히 갈라져 보이지 않는다.
        if light.x + light.z >= light.y + light.w {
            indices += [base, base + 1, base + 2, base, base + 2, base + 3]
        } else {
            indices += [base + 1, base + 2, base + 3, base + 1, base + 3, base]
        }
    }

    // 땅 윗면 하나. 색은 섬 전체를 그린 그림(VillageCanvas)에서 제자리를 쓴다. reach는 섬 가운데에서 그림 끝까지의 거리다.
    mutating func top(_ corners: (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>, SIMD3<Float>), reach: Float, wet: Float = 0) {
        let base = UInt32(vertices.count)
        for point in [corners.0, corners.1, corners.2, corners.3] {
            vertices.append(VillageVertex(point, normal: SIMD3(0, 1, 0), shade: SIMD4(repeating: 1), coord: SIMD2((point.x + reach) / (reach * 2), (point.z + reach) / (reach * 2)),
                                          bend: SIMD2(wet, 0), tone: .still, up: true, open: 1, seed: 0.5))
        }
        indices += [base, base + 1, base + 2, base, base + 2, base + 3]
    }

    // 풀잎 한 장. 땅과 같은 빛을 받아 밑동이 땅에 이어지고, 끝으로 갈수록 가늘고 밝으며 바람에 더 흔들린다. lean은 잎이 기우는 쪽과 정도(칸)다.
    mutating func blade(at: SIMD3<Float>, width: Float, tall: Float, turn: Float, lean: SIMD2<Float>, base low: SIMD3<Float>, tip: SIMD3<Float>, light: Float, open: Float, seed: Float, tone: VillageTone = .green) {
        let base = UInt32(vertices.count), side = SIMD3(cos(turn), 0, sin(turn)) * width / 2, over = SIMD3(lean.x, 0, lean.y)
        let cell = VillageAtlas.cell(.plain) / VillageAtlas.size, waist = at + over * 0.36 + SIMD3(0, tall * 0.56, 0)
        for (point, rise) in [(at - side, 0), (at + side, 0), (waist + side * 0.82, 0.56), (waist - side * 0.82, 0.56), (at + over + SIMD3(0, tall, 0), 1)] as [(SIMD3<Float>, Float)] {
            vertices.append(VillageVertex(point, normal: SIMD3(0, 1, 0), shade: SIMD4(VillageColor.mix(low, tip, rise), light * (0.9 + 0.2 * rise)), coord: cell + SIMD2(4, 4) / VillageAtlas.size,
                                          bend: SIMD2(tall * 0.2 * rise * rise, 0.35), tone: tone, up: false, open: open, seed: seed))
        }
        indices += [base, base + 1, base + 2, base, base + 2, base + 3, base + 3, base + 2, base + 4]
    }

    // 바닥에서 높을수록 바람에 더 흔들리게 한다. leaf는 햇빛이 비쳐 드는 정도다.
    mutating func sway(_ amount: Float, from low: Float = 0, over height: Float, leaf: Float = 0) {
        for index in vertices.indices { vertices[index].bend(SIMD2(amount * pow(max(0, min(1.4, (vertices[index].place.y - low) / height)), 1.3), leaf)) }
    }

    // 상자 하나. at은 가운데, turn은 가운데를 축으로 돌리는 회전이다. 가려질 면은 skip으로 뺀다(축 순서 x, y, z의 양수와 음수: 1, 2, 4, 8, 16, 32).
    mutating func box(at: SIMD3<Float>, size: SIMD3<Float>, paint: Paint, turn: simd_quatf? = nil, skip: Int = 0, seed: Float? = nil, foot: Float = 1, open: Float = 1) {
        let half = size / 2
        let seed = seed ?? VillageNoise.hash(Int(at.x * 7), Int(at.z * 7), Int(at.y * 5))
        for axis in 0..<3 {
            let u = (axis + 1) % 3, v = (axis + 2) % 3
            for (side, sign) in [Float(1), -1].enumerated() where skip & (1 << (axis * 2 + side)) == 0 {
                var normal = SIMD3<Float>.zero
                normal[axis] = sign
                // 옆면은 늘 세로가 위아래가 되게 돌려 기와 무늬가 눕지 않는다.
                func corner(_ a: Float, _ b: Float) -> SIMD3<Float> {
                    var point = SIMD3<Float>.zero
                    point[axis] = sign * half[axis]
                    point[u] = a * half[u]
                    point[v] = b * half[v]
                    return point
                }
                var ring: (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)
                var span: SIMD2<Float>
                switch axis {
                case 0: ring = sign > 0 ? (corner(-1, 1), corner(-1, -1), corner(1, -1), corner(1, 1)) : (corner(-1, -1), corner(-1, 1), corner(1, 1), corner(1, -1)); span = SIMD2(size.z, size.y)
                case 1: ring = sign > 0 ? (corner(1, -1), corner(1, 1), corner(-1, 1), corner(-1, -1)) : (corner(-1, -1), corner(-1, 1), corner(1, 1), corner(1, -1)); span = SIMD2(size.x, size.z)
                default: ring = sign > 0 ? (corner(-1, -1), corner(1, -1), corner(1, 1), corner(-1, 1)) : (corner(1, -1), corner(-1, -1), corner(-1, 1), corner(1, 1)); span = SIMD2(size.x, size.y)
                }
                // foot이 1보다 작으면 아래쪽 꼭짓점을 그만큼 어둡게 한다(땅에 닿는 자리의 그늘).
                func shade(_ point: SIMD3<Float>) -> Float { point.y < 0 && axis != 1 ? foot : 1 }
                let light = SIMD4(shade(ring.0), shade(ring.1), shade(ring.2), shade(ring.3))
                let place = { (point: SIMD3<Float>) -> SIMD3<Float> in at + (turn?.act(point) ?? point) }
                let start = SIMD2<Float>(Float(Int(seed * 97) % 4) * 8, Float(Int(seed * 61) % 4) * 8)
                quad((place(ring.0), place(ring.1), place(ring.2), place(ring.3)), normal: turn?.act(normal) ?? normal, paint: paint, light: light,
                     offset: start, span: SIMD2(min(32, span.x), min(32, span.y)), open: open, seed: seed)
            }
        }
    }

    // 다른 도형을 옮기고 돌려(turns: 90도씩) 붙인다. 같은 나무와 집을 여러 번 만들지 않게 한다. mark는 이 물건의 번호다(VillageThing).
    mutating func stamp(_ other: VillageMesh, at offset: SIMD3<Float>, turns: Int = 0, scale: Float = 1, tint: SIMD3<Float> = SIMD3(repeating: 1), open: Float = 1, mark: UInt8 = 0) {
        let base = UInt32(vertices.count), first = vertices.count, start = indices.count, turns = ((turns % 4) + 4) % 4, same = tint == SIMD3(repeating: 1)
        vertices += other.vertices
        vertices.withUnsafeMutableBufferPointer { vertices in
            VillageWork.loop(vertices.count - first) { at in
                vertices[first + at].move(turns: turns, scale: scale, by: offset)
                if !same { vertices[first + at].shade *= SIMD4(tint, 1) }
                if open != 1 { vertices[first + at].close(open) }
                if mark > 0 { vertices[first + at].mark(mark) }
            }
        }
        indices += other.indices
        indices.withUnsafeMutableBufferPointer { indices in VillageWork.loop(indices.count - start) { indices[start + $0] += base } }
    }

    // 세로 아래쪽을 어둡게 한다. 나무갓과 집처럼 큰 덩어리에 위아래의 밝기 차이를 준다.
    mutating func shadeBelow(from low: Float, to high: Float, floor: Float) {
        guard high > low else { return }
        for index in vertices.indices { vertices[index].shade.w *= floor + (1 - floor) * min(1, max(0, (vertices[index].place.y - low) / (high - low))) }
    }

    // 면의 방향을 가운데에서 바깥으로 조금 틀어, 네모난 덩어리도 둥근 것처럼 빛을 받게 한다(나무갓, 덤불).
    // 가운데를 바라보는 면(구름의 밑, 튀어나온 잎의 아래쪽)은 그대로 둔다. 틀면 아래를 보던 면이 위를 보게 되어 허옇게 뜬다.
    mutating func round(center: SIMD3<Float>, amount: Float) {
        for index in vertices.indices {
            let out = vertices[index].place - center
            guard simd_length_squared(out) > 0.01, simd_dot(out, vertices[index].normal) > 0 else { continue }
            vertices[index].normal = simd_normalize(vertices[index].normal * (1 - amount) + simd_normalize(out) * amount)
        }
    }

    // MARK: 도형으로 바꾸기

    // 다시 칠하는 데 필요한 것만 남긴 겉옷.
    var coat: VillageCoat { VillageCoat(vertices.map(\.coat)) }

    // 자리와 방향과 무늬. 날씨가 바뀌어도 그대로 쓴다. 두 번째 무늬 자리에는 흔들리는 정도를 싣는다(VillageShade).
    var shape: VillageBuffer.Shape { VillageBuffer.shape(vertices, indices) }

    func geometry(_ material: SCNMaterial, look: VillageLook = .clear) -> SCNGeometry { shape.geometry(coat.colors(look), material) }
}

// 도형의 색. 도형을 그래픽 카드에 올린 뒤에도 날씨가 바뀔 때 다시 칠하려고 남겨 둔다.
nonisolated struct VillageCoat: Sendable {
    private let coats: [VillageVertex.Coat]
    init(_ coats: [VillageVertex.Coat]) { self.coats = coats }

    // 날씨에 맞춰 칠한 색.
    func colors(_ look: VillageLook) -> SCNGeometrySource? {
        VillageBuffer.tints(coats.count) { index in
            let coat = coats[index], shade = coat.color, trait = coat.trait
            let color = look.paint(SIMD3(shade.x, shade.y, shade.z), tone: VillageTone(rawValue: trait.x) ?? .still, up: trait.y == 1, open: Float(trait.z) / 255, seed: Float(trait.w) / 255)
            return color * shade.w
        }
    }
}

// 재료마다의 결을 한 장에 모은 무늬 그림. 꼭짓점 색에 곱한다. 한 칸이 1픽셀이라 펫의 블록과 굵기가 같다.
// 어두운 데는 조금 푸르고 밝은 데는 조금 노랗게 해 색이 탁해지지 않게 한다.
nonisolated enum VillageAtlas {
    static let tile = 64
    static let columns = 8
    static let rows = 2
    static let size = SIMD2<Float>(Float(tile * columns), Float(tile * rows))
    // 결의 세기(1이면 그린 그대로). 옅어야 넓은 면이 고르게 보이고 그 앞의 펫이 눈에 들어온다.
    private static let depth: Float = 0.42

    static func cell(_ tile: VillageTile) -> SIMD2<Float> {
        SIMD2(Float(tile.rawValue % columns * Self.tile), Float(tile.rawValue / columns * Self.tile))
    }

    // 밝기 하나로 색을 만든다. 어두울수록 푸른 쪽이 덜 어둡다.
    private static func tone(_ value: Float, cool: Float = 0.3) -> SIMD3<Float> {
        let dark = max(0, 1 - value)
        return SIMD3(value - dark * cool * 0.35, value, min(1, value + dark * cool))
    }

    // 잎이 겹친 결. 잎 하나는 두세 칸이고 사이의 틈은 어둡다.
    private static func leaves(_ x: Int, _ y: Int, _ seed: Int, floor: Float) -> Float {
        var best: Float = floor, rank: Float = -1
        for i in (x / 4 - 1)...(x / 4 + 1) {
            for k in (y / 4 - 1)...(y / 4 + 1) {
                let center = SIMD2(Float(i * 4) + VillageNoise.hash(i, k, seed) * 4, Float(k * 4) + VillageNoise.hash(i, k, seed + 1) * 4), away = SIMD2(Float(x) + 0.5, Float(y) + 0.5) - center
                let flat = VillageNoise.hash(i, k, seed + 2) > 0.5, d = simd_length(away / (flat ? SIMD2(2.3, 1.4) : SIMD2(1.4, 2.3))), order = VillageNoise.hash(i, k, seed + 3)
                guard d < 1, order > rank else { continue }
                rank = order
                best = 0.84 + 0.12 * order + (away.y < -0.4 ? 0.05 : away.y > 0.9 ? -0.09 : 0)
            }
        }
        return best
    }

    // 픽셀 하나의 색(0에서 1). 무늬는 64칸마다 되풀이되지 않아도 된다. 면은 늘 한 무늬 안에서만 자리를 고른다.
    private static func value(_ tile: VillageTile, _ x: Int, _ y: Int) -> SIMD3<Float> {
        let n = VillageNoise.hash(x, y, tile.rawValue * 31 + 7), blotch = VillageNoise.smooth(Float(x) / 5, Float(y) / 5, tile.rawValue * 31 + 13)
        switch tile {
        case .plain: return tone(0.975 + 0.015 * n + 0.01 * blotch)
        case .rock:
            // 비스듬히 갈라진 금과 층. 금 바로 아래는 빛을 받아 밝다.
            func crack(_ x: Int, _ y: Int) -> Bool {
                abs(VillageNoise.smooth(Float(x) / 11 + Float(y) / 30, Float(y) / 7, 41) - 0.5) < 0.035 || (VillageNoise.hash(x / 9, y / 8, 42) > 0.62 && x % 9 == (y / 3) % 3 + 2)
            }
            if crack(x, y) { return tone(0.76) }
            if crack(x, y - 1) || crack(x - 1, y) { return tone(1) }
            return tone(0.9 + 0.03 * n + 0.05 * blotch)
        case .soil:
            let clod = VillageNoise.hash(x / 2, y / 2, 43)
            if VillageNoise.hash(x / 3, y / 2, 44) > 0.95 { return tone(1, cool: 0) }
            return tone((clod < 0.12 ? 0.79 : 0.88) + 0.05 * n + 0.05 * blotch)
        case .stone: return tone((VillageNoise.hash(x / 2, y / 2, 45) < 0.08 ? 0.85 : 0.925) + 0.035 * n + 0.04 * blotch)
        case .sand: return tone(0.955 + 0.045 * n, cool: 0)
        case .leaf: return tone(leaves(x, y, 101, floor: 0.68), cool: 0.5)
        case .petal: return tone(leaves(x, y, 111, floor: 0.82), cool: 0.6)
        case .roof:
            // 비늘처럼 겹친 기와. 한 장은 여섯 칸에 네 칸이다.
            let line = y / 4, across = (x + line % 2 * 3) % 6, down = y % 4, piece = VillageNoise.hash((x + line % 2 * 3) / 6, line, 93)
            if down == 3 { return tone(across == 0 || across == 5 ? 0.66 : 0.74) }
            if across == 5 { return tone(0.82) }
            return tone((down == 0 ? 0.88 : down == 2 ? 0.99 : 0.95) - 0.07 * piece)
        case .bark:
            let groove = VillageNoise.hash(x, (y + x * 5) / 7, 81) < 0.3
            if groove { return tone(0.74) }
            return tone(VillageNoise.hash(x - 1, (y + (x - 1) * 5) / 7, 81) < 0.3 ? 1 : 0.9 + 0.05 * n, cool: 0.1)
        case .birch:
            // 자작나무의 하얀 껍질과 가로로 난 검은 자국.
            if VillageNoise.hash(x / 3, y, 82) > 0.92 { return SIMD3(0.36, 0.33, 0.32) }
            return tone(0.95 + 0.05 * n)
        case .ice:
            let line = y / 8, across = (x + line % 2 * 6) % 12
            if y % 8 == 7 || across == 11 { return SIMD3(0.76, 0.86, 0.95) }
            return tone((y % 8 == 0 || across == 0 ? 1 : 0.955) + 0.02 * blotch)
        }
    }

    static func image() -> (any MTLTexture)? {
        let width = tile * columns, height = tile * rows
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for kind in VillageTile.allCases {
            let left = kind.rawValue % columns * tile, top = kind.rawValue / columns * tile
            for y in 0..<tile {
                for x in 0..<tile {
                    let color = simd_clamp(SIMD3(repeating: 1) - (SIMD3(repeating: 1) - value(kind, x, y)) * depth, SIMD3(repeating: 0), SIMD3(repeating: 1)) * 255, at = ((top + y) * width + left + x) * 4
                    bytes[at] = UInt8(color.x); bytes[at + 1] = UInt8(color.y); bytes[at + 2] = UInt8(color.z)
                }
            }
        }
        return VillageBuffer.picture(bytes, width: width, height: height, linear: true)
    }
}

// 집과 나무를 쌓는 작은 블록 상자. 다 쌓은 뒤 겉면만 도형으로 만들고, 블록이 만나는 구석을 어둡게 한다.
nonisolated struct VillageBlocks: Sendable {
    let w: Int, h: Int, d: Int
    // 블록 하나의 크기(칸).
    let unit: Float
    private var cells: [UInt16]
    private var paints: [VillageMesh.Paint] = []

    init(_ w: Int, _ h: Int, _ d: Int, unit: Float) {
        self.w = w
        self.h = h
        self.d = d
        self.unit = unit
        cells = Array(repeating: 0, count: w * h * d)
    }

    // 물감을 등록하고 번호를 받는다. 0은 빈 칸이다.
    mutating func paint(_ paint: VillageMesh.Paint) -> UInt16 {
        paints.append(paint)
        return UInt16(paints.count)
    }

    subscript(x: Int, y: Int, z: Int) -> UInt16 {
        get { x >= 0 && y >= 0 && z >= 0 && x < w && y < h && z < d ? cells[(y * d + z) * w + x] : 0 }
        set { if x >= 0 && y >= 0 && z >= 0 && x < w && y < h && z < d { cells[(y * d + z) * w + x] = newValue } }
    }

    mutating func fill(_ xs: ClosedRange<Int>, _ ys: ClosedRange<Int>, _ zs: ClosedRange<Int>, _ paint: UInt16) {
        for y in ys { for z in zs { for x in xs { self[x, y, z] = paint } } }
    }

    // 겉면만 모은 도형. 원점은 바닥 가운데다. 바닥에 닿는 밑면은 보이지 않아 빼고, 공중에 뜨는 것(구름)은 floor로 넣는다.
    func mesh(floor: Bool = false) -> VillageMesh {
        var mesh = VillageMesh()
        let shift = SIMD3(Float(w) / 2, 0, Float(d) / 2)
        for y in 0..<h {
            for z in 0..<d {
                for x in 0..<w {
                    let value = cells[(y * d + z) * w + x]
                    guard value > 0 else { continue }
                    let paint = paints[Int(value) - 1]
                    let seed = VillageNoise.hash(x * 3 + y * 7, z * 5 + y, Int(value))
                    let at = SIMD3(x, y, z)
                    for axis in 0..<3 {
                        for sign in [1, -1] {
                            var ahead = SIMD3<Int>.zero
                            ahead[axis] = sign
                            guard self[x + ahead.x, y + ahead.y, z + ahead.z] == 0, floor || !(axis == 1 && sign < 0 && y == 0) else { continue }
                            face(&mesh, at: at, axis: axis, sign: sign, shift: shift, paint: paint, seed: seed)
                        }
                    }
                }
            }
        }
        return mesh
    }

    private func face(_ mesh: inout VillageMesh, at: SIMD3<Int>, axis: Int, sign: Int, shift: SIMD3<Float>, paint: VillageMesh.Paint, seed: Float) {
        // 면에서 가로와 세로가 되는 축. 옆면의 세로는 늘 y다.
        let right: SIMD3<Int>, up: SIMD3<Int>
        switch (axis, sign) {
        case (0, 1): right = SIMD3(0, 0, -1); up = SIMD3(0, 1, 0)
        case (0, _): right = SIMD3(0, 0, 1); up = SIMD3(0, 1, 0)
        case (1, 1): right = SIMD3(1, 0, 0); up = SIMD3(0, 0, -1)
        case (1, _): right = SIMD3(1, 0, 0); up = SIMD3(0, 0, 1)
        case (_, 1): right = SIMD3(1, 0, 0); up = SIMD3(0, 1, 0)
        default: right = SIMD3(-1, 0, 0); up = SIMD3(0, 1, 0)
        }
        var out = SIMD3<Int>.zero
        out[axis] = sign
        let front = at &+ out
        // 면 앞의 여덟 이웃으로 모서리마다 그늘을 정한다.
        func solid(_ step: SIMD3<Int>) -> Int { let p = front &+ step; return self[p.x, p.y, p.z] > 0 ? 1 : 0 }
        func light(_ a: Int, _ b: Int) -> Float {
            let side = solid(right &* SIMD3(repeating: a)), top = solid(up &* SIMD3(repeating: b))
            let corner = solid(right &* SIMD3(repeating: a) &+ up &* SIMD3(repeating: b))
            return [1, 0.92, 0.84, 0.75][side + top == 2 ? 3 : side + top + corner]
        }
        let center = (SIMD3<Float>(Float(at.x), Float(at.y), Float(at.z)) + SIMD3(repeating: 0.5) - shift) * unit
        let half = unit / 2
        let r = SIMD3<Float>(Float(right.x), Float(right.y), Float(right.z)) * half, u = SIMD3<Float>(Float(up.x), Float(up.y), Float(up.z)) * half
        let normal = SIMD3<Float>(Float(out.x), Float(out.y), Float(out.z))
        let middle = center + normal * half
        // 무늬는 이웃한 블록과 이어지게 자리로 고른다.
        let across = axis == 0 ? at.z : at.x, along = axis == 1 ? at.z : h - 1 - at.y
        let pixels = Int(unit), offset = SIMD2<Float>(Float(across * pixels % 56), Float(along * pixels % 56))
        // 위가 트인 정도. 바로 위로 네 칸 안에 블록이 있으면 눈이 덜 쌓인다.
        var open: Float = 1
        if axis == 1, sign > 0 { for step in 2...5 where self[at.x, at.y + step, at.z] > 0 { open = 0.2; break } }
        mesh.quad((middle - r - u, middle + r - u, middle + r + u, middle - r + u), normal: normal, paint: paint,
                  light: SIMD4(light(-1, -1), light(1, -1), light(1, 1), light(-1, 1)), offset: offset, span: SIMD2(unit, unit), open: open, seed: seed)
    }
}
