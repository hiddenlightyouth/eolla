import AppKit
import SceneKit
// 키보드에 반응하기 책상(EOLLA-355)의 움직임 검사. 모델 id를 인자로 준다. 없으면 무리마다 하나씩 본다. -v면 튄 곳을 모두 적는다.
// 상황을 이어 돌리며 프레임마다 부위와 책상이 화면에서 옮겨 간 거리를 잰다. 앞뒤 프레임보다 갑자기 크게 옮겨 가면 튄 것이다.
@main struct Jump {
    static func color(_ model: String) -> String {
        let base = model.split(separator: "-").last.map(String.init) ?? ""
        return PetContent.species(base)?.colors?.first.map { "\(base)/\($0.id)" } ?? PetPalette.defaultID
    }
    final class Subject {
        let id: String, side: CGFloat, c = PetSceneController(), r = SCNRenderer(device: nil, options: nil)
        var keys: UInt32 = 0, last: [String: [SIMD3<Float>]] = [:], log: [(t: Double, phase: String, part: String, d: Float, struck: Bool)] = []
        var box: [ObjectIdentifier: (SCNVector3, SCNVector3)] = [:]
        var keep: [SCNNode] = []
        init(_ id: String, _ side: CGFloat) { self.id = id; self.side = side; r.scene = c.scene; r.pointOfView = c.camera; c.keyCounter = { [unowned self] in keys } }
        func measure(_ t: Double, _ phase: String, _ dt: Double) {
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
                    let d = zip(old, now[key]!).map { simd_length($0 - $1) }.max()! * Float((1.0 / 60) / max(dt, 1.0 / 120))
                    log.append((t, phase, desk ? "책상" : name, d, c.deskPhase.age < 0.034))
                }
            }
            last = now; keep += nodes.filter { n in !keep.contains { $0 === n } }
        }
    }
    static func main() {
        _ = NSApplication.shared
        let args = CommandLine.arguments, verbose = args.contains("-v")
        let picked = args.dropFirst().filter { !$0.hasPrefix("-") }
        let subjects = (picked.isEmpty ? ["cat-grown-cheese", "turtle-grown-hawksbill", "seal-grown-walrus", "grown-gecko"] : Array(picked)).flatMap { id in [CGFloat(1), -1].map { Subject(id, $0) } }
        let meal = PetMeal(id: 1, food: "water", reaction: .normal, variant: 0, side: 1)
        typealias S = Subject
        func up(_ s: S, _ mood: PetMood = .idle, _ work: PetWork? = .desk, petting: Bool = false, meal: PetMeal? = nil) {
            s.c.update(modelID: s.id, color: color(s.id), mood: mood, reduced: false, meal: meal, work: work, petting: petting) }
        // (이름, 길이, 초당 타자, 시작할 때 할 일)
        let steps: [(String, Double, Double, (S) -> Void)] = [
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
        var clock = 0.0, sent = 0.0, prev = CACurrentMediaTime()
        for (name, length, rate, act) in steps {
            for s in subjects { act(s) }
            let start = CACurrentMediaTime(); sent = 0
            while CACurrentMediaTime() - start < length {
                let t = CACurrentMediaTime()
                while sent < (t - start) * rate { sent += 1; for s in subjects { s.keys &+= 1 } }
                let dt = t - prev; prev = t; clock += dt
                for s in subjects { PetSceneController.debugFacing = name == "둘러봄" ? s.side : -s.side
                    _ = s.r.snapshot(atTime: t, with: CGSize(width: 8, height: 8), antialiasingMode: .none); s.measure(clock, name, dt) }
                RunLoop.main.run(until: Date().addingTimeInterval(max(0.001, 0.0166 - (CACurrentMediaTime() - t))))
            }
        }
        var failed = 0
        for s in subjects {
            var best: [String: (Float, Double, Bool)] = [:]
            for e in s.log where e.d > 0.9 && e.phase != "둘러봄" {
                let near = s.log.filter { $0.part == e.part && abs($0.t - e.t) < 0.06 && $0.t != e.t }.map(\.d).max() ?? 0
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
        print("프레임", subjects.first.map { s in s.log.filter { $0.part == s.log[0].part }.count } ?? 0, String(format: "%.1f초", clock))
        precondition(failed == 0, "튄 곳 \(failed)")
        print("Passed: desk motion")
    }
}
