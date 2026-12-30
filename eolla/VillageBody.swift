import AppKit
import SceneKit
import simd

// 마을에 사는 펫의 몸(docs/feature-village.md).
// 바탕화면 펫(PetSceneController)은 한 마리를 앞에서 크게 보는 장면이라 재질과 연출이 많다. 마을은 수십 마리를 한 장면에 그리므로
// 같은 블록 모델을 색까지 구워 부위마다 도형 하나로 만들고, 재질은 모든 펫이 하나를 같이 쓴다. 편 날개는 날 때 쓰는 선 새의 것만 굽는다.

// 한 마리의 털색. 색 역할마다 선형 색이다. PetTint가 메인 스레드 것이라 미리 풀어 넘긴다.
nonisolated struct VillageFur: Hashable, Sendable {
    let id: String
    let slots: [String: SIMD3<Float>]
    let badge: Bool

    @MainActor init(model: VoxelModel, color: String, rare: Bool) {
        let egg = model.id == "egg", tint = PetTint(color, tone: model.tone, coat: model.coat)
        var slots: [String: SIMD3<Float>] = [:]
        for slot in Set(model.cells.map(\.slot)) {
            let color = tint.color(slot: slot, egg: egg, rare: rare).usingColorSpace(.sRGB) ?? .white
            let linear = VillageColor.linear(SIMD3(Float(color.redComponent), Float(color.greenComponent), Float(color.blueComponent)))
            // 스스로 밝히는 만큼은 색을 밝게 구워 대신한다.
            slots[slot] = simd_min(linear * (1 + Float(PetTint.glow(slot: slot))), SIMD3(repeating: 1))
        }
        self.slots = slots
        id = "\(color)|\(rare)"
        badge = color.hasPrefix("paid:")
    }
}

// 모델 하나를 털색까지 구운 도형. 같은 종, 같은 색이면 여러 마리가 나눠 쓴다.
nonisolated final class VillageCast: @unchecked Sendable {
    struct Part { let name: String; let parent: String?; let position: SIMD3<Float>; let geometry: SCNGeometry }

    // 모델에서 남기는 것. 칸 목록은 구운 뒤에 쓰지 않으므로 버린다.
    let id: String
    let step: String?
    let pivots: [String: [Float]]
    let buddy: VoxelModel.Buddy?
    let rig: PetGull.Rig?
    private(set) var parts: [Part] = []
    // 멀리 있을 때 쓰는 한 덩어리.
    let whole: SCNGeometry
    // 꼬리를 뺀 몸의 가운데(x)와 너비의 반, 키, 앞뒤 길이의 반, 코끝(z), 몸통의 위 끝.
    let middle: Float
    let girth: Float
    let height: Float
    let reach: Float
    let front: Float
    let back: Float
    // 모델에서 땅에 닿는 높이(y). 종마다 반 칸쯤 달라서 발바닥이 땅에 꼭 닿게 맞춘다.
    let sole: Float
    // 돌 때 축이 되는 자리(z). 모델의 원점은 앞발이라 그대로 돌리면 엉덩이만 크게 휘둘린다. 네발은 앞발과 몸 가운데의 사이, 기는 몸은 몸 가운데에 둔다.
    let hub: Float

    // 고개를 따라다니는 장식. 고개 도형에 바로 합친다.
    private static let trims: Set<String> = ["frill", "dewlap", "beard", "cheek"]
    // 마을에서 쓰지 않는 부위. 알의 금(crack)과, 선 새의 편 날개만 남긴다.
    private static let extras: Set<String> = ["eyesDroop", "tongue", "crack", "crack2", "peek", "wingL", "wingR", "tipL", "tipR"]
    // 편 날개. 날 때만 보이므로 몸의 크기에 넣지 않는다.
    static let wings: Set<String> = ["wingL", "wingR", "tipL", "tipR"]

    init(_ model: VoxelModel, fur: VillageFur, material: SCNMaterial) {
        id = model.id
        step = model.gait
        pivots = model.pivots
        buddy = model.buddy
        rig = model.gait == "swagger" ? PetGull.Rig(model) : nil
        let egg = model.id == "egg", winged = model.id.hasSuffix("-walk")
        func pivot(_ name: String) -> SIMD3<Float> { model.pivots[name].map { SIMD3($0[0], $0[1], $0[2]) } ?? .zero }
        var groups: [String: [VoxelModel.Cell]] = [:]
        for cell in model.cells {
            if cell.part == "badge" { if fur.badge { groups[cell.part, default: []].append(cell) }; continue }
            if Self.extras.contains(cell.part), !(egg && cell.part.hasPrefix("crack")), !(winged && Self.wings.contains(cell.part)) { continue }
            groups[Self.trims.contains(cell.part) ? "head" : cell.part, default: []].append(cell)
        }
        for (name, cells) in groups.sorted(by: { $0.key < $1.key }) {
            let parent: String? = switch name {
            case "jaw", "eyesClosed": "head"
            case "tipL": "wingL"
            case "tipR": "wingR"
            default: nil
            }
            let at = pivot(name)
            var shape = Shape()
            shape.add(cells, fur: fur, origin: at)
            parts.append(Part(name: name, parent: parent, position: parent.map { at - pivot($0) } ?? at, geometry: shape.geometry(material)))
        }
        let shown = groups.filter { !$0.key.hasPrefix("crack") && !Self.wings.contains($0.key) && ($0.key != "eyesClosed" || model.id.hasSuffix("-sleep")) }.flatMap(\.value)
        var shape = Shape()
        shape.add(shown, fur: fur, origin: .zero)
        whole = shape.geometry(material)
        var low = SIMD3<Float>(repeating: .infinity), high = SIMD3<Float>(repeating: -.infinity), torso: Float = 1
        for cell in shown where cell.part != "tail" {
            let p = SIMD3(cell.p[0], cell.p[1], cell.p[2]), h = SIMD3(cell.s[0], cell.s[1], cell.s[2]) / 2
            low = simd_min(low, p - h)
            high = simd_max(high, p + h)
            if cell.part == "body" { torso = max(torso, p.y + h.y) }
        }
        middle = low.x > high.x ? 0 : (low.x + high.x) / 2
        girth = low.x > high.x ? 5 : (high.x - low.x) / 2
        height = low.x > high.x ? 10 : high.y
        reach = low.x > high.x ? 6 : (high.z - low.z) / 2
        front = low.x > high.x ? 6 : high.z
        sole = low.x > high.x ? 0 : min(0.5, max(-0.5, low.y))
        back = torso
        let center = low.x > high.x ? 0 : (low.z + high.z) / 2
        hub = switch model.gait {
        case nil: egg ? 0 : (center + (pivot("legFL").z + pivot("legBL").z) / 2) / 2
        case "undulate", "lie", "swim": center
        default: 0
        }
    }

    // 블록을 모아 겉면만 도형으로 만든다. 이웃한 블록과 맞닿은 면은 보이지 않으므로 뺀다.
    private struct Shape {
        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var colors: [SIMD4<Float>] = []
        var indices: [UInt32] = []

        mutating func add(_ cells: [VoxelModel.Cell], fur: VillageFur, origin: SIMD3<Float>) {
            func key(_ p: SIMD3<Float>) -> SIMD3<Int32> { SIMD3(Int32((p.x * 4).rounded()), Int32((p.y * 4).rounded()), Int32((p.z * 4).rounded())) }
            func whole(_ cell: VoxelModel.Cell) -> Bool { cell.r == nil && cell.s[0] == 1 && cell.s[1] == 1 && cell.s[2] == 1 }
            var filled = Set<SIMD3<Int32>>(minimumCapacity: cells.count)
            for cell in cells where whole(cell) { filled.insert(key(SIMD3(cell.p[0], cell.p[1], cell.p[2]))) }
            let probe = SCNNode()
            for cell in cells {
                // 색마다 블록을 아주 조금씩 다르게 키운다. 겹친 자리의 면이 반짝거리지 않게 한다(PetSceneController.meshes와 같다).
                let grow = Float(VillageCast.order[cell.slot] ?? 0) * 0.004
                let half = SIMD3(cell.s[0] + grow, cell.s[1] + grow, cell.s[2] + grow) / 2, center = SIMD3(cell.p[0], cell.p[1], cell.p[2]), at = center - origin
                var turn: simd_quatf?
                if let r = cell.r {
                    probe.simdEulerAngles = SIMD3(r[0], r[1], r[2])
                    turn = probe.simdOrientation
                }
                let lone = !whole(cell), color = SIMD4(fur.slots[cell.slot] ?? SIMD3(repeating: 1), 1)
                for axis in 0..<3 {
                    let u = (axis + 1) % 3, v = (axis + 2) % 3
                    for sign in [Float(1), -1] {
                        var normal = SIMD3<Float>.zero
                        normal[axis] = sign
                        if !lone, filled.contains(key(center + normal)) { continue }
                        let base = UInt32(positions.count)
                        let ring: [(Float, Float)] = sign > 0 ? [(-1, -1), (1, -1), (1, 1), (-1, 1)] : [(-1, 1), (1, 1), (1, -1), (-1, -1)]
                        let facing = turn?.act(normal) ?? normal
                        for (a, b) in ring {
                            var corner = SIMD3<Float>.zero
                            corner[axis] = sign * half[axis]
                            corner[u] = a * half[u]
                            corner[v] = b * half[v]
                            positions.append(at + (turn?.act(corner) ?? corner))
                            normals.append(facing)
                            colors.append(color)
                        }
                        indices += [base, base + 1, base + 2, base, base + 2, base + 3]
                    }
                }
            }
        }

        func geometry(_ material: SCNMaterial) -> SCNGeometry { VillageBuffer.shape(positions: positions, normals: normals, colors: colors, indices: indices).geometry(nil, material) }
    }

    // 색 역할의 순서(PetTint.slots). 겹친 자리에서 뒤에 있는 것이 위에 보인다.
    private static let order: [String: Int] = Dictionary(uniqueKeysWithValues: ["body", "belly", "stripe", "mark", "toe", "dark", "earIn", "cheek", "nose", "line", "eye", "tongue", "gold", "carapace", "rim", "streak", "moss", "moss2", "snout", "coral", "coral2", "coral3", "fish", "leaf", "back"].enumerated().map { ($1, $0) })
}

