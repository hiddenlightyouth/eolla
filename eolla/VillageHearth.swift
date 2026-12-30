import Foundation
import simd

// 추운 날(5도 이하이거나 눈이 올 때)의 모닥불(docs/feature-village.md). 추위를 타는 만큼 종마다 다르게 모인다(사용자 요청, 2026-12-30).
// 언제 가고 얼마나 있을지는 마음(VillageMind)이 정하고, 여기에는 종마다의 버릇과 앉을 자리를 고르는 셈만 둔다.
nonisolated struct VillageWarmth: Sendable {
    // 할 일을 정할 때마다 불가로 갈 확률, 한 번 가서 머무는 시간(초), 돌담에서 코끝까지 띄우는 거리(칸).
    var need: Float
    var stay: ClosedRange<Float>
    var gap: Float
    // 앉아 있지 않고 엎드려 조는 비율. 밤에는 깨어 있는 종이 아니면 모두 잔다.
    var doze: Float
    // 같은 종족의 곁에 바짝 붙어 앉는지, 그루터기에 올라앉기를 좋아하는지, 불가를 떠나 있는 동안 신이 나서 뛰어다니는지.
    var huddles = false
    var climbs = false
    var frisky = false

    // 추운 날에도 불을 찾지 않는 종은 nil이다. 표에 없는 새 종은 종족의 보통 버릇을 따른다.
    static func of(_ folk: VillageFolk, snow: Bool) -> VillageWarmth? {
        // 알은 식으면 안 된다. 데굴데굴 굴러와 불 가까이에 있는다.
        if folk.isEgg { return VillageWarmth(need: 1, stay: 600...900, gap: 2, doze: 0) }
        guard var habit = kind(folk, snow: snow) else { return nil }
        // 아기는 추위를 더 타고, 어른 곁에 붙는다.
        if folk.stage == "baby" { (habit.need, habit.huddles, habit.climbs, habit.frisky) = (max(0.9, habit.need), true, false, false) }
        return habit
    }

    private static func kind(_ folk: VillageFolk, snow: Bool) -> VillageWarmth? {
        switch (folk.family, folk.species) {
        // 물범과 바다코끼리는 찬 바다에 사는 종이다. 두꺼운 지방이 있어 추운 날에도 물가와 바다에서 논다.
        case ("seal", _): nil
        // 도마뱀은 스스로 몸을 덥히지 못한다. 가장 먼저 와서 가장 바짝 붙고 좀처럼 떠나지 않는다.
        case ("lizard", _): VillageWarmth(need: 1, stay: 180...420, gap: 3, doze: 0.6)
        // 바다거북은 바닷가에 올라와 볕을 쬐듯 불을 쬐다가, 몸이 데워지면 바다로 돌아간다.
        case ("turtle", "hawksbill"), ("turtle", "coral"): VillageWarmth(need: 0.55, stay: 60...140, gap: 7, doze: 0.7)
        // 땅에 사는 거북도 변온동물이다. 느릿느릿 와서 오래 엎드려 있는다.
        case ("turtle", _): VillageWarmth(need: 1, stay: 200...420, gap: 4, doze: 0.6)
        // 고양이는 따뜻한 데를 귀신같이 찾는다. 털이 길고 빽빽하면 조금 떨어져 앉는다.
        case ("cat", "persian"), ("cat", "ragdoll"), ("cat", "mainecoon"): VillageWarmth(need: 0.7, stay: 60...150, gap: 10, doze: 0.5)
        case ("cat", _): VillageWarmth(need: 0.92, stay: 80...210, gap: 5, doze: 0.5, climbs: true)
        // 털이 곱슬하거나 짧아 속털이 없는 개는 추위를 탄다.
        case ("dog", "bichon"), ("dog", "poodle"): VillageWarmth(need: 0.88, stay: 70...160, gap: 6, doze: 0.3)
        case ("dog", "spotty"): VillageWarmth(need: 0.78, stay: 60...140, gap: 8, doze: 0.25)
        // 속털이 두꺼운 개는 눈밭이 더 좋다. 뛰어다니다가 이따금 들러 조금 떨어져 앉는다.
        case ("dog", _): VillageWarmth(need: snow ? 0.36 : 0.5, stay: 35...90, gap: 13, doze: 0.12, frisky: true)
        // 참새는 몸이 작아 금세 식는다. 서로 바짝 붙어 줄지어 앉는다.
        case ("bird", "sparrow"): VillageWarmth(need: 0.95, stay: 60...160, gap: 5, doze: 0.2, huddles: true, climbs: true)
        // 올빼미는 낮에는 불가에서 졸고 밤에는 깨어 있는다.
        case ("bird", "owl"): VillageWarmth(need: 0.7, stay: 90...220, gap: 13, doze: 0.75, climbs: true)
        // 독수리는 무리에서 떨어져 꼿꼿이 앉고, 깃털이 두꺼운 갈매기는 드물게 들른다.
        case ("bird", "eagle"): VillageWarmth(need: 0.5, stay: 50...120, gap: 19, doze: 0)
        case ("bird", "seagull"): VillageWarmth(need: 0.3, stay: 30...80, gap: 16, doze: 0.1)
        default: VillageWarmth(need: 0.7, stay: 60...150, gap: 8, doze: 0.3)
        }
    }
}

