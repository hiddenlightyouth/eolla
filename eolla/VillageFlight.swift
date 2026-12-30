import Foundation
import simd

// 마을에서 나는 새(사용자 요청, 2026-12-30). 스페이스로 오르고 Shift로 내려온다(docs/feature-village.md의 날기).
// 여기에는 종마다 다른 빠르기(VillageWings)와, 그때그때의 몸가짐을 고르고 날갯짓의 박자를 세는 일(VillageFlap)을 둔다. 자리를 옮기는 일은 VillageActor가, 부위에 넣는 일은 VillageBody가 한다.
// 몸가짐은 바탕화면에서 나는 새와 같은 것(PetFlight.Pose)을 쓴다.
nonisolated struct VillageWings: Sendable {
    let style: PetFlight.Style
    // 아기는 아직 날지 못한다. 뛰어오른 동안 짧은 날개를 파닥이며 천천히 내려온다.
    let flies: Bool
    // 앞으로 가는 빠르기, 스페이스를 누르고 있을 때 오르는 빠르기, 한 번 누를 때 솟는 빠르기, Shift로 내려오는 빠르기, 날개를 펴고 떨어지는 가장 빠른 빠르기(초당 칸).
    let speed: Float
    let lift: Float
    let kick: Float
    let sink: Float
    let drift: Float
    // 발이 이보다 높이 올라가지 않는다. 꼬마는 어른만큼 높이 날지 못한다. 스스로 나는 이웃은 큰 나무를 넘어야 하므로 꼬마라도 sky까지 오른다.
    let ceiling: Float
    static let sky: Float = 226

    // scale은 몸의 크기(VillageSize)다. 걸음(VillagePace)처럼 큰 새가 조금 더 빠르다.
    init?(_ gait: VillageBody.Gait, stage: String, scale: Float) {
        let pace: (speed: Float, lift: Float, kick: Float, sink: Float)
        switch gait {
        case .hop: (style, pace) = (.sparrow, (66, 36, 46, 44))
        case .strut: (style, pace) = (.eagle, (84, 36, 50, 46))
        case .gull: (style, pace) = (.gull, (76, 36, 48, 44))
        case .toddle: (style, pace) = (.owl, (62, 32, 44, 40))
        default: return nil
        }
        flies = stage != "baby"
        let size = (flies ? stage == "little" ? 0.88 : 1 : 0.78) * 0.94 * pow(scale / VillageSize.base, 0.3)
        (speed, lift, kick, sink) = (pace.speed * size, pace.lift * size, pace.kick * size, pace.sink * size)
        drift = flies ? 34 : 42
        ceiling = stage == "little" ? 120 : Self.sky
    }

    // 날 수 있는 펫인지. 몸을 만들기 전에 조작 안내(VillageHint)가 묻는다.
    static func flies(_ folk: VillageFolk) -> Bool { folk.family == "bird" && !["egg", "baby"].contains(folk.stage) }

    // 젓는 시간과 젓지 않고 미끄러지는 시간(초). 참새는 바쁘게 젓다가 잠깐 날개를 접고, 독수리와 갈매기는 몇 번 젓고 오래 바람을 탄다.
    var strokes: (beat: Float, glide: Float) {
        switch style {
        case .sparrow: (0.95, 0.34)
        case .eagle: (1.3, 4.4)
        case .gull: (1.05, 3.8)
        case .owl: (1.25, 2.3)
        }
    }
    // 꼬마와 아기는 더 바쁘게 젓는다.
    var hurry: CGFloat { flies ? ceiling < 200 ? 1.15 : 1 : 1.35 }
}

