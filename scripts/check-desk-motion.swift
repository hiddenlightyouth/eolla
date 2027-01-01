import AppKit
import SceneKit
// 키보드에 반응하기 책상(EOLLA-355)의 움직임 검사. 모델 id를 인자로 준다. 없으면 무리마다 하나씩 본다. -v면 튄 곳을 모두 적는다.
// 상황을 이어 돌리며 프레임마다 부위와 책상이 화면에서 옮겨 간 거리를 잰다. 앞뒤 프레임보다 갑자기 크게 옮겨 가거나, 한 프레임만 나갔다 돌아오면 튄 것이다.
// 실제 시계로 재면 컴퓨터가 멈칫한 뒤 한 프레임에 여러 장 몫이 움직여 같은 코드가 걸렸다 말았다 했다(EOLLA-413). 그래서 시계와 난수를 아래에서 고정한다.
@main struct Jump {
    static func color(_ model: String) -> String {
        let base = model.split(separator: "-").last.map(String.init) ?? ""
        return PetContent.species(base)?.colors?.first.map { "\(base)/\($0.id)" } ?? PetPalette.defaultID
    }
    final class Subject {
        let id: String, side: CGFloat, c = PetSceneController(), r = SCNRenderer(device: nil, options: nil)
        var keys: UInt32 = 0, last: [String: [SIMD3<Float>]] = [:], older: [String: [SIMD3<Float>]] = [:]
        var log: [(t: Double, phase: String, part: String, d: Float, struck: Bool)] = [], backs: [(t: Double, phase: String, part: String, d: Float)] = []
        var box: [ObjectIdentifier: (SCNVector3, SCNVector3)] = [:]
        var keep: [SCNNode] = []
        init(_ id: String, _ side: CGFloat) { self.id = id; self.side = side; r.scene = c.scene; r.pointOfView = c.camera; c.keyCounter = { [unowned self] in keys } }
        func measure(_ t: Double, _ phase: String) {
            var now: [String: [SIMD3<Float>]] = [:], nodes: [SCNNode] = []
            c.scene.rootNode.enumerateHierarchy { n, _ in
                guard let g = n.geometry, n.categoryBitMask != 0 else { return }
                var p: SCNNode? = n, seen = true, name = n.name ?? "", desk = false
                while let q = p { if q.isHidden || q.opacity < 0.05 { seen = false }; if q.name == PetDesk.nodeName { desk = true }; if name.isEmpty { name = q.name ?? "" }; p = q.parent }
                guard seen else { return }
                let (lo, hi) = box[ObjectIdentifier(n)] ?? g.boundingBox; box[ObjectIdentifier(n)] = (lo, hi)
                // 화면 속 코드 줄은 칠 때마다 길이가 바뀌므로 얇은 도형은 뺀다.
                if desk, min(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z) < 0.25 || simd_length(SIMD3<Float>(hi) - SIMD3<Float>(lo)) < 5 { return }
                if name.isEmpty { name = String(format: "이름없음 크기%.1f", simd_length(SIMD3<Float>(hi) - SIMD3<Float>(lo))) }
                let m = n.presentation.simdWorldTransform
                var pts: [SIMD3<Float>] = []
                for x in [lo.x, hi.x] { for y in [lo.y, hi.y] { for z in [lo.z, hi.z] { let v = m * SIMD4<Float>(Float(x), Float(y), Float(z), 1); pts.append(SIMD3(v.x, v.y, v.z)) } } }
                // 거울상이 바뀌면 모서리 짝이 바뀌므로 가운데와 크기로 견준다.
                let mid = pts.reduce(.zero, +) / 8, top = pts.max { $0.y < $1.y }!
                // 거울상이 바뀌면 왼팔과 오른팔이 서로 자리를 바꾼다. 화면에서 같은 쪽 팔끼리 견준다.
                let flipped = simd_determinant(m) < 0, model = String(describing: ObjectIdentifier(n.parent ?? n).hashValue)
                let own = String(describing: ObjectIdentifier(n).hashValue)
                let key = name == "armL" || name == "armR" ? model + ((name == "armL") != flipped ? "왼" : "오른") : name.hasPrefix("이름없음") ? own + (flipped ? "-" : "+") : own
                now[key] = [mid, SIMD3(mid.x, top.y, mid.z)]; nodes.append(n)
                if let old = last[key] {
                    let part = desk ? "책상" : name, d = far(old, now[key]!)
                    log.append((t, phase, part, d, c.deskPhase.age < 0.034))
                    // 나간 거리와 돌아온 거리가 서로 이웃이라 아래의 이웃과 견주는 규칙으로는 못 잡는다.
                    if let before = older[key] {
                        let least = min(far(before, old), d)
                        if least > 0.9, far(before, now[key]!) < 0.5 * least { backs.append((t, phase, part, least)) }
                    }
                }
            }
            older = last; last = now; keep += nodes.filter { n in !keep.contains { $0 === n } }
        }
    }
    static func far(_ a: [SIMD3<Float>], _ b: [SIMD3<Float>]) -> Float { zip(a, b).map { simd_length($0 - $1) }.max()! }
    static func main() {
        // Dictionary를 도는 순서도 켤 때마다 달라 난수를 뽑는 차례가 바뀐다. 순서를 고정하고 처음부터 다시 켠다.
        if getenv("SWIFT_DETERMINISTIC_HASHING") == nil {
            setenv("SWIFT_DETERMINISTIC_HASHING", "1", 1)
            execv(Bundle.main.executablePath!, CommandLine.unsafeArgv)
        }
        _ = NSApplication.shared
        let args = CommandLine.arguments, verbose = args.contains("-v")
        let picked = args.dropFirst().filter { !$0.hasPrefix("-") }
        let subjects = (picked.isEmpty ? ["cat-grown-cheese", "turtle-grown-hawksbill", "seal-grown-walrus", "grown-gecko"] : Array(picked)).flatMap { id in [CGFloat(1), -1].map { Subject(id, $0) } }
        let meal = PetMeal(id: 1, food: "water", reaction: .normal, variant: 0, side: 1)
        typealias S = Subject
        func up(_ s: S, _ mood: PetMood = .idle, _ work: PetWork? = .desk, petting: Bool = false, meal: PetMeal? = nil) {
            if meal != nil { FixedClock.waiting += 1 }
            s.c.update(modelID: s.id, color: color(s.id), mood: mood, reduced: false, meal: meal, work: work, petting: petting) }
        // (이름, 길이, 초당 타자, 시작할 때 할 일)
        var steps: [(String, Double, Double, (S) -> Void)] = [
            ("둘러봄", 1.0, 0, { PetSceneController.debugFacing = $0.side; up($0, .idle, nil) }),
            ("반대로 폄", 1.8, 0, { PetSceneController.debugFacing = -$0.side; up($0) }),
            ("띄엄 침", 1.5, 3, { _ in }), ("빨리 침", 1.5, 11, { _ in }), ("멈춤", 1.0, 0, { _ in }),
            ("치며 쓰다듬음", 1.2, 6, { up($0, petting: true) }), ("쓰다듬기 끝", 1.0, 6, { up($0) }),
            ("치며 누름", 0.3, 6, { $0.c.greeted(level: 1) }), ("또 누름", 0.3, 6, { $0.c.greeted(level: 2) }), ("셋째 누름", 1.8, 6, { $0.c.greeted(level: 3) }),
            ("졸음", 1.5, 0, { up($0, .sleepy, .dozing) }), ("깸", 1.2, 5, { up($0) }),
            ("날씨", 1.2, 5, { up($0, .rainy) }), ("접음", 1.5, 0, { up($0, .idle, nil) }),
            ("다시 폄", 0.25, 0, { up($0) }), ("펴다 접음", 1.2, 0, { up($0, .idle, nil) }),
            ("또 폄", 1.5, 0, { up($0) }), ("치다 먹음", 6.5, 6, { up($0, meal: meal) }), ("먹고 폄", 2.0, 0, { up($0) }),
            ("치다 잠", 2.0, 6, { up($0, .asleep, nil) }), ("자다 폄", 2.0, 0, { up($0) }),
        ]
        // 펴다가 접고 접다가 다시 펴는 때를 조금씩 바꾼다. 도중에 바꿀 때 튀는 것은 때가 맞아야 나온다.
        for i in 0..<6 {
            let cut = 0.08 + 0.08 * Double(i)
            steps += [("접음\(i)", 0.9, 0, { up($0, .idle, nil) }), ("다시 폄\(i)", cut, 0, { up($0) }), ("펴다 접음\(i)", 0.7, 0, { up($0, .idle, nil) }), ("또 폄\(i)", 0.9, 0, { up($0) })]
        }
        for (i, cut) in [0.06, 0.1].enumerated() { steps += [("잠깐 접음\(i)", cut, 0, { up($0, .idle, nil) }), ("바로 폄\(i)", 0.9, 0, { up($0) })] }
        // 돌아서기 시작하고 조금 뒤에 잠든다. 꼬리를 넘기거나 다시 내미는 도중에 자세가 바뀌면 꼬리가 튀었다(EOLLA-410).
        for (i, cut) in [0.1, 0.4].enumerated() {
            steps += [("둘러봄", 1.2, 0, { up($0, .idle, nil) }), ("돌아섬\(i)", cut, 0, { up($0, .idle, nil) }), ("돌다 잠\(i)", 0.9, 0, { up($0, .asleep, nil) })]
        }
        var clock = 0.0, sent = 0.0
        for (name, length, rate, act) in steps {
            // 도중에 바꿀 때 튀던 옛 코드에서 고양이, 거북, 도마뱀이 모두 걸리는 난수다.
            if name == "접음0" { FixedDice.state = 9 }
            for s in subjects { act(s) }
            let start = CACurrentMediaTime(); sent = 0
            while CACurrentMediaTime() - start < length {
                let t = CACurrentMediaTime()
                while sent < (t - start) * rate { sent += 1; for s in subjects { s.keys &+= 1 } }
                for s in subjects { PetSceneController.debugFacing = name == "둘러봄" ? s.side : -s.side
                    _ = s.r.snapshot(atTime: t, with: CGSize(width: 8, height: 8), antialiasingMode: .none); s.measure(clock, name) }
                FixedClock.nextFrame()
                clock += CACurrentMediaTime() - t
            }
        }
        var failed = 0
        for s in subjects {
            var best: [String: (Float, Double, Bool)] = [:]
            let parts = Dictionary(grouping: s.log) { $0.part }
            for e in s.log where e.d > 0.9 && e.phase != "둘러봄" {
                let near = parts[e.part]!.filter { abs($0.t - e.t) < 0.06 && $0.t != e.t }.map(\.d).max() ?? 0
                guard e.d > 2.2 * near + 0.3 else { continue }
                let key = e.phase + " / " + e.part
                if e.d > best[key]?.0 ?? 0 { best[key] = (e.d, e.t, e.struck) }
            }
            for (k, v) in best.sorted(by: { $0.value.0 > $1.value.0 }) {
                // 키를 누른 그 프레임에만 앞발이 든 높이(5칸쯤)를 한 번에 내려친다(바로 반응하게 한 것, 2026-12-26). 다른 때는 2.6칸까지만 봐준다.
                let strike = v.0 < (v.2 ? 5.6 : 2.6) && (k.contains("arm") || k.contains("이름없음"))
                if !strike { failed += 1 }
                if verbose || !strike { print(s.id, s.side > 0 ? "오른쪽에서" : "왼쪽에서", k, String(format: "%.1f칸 %.2f초", v.0, v.1)) }
            }
        }
        for s in subjects {
            for b in s.backs {
                failed += 1
                print(s.id, s.side > 0 ? "오른쪽에서" : "왼쪽에서", b.phase, "/", b.part, String(format: "%.1f칸 나갔다 돌아옴 %.2f초", b.d, b.t))
            }
        }
        print("프레임", subjects.first.map { s in s.log.filter { $0.part == s.log[0].part }.count } ?? 0, String(format: "%.1f초", clock))
        precondition(FixedClock.slept, "먹이 동작이 고정 시계로 기다리지 않아 먹는 단계가 잘림")
        precondition(failed == 0, "튄 곳 \(failed)")
        print("Passed: desk motion")
    }
}