// 이번 프레임에 몸이 할 일. 길은 VillageActor가 정하고 여기서는 몸짓만 만든다.
nonisolated struct VillageCue: Sendable {
    // 앞으로 가는 빠르기(초당 칸)와 도는 빠르기(초당 라디안).
    var speed: Float = 0
    var turning: Float = 0
    // 몸이 실제로 움직인 빠르기. 몸에 붙은 좌표(x는 왼쪽, y는 앞)이고, 옆으로 밀린 것도 들어 있다.
    var drift = SIMD2<Float>.zero
    // 출발하고 멈출 때 앞뒤로 쏠린 각도(양수면 앞으로 숙인다).
    var surge: Float = 0
    // 뛰거나 떨어지는 빠르기. 발이 땅에 있으면 nil이다.
    var leap: Float?
    // 새의 발이 땅에서 떨어졌으면 그 사정(VillageFlap). 걷거나 헤엄치면 nil이다.
    var air: VillageFlap.Air?
    // Shift를 누르고 달리는 정도(0에서 1).
    var sprint: Float = 0
    // 물에 뜬 정도(0에서 1).
    var wet: Float = 0
    var roll: Float = 0
    // 고개의 (숙임, 돌림, 갸웃).
    var look = SIMD3<Float>.zero
    var happy: Float = 0
    var shut = false
    var asleep = false
    var cold = false
    var hot = false
    // 음식 쪽으로 숙인 정도(0에서 1).
    var bow: Float = 0
    // 알이 흔들리는 정도. 0이면 가끔 움찔하고, 깨어날 때가 되면 자주, 깨어나는 동안은 세게 흔들린다.
    var shake: Float = 0
    // 물기를 털며 좌우로 비트는 각도.
    var shiver: Float = 0
    // 움직임 줄이기. 눈을 깜빡이지 않는다.
    var calm = false
}