// 날갯짓 하나. 지금 할 몸가짐을 골라 짧게 따라가고(pose), 걷던 자세에서 넘어온 정도(weight)를 센다.
nonisolated struct VillageFlap: Sendable {
    // 발이 땅에서 떨어진 새의 사정.
    struct Air: Sendable {
        // 날고 있는지. 아니면 뛰어올랐거나 떨어지는 중이다.
        var flying = false
        // 오르내리는 빠르기(초당 칸)와 앞으로 가는 정도(0에서 1), 내려앉을 데까지의 높이(제 키로 센다).
        var rise: Float = 0
        var pace: Float = 0
        var gap: Float = 0
        // 내려앉으려는 참인지와, 스페이스를 막 누른 세기(1에서 잦아든다).
        var landing = false
        var tap: Float = 0
    }

    private(set) var pose = PetFlight.Pose()
    // 날갯짓의 박자(라디안), 걷던 자세에서 나는 자세로 넘어온 정도, 발이 떨어진 정도.
    private(set) var phase: CGFloat = .pi / 2
    private(set) var weight: Float = 0
    private(set) var up: Float = 0
    // 뜬 뒤와 내려앉은 뒤로 흐른 시간, 젓기와 미끄러지기를 번갈아 하는 박자.
    private var since: Float = 0
    private var landed: Float = 9
    private var cycle: Float = 0

    // 날개를 접고 걷는 자세로 다 돌아왔는지.
    var folded: Bool { weight == 0 && landed > 2 }

    mutating func step(_ air: Air?, _ wings: VillageWings, dt: Float) {
        guard dt > 0, air != nil || !folded else { return }
        if air != nil { (since, landed) = (landed > 0 ? 0 : since + dt, 0) } else { landed += dt }
        // 발은 바로 떨어지고, 내려앉으면 바로 걸을 수 있게 다리가 먼저 돌아온다.
        up = VillageActor.approach(up, air == nil ? 0 : 1, dt, air == nil ? 0.03 : 0.05)
        weight = air == nil ? max(0, weight - dt / 0.2) : min(1, weight + dt / 0.1)
        var goal = air.map { choose($0, wings, dt) } ?? PetFlight.landed(Double(landed), style: wings.style)
        goal.rate *= wings.hurry
        if air == nil, landed > 1.6 { goal = PetFlight.Pose(); if pose.settled { pose = goal } }
        pose.follow(goal, dt: CGFloat(dt), style: wings.style)
        // 첫 날갯짓은 늘 치켜든 날개를 내려치며 시작하고, 그만 저을 때는 젓던 자리에서 잦아든다.
        if goal.reach < 0.02, pose.reach < 0.08 { if pose.reach < 0.004 { phase = .pi / 2 } } else { phase += CGFloat(dt) * 2 * .pi * pose.rate }
    }

    private mutating func choose(_ air: Air, _ wings: VillageWings, _ dt: Float) -> PetFlight.Pose {
        let style = wings.style
        var goal: PetFlight.Pose
        let cruising = air.flying && since > 0.26 && air.pace > 0.35 && abs(air.rise) < 9
        cycle = cruising ? cycle + dt : 0
        if !air.flying {
            // 뛰어오를 때 힘껏 젓고, 날개로 받치며 내려온다.
            goal = air.rise > 6 ? PetFlight.launch(style) : air.gap < 0.45 ? PetFlight.flare(style) : PetFlight.descend(style)
            goal.reach = max(goal.reach, 0.7)
        } else if since < 0.26 {
            goal = PetFlight.launch(style)
        } else if air.rise > 9 {
            goal = PetFlight.climb(style)
        } else if air.landing || air.rise < 0, air.gap < 0.8, air.pace < 0.75 {
            goal = PetFlight.flare(style)
        } else if air.rise < -9 {
            goal = air.pace > 0.45 ? PetFlight.glide(style) : PetFlight.descend(style)
        } else if cruising {
            let strokes = wings.strokes
            goal = cycle.truncatingRemainder(dividingBy: strokes.beat + strokes.glide) < strokes.beat ? PetFlight.stroke(style) : PetFlight.glide(style)
        } else {
            goal = PetFlight.stay(style)
        }
        goal.reach *= CGFloat(1 + 0.15 * air.tap)
        goal.rate *= CGFloat(1 + 0.4 * air.tap)
        return goal
    }
}