// 펫과 검사가 한 프레임에 1/60초씩 가는 시계를 본다. Swift는 이름이 같으면 이 모듈의 것을 먼저 골라서, 앱 코드를 고치지 않아도 아래 이름들을 쓴다.
// asyncAfter나 Date()로 재는 움직임은 따르지 않는다. 지금 검사하는 움직임에는 그런 곳이 없다.
enum FixedClock {
    nonisolated(unsafe) static var now: CFTimeInterval = 100_000
    nonisolated(unsafe) static var asked = 0
    static var slept = false, waiting = 0
    static var timers: [Timer] = [], sleepers: [(until: CFTimeInterval, wake: CheckedContinuation<Void, Never>)] = []
    // 펫은 그리기 1ms 전에 움직인다. 같은 때로 두면 내려치는 프레임으로 봐주는 0.034초에 한 프레임이 더 들어간다.
    static func nextFrame() {
        settle()
        now += 1.0 / 60 - 0.001
        let due = sleepers.filter { $0.until <= now + 0.0005 }
        sleepers.removeAll { $0.until <= now + 0.0005 }
        for sleeper in due { sleeper.wake.resume() }
        settle()
        timers.removeAll { !$0.isValid }
        let before = asked
        for timer in timers where timer.fireDate != .distantFuture { timer.fire() }
        precondition(asked > before, "고정 시계로 움직이는 펫이 없음. 앱이 시계를 읽는 법이 바뀌었으면 FixedClock도 맞춰 고칠 것")
        now += 0.001
    }
    // 깬 먹이 동작이 다시 기다릴 때까지 프레임을 넘기지 않는다. 동작은 다른 스레드를 거쳐 돌아와서, 안 기다리면 다음 프레임으로 밀릴 때가 있다.
    // 다 먹은 동작은 다시 기다리지 않으므로 그때만 실제 시간으로 1초를 본다.
    private static func settle() {
        let limit = ProcessInfo.processInfo.systemUptime + 1
        repeat { finishQueue() } while sleepers.count < waiting && ProcessInfo.processInfo.systemUptime < limit
        waiting = sleepers.count
    }
    // 메인 큐에 밀린 일을 끝낸다. 실제 시간으로 기다리면 컴퓨터가 바쁠 때 다음 프레임으로 밀린다.
    private static func finishQueue() {
        var done = false
        DispatchQueue.main.async { DispatchQueue.main.async { done = true } }
        while !done { _ = RunLoop.main.run(mode: .default, before: .distantFuture) }
    }
}
nonisolated func CACurrentMediaTime() -> CFTimeInterval {
    FixedClock.asked += 1
    return FixedClock.now
}
extension Task where Success == Never, Failure == Never {
    static func sleep(for duration: Duration) async throws {
        FixedClock.slept = true
        await withCheckedContinuation { FixedClock.sleepers.append((FixedClock.now + duration / .seconds(1), $0)) }
    }
}
extension RunLoop {
    func add(_ timer: Timer, forMode mode: RunLoop.Mode) { FixedClock.timers.append(timer) }
}

