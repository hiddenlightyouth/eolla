import Foundation
import SceneKit
import simd

// 마을에 저절로 사는 작은 것들(docs/feature-village.md): 나비, 벌, 잠자리, 물고기, 게, 고래, 도는 풍차, 흔들리는 배,
// 그리고 비와 눈과 꽃잎과 연기 같은 알갱이(VillageMotes). 펫이 아니라 풍경이라 고르거나 데리고 다닐 수 없다.
// 시각과 날씨에 맞는 것만 나오고 카메라에서 멀면 그리지 않는다. 움직임을 줄이면 모두 쉰다. 그리는 스레드에서만 쓴다.
nonisolated final class VillageLife: @unchecked Sendable {
    typealias V2 = SIMD2<Float>
    typealias V3 = SIMD3<Float>
    private typealias Paint = VillageMesh.Paint

    let node = SCNNode()
    // 물이 튀는 자리(물고기가 뛰어올랐다 떨어질 때).
    var splash: ((V3, Float) -> Void)?

    private let grid: VillageGrid
    private var random = VillageRandom(4242)
    private var critters: [Critter] = []
    private var fishes: [Fish] = []
    // 물속으로 들어가며 옅어지는 것(VillageRehearsal).
    var swimmers: [SCNNode] { fishes.prefix(1).map(\.node) }
    // 풍차의 날개. 풍차가 카메라를 가려 비켜날 때 같이 옅어진다(VillageVeil).
    let sails = SCNNode()
    private let boat = SCNNode()
    private let whale = SCNNode()
    private let fluke = SCNNode()
    private let spout = SCNNode()
    private var dive: (at: V2, way: Float, time: Float) = (V2(0, -540), 0, -14)
    private var motes: [(kind: VillageMotes.Kind, motes: VillageMotes)] = []

    // 지금 나와 있을 때인지. 서서히 나타나고 사라진다.
    private struct Season { var bugs: Float = 0, night: Float = 0, beach: Float = 0, wind: Float = 0.3 }
    private var goal = Season()
    private var shown = Season()
    private var look = VillageLook.clear
    private var hour: Float = 12
    // 움직임 줄이기인지와, 그래서 이미 모두 감췄는지.
    private var calm = false
    private var hushed = false
    private var first = true

    // MARK: 만들기

    init(plan: VillagePlan, shade: VillageShade) {
        grid = plan.grid
        let material = shade.wall
        func body(_ mesh: VillageMesh) -> SCNNode {
            let child = SCNNode(geometry: mesh.geometry(material))
            child.castsShadow = false
            return child
        }
        build(plan, body)
        for child in [sails, boat, whale] { node.addChildNode(child) }
        grains(plan)
    }

    private func spots(_ plan: VillagePlan, _ kinds: Set<VillageTerrain.Kind>, near: V2, within: Float, count: Int, _ fits: (V2, Float) -> Bool = { _, _ in true }) -> [V3] {
        var list: [V3] = [], tries = 0
        while list.count < count, tries < 4000 {
            tries += 1
            let p = near + V2(random.range(-within, within), random.range(-within, within)), y = grid.floor(p.x, p.y)
            guard simd_length(p - near) < within, kinds.contains(plan.terrain.skin(at: p.x, p.y)), !grid.solid(p.x, p.y), fits(p, y) else { continue }
            list.append(V3(p.x, y, p.y))
        }
        return list
    }

    private func build(_ plan: VillagePlan, _ body: (VillageMesh) -> SCNNode) {
        // 나비는 꽃 사이를 옮겨 다닌다.
        let flowers = plan.flowers.map { $0 + V3(0, 5, 0) }
        for (index, colors) in [(0xFFFFFF, 0xF2C75C), (0x8FC9F6, 0x4E8FD6), (0xFFD65C, 0xF0A63A), (0xFFFFFF, 0xFFC9D8)].enumerated() {
            let root = SCNNode(), wings = [Float(-1), 1].map { side in body(Self.wing(colors.0, colors.1, side)) }
            var trunk = VillageMesh()
            trunk.box(at: .zero, size: V3(0.4, 0.4, 2.2), paint: Paint(0x4A3B45, .plain, .still, grain: 0))
            for side in [Float(-1), 1] { trunk.box(at: V3(side * 0.3, 0.3, 1.5), size: V3(0.14, 0.14, 1), paint: Paint(0x4A3B45, .plain, .still, grain: 0)) }
            root.addChildNode(body(trunk))
            for wing in wings { root.addChildNode(wing) }
            add(.butterfly, root, wings, flowers, start: index * 5)
        }
        // 벌은 벌집과 둘레의 꽃 사이를 오간다.
        let hive = plan.hive, meadow = spots(plan, [.meadow], near: V2(hive.x, hive.z), within: 84, count: 14).map { $0 + V3(0, 5, 0) }
        for index in 0..<3 {
            let root = SCNNode(), wings = [Float(-1), 1].map { side -> SCNNode in
                var mesh = VillageMesh()
                mesh.box(at: V3(side * 0.8, 0, -0.1), size: V3(1.5, 0.1, 0.9), paint: Paint(0xEFF7FF, .plain, .still, grain: 0))
                return body(mesh)
            }
            var trunk = VillageMesh()
            for (z, hex) in [(0.9, 0x5A4336), (0.35, 0xFFCF4D), (-0.2, 0x5A4336), (-0.75, 0xFFCF4D), (-1.2, 0x5A4336)] as [(Float, Int)] { trunk.box(at: V3(0, 0, z), size: V3(1.25, 1.2, 0.58), paint: Paint(hex, .plain, .still, grain: 0)) }
            root.addChildNode(body(trunk))
            for wing in wings { wing.simdPosition = V3(0, 0.6, 0); root.addChildNode(wing) }
            add(.bee, root, wings, [hive, hive, hive] + meadow, start: index * 3)
        }
        // 잠자리는 연못 위를 휙 날다가 떠 있는다.
        let pond = VillageTerrain.pondCenter * 8, wet = (0..<400).compactMap { _ -> V3? in
            let p = pond + V2(random.range(-90, 90), random.range(-70, 70))
            return grid.water(p.x, p.y) == VillageTerrain.pond ? V3(p.x, VillageTerrain.pond + random.range(4, 10), p.y) : nil
        }
        for (index, hex) in [0x3FB6C6, 0xE8705C].enumerated() {
            let root = SCNNode(), wings = [Float(-1), 1].map { side -> SCNNode in
                var mesh = VillageMesh()
                for z in [0.5, -0.55] as [Float] { mesh.box(at: V3(side * 1.7, 0, z), size: V3(3.2, 0.1, 0.7), paint: Paint(0xE4F6FF, .plain, .still, grain: 0)) }
                return body(mesh)
            }
            var trunk = VillageMesh()
            trunk.box(at: V3(0, 0, 0.4), size: V3(0.7, 0.7, 1.6), paint: Paint(hex, .plain, .still, grain: 0)); trunk.box(at: V3(0, 0, -2), size: V3(0.36, 0.36, 3.4), paint: Paint(hex, .plain, .still, grain: 0)); trunk.box(at: V3(0, 0.05, 1.5), size: V3(1, 0.8, 0.7), paint: Paint(0x34424E, .plain, .still, grain: 0))
            root.addChildNode(body(trunk))
            for wing in wings { wing.simdPosition = V3(0, 0.3, 0.3); root.addChildNode(wing) }
            add(.dragonfly, root, wings, wet, start: index * 7)
        }
        // 게는 모래밭에서 옆으로 걷고, 다가가면 달아난다.
        let sand = spots(plan, [.sand], near: V2(0, 250), within: 190, count: 60) { _, y in y > -1 && y < 7 }
        for index in 0..<3 {
            let root = SCNNode()
            root.addChildNode(body(Self.crab(0xF0846E)))
            add(.crab, root, [], sand, start: index * 11)
        }
        // 물고기. 연못에는 잉어, 바다에는 작은 물고기가 무리 지어 돈다.
        for (index, colors) in [(0xF58B4A, 0xFFF4E6), (0xFFF4E6, 0xE86A4C), (0xF58B4A, 0xFFF4E6)].enumerated() { school(V2(pond.x, pond.y), 60, colors, scale: 1.1 + Float(index % 2) * 0.25, body, pace: 9) }
        for (index, colors) in [(0x5FA8E8, 0xDDF0FF), (0x5FA8E8, 0xDDF0FF), (0xF5C04A, 0xFFF1C4), (0xF5C04A, 0xFFF1C4)].enumerated() {
            school([V2(74, 300), V2(-60, 318), V2(180, 262), V2(10, 330)][index % 4], 60, colors, scale: 1.2 + Float(index % 3) * 0.2, body, pace: 15)
        }

        // 풍차 날개와 배.
        let mill = VillageTerrain.mill * 8, hub = V3(mill.x, grid.floor(mill.x, mill.y), mill.y) + VillageBuildings.millHub
        let blades = body(VillageBuildings.millSails())
        blades.castsShadow = true
        sails.simdPosition = hub
        sails.addChildNode(blades)
        let hull = body(VillageProps.boat())
        hull.castsShadow = true
        boat.addChildNode(hull)
        boat.simdPosition = VillagePlan.boat

        // 먼바다에서 가끔 등을 보이는 고래.
        whale.addChildNode(body(Self.whaleBody()))
        fluke.simdPosition = V3(0, 14, -44)
        fluke.addChildNode(body(Self.whaleTail()))
        whale.addChildNode(fluke)
        var jet = VillageMesh()
        jet.box(at: V3(0, 14, 0), size: V3(5, 28, 5), paint: Paint(0xF4FCFF, .plain, .still, grain: 0))
        for side in [Float(-1), 1] {
            for (x, y, tall) in [(5, 29, 5), (10, 28, 5), (14, 23, 7)] as [(Float, Float, Float)] { jet.box(at: V3(side * x, y, 0), size: V3(5, tall, 5), paint: Paint(0xF4FCFF, .plain, .still, grain: 0)) }
        }
        spout.addChildNode(body(jet))
        spout.simdPosition = V3(0, 25, 18)
        whale.addChildNode(spout)
        whale.isHidden = true
    }

    private static func wing(_ hex: Int, _ edge: Int, _ side: Float) -> VillageMesh {
        var mesh = VillageMesh()
        mesh.box(at: V3(side * 1.25, 0, 0.75), size: V3(2.1, 0.2, 1.9), paint: Paint(hex, .plain, .still, grain: 0)); mesh.box(at: V3(side * 2.55, 0, 1), size: V3(0.7, 0.22, 1.7), paint: Paint(edge, .plain, .still, grain: 0))
        mesh.box(at: V3(side * 1, 0, -1), size: V3(1.6, 0.2, 1.5), paint: Paint(hex, .plain, .still, grain: 0)); mesh.box(at: V3(side * 1.5, 0, -1.6), size: V3(0.8, 0.22, 0.6), paint: Paint(edge, .plain, .still, grain: 0))
        return mesh
    }

    private static func crab(_ hex: Int) -> VillageMesh {
        var mesh = VillageMesh()
        let shell = Paint(hex, .plain, .still, grain: 0.02), dark = Paint(0x3C3A40, .plain, .still, grain: 0), pale = Paint(0xFFE3D2, .plain, .still, grain: 0)
        mesh.box(at: V3(0, 2.2, 0), size: V3(4.6, 1.8, 3), paint: shell); mesh.box(at: V3(0, 3.3, -0.1), size: V3(3.4, 0.6, 2.2), paint: shell); mesh.box(at: V3(0, 1.4, 0.2), size: V3(3.6, 0.6, 2.8), paint: pale)
        for side in [Float(-1), 1] {
            mesh.box(at: V3(side * 0.9, 4, 1), size: V3(0.5, 1.2, 0.5), paint: shell); mesh.box(at: V3(side * 0.9, 4.8, 1.05), size: V3(0.7, 0.7, 0.7), paint: dark)
            mesh.box(at: V3(side * 3.1, 2.6, 1.6), size: V3(1.5, 0.8, 0.9), paint: shell); mesh.box(at: V3(side * 3.7, 3.7, 2.2), size: V3(1.7, 1.7, 1.1), paint: shell)
            for z in [-1.1, 0, 1] as [Float] { mesh.box(at: V3(side * 2.9, 1, z), size: V3(1.6, 0.6, 0.6), paint: shell, turn: simd_quatf(angle: side * -0.5, axis: V3(0, 0, 1))) }
        }
        return mesh
    }

    // 고래. 등은 짙은 파랑이고 배는 희다.
    private static func whaleBody() -> VillageMesh {
        let w = 9, h = 8, d = 23
        var b = VillageBlocks(w, h, d, unit: 4)
        let back = b.paint(Paint(0x4C7FB5, .plain, .still, grain: 0.02)), side = b.paint(Paint(0x5B8FC4, .plain, .still, grain: 0.02)), belly = b.paint(Paint(0xEAF3F8, .plain, .still, grain: 0.01)), eye = b.paint(Paint(0x26303C, .plain, .still, grain: 0))
        for y in 0..<h {
            for z in 0..<d {
                for x in 0..<w {
                    // 머리는 뭉툭하고 꼬리로 갈수록 가늘다.
                    let t = (Float(z) + 0.5) / Float(d), wide = t > 0.55 ? sqrt(max(0, 1 - pow((t - 0.55) / 0.47, 4))) : 0.22 + 0.78 * pow(t / 0.55, 0.9)
                    let p = V2((Float(x) - 4) / (4.6 * wide), (Float(y) - 3.6) / (4 * wide))
                    guard simd_length_squared(p) < 1 else { continue }
                    b[x, y, z] = y == 2 && z == 17 && abs(p.x) > 0.8 ? eye : y < 3 ? belly : y > 5 ? back : side
                }
            }
        }
        var mesh = b.mesh(floor: true)
        mesh.round(center: V3(0, 14, 0), amount: 0.4)
        for turn in [Float(-1), 1] { mesh.box(at: V3(turn * 22, 6, 12), size: V3(14, 2.4, 9), paint: Paint(0x4C7FB5, .plain, .still), turn: simd_quatf(angle: turn * -0.35, axis: V3(0, 0, 1))) }
        return mesh
    }

    private static func whaleTail() -> VillageMesh {
        var mesh = VillageMesh()
        let skin = Paint(0x4C7FB5, .plain, .still, grain: 0.02)
        mesh.box(at: V3(0, 0, -6), size: V3(6, 5, 14), paint: skin)
        for side in [Float(-1), 1] { mesh.box(at: V3(side * 8, 0, -14), size: V3(12, 2.6, 8), paint: skin, turn: simd_quatf(angle: side * 0.35, axis: V3(0, 1, 0))); mesh.box(at: V3(side * 14, 0, -18), size: V3(6, 2.2, 5), paint: skin, turn: simd_quatf(angle: side * 0.5, axis: V3(0, 1, 0))) }
        return mesh
    }

    // 알갱이. 종류마다 그리기 한 번이다.
    private func grains(_ plan: VillagePlan) {
        func scatter(_ count: Int) -> [SIMD4<Float>] { (0..<count).map { _ in SIMD4(random.unit(), random.unit(), random.unit(), random.unit()) } }
        func add(_ kind: VillageMotes.Kind, _ spots: [SIMD4<Float>], _ size: V2) {
            guard !spots.isEmpty else { return }
            let new = VillageMotes(kind, spots, size: size)
            new.show(0, dt: 0)
            node.addChildNode(new.node)
            motes.append((kind, new))
        }
        add(.rain, scatter(2400), V2(0.25, 9))
        add(.snow, scatter(1500), V2(1.1, 1.1))
        add(.petals, plan.blossoms.flatMap { tree in (0..<13).map { _ in let a = random.unit() * 6.28, r = sqrt(random.unit()) * 26; return SIMD4(tree.x + cos(a) * r, tree.y + random.range(-4, 12), tree.z + sin(a) * r, random.unit()) } }, V2(1.3, 1.1))
        let lawn = spots(plan, [.meadow, .forest, .grass], near: V2(-40, 30), within: 300, count: 90)
        let water = (0..<16).map { _ in V3(VillageTerrain.pondCenter.x * 8 + random.range(-80, 80), VillageTerrain.pond, VillageTerrain.pondCenter.y * 8 + random.range(-50, 70)) }
        add(.fireflies, (lawn + water).map { SIMD4($0.x, $0.y + random.range(5, 14), $0.z, random.unit()) }, V2(1.1, 1.1))
        add(.smoke, plan.chimneys.flatMap { at in (0..<16).map { SIMD4(at.x, at.y, at.z, Float($0) / 16) } } + (0..<12).map { SIMD4(plan.fire.x, plan.fire.y + 14, plan.fire.z, Float($0) / 12) }, V2(3.6, 3.6))
        // 분수는 받침 둘레 여덟 군데에서 솟는다.
        let fountain = VillagePlan.fountain
        add(.fountain, (0..<136).map { SIMD4(fountain.x, fountain.y + 15.2, fountain.z, (Float($0 % 8) + (Float($0 / 8) + 0.5) / 17) / 8) }, V2(1, 1))
        // 폭포가 층마다 떨어지는 자리. 층의 남쪽 끝에서 아래층의 물로 떨어진다.
        let tiers = VillageTerrain.tiers
        add(.spray, tiers.enumerated().flatMap { index, tier -> [SIMD4<Float>] in
            let below = index + 1 < tiers.count ? tiers[index + 1].water : VillageTerrain.pond
            return (0..<(index + 1 < tiers.count ? 9 : 22)).map { _ in SIMD4(VillageTerrain.fallX + random.range(-VillageTerrain.fallHalf, VillageTerrain.fallHalf), below + 0.4, tier.to + 1.4, random.unit()) }
        }, V2(1.7, 1.7))
    }

    // MARK: 작은 동물

    private struct Critter {
        enum Kind { case butterfly, bee, dragonfly, crab }
        let kind: Kind
        let node: SCNNode
        let wings: [SCNNode]
        let spots: [V3]
        var at: V3
        var goal: V3
        var speed = V3.zero
        var yaw: Float = 0
        var rest: Float
        let seed: Float
        var size: Float = 0
    }

    private func add(_ kind: Critter.Kind, _ root: SCNNode, _ wings: [SCNNode], _ spots: [V3], start: Int) {
        guard !spots.isEmpty else { return }
        root.isHidden = true
        node.addChildNode(root)
        let at = spots[start % spots.count]
        critters.append(Critter(kind: kind, node: root, wings: wings, spots: spots, at: at, goal: at, rest: random.range(0, 4), seed: random.range(0, 40)))
    }

    // 집을 뚫고 가지 않는 가까운 자리를 고른다.
    private func wander(_ critter: Critter) -> V3 {
        let reach: Float = critter.kind == .bee ? 200 : critter.kind == .crab ? 46 : 96
        for _ in 0..<12 {
            let goal = critter.spots[min(critter.spots.count - 1, Int(random.unit() * Float(critter.spots.count)))], far = simd_length(goal - critter.at)
            guard far > 4, far < reach else { continue }
            var clear = true
            for step in 1..<8 {
                let p = critter.at + (goal - critter.at) * (Float(step) / 8)
                if critter.kind == .crab ? grid.solid(p.x, p.z) || abs(grid.floor(p.x, p.z) - p.y) > 4 : grid.mass(p.x, p.z) > p.y + 12 { clear = false; break }
            }
            if clear { return goal + V3(random.range(-2, 2), 0, random.range(-2, 2)) }
        }
        return critter.at
    }

    private func step(_ critter: inout Critter, _ dt: Float, _ clock: Float, hero: V3) {
        let beat = clock + critter.seed
        if critter.kind == .crab {
            // 주인공이 다가오면 옆걸음으로 달아난다.
            let away = V2(critter.at.x - hero.x, critter.at.z - hero.z), near = simd_length(away) < 26 && abs(hero.y - critter.at.y) < 12
            if near, critter.rest > 0 || simd_dot(V2(critter.goal.x - critter.at.x, critter.goal.z - critter.at.z), away) < 0 {
                let flee = V2(critter.at.x, critter.at.z) + away / max(1, simd_length(away)) * 30
                if !grid.solid(flee.x, flee.y), abs(grid.floor(flee.x, flee.y) - critter.at.y) < 7 { critter.goal = V3(flee.x, 0, flee.y); critter.rest = 0 }
            }
            let gap = V2(critter.goal.x - critter.at.x, critter.goal.z - critter.at.z), far = simd_length(gap)
            if critter.rest > 0 {
                critter.rest -= dt
                if critter.rest <= 0 { critter.goal = wander(critter) }
            } else if far < 1 {
                critter.rest = random.range(1.5, 7)
            } else {
                let pace: Float = near ? 30 : 11
                critter.at.x += gap.x / far * min(far, pace * dt)
                critter.at.z += gap.y / far * min(far, pace * dt)
                // 몸은 가는 쪽의 옆을 본다.
                var turn = atan2(gap.x, gap.y) + .pi / 2
                if cos(turn - critter.yaw) < 0 { turn += .pi }
                critter.yaw += VillageActor.wrap(turn - critter.yaw) * (1 - exp(-dt / 0.1))
            }
            critter.at.y += (grid.floor(critter.at.x, critter.at.z) - critter.at.y) * (1 - exp(-dt / 0.05))
            let walking = critter.rest <= 0
            critter.node.simdPosition = critter.at + V3(0, walking ? abs(sin(beat * 24)) * 0.4 : 0, 0)
            critter.node.simdOrientation = simd_quatf(angle: critter.yaw, axis: V3(0, 1, 0)) * simd_quatf(angle: walking ? sin(beat * 24) * 0.09 : sin(beat * 1.7) * 0.03, axis: V3(0, 0, 1))
            return
        }
        let (pace, lag, flap): (Float, Float, Float) = switch critter.kind {
        case .bee: (24, 0.28, 46)
        case .dragonfly: (64, 0.14, 52)
        default: (13, 0.5, 13)
        }
        var settled = false
        if critter.rest > 0 {
            critter.rest -= dt
            critter.speed *= exp(-dt / 0.12)
            settled = critter.kind != .dragonfly
            if critter.rest <= 0 { critter.goal = wander(critter) }
        } else {
            let gap = critter.goal - critter.at, far = simd_length(gap)
            critter.speed += (gap / max(0.01, far) * min(pace, far * 2.4) - critter.speed) * (1 - exp(-dt / lag))
            if far < 1.4 { critter.rest = critter.kind == .butterfly ? random.range(1.2, 5) : random.range(0.6, 2.4) }
        }
        critter.at += critter.speed * dt
        let flat = V2(critter.speed.x, critter.speed.z)
        if simd_length(flat) > 1 { critter.yaw += VillageActor.wrap(atan2(flat.x, flat.y) - critter.yaw) * (1 - exp(-dt / 0.14)) }
        // 나는 동안은 위아래로 흔들린다. 앉은 나비는 날개를 천천히 접었다 편다.
        let sway: Float = settled ? 0 : critter.kind == .butterfly ? 1 : 0.4
        critter.node.simdPosition = critter.at + V3(sin(beat * 2.1) * 1.3, sin(beat * 3.4) * 1.7 + (critter.kind == .butterfly ? 1.5 : 0), cos(beat * 1.7) * 1.3) * sway
        critter.node.simdOrientation = simd_quatf(angle: critter.yaw, axis: V3(0, 1, 0))
        let open: Float = settled && critter.kind == .butterfly ? 0.75 + sin(beat * 2.2) * 0.6 : critter.kind == .butterfly ? 0.35 + sin(beat * flap) * 0.95 : 0.15 + sin(beat * flap) * 0.5
        for (index, wing) in critter.wings.enumerated() { wing.simdOrientation = simd_quatf(angle: index == 0 ? -open : open, axis: V3(0, 0, 1)) }
    }

    // MARK: 물고기

    private struct Fish {
        let node: SCNNode
        let tail: SCNNode
        let center: V2
        let radius: V2
        let pace: Float
        let level: Float
        let scale: Float
        var phase: Float
        var wait: Float
        var leap: Float = -1
    }

    // 깊은 물에서만 도는 자리를 찾아 한 마리를 둔다.
    private func school(_ near: V2, _ within: Float, _ colors: (Int, Int), scale: Float, _ body: (VillageMesh) -> SCNNode, pace: Float) {
        for _ in 0..<200 {
            let center = near + V2(random.range(-within, within), random.range(-within, within)), radius = V2(random.range(10, 26), random.range(9, 20)), level = grid.water(center.x, center.y) ?? 0
            guard (0..<16).allSatisfy({ step in
                let a = Float(step) / 16 * 2 * .pi, p = center + V2(cos(a), sin(a)) * (radius + V2(5, 5))
                guard let water = grid.water(p.x, p.y) else { return false }
                return water == level && water - grid.floor(p.x, p.y) > 5
            }) else { continue }
            var trunk = VillageMesh(), fin = VillageMesh()
            let main = Paint(colors.0, .plain, .still, grain: 0.02), pale = Paint(colors.1, .plain, .still, grain: 0.02), dark = Paint(0x2F3640, .plain, .still, grain: 0)
            trunk.box(at: V3(0, 0, 0.4), size: V3(1.5, 2, 3.6), paint: main); trunk.box(at: V3(0, -0.1, 2.5), size: V3(1.2, 1.4, 0.8), paint: pale); trunk.box(at: V3(0, 1.2, 0.2), size: V3(0.4, 0.8, 1.6), paint: pale); trunk.box(at: V3(0, 0.2, -1.2), size: V3(1.56, 1.2, 0.8), paint: pale)
            for side in [Float(-1), 1] { trunk.box(at: V3(side * 0.78, 0.3, 1.6), size: V3(0.16, 0.44, 0.44), paint: dark); trunk.box(at: V3(side * 1.1, -0.6, 0.6), size: V3(1, 0.24, 0.9), paint: pale) }
            fin.box(at: V3(0, 0, -0.5), size: V3(0.7, 1, 1.2), paint: main); fin.box(at: V3(0, 0, -1.6), size: V3(0.44, 2.3, 1.1), paint: pale)
            let root = SCNNode(), tail = body(fin), trunkNode = body(trunk)
            tail.simdPosition = V3(0, 0, -1.5)
            root.addChildNode(trunkNode)
            root.addChildNode(tail)
            // 물 위에 옅게 겹쳐 그려 물속에 있는 것처럼 보이게 한다.
            for child in [trunkNode, tail] { child.renderingOrder = 6 }
            root.isHidden = true
            node.addChildNode(root)
            fishes.append(Fish(node: root, tail: tail, center: center, radius: radius, pace: (random.unit() > 0.5 ? 1 : -1) * pace * random.range(0.8, 1.2), level: level, scale: scale, phase: random.range(0, 6), wait: random.range(4, 40)))
            return
        }
    }

    private func step(_ fish: inout Fish, _ dt: Float, _ clock: Float, eye: V3) {
        let far = simd_length(V3(fish.center.x, fish.level, fish.center.y) - eye), hidden = far > 300
        if fish.node.isHidden != hidden { fish.node.isHidden = hidden }
        guard !hidden else { return }
        fish.phase += fish.pace / max(fish.radius.x, fish.radius.y) * dt * (fish.leap >= 0 ? 1.7 : 1)
        let a = fish.phase, at = fish.center + V2(cos(a) * fish.radius.x, sin(a) * fish.radius.y), way = V2(-sin(a) * fish.radius.x, cos(a) * fish.radius.y) * (fish.pace > 0 ? 1 : -1)
        var y = fish.level - 1.7 + sin(clock * 0.7 + fish.phase) * 0.5, pitch: Float = 0
        fish.wait -= dt
        if fish.wait < 0, fish.leap < 0 {
            fish.wait = random.range(16, 60)
            fish.leap = 0
            splash?(V3(at.x, fish.level, at.y), 0.7)
        }
        if fish.leap >= 0 {
            // 가끔 물 위로 뛰어오른다.
            fish.leap += dt / 0.85
            let u = min(1, fish.leap)
            y = fish.level - 1.7 + 4 * u * (1 - u) * 11
            pitch = -(1 - 2 * u) * 0.95
            if fish.leap >= 1 {
                fish.leap = -1
                splash?(V3(at.x, fish.level, at.y), 1)
            }
        }
        fish.node.simdPosition = V3(at.x, y, at.y)
        fish.node.simdOrientation = simd_quatf(angle: atan2(way.x, way.y), axis: V3(0, 1, 0)) * simd_quatf(angle: pitch, axis: V3(1, 0, 0))
        fish.node.simdScale = V3(repeating: fish.scale)
        fish.tail.simdOrientation = simd_quatf(angle: sin(clock * (fish.leap >= 0 ? 22 : 8) + fish.phase * 3) * 0.45, axis: V3(0, 1, 0))
        let clearness: CGFloat = y > fish.level - 0.4 ? 1 : 0.5
        if fish.node.opacity != clearness { fish.node.opacity = clearness }
    }

    // MARK: 한 프레임

    // 시각과 날씨가 바뀔 때. calm이면(움직임 줄이기) 모두 쉰다.
    func set(hour: Float, look: VillageLook, calm: Bool, light: VillageLight) {
        self.hour = hour
        self.look = look
        self.calm = calm
        let fair = look == .clear || look == .hot, day = hour > 6.4 && hour < 18.6, evening = hour > 19.3 || hour < 4.8
        goal.bugs = fair && day ? 1 : 0
        goal.night = fair && evening ? 1 : 0
        goal.beach = fair && hour > 6 && hour < 20 ? 1 : 0
        goal.wind = look == .rain || look == .snow ? 0.75 : 0.36
        // 알갱이는 스스로 빛나지 않으므로 하늘빛을 받는다. 배경에 묻히지 않게 하늘보다는 늘 조금 밝다.
        let air = VillageColor.linear(light.horizon), lit = air + (V3(1, 1, 1) - air) * (0.24 + 0.5 * (1 - light.stars))
        for item in motes { item.motes.shine = item.kind == .fireflies ? V3(1, 1, 1) : lit }
    }

    func step(_ now: Double, dt: Float, eye: V3, hero: V3, home: Float = 0) {
        let clock = Float(now.truncatingRemainder(dividingBy: 3600)), rate = first ? 1 : 1 - exp(-dt / 0.8)
        shown.bugs += (goal.bugs - shown.bugs) * rate
        shown.night += (goal.night - shown.night) * rate
        shown.beach += (goal.beach - shown.beach) * rate
        shown.wind += (goal.wind - shown.wind) * rate
        for index in motes.indices {
            let kind = motes[index].kind, amount: Float = switch kind {
            case .rain: look == .rain ? 1 : 0
            case .snow: look == .snow ? 1 : 0
            case .petals: look == .clear || look == .hot ? 1 : 0
            case .fireflies: shown.night
            case .smoke: look == .clear || look == .hot ? (hour < 9 || hour > 16.5 ? 0.9 : 0.55) : 1
            case .fountain, .spray: 1
            }
            motes[index].motes.show(calm ? 0 : amount, dt: first ? 0 : dt)
            motes[index].motes.step(now, eye: eye, home: home)
        }
        if calm {
            guard !hushed else { return }
            for critter in critters { critter.node.isHidden = true }
            for fish in fishes { fish.node.isHidden = true }
            whale.isHidden = true
            (hushed, first) = (true, true)
            return
        }
        (hushed, first) = (false, false)
        for index in critters.indices {
            let kind = critters[index].kind, size = kind == .crab ? shown.beach : shown.bugs, far = simd_length(critters[index].at - eye), hidden = size < 0.04 || far > 270
            if critters[index].node.isHidden != hidden { critters[index].node.isHidden = hidden }
            guard !hidden else { continue }
            step(&critters[index], dt, clock, hero: hero)
            let scale = size * (kind == .butterfly ? 1.12 : 1)
            if critters[index].size != scale { critters[index].size = scale; critters[index].node.simdScale = V3(repeating: scale) }
        }
        for index in fishes.indices { step(&fishes[index], dt, clock, eye: eye) }
        ocean(dt, clock, eye)
        // 바람이 세면 풍차가 빨리 돈다.
        turned += shown.wind * dt
        sails.simdOrientation = simd_quatf(angle: -turned, axis: V3(0, 0, 1))
        // 펫이 배에 올라서므로 조금만 흔들린다.
        boat.simdPosition = VillagePlan.boat + V3(0, sin(clock * 0.9) * 0.4, 0)
        boat.simdOrientation = simd_quatf(angle: VillagePlan.bow + sin(clock * 0.23) * 0.02, axis: V3(0, 1, 0)) * simd_quatf(angle: sin(clock * 0.8 + 1) * 0.02, axis: V3(1, 0, 0)) * simd_quatf(angle: sin(clock * 0.67) * 0.03, axis: V3(0, 0, 1))
    }
    private var turned: Float = 0.4

    // 고래는 한참 만에 한 번 떠올라 숨을 쉬고 다시 들어간다.
    private func ocean(_ dt: Float, _ clock: Float, _ eye: V3) {
        dive.time += dt
        if dive.time > 15 {
            dive.time = -random.range(30, 70)
            // 먼바다까지 헤엄쳐 온 펫과 등대섬에 부딪치지 않게 떨어진 데를 고른다.
            for _ in 0..<12 {
                let a = random.unit() * 2 * .pi, r = random.range(500, 620)
                dive.at = V2(cos(a) * r, sin(a) * r)
                dive.way = a + .pi / 2 + random.range(-0.4, 0.4)
                let middle = dive.at + V2(cos(dive.way), sin(dive.way)) * 60
                if simd_length(middle - V2(eye.x, eye.z)) > 260, simd_length(middle - V2(VillageIslet.top.x, VillageIslet.top.z)) > 220 { break }
            }
        }
        let hidden = dive.time < 0
        if whale.isHidden != hidden { whale.isHidden = hidden }
        guard !hidden else { return }
        // 펫이 다가오면 얼른 들어간다.
        if dive.time < 9, simd_length(dive.at + V2(cos(dive.way), sin(dive.way)) * dive.time * 9 - V2(eye.x, eye.z)) < 150 { dive.time = 10 }
        let t = dive.time, rise = VillageActor.ease(t / 3) * (1 - VillageActor.ease((t - 10) / 4)), way = V2(cos(dive.way), sin(dive.way)), at = dive.at + way * t * 9
        whale.simdPosition = V3(at.x, VillageTerrain.sea - 44 + rise * 27 + sin(t * 1.1) * 1.6, at.y)
        whale.simdOrientation = simd_quatf(angle: atan2(way.x, way.y), axis: V3(0, 1, 0)) * simd_quatf(angle: 0.16 * cos(t / 14 * .pi) * -1, axis: V3(1, 0, 0))
        fluke.simdOrientation = simd_quatf(angle: sin(t * 1.5) * 0.3 - VillageActor.ease((t - 9.5) / 2) * 0.9, axis: V3(1, 0, 0))
        let blow = VillageActor.ease((t - 3.2) / 0.4) * (1 - VillageActor.ease((t - 5.4) / 1.4)), gone = blow < 0.02
        if spout.isHidden != gone { spout.isHidden = gone }
        if !gone { spout.simdScale = V3(0.7 + 0.4 * blow, blow * (0.92 + 0.08 * sin(clock * 21)), 0.7 + 0.4 * blow) }
    }
}
