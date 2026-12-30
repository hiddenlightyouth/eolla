import Foundation
import Metal
import simd

// 섬의 땅 그림(docs/feature-village.md). 위에서 내려다본 땅을 한 칸에 1픽셀로 칠해 펫의 블록과 굵기가 같다.
// 풀밭과 길이 자연스럽게 섞이고, 조약돌과 광장의 돌, 나무 밑에 떨어진 꽃잎, 벽과 나무가 땅에 닿는 자리의 그늘까지 한 장에 담는다.
// 날씨가 바뀌면 같은 그림을 다른 색으로 다시 칠한다(VillageLook).
nonisolated struct VillageCanvas: Sendable {
    typealias V2 = SIMD2<Float>
    typealias V3 = SIMD3<Float>

    // 한 변의 픽셀 수. 섬 전체가 한 장이다.
    static let size = Int(VillageTerrain.half * 2)

    // 물건이 땅에 닿는 자리의 그늘(칸 좌표). reach만큼 밖으로 번진다.
    struct Stain: Sendable { let at: V2, half: V2, reach: Float, amount: Float }
    // 흩어진 꽃잎과 잎. 가운데가 가장 촘촘하다.
    struct Litter: Sendable { let at: V2, radius: Float, colors: [Int], amount: Float }

    // 픽셀마다 맑은 날의 색(sRGB)과 방식(w), 받는 빛(x)과 하늘이 트인 정도(y).
    private var inks: [SIMD4<UInt8>]
    private var lights: [SIMD2<UInt8>]

    // 모닥불에서 이만큼까지는 눈이 다 녹고, 여기서부터는 그대로 쌓인다(칸).
    private static let thaw: ClosedRange<Float> = 17...36

    // MARK: 물감

    private static func rgb(_ hex: Int) -> V3 { V3(Float((hex >> 16) & 255), Float((hex >> 8) & 255), Float(hex & 255)) / 255 }
    private static func mix(_ a: V3, _ b: V3, _ t: Float) -> V3 { a + (b - a) * min(1, max(0, t)) }
    private static func step(_ low: Float, _ high: Float, _ x: Float) -> Float { VillageTerrain.ease((x - low) / (high - low)) }

    // 바탕, 섞이는 색, 밝은 얼룩, 어두운 얼룩. 서로 가까워야 넓은 풀밭이 한 장으로 보인다.
    private static let grass = (rgb(0x9FD66A), rgb(0x90CD62), rgb(0xAEDD76), rgb(0x82C35B))
    private static let meadow = (rgb(0xA8DA6C), rgb(0x99D065), rgb(0xB8E27B), rgb(0x8AC65E))
    private static let forest = (rgb(0x8ACA60), rgb(0x7DBF5A), rgb(0x99D26B), rgb(0x70B355))
    private static let sand = (rgb(0xFBEDC8), rgb(0xF6E5BB))
    private static let trail = (rgb(0xF2E2BB), rgb(0xECD9AE))
    private static let rock = (rgb(0xCBCFCA), rgb(0xBDC3C0))
    private static let stones = (rgb(0xEFE6D6), rgb(0xE8DDCA))

    // 바닥에 칠할 것 한 가지: 색, 방식, 눈이 쌓이는 정도.
    private struct Ink { var color: V3; var tone: VillageTone; var open: Float = 1 }

    // MARK: 그리기

    init() {
        inks = []
        lights = []
    }

    // warm은 모닥불의 자리다. 그 둘레에는 눈과 서리가 내려앉지 않는다.
    init(_ terrain: VillageTerrain, stains: [Stain] = [], litters: [Litter] = [], warm: V2? = nil) {
        let size = Self.size
        var inks = [SIMD4<UInt8>](repeating: .zero, count: size * size), lights = [SIMD2<UInt8>](repeating: .zero, count: size * size)
        // 그늘과 마당은 자기 둘레만 칠하면 되므로 먼저 따로 깔아 둔다.
        var contact = [Float](repeating: 1, count: size * size), yarded = [Int16](repeating: -1, count: size * size)
        for stain in stains {
            Self.around(stain.at, stain.half + V2(repeating: stain.reach)) { at, p in
                let q = simd_abs(p - stain.at) - stain.half, away = simd_length(simd_max(q, .zero))
                contact[at] *= 1 - stain.amount * pow(max(0, 1 - away / stain.reach), 1.6)
            }
        }
        for (index, yard) in terrain.yards.enumerated() {
            Self.around(yard.at, yard.half + V2(repeating: 5)) { at, p in
                let q = simd_abs(p - yard.at) - yard.half + V2(repeating: yard.round), away = simd_length(simd_max(q, .zero)) + min(max(q.x, q.y), 0) - yard.round
                if away < (VillageNoise.smooth(p.x / 5, p.y / 5, 63) - 0.5) * 3 + (VillageNoise.hash(Int(p.x), Int(p.y), 64) - 0.5) * 1.1 { yarded[at] = Int16(index) }
            }
        }
        // 기둥마다 한 번만 살펴 둔다. 길과 물에서 멀고 둘레가 평평한 자리가 대부분이라 픽셀마다 무거운 계산을 건너뛴다.
        // 여러 스레드가 같은 배열을 쥐면 서로 기다리므로 자리만 넘긴다(VillageTerrain.View).
        let posts = VillageTerrain.posts, kinds = terrain.yards.map(\.kind)
        var plains = [Plain](repeating: Plain(), count: posts * posts)
        terrain.read { land in
            plains.withUnsafeMutableBufferPointer { plains in
                nonisolated(unsafe) let plains = plains.baseAddress!
                VillageWork.each(posts) { b in for a in 0..<posts { plains[b * posts + a] = Plain(land, a, b) } }
                // 한 줄씩 나눠 동시에 칠한다.
                inks.withUnsafeMutableBufferPointer { inks in
                    lights.withUnsafeMutableBufferPointer { lights in
                        contact.withUnsafeBufferPointer { contact in
                            yarded.withUnsafeBufferPointer { yarded in
                                kinds.withUnsafeBufferPointer { kinds in
                                    nonisolated(unsafe) let inks = inks.baseAddress!, lights = lights.baseAddress!, contact = contact.baseAddress!, yarded = yarded.baseAddress!, kinds = kinds
                                    VillageWork.each(posts) { b in
                                        withUnsafeTemporaryAllocation(of: Float.self, capacity: 32) { scratch in
                                            let relief = scratch.baseAddress!
                                            for a in 0..<posts {
                                                let plain = plains[b * posts + a]
                                                if !plain.even { Self.relief(land, a, b, into: relief) }
                                                Self.paint(land, a, b, plain: plain, relief: plain.even ? nil : relief, inks: inks, lights: lights, contact: contact) { yarded[$0] < 0 ? nil : kinds[Int(yarded[$0])] }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        self.inks = inks
        self.lights = lights
        if let warm {
            Self.around(warm, V2(repeating: Self.thaw.upperBound + 6)) { at, p in
                let far = simd_length(p - warm) + (VillageNoise.smooth(p.x / 6, p.y / 6, 65) - 0.5) * 9
                self.lights[at].y = UInt8(Float(self.lights[at].y) * Self.step(Self.thaw.lowerBound, Self.thaw.upperBound, far))
            }
        }
        // 꽃잎과 잎을 흩뿌린다.
        for (index, litter) in litters.enumerated() {
            let colors = litter.colors.map(Self.rgb)
            Self.around(litter.at, V2(repeating: litter.radius)) { at, p in
                let d = simd_length(p - litter.at) / litter.radius, roll = VillageNoise.hash(Int(p.x + 999), Int(p.y + 999), 71 + index % 7)
                guard d < 1, roll < litter.amount * pow(1 - d, 1.2), self.inks[at].w != VillageTone.still.rawValue else { return }
                let color = colors[Int(VillageNoise.hash(Int(p.x + 999), Int(p.y + 999), 83) * Float(colors.count) * 0.999)] * 255
                self.inks[at] = SIMD4(UInt8(color.x), UInt8(color.y), UInt8(color.z), VillageTone.bloom.rawValue)
            }
        }
    }

    // 기둥 하나를 덮는 열여섯 픽셀.
    private static func paint(_ land: VillageTerrain.View, _ a: Int, _ b: Int, plain: Plain, relief: UnsafePointer<Float>?, inks: UnsafeMutablePointer<SIMD4<UInt8>>, lights: UnsafeMutablePointer<SIMD2<UInt8>>, contact: UnsafePointer<Float>, yard: (Int) -> VillageTerrain.Kind?) {
        VillageWork.loop(16) { spot in
            let column = a * 4 + spot % 4, row = b * 4 + spot / 4, at = row * size + column
            let ink = Self.ink(land, column, row, yard: yard(at), plain: plain)
            var light = (relief?[spot] ?? 1) * contact[at]
            let shade = land.shade(Float(column) - VillageTerrain.half + 0.5, Float(row) - VillageTerrain.half + 0.5)
            if shade > 0.02 {
                // 나뭇잎 사이로 새어 든 빛이 얼룩진다.
                let gap = VillageNoise.smooth(Float(column) / 3.4, Float(row) / 3.4, 44)
                light *= 1 - shade * (gap > 0.7 ? 0.1 : 0.34)
            }
            let color = simd_clamp(ink.color, V3.zero, V3(repeating: 1)) * 255 + V3(repeating: 0.5)
            inks[at] = SIMD4(UInt8(color.x), UInt8(color.y), UInt8(color.z), ink.tone.rawValue)
            lights[at] = SIMD2(UInt8(min(1, max(0, light * 0.8)) * 255), UInt8(min(1, max(0, ink.open * (1 - shade))) * 255))
        }
    }

    // 네모난 둘레의 픽셀을 돈다(칸 좌표).
    private static func around(_ at: V2, _ half: V2, _ body: (Int, V2) -> Void) {
        let shift = VillageTerrain.half
        let x0 = max(0, Int(at.x - half.x + shift)), x1 = min(size - 1, Int(at.x + half.x + shift) + 1), z0 = max(0, Int(at.y - half.y + shift)), z1 = min(size - 1, Int(at.y + half.y + shift) + 1)
        guard x0 <= x1, z0 <= z1 else { return }
        for row in z0...z1 { for column in x0...x1 { body(row * size + column, V2(Float(column) - shift + 0.5, Float(row) - shift + 0.5)) } }
    }

    // 기둥 하나의 둘레: 여덟 이웃과 높이가 같은지, 길이 닿지 않는지, 두 기둥 안에 물이 없는지.
    private struct Plain: Sendable {
        var even = false, roadless = false, waterless = false

        init() {}
        init(_ land: VillageTerrain.View, _ a: Int, _ b: Int) {
            even = land.even(a, b)
            // 길의 가장자리는 가운데에서 1.74블록을 넘지 않고, 길가의 풀은 0.4블록 더 간다. 기둥의 모서리까지 0.27블록이다.
            // 물속과 모래밭과 바위에는 길이 없어 세지 않는다.
            switch land.skin(a, b) {
            case .bed, .sand, .rock: roadless = true
            default: roadless = VillageTerrain.trailDistance(VillageTerrain.middle(a) / 8, VillageTerrain.middle(b) / 8) > 2.45
            }
            waterless = land.arid(a, b)
        }
    }

    private static let sides = [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)]
    // 여덟 이웃에서 기둥 안의 열여섯 자리까지 그늘이 번지는 정도. 이웃과 나란히 맞닿은 끝줄이면 edges가 참이다.
    private static let reaches = sides.flatMap { da, db in
        (0..<16).map { spot in
            let inside = V2(Float(spot % 4) + 0.5, Float(spot / 4) + 0.5)
            return simd_length(V2(da == 0 ? 0 : da > 0 ? 4 - inside.x : inside.x, db == 0 ? 0 : db > 0 ? 4 - inside.y : inside.y))
        }
    }
    private static let fades = reaches.map { exp(-$0 / 2.6) }
    private static let edges = reaches.enumerated().map { let (da, db) = sides[$0 / 16]; return (da == 0 || db == 0) && $1 < 1 }

    // 높낮이가 바뀌는 자리의 빛. 높은 벽 밑은 어둡고, 낮은 데를 내려다보는 끝줄은 밝다. out의 앞 열여섯 자리에 적고 뒤의 열여섯 자리는 셈하는 데 쓴다.
    private static func relief(_ land: VillageTerrain.View, _ a: Int, _ b: Int, into out: UnsafeMutablePointer<Float>) {
        let level = land.level(a, b), bright = out + 16
        VillageWork.loop(32) { out[$0] = 0 }
        fades.withUnsafeBufferPointer { fades in
            edges.withUnsafeBufferPointer { edges in
                VillageWork.loop(9) { cell in
                    let next = land.level(a + cell % 3 - 1, b + cell / 3 - 1), side = (cell < 4 ? cell : cell - 1) * 16
                    if next > level {
                        let depth = min(1, (next - level + 2) / 9)
                        VillageWork.loop(16) { spot in let dark = depth * fades[side + spot]; if dark > out[spot] { out[spot] = dark } }
                    } else if next < level, level > VillageTerrain.sea {
                        let glint = min(1, 0.4 + (level - next) / 6)
                        VillageWork.loop(16) { spot in if edges[side + spot], glint > bright[spot] { bright[spot] = glint } }
                    }
                }
            }
        }
        VillageWork.loop(16) { out[$0] = 1 - 0.34 * out[$0] + 0.05 * bright[$0] }
    }

    private static func ink(_ land: VillageTerrain.View, _ column: Int, _ row: Int, yard: VillageTerrain.Kind?, plain: Plain) -> Ink {
        let x = Float(column) - VillageTerrain.half + 0.5, z = Float(row) - VillageTerrain.half + 0.5, u = x / 8, v = z / 8
        let a = column / 4, b = row / 4, skin = land.skin(a, b), dot = VillageNoise.hash(column, row, 25)
        let broad = VillageNoise.smooth(u / 9, v / 9, 21), fine = VillageNoise.smooth(u / 1.7, v / 1.7, 22)
        switch skin {
        case .bed:
            // 물속. 얕은 데는 모래빛이 비치고 깊을수록 푸르다. 드문드문 물풀과 자갈이 있다.
            let level = land.level(a, b), fresh = land.water(a, b) > VillageTerrain.sea, depth = max(0, land.water(a, b) - level)
            var color = mix(fresh ? rgb(0xE2D3A0) : rgb(0xF1DDA8), fresh ? rgb(0x7FA98C) : rgb(0x5FA6A8), depth / (fresh ? 11 : 22))
            color *= 0.95 + 0.08 * fine + 0.03 * dot
            if let stone = pebble(column, row, 9, 0.06, 27) { color = mix(color, stone.color, 0.6) }
            if depth > 3, VillageNoise.smooth(u / 1.4, v / 1.4, 28) > 0.8, dot > 0.35 { color = mix(color, rgb(0x5C9F6E), 0.4) }
            return Ink(color: color, tone: .still)
        case .sand:
            var color = mix(sand.0, sand.1, broad * 0.6 + fine * 0.5)
            // 바람이 지나간 잔물결.
            let ripple = sin(x * 0.17 + z * 0.62 + VillageNoise.smooth(u / 1.5, v / 1.5, 26) * 7)
            color *= ripple > 0.86 ? 0.985 : 1
            color *= 0.992 + 0.014 * dot
            // 물가의 젖은 모래.
            let wet = plain.waterless ? 99 : nearWater(land, a, b, V2(Float(column % 4) + 0.5, Float(row % 4) + 0.5))
            if wet < 9 { color = mix(rgb(0xDDC592), color, step(1.5, 9, wet + fine * 3)) }
            if let stone = pebble(column, row, 13, 0.02, 31) { color = stone.color }
            return Ink(color: color, tone: .matter)
        case .rock:
            var color = mix(rock.0, rock.1, fine * 0.9)
            let crack = abs(VillageNoise.smooth(u / 0.9, v / 0.9, 37) - 0.5)
            color *= crack < 0.025 ? 0.93 : 0.99 + 0.02 * dot
            // 바위 틈에 낀 이끼.
            if VillageNoise.smooth(u / 2.6, v / 2.6, 38) + (dot - 0.5) * 0.1 > 0.7 { return Ink(color: mix(color, rgb(0x93C66A), 0.72), tone: .green) }
            return Ink(color: color, tone: .matter)
        default: break
        }
        let r = simd_length(V2(x, z))
        if r < plazaReach { return plaza(x, z, r, dot) }
        // 길. 가장자리가 들쭉날쭉하고 풀이 비집고 들어온다.
        var margin: Float = yard == .trail ? 1 : -1
        if yard != .trail, !plain.roadless { margin = 1.22 + (VillageNoise.smooth(u * 0.9, v * 0.9, 41) - 0.5) * 0.4 + (VillageNoise.smooth(u * 2.6, v * 2.6, 42) - 0.5) * 0.16 - VillageTerrain.trailDistance(u, v) }
        if margin > 0 {
            var color = mix(trail.0, trail.1, fine * 0.8 + broad * 0.2)
            color *= 0.992 + 0.014 * dot
            // 많이 밟힌 가운데는 밝고 가장자리는 짙다.
            color *= 0.95 + 0.06 * step(0, 0.55, margin)
            if let stone = pebble(column, row, 11, 0.05, 43) { color = stone.color }
            return Ink(color: color, tone: .matter, open: 0.66)
        }
        // 풀밭, 꽃밭, 숲. 경계는 점점이 섞인다.
        let blur = (dot - 0.5) * 0.12
        let bloom = 1 - simd_length(V2((u - 25) / 9.5, (v - 6) / 8.5)) - (VillageNoise.smooth(u / 3, v / 3, 6) - 0.5) * 0.4 + blur
        let wood = 1 - simd_length(V2((u + 29) / 11, (v - 7) / 15)) + (VillageNoise.smooth(u / 2.5, v / 2.5, 47) - 0.5) * 0.16 + blur
        let tones = bloom > 0 ? meadow : wood > 0 ? forest : grass
        var color = mix(tones.0, tones.1, broad * 0.85 + fine * 0.45 - 0.14)
        // 드문드문 난 짧은 풀잎 자국.
        let blade = VillageNoise.hash(column, (row + Int(VillageNoise.hash(column, 0, 24) * 7)) / 3, 25)
        if blade > 0.95 { color = mix(color, tones.2, 0.5) } else if blade < 0.04 { color = mix(color, tones.3, 0.4) }
        // 길가의 풀은 조금 짙다.
        if margin > -0.4 { color = mix(color, tones.3, 0.34 * step(-0.4, 0, margin)) }
        return Ink(color: color, tone: .green)
    }

    // 여기저기 박힌 자갈. cell칸마다 하나씩 자리를 정한다.
    private static func pebble(_ column: Int, _ row: Int, _ cell: Int, _ density: Float, _ seed: Int) -> (color: V3, edge: Bool)? {
        let i = column / cell, k = row / cell
        guard VillageNoise.hash(i, k, seed) < density else { return nil }
        let center = V2(Float(i * cell) + 2.5 + VillageNoise.hash(i, k, seed + 100) * Float(cell - 5), Float(k * cell) + 2.5 + VillageNoise.hash(i, k, seed + 200) * Float(cell - 5))
        let size = V2(1.1 + VillageNoise.hash(i, k, seed + 300) * 1.5, 0.9 + VillageNoise.hash(i, k, seed + 400) * 1)
        let q = (V2(Float(column) + 0.5, Float(row) + 0.5) - center) / size, d = simd_length(q)
        guard d < 1.12 else { return nil }
        let base = mix(rgb(0xF6EEDD), rgb(0xCFC2A6), VillageNoise.hash(i, k, seed + 500))
        return (base * (q.y > 0.45 ? 0.84 : q.y < -0.35 ? 1.05 : 0.97), d > 0.8)
    }

    // 광장. 가운데를 감싸는 넓은 줄마다 같은 빛깔의 큰 돌을 이어 놓고, 바깥에는 조금 짙은 테두리를 두른다.
    static let plazaReach: Float = 61.5
    private static func plaza(_ x: Float, _ z: Float, _ r: Float, _ dot: Float) -> Ink {
        let border = r > plazaReach - 5, wide: Float = border ? 5 : 11.3, ring = border ? 9 : Int(r / wide), inner = border ? plazaReach - 5 : Float(ring) * wide
        let around = 2 * Float.pi * (inner + wide / 2), count = max(6, (around / (border ? 16 : 15)).rounded())
        let turn = (atan2(z, x) / (2 * .pi) + 0.5) * count + (ring % 2 == 0 ? 0 : 0.5), along = turn - turn.rounded(.down), rise = (r - inner) / wide
        let gap = min(min(along, 1 - along) * around / count, min(rise, 1 - rise) * wide)
        let color = border ? rgb(0xDDD0B7) : mix(stones.0, stones.1, VillageNoise.hash(ring * 7 + 1, Int(turn) % Int(count), 78))
        return Ink(color: color * (gap < 0.71 ? 0.95 : 1) * (0.994 + 0.012 * dot), tone: .matter, open: 0.72)
    }

    // 가장 가까운 바다까지의 거리(칸). 아홉 칸보다 멀면 큰 값이다.
    private static func nearWater(_ land: VillageTerrain.View, _ a: Int, _ b: Int, _ inside: V2) -> Float {
        var near: Float = 99
        VillageWork.loop(25) { cell in
            let da = cell % 5 - 2, db = cell / 5 - 2
            guard land.water(a + da, b + db) > VillageTerrain.dry else { return }
            let away = V2(da == 0 ? 0 : da > 0 ? Float(da) * 4 - inside.x : inside.x - Float(da + 1) * 4, db == 0 ? 0 : db > 0 ? Float(db) * 4 - inside.y : inside.y - Float(db + 1) * 4)
            near = min(near, simd_length(away))
        }
        return near
    }

    // MARK: 꺼내 쓰기

    // 그 자리의 땅 색(선형). 풀잎과 벽의 테두리가 땅과 이어지게 쓴다.
    func tint(_ x: Float, _ z: Float) -> V3 {
        let column = min(Self.size - 1, max(0, Int(x + VillageTerrain.half))), row = min(Self.size - 1, max(0, Int(z + VillageTerrain.half))), ink = inks[row * Self.size + column]
        return VillageColor.linear(V3(Float(ink.x), Float(ink.y), Float(ink.z)) / 255)
    }
    func light(_ x: Float, _ z: Float) -> Float {
        let column = min(Self.size - 1, max(0, Int(x + VillageTerrain.half))), row = min(Self.size - 1, max(0, Int(z + VillageTerrain.half)))
        return Float(lights[row * Self.size + column].x) / 255 / 0.8
    }
    func green(_ x: Float, _ z: Float) -> Bool {
        let column = min(Self.size - 1, max(0, Int(x + VillageTerrain.half))), row = min(Self.size - 1, max(0, Int(z + VillageTerrain.half)))
        return inks[row * Self.size + column].w == VillageTone.green.rawValue
    }

    private static let decode: [Float] = (0..<256).map { VillageColor.channel(Float($0) / 255) }
    private static let encode: [UInt8] = (0...4096).map { step in
        let value = Float(step) / 4096
        return UInt8(min(255, (value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055) * 255 + 0.5))
    }

    // 날씨에 맞춰 칠한 그림.
    func image(_ look: VillageLook) -> (any MTLTexture)? {
        let size = Self.size
        var bytes = [UInt8](repeating: 255, count: size * size * 4)
        let puddle = VillageColor.hex(0xC4D3DD)
        bytes.withUnsafeMutableBufferPointer { bytes in
            inks.withUnsafeBufferPointer { inks in
                lights.withUnsafeBufferPointer { lights in
                    Self.decode.withUnsafeBufferPointer { decode in
                        Self.encode.withUnsafeBufferPointer { encode in
                            nonisolated(unsafe) let bytes = bytes.baseAddress!, inks = inks, lights = lights, decode = decode, encode = encode
                            VillageWork.each(size / 8) { band in
                                for at in band * 8 * size..<(band + 1) * 8 * size {
                                    let ink = inks[at], light = Float(lights[at].x) / 255 / 0.8
                                    var color = V3(decode[Int(ink.x)], decode[Int(ink.y)], decode[Int(ink.z)])
                                    if look != .clear, ink.w != VillageTone.still.rawValue, let tone = VillageTone(rawValue: ink.w) {
                                        let column = at % size, row = at / size, open = Float(lights[at].y) / 255
                                        let seed = VillageNoise.hash(column, row, 99), patch = VillageNoise.smooth(Float(column) / 9, Float(row) / 9, 98)
                                        color = look.paint(color, tone: tone, up: true, open: open, seed: look == .cold ? patch * 0.8 + seed * 0.3 : seed)
                                        // 비가 오면 낮은 자리에 물이 고여 하늘이 비친다.
                                        if look == .rain, tone == .matter, open > 0.5, patch > 0.68 { color = VillageColor.mix(color, puddle, patch > 0.71 ? 0.5 : 0.2) }
                                    }
                                    let red = color.x * light, green = color.y * light, blue = color.z * light, out = bytes + at * 4
                                    out[0] = encode[Int((red > 0 ? red < 1 ? red : 1 : 0) * 4096)]
                                    out[1] = encode[Int((green > 0 ? green < 1 ? green : 1 : 0) * 4096)]
                                    out[2] = encode[Int((blue > 0 ? blue < 1 ? blue : 1 : 0) * 4096)]
                                }
                            }
                        }
                    }
                }
            }
        }
        return VillageBuffer.picture(bytes, width: size, height: size)
    }

    // 셰이더가 자리마다 찾아보는 그림(두 칸에 1픽셀): 등불이 비추는 정도(빨강), 바다의 깊이(초록), 바다에서 물가까지의 거리(파랑), 모닥불(fire)의 온기가 닿는 정도(알파).
    static let fieldReach: Float = 64
    private static let hearth: Float = 58
    static func field(_ terrain: VillageTerrain, lamps: [SIMD4<Float>], fire: SIMD3<Float>) -> (any MTLTexture)? {
        let count = VillageTerrain.posts, size = count * 2
        // 물가까지의 거리. 두 번 훑어 이웃의 값을 물려받는다.
        var far = [Float](repeating: fieldReach, count: count * count)
        for at in far.indices where terrain.levels[at] >= VillageTerrain.sea { far[at] = 0 }
        func relax(_ at: Int, _ other: Int, _ gap: Float) { far[at] = min(far[at], far[other] + gap) }
        for b in 1..<count - 1 { for a in 1..<count - 1 { let at = b * count + a; relax(at, at - 1, 4); relax(at, at - count, 4); relax(at, at - count - 1, 5.66); relax(at, at - count + 1, 5.66) } }
        for b in (1..<count - 1).reversed() { for a in (1..<count - 1).reversed() { let at = b * count + a; relax(at, at + 1, 4); relax(at, at + count, 4); relax(at, at + count + 1, 5.66); relax(at, at + count - 1, 5.66) } }
        var glow = [Float](repeating: 0, count: size * size)
        for lamp in lamps {
            let reach = lamp.w, x0 = max(0, Int((lamp.x - reach + VillageTerrain.half) / 2)), x1 = min(size - 1, Int((lamp.x + reach + VillageTerrain.half) / 2)), z0 = max(0, Int((lamp.z - reach + VillageTerrain.half) / 2)), z1 = min(size - 1, Int((lamp.z + reach + VillageTerrain.half) / 2))
            guard x0 <= x1, z0 <= z1 else { continue }
            for row in z0...z1 {
                for column in x0...x1 {
                    let d = simd_length(V2(Float(column) * 2 + 1 - VillageTerrain.half - lamp.x, Float(row) * 2 + 1 - VillageTerrain.half - lamp.z)) / reach
                    if d < 1 { glow[row * size + column] += pow(1 - d, 2) * 0.95 }
                }
            }
        }
        var bytes = [UInt8](repeating: 255, count: size * size * 4)
        func smooth(_ values: [Float], _ column: Int, _ row: Int) -> Float {
            let u = Float(column) / 2 - 0.25, v = Float(row) / 2 - 0.25, i = Int(u.rounded(.down)), k = Int(v.rounded(.down)), s = u - Float(i), t = v - Float(k)
            func at(_ a: Int, _ b: Int) -> Float { values[min(count - 1, max(0, b)) * count + min(count - 1, max(0, a))] }
            return (at(i, k) * (1 - s) + at(i + 1, k) * s) * (1 - t) + (at(i, k + 1) * (1 - s) + at(i + 1, k + 1) * s) * t
        }
        for row in 0..<size {
            for column in 0..<size {
                let at = (row * size + column) * 4
                bytes[at] = UInt8(min(1, glow[row * size + column]) * 255)
                bytes[at + 1] = UInt8(min(1, max(0, (VillageTerrain.sea - smooth(terrain.levels, column, row)) / 27.5)) * 255)
                bytes[at + 2] = UInt8(min(1, smooth(far, column, row) / fieldReach) * 255)
                let warm = max(0, 1 - simd_length(V2(Float(column) * 2 + 1 - VillageTerrain.half - fire.x, Float(row) * 2 + 1 - VillageTerrain.half - fire.z)) / hearth)
                bytes[at + 3] = UInt8(warm * warm * (3 - 2 * warm) * 255)
            }
        }
        return VillageBuffer.picture(bytes, width: size, height: size, linear: true)
    }
}
