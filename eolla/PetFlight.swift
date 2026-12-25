import CoreGraphics
import Foundation

// 새가 나는 길 하나와 그때그때의 몸가짐(docs/eolla-rules.md 7-4절과 7-6절). 참새는 바쁘게 파닥이며 톡톡 날고, 올빼미는 큰 날개를 천천히 저으며 소리 없이 미끄러진다.
// 바탕화면 창을 옆으로 옮기는 쪽(DesktopPetController)과 몸을 그리는 쪽(PetSceneController)이 같은 길과 같은 시각을 써서 창과 날갯짓이 어긋나지 않는다.
// 순서는 웅크렸다 차고 오르기(lead), 날기(air), 내려앉아 날개 접기(settle)다. 거리는 크기 1일 때의 pt, 높이는 장면 단위(칸), 각도는 라디안이다.
nonisolated struct PetFlight: Equatable, Sendable {
    // 어느 새인지. 걷기, 나는 높이와 빠르기, 날갯짓과 몸가짐이 새마다 다르다. 모델의 걸음새(gait)로 정한다.
    enum Bird: Equatable, Sendable {
        case sparrow, owl

        init?(gait: String?) {
            switch gait {
            case "hop": self = .sparrow
            case "toddle": self = .owl
            default: return nil
            }
        }

        // 걷다가 멈춰 두리번거리기까지 가는 거리(크기 1일 때 pt)와 멈춰 있는 시간(초). 올빼미는 더 오래 걷고 더 오래 멈춰 둘러본다.
        var stroll: ClosedRange<CGFloat> { self == .owl ? 44...96 : 26...54 }
        var pause: ClosedRange<Double> { self == .owl ? 1.1...2 : 0.4...0.9 }
        // 걷는 빠르기(크기 1일 때 초당 pt)와 배고프거나 목마를 때의 빠르기. 올빼미는 짧은 다리로 뒤뚱뒤뚱 걸어 느리다.
        func pace(sulky: Bool) -> CGFloat { self == .owl ? sulky ? 21 : 32 : sulky ? 26 : 45 }
        // 자리를 옮길 때 걷지 않고 날 확률과 기분 좋을 때(PetStore.feelsLively)의 확률.
        func flies(lively: Bool) -> Double { self == .owl ? lively ? 0.8 : 0.5 : lively ? 0.9 : 0.6 }
        // 내려앉아 날개를 접는 시간(초).
        var settle: Double { self == .owl ? 0.46 : 0.28 }
        // 이보다 높이 떠 있으면 말풍선에 얼굴이 가린다(칸). 반가워 퍼덕이는 높이보다 조금 높다. 올빼미는 키가 커서 더 낮게 잡는다.
        var bubbleLimit: CGFloat { self == .owl ? 3 : 4 }
    }

    let distance: CGFloat
    let height: CGFloat
    let lead: Double
    let air: Double
    // 아기는 아직 날지 못해 이만큼 나눠 파닥이며 뛴다. 1이면 한 번에 날아간다.
    let hops: Int
    // 날갯짓의 빠르기(초당 횟수에 곱한다). 몸이 작을수록 바쁘게 파닥인다.
    let hurry: CGFloat
    var bird = Bird.sparrow
    var length: Double { lead + air + bird.settle }

    // 한 번에 옮겨 가는 거리(크기 1일 때 pt). 단계가 오를수록 멀리 난다. 올빼미는 느리게 날아 조금 덜 간다.
    static func reach(_ stage: String?, _ bird: Bird = .sparrow) -> ClosedRange<CGFloat> {
        switch (bird, stage) {
        case (.owl, "baby"): 30...55
        case (.owl, "little"): 70...140
        case (.owl, _): 100...240
        case (_, "baby"): 30...60
        case (_, "little"): 60...150
        default: 100...280
        }
    }

    // 놓아 둔 자리에서 양옆으로 돌아다니는 거리(크기 1일 때 pt). 걷는 친구와 아직 날지 못하는 아기는 110이고, 나는 새는 더 멀리까지 다녀온다.
    static func roam(_ stage: String?) -> CGFloat { stage == "baby" ? 110 : 170 }

    // 옮겨 날기. 아기는 낮게 파닥이며 뛰고, 꼬마는 낮고 짧게, 어른은 높고 멀리 난다. 돌아서서 날 때(turning)는 조금 더 웅크린 채 몸을 돌린다.
    // ceiling은 넘지 않을 높이다. 모자를 쓴 새가 높이 날면 모자 끝이 바탕화면 창 위로 잘린다(PetSceneController.ceiling).
    static func trip(_ stage: String?, distance: CGFloat, turning: Bool = false, bird: Bird = .sparrow, ceiling: CGFloat = .infinity) -> PetFlight {
        if bird == .owl {
            // 올빼미는 몸이 무거워 더 깊이 웅크렸다가 큰 날개로 두어 번 저어 오르고, 높이 뜨지 않고 길게 미끄러진다.
            let lead = turning ? 0.52 : 0.36
            switch stage {
            case "baby":
                let hops = max(2, Int((distance / 17).rounded()))
                return PetFlight(distance: distance, height: 1.7, lead: lead, air: Double(hops) * 0.48, hops: hops, hurry: 1.5, bird: bird)
            case "little":
                return PetFlight(distance: distance, height: min(ceiling, 6.5, 3.8 + distance / 50), lead: lead, air: max(1.25, Double(distance) / 80), hops: 1, hurry: 1.2, bird: bird)
            default:
                return PetFlight(distance: distance, height: min(ceiling, 8.5, 5.4 + distance / 70), lead: lead, air: max(1.5, Double(distance) / 100), hops: 1, hurry: 1, bird: bird)
            }
        }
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
    static func flutter(_ stage: String?, small: Bool = false, bird: Bird = .sparrow) -> PetFlight {
        if bird == .owl {
            return switch (stage, small) {
            case ("baby", false): PetFlight(distance: 0, height: 1.2, lead: 0.2, air: 1.04, hops: 2, hurry: 1.5, bird: bird)
            case ("little", false): PetFlight(distance: 0, height: 1.9, lead: 0.2, air: 1.15, hops: 1, hurry: 1.2, bird: bird)
            case (_, false): PetFlight(distance: 0, height: 2.4, lead: 0.2, air: 1.3, hops: 1, hurry: 1, bird: bird)
            case (_, true): PetFlight(distance: 0, height: 1, lead: 0.14, air: 0.56, hops: 1, hurry: 1.4, bird: bird)
            }
        }
        return switch (stage, small) {
        case ("baby", false): PetFlight(distance: 0, height: 1.5, lead: 0.14, air: 0.84, hops: 2, hurry: 1.3)
        case ("little", false): PetFlight(distance: 0, height: 2.8, lead: 0.14, air: 0.92, hops: 1, hurry: 1.12)
        case (_, false): PetFlight(distance: 0, height: 3.8, lead: 0.14, air: 1, hops: 1, hurry: 1)
        case (_, true): PetFlight(distance: 0, height: 1.4, lead: 0.1, air: 0.42, hops: 1, hurry: 1.2)
        }
    }

    // 지금까지 간 거리. 차고 오르며 붙고 내려앉으며 줄어든다.
    func travelled(at time: Double) -> CGFloat {
        let u = CGFloat(min(1, max(0, (time - lead) / air)))
        return distance * (hops > 1 ? u : u * u * (3 - 2 * u))
    }

    // 발의 높이. 처음 36% 동안 훌쩍 뛰어오르고, 가운데는 살짝 출렁이며, 62%부터 천천히 내려온다.
    func altitude(at time: Double) -> CGFloat {
        let u = CGFloat((time - lead) / air)
        guard u > 0, u < 1 else { return 0 }
        if hops > 1 {
            let x = (u * CGFloat(hops)).truncatingRemainder(dividingBy: 1)
            return height * 4 * x * (1 - x)
        }
        if bird == .owl {
            // 출렁이지 않는다. 크게 저어 떠오른 뒤 가장 높은 곳에서부터 길고 고르게 미끄러져 내려온다.
            let top: CGFloat = 0.38
            return u < top ? height * sin(u / top * .pi / 2) : height * (1 + cos((u - top) / (1 - top) * .pi)) / 2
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

        // 목표로 다가간다. 날개가 먼저 펴지고 몸과 다리가 조금 늦게 따라온다. 토막이 바뀌거나 도중에 들리고 놓여도 자세가 툭 끊기지 않는다.
        // ease가 클수록 느긋하게 따라간다. 올빼미는 몸가짐이 천천히 이어진다.
        mutating func follow(_ goal: Pose, dt: CGFloat, ease: CGFloat = 1) {
            func move(_ value: inout CGFloat, _ target: CGFloat, _ tau: CGFloat) { value += (target - value) * (1 - exp(-dt / (tau * ease))) }
            move(&open, goal.open, 0.035)
            move(&flap, goal.flap, 0.045)
            move(&reach, goal.reach, 0.045)
            move(&twist, goal.twist, 0.06)
            move(&pitch, goal.pitch, 0.06)
            move(&legs, goal.legs, 0.06)
            move(&tail, goal.tail, 0.05)
            move(&fan, goal.fan, 0.05)
            move(&crouch, goal.crouch, 0.045)
            rate = goal.rate
        }

        // 날개를 접고 바로 선 자세에 거의 닿았는지. 이때 접은 날개로 바꾸어도 몸이 툭 끊기지 않는다.
        var settled: Bool { max(abs(pitch), abs(legs), abs(tail), fan, open, reach, crouch) < 0.05 }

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

        // 올빼미. 선 몸이 곧아 앞으로 날 때는 몸을 크게 눕힌다(pitch가 양수). 날개는 몸이 누운 만큼 되돌려 늘 바닥과 나란하다(PetSceneController.poseWing의 level).
        static let owlLaunch = Pose(pitch: 0.3, legs: 0.5, tail: -0.2, fan: 0.7, open: 1, flap: 0.25, reach: 1.05, twist: 0.35, rate: 3.6)
        static let owlClimb = Pose(pitch: 0.8, legs: 1.15, fan: 0.3, open: 1, flap: 0.2, reach: 0.9, twist: 0.15, rate: 3.1)
        // 젓지 않고 두 날개를 살짝 치켜든 채 미끄러진다. 올빼미 날기의 거의 절반이다.
        static let owlGlide = Pose(pitch: 1, legs: 1.45, fan: 0.2, open: 1, flap: 0.16, rate: 3.1)
        static let owlDescend = Pose(pitch: 0.7, legs: 0.9, fan: 0.5, open: 1, flap: 0.3, reach: 0.25, twist: 0.2, rate: 2.8)
        static let owlFlare = Pose(pitch: -0.12, legs: -0.4, tail: -0.3, fan: 1, open: 1, flap: 0.35, reach: 0.85, twist: 0.6, rate: 3.8)
        static let owlHover = Pose(pitch: -0.08, legs: 0.15, tail: -0.15, fan: 0.8, open: 1, flap: 0.2, reach: 0.8, twist: 0.75, rate: 3.2)
        static let owlToward = Pose(pitch: 0.45, legs: 0.9, fan: 0.5, open: 1, flap: 0.2, reach: 0.85, twist: 0.4, rate: 3.2)
        static let owlSkip = Pose(pitch: 0.12, legs: 0.35, tail: -0.1, fan: 0.6, open: 1, flap: 0.3, reach: 0.9, twist: 0.45, rate: 3.4)
    }

    // 제자리에 떠 있기와 화면 쪽으로 날아오기(PetSceneController.stepAir).
    static func hover(_ bird: Bird) -> Pose { bird == .owl ? .owlHover : .hover }
    static func toward(_ bird: Bird) -> Pose { bird == .owl ? .owlToward : .toward }
    // 나는 까닭이 없어져 스스로 내려앉을 때. 높으면 앞을 보고 내려오고, 바닥이 가까우면 몸을 세워 막는다.
    static func falling(_ bird: Bird, from height: CGFloat) -> Pose {
        bird == .owl ? height > 3 ? .owlDescend : .owlFlare : height > 3 ? .descend : .flare
    }

    // 발이 닿은 지 since초 뒤의 몸가짐. 날개를 치켜든 채 다리를 굽혀 받고, 날개를 접으며 꼬리를 까딱 든다.
    static func landed(_ since: Double, _ bird: Bird = .sparrow) -> Pose {
        if bird == .owl {
            // 올빼미는 큰 날개를 위로 모았다가 천천히 접는다.
            return switch since {
            case ..<0.1: Pose(pitch: 0.12, fan: 0.6, open: 1, flap: 0.8, twist: 0.2, crouch: 1)
            case ..<0.24: Pose(pitch: 0.08, tail: 0.15, open: 0.35, flap: 0.5, crouch: 0.7)
            default: Pose()
            }
        }
        return switch since {
        case ..<0.07: Pose(pitch: 0.08, fan: 0.5, open: 1, flap: 0.95, twist: 0.2, crouch: 1)
        case ..<0.15: Pose(pitch: 0.06, tail: 0.4, crouch: 0.4)
        default: Pose()
        }
    }

    func pose(at time: Double) -> Pose {
        if bird == .owl { return owlPose(at: time) }
        if time < lead {
            // 웅크렸다가 날개를 치켜들며 일어선다.
            return time < lead * 0.45 ? Pose(pitch: 0.14, tail: 0.1, crouch: 1) : Pose(pitch: 0.05, fan: 0.3, open: 1, flap: 1.1, twist: 0.2, crouch: 0.75)
        }
        let u = (time - lead) / air
        guard u < 1 else { return Self.landed(time - lead - air, bird) }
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

    private func owlPose(at time: Double) -> Pose {
        if time < lead {
            return time < lead * 0.5 ? Pose(pitch: 0.2, tail: 0.1, crouch: 1) : Pose(pitch: 0.12, fan: 0.4, open: 1, flap: 0.95, twist: 0.2, crouch: 0.9)
        }
        let u = (time - lead) / air
        guard u < 1 else { return Self.landed(time - lead - air, bird) }
        var pose: Pose
        if hops > 1 {
            pose = distance > 0 ? .owlSkip : .owlHover
        } else if distance == 0 {
            pose = u < 0.75 ? .owlHover : .owlFlare
        } else {
            pose = switch u {
            case ..<0.12: .owlLaunch
            case ..<0.38: .owlClimb
            case ..<0.68: .owlGlide
            case ..<0.84: .owlDescend
            default: .owlFlare
            }
        }
        pose.rate *= hurry
        return pose
    }
}