// 모닥불 둘레. 앉을 자리는 불을 보고 둥글게 늘어선다. 가까운 줄부터 채우고, 몸집이 크면 저절로 뒤로 간다.
nonisolated struct VillageHearth: Sendable {
    typealias V2 = SIMD2<Float>
    typealias V3 = SIMD3<Float>

    // 불의 자리와 둘레의 그루터기.
    let fire: V3
    let stools: [V3]

    // 앉을 자리와 바라볼 쪽. stool이면 그루터기 위다.
    struct Seat { let at: V2; let yaw: Float; let dozes: Bool; var stool: V3? }

    // 불에서 돌담 바깥까지의 거리와, 불을 쬐는 자리로 치는 데까지의 거리.
    static let ring: Float = 9
    static let reach: Float = 74
    // 처음 화면과 광장에서 불꽃이 보이게 비워 두는 쪽(동남쪽).
    static let mouth: Float = 0.58

    var center: V2 { V2(fire.x, fire.z) }
    var flame: V3 { fire + V3(0, 7, 0) }
    func warms(_ at: V2) -> Bool { simd_length(at - center) < Self.reach }
    func facing(_ at: V2) -> Float { atan2(center.x - at.x, center.y - at.y) }

    // 이미 있거나 오고 있는 이. 나란히 앉을 만큼만 떨어지면 된다.
    private struct Guest { let at: V2, yaw: Float, reach: Float, girth: Float, snout: Float, kin: Bool, head: Float }

    // 몸 하나가 차지하는 앞뒤 두 점. 두 점을 이은 줄에서 girth만큼이 몸이다(VillageActor.bumps와 같은 알약 모양).
    private static func spine(_ at: V2, _ yaw: Float, reach: Float, girth: Float, snout: Float) -> (back: V2, front: V2) {
        let way = V2(sin(yaw), cos(yaw))
        return (at - way * max(0, 2 * reach - snout - girth), at + way * max(0, snout - girth))
    }
    // 두 줄 사이의 가장 가까운 거리.
    private static func apart(_ a: (back: V2, front: V2), _ b: (back: V2, front: V2)) -> Float {
        func near(_ p: V2, _ line: (back: V2, front: V2)) -> Float {
            let along = line.front - line.back, long = simd_length_squared(along)
            return simd_length(p - (long < 0.01 ? line.back : line.back + along * min(1, max(0, simd_dot(p - line.back, along) / long))))
        }
        return min(min(near(a.back, b), near(a.front, b)), min(near(b.back, a), near(b.front, a)))
    }

    // actor가 앉을 자리. eye는 카메라가 있는 자리, hides는 거기 앉으면 카메라 앞에서 주인공을 가리는지다.
    // 안쪽 줄에 자리가 있으면 거기서 고르고, 없으면 한 줄씩 뒤로 물러난다.
    func seat(for actor: VillageActor, _ warmth: VillageWarmth, others: [VillageActor], hero: VillageActor?, eye: V2, paths: VillagePaths, random: inout VillageRandom, hides: (V2) -> Bool) -> Seat? {
        let here = V2(actor.at.x, actor.at.z), dozes = random.unit() < warmth.doze
        var guests: [Guest] = []
        for other in others + [hero].compactMap({ $0 }) where other !== actor {
            // 걸어오고 있는 이는 앉으려는 자리로 센다. 불가로 오는 것이면 불을 보고 앉는다.
            let there = other.bound ?? V2(other.at.x, other.at.z)
            guard simd_length(there - center) < Self.reach + 40 else { continue }
            guests.append(Guest(at: there, yaw: other.bound == nil ? other.yaw : facing(there), reach: other.reach, girth: other.girth, snout: other.snout, kin: other.folk.family == actor.folk.family, head: other.height))
        }
        // 그루터기가 비어 있으면 작은 펫은 이따금 그 위에 올라앉는다.
        if warmth.climbs, actor.gait != .egg, actor.reach < 8, random.unit() < 0.4 {
            for stool in stools.sorted(by: { simd_length(V2($0.x, $0.z) - here) < simd_length(V2($1.x, $1.z) - here) }) {
                let at = V2(stool.x, stool.z), foot = at + simd_normalize(at - center) * (7 + actor.snout)
                guard !guests.contains(where: { simd_length($0.at - at) < 7 + $0.girth }), !hides(at), paths.opens(foot) else { continue }
                return Seat(at: foot, yaw: facing(at), dozes: dozes, stool: stool)
            }
        }
        let first = Self.ring + warmth.gap + actor.snout, toward = atan2(eye.x - center.x, eye.y - center.y), watched = simd_length(eye - center) < 420
        for row in 0..<7 {
            var best: (seat: Seat, score: Float)?
            let base = first + Float(row) * 8, count = max(14, Int(base * 0.9)), start = random.range(0, 2 * .pi)
            for step in 0..<count {
                let angle = start + Float(step) / Float(count) * 2 * .pi, far = base + random.range(0, 2.5), way = V2(sin(angle), cos(angle)), at = center + way * far
                // 불꽃이 보이는 쪽은 작은 펫도 비워 둔다. 멀찍이 뒤에 앉을 때는 상관없다.
                if row < 3, abs(VillageActor.wrap(angle - Self.mouth)) < 0.3 + actor.girth / far { continue }
                guard paths.opens(at), paths.flat(at), paths.roomy(at, max(3.6, min(9, actor.girth))) else { continue }
                let tail = at + way * max(0, 2 * actor.reach - actor.snout)
                guard !paths.grid.solid(tail.x, tail.y), paths.grid.water(tail.x, tail.y) == nil, abs(paths.grid.floor(tail.x, tail.y) - paths.grid.floor(at.x, at.y)) < 5 else { continue }
                // 머리가 놓일 데도 비어 있어야 한다. 그루터기에 머리가 닿으면 물러났다 다가갔다 하며 앉지 못한다.
                let turned = atan2(-way.x, -way.y) + random.range(-1, 1) * (dozes ? 0.7 : 0.16)
                func clear(_ yaw: Float) -> Bool {
                    [actor.snout, actor.snout - 2, actor.snout * 0.7, actor.snout * 0.5].allSatisfy { let head = at + V2(sin(yaw), cos(yaw)) * $0; return !paths.grid.solid(head.x, head.y) }
                }
                guard clear(turned - 0.06), clear(turned), clear(turned + 0.06) else { continue }
                let yaw = atan2(-way.x, -way.y), mine = Self.spine(at, yaw, reach: actor.reach, girth: actor.girth, snout: actor.snout)
                var score = simd_length(at - here) * 0.05 + random.range(0, 7), clash = false
                for guest in guests {
                    let space = Self.apart(mine, Self.spine(guest.at, guest.yaw, reach: guest.reach, girth: guest.girth, snout: guest.snout)) - actor.girth - guest.girth
                    if space < 1.6 { clash = true; break }
                    // 붙어 앉기를 좋아하면 같은 종족의 바로 곁이 좋다.
                    if warmth.huddles, guest.kin, space < 5 { score -= 14 }
                    // 앞에 앉은 이의 등만 보이는 자리는 덜 좋다.
                    let gap = guest.at - center, inner = simd_length(gap)
                    if inner < far - 4, abs(VillageActor.wrap(atan2(gap.x, gap.y) - angle)) < (guest.girth + actor.girth * 0.5) / max(8, inner) { score += guest.head > actor.height * 0.8 ? 16 : 6 }
                }
                if clash || hides(at) { continue }
                // 얼굴이 보이게 카메라의 건너편을 조금 더 좋아한다.
                if watched { score += (1 + cos(angle - toward)) * 4 }
                if score < best?.score ?? .infinity { best = (Seat(at: at, yaw: turned, dozes: dozes), score) }
            }
            if let best { return best.seat }
        }
        return nil
    }
}
