import CoreGraphics
import Foundation

// 새가 나는 길 하나와 그때그때의 몸가짐(docs/eolla-rules.md 7-4절의 참새, 7-7절의 갈매기).
// 바탕화면 창을 옆으로 옮기는 쪽(DesktopPetController)과 몸을 그리는 쪽(PetSceneController)이 같은 길과 같은 시각을 써서 창과 날갯짓이 어긋나지 않는다.
// 순서는 웅크렸다 차고 오르기(lead), 날기(air), 내려앉아 날개 접기(settle)다. 아직 날지 못하는 아기 갈매기는 날개를 파닥이며 바닥을 달리므로 달리기(run)와 멈추기(skid)가 더 있다. 거리는 크기 1일 때의 pt, 높이는 장면 단위(칸), 각도는 라디안이다.
nonisolated struct PetFlight: Equatable, Sendable {
    let distance: CGFloat
    let height: CGFloat
    let lead: Double
    let air: Double
    // 아기는 아직 날지 못해 이만큼 나눠 파닥이며 뛴다. 1이면 한 번에 날아간다.
    let hops: Int
    // 날갯짓의 빠르기(초당 횟수에 곱한다). 작을수록 바쁘게 파닥인다.
    let hurry: CGFloat
    // 아기 갈매기가 달리며 빨라지는 시간과, 달리다 멈추는 시간.
    var run: Double = 0
    var skid: Double = 0
    var flyer = Flyer.sparrow
    static let settle = 0.28
    // 발이 다시 바닥에 닿는 시각.
    var touch: Double { lead + run + air }
    var length: Double { touch + skid + Self.settle }

    // 나는 방식. 작은 참새는 내내 바쁘게 파닥이고, 날개가 긴 갈매기는 몇 번 크게 젓고 나서 바람을 타고 길게 미끄러진다.
    enum Flyer: Sendable { case sparrow, gull }

    // 한 번에 옮겨 가는 거리(크기 1일 때 pt). 단계가 오를수록 멀리 난다.
    static func reach(_ stage: String?, _ flyer: Flyer = .sparrow) -> ClosedRange<CGFloat> {
        switch (flyer, stage) {
        case (.gull, "baby"): 30...70
        case (.gull, "little"): 80...190
        case (.gull, _): 160...340
        case (_, "baby"): 30...60
        case (_, "little"): 60...150
        default: 100...280
        }
    }

    // 놓아 둔 자리에서 양옆으로 돌아다니는 거리(크기 1일 때 pt). 걷는 친구와 아직 날지 못하는 아기는 110이고, 나는 새는 더 멀리까지 다녀온다.
    static func roam(_ stage: String?, _ flyer: Flyer = .sparrow) -> CGFloat { stage == "baby" ? 110 : flyer == .gull && stage != "little" ? 220 : 170 }

    // 옮겨 날기. 아기는 낮게 파닥이며 뛰고, 꼬마는 낮고 짧게, 어른은 높고 멀리 난다. 돌아서서 날 때(turning)는 조금 더 웅크린 채 몸을 돌린다.
    // ceiling은 넘지 않을 높이다. 모자를 쓴 새가 높이 날면 모자 끝이 바탕화면 창 위로 잘린다(PetSceneController.ceiling).
    static func trip(_ stage: String?, distance: CGFloat, turning: Bool = false, flyer: Flyer = .sparrow, ceiling: CGFloat = .infinity) -> PetFlight {
        if flyer == .gull { return gullTrip(stage, distance: distance, turning: turning, ceiling: ceiling) }
        let lead = turning ? 0.38 : 0.24
        switch stage {
        case "baby":
            let hops = max(2, Int((distance / 15).rounded()))
            return PetFlight(distance: distance, height: 2, lead: lead, air: Double(hops) * 0.36, hops: hops, hurry: 1.3)
        case "little":
            return PetFlight(distance: distance, height: min(ceiling, 8, 4.5 + distance / 40), lead: lead, air: max(0.95, Double(distance) / 100), hops: 1, hurry: 1.15)
        default:
            return PetFlight(distance: distance, height: min(ceiling, 13, 7.5 + distance / 30), lead: lead, air: max(1.15, Double(distance) / 135), hops: 1, hurry: 1)
        }
    }

    // 반가워 제자리에서 퍼덕이기. 바탕화면에서는 머리 바로 위에 말풍선이 떠 있어 높이 뜨지 않는다. small이면 눈 오는 날 가볍게 한 번 뛴다.
    static func flutter(_ stage: String?, small: Bool = false, flyer: Flyer = .sparrow) -> PetFlight {
        // 갈매기는 몇 번 저어 떠오른 뒤 날개를 활처럼 휘어 바람을 타고 제자리에 머문다. 아기는 아직 뜨지 못해 바닥에서 짧은 날개만 파닥인다.
        if flyer == .gull {
            return switch stage {
            case "baby": PetFlight(distance: 0, height: 0, lead: 0.14, air: small ? 0.6 : 1.3, hops: 1, hurry: 1.4, flyer: .gull)
            case "little": PetFlight(distance: 0, height: small ? 1.2 : 2.7, lead: 0.2, air: small ? 0.7 : 1.7, hops: 1, hurry: 1.15, flyer: .gull)
            default: PetFlight(distance: 0, height: small ? 1.4 : 3.5, lead: 0.2, air: small ? 0.75 : 2, hops: 1, hurry: 1, flyer: .gull)
            }
        }
        return switch (stage, small) {
        case ("baby", false): PetFlight(distance: 0, height: 1.5, lead: 0.14, air: 0.84, hops: 2, hurry: 1.3)
        case ("little", false): PetFlight(distance: 0, height: 2.8, lead: 0.14, air: 0.92, hops: 1, hurry: 1.12)
        case (_, false): PetFlight(distance: 0, height: 3.8, lead: 0.14, air: 1, hops: 1, hurry: 1)
        case (_, true): PetFlight(distance: 0, height: 1.4, lead: 0.1, air: 0.42, hops: 1, hurry: 1.2)
        }
    }

    // 갈매기의 옮겨 날기. 그 자리에서 박차고 올라 몇 번 크게 젓고, 날개를 활처럼 휘어 길게 미끄러지다가 날개로 바람을 막으며 사뿐히 내려선다.
    // 아기는 날지 못해 짧은 날개를 파닥이며 바닥을 달리기만 하고, 꼬마는 낮고 짧게 난다.
    private static func gullTrip(_ stage: String?, distance: CGFloat, turning: Bool, ceiling: CGFloat) -> PetFlight {
        switch stage {
        case "baby":
            PetFlight(distance: distance, height: 0, lead: turning ? 0.4 : 0.2, air: max(0.4, Double(distance) / 80), hops: 1, hurry: 1.4, run: 0.3, skid: 0.3, flyer: .gull)
        case "little":
            PetFlight(distance: distance, height: min(ceiling, 7, 4 + distance / 60), lead: turning ? 0.42 : 0.28, air: max(1.2, Double(distance) / 115), hops: 1, hurry: 1.15, flyer: .gull)
        default:
            PetFlight(distance: distance, height: min(ceiling, 11, 5.5 + distance / 55), lead: turning ? 0.42 : 0.28, air: max(1.6, Double(distance) / 140), hops: 1, hurry: 1, flyer: .gull)
        }
    }

    // 이보다 높이 떠 있으면 말풍선에 얼굴이 가린다. 반가워 퍼덕이는 높이(3.8)보다 조금 높다.
    static let bubbleLimit: CGFloat = 4

    // 지금까지 간 거리. 차고 오르며 붙고 내려앉으며 줄어든다.
    func travelled(at time: Double) -> CGFloat {
        if run > 0, skid > 0 {
            // 아기 갈매기: 달리며 빨라지고, 고르게 달리다가 천천히 멈춘다.
            let whole = run / 2 + air + skid / 2, t = min(run + air + skid, max(0, time - lead)), left = run + air + skid - t
            let part = t < run ? t * t / (2 * run) / whole : left > skid ? (t - run / 2) / whole : 1 - left * left / (2 * skid) / whole
            return distance * CGFloat(part)
        }
        let u = CGFloat(min(1, max(0, (time - lead) / air)))
        return distance * (hops > 1 ? u : u * u * (3 - 2 * u))
    }

    // 발의 높이. 처음 36% 동안 훌쩍 뛰어오르고, 가운데는 살짝 출렁이며, 62%부터 천천히 내려온다.
    func altitude(at time: Double) -> CGFloat {
        let u = CGFloat((time - lead - run) / air)
        guard u > 0, u < 1 else { return 0 }
        // 갈매기는 힘차게 떠올라 길게 미끄러져 내려온다. 제자리에서는 다 떠오른 높이에서 바람에 조금 내려앉았다 다시 떠오른다.
        if flyer == .gull {
            func ease(_ x: CGFloat) -> CGFloat { let x = min(1, max(0, x)); return x * x * (3 - 2 * x) }
            if distance == 0 {
                let hang = min(1, max(0, (u - 0.34) / 0.38))
                return height * (ease(u / 0.34) * (1 - ease((u - 0.72) / 0.28)) - 0.04 * (1 - cos(hang * 2 * .pi)))
            }
            return height * ease(u / 0.38) * (1 - ease((u - 0.56) / 0.44))
        }
        if hops > 1 {
            let x = (u * CGFloat(hops)).truncatingRemainder(dividingBy: 1)
            return height * 4 * x * (1 - x)
        }
        switch u {
        case ..<0.36: return height * sin(u / 0.36 * .pi / 2)
        case ..<0.62: return height * (1 - 0.1 * sin((u - 0.36) / 0.26 * .pi))
        default: return height * (1 + cos((u - 0.62) / 0.38 * .pi)) / 2
        }
    }

    // 몸가짐. 각도는 라디안이고, 펴고 접고 웅크리는 정도는 0에서 1이다.
    struct Pose: Equatable, Sendable {
        // 몸의 앞 숙임(음수면 앞을 든다)과 바닥에 대한 다리 각도(양수면 뒤로).
        var pitch: CGFloat = 0
        var legs: CGFloat = 0
        // 꼬리를 드는 각도와 부채처럼 펼친 정도.
        var tail: CGFloat = 0
        var fan: CGFloat = 0
        // 날개를 편 정도, 저을 때의 가운데 각도(양수면 위), 젓는 크기, 앞을 드는 각도, 초당 젓는 횟수.
        var open: CGFloat = 0
        var flap: CGFloat = 0
        var reach: CGFloat = 0
        var twist: CGFloat = 0
        var rate: CGFloat = 7.5
        // 다리를 굽혀 몸을 낮춘 정도.
        var crouch: CGFloat = 0
        // 고개를 앞으로 내민 정도, 발로 달리는 정도, 편 날개를 활처럼 휘어 바람을 타는 정도. 갈매기만 쓴다(PetGull.Air).
        var neck: CGFloat = 0
        var run: CGFloat = 0
        var arch: CGFloat = 0

        // 목표로 다가간다. 날개가 먼저 펴지고 몸과 다리가 조금 늦게 따라온다. 토막이 바뀌거나 도중에 들리고 놓여도 자세가 툭 끊기지 않는다.
        // 날개가 긴 갈매기는 slow만큼 느리게 따라오고, 접을 때는 더 천천히 접는다. 막 날아오르려다 그만두면 긴 날개가 한 프레임에 열 칸씩 접혔다.
        // 날개를 접는 동안에도 하던 박자로 마저 젓는다. 참새 박자로 바뀌면 접으면서 파르르 떨렸다.
        mutating func follow(_ goal: Pose, dt: CGFloat, slow: CGFloat = 1) {
            func move(_ value: inout CGFloat, _ target: CGFloat, _ tau: CGFloat) { value += (target - value) * (1 - exp(-dt / (tau * slow))) }
            move(&open, goal.open, slow > 1 && goal.open < open ? 0.05 : 0.035)
            move(&flap, goal.flap, 0.045)
            move(&reach, goal.reach, 0.045)
            move(&twist, goal.twist, 0.06)
            move(&pitch, goal.pitch, 0.06)
            move(&legs, goal.legs, 0.06)
            move(&tail, goal.tail, 0.05)
            move(&fan, goal.fan, 0.05)
            move(&crouch, goal.crouch, 0.045)
            move(&neck, goal.neck, 0.07)
            move(&run, goal.run, 0.05)
            move(&arch, goal.arch, 0.09)
            if slow == 1 || goal.reach > 0 { rate = goal.rate }
        }

        // 날개를 접고 바로 선 자세에 거의 닿았는지. 이때 접은 날개로 바꾸어도 몸이 툭 끊기지 않는다.
        var settled: Bool { max(abs(pitch), abs(legs), abs(tail), fan, open, reach, crouch, neck, run, arch) < 0.05 }

        // 박차고 오르기: 앞을 번쩍 들고 다리로 밀며 크게 젓는다.
        static let launch = Pose(pitch: -0.75, legs: 0.6, tail: -0.2, fan: 0.8, open: 1, flap: 0.15, reach: 1.05, twist: 0.45, rate: 9.5)
        static let climb = Pose(pitch: -0.4, legs: 1.15, tail: -0.05, fan: 0.3, open: 1, flap: 0.18, reach: 0.95, twist: 0.25, rate: 8.8)
        // 앞으로 날기: 몸을 눕히고 다리를 배에 붙인다.
        static let cruise = Pose(pitch: -0.06, legs: 1.35, open: 1, flap: 0.2, reach: 0.85, twist: 0.1, rate: 7.5)
        // 참새는 날다가 잠깐 날개를 접고 미끄러진다.
        static let glide = Pose(pitch: 0.08, legs: 1.35, open: 0.42, flap: 0.05, rate: 7.5)
        static let descend = Pose(pitch: -0.25, legs: 0.9, fan: 0.4, open: 1, flap: 0.22, reach: 0.8, twist: 0.3, rate: 8)
        // 내려앉기: 꼬리를 펼쳐 막고 몸을 세운 채 발을 앞으로 뻗는다.
        static let flare = Pose(pitch: -0.75, legs: -0.4, tail: -0.3, fan: 1, open: 1, flap: 0.3, reach: 1, twist: 0.7, rate: 9.5)
        // 제자리에 떠 있기. 들렸을 때와 반가울 때 쓴다. 날개 앞을 들어 앞에서도 넓은 면이 보인다.
        static let hover = Pose(pitch: -0.5, legs: 0.12, tail: -0.2, fan: 0.9, open: 1, flap: 0.25, reach: 0.9, twist: 0.75, rate: 8.5)
        // 화면 쪽으로 날아오기(보물상자).
        static let toward = Pose(pitch: -0.3, legs: 0.9, fan: 0.4, open: 1, flap: 0.2, reach: 0.95, twist: 0.6, rate: 8)
        // 아기의 파닥이며 뛰기.
        static let skip = Pose(pitch: -0.2, legs: 0.5, tail: -0.1, fan: 0.6, open: 1, flap: 0.3, reach: 0.95, twist: 0.4, rate: 9)

        // 여기부터 갈매기다. 날개가 길어 참새보다 느리고 깊게 젓는다.
        // 웅크렸다가(ready) 날개를 치켜들고(lifted), 박차고 올라(spring) 크게 저으며 떠오른다(mount).
        static let ready = Pose(pitch: 0.1, tail: 0.1, crouch: 1)
        static let lifted = Pose(pitch: 0.02, fan: 0.3, open: 1, flap: 1, twist: 0.15, rate: 4.8, crouch: 0.6)
        static let spring = Pose(pitch: -0.6, legs: 0.5, tail: -0.15, fan: 0.7, open: 1, flap: 0.12, reach: 1, twist: 0.4, rate: 4.8, neck: 0.1)
        static let mount = Pose(pitch: -0.28, legs: 1.1, tail: -0.05, fan: 0.3, open: 1, flap: 0.14, reach: 0.88, twist: 0.2, rate: 4.2, neck: 0.12)
        // 날개를 활처럼 휘어 바람을 타고 미끄러진다(soar). 멀리 갈 때는 도중에 두어 번 더 젓는다(stroke). 갈매기는 목을 뻗지 않고 움츠린 채 난다.
        static let soar = Pose(pitch: 0.04, legs: 1.45, fan: 0.35, open: 1, flap: 0.2, reach: 0.04, rate: 3.2, neck: 0.12, arch: 1)
        static let stroke = Pose(pitch: -0.06, legs: 1.45, fan: 0.2, open: 1, flap: 0.14, reach: 0.72, twist: 0.1, rate: 3.8, neck: 0.12)
        // 몸을 세우고 꼬리를 펴고 물갈퀴를 앞으로 내밀어 바람을 막으며 내려선다.
        static let brakes = Pose(pitch: -0.55, legs: -0.4, tail: -0.3, fan: 1, open: 1, flap: 0.35, reach: 0.6, twist: 0.6, rate: 4.6, neck: 0.1)
        // 제자리에서 바람을 타고 머물기(hang). 아기는 바닥에서 파닥이거나(applaud) 파닥이며 달린다(sprint).
        static let hang = Pose(pitch: -0.16, legs: 0.4, tail: -0.1, fan: 0.8, open: 1, flap: 0.05, reach: 0.07, twist: 0.3, rate: 3.2, neck: 0.1, arch: 1)
        static let applaud = Pose(pitch: -0.2, fan: 0.7, open: 1, flap: 0.25, reach: 0.85, twist: 0.35, rate: 4.4)
        static let sprint = Pose(pitch: 0.1, tail: 0.1, fan: 0.4, open: 1, flap: 0.25, reach: 0.8, twist: 0.1, rate: 4.4, neck: 0.4, run: 1)
        // 들리면 놀라 크게 젓다가(carried) 곧 날개를 편 채 바람을 탄다(drifting). 화면 쪽으로 날아올 때(visiting)는 고르게 젓는다.
        static let carried = Pose(pitch: -0.32, legs: 0.3, tail: -0.05, fan: 0.6, open: 1, flap: 0.25, reach: 0.8, twist: 0.5, rate: 4.2, neck: 0.1)
        static let drifting = Pose(pitch: -0.08, legs: 0.6, fan: 0.6, open: 1, flap: 0.12, reach: 0.06, twist: 0.25, rate: 3.2, neck: 0.1, arch: 1)
        static let visiting = Pose(pitch: -0.2, legs: 0.9, fan: 0.4, open: 1, flap: 0.15, reach: 0.8, twist: 0.4, rate: 4, neck: 0.12)
    }

    // 발이 닿은 지(아기 갈매기는 달리다 멈춘 지) since초 뒤의 몸가짐. 날개를 치켜든 채 다리를 굽혀 받고, 날개를 접으며 꼬리를 까딱 든다.
    static func landed(_ since: Double, _ flyer: Flyer = .sparrow) -> Pose {
        if flyer == .gull { return since < 0.1 ? Pose(fan: 0.5, open: 0.6, flap: 0.6, crouch: 0.6) : Pose() }
        return switch since {
        case ..<0.07: Pose(pitch: 0.08, fan: 0.5, open: 1, flap: 0.95, twist: 0.2, crouch: 1)
        case ..<0.15: Pose(pitch: 0.06, tail: 0.4, crouch: 0.4)
        default: Pose()
        }
    }

    func pose(at time: Double) -> Pose {
        if flyer == .gull {
            var pose = gullPose(at: time)
            pose.rate *= hurry
            return pose
        }
        if time < lead {
            // 웅크렸다가 날개를 치켜들며 일어선다.
            return time < lead * 0.45 ? Pose(pitch: 0.14, tail: 0.1, crouch: 1) : Pose(pitch: 0.05, fan: 0.3, open: 1, flap: 1.1, twist: 0.2, crouch: 0.75)
        }
        let u = (time - lead) / air
        guard u < 1 else { return Self.landed(time - lead - air) }
        var pose: Pose
        if hops > 1 {
            pose = distance > 0 ? .skip : .hover
        } else if distance == 0 {
            pose = u < 0.16 ? .launch : u < 0.72 ? .hover : .flare
        } else {
            pose = switch u {
            case ..<0.14: .launch
            case ..<0.36: .climb
            case ..<0.62: air >= 1 && (0.44..<0.54).contains(u) ? .glide : .cruise
            case ..<0.8: .descend
            default: .flare
            }
        }
        pose.rate *= hurry
        return pose
    }

    private func gullPose(at time: Double) -> Pose {
        if time < lead { return time < lead * 0.5 ? .ready : .lifted }
        guard time < touch + skid else { return Self.landed(time - touch - skid, .gull) }
        // 아직 날지 못하는 아기.
        guard height > 0 else { return distance > 0 ? .sprint : .applaud }
        let u = (time - lead) / air
        if distance == 0 { return air < 1 ? (u < 0.45 ? .spring : .brakes) : u < 0.3 ? .spring : u < 0.74 ? .hang : .brakes }
        return switch u {
        case ..<0.16: .spring
        case ..<0.36: .mount
        case ..<0.54: .soar
        case ..<0.62: air >= 1.9 ? .stroke : .soar
        case ..<0.82: .soar
        default: .brakes
        }
    }
}
