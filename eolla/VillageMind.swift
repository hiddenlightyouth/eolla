import Foundation
import simd

// 마을에 사는 펫의 마음(docs/feature-village.md). 무엇을 할지 스스로 정한다: 산책, 앉아 쉬기, 낮잠, 이웃 만나기, 헤엄.
// 정해진 집 없이 온 섬을 돌아다닌다. 갈 곳은 남들이 있거나 가고 있는 데서 먼 쪽으로 골라 한곳에 뭉치지 않는다.
// 밤에는 자고, 비가 오면 나무 밑을 찾고, 추우면 모닥불에 둘러앉고(VillageHearth), 주인공이 다가오면 쳐다본다. 새는 먼 데로 갈 때 이따금 날아간다. 그리는 스레드에서만 쓴다.
nonisolated final class VillageMind: @unchecked Sendable {
    typealias V2 = SIMD2<Float>
    typealias V3 = SIMD3<Float>

    enum Act { case idle, seek, stroll, sit, nap, meet, follow, pose, warm, fly }

    // 마음이 알아야 하는 세상.
    struct Around {
        var now: Double
        var dt: Float
        // 잘 시간인지, 비가 오는지, 추운지, 더운지.
        var night: Bool
        var look: VillageLook
        // 추운 날의 모닥불. 춥지 않으면 없다.
        var hearth: VillageHearth?
        var hero: VillageActor?
        // 주인공이 있는 자리와 카메라가 있는 자리. 주인공이 아직 들어오지 않았으면 곧 설 자리다. wide는 카메라에서 1만큼 떨어진 곳의 화면 반 너비다.
        var center: V2
        var eye: V3
        var wide: Float
        // 주인공이 아닌 식구. 아직 몸이 오지 않은 펫은 없다.
        var others: [VillageActor]
        // 온 섬에 고르게 흩어졌을 때 이웃 사이의 거리.
        var apart: Float
        let paths: VillagePaths
        // 길을 찾아 달라고 한다. 다 찾으면 receive로 온다.
        let route: (UUID, V2, V2, Bool) -> Void
    }

    let actor: VillageActor
    private(set) var act = Act.idle
    private var until: Double = 0
    private var path: [V2] = []
    private var pace: Float = 0.6
    private weak var friend: VillageActor?
    // 길을 떠나기 전에 먼저 그쪽을 보는 시각, 걷다가 잠깐 멈추는 시각과 다시 걷는 시각, 멈춰서 바닥 냄새를 맡는지.
    private var leaveAt: Double = 0
    private var pauseAt: Double = 0
    private var pauseUntil: Double = 0
    private var sniffing = false
    // 비켜 주러 가는 길이라 바로 떠나는지.
    private var hasty = false
    // 날아가서 내려앉을 자리.
    private var flight: V2?
    // 지금 가는 마디까지 남은 마디의 수와 가장 가까이 다가간 거리, 그 뒤로 더 다가가지 못한 시간(초).
    private var nearest: (left: Int, far: Float) = (0, 0)
    private var stuck: Float = 0
    private var lookUntil: Double = 0
    private var looking = false
    private var greetedAt: Double = -100
    // 카메라와 주인공 사이를 가리고 있은 시간(초).
    private var hiding: Float = 0
    // 밤에 자다 깨서 다른 자리로 옮기려는지.
    private var restless = false
    // 불가의 제자리(걸어가는 동안에도 가지고 있다)와 그리로 몸을 다 돌리고 앉을 시각, 밤에 앉은 채로 졸다가 엎드릴 시각.
    private var cosy: VillageHearth.Seat?
    private var perchAt: Double = 0
    private var drowsyAt: Double = 0
    // 그루터기에 올라앉았는지. 그동안에는 내려 주지 않는다(VillageActor.alight).
    private(set) var perched = false
    // 불가를 막 떠나 한 바퀴 돌고 올 참인지와, 지난번에 본 날씨가 추웠는지.
    private var stretched = false
    private var chilled: Bool?
    private var random: VillageRandom

    init(_ actor: VillageActor) {
        self.actor = actor
        let id = actor.folk.id.uuid
        random = VillageRandom(UInt64(id.0) << 24 | UInt64(id.5) << 16 | UInt64(id.10) << 8 | UInt64(id.15))
    }

    // 물에 들어와 있으면 땅에 사는 펫도 헤엄쳐 나온다.
    private var swims: Bool { actor.habit == .sea || actor.wet > 0.5 || simd_length(here) > VillagePaths.rim }
    private var here: V2 { V2(actor.at.x, actor.at.z) }
    private var kind: String { actor.folk.family }
    // 밤에 깨어 있는 종. 올빼미는 밤에 활동하고, 고양이는 셋 중 하나쯤 깨어 있다.
    private var nocturnal: Bool { actor.gait == .toddle || (kind == "cat" && actor.folk.id.uuid.3 % 3 == 0) }

    private func chance(_ value: Float) -> Bool { random.unit() < value }
    private func rest(_ around: Around, _ low: Float, _ high: Float) {
        act = .idle
        rise()
        until = around.now + Double(random.range(low, high))
    }
    // 불가의 자리를 내놓는다.
    private func rise() {
        (cosy, perched) = (nil, false)
        actor.shut = false
    }

    // MARK: 갈 곳 고르기

    // 그 자리에서 가장 가까운 이가 떨어진 거리. 걷고 있는 이는 가고 있는 곳으로 센다.
    private func room(_ spot: V2, _ around: Around) -> Float {
        var room = simd_length(spot - around.center)
        for other in around.others where other !== actor { room = min(room, simd_length(spot - (other.bound ?? V2(other.at.x, other.at.z)))) }
        return room
    }

    // 화면에 알아볼 만하게 들어오는 자리인지. 카메라 코앞과 아주 먼 곳, 주인공을 가리거나 주인공에 가리는 자리는 뺀다.
    private func ahead(_ spot: V2, _ around: Around) -> Bool {
        let eye = V2(around.eye.x, around.eye.z), line = around.center - eye, far = simd_length(line)
        guard far > 1 else { return false }
        let way = line / far, gap = spot - eye, along = simd_dot(gap, way), aside = abs(simd_dot(gap, V2(way.y, -way.x)))
        return along > 84 && along < far + 150 && aside < along * around.wide * 0.8 && aside > actor.reach + 24
    }

    // 카메라에서 그 자리에 선 몸까지 집이나 나무나 언덕에 가리지 않는지.
    private func seen(_ spot: V2, _ around: Around) -> Bool {
        let grid = around.paths.grid, to = V3(spot.x, grid.floor(spot.x, spot.y) + actor.height * 0.6, spot.y), gap = to - around.eye, steps = max(2, Int(simd_length(gap) / 3.5))
        return (4..<max(5, steps - 2)).allSatisfy { step in
            let p = around.eye + gap * (Float(step) / Float(steps))
            return !grid.hides(p) && grid.floor(p.x, p.z) < p.y
        }
    }

    // 후보 가운데 거리가 맞는 곳을 무작위로 고른다.
    private func pick(_ spots: [V2], near: V2, low: Float, high: Float, tries: Int = 14) -> V2? {
        guard !spots.isEmpty else { return nil }
        for _ in 0..<tries {
            let spot = spots[min(spots.count - 1, Int(random.unit() * Float(spots.count)))], far = simd_length(spot - near)
            if far >= low, far <= high { return spot + V2(random.range(-3, 3), random.range(-3, 3)) }
        }
        return nil
    }

    // 다음에 갈 곳. 온 섬에서 여러 군데를 떠올려 남들에게서 먼 곳을 고른다. 조금은 마음 가는 대로 골라, 늘 같은 자리만 맴돌지 않는다.
    // 화면이 비어 있으면 눈에 보이는 쪽을 조금 더 좋아한다. 주인공에게 몰려들지는 않는다. 사진을 찍고 흩어질 때는 카메라 앞을 지나지 않는 쪽으로 간다.
    private func roam(_ spots: [V2], _ around: Around, low: Float = 60, high: Float = 240) -> V2? {
        let lonely = around.others.filter { $0 !== actor && ahead($0.bound ?? V2($0.at.x, $0.at.z), around) }.count < 3
        var best: (spot: V2, score: Float)?
        for _ in 0..<18 {
            guard let spot = pick(spots, near: here, low: low, high: high, tries: 5) else { continue }
            var score = min(room(spot, around), around.apart) + random.range(0, around.apart * 0.35)
            if lonely, ahead(spot, around), seen(spot, around) { score += around.apart * 0.45 }
            if actor.girth > 6, !around.paths.roomy(spot, actor.bulk) { score -= around.apart * 0.6 }
            if farewell, barges(spot, around) { score -= around.apart * 2 }
            if score > best?.score ?? -.infinity { best = (spot, score) }
        }
        return best?.spot
    }

    // 거기로 가면 카메라 쪽으로 다가오거나 주인공과 카메라 사이를 가로지르는지.
    private func barges(_ spot: V2, _ around: Around) -> Bool {
        let line = V2(around.eye.x, around.eye.z) - around.center, far = simd_length(line), out = spot - here
        guard far > 1 else { return false }
        let way = line / far, side = V2(way.y, -way.x), from = here - around.center, to = spot - around.center
        return simd_dot(out, way) > simd_length(out) * 0.3 || simd_dot(from, side) * simd_dot(to, side) < 0 && simd_dot(from, way) > -actor.reach
    }

    // 곁에 다른 이가 쉬고 있는지. 그러면 그 자리에 눌러앉지 않고 다른 데로 간다.
    private func crowded(_ around: Around) -> Bool {
        around.others.contains { $0 !== actor && $0.bound == nil && simd_length(V2($0.at.x, $0.at.z) - here) < min(46, around.apart * 0.5) }
    }

    // 마을에 들어오는 순간의 모습. 다들 이미 살고 있던 것처럼 온 섬에 흩어져 저마다 제 할 일을 한다. 처음 보는 화면에도 몇 마리는 보이게 한다.
    // late면 창을 열어 둔 사이에 온 식구라 주인공 앞에 나타난다. few면 식구가 몇 안 된다.
    func settle(_ around: Around, late: Bool, few: Bool) {
        // 추운 날에는 처음부터 불가에 둘러앉아 있다.
        if !late, let hearth = around.hearth, let habit = warmth(around), drawn(habit, around), let seat = nook(hearth, habit, around) {
            actor.put(V3(seat.at.x, 0, seat.at.y), yaw: seat.yaw, grid: around.paths.grid)
            if actor.gait == .egg { return }
            if let stool = seat.stool { actor.perch(on: stool, hopping: false) }
            // 다들 저마다 다른 때에 와서 앉은 것처럼 일어날 때도 다르다.
            nestle(seat, around, stay: habit.stay.lowerBound * 0.2...habit.stay.upperBound)
            return
        }
        let egg = actor.gait == .egg, paths = around.paths, line = around.center - V2(around.eye.x, around.eye.z), north = line / max(1, simd_length(line))
        let shown = around.others.filter { $0 !== actor && ahead(V2($0.at.x, $0.at.z), around) }.count, front = late || !egg && shown < 3 && (few || !swims)
        let spots = front || egg ? paths.lawns : !swims ? paths.lands : chance(0.6) ? paths.waters : paths.shores
        let (near, low, high): (V2, Float, Float) = late ? (around.center, 34, 96) : front ? (around.center, 30, 190) : egg ? (V2(VillagePlan.fountain.x, VillagePlan.fountain.z), 44, 150) : (.zero, 0, 400)
        var best: (spot: V2, score: Float)?
        for _ in 0..<60 {
            guard let spot = pick(spots, near: near, low: low, high: high, tries: 20) else { break }
            let gap = spot - around.center, along = -simd_dot(gap, north), aside = abs(simd_dot(gap, V2(north.y, -north.x)))
            var score = min(room(spot, around), around.apart) + random.range(0, around.apart * 0.12)
            // 카메라와 주인공 사이는 비워 둔다.
            if along > -20, along < 150, aside < actor.reach + 16 { score -= 200 }
            // 앞에 보일 펫은 알아볼 수 있을 만큼 가까운 데가 좋다.
            if actor.girth > 6, !paths.roomy(spot, actor.bulk) { score -= 60 }
            if front { score -= !ahead(spot, around) || !seen(spot, around) ? 100 : simd_length(gap) * 0.3 }
            if score > best?.score ?? -.infinity { best = (spot, score) }
        }
        let spot = best?.spot ?? paths.lawns.min { simd_length_squared($0 - around.center) < simd_length_squared($1 - around.center) } ?? around.center
        // 앞에 보이는 펫은 얼굴이 보이게 대체로 카메라 쪽을 본다.
        actor.put(V3(spot.x, 0, spot.y), yaw: front || egg ? atan2(-north.x, -north.y) + random.range(-1.1, 1.1) * (egg ? 0.5 : 1) : random.range(-.pi, .pi), grid: paths.grid)
        if egg { return }
        rest(around, 0, 2.5)
        if around.night, !nocturnal, actor.wet < 0.5 { nap(around, 20, 400) } else if actor.wet < 0.5, chance(0.16) { sit(around, 3, 10) }
    }

    // 주인공이었다가 돌아왔거나 누가 불러 깨웠다. 있던 자리에서 잠깐 쉬었다가 제 할 일을 한다. 앉거나 자던 채로 이어지면 한동안 그대로 있는다.
    func resume(_ now: Double, as stance: VillageActor.Stance = .stand) {
        act = stance == .sit ? .sit : stance == .sleep ? .nap : .idle
        sniffing = false
        actor.bow = 0
        actor.bound = nil
        path = []
        (friend, flight) = (nil, nil)
        (seat, seated, home, farewell, stretched) = (nil, false, nil, false, false)
        (actor.posed, actor.ghost) = (false, false)
        rise()
        until = now + Double(stance == .stand ? random.range(1.6, 4) : stance == .sit ? random.range(4, 14) : random.range(20, 200))
    }

    private func sit(_ around: Around, _ low: Float, _ high: Float) {
        guard actor.turn(to: .sit) else { rest(around, 1, 3); return }
        act = .sit
        until = around.now + Double(random.range(low, high))
    }

    private func nap(_ around: Around, _ low: Float, _ high: Float) {
        guard actor.turn(to: .sleep) else { rest(around, 1, 3); return }
        act = .nap
        until = around.now + Double(random.range(low, high))
    }

    private func walk(to spot: V2, _ around: Around, pace: Float) {
        actor.turn(to: .stand)
        rise()
        actor.bound = spot
        self.pace = pace
        hasty = false
        path = []
        act = .seek
        until = around.now + 4
        around.route(actor.folk.id, here, spot, swims)
    }

    // 찾은 길을 받는다.
    func receive(_ route: [V2]?, now: Double) {
        guard act == .seek || act == .meet || act == .follow || act == .pose else { return }
        guard let route, !route.isEmpty else {
            if act == .pose { (lost, until) = (true, now + 0.6); return }
            // 있던 자리로 돌아갈 길이 없는 알은 그 자리에 있는다.
            home = nil
            if act == .seek { act = .idle; until = now + 0.5 }
            return
        }
        path = route
        lost = false
        nearest = (0, 0)
        stuck = 0
        leaveAt = hasty ? now : now + Double(random.range(0.2, 0.65))
        hasty = false
        pauseAt = now + Double(random.range(4, 14))
        pauseUntil = 0
        if act == .seek { act = .stroll }
    }

    // MARK: 단체 사진

    // 사진을 찍을 때 설 자리와 바라볼 쪽. sits면 앉아서 찍는다.
    struct Seat { let at: V2; let yaw: Float; let sits: Bool }
    private(set) var seat: Seat?
    // 제자리에서 이쪽을 보고 있는지, 갈 길이 없는지(VillageWorld.hasten).
    private(set) var seated = false
    private(set) var lost = false
    private var calledAt: Double = 0
    private var sitAt: Double = 0
    // 오다가 막힌 횟수.
    private var snags = 0
    // 알은 저 혼자 돌아다니지 않으므로 찍고 나면 있던 자리로 굴러간다. den은 추워서 불가로 오기 전에 있던 자리다.
    private var home: V2?
    private var den: V2?
    // 막 흩어지는 참인지.
    private var farewell = false

    // 하던 일을 그만두고 그 자리로 달려간다.
    func summon(_ next: Seat, _ around: Around) {
        let from = home ?? here
        resume(around.now)
        if actor.gait == .egg { home = from }
        (seat, lost, calledAt, stuck, snags) = (next, false, around.now, 0, 0)
        walk(to: next.at, around, pace: 1)
        act = .pose
    }

    // 다 찍었다. 저마다 조금씩 다른 때에 떠난다. 주인공 곁(near)에 있던 이부터 얼른 비켜 준다.
    func dismiss(_ now: Double, near: Bool) {
        guard seat != nil else { return }
        let back = home
        resume(now)
        (home, farewell, until) = (back, true, now + Double(random.range(0.1, near ? 0.6 : 1.6)))
    }

    // 부르면 달려오는 빠르기. 작거나 기어 다니는 몸도 이때는 서두른다.
    var hurry: Float { max(actor.pace.run * 1.4, 50) }
    // 가는 데까지 남은 길.
    private var left: Float { path.indices.reduce(0) { $0 + simd_length(path[$1] - ($1 == 0 ? here : path[$1 - 1])) } }

    private func pose(_ seat: Seat, _ around: Around) {
        let far = simd_length(seat.at - here), late = Float(around.now - calledAt)
        actor.glance = .zero
        // 마지막 몇 걸음은 그 자리로 미끄러져 들어간다. 걸어서 맞추려 하면 둘레를 맴돈다. 코앞에서 사진기의 다리에 걸려 늦어도 그렇게 한다.
        if seated || path.count < 2 && far < 6 || late > 6 && far < 60 && stuck > 0.4 {
            path = []
            actor.bound = nil
            stand(around)
            // 뛰어오른 동안에는 끌어 내리지 않는다.
            if actor.aloft { sitAt = around.now + 0.8; actor.gaze = around.eye; return }
            let there = actor.slip(to: seat.at, dt: around.dt), off = VillageActor.wrap(seat.yaw - actor.yaw)
            if abs(off) > 0.01 { actor.face(seat.yaw, dt: around.dt, rate: 6) }
            actor.gaze = around.eye
            // 자리에 들어서는 동안에는 지나가는 이에게 밀려나지 않는다.
            (actor.posed, actor.ghost) = (there, !there)
            if !seated, there, abs(off) < 0.2 { (seated, sitAt) = (true, around.now + Double(random.range(0.1, 0.5))) }
            if seated, seat.sits, actor.stance == .stand, around.now > sitAt { actor.turn(to: .sit) }
            return
        }
        actor.gaze = nil
        // 멀리서 부를수록 서둘러 온다. 다 같이 비슷한 때에 모인다.
        pace = min(late > 3.6 ? hurry * 1.35 : hurry, max(actor.pace.walk * 1.3, left / max(0.8, 4 - late))) / actor.pace.walk
        // 서로 막히면 그 사이로 지나간다. 다들 멈춰 선 채로 끝나지 않게 한다.
        if stuck > 0.4 || late > 4.5 { actor.ghost = true }
        if path.isEmpty {
            stand(around)
            if around.paths.clear(here, seat.at, swims: swims) { path = [seat.at]; return }
            guard lost else { return }
            // 길이 없다고 했으면 조금 있다가 다시 찾는다.
            if around.now > until { (lost, until) = (false, around.now + 0.6); around.route(actor.folk.id, here, seat.at, swims) }
            return
        }
        if stuck > 1.2 {
            // 가로등이나 사진기에 막힌 것이면 길을 새로 찾는다. 그래도 막히면 비켜 물러섰다가 다시 찾는다.
            (stuck, snags) = (0, snags + 1)
            guard snags > 1 else { (path, lost, until) = ([], true, around.now); return }
            let way = atan2(seat.at.x - here.x, seat.at.y - here.y)
            path = [2.4, -2.4, .pi, 1.6, -1.6].lazy.map { self.here + V2(sin(way + $0), cos(way + $0)) * 14 }.first { around.paths.clear(self.here, $0, swims: self.swims) }.map { [$0] } ?? []
            nearest = (0, 0)
            if path.isEmpty { (lost, until) = (true, around.now) }
        } else if advance(around), far > 6 { (path, lost, until) = ([], true, around.now) }
    }

    // 사진을 찍고 난 알은 있던 자리로 굴러간다. 추운 날에는 불가로 굴러가 있다가 날이 풀리면 돌아온다. 그 밖에는 자리를 지킨다.
    private func roll(_ around: Around) {
        if home == nil, act != .seek, act != .stroll, around.now > until {
            if let hearth = around.hearth {
                if den == nil, simd_length(hearth.center - here) > 34, let habit = warmth(around), let seat = nook(hearth, habit, around) { (den, home) = (here, seat.at) }
            } else if let back = den { (den, home) = (nil, back) }
        }
        guard let home else { stand(around); return }
        let far = simd_length(home - here)
        switch act {
        case .stroll:
            if advance(around) || far < 2 { act = .idle; if far < 8 { self.home = nil } }
        case .seek:
            stand(around)
            if around.now > until { act = .idle }
        default:
            stand(around)
            if around.now > until { walk(to: home, around, pace: 1.2) }
        }
    }

    // 다른 이가 와서 말을 걸었다.
    private func join(_ other: VillageActor, until end: Double) {
        guard act == .idle || act == .sit else { return }
        sniff(false)
        if act == .sit { actor.turn(to: .stand) }
        act = .meet
        friend = other
        path = []
        until = end
    }

    // MARK: 정하기

    private func decide(_ around: Around) {
        // 직접 움직이던 펫을 바다에 두고 다른 펫에게 건너갔으면 마을로 헤엄쳐 돌아온다.
        let land = actor.habit == .land
        if land && actor.wet > 0.5 || simd_length(here) > VillagePaths.rim {
            let spots = land ? around.paths.shores : around.paths.waters
            if let spot = spots.min(by: { simd_length($0 - here) < simd_length($1 - here) }) { walk(to: spot, around, pace: 1.2); return }
        }
        if gather(around) { return }
        if around.night, !nocturnal {
            // 잘 시간. 물에 있으면 뭍으로 올라오고, 자다 깬 펫은 다른 자리로 옮겨 다시 잔다.
            if actor.wet > 0.5 { if let spot = pick(around.paths.shores, near: here, low: 0, high: 260, tries: 60) { walk(to: spot, around, pace: 0.8) } else { rest(around, 6, 14) }; return }
            if restless || crowded(around), let spot = roam(!land ? around.paths.shores : around.paths.lawns, around, low: 60, high: 260) {
                restless = false
                walk(to: spot, around, pace: 0.7)
                return
            }
            restless = false
            nap(around, 60, 240)
            return
        }
        restless = false
        if !land { decideSea(around); return }
        // 비탈이나 남의 곁에는 눌러앉지 않는다.
        let roll = random.unit(), wet = around.look == .rain, close = crowded(around) || !around.paths.flat(here)
        if wet ? chance(0.7) : around.look == .hot && roll < 0.4 {
            // 비를 피하거나 더위를 식히러 나무 밑으로 간다. 이미 나무 밑이면 한동안 앉아 있다. 비를 맞으며 그냥 돌아다니는 펫도 있어 숲에만 몰리지 않는다.
            if !close, chance(0.6), around.paths.shades.contains(where: { simd_length($0 - here) < 7 }) { sit(around, 8, 22); return }
            if let spot = roam(around.paths.shades, around, low: 30, high: 260) { walk(to: spot, around, pace: wet ? random.range(1.1, 1.6) : 0.8); return }
        }
        if roll < 0.17, !close, !wet { sit(around, 5, 14); return }
        if roll < 0.19, !close, !wet { nap(around, 15, 35); return }
        if roll < 0.27, visit(around) { return }
        // 섬 이곳저곳을 돌아다닌다. 어린 펫과 강아지는 이따금 신이 나서 뛰어간다.
        // 추위를 타면 멀리 가지 않고 곧 불가로 돌아오고, 눈을 좋아하는 개는 눈밭을 내달린다.
        let lively = actor.folk.stage != "grown" || kind == "dog", habit = warmth(around), frisky = habit?.frisky == true
        if habit == nil, chance(0.4), takeOff(around, low: 110, high: 460) { return }
        if let spot = roam(around.paths.lands, around, high: habit != nil && !frisky ? 130 : chance(0.2) ? 480 : 240) { walk(to: spot, around, pace: chance(frisky ? 0.7 : lively ? 0.34 : 0.12) ? random.range(1.35, 2.1) : random.range(0.75, 1.05)) } else { rest(around, 1, 3) }
    }

    // 새는 먼 데로 갈 때 이따금 날아간다. 머리 위가 트인 데서만 뜨고, 비가 오면 날지 않는다. 날지 않기로 했으면 false다.
    private func takeOff(_ around: Around, low: Float, high: Float) -> Bool {
        guard actor.wings?.flies == true, around.look != .rain, actor.wet < 0.5, around.paths.grid.crest(here.x, here.y) == nil, let spot = roam(around.paths.skies, around, low: low, high: high) else { return false }
        actor.turn(to: .stand)
        guard actor.launch() else { return false }
        rise()
        sniff(false)
        (flight, actor.bound, path, act, until) = (spot, spot, [], .fly, around.now + 40)
        return true
    }
    // 앞을 보고 날아가 내려앉으면 잠깐 쉬었다가 제 할 일을 한다. 너무 오래 걸리면 그만두고, 가까운 풀밭에 내려앉는다(VillageWorld.ferry).
    private func cruise(_ around: Around) {
        (actor.gaze, actor.glance) = (nil, .zero)
        guard let spot = flight, around.now < until, !actor.wing(to: spot, around.dt, around.paths.grid) else { flight = nil; rest(around, 1, 4); return }
    }

    // 물범과 바다거북은 바다를 돌며 헤엄치다가 이따금 뭍에 올라와 쉬고, 섬 안쪽까지도 들어온다.
    private func decideSea(_ around: Around) {
        let roll = random.unit()
        if actor.wet > 0.5 {
            if roll < 0.2, let spot = pick(around.paths.shores, near: here, low: 0, high: 220, tries: 40) { walk(to: spot, around, pace: 0.9); return }
            if let spot = roam(around.paths.waters, around, low: 70, high: 420) { walk(to: spot, around, pace: random.range(0.7, 1.15)) } else { rest(around, 1, 4) }
            return
        }
        let close = crowded(around) || !around.paths.flat(here)
        if roll < 0.2, !close { sit(around, 5, 14); return }
        if roll < 0.23, !close { nap(around, 15, 40); return }
        if roll < 0.3, visit(around) { return }
        if roll < 0.72, let spot = roam(around.paths.waters, around, low: 0, high: 340) { walk(to: spot, around, pace: 1); return }
        if let spot = roam(around.paths.lands, around, low: 20, high: 200) { walk(to: spot, around, pace: random.range(0.85, 1.1)) } else { rest(around, 2, 5) }
    }

    // 가까운 이웃에게 간다. 아기는 같은 종족의 어른을 졸졸 따라다닌다.
    private func visit(_ around: Around) -> Bool {
        guard actor.wet < 0.5, let other = around.others.filter({ $0 !== actor && $0.wet < 0.5 && $0.still && $0.stance != .sleep && simd_length(V2($0.at.x, $0.at.z) - here) < 170 }).min(by: {
            simd_length(V2($0.at.x, $0.at.z) - here) < simd_length(V2($1.at.x, $1.at.z) - here)
        }) else { return false }
        actor.turn(to: .stand)
        friend = other
        path = []
        if actor.folk.stage == "baby", other.folk.family == kind, other.folk.stage == "grown" {
            act = .follow
            until = around.now + Double(random.range(8, 16))
        } else {
            act = .meet
            until = around.now + 18
            let gap = here - V2(other.at.x, other.at.z), far = max(1, simd_length(gap))
            around.route(actor.folk.id, here, V2(other.at.x, other.at.z) + gap / far * (other.reach + actor.reach + 5), swims)
        }
        return true
    }

    // MARK: 한 프레임

    // 제자리에 선다. 걷던 몸은 서서히 멈춘다.
    private func stand(_ around: Around) { actor.move(.zero, 0, swim: 0, dt: around.dt, grid: around.paths.grid, quick: false) }

    func tick(_ around: Around) {
        if let seat { pose(seat, around); return }
        if act == .fly { cruise(around); return }
        notice(around)
        if actor.gait == .egg { roll(around); return }
        look(around)
        if makeWay(around) { return }
        if act != .seek, act != .stroll { actor.bound = nil }
        if act == .sit || act == .nap, sinks(around) { return }
        switch act {
        case .idle:
            stand(around)
            if around.now > until {
                sniff(false)
                if farewell, gather(around) { hasty = true } else if farewell, chance(0.7), takeOff(around, low: 90, high: 400) {} else if farewell, let spot = roam(actor.habit == .sea ? around.paths.waters : around.paths.lands, around, low: 90, high: 340) { walk(to: spot, around, pace: random.range(1.1, 1.9)); hasty = true } else { decide(around) }
                farewell = false
            } else if !farewell { idle(around) }
        case .seek:
            stand(around)
            if around.now > until { rest(around, 1, 3) }
        case .sit:
            stand(around)
            if around.now > until || (around.night && !nocturnal) || around.look == .rain && around.now > until - 6 { stir(around) }
        case .nap:
            stand(around)
            // 밤에는 이따금 깨어 자리를 옮기고, 아침에 하나둘 일어난다.
            if around.now > until { if around.night, !nocturnal, !chance(0.45) { until = around.now + Double(random.range(60, 240)) } else { restless = true; stir(around) } }
        case .stroll:
            if linger(around) { return }
            if advance(around) {
                if let cosy, reaches(cosy.at, around), let habit = warmth(around) { nestle(cosy, around, stay: habit.stay) } else { rest(around, 0.8, 3.6) }
            }
        case .meet: meet(around)
        case .follow: follow(around)
        case .warm: bask(around)
        case .pose, .fly: rest(around, 0.5, 2)
        }
    }

    // MARK: 모닥불

    // 이 날씨에 불을 찾는 버릇. 춥지 않거나 추위를 타지 않는 종이면 없다.
    private func warmth(_ around: Around) -> VillageWarmth? {
        guard around.hearth != nil, var habit = VillageWarmth.of(actor.folk, snow: around.look == .snow) else { return nil }
        // 밤에 깨어 있는 종은 밤에는 앉아서 불을 지킨다.
        if around.night, nocturnal { habit.doze *= 0.2 }
        return habit
    }
    // 이번에 불가로 갈 마음이 나는지. 밤에는 추위를 덜 타는 종도 대체로 불가에서 잔다.
    private func drawn(_ habit: VillageWarmth, _ around: Around) -> Bool { chance(around.night && !nocturnal ? max(0.85, habit.need) : habit.need) }
    private func nook(_ hearth: VillageHearth, _ habit: VillageWarmth, _ around: Around) -> VillageHearth.Seat? {
        hearth.seat(for: actor, habit, others: around.others, hero: around.hero, eye: V2(around.eye.x, around.eye.z), paths: around.paths, random: &random) { self.veil(around, at: $0) != nil }
    }

    // 추워졌거나 날이 풀렸다. 다 같이 한꺼번에 움직이지 않고 하나둘 하던 일을 마친다.
    private func notice(_ around: Around) {
        let cold = around.hearth != nil
        defer { chilled = cold }
        guard let chilled, chilled != cold else { return }
        if actor.gait == .egg || act == .warm || !around.night && (act == .idle || act == .sit || act == .nap) { until = min(max(until, around.now), around.now + Double(random.range(0.6, 12))) }
    }

    // 추우면 불가로 간다. 추위를 타지 않거나, 막 불가에서 일어났거나, 이번에는 마음이 없거나, 빈자리가 없으면 false다.
    private func gather(_ around: Around) -> Bool {
        guard let hearth = around.hearth, let habit = warmth(around) else { return false }
        if stretched { stretched = false; return false }
        guard drawn(habit, around), let seat = nook(hearth, habit, around) else { return false }
        // 멀리 있을수록 종종걸음을 친다.
        walk(to: seat.at, around, pace: simd_length(seat.at - here) > 90 ? random.range(1.15, habit.frisky ? 2 : 1.6) : random.range(0.85, 1.1))
        cosy = seat
        return true
    }

    // 다 온 자리로 곧장 미끄러져 갈 수 있는지. 가로등 너머에 멈췄으면 다른 자리를 고른다.
    private func reaches(_ seat: V2, _ around: Around) -> Bool {
        simd_length(seat - here) < 9 && stride(from: Float(0), through: 1, by: 0.1).allSatisfy { let p = here + (seat - here) * $0; return !around.paths.grid.solid(p.x, p.y) }
    }

    private func nestle(_ seat: VillageHearth.Seat, _ around: Around, stay: ClosedRange<Float>) {
        act = .warm
        cosy = seat
        path = []
        sniff(false)
        (until, perchAt, drowsyAt) = (around.now + Double(random.range(stay.lowerBound, stay.upperBound)), around.now + Double(random.range(0.2, 1.2)), around.now + Double(random.range(10, 40)))
        (lookUntil, friend, perched) = (0, nil, seat.stool != nil)
        if let stool = seat.stool, simd_length(V3(stool.x, stool.y, stool.z) - actor.at) > 2 { actor.perch(on: stool) }
    }

    // 지난번에 불가에서 쉬던 채로 이어졌으면 일어났다 다시 앉지 않고 그 자리에 눌러앉는다.
    private func sinks(_ around: Around) -> Bool {
        guard actor.stance != .stand, let hearth = around.hearth, let habit = warmth(around), hearth.warms(here), abs(VillageActor.wrap(hearth.facing(here) - actor.yaw)) < 1.2 else { return false }
        nestle(.init(at: here, yaw: actor.yaw, dozes: actor.stance == .sleep), around, stay: habit.stay)
        return true
    }

    // 불가에서 취할 자세. 불가에 있지 않으면 nil이다. 처음 들어올 때 세상이 이 몸부터 굽는다(VillageWorld.arrive).
    // 그루터기가 몸보다 좁으면 그 위에서는 엎드리지 않고 밤에도 앉은 채로 존다.
    func lying(_ night: Bool) -> VillageActor.Stance? {
        guard act == .warm, actor.gait != .egg, let cosy else { return nil }
        return (cosy.dozes || night && !nocturnal) && (cosy.stool == nil || actor.reach < 5) ? .sleep : .sit
    }

    // 불가의 제자리에서 불을 쬔다. 불을 보고 앉거나 엎드려 졸다가, 몸이 녹으면 일어나 한 바퀴 돌고 온다. 밤에는 아침까지 잔다.
    private func bask(_ around: Around) {
        guard let cosy else { rest(around, 0.5, 2); return }
        let now = around.now
        actor.move(.zero, 0, swim: 0, dt: around.dt, grid: around.paths.grid, quick: false, settling: actor.stance == .stand)
        // 그루터기로 뛰어오르는 중이다.
        if actor.diving { actor.gaze = nil; return }
        let sleepy = around.night && !nocturnal
        if now > until {
            guard around.hearth != nil, sleepy else {
                actor.turn(to: .stand)
                rest(around, 0.8, 2.6)
                stretched = true
                return
            }
            until = now + Double(random.range(60, 240))
        }
        if actor.stance == .stand {
            let there = perched || actor.slip(to: cosy.at, dt: around.dt), off = VillageActor.wrap(cosy.yaw - actor.yaw)
            if abs(off) > 0.04 { actor.face(cosy.yaw, dt: around.dt, rate: 2.8) }
            // 낮에 온 펫은 밤이 되어도 한동안 앉아 있다가 엎드린다.
            if there, abs(off) < 0.3, now > perchAt, let next = lying(around.night), !actor.turn(to: next) { perchAt = now + 0.5 }
        } else if sleepy, actor.stance == .sit, now > drowsyAt, lying(true) == .sleep, !actor.turn(to: .sleep) { drowsyAt = now + 0.5 }
        guard actor.stance != .sleep else { (actor.gaze, actor.shut) = (nil, false); return }
        if sleepy { (actor.gaze, actor.shut, friend) = (nil, now > drowsyAt, nil); return }
        // 누가 와서 말을 걸면 그쪽을 본다. 대체로 불꽃을 보다가 이따금 곁의 이웃이나 주인공을 돌아보고, 지그시 눈을 감기도 한다.
        if let caller = actor.called { (actor.called, friend, actor.shut, lookUntil) = (nil, caller, false, now + Double(random.range(2.5, 5))) }
        if now > lookUntil {
            let roll = random.unit(), hero = around.hero.flatMap { simd_length($0.at - actor.at) < 70 ? $0 : nil }
            friend = roll < 0.24 ? hero : roll < 0.42 ? around.others.filter { $0 !== actor && simd_length($0.at - actor.at) < 34 }.randomElement(using: &random) : nil
            actor.shut = friend == nil && chance(0.34)
            actor.glance = .zero
            lookUntil = now + Double(actor.shut ? random.range(3, 8) : friend != nil ? random.range(1.8, 4) : random.range(4, 10))
        }
        actor.gaze = friend?.eyes ?? around.hearth?.flame
    }

    // 카메라와 주인공 사이에서 주인공을 가리거나 카메라 코앞에서 화면을 크게 가리는 자리면, 주인공에게서 카메라 쪽으로 떨어진 거리(along)와 옆으로 떨어진 거리(off)와 비켜야 하는 너비(room)를 준다.
    // spot을 주면 거기 앉았을 때를 본다.
    private func veil(_ around: Around, at spot: V2? = nil) -> (center: V2, way: V2, side: V2, along: Float, off: Float, room: Float)? {
        guard actor.wet < 0.5, let hero = around.hero else { return nil }
        let center = V2(hero.at.x, hero.at.z), line = V2(around.eye.x, around.eye.z) - center, far = simd_length(line)
        guard far > 1 else { return nil }
        let way = line / far, side = V2(way.y, -way.x), gap = (spot ?? here) - center, along = simd_dot(gap, way), off = simd_dot(gap, side)
        // 카메라에 가까울수록 옆으로 더 떨어져 있어도 화면에 크게 들어온다.
        let room = actor.bulk + hero.bulk * 0.8 + max(0, 56 - (far - along)) * 0.45
        return along > 0 && along < far + actor.reach && abs(off) < room ? (center, way, side, along, off, room) : nil
    }

    // 그런 자리에 멈춰 서 있으면 곧 가까운 쪽 옆으로 비켜 준다. 지나가는 것과 자는 것은 그대로 둔다. 불가에 앉은 펫은 주인공이 지나가기를 조금 더 기다린다.
    private func makeWay(_ around: Around) -> Bool {
        guard act == .idle || act == .sit || act == .meet || act == .warm && actor.stance != .sleep, let veil = veil(around) else { hiding = 0; return false }
        hiding += around.dt
        guard hiding > (act == .warm ? 2.2 : 0.6) else { return false }
        hiding = 0
        for turn in [veil.off < 0 ? Float(-1) : 1, veil.off < 0 ? 1 : -1] {
            let spot = veil.center + veil.way * veil.along + veil.side * turn * (veil.room + random.range(5, 14))
            guard !around.paths.grid.solid(spot.x, spot.y), around.paths.grid.water(spot.x, spot.y) == nil else { continue }
            friend = nil
            sniff(false)
            walk(to: spot, around, pace: 1.2)
            hasty = true
            stand(around)
            return true
        }
        return false
    }

    private func stir(_ around: Around) {
        actor.turn(to: .stand)
        rest(around, 0.8, 3)
    }

    // 바닥 냄새를 맡거나 그만둔다. 네발만 한다.
    private func sniff(_ on: Bool) {
        guard on != sniffing else { return }
        sniffing = on
        actor.bow = on ? 0.85 : 0
    }

    // 가만히 서 있다가 이따금 발밑의 냄새를 맡는다.
    private func idle(_ around: Around) {
        let now = around.now
        if now < pauseUntil {
            if pauseUntil - now < 0.45 || looking { sniff(false) }
            return
        }
        sniff(false)
        guard now > pauseAt else { return }
        pauseAt = now + Double(random.range(5, 14))
        guard actor.gait == .paws, actor.wet < 0.1, !looking, until - now > 2.6, chance(0.4) else { return }
        pauseUntil = now + Double(random.range(1.2, 2.3))
        sniff(true)
    }

    // 떠나기 전에 가려는 쪽을 먼저 보고, 길을 가다가도 이따금 서서 둘러보거나 냄새를 맡는다. 서 있는 동안 true다.
    private func linger(_ around: Around) -> Bool {
        guard let next = path.first else { return false }
        let now = around.now, gap = next - here
        if now < leaveAt {
            stand(around)
            actor.peek(atan2(gap.x, gap.y))
            return true
        }
        if now < pauseUntil {
            stand(around)
            // 다시 걷기 조금 전에 고개를 든다.
            if pauseUntil - now < 0.45 { sniff(false) }
            return true
        }
        sniff(false)
        guard now > pauseAt else { return false }
        pauseAt = now + Double(random.range(6, 18))
        // 헤엄치거나 비를 피해 갈 때, 주인공을 가리는 자리에서는 멈추지 않고, 다 왔을 때는 마저 간다.
        guard actor.wet < 0.1, around.look != .rain, !around.night || nocturnal, path.count > 1 || simd_length(gap) > 24, veil(around) == nil else { return false }
        pauseUntil = now + Double(random.range(1.1, 3))
        sniff(actor.gait == .paws && chance(0.5))
        stand(around)
        return true
    }

    // 길을 따라 걷는다. 다 왔으면 true다. 모퉁이에 가까워지면 그다음 마디 쪽을 미리 바라보고 둥글게 돈다.
    private func advance(_ around: Around) -> Bool {
        // 마디 가까이 오면 지난 것으로 친다. 바로 뒤에 울타리나 기둥이 있으면 코가 닿아 더 다가가지 못하기 때문이다. 다만 턱을 비켜 가는 마디면(다음 마디 쪽으로 첫걸음을 디딜 수 없으면) 그 자리까지 간다. 달리던 몸은 바로 서지 못하므로, 밀려 나갈 자리에서도 디딜 수 있어야 한다.
        let drift = here + actor.forward * actor.speed * 0.35
        while let next = path.first {
            let far = simd_length(next - here)
            if path.count == 1 { guard far < 2.5 else { break } } else {
                guard far < 0.05 || far < max(6, actor.snout * 0.95) && (stuck > 1.5 || around.paths.strides(here, path[1]) && (actor.speed < 1 || around.paths.strides(drift, path[1]))) else { break }
                if stuck > 1.5 { stuck = 0 }
            }
            path.removeFirst()
        }
        // 달리다 마디를 스쳐 지나갔으면 되돌아가지 않고, 곧장 갈 수 있는 그다음 마디로 간다. 되돌아가면 크게 도는 몸이 그 둘레를 맴돈다.
        if path.count > 1, stuck > 0.2, around.paths.clear(here, path[1], swims: swims, room: actor.girth) { path.removeFirst() }
        guard let next = path.first else { stand(around); return true }
        let gap = next - here, far = simd_length(gap), last = path.count == 1
        // 턱을 비켜 가는 마디에 걸음이 맞지 않으면 옆걸음으로 딱 맞춰 들어선다. 반 칸만 어긋나도 막히는 턱이 있어, 걸어서 맞추려던 덩치 큰 거북은 지나쳤다가 되돌아오기를 되풀이했다.
        if !last, far < 6, stuck > 0.3 || far < 0.8, around.paths.strides(here, next), !around.paths.strides(here, path[1]) {
            let on = path[1] - next
            actor.move(.zero, 0, swim: 0, dt: around.dt, grid: around.paths.grid, quick: false, settling: true)
            actor.face(atan2(on.x, on.y), dt: around.dt)
            _ = actor.slip(to: next, dt: around.dt)
            stuck += around.dt * 0.3
            return false
        }
        var way = gap / far
        let bend = 9 + actor.speed * 0.35
        if !last, far < bend {
            let turn = path[1] - next, length = simd_length(turn)
            if length > 1 {
                let spot = next + turn / length * min(length, bend - far)
                if around.paths.clear(here, spot, swims: swims, room: actor.girth), simd_length(spot - here) > 2 { way = simd_normalize(spot - here) }
            }
        }
        // 늘 같은 빠르기로 걷지 않는다.
        let ease: Float = last ? min(1, max(0.35, far / 12)) : 1, sway = 1 + 0.1 * sin(Float(around.now.truncatingRemainder(dividingBy: 600)) * 0.8 + Float(actor.folk.id.uuid.9))
        actor.move(way * ease, actor.pace.walk * pace * sway, swim: (act == .pose ? actor.pace.dash : actor.pace.swim * min(1.2, pace)) * sway, dt: around.dt, grid: around.paths.grid, quick: false)
        // 3초가 지나도록 이 마디에 더 다가가지 못하면 그만두고 다른 데로 간다. 막혔거나 둘레를 맴돌고 있는 것이다.
        if path.count != nearest.left || far < nearest.far - 1 { nearest = (path.count, far); stuck = 0 } else { stuck += around.dt }
        if stuck > 3 { path = [] }
        return path.isEmpty
    }

    private func meet(_ around: Around) {
        guard let friend, around.now < until, friend.stance != .sleep else { self.friend = nil; stand(around); rest(around, 1, 4); return }
        let gap = V2(friend.at.x, friend.at.z) - here, far = simd_length(gap)
        if !path.isEmpty, far > friend.reach + actor.reach + 7 {
            if advance(around), far > 60 { rest(around, 1, 3) }
            return
        }
        path = []
        stand(around)
        if far > 0.1 { actor.face(atan2(gap.x, gap.y), dt: around.dt) }
        // 마주 보고 고개를 끄덕인다.
        actor.gaze = friend.eyes
        let beat = Float(around.now.truncatingRemainder(dividingBy: 60)) + Float(actor.folk.id.uuid.2)
        actor.glance.x = max(0, sin(beat * 4)) * 0.14
        if until - around.now > 9, far < 60 {
            // 다 왔다. 이야기는 몇 초면 끝난다.
            until = around.now + Double(random.range(3.5, 7))
            around.others.first { $0 === friend }?.called = actor
        }
    }

    private func follow(_ around: Around) {
        guard let friend, around.now < until, friend.wet < 0.5 else { self.friend = nil; stand(around); rest(around, 1, 4); return }
        let gap = V2(friend.at.x, friend.at.z) - here, far = simd_length(gap)
        let keep = friend.reach + actor.reach + 5
        // 멈춰 선 뒤에는 어른이 조금 멀어져야 다시 따라간다. 뒤처질수록 종종걸음이 빨라진다.
        if far > keep + (actor.speed < 1 ? 6 : 0), around.paths.clear(here, V2(friend.at.x, friend.at.z) - gap / far * keep, swims: swims) {
            actor.move(gap / far, actor.pace.walk * (0.8 + min(1.3, (far - keep) / 16)), swim: actor.pace.swim, dt: around.dt, grid: around.paths.grid, quick: false)
        } else {
            stand(around)
            if far > 0.1 { actor.face(atan2(gap.x, gap.y), dt: around.dt, rate: 3) }
        }
        actor.gaze = friend.eyes
    }

    // 둘러보기. 주인공이 가까이 오면 대체로 쳐다보고, 가끔 폴짝 반긴다.
    private func look(_ around: Around) {
        guard actor.stance != .sleep else { actor.gaze = nil; return }
        if act == .meet || act == .follow || act == .warm { return }
        if let caller = actor.called {
            actor.called = nil
            join(caller, until: around.now + Double(random.range(3, 6)))
            return
        }
        let gap = around.hero.map { simd_length($0.at - actor.at) } ?? .infinity
        if around.now > lookUntil {
            looking = gap < 64 && chance(0.72)
            lookUntil = around.now + Double(looking ? random.range(2.5, 6) : random.range(1, 3.2))
            actor.glance = looking || chance(0.4) ? .zero : V3(random.range(-0.1, 0.12), random.range(-0.7, 0.7), random.range(-0.12, 0.12))
            if looking, gap < 34, around.now - greetedAt > 40, actor.still, actor.stance == .stand, around.hero?.still == true {
                greetedAt = around.now
                if chance(0.5) {
                    actor.bounce(0.7)
                    actor.happyUntil = around.now + 1.4
                }
            }
        }
        actor.gaze = looking && gap < 80 ? around.hero?.eyes : nil
        // 가만히 서 있을 때는 몸도 천천히 돌려 주인공을 본다.
        if looking, act == .idle, gap < 44, let hero = around.hero {
            let away = V2(hero.at.x, hero.at.z) - here, side = VillageActor.wrap(atan2(away.x, away.y) - actor.yaw)
            if abs(side) > 0.8 { actor.face(atan2(away.x, away.y), dt: around.dt, rate: 2.4) }
        }
    }
}