// 움직이는 몸 하나. 부위 노드를 세우고 매 프레임 자세를 넣는다.
nonisolated final class VillageBody: @unchecked Sendable {
    enum Gait: Sendable {
        case paws, crawl, paddle, hop, strut, gull, toddle, egg
        // 두 발로 선 새.
        var bird: Bool { self == .hop || self == .strut || self == .gull || self == .toddle }
    }

    let cast: VillageCast
    let gait: Gait
    let hub: Float
    // root는 발밑이 원점이고, body는 걸음에 따라 흔들린다.
    let root = SCNNode()
    private let body = SCNNode()
    private var parts: [String: SCNNode] = [:]
    private var pivots: [String: SIMD3<Float>] = [:]
    private let kind: String
    private let leg: Float
    private var gull: PetGull?
    // 여럿이 한꺼번에 같은 짓을 하지 않게 저마다 다르게 시작하는 시각.
    private let birth: Double
    // 새의 날개와 날갯짓. 날개가 없으면 nil이다.
    private let wings: VillageWings?
    private var flap = VillageFlap()

    private var stride: Float = 0
    // 발을 놀릴 빠르기. 제자리에서 돌면 그만큼 놀린다.
    private var pace: Float = 0
    private var amount: Float = 0
    private var running: Float = 0
    private var wet: Float = 0
    private var gaze = SIMD3<Float>.zero
    private var gazeSpeed = SIMD3<Float>.zero
    private var roll: Float = 0
    private var bow: Float = 0
    // 네 발. 엉덩이 관절의 자리와 지금 딛은 땅의 높이.
    private struct Foot { let node: SCNNode; let hip: SIMD3<Float>; let out: Float; let front: Bool; var low: Float = 0 }
    private var feet: [Foot] = []
    // 걸음의 박자(0에서 1을 되풀이한다), 총총걸음인 정도, 뜀 자세인 정도, 꼬리 흔드는 박자, 몸보다 늦게 따라오는 꼬리.
    private var beat: Float = 0
    private var trot: Float = 0
    private var aired: Float = 0
    private var wagging: Float = 0
    private var tail = SIMD2<Float>.zero
    private var tailSpeed = SIMD2<Float>.zero
    private var blinkAt: Double = 0
    private var shutUntil: Double = 0
    private var buddyClock = Double.random(in: 0...20)

    init(_ cast: VillageCast, clock: Double = 0, hub: Float? = nil, wings: VillageWings? = nil) {
        self.cast = cast
        self.hub = hub ?? cast.hub
        birth = clock
        self.wings = cast.parts.contains { $0.name == "wingL" } ? wings : nil
        let id = cast.id
        kind = String(id.prefix { $0 != "-" })
        gait = Self.gait(of: cast)
        leg = max(1, (cast.pivots["legBL"]?[1] ?? 4) - cast.sole)
        root.addChildNode(body)
        for part in cast.parts {
            let node = SCNNode(geometry: part.geometry)
            node.name = part.name
            node.categoryBitMask = VillageStudio.mask
            node.simdPosition = part.position
            parts[part.name] = node
            pivots[part.name] = part.position
        }
        for part in cast.parts { (part.parent.flatMap { parts[$0] } ?? body).addChildNode(parts[part.name]!) }
        for name in ["crack", "crack2"] + VillageCast.wings { parts[name]?.isHidden = true }
        parts["eyesClosed"]?.isHidden = !id.hasSuffix("-sleep")
        body.simdPosition = gait == .gull ? .zero : SIMD3(-cast.middle, -cast.sole, -self.hub)
        if gait == .gull, let rig = cast.rig { gull = PetGull(rig, clock: clock) }
        guard gait == .paws else { return }
        for (index, name) in ["legFL", "legFR", "legBL", "legBR"].enumerated() {
            guard let node = parts[name], let hip = pivots[name] else { continue }
            feet.append(Foot(node: node, hip: hip, out: index % 2 == 1 ? 1 : -1, front: index < 2))
        }
    }

    static func gait(of cast: VillageCast) -> Gait {
        switch cast.step {
        case "undulate", "lie": .crawl
        case "swim": .paddle
        case "hop": .hop
        case "strut": .strut
        case "swagger": .gull
        case "toddle": .toddle
        case nil: cast.id == "egg" ? .egg : .paws
        // 나중에 더해질 새는 두 발로 걷는 것으로 다룬다. 날개가 없으면 네 발이다.
        default: cast.pivots["wingL"] != nil ? .strut : .paws
        }
    }

    func part(_ name: String) -> SCNNode? { parts[name] }

    // 알에 간 금.
    func crack(_ count: Int) {
        for (name, least) in [("crack", 1), ("crack2", 2)] { parts[name]?.isHidden = count < least }
    }

    // 그림자를 만들지 정한다. 가까이 있는 펫만 만든다.
    private var shadow = true
    func shadowed(_ on: Bool) {
        guard on != shadow else { return }
        shadow = on
        for node in parts.values { node.castsShadow = on }
    }

    private static func ease(_ x: Float) -> Float { let u = min(1, max(0, x)); return u * u * (3 - 2 * u) }
    private static func spin(_ angle: Float, _ axis: SIMD3<Float>) -> simd_quatf { simd_quatf(angle: angle, axis: axis) }
    private static func approach(_ value: Float, _ goal: Float, _ dt: Float, _ tau: Float) -> Float { value + (goal - value) * (1 - exp(-dt / tau)) }
    // 발을 붙인 채 몸을 숙일 때 엉덩이 관절이 제자리에 있도록 몸을 옮기는 거리.
    private func pivotShift(_ angle: Float, _ y: Float, _ z: Float) -> SIMD2<Float> { SIMD2(y - y * cos(angle) + z * sin(angle), z - y * sin(angle) - z * cos(angle)) }

    private func turn(_ name: String, _ x: Float, _ y: Float = 0, _ z: Float = 0) {
        parts[name]?.simdEulerAngles = SIMD3(x, y, z)
    }

    private func place(_ position: SIMD3<Float>, _ angles: SIMD3<Float>, _ scale: SIMD3<Float> = SIMD3(1, 1, 1)) {
        body.simdPosition = position + (gait == .gull ? .zero : SIMD3(-cast.middle, -cast.sole, -hub))
        body.simdEulerAngles = angles
        body.simdScale = scale
    }

    // 이번 프레임의 자세를 넣는다. now는 흐른 시간(초), dt는 지난 프레임에서 지난 시간, ground는 몸 아래 한 점(x, z)의 땅 높이다.
    func step(_ cue: VillageCue, now: Double, dt: Float, ground: (SIMD2<Float>) -> Float) {
        // 제자리에서 돌 때도 발을 놀린다.
        pace = max(abs(cue.speed), wet > 0.5 ? 0 : abs(cue.turning) * cast.reach * 0.42)
        if gait != .paws {
            let moving = pace > 0.6
            amount = Self.approach(amount, moving ? 1 : 0, dt, moving ? 0.1 : 0.14)
        }
        wet = Self.approach(wet, cue.wet, dt, 0.18)
        roll = Self.approach(roll, cue.roll, dt, 0.16)
        bow = Self.approach(bow, cue.bow, dt, 0.12)
        for axis in 0..<3 { gaze[axis] = VillageActor.chase(gaze[axis], cue.look[axis], &gazeSpeed[axis], 0.2, dt) }
        blink(cue, now)
        buddy(dt)
        if let wings { flap.step(cue.air, wings, dt: dt) }
        if cue.asleep, gait != .gull { sleep(now); return }
        switch gait {
        case .paws: cast.id.hasSuffix("-walk") ? walk(cue, now, dt, ground) : sit(cue, now)
        case .crawl: cast.id.hasSuffix("-walk") ? crawl(cue, now, dt) : sit(cue, now)
        case .paddle: cast.id.hasSuffix("-walk") ? paddle(cue, now, dt) : sit(cue, now)
        case .hop, .strut, .toddle: bird(cue, now, dt)
        case .gull: seagull(cue, dt)
        case .egg: egg(cue, now, dt)
        }
    }

    // MARK: 눈과 등 위 친구

    private func blink(_ cue: VillageCue, _ now: Double) {
        guard let lids = parts["eyesClosed"] else { return }
        let shut = cue.asleep || cue.shut
        if shut || cue.calm || blinkAt == 0 {
            blinkAt = now + .random(in: 1.5...5)
        } else if now >= blinkAt {
            shutUntil = now + 0.12
            blinkAt = now + .random(in: 2...5.2)
        }
        let hidden = !shut && (cue.calm || now >= shutUntil)
        if lids.isHidden != hidden { lids.isHidden = hidden }
    }

    // 숲 정원 거북의 새와 산호 정원 거북의 물고기는 정해진 길을 돈다.
    private func buddy(_ dt: Float) {
        guard let plan = cast.buddy, plan.center.count == 3, let node = parts["buddy"], let pivot = pivots["buddy"] else { return }
        buddyClock += Double(dt)
        let (point, yaw) = PetSceneController.buddyPose(plan, at: buddyClock)
        let arm = SIMD3(plan.center[0], plan.center[1], plan.center[2]) - pivot, spin = Self.spin(yaw, SIMD3(0, 1, 0))
        node.simdPosition = point - spin.act(arm)
        node.simdOrientation = spin
    }

    // MARK: 네 발

    // 디딘 발은 땅에 붙어 있고 몸이 그 위를 지나간다. 앞으로 가든, 돌든, 옆으로 밀리든, 턱을 오르든 발이 미끄러지지 않는다.
    // 천천히 걸을 때는 네 발을 하나씩, 빨라지면 엇갈린 두 발을 함께 딛고, 달릴 때는 뒷발로 차고 앞발로 받으며 뛴다.
    private func walk(_ cue: VillageCue, _ now: Double, _ dt: Float, _ ground: (SIMD2<Float>) -> Float) {
        let t = Float(now.truncatingRemainder(dividingBy: 3600)), cat = kind == "cat", dog = kind == "dog", shelled = kind == "turtle", cycle = 2 * Float.pi
        // 발마다 땅이 뒤로 밀려나는 빠르기. 도는 동안에는 몸의 축에서 먼 발이 더 많이 움직인다.
        func slip(_ foot: Foot) -> SIMD2<Float> { SIMD2(cue.drift.x + cue.turning * (foot.hip.z - hub), cue.drift.y - cue.turning * (foot.hip.x - cast.middle)) }
        let haste = feet.reduce(Float(0)) { max($0, simd_length(slip($1))) }, going = haste > 1.2 && cue.leap == nil
        amount = Self.approach(amount, going ? 1 : 0, dt, going ? 0.09 : 0.15)
        running = Self.approach(running, Self.ease((cue.drift.y - 25) / 14), dt, 0.14)
        trot = Self.approach(trot, Self.ease((haste - 9) / 12), dt, 0.15)
        aired = Self.approach(aired, cue.leap == nil ? 0 : 1, dt, cue.leap == nil ? 0.05 : 0.07)
        let paddling = wet, g = amount * (1 - paddling)
        // 다리가 짧으면 발을 몸 밑에서 조금 밀어 걸음을 넓힌다.
        let slide = max(0.3, 1.6 - leg * 0.3), swing = 0.4 + 0.45 * min(1, haste / 42), reach = leg * sin(swing) + slide
        let duty = 0.64 - 0.12 * trot - 0.14 * running, rate = min(4.1 + 1.5 * cue.sprint, max(1.6 * amount, haste * duty / (2 * reach)))
        beat = (beat + dt * rate).truncatingRemainder(dividingBy: 1)
        let hold = duty / max(0.2, rate)

        // 걸을 때는 한 바퀴에 두 번 조금 솟고, 달릴 때는 네 발이 모두 뜨는 순간에 솟으며 앞뒤로 흔들린다.
        let bounce: Float = dog ? 0.5 : cat ? 0.22 : 0.36
        let tall = min(1, leg / 4.5), bob = (0.5 - 0.5 * cos(2 * cycle * beat)) * bounce * (1 - running) + (0.5 + 0.5 * cos(2 * cycle * (beat - 0.44))) * (0.3 + 1.2 * tall) * running
        let rock = -(0.03 + 0.045 * tall) * sin(cycle * (beat - 0.1)) * running * g, pitch = rock + cue.surge * (0.35 + 0.65 * tall) - 0.13 * paddling + bow * 0.2
        let sway = sin(cycle * beat) * g * (1 - running), idle = 1 - amount
        let twist = sway * (cat ? 0.012 : dog ? 0.03 : shelled ? 0.06 : 0.13)
        let breath = 1 + sin(t * 2.1) * 0.012 * idle
        // 음식이나 바닥을 볼 때는 앞을 숙인다.
        let lean = pivotShift(pitch, leg, (feet.last?.hip.z ?? 0) * 0.5)
        place(SIMD3(sway * 0.22 + sin(t * 0.8) * 0.12 * idle, bob * g + sin(t * 2.3) * 0.5 * paddling + lean.x, lean.y), SIMD3(pitch, twist, roll + sway * 0.022 + cue.shiver), SIMD3(1, breath, 1))

        let frame = body.simdTransform, undo = body.simdOrientation.inverse
        for index in feet.indices {
            let foot = feet[index], back = !foot.front, right = foot.out > 0
            // 뒷발이 먼저 딛고 같은 쪽 앞발이 뒤따른다. 빨라질수록 간격이 벌어져 엇갈린 두 발이 함께 딛게 된다. 달릴 때는 두 뒷발과 두 앞발이 거의 같이 딛는다.
            let turn = (right ? 0.5 + (0.12 - 0.5) * running : 0) + (back ? 0 : 0.27 + 0.23 * trot + 0.02 * running)
            let p = (beat + turn).truncatingRemainder(dividingBy: 1), planted = p < duty
            let s = planted ? p / duty : (p - duty) / (1 - duty), along = planted ? 0.5 - s : Self.ease(s) - 0.5
            var step = slip(foot) * hold
            let length = simd_length(step)
            if length > reach * 2 { step *= reach * 2 / length }
            step *= g
            let splay = foot.out * (cat || dog ? 0.05 : 0.2) * leg * g
            let shift = SIMD2(splay, 0) + step * along, spot = SIMD2(foot.hip.x - cast.middle, foot.hip.z - hub) + shift
            feet[index].low = Self.approach(foot.low, cue.leap == nil && paddling < 0.5 ? ground(spot) : 0, dt, 0.045)
            let up = planted ? 0 : sin(s * .pi) * (0.5 + leg * 0.16 + 0.4 * running) * g
            // 걸음의 일부는 관절을 옮겨 만들고 나머지는 다리를 돌려 만든다.
            let share = slide / reach, joint = frame * SIMD4(foot.hip, 1)
            let hip = SIMD3(joint.x + shift.x * share, joint.y + up, joint.z + shift.y * share)
            let sole = SIMD3(spot.x, feet[index].low + up, spot.y)
            var line = undo.act(sole - hip)
            // 뛰는 동안에는 앞발을 내밀고 뒷발을 뻗었다가, 내려오며 모은다.
            if aired > 0.01 {
                let rise = min(1, max(-1, (cue.leap ?? -40) / 60)), angle: Float = foot.front ? 0.35 + 0.35 * rise : -0.25 - 0.55 * rise
                line = line * (1 - aired) + SIMD3(0, -cos(angle), sin(angle)) * leg * 0.94 * aired
            }
            // 헤엄칠 때는 네 발을 번갈아 찬다.
            if paddling > 0.01 {
                let kick = sin(t * 8.5 + (foot.front == right ? .pi : 0)) * 0.55 - 0.15
                line = line * (1 - paddling) + SIMD3(foot.out * 0.08, -cos(kick), -sin(kick)) * leg * paddling
            }
            let span = max(0.2, simd_length(line))
            foot.node.simdPosition = foot.hip + undo.act(hip - SIMD3(joint.x, joint.y, joint.z)) * (1 - max(aired, paddling))
            foot.node.simdOrientation = simd_quatf(from: SIMD3(0, -1, 0), to: line / span)
            foot.node.simdScale = SIMD3(1, min(1.3, max(0.55, span / leg)), 1)
        }

        // 꼬리는 몸보다 늦게 따라오고, 강아지는 신이 나면 더 빨리 흔든다.
        let glad = max(amount, cue.happy), part = min(dt, 0.05)
        let pull = SIMD2(min(0.5, max(-0.5, -cue.turning * 0.08)), min(0.4, max(-0.4, (cue.leap ?? 0) * 0.006 - cue.surge * 1.6)))
        tailSpeed += ((pull - tail) * 95 - tailSpeed * 7.5) * part
        tail += tailSpeed * part
        wagging += dt * (dog ? 6 + 10 * glad : 1.4)
        let wag = dog ? sin(wagging) * (0.16 + 0.2 * glad) : -sin(cycle * beat) * (cat ? 0.1 : 0.32) * g + sin(wagging) * (cat ? 0.2 : 0.12) * idle
        turn("tail", tail.y - 0.12 * running * g, tail.x + wag - cue.shiver * 1.8)
        // 몸이 흔들려도 고개는 되도록 반듯하게 둔다.
        turn("head", gaze.x - (pitch - bow * 0.2) * 0.6 + sin(2 * cycle * beat) * 0.02 * g + 0.1 * paddling + bow * 0.55, gaze.y - twist, gaze.z - roll * 0.5 - cue.shiver * 2.2)
    }

    // 앉은 몸. 숨을 쉬고 둘러보며 꼬리를 천천히 흔든다.
    private func sit(_ cue: VillageCue, _ now: Double) {
        let t = Float(now.truncatingRemainder(dividingBy: 3600))
        place(.zero, SIMD3(0, 0, roll), SIMD3(1, 1 + sin(t * 2) * 0.014, 1))
        turn("head", gaze.x, gaze.y, gaze.z)
        let quick = kind == "dog"
        turn("tail", 0, sin(t * (quick ? 7 : 1.3)) * (quick ? 0.22 : 0.14) * (1 + cue.happy))
    }

    private func sleep(_ now: Double) {
        let t = Float(now.truncatingRemainder(dividingBy: 3600))
        place(.zero, .zero, SIMD3(1, 1 + sin(t * 1.3) * 0.022, 1))
    }

    // MARK: 물범과 바다거북

    private func crawl(_ cue: VillageCue, _ now: Double, _ dt: Float) {
        let t = Float(now.truncatingRemainder(dividingBy: 3600)), swim = wet, g = amount
        stride += dt * (swim > 0.5 ? 5 + abs(cue.speed) * 0.1 : 4.5 + pace * 0.2) * max(g, swim * 0.5)
        // 땅: 가슴을 들었다 내리며 배로 기어간다. 물: 몸을 물결치며 꼬리로 민다.
        let hump = pow((1 + sin(stride)) / 2, 1.6) * g * (1 - swim), wave = sin(stride) * swim
        for (name, out) in [("legFL", Float(-1)), ("legFR", 1)] {
            turn(name, (0.1 + sin(stride + 0.5) * 0.4) * g * (1 - swim) + (0.75 + 0.12 * wave) * swim, 0, out * (hump * 0.12 + (0.3 + sin(t * 2.2) * 0.1) * swim))
        }
        let breath = 1 + sin(t * 2) * 0.012 * (1 - g)
        place(SIMD3(0, hump * 0.9 + sin(t * 2.1) * 0.6 * swim, 0), SIMD3(-hump * 0.11 + (wave * 0.07 + 0.05) * swim + bow * 0.12 + cue.surge * 0.5, sin(stride * 0.5) * 0.05 * swim, sin(stride * 0.5) * 0.035 * g + roll), SIMD3(1, breath, 1))
        turn("tail", sin(stride + .pi) * 0.14 * g * (1 - swim) + sin(stride - 0.9) * 0.34 * swim, sin(stride * 0.5) * 0.16 * g + sin(t * 1.2) * 0.1 * (1 - g))
        turn("head", (max(0, sin(stride - 0.7)) * 0.09 - 0.02) * g * (1 - swim) - 0.12 * swim + gaze.x + bow * 0.4, gaze.y, gaze.z)
    }

    private func paddle(_ cue: VillageCue, _ now: Double, _ dt: Float) {
        let t = Float(now.truncatingRemainder(dividingBy: 3600)), swim = wet, g = max(amount, swim * 0.45)
        stride += dt * (swim > 0.5 ? 2.4 + abs(cue.speed) * 0.09 : 3 + pace * 0.25) * g
        for (index, name) in ["legFL", "legFR", "legBL", "legBR"].enumerated() {
            let out: Float = index % 2 == 1 ? 1 : -1
            if index < 2 {
                // 물에서는 두 앞지느러미를 함께 젓고, 땅에서는 모래를 번갈아 민다.
                let push = sin(stride + (index == 0 ? 0 : .pi))
                turn(name, 0, (-out * cos(stride) * 0.35 * swim - out * push * 0.4 * (1 - swim)) * g, (out * sin(stride) * 0.42 * swim + out * max(0, cos(stride + (index == 0 ? 0 : .pi))) * 0.2 * (1 - swim)) * g)
            } else {
                turn(name, 0, out * sin(stride * (swim > 0.5 ? 0.5 : 1) + (index == 2 ? .pi : 0)) * 0.22 * g, out * 0.08 * g)
            }
        }
        let shuffle = sin(stride) * g * (1 - swim)
        place(SIMD3(0, sin(stride - 0.6) * 0.5 * swim + abs(shuffle) * 0.3, 0), SIMD3((-0.05 + sin(stride - 0.6) * 0.03) * swim + bow * 0.08, shuffle * 0.05, shuffle * 0.04 + sin(stride * 0.5) * 0.03 * swim + roll),
              SIMD3(1, 1 + sin(t * 1.8) * 0.008 * (1 - g), 1))
        turn("head", gaze.x - 0.06 * swim + bow * 0.3, gaze.y, gaze.z)
        turn("tail", 0, sin(stride * 0.5) * 0.3 * g)
    }

    // MARK: 새

    // 참새와 독수리와 올빼미. 콩콩 뛰거나, 느긋하게 걷다가 성큼성큼 달리거나, 뒤뚱거린다. 날개는 접은 채 달릴 때 조금 들고, 발이 떨어지면 편다(soar).
    private func bird(_ cue: VillageCue, _ now: Double, _ dt: Float) {
        guard cast.id.hasSuffix("-walk") else {
            sit(cue, now)
            for side in [Float(-1), 1] { wing(side, open: 0) }
            return
        }
        let t = Float(now.truncatingRemainder(dividingBy: 3600))
        running = Self.approach(running, wet > 0.5 ? 0 : Self.ease((abs(cue.speed) - 17) / 14), dt, 0.14)
        aired = Self.approach(aired, cue.leap == nil ? 0 : 1, dt, cue.leap == nil ? 0.05 : 0.07)
        switch gait {
        case .hop: hop(cue, t, dt)
        case .toddle: toddle(cue, t, dt)
        default: strut(cue, t, dt)
        }
        soar()
    }

    // 내려앉고 나서 보이지 않게 된 몸(멀거나 화면 밖이거나 다른 자세로 바뀌었다)의 날개를 접어 둔다. 다시 보일 때 땅에 선 채 날개를 접기 시작하지 않는다.
    func tuck() {
        guard wings != nil, !flap.folded else { return }
        flap = VillageFlap()
        guard let rig = cast.rig, gait == .gull else { soar(tidying: true); return }
        gull = PetGull(rig, clock: birth)
        seagull(VillageCue(), 0)
    }

    // 걷던 자세 위에 나는 자세를 얹는다(PetSceneController.poseAir와 같은 식). 발이 땅에 있을 때는 엉덩이 관절을, 떠 있을 때는 몸 가운데를 축으로 숙이고 든다.
    // 다리와 몸은 weight만큼만 옮겨 가서 내려앉자마자 걸을 수 있고, 날개는 그 뒤에 천천히 접힌다.
    private func soar(tidying: Bool = false) {
        guard wings != nil, tidying || !flap.folded else { return }
        let p = flap.pose, w = Self.ease(flap.weight), up = flap.up, swing = sin(Float(flap.phase)), rising = cos(Float(flap.phase)), reach = Float(p.reach), pitch = Float(p.pitch)
        let axis = (pivots["wingL"]?.y ?? 5) * 0.8, crouch = Float(p.crouch) * leg * 0.3 * (1 - up), sizable = min(1.2, (pivots["head"]?.y ?? 10) / 12)
        // 날개를 내려치면 몸이 조금 솟는다. 날개가 큰 새일수록 크게 출렁인다.
        let heave = sin(Float(flap.phase) - 0.6) * reach * (0.2 + 0.2 * sizable) * (gait == .strut ? 1.8 : gait == .toddle ? 1.75 : 1) * up
        // 돌 때는 나아가는 쪽을 축으로 안쪽으로 기운다.
        let turned = Self.spin(roll, SIMD3(0, 0, 1)) * Self.spin(pitch, SIMD3(1, 0, 0))
        func hinge(_ point: SIMD3<Float>) -> SIMD3<Float> { point - turned.act(point) }
        let foot = hinge(pivots["legBL"].map { SIMD3(0, $0.y, $0.z) } ?? .zero), middle = hinge(SIMD3(0, axis, 0))
        let spot = foot + (middle - foot) * up - SIMD3(0, crouch + heave, 0) + SIMD3(-cast.middle, -cast.sole, -hub)
        body.simdPosition += (spot - body.simdPosition) * w
        body.simdOrientation = simd_slerp(body.simdOrientation, turned, w)
        func blend(_ node: SCNNode, _ angles: SIMD3<Float>) {
            node.simdOrientation = simd_slerp(node.simdOrientation, Self.spin(angles.x, SIMD3(1, 0, 0)) * Self.spin(angles.y, SIMD3(0, 1, 0)) * Self.spin(angles.z, SIMD3(0, 0, 1)), w)
        }
        for (name, side) in [("legBL", Float(-1)), ("legBR", 1)] {
            guard let node = parts[name], let base = pivots[name] else { continue }
            blend(node, SIMD3(Float(p.legs) - pitch, 0, side * 0.12 * up))
            node.simdPosition += (base - node.simdPosition) * w
            node.simdScale += (SIMD3(1, (leg - crouch) / leg, 1) - node.simdScale) * w
        }
        // 꼬리의 너비와 고개의 자리는 걷는 자세가 건드리지 않으므로 여기서 제자리로 돌려놓는다.
        if let tail = parts["tail"] {
            blend(tail, SIMD3(Float(p.tail) + swing * reach * 0.06, 0, 0))
            tail.simdScale = SIMD3(1 + 0.8 * Float(p.fan) * w, 1, 1)
        }
        // 몸이 누워도 고개는 앞을 본다.
        if gait == .toddle { levelHead(SIMD3(gaze.x + bow * 0.5, gaze.y, gaze.z)) } else if let head = parts["head"], let base = pivots["head"] {
            let nod = -pitch * 0.85 + gaze.x
            blend(head, SIMD3(nod, gaze.y, gaze.z - roll * 0.6))
            // 젖힌 몸 위에서 고개를 숙이면 턱이 가슴에 묻힌다. 참새는 그만큼 목을 뺀다.
            if gait == .hop, let chin = cast.pivots["tongue"] {
                let out = pivotShift(max(0, nod), 0, chin[2] - base.z)
                head.simdPosition = base + SIMD3(0, out.x, out.y) * w
            }
        }
        // 날개 끝은 어깨보다 늦게 따라온다. 앞으로 누운 몸을 되돌려 편 날개를 바닥과 나란히 둔다.
        let open = Float(min(1, max(0, p.open))), level = gait == .strut ? -pitch : gait == .toddle ? -pitch * 0.9 * Self.ease((open - 0.2) / 0.5) : 0
        for side in [Float(-1), 1] {
            spread(side, open: open, flap: (Float(p.flap) + reach * swing) * min(1, open / 0.3), bend: (-0.15 - 0.4 * rising) * reach, fold: 0.22 * max(0, rising) * reach, twist: Float(p.twist) + 0.25 * rising * reach, level: level * w)
        }
    }

    // 조금만 펼 때는 몸 옆에 접은 날개(arm)를 들고, 더 펴면 깃이 벌어진 편 날개(wing과 손목에서 꺾이는 tip)로 바꾼다(PetSceneController.layWing과 같은 식).
    private func spread(_ side: Float, open: Float, flap: Float, bend: Float, fold: Float, twist: Float, level: Float) {
        let name = side < 0 ? "L" : "R"
        guard let arm = parts["arm" + name], let base = pivots["arm" + name], let wing = parts["wing" + name], let tip = parts["tip" + name] else { return }
        func turn(_ angle: Float, _ axis: SIMD3<Float>) -> simd_quatf { Self.spin(side * angle, axis) }
        let x = SIMD3<Float>(1, 0, 0), y = SIMD3<Float>(0, 1, 0), z = SIMD3<Float>(0, 0, 1), out = Self.ease((open - 0.2) / 0.25)
        for node in [wing, tip] where node.isHidden != (out == 0) { node.isHidden = out == 0 }
        if arm.isHidden != (out == 1) { arm.isHidden = out == 1 }
        if out > 0 {
            let back = 1 - Self.ease((open - 0.2) / 0.8) + fold
            wing.simdOrientation = Self.spin(level, x) * turn(flap - 1.15 * back, z) * turn(0.35 * back, y) * Self.spin(-twist, x)
            wing.simdScale = SIMD3(repeating: 0.3 + 0.7 * out)
            tip.simdOrientation = turn(bend, z) * turn(1.3 * back, y)
        }
        arm.simdPosition = base - SIMD3(side * 1.6 * out, 0, 0)
        arm.simdScale = SIMD3(repeating: 1 - 0.4 * out)
        if out < 1, open > 0.02 { arm.simdOrientation = turn(flap, z) * turn(-1.1 * open, y) * turn(1.35 * open, z) }
    }

    // 참새. 두 발을 모아 콩콩 뛴다. 빨리 갈수록 멀리 뛰고, 디딘 동안에는 발이 땅에 붙어 뒤로 밀려난다.
    private func hop(_ cue: VillageCue, _ t: Float, _ dt: Float) {
        let cycle = 2 * Float.pi, moving = pace > 0.6
        let rate = 2.6 + min(1.6, pace * 0.07)
        // 하던 뜀은 마저 뛰고 멈춘다.
        if moving { stride += dt * cycle * rate } else if stride > 0 {
            let landing = (stride / cycle).rounded(.up) * cycle
            stride += dt * cycle * rate
            if stride >= landing { stride = 0 }
        }
        let u = (stride / cycle).truncatingRemainder(dividingBy: 1), ground: Float = 0.34, landed = u < ground
        let x = landed ? u / ground : (u - ground) / (1 - ground)
        let on: Float = stride == 0 ? 0 : 1 - aired, arc = landed ? 0 : 4 * x * (1 - x) * on, bend = landed ? sin(x * .pi) * on : 0
        let dip = bend * leg * 0.2, pitch = (landed ? 0.1 - 0.24 * Self.ease(x) : -0.14 + 0.24 * Self.ease(x)) * on + 0.1 * running + bow * 0.55
        let hip = pivotShift(pitch, leg, cast.pivots["legBL"]?[2] ?? 0)
        place(SIMD3(0, arc * (1.4 + min(2, abs(cue.speed) * 0.06)) - dip + hip.x, hip.y), SIMD3(pitch, 0, roll), SIMD3(1, 1 + sin(t * 2.6) * 0.012 * (1 - on), 1))
        // 디딘 동안 몸이 나아간 만큼 발이 뒤로 간다. 떠 있는 동안 다시 앞으로 내민다.
        let reach = min(leg * 0.8, abs(cue.speed) * ground / rate / 2) * on, z = reach * (landed ? 1 - 2 * x : 2 * Self.ease(x) - 1), height = max(0.3, leg - dip)
        for name in ["legBL", "legBR"] {
            turn(name, atan2(-z, height) + arc * 0.5 + aired * 0.3 - pitch)
            parts[name]?.simdScale = SIMD3(1, min(1.3, hypot(z, height) / leg), 1)
        }
        for side in [Float(-1), 1] { wing(side, open: arc * (0.1 + 0.08 * running) + 0.18 * aired) }
        turn("tail", bend * 0.22 - arc * 0.1 + sin(t * 1.7) * 0.05)
        turn("head", -pitch * 0.8 + gaze.x + bow * 0.8, gaze.y, gaze.z)
    }

    // 독수리. 걸을 때는 늘 한 발이 땅에 있고, 달릴 때는 몸을 숙이고 성큼성큼 뛰어 두 발이 다 뜨는 순간이 있다.
    private func strut(_ cue: VillageCue, _ t: Float, _ dt: Float) {
        let cycle = 2 * Float.pi, r = running, g = amount * (1 - aired), still = 1 - amount
        let spread = (leg < 3 ? 0.55 : 0.5) + 0.22 * r, hold = 0.62 - 0.26 * r
        // 달릴 때 다리가 짧으면 발을 몸 밑에서 조금 밀어 걸음을 넓힌다. 제자리에서 돌 때는 보폭을 줄여 종종 딛는다.
        let short = max(0.45, min(1, abs(cue.speed) / max(0.6, pace))), slide = r * (0.5 + leg * 0.18) * short, reach = leg * sin(spread * max(0.45, amount)) * short + slide
        stride += dt * cycle * min(3.8 + 1.4 * cue.sprint, pace * hold / (2 * reach))
        // 왼발로 선 가운데가 mid에서 1/4바퀴 뒤다. 걸을 때는 그때 몸이 가장 높고, 달릴 때는 가장 낮다.
        let u = (stride / cycle).truncatingRemainder(dividingBy: 1), mid = hold / 2 - 0.25, sway = sin(cycle * (u - mid)), both = (1 + cos(2 * cycle * (u - mid))) / 2
        let pitch = (0.17 * r - 0.05 * (1 - r)) * g + bow * 0.5, twist = -0.06 * cos(cycle * u) * g
        let dip = (leg * (1 - cos(spread * 0.8)) * both * (1 - r) + leg * 0.14 * r) * g, rise = (0.3 + leg * 0.15) * both * r * g
        let hip = pivotShift(pitch, leg, cast.pivots["legBL"]?[2] ?? 0)
        place(SIMD3(0, hip.x - dip + rise, hip.y), SIMD3(pitch, twist, 0.045 * sway * (1 - 0.4 * r) * g + roll), SIMD3(1, 1 + sin(t * 1.9) * 0.01 * still, 1))
        for (name, offset) in [("legBL", Float(0)), ("legBR", 0.5)] {
            let v = (u + offset).truncatingRemainder(dividingBy: 1), swing = max(0, (v - hold) / (1 - hold)), along = v < hold ? 1 - 2 * v / hold : 2 * Self.ease(swing) - 1
            let joint = slide * along * g, z = ((reach - slide) * along + (pivots[name]?.x ?? 0) * twist) * g - leg * 0.35 * aired
            let toe = max(0, -z) * 0.3, lift = leg * (0.24 + 0.14 * r) * sin(swing * .pi) * g, height = max(leg * 0.45, leg - dip + rise - max(lift, toe * (v < hold ? 1 : 1 - swing)))
            turn(name, atan2(-z, height) - pitch)
            parts[name]?.simdScale = SIMD3(1, min(1.3, hypot(z, height) / leg), 1)
            if let base = pivots[name] { parts[name]?.simdPosition = base + SIMD3(0, 0, joint) }
        }
        for side in [Float(-1), 1] { wing(side, open: (0.05 + 0.07 * both) * r * g + 0.18 * aired) }
        turn("tail", (0.05 + 0.1 * r) * g, -0.1 * sway * g)
        turn("head", -pitch * 0.9 - 0.05 * g + gaze.x + bow * 0.7, gaze.y - twist, gaze.z - 0.036 * sway * g)
    }

    // 올빼미. 디딘 발을 축으로 몸이 기울어 조금 솟았다가 다음 발로 넘어온다(PetSceneController.poseToddle과 같은 식). 고개는 몸이 기울어도 반듯하다.
    private func toddle(_ cue: VillageCue, _ t: Float, _ dt: Float) {
        let hip = pivots["legBR"] ?? SIMD3(2, 2, 0), wide = abs(hip.x), r = running, g = amount * (1 - aired)
        // 빨리 갈 때는 발을 더 자주 놀리는 대신 크게 딛는다.
        let step = max(0.9 + 0.5 * wide, pace * .pi / (15 + 5 * r)) * max(0.4, min(1, abs(cue.speed) / max(0.6, pace)))
        if pace > 0.6 { stride += dt * .pi / step * pace } else {
            let landing = (stride / .pi - 0.001).rounded(.up) * .pi
            if stride < landing { stride = min(landing, stride + dt * .pi * 3) }
        }
        let s = sin(stride), c = cos(stride), lean = -(0.16 - 0.055 * tallness) * s * g, pitch = (0.05 + 0.09 * r) * g + bow * 0.34
        let foot = pivotShift(bow * 0.34, leg, hip.z)
        place(SIMD3(0, wide * sin(abs(lean)) + abs(s) * 0.5 * r * g + foot.x, foot.y), SIMD3(pitch, -0.12 * c * (1 - 0.3 * r) * g, lean + roll), SIMD3(1, 1 + sin(t * 1.8) * 0.012 * (1 - g), 1))
        // 발은 몸이 기울고 비틀린 만큼 되돌려 바닥에 반듯하게 놓는다.
        let undo = body.simdTransform.inverse, reach = step / 2, shift = body.simdPosition.x
        for (name, offset) in [("legBL", Float(0)), ("legBR", .pi)] {
            guard let node = parts[name], let base = pivots[name] else { continue }
            let p = (stride + offset).truncatingRemainder(dividingBy: 2 * .pi), swings = p < .pi
            let z = swings ? -reach * cos(p) : reach * (1 - 2 * (p - .pi) / .pi), up = swings ? sin(p) * (0.45 + 0.4 * tallness + 0.5 * r) : 0
            var place = simd_float4x4(Self.spin(swings ? 0.2 * sin(2 * p) * g : 0, SIMD3(1, 0, 0)))
            place.columns.3 = SIMD4(base.x + shift, base.y + up * g, base.z + z * g, 1)
            node.simdTransform = undo * place
        }
        for side in [Float(-1), 1] { wing(side, open: (0.07 + 0.08 * max(0, -side * s)) * (1.25 - 0.25 * tallness) * g + 0.03 * r * g + 0.18 * aired) }
        turn("tail", 0, s * 0.16 * g)
        levelHead(SIMD3(gaze.x + bow * 0.5, gaze.y, gaze.z))
    }

    // 머리 관절이 높은 정도(어른이 1). 기우뚱거리는 크기에 곱한다.
    private var tallness: Float { min(1, max(0, ((pivots["head"]?.y ?? 0) - 5.5) / 6.5)) }

    // 몸이 기운 만큼 되돌려 고개를 반듯하게 두고 볼 곳을 본다.
    private func levelHead(_ look: SIMD3<Float>) {
        let still = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        parts["head"]?.simdOrientation = simd_slerp(still, body.simdOrientation.inverse, 0.92) * Self.spin(look.x, SIMD3(1, 0, 0)) * Self.spin(look.y, SIMD3(0, 1, 0)) * Self.spin(look.z, SIMD3(0, 0, 1))
    }

    // 접은 날개를 조금 든다(PetSceneController.layWing이 덜 폈을 때와 같은 식).
    private func wing(_ side: Float, open: Float) {
        let open = min(0.2, max(0, open))
        parts[side < 0 ? "armL" : "armR"]?.simdOrientation = Self.spin(side * -1.1 * open, SIMD3(0, 1, 0)) * Self.spin(side * 1.35 * open, SIMD3(0, 0, 1))
    }

    // 갈매기는 온몸의 자세를 PetGull이 만든다. 걸음이 빨라지면 날아오르기 전에 내닫는 자세(Air.run)로 달리고, 발이 떨어지면 날개를 편다(flap).
    private var sprint = false
    private func seagull(_ cue: VillageCue, _ dt: Float) {
        guard gull != nil, let hip = cast.rig?.hip.y else { return }
        var act = PetGull.Cue(), rate: Float = 1
        act.asleep = cue.asleep
        act.cold = cue.cold
        act.hot = cue.hot
        act.petted = cue.shut && !cue.asleep
        act.look = SIMD3(gaze.x + bow * 0.5, max(-0.9, min(0.9, gaze.y)), gaze.z)
        let speed = abs(cue.speed)
        sprint = wet < 0.5 && !cue.asleep && speed > (sprint ? 19 : 24)
        if wings != nil, !flap.folded, cue.air != nil || !flap.pose.settled {
            // 내려앉은 뒤에는 날개를 접으며 바로 달린다.
            let p = flap.pose
            act.air = PetGull.Air(pitch: Float(p.pitch), legs: Float(p.legs), tail: Float(p.tail), fan: Float(p.fan), open: Float(p.open), flap: Float(p.flap), beat: Float(p.reach), twist: Float(p.twist), crouch: Float(p.crouch),
                                  neck: Float(p.neck), run: cue.air == nil && speed > 0.6 ? 1 : Float(p.run), arch: Float(p.arch), phase: Float(flap.phase), up: flap.up, roll: roll, look: act.look)
        } else if sprint {
            act.air = PetGull.Air(pitch: 0.2, tail: 0.06, open: 0.1, neck: 0.22, run: 1, look: act.look)
            // 그 자세의 발이 땅을 미는 빠르기에 맞춰 박자를 당기거나 늦춘다.
            rate = min(1.5, max(0.7, speed / (hip * 8.9)))
        } else {
            act.walking = speed > 0.6
            act.speed = speed
            act.turning = cue.turning
        }
        guard let pose = gull?.step(act, dt: dt * rate), let rig = gull?.rig else { return }
        let whole = PetGull.place(pose, on: rig) { name, joint in
            guard let node = parts[name] else { return }
            if node.isHidden != joint.hidden { node.isHidden = joint.hidden }
            if joint.position != .zero { node.simdPosition = joint.position }
            node.simdOrientation = joint.rotation
            node.simdScale = joint.scale
        }
        body.simdPosition = whole.position
        body.simdOrientation = whole.rotation
        body.simdScale = SIMD3(pose.puff, 1, pose.puff)
    }

    // MARK: 알

    // 알은 다리가 없어 뒤뚱거리다 콩콩 뛰어 간다.
    private func egg(_ cue: VillageCue, _ now: Double, _ dt: Float) {
        let t = Float(now.truncatingRemainder(dividingBy: 3600)), cycle = 2 * Float.pi
        if abs(cue.speed) > 0.6 { stride += dt * cycle * 2.3 } else if stride > 0 {
            let landing = (stride / cycle).rounded(.up) * cycle
            stride += dt * cycle * 2.3
            if stride >= landing { stride = 0 }
        }
        let u = (stride / cycle).truncatingRemainder(dividingBy: 1), on: Float = stride == 0 ? 0 : 1
        let arc = u < 0.3 ? 0 : 4 * ((u - 0.3) / 0.7) * (1 - (u - 0.3) / 0.7), squash = u < 0.3 ? sin(u / 0.3 * .pi) * on : 0
        // 가만히 있을 때도 가끔 흔들린다.
        let rock = sin(t * (5 + cue.shake * 21)) * (max(0, sin(t * (0.7 + cue.shake)) - 0.72 + cue.shake * 0.4) * 0.5 * (1 - cue.shake) + cue.shake * 0.17) * (1 - on)
        place(SIMD3(0, arc * 3.4 * on, 0), SIMD3((0.14 - 0.28 * u) * on, 0, rock + sin(stride * 0.5) * 0.12 * on + roll), SIMD3(1 + squash * 0.07, 1 - squash * 0.12, 1 + squash * 0.07))
    }
}