// 앱 코드의 무작위 값을 늘 같은 순서로 낸다(SplitMix64).
struct FixedDice: RandomNumberGenerator {
    nonisolated(unsafe) static var state: UInt64 = 1
    nonisolated init() {}
    nonisolated mutating func next() -> UInt64 {
        Self.state &+= 0x9E3779B97F4A7C15
        var z = Self.state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
extension Double {
    nonisolated static func random(in range: Range<Double>) -> Double { var dice = FixedDice(); return random(in: range, using: &dice) }
    nonisolated static func random(in range: ClosedRange<Double>) -> Double { var dice = FixedDice(); return random(in: range, using: &dice) }
}
extension CGFloat {
    nonisolated static func random(in range: Range<CGFloat>) -> CGFloat { var dice = FixedDice(); return random(in: range, using: &dice) }
    nonisolated static func random(in range: ClosedRange<CGFloat>) -> CGFloat { var dice = FixedDice(); return random(in: range, using: &dice) }
}
extension Float {
    nonisolated static func random(in range: Range<Float>) -> Float { var dice = FixedDice(); return random(in: range, using: &dice) }
    nonisolated static func random(in range: ClosedRange<Float>) -> Float { var dice = FixedDice(); return random(in: range, using: &dice) }
}
extension Int {
    nonisolated static func random(in range: Range<Int>) -> Int { var dice = FixedDice(); return random(in: range, using: &dice) }
    nonisolated static func random(in range: ClosedRange<Int>) -> Int { var dice = FixedDice(); return random(in: range, using: &dice) }
}
extension Bool { nonisolated static func random() -> Bool { var dice = FixedDice(); return random(using: &dice) } }
extension Collection { nonisolated func randomElement() -> Element? { var dice = FixedDice(); return randomElement(using: &dice) } }
