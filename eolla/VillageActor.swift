import Foundation
import SceneKit
import simd

// 마을을 돌아다니는 한 마리(docs/feature-village.md). 땅과 물에서 움직이고, 몸(VillageBody)에 자세를 넘긴다. 새도 마을에서는 날지 않는다.
// 주인공은 키보드가(drive), 나머지는 제 마음(VillageMind)이 움직인다. 모두 그리는 스레드에서만 쓴다.
nonisolated final class VillageActor: @unchecked Sendable {
    typealias V2 = SIMD2<Float>
    typealias V3 = SIMD3<Float>

    // 사는 곳. 새 종족은 걸음새를 보고 저절로 정해진다.
    enum Habit: Sendable { case land, sea }
    enum Stance: String, Sendable, Codable { case stand, sit, sleep }

    var folk: VillageFolk
    let gait: VillageBody.Gait
    let pace: VillagePace
    let habit: Habit
    // 몸의 크기(VillageSize). 아래의 길이는 모두 이만큼 키우거나 줄인 것이고, 몸(VillageBody)만 모델의 길이로 움직인다.
    let scale: Float
    // 선 몸의 키와 앞뒤 길이의 반, 너비의 반, 가운데에서 코끝까지, 물에 잠기는 깊이.
    let height: Float
    let reach: Float
    let girth: Float
    let snout: Float
    let draught: Float

    // 발밑을 원점으로 하는 노드, 바닥의 둥근 그늘, 이름표.
    let node = SCNNode()
    let blob: SCNNode
    let tag: VillageTag
    private var bodies: [Stance: VillageBody] = [:]
    private let far = SCNNode()
    private(set) var stance = Stance.stand
    // 이 자세의 몸이 아직 없을 때 부른다.
    var wants: ((Stance) -> Void)?

    // 자리와 방향. 방향 0은 남쪽(+z)이고 양수면 동쪽으로 돈다.
    var at = V3.zero
    var yaw: Float = 0
    // 앞으로 가는 빠르기(초당 칸)와 도는 빠르기(초당 라디안). 둘 다 용수철을 따라 바뀌어 출발과 도착, 돌기 시작과 끝이 모두 부드럽다.
    private(set) var speed: Float = 0
    private(set) var spun: Float = 0
    private var push: Float = 0
    // 이번 프레임에 어디로 돌지 정했는지. 정하지 않았으면 돌던 몸이 저절로 잦아든다.
    private var steered = false
    // 뛰거나 떨어지는 빠르기. 0이면 발이 땅에 있다.
    private var fall: Float = 0
    // 스페이스로 뛰어올라 아직 땅이나 물에 닿지 않았는지(leap)와, 뛴 자리의 높이, 거기서 올라온 높이. 카메라는 hop을 덜 따라가서 뛸 때마다 화면이 출렁이지 않는다(VillageWorld.chase).
    private(set) var aloft = false
    private var sill: Float = 0
    private(set) var hop: Float = 0
    // Shift를 누르고 달리는 정도(0에서 1). 발을 더 재게 놀린다.
    private var sprint: Float = 0
    private var slope: Float = 0
    private(set) var wet: Float = 0
    private(set) var bank: Float = 0
    // 출발하고 멈출 때 앞뒤로 쏠리는 몸, 돌기 전에 먼저 그쪽을 보는 고개.
    private var surge: Float = 0
    private var surgeSpeed: Float = 0
    private var lead: Float = 0
    private var leadGoal: Float = 0
    // 지난 프레임의 자리와 그동안 실제로 움직인 빠르기. 발은 이것을 보고 딛는다. 벽에 막히거나 이웃에게 밀려도 발이 미끄러지지 않는다.
    private var was = V2.zero
    private var drift = V2.zero
    // 막힌 것을 어느 쪽으로 돌아가고 있는지와 그 뒤로 지난 시간. 왔다 갔다 하지 않게 잠깐 기억한다. 0이면 막힌 것이 없다.
    private var veer: Float = 0
    private var veerAge: Float = 0
    // 벽에서 옆으로 비켜서는 빠르기.
    private var aside: Float = 0
    // 돌아갈 길도 찾지 못했다.
    private var boxed = false
    // 가려는 쪽에서 비켜 가고 있는 각도.
    private var bend: Float = 0

    // 표정과 고갯짓. 마음과 세상이 정한다.
    var gaze: V3?
    var glance = V3.zero
    var happyUntil: Double = 0
    var shut = false
    var bow: Float = 0
    var shake: Float = 0
    var cold = false
    var hot = false
    // 말을 걸어온 이웃(VillageMind.meet)과, 걸어가고 있는 곳. 다른 펫은 이곳을 피해 갈 곳을 고른다(VillageMind.roam).
    weak var called: VillageActor?
    var bound: V2?
    // 눌렀다 펴지는 몸(자세 바꾸기, 뛰어내리기)과 새로 나타나는 몸.
    private var squash: Float = 0
    private var squashSpeed: Float = 0
    private(set) var grown: Float = 1
    private var shiver: Float = 0
    private static let shiverTime: Float = 0.85
    // 분수 위에서 뛰어내리는 중(새 알). age가 0보다 작으면 뛰기를 기다린다.
    private var dive: (from: V3, to: V3, age: Float)?
    private static let diveTime: Float = 0.62

    init(_ folk: VillageFolk, cast: VillageCast, blob: SCNGeometry, tag: VillageTag) {
        self.folk = folk
        self.tag = tag
        let body = VillageBody(cast, clock: Double(folk.id.uuid.15 % 40))
        // 다 같이 숨쉬지 않게 저마다 다른 때에서 시작한다.
        pulse = Double(folk.id.uuid.13 % 60)
        gait = body.gait
        let scale = VillageSize.scale(folk)
        self.scale = scale
        pace = VillagePace(body.gait, kind: folk.family, stage: folk.stage, scale: scale)
        habit = body.gait == .crawl || body.gait == .paddle ? .sea : .land
        height = cast.height * scale
        reach = cast.reach * scale
        girth = cast.girth * scale
        snout = (cast.front - body.hub) * scale
        let sunk: Float = switch body.gait {
        case .crawl, .paddle: cast.back * 0.56
        case .hop, .strut, .gull, .toddle: max(1.4, (cast.pivots["legBL"]?[1] ?? 2) + cast.back * 0.12)
        default: cast.back * 0.66
        }
        draught = sunk * scale
        self.blob = SCNNode(geometry: blob)
        self.blob.castsShadow = false
        self.blob.renderingOrder = 4
        far.isHidden = true
        far.categoryBitMask = VillageStudio.mask
        node.addChildNode(far)
        bodies[.stand] = body
        node.addChildNode(body.root)
    }

    // MARK: 몸

    func has(_ stance: Stance) -> Bool { bodies[stance] != nil }
    func crack(_ count: Int) { bodies[.stand]?.crack(count) }
    func part(_ name: String, _ stance: Stance) -> SCNNode? { bodies[stance]?.part(name) }

    // 다 구운 자세의 몸을 받는다.
    func give(_ cast: VillageCast, for stance: Stance) {
        guard bodies[stance] == nil else { return }
        // 앉거나 누워도 앞발이 있던 자리에 그대로 있게 선 몸의 가운데를 같이 쓴다.
        let body = VillageBody(cast, clock: Double(folk.id.uuid.15 % 40), hub: bodies[.stand]?.hub)
        body.root.isHidden = self.stance != stance
        bodies[stance] = body
        node.addChildNode(body.root)
    }

    // 자세를 바꾼다. 몸이 아직 없으면 불러 달라고 하고 지금 자세를 이어 간다. quietly면 출렁이지 않는다.
    @discardableResult
    func turn(to next: Stance, quietly: Bool = false) -> Bool {
        guard next != stance else { return true }
        guard bodies[next] != nil else { wants?(next); return false }
        bodies[stance]?.root.isHidden = true
        stance = next
        bodies[next]?.root.isHidden = false
        if !quietly { squash = max(squash, 0.16) }
        return true
    }

    func appear() { grown = 0 }
    // 물에서 나와 몸을 부르르 턴다.
    func shakeOff() { shiver = Self.shiverTime }
    var shivering: Bool { shiver > 0 }
    func press(_ amount: Float) { squash = max(squash, amount) }
    // 제자리에서 폴짝 뛴다.
    func bounce(_ strength: Float = 1) {
        guard wet < 0.5, fall == 0 else { return }
        fall = 62 * strength * sqrt(trim)
    }

    // 정한 자리로 마저 미끄러져 들어간다. 다 왔으면 true다.
    func slip(to spot: V2, dt: Float) -> Bool {
        let gap = spot - V2(at.x, at.z), far = simd_length(gap), step = min(far, min(46, max(3, far * 5)) * dt)
        guard far > 0.01 else { return true }
        at.x += gap.x / far * step
        at.z += gap.y / far * step
        return far - step < 0.3
    }

    // 앞이나 위로 뛴다(사용자 요청, 2026-12-29). 몸이 클수록 높이 뛰고, 작은 펫도 제 키보다 높이 뛰어 낮은 턱과 벤치에 오른다. 종마다 다른 배율은 VillagePace에 있다. room은 머리 위로 트인 높이다. 발이 땅에 있거나 물에 떠 있을 때만 뛴다.
    func leap(room: Float = .infinity) -> Bool {
        guard !aloft, !diving, grown >= 1, stance == .stand, wet > 0.5 || fall == 0 else { return false }
        // 물에서는 누구나 분수의 턱을 넘을 만큼은 솟는다.
        let high = min(room, wet > 0.5 ? max(7, (5.4 + 0.52 * height) * pace.breach) : (5.4 + 0.52 * height) * pace.leap)
        guard high > 1 else { return false }
        (aloft, sill, fall) = (true, at.y, sqrt(2 * Self.pull * high))
        // 뛰는 순간 몸이 위로 늘어난다.
        squash = min(squash, -0.1)
        return true
    }
    // 떨어지는 빠르기가 늘어나는 정도(초당 칸).
    private static let pull: Float = 310

    // 직접 움직이던 펫이 의자나 분수에 올라선 채 이웃이 되면 가까운 빈자리로 뛰어내린다. 길은 땅에서만 찾는다(VillagePaths).
    func alight(_ grid: VillageGrid) {
        guard !diving, !aloft, grid.solid(at.x, at.z), at.y >= grid.top(at.x, at.z) - 1 else { return }
        let here = at
        guard let spot = Self.opening(at.x, at.z, grid, under: at.y + 5) ?? Self.opening(at.x, at.z, grid) else { return }
        at = V3(spot.x, max(grid.floor(spot.x, spot.y), (grid.water(spot.x, spot.y) ?? -99) - draught), spot.y)
        (speed, push, fall) = (0, 0, 0)
        yaw = simd_length(spot - V2(here.x, here.z)) > 0.5 ? atan2(spot.x - here.x, spot.y - here.z) : yaw
        dive(from: here, after: 0.5)
    }

    // 높은 곳(from)에서 지금 선 자리로 뛰어내린다. wait초 뒤에 뛰고, 닿을 때까지 다른 걸음은 받지 않는다.
    func dive(from: V3, after wait: Float) {
        dive = (from, at, -wait)
        at = from
        was = V2(from.x, from.z)
    }
    var diving: Bool { dive != nil }
    private func fly(_ dt: Float) {
        guard var now = dive else { return }
        // 뛰기 바로 전에 한 번 움츠린다.
        if now.age < -0.13, now.age + dt >= -0.13 { squash = 0.2 }
        now.age += dt
        let t = min(1, max(0, now.age / Self.diveTime))
        at = now.from + (now.to - now.from) * t + V3(0, 52 * t * (1 - t), 0)
        dive = t < 1 ? now : nil
        if t >= 1 { squash = 0.26 }
    }

    var still: Bool { speed < 0.6 }
    // 걷기, 돌기, 뛰기, 출렁임이 모두 끝나 가만히 있는지. 움직임을 줄였을 때 이 뒤에야 몸을 멈춘다.
    var resting: Bool {
        guard speed == 0, fall == 0, grown >= 1, shiver <= 0, dive == nil else { return false }
        return abs(spun) < 0.02 && simd_length(drift) < 0.5 && abs(squash) < 0.002 && abs(squashSpeed) < 0.05 && abs(surge) < 0.002 && abs(surgeSpeed) < 0.02
    }
    // 몸의 시계와, 움직임을 줄였을 때 다 멈춘 뒤로 흐른 시간. hushed면 몸도 멈췄다.
    private var pulse: Double
    private var quiet: Float = 0
    var hushed: Bool { quiet > 1.6 }
    var forward: V2 { V2(sin(yaw), cos(yaw)) }
    // 주인공을 가려서 비워 두는지(VillageWorld.unveil)와, 그래서 옅어진 정도(1이면 다 보이고 0이면 없다). 이름표는 그대로 둔다.
    var away = false
    private(set) var veil: Float = 1
    // 비탈을 걷거나 돌 때 몸을 기울이지 않고 곧게 두는 몸. 두 발로 선 새와 알이다.
    private var level: Bool { gait.bird || gait == .egg }
    // 지금 자세의 머리 끝. 이름표와 하트가 뜨는 높이다.
    var crown: Float { (bodies[stance].map { $0.cast.height * scale } ?? height) * max(0.3, grown) }
    // 단체 사진을 찍으려고 제자리에 섰는지와, 그 자리로 가다 길이 막혀 다른 펫 사이로 지나가는지(VillageMind.pose).
    var posed = false
    var ghost = false
    // 밀려도 거의 움직이지 않는지. 앉거나 자는 펫과 알, 사진을 찍으려고 선 펫이다.
    var planted: Bool { stance != .stand || gait == .egg || posed }
    var weight: Float { reach * girth * height }
    // 서로 닿지 않게 비워 둘 둘레. 물범과 바다거북은 길이보다 너비가 크다.
    var bulk: Float { max(reach, girth) }
    // 하트, 먼지, 물방울, 이름표의 틈처럼 몸을 따라 커지고 작아지는 것의 배율. 중형견이 1쯤이다.
    var trim: Float { min(1.3, max(0.3, height / 19)) }
    // 얼굴이 있는 높이.
    var eyes: V3 { V3(at.x + sin(yaw) * snout * 0.6, at.y + height * (stance == .sleep ? 0.4 : 0.74), at.z + cos(yaw) * snout * 0.6) }

    static func wrap(_ angle: Float) -> Float { angle - (angle / (2 * .pi)).rounded() * 2 * .pi }
    static func approach(_ value: Float, _ goal: Float, _ dt: Float, _ tau: Float) -> Float { value + (goal - value) * (1 - exp(-dt / tau)) }
    static func ease(_ x: Float) -> Float { let u = min(1, max(0, x)); return u * u * (3 - 2 * u) }
    // 천천히 떠나 천천히 닿는 따라가기(지나치지 않는 용수철). pace는 지금 바뀌는 빠르기이고 time은 따라잡는 데 걸리는 시간이다. 한 프레임이 길어도 튀지 않는다.
    static func chase(_ value: Float, _ goal: Float, _ pace: inout Float, _ time: Float, _ dt: Float, limit: Float = .infinity) -> Float {
        guard dt > 0 else { return value }
        let w = 2 / max(0.001, time), x = w * dt, fade = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
        let gap = min(limit * time, max(-limit * time, value - goal)), push = (pace + w * gap) * dt
        pace = (pace - w * push) * fade
        return value - gap + (gap + push) * fade
    }

    // MARK: 땅과 물

    // goal 쪽으로 몸을 돌린다. 도는 빠르기가 이어져 있어 갑자기 돌거나 멈추지 않는다.
    private func steer(_ goal: Float, _ dt: Float, time: Float, limit: Float) {
        yaw = Self.wrap(yaw + Self.chase(0, Self.wrap(goal - yaw), &spun, time, dt, limit: limit))
        steered = true
    }

    // way는 가려는 쪽(길이 0에서 1), goal은 땅에서의 빠르기, swim은 물에서의 빠르기다. quick이면 바로바로 돌아선다(키보드).
    func move(_ way: V2, _ goal: Float, swim: Float, dt: Float, grid: VillageGrid, quick: Bool) {
        if diving { fly(dt); return }
        let want = simd_length(way), moving = want > 0.05, heavy = 1 + 0.7 * wet
        var aim: Float = 0, course = forward
        leadGoal = 0
        if moving {
            let dir = weave(way / want, dt, grid), heading = atan2(dir.x, dir.y), off = Self.wrap(heading - yaw)
            steer(heading, dt, time: (quick ? 0.13 : 0.32) * heavy, limit: quick ? 8.5 : 3.2)
            // 많이 돌아서야 하면 걸음을 늦추고 몸부터 돌린다.
            aim = (goal + (swim - goal) * wet) * min(1, want) * Self.ease((cos(off) + 0.5) / 1.4)
            leadGoal = min(0.55, max(-0.55, off * 0.6))
            // 몸이 향한 쪽으로 간다. 키보드는 가려는 쪽으로 조금 당겨 바로 따라오게 한다.
            course = forward
            if quick { course = simd_normalize(course * 0.75 + dir * 0.25) }
        } else if steered {
            steered = false
        } else {
            yaw = Self.wrap(yaw + spun * dt)
            spun = Self.approach(spun, 0, dt, 0.07)
        }
        speed = max(0, Self.chase(speed, aim, &push, (moving ? (quick ? 0.17 : 0.4) : (quick ? 0.15 : 0.26)) * heavy, dt))
        if aim == 0, speed < 0.3 { (speed, push) = (0, 0) }
        if speed > 0 { slide(course * speed * dt, grid, dt) }
        escape(dt, grid)
        backOff(dt, grid)
        if quick { shoulder(dt, grid) } else { aside = 0 }
        settle(dt, grid)
        // 네발은 달리며 돌면 안쪽으로 기운다. 물에서는 더 크게 기운다. 두 발로 선 새는 제 걸음대로만 기우뚱거린다.
        let turning = min(0.2, max(-0.2, -spun * speed / 560)) * (1 - wet) + min(0.34, max(-0.34, -spun * 0.13)) * wet
        bank = Self.approach(bank, level ? 0 : turning, dt, 0.11)
    }

    // 제자리에서 돌아선다.
    func face(_ goal: Float, dt: Float, rate: Float = 3.4, quick: Bool = false) { steer(goal, dt, time: quick ? 0.14 : 0.34, limit: rate) }

    // 움직이기 전에 그쪽을 먼저 본다.
    func peek(_ heading: Float) { leadGoal = min(0.8, max(-0.8, Self.wrap(heading - yaw) * 0.8)) }

    // 몸이 닿는지 보는 다섯 자리. 가운데도 봐야 가로등처럼 한 칸짜리 것이 네 자리 사이로 들어오지 않는다.
    private static let probes = [V2.zero, V2(3.6, 0), V2(-3.6, 0), V2(0, 3.6), V2(0, -3.6)]
    private func blocked(_ x: Float, _ z: Float, _ grid: VillageGrid, from foot: Float? = nil) -> Bool {
        let foot = foot ?? at.y
        if grid.solid(x, z) { return foot < grid.top(x, z) - 1 }
        return grid.floor(x, z) - foot > 8.7
    }
    // 발을 딛는 높이. 언덕에서 통나무나 울타리 위로 내려섰으면 그 속으로 빠지지 않고 윗면을 딛는다.
    private func footing(_ x: Float, _ z: Float, _ grid: VillageGrid) -> Float {
        grid.solid(x, z) && at.y >= grid.top(x, z) - 1 ? grid.top(x, z) : grid.floor(x, z)
    }
    // 가장 가까운 빈자리. under를 주면 그보다 높은 것(나무줄기, 벽) 너머는 고르지 않는다.
    private static func opening(_ x: Float, _ z: Float, _ grid: VillageGrid, under: Float = .infinity) -> V2? {
        var best: (spot: V2, far: Float)?
        for i in -16...16 {
            for k in -16...16 {
                let spot = V2(VillageTerrain.middle(VillageTerrain.post(x) + i), VillageTerrain.middle(VillageTerrain.post(z) + k)), far = simd_length(spot - V2(x, z)), floor = grid.floor(spot.x, spot.y)
                guard far < best?.far ?? .infinity, simd_length(spot) < 350 else { continue }
                guard probes.allSatisfy({ !grid.solid(spot.x + $0.x, spot.y + $0.y) && abs(grid.floor(spot.x + $0.x, spot.y + $0.y) - floor) < 8.7 }) else { continue }
                if under < .infinity, stride(from: Float(0), to: far, by: 1).contains(where: { let p = V2(x, z) + (spot - V2(x, z)) * ($0 / far); return grid.solid(p.x, p.y) && grid.top(p.x, p.y) > under }) { continue }
                best = (spot, far)
            }
        }
        return best?.spot
    }
    // 어쩌다 막힌 칸 속에 있으면 가장 가까운 빈자리로 미끄러져 나온다.
    private func escape(_ dt: Float, _ grid: VillageGrid) {
        guard !posed, grid.solid(at.x, at.z), blocked(at.x, at.z, grid), let spot = Self.opening(at.x, at.z, grid) else { return }
        let gap = spot - V2(at.x, at.z), step = gap * min(1, 36 * dt / max(0.01, simd_length(gap)))
        at.x += step.x
        at.z += step.y
    }
    private func free(_ x: Float, _ z: Float, _ grid: VillageGrid) -> Bool {
        // 막힌 자리에 이미 걸쳐 있으면 빠져나갈 수 있게 한다.
        for probe in Self.probes where blocked(x + probe.x, z + probe.y, grid) && !blocked(at.x + probe.x, at.z + probe.y, grid) { return false }
        // 앞으로 갈 때 머리가 벽 속으로 들어가지 않게 한다. 돌아서다 이미 닿았으면 더 파고들지 않고 옆이나 뒤로만 간다. 물러나는 것은 늘 된다(가는 기둥 너머로 코가 넘어가 있을 때도).
        let tip = forward * max(0, snout - 1), shift = V2(x - at.x, z - at.z), along = simd_dot(shift, forward), length = simd_length(shift)
        // 뛰는 동안에는 벤치의 등받이처럼 머리보다 낮은 것 위로 고개가 넘어간다.
        guard grid.solid(x + tip.x, z + tip.y), aloft ? at.y + height < grid.hurdle(x + tip.x, z + tip.y) - 1 : at.y < grid.top(x + tip.x, z + tip.y) - 1, !grid.solid(at.x, at.z) else { return true }
        return along < length * -0.5 || grid.solid(at.x + tip.x, at.z + tip.y) && along <= length * 0.5
    }

    // 모서리에 살짝 걸렸을 때, 옆으로 비켜서면 앞이 트이는 거리와 쪽. 다섯 칸 안에 없으면 nil이다.
    private func gap(_ way: V2, _ grid: VillageGrid) -> V2? {
        let side = V2(way.y, -way.x), here = V2(at.x, at.z)
        func clear(_ spot: V2) -> Bool { free(spot.x, spot.y, grid) }
        // 두 물건 사이의 두 칸짜리 틈은 몸이 꼭 맞게 들어가는 자리가 좁아 반 칸씩 본다.
        for step in 1...10 {
            for aside in [side, -side] {
                let off = Float(step) / 2
                if clear(here + aside * off), clear(here + aside * off / 2), stride(from: Float(1), through: 13, by: 2).allSatisfy({ clear(here + aside * off + way * $0) }) { return aside * off }
            }
        }
        return nil
    }

    // 갈 쪽을 보고 섰는데 어깨 하나만 모서리에 걸려 있으면, 걸린 쪽의 반대로 비켜설 만큼. 벽에 마주 선 것이면 nil이다.
    private func snag(_ shift: V2, _ grid: VillageGrid) -> V2? {
        let way = simd_normalize(shift)
        var aside = V2.zero
        for probe in Self.probes where blocked(at.x + shift.x + probe.x, at.z + shift.y + probe.y, grid) && !blocked(at.x + probe.x, at.z + probe.y, grid) { aside -= probe }
        aside -= way * simd_dot(aside, way)
        guard simd_length(aside) > 2, free(at.x + aside.x * 0.2, at.z + aside.y * 0.2, grid) else { return nil }
        return aside
    }

    // 먼바다로 나갈수록 물살이 세져 천천히 멈춘다. 벽에 부딪친 것처럼 뚝 서지 않는다. 등대섬(VillageIslet) 너머까지 헤엄쳐 갈 수 있다(사용자 의견, 2026-12-29).
    static let offing: ClosedRange<Float> = 790...870
    private func ebb(_ shift: V2) -> V2 {
        let here = V2(at.x, at.z), out = simd_length(here), away = simd_dot(shift, here) / max(1, out)
        guard out > Self.offing.lowerBound, away > 0 else { return shift }
        return shift - here / out * away * Self.ease((out - Self.offing.lowerBound) / (Self.offing.upperBound - Self.offing.lowerBound))
    }

    // 막히면 벽을 따라 미끄러진다. 모서리에 걸렸으면 걸음을 늦추고 비켜서며 지나가고, 거의 나아가지 못했으면 멈춰 선다.
    private func slide(_ shift: V2, _ grid: VillageGrid, _ dt: Float) {
        let shift = ebb(shift)
        let step = [shift, V2(shift.x, 0), V2(0, shift.y)].first { free(at.x + $0.x, at.z + $0.y, grid) } ?? .zero
        at.x += step.x
        at.z += step.y
        // 뛰어오르는 동안에는 발이 턱을 넘는 순간 바로 나아가게 빠르기를 지킨다.
        if simd_length(step) < simd_length(shift) * 0.3, !aloft {
            if let aside = (boxed ? gap(simd_normalize(shift), grid) : nil) ?? snag(shift, grid) {
                let part = min(1, 18 * dt / simd_length(aside))
                at.x += aside.x * part
                at.z += aside.y * part
                speed = min(speed, 18)
                return
            }
            speed *= 0.5
            push = min(0, push)
        }
    }

    // 가려는 쪽에서 비켜 가는 만큼을 부드럽게 바꾼다. 막혔다 트였다 하는 자리에서도 고개를 떨지 않고 비스듬히 스쳐 지나간다.
    private func weave(_ dir: V2, _ dt: Float, _ grid: VillageGrid) -> V2 {
        let way = detour(dir, dt, grid)
        bend = Self.approach(bend, Self.wrap(atan2(way.x, way.y) - atan2(dir.x, dir.y)), dt, 0.06)
        if abs(bend) < 0.01, way == dir { bend = 0 }
        return V2(dir.x * cos(bend) + dir.y * sin(bend), dir.y * cos(bend) - dir.x * sin(bend))
    }

    // 앞이 막혔을 때 갈 쪽. 조금 비켜 가면 다시 앞이 트이는 분수나 나무는 둥글게 돌아가고, 넓은 벽을 비스듬히 만나면 벽을 따라간다. 넓은 벽 앞에서는 그대로 멈춘다.
    private func detour(_ dir: V2, _ dt: Float, _ grid: VillageGrid) -> V2 {
        // 뛰어올랐으면 돌아가지 않고 그대로 넘는다.
        if aloft { (veer, boxed) = (0, false); return dir }
        let here = V2(at.x, at.z), nose = max(5, snout + 1.5) + speed * 0.08
        // 뛰어올라 선 벤치나 분수에서는 비켜 가느라 떨어지지 않는다. 벽을 마주 보고 키를 누르고 있어도 그 위에 서 있다.
        let ledge = grid.solid(at.x, at.z) && at.y >= grid.top(at.x, at.z) - 1 ? at.y - 2 : -.infinity
        // 비탈은 막힌 것이 아니다. 한 걸음씩 올라가며 그 자리에서 다음 걸음을 본다.
        func clear(_ from: V2, _ way: V2, _ length: Float) -> Bool {
            var foot = from == here ? at.y : footing(from.x, from.y, grid)
            for step in stride(from: Float(3), through: length, by: 3) {
                let p = from + way * step
                if way != dir, footing(p.x, p.y, grid) < ledge { return false }
                for probe in Self.probes where blocked(p.x + probe.x, p.y + probe.y, grid, from: foot) { return false }
                foot = max(foot, footing(p.x, p.y, grid))
            }
            return true
        }
        veerAge += dt
        guard !clear(here, dir, nose) else {
            if veerAge > 0.5 { veer = 0 }
            boxed = false
            return dir
        }
        func turn(_ angle: Float, _ sign: Float) -> V2? {
            let way = V2(dir.x * cos(angle) + dir.y * sin(angle) * sign, dir.y * cos(angle) - dir.x * sin(angle) * sign)
            return [8, 14, 20].contains { clear(here, way, $0) && clear(here + way * $0, dir, nose) } ? way : nil
        }
        // 한번 고른 쪽을 지킨다. 덜 도는 쪽으로 그때그때 바꾸면 고개를 좌우로 떨며 제자리에 선다.
        for sign in veer == 0 ? [0] : [veer, -veer] {
            for angle in [0.4, 0.8, 1.2, 1.57] as [Float] {
                for side in sign == 0 ? [1, -1] : [sign] {
                    guard let way = turn(angle, side) else { continue }
                    (veer, veerAge, boxed) = (side, 0, false)
                    return way
                }
            }
        }
        boxed = true
        // 땅의 칸이 네모라 벽은 늘 동서나 남북으로 서 있다.
        for (axis, part) in [(V2(dir.x < 0 ? -1 : 1, 0), abs(dir.x)), (V2(0, dir.y < 0 ? -1 : 1), abs(dir.y))] where part > 0.35 && clear(here, axis, nose) { return axis }
        return dir
    }

    // 돌아서다가 머리가 벽에 파묻히면 한 걸음 물러선다.
    private func backOff(_ dt: Float, _ grid: VillageGrid) {
        guard snout > 5 else { return }
        let tip = V2(at.x, at.z) + forward * (snout - 2)
        guard grid.solid(tip.x, tip.y), at.y < grid.top(tip.x, tip.y) - 1, !grid.solid(at.x, at.z) else { return }
        nudge(-forward * 24 * dt, grid)
    }

    // 덩치 큰 몸이 벽을 스치면 옆구리가 파묻히지 않게 반대쪽으로 비켜선다. 양쪽이 다 막힌 좁은 데서는 그대로 지나간다.
    // 직접 움직이는 펫만 한다. 이웃은 길을 넓게 고르고(VillagePaths.route), 밀리면 가려던 마디에 닿지 못해 맴돈다.
    private func shoulder(_ dt: Float, _ grid: VillageGrid) {
        // 벤치 위에서는 비켜서다 떨어지므로 그대로 있는다.
        guard girth > 7, wet < 0.5, !grid.solid(at.x, at.z) else { return }
        let side = V2(forward.y, -forward.x), middle = V2(at.x, at.z) + forward * (snout - reach)
        func touches(_ sign: Float) -> Bool {
            [Float(-0.45), 0, 0.45].contains { along in
                let p = middle + side * (girth * 0.8 * sign) + forward * (reach * along)
                return blocked(p.x, p.y, grid)
            }
        }
        let right = touches(1), left = touches(-1)
        aside = Self.approach(aside, right == left ? 0 : right ? -22 : 22, dt, 0.12)
        if abs(aside) > 0.5 { nudge(side * aside * dt, grid) }
    }

    // 벽에서 밀려난다.
    private func nudge(_ shift: V2, _ grid: VillageGrid) {
        guard free(at.x + shift.x, at.z + shift.y, grid) else { return }
        at.x += shift.x
        at.z += shift.y
    }

    // 다른 펫에게 밀려난다. 밀려난 만큼을 돌려준다. 막혔으면 벽을 따라 밀려나거나 그대로 있다.
    @discardableResult
    func budge(_ shift: V2, _ grid: VillageGrid) -> V2 {
        guard !diving, let step = [shift, V2(shift.x, 0), V2(0, shift.y)].first(where: { free(at.x + $0.x, at.z + $0.y, grid) }) else { return .zero }
        at.x += step.x
        at.z += step.y
        return step
    }
    // 걷다가 다른 펫(way 쪽)에 막히면 옆으로 비켜 돌아간다. 가까운 쪽이 막혔으면 반대쪽으로 간다.
    func pass(_ other: VillageActor, _ way: V2, _ dt: Float, _ grid: VillageGrid) {
        guard speed > 1, simd_dot(way, forward) > 0.3 else { return }
        let far = V2(other.at.x - at.x, other.at.z - at.z), across = V2(forward.y, -forward.x)
        // 몸의 가운데에서 보아 상대가 있는 쪽의 반대다. 코끝에서 재면 비켜서자마자 쪽이 바뀌어 제자리에서 떤다.
        let step = V2(way.y, -way.x) * (simd_dot(far, across) > 0 ? -1 : 1) * max(16, speed * 0.6) * dt
        if simd_length_squared(budge(step, grid)) < simd_length_squared(step) * 0.2 { budge(-step, grid) }
    }
    // 앞이 다른 펫에게 막히면 그만큼 느려진다.
    func brake(_ shift: V2, _ dt: Float) { speed = max(0, speed + min(0, simd_dot(shift, forward)) / dt * 0.5) }

    // 다른 펫과 부딪치는 몸. 앞뒤로 긴 알약 모양이다. 앉거나 누워 있어도 같다.
    private var spine: (back: V2, front: V2) {
        let here = V2(at.x, at.z)
        return (here - forward * max(0, 2 * reach - snout - girth), here + forward * max(0, snout - girth))
    }
    // 두 몸이 가장 가까운 데의 사이(이쪽에서 저쪽으로)와 겹친 깊이. 닿지 않았으면 nil이다. 하나가 다른 하나의 머리 위로 뛰어넘는 동안에도 닿지 않는다.
    func bumps(_ other: VillageActor) -> (way: V2, deep: Float)? {
        let far = V2(other.at.x - at.x, other.at.z - at.z), room = (girth + other.girth) * 0.92
        guard !ghost, !other.ghost, simd_length_squared(far) < pow(2 * (reach + other.reach) + room, 2), at.y < other.at.y + other.height * 0.7, other.at.y < at.y + height * 0.7 else { return nil }
        let a = spine, b = other.spine
        // 한 점에서 가장 가까운 선분 위의 자리.
        func near(_ p: V2, _ line: (back: V2, front: V2)) -> V2 {
            let along = line.front - line.back, long = simd_length_squared(along)
            return long < 0.01 ? line.back : line.back + along * min(1, max(0, simd_dot(p - line.back, along) / long))
        }
        var gap = near(a.back, b) - a.back
        for next in [near(a.front, b) - a.front, b.back - near(b.back, a), b.front - near(b.front, a)] where simd_length_squared(next) < simd_length_squared(gap) { gap = next }
        let long = simd_length(gap)
        guard long < room else { return nil }
        // 몸이 엇갈려 겹쳤으면 가운데에서 가운데로 민다.
        let away = simd_length(far)
        return (long > 0.5 ? gap / long : away > 0.01 ? far / away : V2(1, 0), room - long)
    }

    // 발밑의 높이와 물에 뜬 정도를 맞춘다. 낮은 턱은 걸어 오르내리고, 높은 턱은 뛰어오르고, 끝에서는 떨어진다.
    private func settle(_ dt: Float, _ grid: VillageGrid) {
        guard dt > 0 else { return }
        let here = footing(at.x, at.z, grid), nose = forward * reach * 0.6
        var support = here, lean: Float = 0, deep: Float = 0
        // 걸어가는 앞의 턱. 서 있을 때는 이미 걸친 턱만 딛는다.
        // 의자나 분수의 턱처럼 뛰어오른 물건은 앞발만 닿아도 딛고 올라선다. 몸까지 올라서지 못하고 멈추면 허공에 떠 있지 않게 도로 내려온다.
        let p = V2(at.x, at.z) + nose, perch = grid.solid(p.x, p.y), front = perch ? grid.top(p.x, p.y) : grid.floor(p.x, p.y)
        let climbs = !perch || aloft || speed > 2 && free(at.x + forward.x, at.z + forward.y, grid)
        if climbs, front > support, front - at.y <= (perch ? 1 : speed > 2 ? 8.7 : 0.6) { support = front }
        var goal = support
        if let water = grid.water(at.x, at.z), water - here > draught {
            goal = water - draught
            deep = 1
        } else if !level, !grid.solid(at.x, at.z) {
            // 몸길이를 따라 다섯 곳의 높이를 보고 그 가운데에 몸을 둔다. 블록의 턱을 비탈처럼 오르내린다.
            var count: Float = 0, sum = V2.zero, square: Float = 0, cross: Float = 0
            for t in [-1, -0.5, 0, 0.5, 1] as [Float] {
                let q = V2(at.x, at.z) + nose * t, h = grid.floor(q.x, q.y)
                guard abs(h - at.y) <= 5.5, !grid.solid(q.x, q.y) else { continue }
                count += 1
                sum += V2(t, h)
                square += t * t
                cross += t * h
            }
            if count > 0 {
                let spread = square - sum.x * sum.x / count
                lean = spread > 0.1 ? (cross - sum.x * sum.y / count) / spread : 0
                goal = (sum.y - lean * sum.x) / count
            }
        }
        wet = Self.approach(wet, deep, dt, 0.14)
        if deep > 0, at.y < goal + 1.5 {
            // 물에 뜬 몸은 가라앉았다가 떠오르며 잦아든다.
            fall += ((goal - at.y) * 58 - fall * 9) * dt
            at.y = max(here, at.y + fall * dt)
            if abs(fall) < 0.4, abs(goal - at.y) < 0.06 { (at.y, fall) = (goal, 0) }
        } else if fall != 0 || at.y - support > 5.5 {
            let before = at.y
            fall -= Self.pull * dt
            at.y += fall * dt
            if at.y <= support, fall <= 0, deep == 0 {
                if fall < -40 { squash = max(squash, min(0.26, -fall / 620)) }
                // 헤엄치다 턱에 닿았으면 발밑이 위에 있다. 한 번에 올려놓지 않고, 다음 프레임부터 걸어 오르거나 뛰어오른다.
                at.y = before < support - 1 ? before : support
                fall = 0
            }
        } else if support - at.y > 5.5 {
            fall = sqrt(2 * Self.pull * (support - at.y + 3.4))
        } else {
            at.y = Self.approach(at.y, goal, dt, 0.065)
            if abs(goal - at.y) < 0.02 { at.y = goal }
        }
        if aloft, fall <= 0, deep > 0 ? at.y < goal + 1.5 : fall == 0 { aloft = false }
        hop = aloft ? max(0, at.y - sill) : Self.approach(hop, 0, dt, 0.09)
        // 비탈에서는 몸을 앞뒤로 기울이고, 뛰어오를 때는 코를 들었다가 내려오며 숙인다.
        let tilt = fall != 0 && wet < 0.3 ? fall * 0.004 : wet < 0.5 ? atan2(lean, max(4, simd_length(nose))) * 0.9 : 0
        slope = Self.approach(slope, level ? 0 : min(0.42, max(-0.42, tilt)), dt, 0.085)
    }

    // 처음 설 자리에 바로 세운다. 막힌 자리면 가장 가까운 빈자리에 세운다.
    func put(_ spot: V3, yaw: Float, grid: VillageGrid) {
        var point = spot
        if grid.solid(spot.x, spot.z), let clear = Self.opening(spot.x, spot.z, grid) { point = V3(clear.x, spot.y, clear.y) }
        let floor = grid.floor(point.x, point.z)
        at = V3(point.x, floor, point.z)
        self.yaw = yaw
        (speed, push, spun, fall, wet, slope, bank) = (0, 0, 0, 0, 0, 0, 0)
        (aloft, hop) = (false, 0)
        (was, drift) = (V2(point.x, point.z), .zero)
        if let water = grid.water(point.x, point.z), water - floor > draught {
            at.y = water - draught
            wet = 1
        }
    }

    // 키보드로 움직인다. 톡 누르면 걷고, 누르고 있으면 곧 달린다. fast면(Shift) 처음부터 그보다 훨씬 빨리 달린다.
    func drive(_ way: V2, hold: Float, fast: Bool = false, dt: Float, grid: VillageGrid) {
        // 서 있다가 앞으로 뛰어도 힘껏 나아간다.
        let hurry = fast || aloft ? 1 : Self.ease((hold - 0.15) / 0.6), run = pace.run * (fast ? VillagePace.sprint : 1), dash = pace.dash * (fast ? VillagePace.sprint : 1)
        sprint = Self.approach(sprint, fast && way != .zero ? 1 : 0, dt, 0.12)
        move(way, pace.walk + (run - pace.walk) * hurry, swim: pace.swim + (dash - pace.swim) * hurry, dt: dt, grid: grid, quick: true)
    }

    // MARK: 그리기

    // 노드를 옮긴다. near면 부위마다 움직이고 멀면 한 덩어리로 그린다.
    func pose(now: Double, dt: Float, near: Bool, shadow: Bool, grid: VillageGrid, calm: Bool = false) {
        // 한 프레임이 길어져도 용수철이 튀지 않게 나눠 푼다. 몸은 빨라지면 앞이 들리고, 멈추면 숙었다가 한 번 출렁이고 선다.
        let rush = min(0.1, max(-0.1, -push * 0.0008)) * (1 - wet), half = min(dt, 0.05) / 2
        for _ in 0..<2 {
            squashSpeed += (-squash * 420 - squashSpeed * 24) * half
            squash += squashSpeed * half
            surgeSpeed += ((rush - surge) * 200 - surgeSpeed * 13) * half
            surge += surgeSpeed * half
        }
        lead = Self.approach(lead, leadGoal, dt, 0.11)
        if dt > 0 {
            let moved = (V2(at.x, at.z) - was) / dt
            // 자리를 옮겨 놓은 것은 걸은 것이 아니다.
            drift = simd_length(moved) > 260 ? .zero : drift + (moved - drift) * (1 - exp(-dt / 0.035))
            was = V2(at.x, at.z)
        }
        // 움직임을 줄였으면(calm) 걷는 동안에만 숨쉬기 같은 잔움직임의 시계가 가고, 다 멈춘 뒤에는 딛던 발이 제자리로 돌아올 때까지만 몸을 움직인다.
        let moving = !calm || !resting
        quiet = moving || !near ? 0 : quiet + dt
        if moving { pulse += Double(dt) }
        if grown < 1 { grown = min(1, grown + dt / 0.42) }
        if shiver > 0 { shiver = max(0, shiver - dt) }
        let pop = grown < 1 ? 1 + 2.4 * pow(grown - 1, 3) + 1.4 * pow(grown - 1, 2) : 1
        node.simdPosition = at
        node.simdOrientation = simd_quatf(angle: yaw, axis: V3(0, 1, 0)) * simd_quatf(angle: -slope, axis: V3(1, 0, 0))
        node.simdScale = V3(1 + squash * 0.5, 1 - squash, 1 + squash * 0.5) * max(0.01, pop) * scale
        let ground = max(footing(at.x, at.z, grid), grid.water(at.x, at.z) ?? -32), up = max(0, at.y - ground)
        // 옅게 비치는 채로 두면 카메라 코앞에서 유리 덩어리처럼 보이므로 끝까지 비운다. 움직임을 줄였으면 바로 바꾼다.
        let clear = calm || dt == 0 ? (away ? 0 : 1) : min(1, max(0, veil + (away ? -dt : dt) / 0.18))
        if clear != veil {
            veil = clear
            node.opacity = CGFloat(veil)
            node.isHidden = veil == 0
        }
        let show = grown > 0.3 && wet < 0.6 && !diving && veil > 0
        if blob.isHidden == show { blob.isHidden = !show }
        if show {
            let size = (reach * 0.9 + 3.2 * min(1, trim)) * (1 + min(1, up / 60) * 0.7)
            blob.simdPosition = V3(at.x, ground + 0.22, at.z)
            blob.simdScale = V3(size, 1, size)
            blob.opacity = CGFloat((1 - min(0.7, up / 90)) * veil)
        }
        guard let body = bodies[stance] else { return }
        if near {
            if body.root.isHidden { body.root.isHidden = false }
            if !far.isHidden { far.isHidden = true }
            body.shadowed(shadow)
            let (s, c) = (sin(yaw), cos(yaw)), pitch = slope
            // 몸 아래 한 점의 땅 높이. 몸에 붙은 좌표로 묻고, 비탈로 기운 몸에서 센 높이로 답한다.
            body.step(cue(now, calm), now: pulse, dt: hushed ? 0 : dt) { [at, scale, stride = min(5, height * 0.34)] point in
                let spot = point * scale
                let low = grid.floor(at.x + c * spot.x + s * spot.y, at.z - s * spot.x + c * spot.y) - at.y - tan(pitch) * spot.y
                return abs(low) < stride ? low / scale : 0
            }
        } else {
            if !body.root.isHidden { body.root.isHidden = true }
            if far.isHidden { far.isHidden = false }
            if far.geometry !== body.cast.whole {
                far.geometry = body.cast.whole
                far.castsShadow = false
            }
            far.simdPosition = V3(-body.cast.middle, speed > 0.6 ? abs(sin(Float(pulse.truncatingRemainder(dividingBy: 60)) * 9)) * 0.7 : 0, -body.hub) - V3(0, body.cast.sole, 0)
        }
    }

    private func cue(_ now: Double, _ calm: Bool) -> VillageCue {
        var cue = VillageCue()
        cue.calm = calm
        // 큰 몸은 같은 빠르기라도 발을 덜 놀린다.
        cue.speed = speed / scale
        cue.turning = spun
        cue.drift = V2(cos(yaw) * drift.x - sin(yaw) * drift.y, sin(yaw) * drift.x + cos(yaw) * drift.y) / scale
        cue.surge = surge
        cue.leap = fall != 0 && wet < 0.3 ? fall : nil
        cue.wet = wet
        cue.sprint = sprint
        cue.roll = bank
        cue.happy = now < happyUntil ? 1 : 0
        cue.asleep = stance == .sleep
        cue.shut = shut
        cue.cold = cold
        cue.hot = hot
        cue.bow = bow
        cue.shake = shake
        if shiver > 0 { cue.shiver = sin(shiver * 44) * 0.22 * sin(.pi * shiver / Self.shiverTime) }
        var look = glance
        if let gaze, stance != .sleep {
            let away = gaze - eyes, side = Self.wrap(atan2(away.x, away.z) - yaw)
            // 올빼미는 고개를 등 뒤까지 돌린다.
            let limit: Float = gait == .toddle ? 2.3 : 0.95
            if abs(side) < limit + 0.6 { look = V3(min(0.35, max(-0.5, -atan2(away.y, simd_length(V2(away.x, away.z))))), min(limit, max(-limit, side)), 0) }
        }
        look.y = min(2.3, max(-2.3, look.y + lead))
        cue.look = look
        return cue
    }
}
