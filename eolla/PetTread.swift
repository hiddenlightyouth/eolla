import CoreGraphics
import Foundation

// 독수리가 맥북에 올라서서 발로 자판을 밟는 동작(docs/pet-development.md의 "독수리 (keyStruts)").
// 부리로 쫄 때는 고개만 까딱거려 어색했다(사용자 의견, 2026-12-26). 맹금류가 사냥감을 밟고 서듯 맥북 위에 올라서서 두 발을 번갈아 들어 내리찍는다.
// 1. 올라타기: 앞에 놓인 맥북의 뚜껑이 열리면 날개를 펴며 뛰어올라, 그 사이 발밑으로 온 자판 위에 내려선다
// 2. 밟기: 몸무게를 옮기고, 발을 들었다가, 빠르게 내리찍는다. 걸음마다 조금씩 다른 자리를 밟고, 몇 걸음마다 잠깐 멈춘다
// 3. 내려서기: 한 발로 맥북을 앞으로 밀어내고 바닥으로 내려선다
// 고개는 허공에 붙박아 둔다. 맹금류는 몸이 흔들려도 고개는 흔들리지 않는다. 몸은 목을 축으로 기울고, 눌렸다 펴지는 만큼(bob)은 장면이 고개를 되돌려 놓는다.
// 장면(SceneKit)을 모르는 계산만 둔다. Windows의 PetTread.cs와 숫자가 같아야 한다. 길이는 칸, 시간은 초, 각도는 라디안이다.
nonisolated struct PetTread: Sendable {
    enum Pace: Sendable { case steady, fast }

    // 몸의 치수: 다리 길이, 발의 옆과 앞뒤 자리, 목 관절의 높이.
    struct Build: Sendable {
        var leg: CGFloat = 5
        var x: CGFloat = 2.7
        var z: CGFloat = 0.4
        var neck: CGFloat = 16
        // 다리가 짧은 정도(어른 0, 꼬마 0.6, 아기 1). 짧은 다리는 조금 들어서는 보이지 않아, 몸을 세우고 더 크게 움직인다.
        func mix(_ grown: CGFloat, _ baby: CGFloat) -> CGFloat { grown + (baby - grown) * min(1, max(0, (5 - leg) / 3)) }
    }
    // 눌렸다 펴지는 스프링의 자리와 빠르기.
    struct Spring: Sendable {
        var x: CGFloat = 0
        var v: CGFloat = 0
        // 임계 감쇠. 초당 그리는 장 수와 상관없이 같은 모양으로 눌렸다 돌아온다.
        mutating func follow(_ goal: CGFloat, rate: CGFloat, dt: CGFloat) {
            let e = x - goal, c = v + rate * e, k = exp(-rate * dt)
            x = goal + (e + c * dt) * k
            v = (v - rate * c * dt) * k
            if abs(x - goal) < 0.0005, abs(v) < 0.01 { x = goal; v = 0 }
        }
        // 가만히 있다가 depth만큼 눌리게 하는 빠르기를 더한다.
        mutating func hit(_ depth: CGFloat, rate: CGFloat) { v += depth * rate * 2.718 }
    }

    // 떨어지는 빠르기가 1초에 붙는 양. 들었다 놓은 펫과 같다(PetSceneController.gravity).
    static let gravity: CGFloat = 220
    // 맥북을 꺼내고 뛰어오를 때까지. 뚜껑이 거의 열린 때다.
    static let wait: CGFloat = 0.62
    // 한 걸음에서 발이 자판에 닿는 때(0에서 1).
    static let strike: CGFloat = 0.66

    var build = Build()
    // 맥북이 처음 놓이는 자리와 밟고 서는 자리(앞뒤), 자판 높이. 장면이 맥북을 꺼낼 때 잰다.
    private(set) var far: CGFloat = 0
    private(set) var near: CGFloat = 0
    private(set) var top: CGFloat = 0

    // 맥북이 있는지, 꺼낸 뒤 지난 시간, 뛰어오른 시각, 넣은 뒤로 지난 시간.
    private(set) var out = false
    private(set) var clock: CGFloat = 0
    private(set) var leapt: CGFloat?
    private(set) var gone: CGFloat?
    // 넣을 때 맥북 위에 서 있었으면 발로 밀어낸다. 미는 발은 왼발(-1)이다.
    private var kicks = false
    private var shover: CGFloat = -1

    // 발밑의 높이와 오르내리는 빠르기. 떠 있으면 flying이다.
    private(set) var height: CGFloat = 0
    private var speed: CGFloat = 0
    private(set) var flying = false
    private var tuck: CGFloat = 0
    private var tall: CGFloat = 0
    // 날개를 편 정도(x가 0에서 1).
    private(set) var wings = Spring()

    // 떼는 발(-1 왼발, 1 오른발), 걸음의 진행(0에서 1. 1이면 두 발을 다 딛고 있다)과 길이, 발을 드는 비율.
    private(set) var side: CGFloat = 1
    private(set) var step: CGFloat = 1
    private var length: CGFloat = 0.5
    private var size: CGFloat = 1
    // 쉬기 전까지 남은 걸음 수와 쉬는 시간.
    private var left = 0
    private(set) var rest: CGFloat = 0
    // 몸무게를 실은 쪽(-1에서 1)과 두 발이 디딘 자리(앞뒤), 옮기는 발의 떠난 자리와 디딜 자리.
    private(set) var weight: CGFloat = 0
    private var spots: (left: CGFloat, right: CGFloat) = (0, 0)
    private var path: (from: CGFloat, to: CGFloat) = (0, 0)
    // 자판을 내리찍을 때 눌렸다 펴지는 몸(jolt)과, 뛰기 전에 웅크리고 내려앉으며 눌리는 몸(squat).
    private(set) var jolt = Spring()
    private(set) var squat = Spring()

    // 장면이 몸에 넣을 값. 몸은 pitch와 roll만큼 기울이고 shift만큼 옮긴다. 고개는 bob만큼 내려 제자리에 붙박는다.
    private(set) var pitch: CGFloat = 0
    private(set) var roll: CGFloat = 0
    private(set) var shift = SIMD3<Double>.zero
    private(set) var bob: CGFloat = 0
    // 엉덩이 관절에서 본 두 발의 자리. 가만히 서 있으면 0이다.
    private(set) var feet = (left: SIMD3<Double>.zero, right: SIMD3<Double>.zero)

    var active: Bool { out || gone != nil }
    var standing: Bool { out && leapt != nil && !flying }
    // 밟다가 숨을 돌리는 중이다. 막 올라선 직후는 빼고 센다.
    var resting: Bool { standing && step >= 1 && rest > 0 && clock - (leapt ?? 0) > 1.2 }
    // 맥북의 지금 자리(앞뒤). 뛰어오른 동안 발밑으로 옮긴다.
    var place: CGFloat { far + (near - far) * slid }
    private var slid: CGFloat { leapt.map { Self.smooth((clock - $0) / 0.2) } ?? 0 }

    // 맥북을 꺼냈다. 내려서던 중이면 그 높이에서 이어 간다.
    mutating func takeOut(_ build: Build, far: CGFloat, near: CGFloat, top: CGFloat) {
        self.build = build
        self.far = far
        self.near = near
        self.top = top
        out = true
        clock = 0
        leapt = nil
        gone = nil
        kicks = false
        left = 0
    }

    // 벌써 올라서서 가만히 있는 것으로 둔다(움직임 줄이기).
    mutating func settle() {
        guard out else { return }
        var calm = PetTread()
        calm.takeOut(build, far: far, near: near, top: top)
        calm.clock = 60
        calm.leapt = 0
        calm.height = top
        self = calm
    }

    mutating func putAway() {
        guard out else { return }
        kicks = standing
        shover = -1
        out = false
        gone = 0
    }

    // 보이는 모습은 그대로 두고 왼쪽과 오른쪽을 바꾼다. 돌아서는 몸이 정면을 지나 거울상이 바뀔 때 부른다. 그대로 두면 들고 있던 발이 한 프레임에 반대쪽 발로 옮겨 갔다.
    mutating func mirror() {
        side = -side
        shover = -shover
        weight = -weight
        roll = -roll
        shift.x = -shift.x
        spots = (spots.right, spots.left)
        feet = (SIMD3(-feet.right.x, feet.right.y, feet.right.z), SIMD3(-feet.left.x, feet.left.y, feet.left.z))
    }

    // dt초 나아가고, 그동안 자판을 내리찍은 횟수를 돌려준다. pace가 nil이면 하던 발만 마저 내려놓고 서 있는다.
    mutating func advance(_ dt: CGFloat, pace: Pace?) -> Int {
        guard active else { return 0 }
        var strikes = 0
        if out { clock += dt } else if let gone {
            self.gone = gone + dt
            // 다 내려서서 몸이 가라앉으면 마친다.
            if gone > 0.9 { self = PetTread(); return 0 }
        }

        // 뛰어오르고 내려선다. 받쳐 주던 맥북이 빠지면 떨어진다.
        var support: CGFloat = 0
        if out {
            if leapt == nil, !flying, clock >= Self.wait {
                leapt = clock
                flying = true
                speed = sqrt(2 * Self.gravity * (top + build.leg / 2))
            }
            if slid > 0.8 { support = top }
        } else if kicks, let gone, gone < 0.14 {
            support = top
        }
        // 내려앉은 프레임에는 발이 닿은 뒤에 남은 시간만큼만 몸이 눌린다. 다 주면 떨어지던 몸이 그 프레임에만 더 빨리 내려간다.
        var sink = dt
        if flying {
            height += speed * dt - Self.gravity * dt * dt / 2
            speed -= Self.gravity * dt
            if speed < 0, height <= support {
                squat.v += -speed * build.leg / 5
                sink = min(dt, (support - height) / -speed)
                height = support
                speed = 0
                flying = false
                rest = 0.28
                if support > 0 { strikes += 3 }
            }
        } else if height > support + 0.001 {
            flying = true
            speed = 0
        }
        // 뛰기 전에 날개부터 천천히 들고 웅크린다. 내려앉으면 날개를 접는다.
        let leaping = out && flying, raising = leaping || out && leapt == nil && clock > Self.wait - 0.24, coiled = out && leapt == nil && clock > Self.wait - 0.16
        tuck = Self.approach(tuck, leaping && speed > -14 ? 1 : 0, dt: dt, tau: 0.045)
        wings.follow(raising ? 1 : 0, rate: raising ? 18 : 14, dt: dt)
        tall = Self.approach(tall, standing ? 1 : 0, dt: dt, tau: 0.08)
        squat.follow(coiled ? 0.22 * build.leg : 0, rate: 18, dt: sink)

        // 밟는다.
        let eager = standing ? pace : nil
        rest = max(0, rest - dt)
        if step < 1 {
            let next = step + dt / length
            if step < Self.strike, next >= Self.strike {
                jolt.hit(build.mix(0.35, 0.52) * size, rate: 22)
                strikes += 1
            }
            step = next
        }
        if step >= 1 {
            // 남은 시간은 다음 걸음으로 넘겨 박자가 밀리지 않게 한다.
            let over = min(dt, (step - 1) * length)
            step = 1
            if let eager, rest <= 0 {
                let fast = eager == .fast
                if left <= 0 {
                    left = fast ? .random(in: 14...24) : .random(in: 5...9)
                    if clock - (leapt ?? 0) > 1.2 { rest = fast ? .random(in: 0.25...0.4) : .random(in: 0.8...1.4) }
                }
                if rest <= 0 {
                    left -= 1
                    side = -side
                    length = fast ? 0.22 : 0.48
                    size = fast ? 0.62 : 1
                    step = over / length
                    path = (side < 0 ? spots.left : spots.right, .random(in: -0.13...0.13) * build.leg)
                }
            }
        }
        let up = step < 1 ? Self.lift(step) * size : 0
        if step < 1 {
            let spot = path.from + (path.to - path.from) * Self.smooth(step / Self.strike)
            if side < 0 { spots.left = spot } else { spots.right = spot }
        }
        // 발을 떼기 전에 반대쪽 다리로 몸무게를 옮긴다. 내리찍은 발은 이어서 다음 걸음의 몸을 받친다.
        let lean: CGFloat = step >= 1 ? 0 : step < 0.6 ? -side : eager != nil && left > 0 ? side : 0
        weight = Self.approach(weight, lean * (0.4 + 0.6 * size), dt: dt, tau: length * 0.13)
        if step >= 1, abs(weight) < 0.0005 { weight = 0 }
        jolt.follow(0, rate: 22, dt: dt)
        pose(up)
        return strikes
    }

    // 이번 프레임의 몸과 두 발. 발을 들 때 몸을 조금 세우고, 내리찍으며 눌린다.
    private mutating func pose(_ up: CGFloat) {
        let leg = build.leg
        roll = weight * build.mix(0.06, 0.1)
        pitch = -0.035 * up + 0.05 * jolt.x
        bob = build.mix(0.25, 0.375) * up - jolt.x
        // 목을 축으로 돌려 고개는 그대로 두고 엉덩이만 흔든다. 장면의 노드가 도는 순서대로 x(앞뒤)를 먼저, z(옆)를 나중에 돌린다(EOLLA-372).
        let (sr, cr, sp, cp) = (sin(roll), cos(roll), sin(pitch), cos(pitch))
        func turned(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> (x: CGFloat, y: CGFloat, z: CGFloat) {
            let above = y * cp - z * sp
            return (x * cr - above * sr, x * sr + above * cr, y * sp + z * cp)
        }
        let neck = turned(0, build.neck, 0)
        let move = (x: -neck.x, y: build.neck - neck.y + bob - squat.x + tall * build.mix(0, 1), z: -neck.z)
        shift = SIMD3(Double(move.x), Double(move.y), Double(move.z))
        // 발은 엉덩이가 옮겨 간 만큼을 되돌려 디딘 자리에 붙인다. 드는 발과 뛰어올라 접은 두 발, 맥북을 미는 발은 그 위에 더한다.
        let push = kicks ? gone.map { Self.envelope($0 - 0.02, rise: 0.12, hold: 0.06, fall: 0.2) } ?? 0 : 0
        func foot(_ s: CGFloat) -> SIMD3<Double> {
            let hip = turned(s * build.x, leg, build.z), raised = side == s ? up : 0, shove = shover == s ? push : 0
            return SIMD3(Double(s * build.x - hip.x - move.x),
                         Double(leg - hip.y - move.y + raised * build.mix(2.75, 1.8) + (tuck * 0.32 + shove * 0.12) * leg),
                         Double(build.z - hip.z - move.z + (s < 0 ? spots.left : spots.right) + raised * build.mix(1.5, 0.8) + (tuck * 0.3 + shove * 0.5) * leg))
        }
        feet = (foot(-1), foot(1))
    }

    // 걸음 하나에서 발을 드는 높이(0에서 1). 들고, 잠깐 멈췄다가, 점점 빠르게 내리찍는다.
    private static func lift(_ x: CGFloat) -> CGFloat {
        if x < 0.4 { return smooth(x / 0.4) }
        if x < 0.52 { return 1 }
        let u = min(1, (x - 0.52) / (strike - 0.52))
        return 1 - u * u
    }

    private static func smooth(_ x: CGFloat) -> CGFloat {
        let u = min(1, max(0, x))
        return u * u * (3 - 2 * u)
    }

    private static func envelope(_ x: CGFloat, rise: CGFloat, hold: CGFloat, fall: CGFloat) -> CGFloat {
        guard x > 0 else { return 0 }
        return x < rise ? smooth(x / rise) : 1 - smooth((x - rise - hold) / fall)
    }

    private static func approach(_ value: CGFloat, _ goal: CGFloat, dt: CGFloat, tau: CGFloat) -> CGFloat {
        let next = goal + (value - goal) * exp(-dt / tau)
        return abs(next - goal) < 0.0005 ? goal : next
    }
}
