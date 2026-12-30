import CoreGraphics
import Foundation

// 새가 나는 길 하나와 그때그때의 몸가짐(docs/eolla-rules.md 7-4절의 참새, 7-5절의 독수리, 7-6절의 올빼미, 7-7절의 갈매기). 종마다 나는 모습(Style)이 다르다.
// 바탕화면 창을 옆으로 옮기는 쪽(DesktopPetController)과 몸을 그리는 쪽(PetSceneController)이 같은 길과 같은 시각을 써서 창과 날갯짓이 어긋나지 않는다.
// 순서는 웅크렸다 차고 오르기(lead), 날기(air), 내려앉아 날개 접기(settle)다. 아직 날지 못하는 아기 갈매기는 날개를 파닥이며 바닥을 달리므로 달리기(run)와 멈추기(skid)가 더 있다.
// 거리는 크기 1일 때의 pt, 높이는 장면 단위(칸), 각도는 라디안이다.
nonisolated struct PetFlight: Equatable, Sendable {
    // 나는 모습. 참새는 바쁜 날갯짓으로 포르르 날고, 독수리는 크게 몇 번 저어 오른 뒤 날개를 편 채 미끄러진다. 날개가 긴 갈매기는 몇 번 크게 젓고 나서 날개를 활처럼 휘어 바람을 탄다.
    // 올빼미는 큰 날개를 천천히 저으며 소리 없이 미끄러진다.
    enum Style: Sendable {
        case sparrow, eagle, gull, owl
        // 몸가짐이 바뀌는 데 걸리는 시간에 곱한다. 날개가 크고 몸이 무거우면 천천히 움직인다.
        var inertia: CGFloat {
            switch self {
            case .sparrow: 1
            case .eagle: 2.4
            case .gull: 1.6
            case .owl: 1.8
            }
        }
        // 나는 까닭이 없어져 그 높이에서 스스로 내려앉는 데 걸리는 시간. 높을수록 오래 걸린다. 독수리는 천천히, 갈매기는 편 날개로 바람을 안고 조금 더 천천히 내려온다.
        func fall(from height: CGFloat) -> CGFloat { ((self == .gull ? 0.5 : 0.3) + 0.04 * height) * (self == .eagle ? 1.8 : 1) }
        // 발이 닿은 뒤 내려앉는 몸가짐(landed)을 지키는 시간과, 날개를 다 접고 일을 마치기까지의 시간.
        var perch: Double { self == .eagle ? 0.55 : 0.24 }
        var settle: Double { self == .eagle ? 0.8 : self == .owl ? 0.46 : 0.28 }
        // 바탕화면에서 조금 가다가 멈춰 두리번거리는 새가 이어 가는 거리(크기 1일 때 pt)와 멈춰 있는 시간(초). 올빼미는 참새보다 오래 걷고 오래 멈춰 둘러본다.
        // 독수리와 갈매기는 멈추지 않고 이어 걷는다(nil).
        var stroll: (length: ClosedRange<CGFloat>, pause: ClosedRange<Double>)? {
            switch self {
            case .sparrow: (26...54, 0.4...0.9)
            case .owl: (44...96, 1.1...2)
            case .eagle, .gull: nil
            }
        }
        // 이보다 높이 떠 있으면 말풍선에 얼굴이 가린다(칸). 반가워 퍼덕이는 높이보다 조금 높다. 올빼미는 키가 커서 더 낮게 잡는다.
        var bubbleLimit: CGFloat { self == .owl ? 3 : 4 }
    }
    let style: Style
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
    // 발이 다시 바닥에 닿는 시각.
    var touch: Double { lead + run + air }
    var length: Double { touch + skid + style.settle }

    // 한 번에 옮겨 가는 거리(크기 1일 때 pt). 단계가 오를수록 멀리 난다. 독수리와 갈매기는 미끄러질 자리가 있어야 해서 조금 더 멀리 간다. 올빼미는 느리게 날아 조금 덜 간다.
    static func reach(_ stage: String?, style: Style) -> ClosedRange<CGFloat> {
        switch (style, stage) {
        case (.gull, "baby"): 30...70
        case (.gull, "little"): 80...190
        case (.gull, _): 160...340
        case (.owl, "baby"): 30...55
        case (.owl, "little"): 70...140
        case (.owl, _): 100...240
        case (_, "baby"): 30...60
        case (.eagle, "little"): 80...170
        case (.eagle, _): 140...300
        case (_, "little"): 60...150
        default: 100...280
        }
    }

    // 놓아 둔 자리에서 양옆으로 돌아다니는 거리(크기 1일 때 pt). 걷는 친구와 아직 날지 못하는 아기는 110이고, 나는 새는 더 멀리까지 다녀온다. 멀리 미끄러지는 갈매기 어른이 가장 넓게 다닌다.
    static func roam(_ stage: String?, style: Style) -> CGFloat { stage == "baby" ? 110 : style == .gull && stage != "little" ? 220 : 170 }

    // 옮겨 날기. 아기는 낮게 파닥이며 뛰고, 꼬마는 낮고 짧게, 어른은 높고 멀리 난다. 돌아서서 날 때(turning)는 조금 더 웅크린 채 몸을 돌린다.
    // 독수리는 오래 웅크렸다가 천천히 난다. 편 날개가 창 위쪽에서 잘리지 않게 참새보다 낮게 뜬다.
    // ceiling은 넘지 않을 높이다. 모자를 쓴 새가 높이 날면 모자 끝이 바탕화면 창 위로 잘린다(PetSceneController.ceiling). 아기는 거의 뜨지 않아 쓰지 않는다.
    static func trip(_ stage: String?, distance: CGFloat, turning: Bool = false, style: Style, ceiling: CGFloat = .infinity) -> PetFlight {
        if style == .gull { return gullTrip(stage, distance: distance, turning: turning, ceiling: ceiling) }
        if style == .owl { return owlTrip(stage, distance: distance, turning: turning, ceiling: ceiling) }
        if style == .eagle {
            let lead = turning ? 0.66 : 0.5
            switch stage {
            case "baby":
                let hops = max(2, Int((distance / 20).rounded()))
                return PetFlight(style: style, distance: distance, height: 2.2, lead: lead, air: Double(hops) * 0.5, hops: hops, hurry: 1)
            case "little":
                return PetFlight(style: style, distance: distance, height: min(ceiling, 4.8, 2.6 + distance / 60), lead: lead, air: max(1.5, Double(distance) / 95), hops: 1, hurry: 1.15)
            default:
                return PetFlight(style: style, distance: distance, height: min(ceiling, 5.5, 3 + distance / 80), lead: lead, air: max(1.8, Double(distance) / 105), hops: 1, hurry: 1)
            }
        }
        let lead = turning ? 0.38 : 0.24
        switch stage {
        case "baby":
            let hops = max(2, Int((distance / 15).rounded()))
            return PetFlight(style: style, distance: distance, height: 2, lead: lead, air: Double(hops) * 0.36, hops: hops, hurry: 1.3)
        case "little":
            return PetFlight(style: style, distance: distance, height: min(ceiling, 8, 4.5 + distance / 40), lead: lead, air: max(0.95, Double(distance) / 100), hops: 1, hurry: 1.15)
        default:
            return PetFlight(style: style, distance: distance, height: min(ceiling, 13, 7.5 + distance / 30), lead: lead, air: max(1.15, Double(distance) / 135), hops: 1, hurry: 1)
        }
    }

    // 갈매기의 옮겨 날기. 그 자리에서 박차고 올라 몇 번 크게 젓고, 날개를 활처럼 휘어 길게 미끄러지다가 날개로 바람을 막으며 사뿐히 내려선다.
    // 아기는 날지 못해 짧은 날개를 파닥이며 바닥을 달리기만 하고, 꼬마는 낮고 짧게 난다.
    private static func gullTrip(_ stage: String?, distance: CGFloat, turning: Bool, ceiling: CGFloat) -> PetFlight {
        switch stage {
        case "baby":
            PetFlight(style: .gull, distance: distance, height: 0, lead: turning ? 0.4 : 0.2, air: max(0.4, Double(distance) / 80), hops: 1, hurry: 1.4, run: 0.3, skid: 0.3)
        case "little":
            PetFlight(style: .gull, distance: distance, height: min(ceiling, 7, 4 + distance / 60), lead: turning ? 0.42 : 0.28, air: max(1.2, Double(distance) / 115), hops: 1, hurry: 1.15)
        default:
            PetFlight(style: .gull, distance: distance, height: min(ceiling, 11, 5.5 + distance / 55), lead: turning ? 0.42 : 0.28, air: max(1.6, Double(distance) / 140), hops: 1, hurry: 1)
        }
    }

    // 올빼미의 옮겨 날기. 몸이 무거워 더 깊이 웅크렸다가 큰 날개로 두어 번 저어 오르고, 높이 뜨지 않고 길게 미끄러진다.
    private static func owlTrip(_ stage: String?, distance: CGFloat, turning: Bool, ceiling: CGFloat) -> PetFlight {
        let lead = turning ? 0.52 : 0.36
        switch stage {
        case "baby":
            let hops = max(2, Int((distance / 17).rounded()))
            return PetFlight(style: .owl, distance: distance, height: 1.7, lead: lead, air: Double(hops) * 0.48, hops: hops, hurry: 1.5)
        case "little":
            return PetFlight(style: .owl, distance: distance, height: min(ceiling, 6.5, 3.8 + distance / 50), lead: lead, air: max(1.25, Double(distance) / 80), hops: 1, hurry: 1.2)
        default:
            return PetFlight(style: .owl, distance: distance, height: min(ceiling, 8.5, 5.4 + distance / 70), lead: lead, air: max(1.5, Double(distance) / 100), hops: 1, hurry: 1)
        }
    }

    // 반가워 제자리에서 퍼덕이기. 바탕화면에서는 머리 바로 위에 말풍선이 떠 있어 높이 뜨지 않는다. small이면 눈 오는 날 가볍게 한 번 뛴다.
    // 독수리는 반가워도 뛰지 않는다(PetSceneController.greeted와 animate). 갈매기는 몇 번 저어 떠오른 뒤 날개를 활처럼 휘어 바람을 타고 제자리에 머문다. 아기는 아직 뜨지 못해 바닥에서 짧은 날개만 파닥인다.
    static func flutter(_ stage: String?, small: Bool = false, style: Style = .sparrow) -> PetFlight {
        if style == .gull {
            return switch stage {
            case "baby": PetFlight(style: style, distance: 0, height: 0, lead: 0.14, air: small ? 0.6 : 1.3, hops: 1, hurry: 1.4)
            case "little": PetFlight(style: style, distance: 0, height: small ? 1.2 : 2.7, lead: 0.2, air: small ? 0.7 : 1.7, hops: 1, hurry: 1.15)
            default: PetFlight(style: style, distance: 0, height: small ? 1.4 : 3.5, lead: 0.2, air: small ? 0.75 : 2, hops: 1, hurry: 1)
            }
        }
        if style == .owl {
            return switch (stage, small) {
            case ("baby", false): PetFlight(style: style, distance: 0, height: 1.2, lead: 0.2, air: 1.04, hops: 2, hurry: 1.5)
            case ("little", false): PetFlight(style: style, distance: 0, height: 1.9, lead: 0.2, air: 1.15, hops: 1, hurry: 1.2)
            case (_, false): PetFlight(style: style, distance: 0, height: 2.4, lead: 0.2, air: 1.3, hops: 1, hurry: 1)
            case (_, true): PetFlight(style: style, distance: 0, height: 1, lead: 0.14, air: 0.56, hops: 1, hurry: 1.4)
            }
        }
        return switch (stage, small) {
        case ("baby", false): PetFlight(style: .sparrow, distance: 0, height: 1.5, lead: 0.14, air: 0.84, hops: 2, hurry: 1.3)
        case ("little", false): PetFlight(style: .sparrow, distance: 0, height: 2.8, lead: 0.14, air: 0.92, hops: 1, hurry: 1.12)
        case (_, false): PetFlight(style: .sparrow, distance: 0, height: 3.8, lead: 0.14, air: 1, hops: 1, hurry: 1)
        case (_, true): PetFlight(style: .sparrow, distance: 0, height: 1.4, lead: 0.1, air: 0.42, hops: 1, hurry: 1.2)
        }
    }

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
    // 독수리는 32% 동안 저어 오른 뒤 42%부터 길게 미끄러져 내려온다. 올빼미는 출렁이지 않고, 가장 높은 곳(38%)에서부터 길고 고르게 미끄러져 내려온다.
    func altitude(at time: Double) -> CGFloat {
        let u = CGFloat((time - lead - run) / air)
        guard u > 0, u < 1 else { return 0 }
        // 갈매기는 힘차게 떠올라 길게 미끄러져 내려온다. 제자리에서는 다 떠오른 높이에서 바람에 조금 내려앉았다 다시 떠오른다.
        if style == .gull {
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
        if style == .eagle {
            switch u {
            case ..<0.32: return height * sin(u / 0.32 * .pi / 2)
            case ..<0.42: return height
            default: return height * (1 + cos((u - 0.42) / 0.58 * .pi)) / 2
            }
        }
        if style == .owl {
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
        // 고개를 앞으로 내민 정도, 발로 달리는 정도, 편 날개를 활처럼 휘어 바람을 타는 정도. 갈매기만 쓴다(PetGull.Air).
        var neck: CGFloat = 0
        var run: CGFloat = 0
        var arch: CGFloat = 0

        // 목표로 다가간다. 날개가 먼저 펴지고 몸과 다리가 조금 늦게 따라온다. 토막이 바뀌거나 도중에 들리고 놓여도 자세가 툭 끊기지 않는다.
        // 날개가 크고 무거울수록 천천히 다가간다(Style.inertia). 갈매기는 접을 때 더 천천히 접는다. 막 날아오르려다 그만두면 긴 날개가 한 프레임에 열 칸씩 접혔다.
        // 갈매기는 날개를 접는 동안에도 하던 박자로 마저 젓는다. 참새 박자로 바뀌면 접으면서 파르르 떨렸다.
        mutating func follow(_ goal: Pose, dt: CGFloat, style: Style = .sparrow) {
            func move(_ value: inout CGFloat, _ target: CGFloat, _ tau: CGFloat) { value += (target - value) * (1 - exp(-dt / (tau * style.inertia))) }
            move(&open, goal.open, style == .gull && goal.open < open ? 0.05 : 0.035)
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
            if style != .gull || goal.reach > 0 { rate = goal.rate }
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
    }

    // 독수리의 몸가짐. 참새와 같은 토막이지만 몸을 앞으로 눕혀 날고, 날갯짓은 초당 세 번 안팎으로 느리고 크다.
    private enum Eagle {
        static let launch = Pose(pitch: 0.2, legs: 0.5, tail: -0.1, fan: 0.6, open: 1, flap: 0.1, reach: 0.95, twist: 0.3, rate: 3.2)
        static let climb = Pose(pitch: 0.4, legs: 0.95, fan: 0.3, open: 1, flap: 0.02, reach: 0.7, twist: 0.2, rate: 2.8)
        // 날개를 편 채 미끄러지기. 거의 젓지 않는다. 두 날개를 V자로 치켜들고 앞을 조금 들어, 옆에서 봐도 넓은 면이 보인다. 수평으로 펴면 얇은 선으로 보였다.
        static let soar = Pose(pitch: 0.6, legs: 1.35, tail: 0.1, fan: 0.35, open: 1, flap: 0.5, reach: 0.05, twist: 0.35, rate: 1.2)
        static let descend = Pose(pitch: 0.1, legs: 0.2, fan: 0.6, open: 1, flap: 0.3, reach: 0.4, twist: 0.9, rate: 2.6)
        // 내려앉기: 몸을 세우고 발톱을 앞으로 뻗은 채 날개로 크게 막는다.
        static let flare = Pose(pitch: -0.25, legs: -0.5, tail: -0.35, fan: 1, open: 1, flap: 0.35, reach: 0.55, twist: 1.1, rate: 3)
        // 들렸을 때. 버둥거리지 않고 느긋하게 크게 젓는다. 앞에서 날개의 넓은 면이 보이게 날개를 세운다.
        static let hover = Pose(pitch: -0.1, legs: 0.1, tail: -0.1, fan: 0.7, open: 1, flap: 0.2, reach: 0.7, twist: 1, rate: 2.6)
        static let toward = Pose(pitch: 0.35, legs: 1.1, fan: 0.4, open: 1, flap: 0.18, reach: 0.6, twist: 0.7, rate: 2.4)
        static let skip = Pose(pitch: 0.05, legs: 0.4, tail: -0.1, fan: 0.6, open: 1, flap: 0.3, reach: 0.85, twist: 0.4, rate: 4)
    }

    // 갈매기의 몸가짐. 날개가 길어 참새보다 느리고 깊게 젓는다.
    private enum Gull {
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

    // 올빼미의 몸가짐. 선 몸이 곧아 앞으로 날 때는 몸을 크게 눕힌다(pitch가 양수). 날개는 몸이 누운 만큼 되돌려 늘 바닥과 나란하다(PetSceneController.poseWing의 level).
    private enum Owl {
        static let launch = Pose(pitch: 0.3, legs: 0.5, tail: -0.2, fan: 0.7, open: 1, flap: 0.25, reach: 1.05, twist: 0.35, rate: 3.6)
        static let climb = Pose(pitch: 0.8, legs: 1.15, fan: 0.3, open: 1, flap: 0.2, reach: 0.9, twist: 0.15, rate: 3.1)
        // 젓지 않고 두 날개를 살짝 치켜든 채 미끄러진다. 올빼미 날기의 거의 절반이다.
        static let glide = Pose(pitch: 1, legs: 1.45, fan: 0.2, open: 1, flap: 0.16, rate: 3.1)
        static let descend = Pose(pitch: 0.7, legs: 0.9, fan: 0.5, open: 1, flap: 0.3, reach: 0.25, twist: 0.2, rate: 2.8)
        static let flare = Pose(pitch: -0.12, legs: -0.4, tail: -0.3, fan: 1, open: 1, flap: 0.35, reach: 0.85, twist: 0.6, rate: 3.8)
        static let hover = Pose(pitch: -0.08, legs: 0.15, tail: -0.15, fan: 0.8, open: 1, flap: 0.2, reach: 0.8, twist: 0.75, rate: 3.2)
        static let toward = Pose(pitch: 0.45, legs: 0.9, fan: 0.5, open: 1, flap: 0.2, reach: 0.85, twist: 0.4, rate: 3.2)
        static let skip = Pose(pitch: 0.12, legs: 0.35, tail: -0.1, fan: 0.6, open: 1, flap: 0.3, reach: 0.9, twist: 0.45, rate: 3.4)
    }

    // 까닭마다 쓰는 몸가짐. 들려서 떠 있기, 화면 쪽으로 날아오기(보물상자), 까닭이 없어져 스스로 내려오기, 발을 뻗어 막기다.
    // 갈매기는 스스로 내려올 때 날개를 편 채 바람을 탄다. 손에 들린 채 바람을 탈 때도 같은 몸가짐이다.
    static func hover(_ style: Style) -> Pose {
        switch style {
        case .sparrow: .hover
        case .eagle: Eagle.hover
        case .gull: Gull.carried
        case .owl: Owl.hover
        }
    }
    static func toward(_ style: Style) -> Pose {
        switch style {
        case .sparrow: .toward
        case .eagle: Eagle.toward
        case .gull: Gull.visiting
        case .owl: Owl.toward
        }
    }
    static func descend(_ style: Style) -> Pose {
        switch style {
        case .sparrow: .descend
        case .eagle: Eagle.descend
        case .gull: Gull.drifting
        case .owl: Owl.descend
        }
    }
    static func flare(_ style: Style) -> Pose {
        switch style {
        case .sparrow: .flare
        case .eagle: Eagle.flare
        case .gull: Gull.brakes
        case .owl: Owl.flare
        }
    }
    // 마을에서 오래 날 때 쓰는 몸가짐(VillageFlap). 박차고 오르기, 떠오르기, 저으며 나아가기, 젓지 않고 미끄러지기, 제자리에 머물기다.
    static func launch(_ style: Style) -> Pose {
        switch style {
        case .sparrow: .launch
        case .eagle: Eagle.launch
        case .gull: Gull.spring
        case .owl: Owl.launch
        }
    }
    static func climb(_ style: Style) -> Pose {
        switch style {
        case .sparrow: .climb
        case .eagle: Eagle.climb
        case .gull: Gull.mount
        case .owl: Owl.climb
        }
    }
    static func stroke(_ style: Style) -> Pose {
        switch style {
        case .sparrow: return .cruise
        case .eagle:
            var pose = Eagle.soar
            (pose.flap, pose.reach, pose.twist, pose.rate) = (0.14, 0.62, 0.2, 2.6)
            return pose
        case .gull: return Gull.stroke
        case .owl:
            var pose = Owl.glide
            (pose.flap, pose.reach, pose.twist) = (0.2, 0.75, 0.12)
            return pose
        }
    }
    static func glide(_ style: Style) -> Pose {
        switch style {
        case .sparrow: .glide
        case .eagle: Eagle.soar
        case .gull: Gull.soar
        case .owl: Owl.glide
        }
    }
    static func stay(_ style: Style) -> Pose { style == .gull ? Gull.hang : hover(style) }

    // 발이 닿은 지(아기 갈매기는 달리다 멈춘 지) since초 뒤의 몸가짐. 날개를 치켜든 채 다리를 굽혀 받고, 날개를 접으며 꼬리를 까딱 든다.
    // 독수리는 편 날개를 잠깐 뽐내듯 치켜든 채 버틴 뒤 천천히 접는다. 올빼미는 큰 날개를 위로 모았다가 천천히 접는다.
    static func landed(_ since: Double, style: Style) -> Pose {
        if style == .gull { return since < 0.1 ? Pose(fan: 0.5, open: 0.6, flap: 0.6, crouch: 0.6) : Pose() }
        if style == .eagle {
            switch since {
            case ..<0.26: return Pose(pitch: 0.06, fan: 0.6, open: 1, flap: 0.7, twist: 0.9, crouch: 0.7)
            case ..<style.perch: return Pose(fan: 0.2, open: 0.3, twist: 0.25)
            default: return Pose()
            }
        }
        if style == .owl {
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
        if style == .gull {
            var pose = gullPose(at: time)
            pose.rate *= hurry
            return pose
        }
        if style == .eagle { return eaglePose(at: time) }
        if style == .owl { return owlPose(at: time) }
        if time < lead {
            // 웅크렸다가 날개를 치켜들며 일어선다.
            return time < lead * 0.45 ? Pose(pitch: 0.14, tail: 0.1, crouch: 1) : Pose(pitch: 0.05, fan: 0.3, open: 1, flap: 1.1, twist: 0.2, crouch: 0.75)
        }
        let u = (time - lead) / air
        guard u < 1 else { return Self.landed(time - lead - air, style: style) }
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

    // 독수리: 몸을 낮춰 앞을 보다가 날개를 천천히 치켜들고, 크게 저어 오른 뒤 날개를 편 채 미끄러진다. 끝에서 몸을 세워 발부터 내린다.
    private func eaglePose(at time: Double) -> Pose {
        if time < lead {
            return time < lead * 0.5 ? Pose(pitch: 0.2, tail: 0.1, crouch: 1) : Pose(pitch: 0.1, fan: 0.4, open: 1, flap: 1, twist: 0.2, crouch: 0.8)
        }
        let u = (time - lead) / air
        guard u < 1 else { return Self.landed(time - lead - air, style: style) }
        var pose = Eagle.skip
        if hops == 1 {
            pose = switch u {
            case ..<0.14: Eagle.launch
            case ..<0.34: Eagle.climb
            case ..<0.8: Eagle.soar
            default: Eagle.flare
            }
        }
        pose.rate *= hurry
        return pose
    }

    // 올빼미: 깊이 웅크렸다가 큰 날개로 두어 번 저어 오르고, 젓지 않고 길게 미끄러지다가 몸을 세워 막으며 내려선다.
    private func owlPose(at time: Double) -> Pose {
        if time < lead {
            return time < lead * 0.5 ? Pose(pitch: 0.2, tail: 0.1, crouch: 1) : Pose(pitch: 0.12, fan: 0.4, open: 1, flap: 0.95, twist: 0.2, crouch: 0.9)
        }
        let u = (time - lead) / air
        guard u < 1 else { return Self.landed(time - lead - air, style: style) }
        var pose: Pose
        if hops > 1 {
            pose = distance > 0 ? Owl.skip : Owl.hover
        } else if distance == 0 {
            pose = u < 0.75 ? Owl.hover : Owl.flare
        } else {
            pose = switch u {
            case ..<0.12: Owl.launch
            case ..<0.38: Owl.climb
            case ..<0.68: Owl.glide
            case ..<0.84: Owl.descend
            default: Owl.flare
            }
        }
        pose.rate *= hurry
        return pose
    }

    // 갈매기: 박차고 올라 크게 몇 번 젓고 길게 미끄러진 뒤 날개로 바람을 막으며 내려선다. 제자리에서는 떠오른 높이에 머문다.
    private func gullPose(at time: Double) -> Pose {
        if time < lead { return time < lead * 0.5 ? Gull.ready : Gull.lifted }
        guard time < touch + skid else { return Self.landed(time - touch - skid, style: style) }
        // 아직 날지 못하는 아기.
        guard height > 0 else { return distance > 0 ? Gull.sprint : Gull.applaud }
        let u = (time - lead) / air
        if distance == 0 { return air < 1 ? (u < 0.45 ? Gull.spring : Gull.brakes) : u < 0.3 ? Gull.spring : u < 0.74 ? Gull.hang : Gull.brakes }
        return switch u {
        case ..<0.16: Gull.spring
        case ..<0.36: Gull.mount
        case ..<0.54: Gull.soar
        case ..<0.62: air >= 1.9 ? Gull.stroke : Gull.soar
        case ..<0.82: Gull.soar
        default: Gull.brakes
        }
    }
}
