import Foundation
import simd

// 먼바다의 등대섬(docs/feature-village.md). 마을에서 헤엄쳐 가면 모래밭으로 올라가 등대 밑까지 걸을 수 있다(사용자 의견, 2026-12-29).
// 마을의 땅(VillageTerrain)과 판(VillageGrid) 밖에 있어 높이를 여기에 따로 적는다. 칸의 크기는 마을과 같다.
nonisolated enum VillageIslet {
    typealias V2 = SIMD2<Float>
    typealias V3 = SIMD3<Float>
    private typealias Paint = VillageMesh.Paint

    // 등대가 선 꼭대기의 풀밭. 칸의 한가운데에 맞춘다.
    static let top = V3(138, 18, -698)
    // 등대의 높이(밑에서 등불까지).
    static let lamp: Float = 80
    private static let cell = VillageGrid.cell, count = 41, bed: Float = -18
    // 가운데에서 칸으로 센 거리마다의 높이. 바다 밑의 모래에서 풀밭까지 네 칸씩 올라가 어디로든 걸어 오르내린다.
    private static let rings: [(reach: Float, level: Float)] = [(8, 18), (9.4, 14), (10.8, 10), (12.2, 6), (14.6, 2), (16, -2), (17.2, -6), (18.4, -10), (19.6, -14)]
    private static let levels: [Float] = (0..<count * count).map { at in
        let i = at % count, k = at / count, bump = VillageNoise.smooth(Float(i) / 5, Float(k) / 5, 5) * 2 - 1, far = simd_length(V2(Float(i - count / 2), Float(k - count / 2))) + bump
        return rings.first { far < $0.reach }?.level ?? -32
    }
    private static func step(_ x: Float, _ z: Float) -> (i: Int, k: Int)? {
        let i = Int(((x - top.x) / cell).rounded()), k = Int(((z - top.z) / cell).rounded())
        return max(abs(i), abs(k)) <= count / 2 ? (i, k) : nil
    }

    // 그 자리의 땅 높이. 섬이 아니면 nil이다.
    static func level(_ x: Float, _ z: Float) -> Float? {
        guard let (i, k) = step(x, z) else { return nil }
        let level = levels[(k + count / 2) * count + i + count / 2]
        // 문 앞의 디딤돌.
        return level < -31 ? nil : level + (abs(i) < 3 && (k == 5 || k == 6) ? 1.8 : 0)
    }
    // 등대가 선 칸.
    static func tower(_ x: Float, _ z: Float) -> Bool { step(x, z).map { round($0.i, $0.k, 4.3) } ?? false }
    // 등대의 그 자리에서 가장 높은 데. 나는 새가 넘어가고 내려앉는 높이다(VillageGrid.crest). 등대가 아니면 nil이다.
    static func crest(_ x: Float, _ z: Float) -> Float? {
        guard let (i, k) = step(x, z), round(i, k, 4.3) else { return nil }
        return top.y + (round(i, k, 1.4) ? 96 : round(i, k, 2.5) ? 92 : round(i, k, 3.6) ? 88 : 76)
    }
    private static func round(_ i: Int, _ k: Int, _ radius: Float) -> Bool { simd_length(V2(Float(i), Float(k))) < radius }

    // 섬과 등대. 원점은 세상의 원점이다. 불빛은 밤에 켜진다.
    static func model() -> VillageModel {
        var land = VillageBlocks(count, 9, count, unit: cell)
        let sand = land.paint(Paint(0xF6E5BB, .plain)), grass = land.paint(Paint(0x93CC6B, .plain, .green))
        for k in 0..<count { for i in 0..<count {
            let level = levels[k * count + i]
            guard level > -31 else { continue }
            let last = Int((level - bed) / cell) - 1
            for y in 0...last { land[i, y, k] = level > 3 && y == last ? grass : sand }
        } }
        var tower = VillageBlocks(9, 24, 9, unit: 4)
        let white = tower.paint(Paint(0xFFFAF0, .plain, .matter, grain: 0)), red = tower.paint(Paint(0xF2A596, .plain, .matter, grain: 0)), deck = tower.paint(Paint(0x7C919A, .plain))
        for y in 0..<24 {
            let radius: Float = y < 18 ? 4.3 - Float(y) * 0.075 : y == 18 ? 4.4 : y < 21 ? 0 : 3.6 - Float(y - 21) * 1.1
            for z in 0..<9 { for x in 0..<9 where round(x - 4, z - 4, radius) { tower[x, y, z] = y == 18 ? deck : y > 18 || (y / 6) % 2 == 1 ? red : white } }
        }
        var model = VillageModel()
        model.solid.stamp(land.mesh(), at: V3(top.x, bed, top.z))
        model.solid.stamp(tower.mesh(), at: top)
        model.glow.box(at: top + V3(0, lamp, 0), size: V3(15, 9, 15), paint: Paint(0xFFE9B0, .plain, .still, grain: 0))
        VillageBuildings.door(&model, at: top + V3(0, 0, 18), wide: 12, tall: 18, paint: 0xC98B64, eave: 0xF2A596, lamp: 0)
        VillageBuildings.window(&model, at: top + V3(0, 48, 14), size: V2(7, 9))
        return model
    }

    // 한 자리에서 다른 자리로 헤엄칠 때 섬을 돌아가는 마디. 섬에 있으면 먼저 가까운 물로 내려간다. 곧장 갈 수 있으면 비어 있다.
    static func around(from a: V2, to b: V2) -> [V2] {
        let middle = V2(top.x, top.z), ring: Float = 94
        func clear(_ p: V2) -> Bool {
            let way = b - p, t = min(1, max(0, simd_dot(middle - p, way) / max(1, simd_length_squared(way))))
            return simd_length(p + way * t - middle) > ring - 8
        }
        var p = a, path: [V2] = []
        if simd_length(a - middle) < ring {
            let out = a - middle, far = simd_length(out)
            p = middle + (far > 1 ? out / far : V2(0, 1)) * ring
            path.append(p)
        }
        let from = p - middle, to = b - middle, side: Float = from.x * to.y - from.y * to.x < 0 ? -0.5 : 0.5
        while !clear(p), path.count < 9 {
            let q = p - middle, turned = V2(q.x * cos(side) - q.y * sin(side), q.x * sin(side) + q.y * cos(side))
            p = middle + turned * (ring / max(1, simd_length(turned)))
            path.append(p)
        }
        return path
    }

    // 섬 둘레의 바다. 얕은 데의 물빛과 물가의 거품을 정한다(VillageWater.sea). x는 깊이(0에서 1), y는 물가까지의 거리(0에서 1)다.
    static func water(_ x: Float, _ z: Float) -> V2 {
        guard max(abs(x - top.x), abs(z - top.z)) < rim else { return V2(1, 1) }
        // 꼭짓점은 네 칸이 만나는 자리다. 둘레의 칸을 고르게 섞는다.
        var depth: Float = 0
        for (a, b) in [(-2, -2), (2, -2), (-2, 2), (2, 2)] as [(Float, Float)] { depth += min(1, max(0, (VillageTerrain.sea - (level(x + a, z + b) ?? -32)) / 27.5)) / 4 }
        var shore: Float = 64
        for b in -8...8 { for a in -8...8 {
            let p = V2(x + Float(a) * cell + 2, z + Float(b) * cell + 2)
            if level(p.x, p.y) ?? -32 > VillageTerrain.sea { shore = min(shore, max(0, simd_length(p - V2(x, z)) - 2.8)) }
        } }
        return V2(depth, shore / 64)
    }
    // 바다를 잘게 나눠야 하는 둘레. 물가까지의 거리가 다 닿는 데까지다.
    static let rim: Float = 116
}
