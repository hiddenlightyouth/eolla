import Foundation
import simd

// 마을의 나무와 풀과 꽃(docs/feature-village.md). 원점은 바닥 가운데다.
// 나무갓은 네 칸 블록을 둥글게 쌓고 겉에 작은 잎 뭉치를 드물게 붙인다. 아래에서 위로 고르게 밝아질 뿐 얼룩지지 않아, 멀리서도 한 덩어리로 보인다.
nonisolated enum VillageTrees {
    typealias Paint = VillageMesh.Paint
    typealias V3 = SIMD3<Float>

    enum Kind: CaseIterable, Sendable { case round, tall, pine, cherry, birch, bush }

    // 나무갓의 색. 어두운 아래에서 밝은 위로 간다.
    private static func tones(_ kind: Kind) -> [Int] {
        switch kind {
        case .round: [0x62AE58, 0x6DB75B, 0x7AC05F, 0x88C965, 0x97D16D]
        case .tall: [0x5AA65C, 0x65B05F, 0x72BA64, 0x80C46A, 0x8FCD72]
        case .pine: [0x4C9768, 0x569F6D, 0x62A973, 0x70B37B, 0x80BE85]
        case .cherry: [0xEBA7C0, 0xF1B4CA, 0xF6C1D4, 0xF9CEDD, 0xFCDCE6]
        case .birch: [0x85BF5A, 0x92C861, 0x9FD069, 0xADD873, 0xBCE07F]
        case .bush: [0x66B159, 0x71BA5D, 0x7EC363, 0x8CCB6A, 0x9BD373]
        }
    }

    // MARK: 나무갓

    // 둥근 덩어리(가운데와 반지름, 칸)를 겹쳐 나무갓을 쌓는다. puffs는 겉에 붙이는 작은 잎 뭉치의 촘촘함이다.
    static func crown(_ lumps: [(at: V3, size: V3)], unit: Float, tones: [Int], tile: VillageTile, seed: Int, puffs: Float, dim: Float = 0.76, sway: Float = 0.5) -> VillageMesh {
        var low = V3(repeating: .infinity), high = V3(repeating: -.infinity)
        for lump in lumps { low = simd_min(low, lump.at - lump.size); high = simd_max(high, lump.at + lump.size) }
        let half = simd_max(simd_abs(low), simd_abs(high)) / unit
        let w = Int(half.x.rounded(.up)) * 2 + 2, d = Int(half.z.rounded(.up)) * 2 + 2, h = Int(((high.y - low.y) / unit).rounded(.up)) + 1
        var b = VillageBlocks(w, h, d, unit: unit)
        let paints = tones.map { b.paint(Paint($0, tile, .green, grain: 0.012)) }
        func center(_ x: Int, _ y: Int, _ z: Int) -> V3 { V3((Float(x) + 0.5 - Float(w) / 2) * unit, low.y + (Float(y) + 0.5) * unit, (Float(z) + 0.5 - Float(d) / 2) * unit) }
        func pick(_ p: V3, _ x: Int, _ y: Int, _ z: Int) -> Int {
            let rise = (p.y - low.y) / (high.y - low.y), patch = VillageNoise.smooth(Float(x + seed * 5) / 2.3, Float(z + y * 2) / 2.3, seed)
            return min(tones.count - 1, max(0, Int((rise * 0.9 + patch * 0.22 - 0.08) * Float(tones.count))))
        }
        for y in 0..<h {
            for z in 0..<d {
                for x in 0..<w {
                    let p = center(x, y, z), rough = (VillageNoise.hash(x * 7 + seed, y * 13 + z, seed) - 0.5) * 0.12
                    guard lumps.contains(where: { simd_length_squared((p - $0.at) / $0.size) < 1 + rough }) else { continue }
                    b[x, y, z] = paints[pick(p, x, y, z)]
                }
            }
        }
        var mesh = VillageMesh()
        mesh.stamp(b.mesh(), at: V3(0, low.y, 0))
        // 겉에 비어져 나온 작은 잎 뭉치.
        var random = VillageRandom(UInt64(seed) &* 7919 &+ 13), stuck: [(at: V3, size: V3)] = []
        let ways: [SIMD3<Int>] = [SIMD3(1, 0, 0), SIMD3(-1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1), SIMD3(0, 0, -1), SIMD3(0, -1, 0)]
        for y in 0..<h {
            for z in 0..<d {
                for x in 0..<w where b[x, y, z] > 0 {
                    guard let way = ways.first(where: { b[x + $0.x, y + $0.y, z + $0.z] == 0 && random.unit() < puffs }) else { continue }
                    let p = center(x, y, z), out = V3(Float(way.x), Float(way.y), Float(way.z))
                    var size = unit * V3(0.62 + random.unit() * 0.4, 0.5 + random.unit() * 0.36, 0.62 + random.unit() * 0.4)
                    let shift = V3(random.range(-0.4, 0.4), random.range(-0.35, 0.35), random.range(-0.4, 0.4)) * unit * (V3(repeating: 1) - simd_abs(out))
                    let tone = tones[min(tones.count - 1, pick(p, x, y, z) + (way.y < 0 ? 0 : 1))], at = p + out * unit * 0.62 + shift
                    // 뭉치의 면이 옆 블록이나 앞서 붙인 뭉치의 면과 거의 한 평면이면 두 색이 번갈아 비치므로 조금 키운다.
                    func level(_ axis: Int) -> Bool {
                        [Float(-0.5), 0.5].contains { side in
                            let face = at[axis] + size[axis] * side, line = (face - p[axis]) / unit + 0.5
                            return abs(line - line.rounded()) * unit < 0.09 || stuck.contains { simd_reduce_max(simd_abs($0.at - at) - ($0.size + size) / 2) < 0 && abs($0.at[axis] + $0.size[axis] * side - face) < 0.06 }
                        }
                    }
                    for axis in 0..<3 { for _ in 0..<4 where level(axis) { size[axis] += 0.24 } }
                    stuck.append((at, size))
                    mesh.box(at: at, size: size, paint: Paint(tone, tile, .green, grain: 0.012), foot: 0.94)
                }
            }
        }
        let middle = lumps.reduce(V3.zero) { $0 + $1.at } / Float(lumps.count)
        mesh.shadeBelow(from: low.y, to: low.y + (high.y - low.y) * 0.62, floor: dim)
        // 면마다 끊기지 않고 둥글게 빛을 받게 한다.
        mesh.round(center: V3(middle.x, low.y + (high.y - low.y) * 0.32, middle.z), amount: 0.5)
        mesh.sway(sway, from: low.y - 20, over: high.y - low.y + 20, leaf: 0.8)
        return mesh
    }

    static func tree(_ kind: Kind, _ seed: Int) -> VillageMesh {
        var random = VillageRandom(UInt64(seed) &* 977 &+ UInt64(tones(kind)[0]))
        var mesh = VillageMesh()
        func trunk(_ tall: Float, _ width: Float, _ hex: Int, _ tile: VillageTile = .bark, lean: Float = 0) {
            // 밑동이 넓고 위로 갈수록 가늘다.
            let steps = 4
            for index in 0..<steps {
                let t = Float(index) / Float(steps), wide = width * (1 - t * 0.22)
                mesh.box(at: V3(lean * t * t, tall * (t + 0.5 / Float(steps)), 0), size: V3(wide, tall / Float(steps) + 0.4, wide), paint: Paint(hex, tile, .matter, grain: 0), seed: 0.4, foot: index == 0 ? 0.84 : 1)
            }
            for index in 0..<4 {
                let a = Float(index) * .pi / 2 + Float(seed), spin = simd_quatf(angle: a, axis: V3(0, 1, 0))
                mesh.box(at: spin.act(V3(0, 1.6, width * 0.62)), size: V3(width * 0.5, 3.6 + Float(index % 2) * 1.4, width * 0.6), paint: Paint(hex, tile, .matter, grain: 0), turn: spin, foot: 0.88)
            }
        }
        func limb(_ from: V3, _ turn: Float, _ length: Float, _ hex: Int) {
            let spin = simd_quatf(angle: turn, axis: V3(0, 1, 0)) * simd_quatf(angle: -0.75, axis: V3(1, 0, 0))
            mesh.box(at: from + spin.act(V3(0, 0, length / 2)), size: V3(2.6, 2.6, length), paint: Paint(hex, .bark, .matter), turn: spin)
        }
        switch kind {
        case .round:
            let tall = 20 + random.unit() * 8
            trunk(tall + 8, 6.8, 0xAA8060)
            limb(V3(0, tall - 3, 0), 0.8 + Float(seed), 13, 0xAA8060)
            var lumps: [(at: V3, size: V3)] = [(V3(0, tall + 17, 0), V3(19, 16, 19))]
            for index in 0..<4 {
                let a = Float(index) * 1.57 + random.range(-0.4, 0.4), r = random.range(9, 13)
                lumps.append((V3(cos(a) * r, tall + random.range(8, 15), sin(a) * r), V3(random.range(10, 13), random.range(8, 10.5), random.range(10, 13))))
            }
            mesh.stamp(crown(lumps, unit: 4, tones: tones(kind), tile: .leaf, seed: seed + 3, puffs: 0.07), at: .zero)
        case .tall:
            let tall = 22 + random.unit() * 8
            trunk(tall + 10, 6, 0xA27858)
            var lumps: [(at: V3, size: V3)] = [(V3(0, tall + 18, 0), V3(14, 18, 14)), (V3(0, tall + 36, 0), V3(10.5, 14, 10.5))]
            for index in 0..<3 {
                let a = Float(index) * 2.1 + random.unit()
                lumps.append((V3(cos(a) * 7, tall + random.range(8, 26), sin(a) * 7), V3(9.5, 9.5, 9.5)))
            }
            mesh.stamp(crown(lumps, unit: 4, tones: tones(kind), tile: .leaf, seed: seed + 11, puffs: 0.07), at: .zero)
        case .pine:
            // 잎이 펫의 머리에 닿지 않게 줄기를 길게 둔다. 다른 나무처럼 그 밑으로 걸어 다닌다.
            trunk(28, 6, 0x9C7355)
            // 치마처럼 겹친 여섯 층. 위로 갈수록 좁아져 뾰족하게 끝난다.
            let tiers = 6
            var lumps: [(at: V3, size: V3)] = []
            for index in 0..<tiers {
                let t = Float(index) / Float(tiers - 1), radius = 19 - 15.4 * pow(t, 0.9), y = 23 + Float(index) * 9.4
                lumps.append((V3(0, y, 0), V3(radius, 6.4 - t * 0.8, radius))); lumps.append((V3(0, y + 4.4, 0), V3(radius * 0.72, 4.6, radius * 0.72)))
            }
            mesh.stamp(crown(lumps, unit: 3.4, tones: tones(kind), tile: .leaf, seed: seed + 23, puffs: 0.03, dim: 0.72, sway: 0.35), at: .zero)
            for (y, size) in [(76, 3.2), (79.4, 1.9)] as [(Float, Float)] { mesh.box(at: V3(0, y, 0), size: V3(size, 4, size), paint: Paint(0x80BE85, .leaf, .green)) }
        case .cherry:
            let tall = 19 + random.unit() * 4
            trunk(tall + 5, 6.6, 0x9F7669)
            for index in 0..<3 { limb(V3(0, tall - 4, 0), Float(index) * 2.1 + Float(seed), 17, 0x9F7669) }
            var lumps: [(at: V3, size: V3)] = [(V3(0, tall + 16, 0), V3(20, 13, 20))]
            for index in 0..<5 {
                let a = Float(index) * 1.257 + random.range(-0.3, 0.3), r = random.range(14, 18)
                lumps.append((V3(cos(a) * r, tall + random.range(8, 14), sin(a) * r), V3(random.range(10, 13), random.range(7.5, 10), random.range(10, 13))))
            }
            mesh.stamp(crown(lumps, unit: 4, tones: tones(kind), tile: .petal, seed: seed + 31, puffs: 0.1, dim: 0.82), at: .zero)
        case .birch:
            let tall = 26 + random.unit() * 8
            trunk(tall + 8, 4.8, 0xF4F1E8, .birch)
            var lumps: [(at: V3, size: V3)] = [(V3(0, tall + 16, 0), V3(13.5, 16, 13.5))]
            for index in 0..<4 {
                let a = Float(index) * 1.6 + random.unit()
                lumps.append((V3(cos(a) * 9, tall + random.range(4, 22), sin(a) * 9), V3(7.5, 7, 7.5)))
            }
            mesh.stamp(crown(lumps, unit: 4, tones: tones(kind), tile: .leaf, seed: seed + 43, puffs: 0.07, sway: 0.8), at: .zero)
        case .bush:
            var lumps: [(at: V3, size: V3)] = [(V3(0, 5, 0), V3(8.5, 6.5, 8.5))]
            for index in 0..<3 {
                let a = Float(index) * 2.1 + random.unit()
                lumps.append((V3(cos(a) * 6, 3.6, sin(a) * 6), V3(5.5 + random.unit() * 1.6, 4.6, 5.5 + random.unit() * 1.6)))
            }
            mesh.stamp(crown(lumps, unit: 3, tones: tones(kind), tile: .leaf, seed: seed + 57, puffs: 0.06, dim: 0.8, sway: 0.25), at: .zero)
        }
        return mesh
    }

    // 해변의 야자나무. 줄기가 휘고 잎이 길게 처진다.
    static func palm(_ seed: Int) -> VillageMesh {
        var random = VillageRandom(UInt64(seed) &+ 5000)
        var mesh = VillageMesh()
        let lean = random.range(6, 13), tall = 13, rings = 21
        for index in 0..<rings {
            // 위로 갈수록 가늘고, 마디마다 한 단씩 턱이 진다.
            let t = Float(index) / Float(rings - 1), wide = 5 - t * 1.7 + (index % 2 == 0 ? 0.55 : 0) + (index == 0 ? 1.4 : index == 1 ? 0.8 : 0)
            mesh.box(at: V3(lean * t * t, 1.3 + Float(index) * 2.56, 0), size: V3(wide, 2.7, wide), paint: Paint(index % 2 == 0 ? 0xC7A075 : 0xBE966B, .plain), turn: simd_quatf(angle: Float(index) * 0.21, axis: V3(0, 1, 0)))
        }
        let crown = V3(lean, 3 + Float(tall) * 4, 0)
        var leaves = VillageMesh()
        for index in 0..<9 {
            let spin = simd_quatf(angle: Float(index) * 2 * .pi / 9 + random.unit() * 0.3, axis: V3(0, 1, 0)), droop = random.range(0.85, 1.2)
            var at = V3(0, 1.4, 1), tilt: Float = 0.42
            for step in 0..<7 {
                let t = Float(step) / 6, length: Float = 4.6, wide = [3.4, 5.6, 6.6, 6.4, 5.4, 4, 2.2][step] as Float
                let turn = spin * simd_quatf(angle: -tilt, axis: V3(1, 0, 0)), next = at + V3(0, sin(tilt), cos(tilt)) * length
                leaves.box(at: crown + spin.act((at + next) / 2), size: V3(wide, 0.9, length + 0.6), paint: Paint(t < 0.5 ? 0x6DB75B : 0x7AC263, .plain, .green), turn: turn)
                at = next
                tilt -= 0.29 * droop
            }
        }
        leaves.sway(1.4, from: crown.y - 24, over: 30, leaf: 0.6)
        mesh.stamp(leaves, at: .zero)
        for index in 0..<3 {
            let spin = simd_quatf(angle: Float(index) * 2.1, axis: V3(0, 1, 0))
            mesh.box(at: crown + spin.act(V3(0, -1.6, 2.8)), size: V3(3.4, 3.6, 3.4), paint: Paint(0x9C7355, .plain))
        }
        return mesh
    }

    // 광장 북쪽의 마을 나무. 굵은 줄기와 넓은 나무갓에 그네 하나와 등불 셋이 달려 있다.
    static let lanterns: [V3] = [V3(-26, 52, 30), V3(8, 60, 42), V3(-44, 62, 10)]
    static func great() -> (trunk: VillageModel, leaves: VillageMesh) {
        var model = VillageModel()
        let bark = Paint(0xAA8060, .bark), deep = Paint(0x9C7355, .bark)
        // 네 겹으로 둥글린 줄기.
        for (size, y, tall) in [(V3(26, 0, 14), 34, 68), (V3(14, 0, 26), 34, 68), (V3(21, 0, 21), 40, 84)] as [(V3, Float, Float)] { model.solid.box(at: V3(0, y + 4, 0), size: V3(size.x, tall, size.z), paint: bark, foot: 0.84) }
        for index in 0..<6 {
            let turn = simd_quatf(angle: Float(index) * .pi / 3 + 0.2, axis: V3(0, 1, 0))
            model.solid.box(at: turn.act(V3(0, 4, 14)), size: V3(7, 11, 10), paint: bark, turn: turn, foot: 0.84)
        }
        for (angle, height, reach) in [(0.5, 56, 36), (2.3, 64, 34), (3.7, 52, 38), (5.2, 66, 32)] as [(Float, Float, Float)] {
            let spin = simd_quatf(angle: angle, axis: V3(0, 1, 0)), rise = simd_quatf(angle: -0.36, axis: V3(1, 0, 0))
            model.solid.box(at: V3(0, height, 0) + spin.act(V3(0, 6, reach / 2 + 5)), size: V3(7.5, 7.5, reach), paint: deep, turn: spin * rise)
        }
        // 큰 덩어리 여럿이 겹친 나무갓. 가장자리는 낮게 처진다.
        var lumps: [(at: V3, size: V3)] = [(V3(0, 104, 0), V3(50, 34, 50)), (V3(6, 128, -4), V3(30, 20, 30))]
        for index in 0..<8 {
            let a = Float(index) * .pi / 4 + 0.35, r = 38 + VillageNoise.hash(index, 7) * 12
            lumps.append((V3(cos(a) * r, 84 + VillageNoise.hash(index, 8) * 16, sin(a) * r), V3(24 + VillageNoise.hash(index, 9) * 7, 17 + VillageNoise.hash(index, 10) * 6, 24 + VillageNoise.hash(index, 11) * 7)))
        }
        let leaves = crown(lumps, unit: 5, tones: [0x60AC56, 0x6BB559, 0x78BF5E, 0x87C865, 0x97D16D], tile: .leaf, seed: 17, puffs: 0.05, dim: 0.72, sway: 0.5)
        for at in lanterns {
            model.solid.box(at: V3(at.x, (at.y + 82) / 2, at.z), size: V3(0.7, 82 - at.y, 0.7), paint: Paint(0x9C7355, .plain, .still))
            lantern(&model, at: at)
        }
        // 굵은 가지에 건 그네.
        let swing = V3(30, 0, 20)
        for x in [-6, 6] as [Float] { model.solid.box(at: swing + V3(x, 42, 0), size: V3(0.8, 68, 0.8), paint: Paint(0xD9BE95, .plain, .still)) }
        model.solid.box(at: swing + V3(0, 8.4, 0), size: V3(15, 1.6, 6), paint: Paint(0xD8AE7C, .plain))
        return (model, leaves)
    }

    // 매다는 등. at은 등의 가운데다.
    static func lantern(_ model: inout VillageModel, at: V3, scale: Float = 1) {
        let cap = Paint(0x8A6A52, .plain, .still)
        model.glow.box(at: at, size: V3(4.4, 5, 4.4) * scale, paint: Paint(0xFFE0A2, .plain, .still, grain: 0))
        model.solid.box(at: at + V3(0, 3.2, 0) * scale, size: V3(5.8, 1.6, 5.8) * scale, paint: cap)
        model.solid.box(at: at + V3(0, -3, 0) * scale, size: V3(5.2, 1.2, 5.2) * scale, paint: cap)
    }

    // MARK: 풀과 꽃

    enum Flower: Int, Sendable { case daisy, tulip, lavender }

    static func flower(_ kind: Flower, _ hex: Int, _ seed: Int) -> VillageMesh {
        var mesh = VillageMesh()
        let tall: Float = [4, 4.6, 5.4][kind.rawValue] + VillageNoise.hash(seed, 3) * 1.4, petal = Paint(hex, .plain, .bloom), stem = Paint(0x6DB75B, .plain, .green)
        mesh.box(at: V3(0, tall / 2, 0), size: V3(0.6, tall, 0.6), paint: stem, skip: 12)
        switch kind {
        case .daisy:
            // 네 갈래 꽃잎과 노란 가운데.
            mesh.box(at: V3(0, tall + 0.2, 0), size: V3(3.6, 0.7, 1.4), paint: petal); mesh.box(at: V3(0, tall + 0.2, 0), size: V3(1.4, 0.7, 3.6), paint: petal)
            mesh.box(at: V3(0, tall + 0.6, 0), size: V3(1.3, 0.8, 1.3), paint: Paint(0xFFDC7A, .plain, .bloom))
        case .tulip:
            mesh.box(at: V3(0, tall + 0.9, 0), size: V3(2.2, 2.6, 2.2), paint: petal)
        case .lavender:
            for index in 0..<3 { mesh.box(at: V3(0, tall - 1.2 + Float(index) * 1.3, 0), size: V3(1.6 - Float(index) * 0.32, 1.2, 1.6 - Float(index) * 0.32), paint: petal) }
        }
        mesh.sway(0.9, over: 6, leaf: 0.5)
        return mesh
    }

    static func mushroom() -> VillageMesh {
        var mesh = VillageMesh()
        for (x, z, k) in [(0, 0, 1), (3, 1.6, 0.62)] as [(Float, Float, Float)] {
            let at = V3(x, 0, z)
            mesh.box(at: at + V3(0, 1.5, 0) * k, size: V3(1.5, 3, 1.5) * k, paint: Paint(0xFBF5E9, .plain))
            mesh.box(at: at + V3(0, 3.5, 0) * k, size: V3(4.8, 1.3, 4.8) * k, paint: Paint(0xF0B58E, .plain, .bloom))
            mesh.box(at: at + V3(0, 4.6, 0) * k, size: V3(3.4, 1.1, 3.4) * k, paint: Paint(0xF0B58E, .plain, .bloom))
        }
        return mesh
    }

    static func reed(_ seed: Int) -> VillageMesh {
        var mesh = VillageMesh()
        for index in 0..<4 {
            let a = Float(index) * 1.7 + VillageNoise.hash(seed, index) * 1.4, r: Float = 1 + Float(index) * 0.6, tall = 10 + VillageNoise.hash(seed, index, 5) * 8
            mesh.box(at: V3(cos(a) * r, tall / 2, sin(a) * r), size: V3(0.6, tall, 0.6), paint: Paint(0x8AC55F, .plain, .green))
            if index < 2 { mesh.box(at: V3(cos(a) * r, tall + 0.6, sin(a) * r), size: V3(1.3, 3.6, 1.3), paint: Paint(0xAA8060, .plain)) }
        }
        mesh.sway(1.4, over: 16, leaf: 0.4)
        return mesh
    }

    static func lily(_ seed: Int) -> VillageMesh {
        var mesh = VillageMesh()
        let leaf = Paint(0x7AC06C, .plain, .still)
        mesh.box(at: V3(0, 0.25, 0), size: V3(5.4, 0.5, 3.6), paint: leaf)
        mesh.box(at: V3(-0.4, 0.25, 0), size: V3(3.8, 0.52, 5.4), paint: leaf)
        if seed % 2 == 0 { mesh.box(at: V3(-0.4, 1.1, 0), size: V3(2.6, 1.4, 2.6), paint: Paint(0xFCDCE6, .plain, .still)) }
        return mesh
    }

    static func shell(_ seed: Int) -> VillageMesh {
        var mesh = VillageMesh()
        for index in 0..<4 { mesh.box(at: V3(Float(index) * 0.55 - 0.8, 0.45, 0), size: V3(0.6, 0.9 + Float(index % 2) * 0.3, 2.2 - abs(Float(index) - 1.5) * 0.5), paint: Paint([0xFBD9C8, 0xFBF5E9][seed % 2], .plain)) }
        return mesh
    }

    // 바위. 물범과 바다거북이 올라 쉰다.
    static func rock(_ seed: Int, size: Float) -> VillageMesh {
        let unit: Float = 3, n = Int(size / unit) + 4, h = Int(size * 0.72 / unit) + 1
        var b = VillageBlocks(n, h, n, unit: unit)
        let grey = b.paint(Paint(0xC3C8C5, .rock)), c = Float(n - 1) / 2
        for y in 0..<h {
            for z in 0..<n {
                for x in 0..<n {
                    let p = V3((Float(x) - c) / (size * 0.5 / unit), Float(y) / (size * 0.66 / unit), (Float(z) - c) / (size * 0.43 / unit))
                    let bump = (VillageNoise.smooth(Float(x) / 2.2 + Float(seed) * 7, Float(z + y) / 2.2, 19) - 0.5) * 0.7
                    if pow(simd_length(p), 1.6) < 0.96 + bump { b[x, y, z] = grey }
                }
            }
        }
        var mesh = b.mesh()
        mesh.shadeBelow(from: 0, to: size * 0.3, floor: 0.84)
        return mesh
    }

    // 모닥불 둘레의 그루터기 의자.
    static func stump() -> VillageMesh {
        var mesh = VillageMesh()
        let bark = Paint(0xAA8060, .plain)
        mesh.box(at: V3(0, 3.4, 0), size: V3(8, 6.8, 6), paint: bark); mesh.box(at: V3(0, 3.3, 0), size: V3(6, 6.6, 8), paint: bark)
        mesh.box(at: V3(0, 6.9, 0), size: V3(5.6, 0.5, 5.6), paint: Paint(0xE8CBA0, .plain))
        return mesh
    }
}
