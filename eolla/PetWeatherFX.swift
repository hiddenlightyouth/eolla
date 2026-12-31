import AppKit
import SceneKit
import simd

// 바탕화면 펫 둘레에 내리는 비와 눈(EOLLA-407, docs/feature-weather.md). 방울마다 자리와 때를 새로 뽑고, 펫 뒤로도 지나가고,
// 머리와 등, 바닥에 닿으면 튄다. 눈은 머리와 등, 꼬리에 쌓인다. PetSceneController가 프레임마다 step을 부른다.
@MainActor final class PetWeatherFX {
    private struct Drop { var pos = SIMD3<Float>(0, -99, 0); var v: Float = 0; var phase: Float = 0; var size: Float = 1; var wait: Float = 0; var land: Float = 0; var onPet = false; var melt: Float = 0; var top: Float = 0 }
    private struct Bit { var pos = SIMD3<Float>(repeating: 0); var v = SIMD3<Float>(repeating: 0); var left: Float = 0; var life: Float = 1; var size: Float = 1 }
    let root = SCNNode()
    private var drops: [Drop] = [], bits: [Bit] = [], nextBit = 0
    let rain: Bool
    // 바람에 밀리는 정도(떨어진 거리에 대한 비율).
    private static let wind: Float = 0.12
    // 눈이 다 쌓이는 시간, 그친 뒤 녹는 시간, 책상을 펴서 녹는 시간(초).
    private static let pileTime = 150.0, thawTime = 60.0, hushTime = 3.0
    private var grid: [SIMD2<Int>: Float] = [:], gridAt = -10.0, last = 0.0
    // 내리는 범위. 바닥은 장면이 정하고, 나머지는 survey가 몸에 맞춘다.
    var floor: Float = 0
    private var center: Float = 0, half: Float = 10, top: Float = 24, front: Float = 8, headHalf: Float = 5
    private let back: Float = -7
    // 쌓인 눈의 양. 0(없음)에서 1(소복이).
    private(set) var snow: Double
    // 지금도 내리는지. 그치면 남은 방울만 마저 떨어지고 쌓인 눈은 녹는다.
    var falling = true

    private static func flat(_ hex: Int, _ alpha: CGFloat = 1) -> SCNMaterial {
        let m = SCNMaterial(); m.lightingModel = .constant
        m.diffuse.contents = NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
        return m
    }
    init(rain: Bool, snow: Double = 0) {
        self.rain = rain
        self.snow = snow
        root.name = "weather"
        // 밝은 바탕화면과 어두운 바탕화면 모두에서 보이도록 빗방울은 진한 하늘색, 눈송이는 흰 칸에 연한 파란 테두리를 둔다.
        var colors: [SIMD3<Float>] = []
        for i in 0..<(rain ? 24 : 18) {
            if rain { colors.append(Self.linear(i % 5 < 3 ? 0x5C9FEE : 0x9CC3EE)) } else { colors += [Self.linear(0xB4CAE8), Self.linear(i % 5 < 3 ? 0xFFFFFF : 0xE6EEF8)] }
            var d = Drop(); d.wait = Float.random(in: 0...(rain ? 0.7 : 4)); drops.append(d)
        }
        let count = rain ? 48 : 44
        for _ in 0..<count { bits.append(Bit()) }
        colors += Array(repeating: Self.linear(rain ? 0x7DB4F2 : 0xF4F8FD), count: count)
        mesh = PetWeatherMesh(colors: colors)
        mesh.node.categoryBitMask = PetEffects.effectMask
        mesh.node.isHidden = true
        root.addChildNode(mesh.node)
    }
    private let mesh: PetWeatherMesh
    private static func linear(_ hex: Int) -> SIMD3<Float> {
        func one(_ v: Int) -> Float { let c = Float(v & 255) / 255; return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return SIMD3(one(hex >> 16), one(hex >> 8), one(hex))
    }

    // 펫 윗면 지도. 칸의 윗면을 장면 좌표로 옮겨 가로와 앞뒤 한 칸마다 가장 높은 곳을 적는다. 0.2초마다 다시 만든다.
    private func survey(_ parts: [String: SCNNode], _ cells: [String: [SIMD3<Float>]]) {
        grid.removeAll(keepingCapacity: true)
        for (name, list) in cells {
            guard let node = parts[name] else { continue }
            let m = node.presentation.simdWorldTransform
            for p in list {
                let w = m * SIMD4(p, 1)
                let key = SIMD2(Int(w.x.rounded()), Int(w.z.rounded()))
                if w.y > grid[key] ?? -99 { grid[key] = w.y }
            }
        }
    }

    private func draw(_ i: Int, _ p: SIMD3<Float>, _ turn: Float, _ s: SIMD2<Float>) {
        if rain { mesh.quad(i, p, turn, s) } else { mesh.quad(i * 2, p - SIMD3(0, 0, 0.1), turn, s * 1.36); mesh.quad(i * 2 + 1, p, turn, s) }
    }
    private func spawn(_ d: inout Drop) {
        // 가운데가 짙고 가장자리로 갈수록 성기게 뿌려, 비 오는 네모 상자처럼 보이지 않게 한다.
        var x: Float = 0, z: Float = 0
        for _ in 0..<6 {
            x = center + (Float.random(in: -1...1) * 0.62 + Float.random(in: -1...1) * 0.38) * half
            z = .random(in: (back - 3)...(front + 3))
            // 얼굴 앞으로는 내리지 않는다.
            if !(z > front - 4 && abs(x - center) < headHalf + 0.5) { break }
            z = .random(in: (back - 3)...(back + 3))
        }
        d.size = rain ? .random(in: 1.5...2.6) : [0.55, 0.75, 1.0].randomElement()!
        d.v = rain ? .random(in: 38...50) : .random(in: 4.2...6.4) * (0.7 + d.size * 0.4)
        d.phase = .random(in: 0...6.28)
        d.top = top + .random(in: -2.5...2)
        // 바람에 밀리는 만큼 위에서 비켜 시작해, 펫 높이에서 뽑은 자리를 지난다.
        let drift = Self.wind * (d.top - (floor + 8)) / (rain ? 1 : 0.6)
        d.pos = SIMD3(x - drift, d.top, z)
        d.land = floor; d.onPet = false; d.melt = 0
    }
    private func land(_ d: inout Drop) {
        let here = grid[SIMD2(Int(d.pos.x.rounded()), Int(d.pos.z.rounded()))]
        if let here, d.pos.y <= here + 0.3 { d.onPet = true; d.land = here } else if d.pos.y <= floor + 0.2 { d.onPet = false; d.land = floor + 0.15 } else { return }
        if rain {
            for k in 0..<(d.onPet ? 3 : 2) {
                let side: Float = k == 0 ? -1 : k == 1 ? 1 : .random(in: -0.5...0.5)
                chip(SIMD3(d.pos.x, d.land + 0.2, d.pos.z), SIMD3(side * .random(in: 2...5), .random(in: d.onPet ? 6...10 : 4...7), .random(in: 0...2)), 0.34)
            }
            d.wait = .random(in: 0.02...0.5); d.pos.y = -99
        } else { d.melt = d.onPet ? 0.25 : 1.6; d.pos.y = d.land }
    }
    private func chip(_ p: SIMD3<Float>, _ v: SIMD3<Float>, _ life: Float, size: Float = 1) {
        bits[nextBit].pos = p; bits[nextBit].v = v; bits[nextBit].left = life; bits[nextBit].life = life; bits[nextBit].size = size
        nextBit = (nextBit + 1) % bits.count
    }

    // 책상을 펴면 내리던 것은 0.5초 안에 사라지고 쌓인 눈은 3초 안에 녹는다. 접으면 다시 내린다(사용자 결정, 2026-12-31).
    var hushed = false { didSet {
        guard oldValue != hushed else { return }
        show = hushed && !moving ? 0 : 1
        guard !hushed else { return }
        for i in drops.indices { drops[i].wait = .random(in: 0...(rain ? 0.7 : 4)); drops[i].melt = 0; drops[i].pos.y = -99 }
    } }
    private var show: Float = 1
    // 내리거나 튀는 조각이 화면에 있는지. 없으면 장면은 맑은 날과 같은 박자로 쉰다.
    private(set) var moving = false
    // 그친 뒤 남은 방울도 쌓인 눈도 없다. 이제 치워도 된다.
    var finished: Bool { !falling && !moving && snow <= 0 }

    func step(_ now: Double, key: String, parts: [String: SCNNode], cells: [String: [SIMD3<Float>]], open: () -> [String: [SIMD3<Float>]]) {
        let dt = Float(min(0.05, max(0, now - last))); last = now
        if hushed { show = max(0, show - dt / 0.5) }
        let active = falling && !hushed
        if now - gridAt > 0.2, active || moving || fling != nil {
            gridAt = now; survey(parts, cells)
            var lo: Float = 99, hi: Float = -99, up: Float = -99, near: Float = -99
            for (name, list) in cells where name != "tail" { guard let m = parts[name]?.presentation.simdWorldTransform else { continue }; for p in list { let w = m * SIMD4(p, 1); lo = min(lo, w.x); hi = max(hi, w.x); up = max(up, w.y); near = max(near, w.z) } }
            // 자세가 바뀌거나 의자에 올라앉으면 내리는 자리도 따라간다.
            if hi > lo { center = (lo + hi) / 2; half = (hi - lo) / 2 + 6; headHalf = (hi - lo) / 2 - 1; top = up + 7; front = near + 1 }
        }
        stepFling(now, parts, cells)
        if active, !rain { if fling == nil { snow = min(1, snow + Double(dt) / Self.pileTime) } }
        else if snow > 0 { snow = max(0, snow - Double(dt) / (hushed ? Self.hushTime : Self.thawTime)) }
        drawCaps(key, parts, open)
        guard active || moving || bits.contains(where: { $0.left > 0 }) else { return }
        var pieces = 0
        mesh.begin(); defer { mesh.end() }
        let first = drops.count * (rain ? 1 : 2)
        let gust = Self.wind * (1 + 0.25 * sin(Float(now) * 0.7))
        for i in drops.indices where show > 0 {
            if drops[i].wait > 0 {
                drops[i].wait -= dt
                guard drops[i].wait <= 0 else { continue }
                guard active else { drops[i].wait = 1; continue }
                spawn(&drops[i])
            }
            pieces += 1
            if drops[i].melt > 0 {
                drops[i].melt -= dt
                let s = max(0.01, min(1, drops[i].melt / 0.5)) * drops[i].size * show
                draw(i, drops[i].pos, 0, SIMD2(s, s * 0.6))
                if drops[i].melt <= 0 { drops[i].wait = .random(in: 0.1...1.6); drops[i].pos.y = -99 }
                continue
            }
            let fall = drops[i].v * dt
            drops[i].pos.y -= fall
            let grown = min(1, max(0.02, (drops[i].top - drops[i].pos.y) / 3)) * show
            if rain {
                drops[i].pos.x += fall * gust
                draw(i, drops[i].pos, atan(gust), SIMD2(0.3, drops[i].size * grown))
            } else {
                let sway = sin(Float(now) * 1.3 + drops[i].phase) * 0.9
                drops[i].pos.x += fall * gust / 0.6
                draw(i, drops[i].pos + SIMD3(sway, 0, 0), sin(Float(now) * 0.9 + drops[i].phase) * 0.5, SIMD2(repeating: drops[i].size * grown))
            }
            // 바람에 밀리거나 펫이 움직여 얼굴 앞에 오면 몸 뒤로 보낸다.
            if drops[i].pos.z > front - 4, abs(drops[i].pos.x - center) < headHalf + 0.5, drops[i].pos.y < top - 5 { drops[i].pos.z = back }
            land(&drops[i])
        }
        for i in bits.indices where bits[i].left > 0 {
            pieces += 1
            bits[i].left -= dt; bits[i].v.y -= 42 * dt; bits[i].pos += bits[i].v * dt
            if bits[i].pos.y < floor + 0.1 { bits[i].pos.y = floor + 0.1; bits[i].v = .zero }
            if bits[i].left > 0 { let k = 0.42 * bits[i].size * min(1, bits[i].left / 0.18); mesh.quad(first + i, bits[i].pos, 0, SIMD2(k, k)) }
        }
        moving = active || pieces > 0
        mesh.node.isHidden = !moving
    }

    // 쌓인 눈. 부위마다 위가 트인 윗면을 높이 지도로 잡고, 가운데부터 두꺼워지는 한 덩어리로 그린다.
    private struct Cap { var part: String; var off: SIMD2<Float>; var h: [SIMD2<Int>: Float]; var edge: [SIMD2<Int>: Int]; var deep: Int }
    private var plans: [String: [Cap]] = [:], capNodes: [(node: SCNNode, cap: Cap, own: SCNNode)] = [], drawn = -1, drawnKey = ""
    private let faces: [SCNMaterial] = [flat(0xFBFDFF), flat(0xE1EAF5), flat(0xC6D6EA)].map { $0.isDoubleSided = true; return $0 }
    private static func noise(_ k: SIMD2<Int>) -> Float { let v = sin(Float(k.x) * 12.9898 + Float(k.y) * 78.233) * 43758.547; return v - v.rounded(.down) }
    // 칸의 가운데가 정수에 있는 모델과 반 칸에 있는 모델이 섞여 있어, 가장 많은 쪽에 맞춘다.
    private static func offset(_ list: [SIMD3<Float>]) -> SIMD2<Float> {
        func most(_ v: [Float]) -> Float { let f = Dictionary(grouping: v.map { (($0 - 0.5) - ($0 - 0.5).rounded(.down)) * 4 }.map { $0.rounded() / 4 }) { $0 }; return f.max { $0.value.count < $1.value.count }?.key ?? 0 }
        return SIMD2(most(list.map(\.x)), most(list.map(\.z)))
    }
    private static func cell(_ p: SIMD3<Float>, _ off: SIMD2<Float>) -> SIMD2<Int> { SIMD2(Int((p.x - 0.5 - off.x).rounded()), Int((p.z - 0.5 - off.y).rounded())) }
    private static func plan(_ open: [String: [SIMD3<Float>]], small: Bool) -> [Cap] {
        var out: [Cap] = []
        // cap은 알의 윗껍질이다.
        for name in ["head", "body", "tail", "cap"] {
            guard let list = open[name], !list.isEmpty else { continue }
            var h: [SIMD2<Int>: Float] = [:]
            let off = offset(list); for p in list { let k = cell(p, off); h[k] = max(h[k] ?? -99, p.y) }
            let near = [SIMD2(1, 0), SIMD2(-1, 0), SIMD2(0, 1), SIMD2(0, -1)]
            // 한 칸 안쪽으로 이어진 면끼리 묶는다. 귀와 뿔은 높이가 뚝 떨어져 저절로 빠진다.
            var left = Set(h.keys), groups: [[SIMD2<Int>]] = []
            while let first = left.popFirst() {
                var q = [first], g = [first]
                while let k = q.popLast() { for d in near { let n = k &+ d; if left.contains(n), abs(h[n]! - h[k]!) <= (name == "body" || name == "cap" ? 9 : 1.05) { left.remove(n); q.append(n); g.append(n) } } }
                groups.append(g)
            }
            for g in groups {
                let peak = g.map { h[$0]! }.max()!, low = g.map { h[$0]! }.min()!
                let reach: Float = name == "head" || name == "cap" ? 3.1 : name == "tail" ? 1.6 : max(2.1, (peak - low) * 0.42)
                var keep = Set(g.filter { h[$0]! > peak - reach })
                // 한 줄로만 남은 자리는 뺀다. 이마 끝의 띠가 눈썹이나 머리띠처럼 보였다.
                for _ in 0..<2 {
                    keep = keep.filter { k in
                        let x = (keep.contains(k &+ SIMD2(1, 0)) ? 1 : 0) + (keep.contains(k &- SIMD2(1, 0)) ? 1 : 0), z = (keep.contains(k &+ SIMD2(0, 1)) ? 1 : 0) + (keep.contains(k &- SIMD2(0, 1)) ? 1 : 0)
                        return x > 0 && z > 0
                    }
                }
                guard keep.count >= (name == "tail" ? 4 : 10) else { continue }
                // 앞뒤로 네 칸이 안 되는 머리(거북)에는 쌓지 않는다. 머리띠처럼 보인다.
                if name == "head", keep.map(\.y).max()! - keep.map(\.y).min()! < (small ? 2 : 4) { continue }
                var edge: [SIMD2<Int>: Int] = [:], ring = keep.filter { k in near.contains { !keep.contains(k &+ $0) } }, d = 1
                while !ring.isEmpty { for k in ring { edge[k] = d }; d += 1; ring = Set(ring.flatMap { k in near.map { k &+ $0 } }).filter { keep.contains($0) && edge[$0] == nil } }
                out.append(Cap(part: name, off: off, h: h.filter { keep.contains($0.key) }, edge: edge, deep: max(1, d - 1)))
            }
        }
        return out
    }
    private func build(_ cap: Cap, _ amount: Float) -> SCNGeometry? {
        let full: [Float] = [0, 0.5, 0.85, 1.1, 1.25]
        var top: [SIMD2<Int>: Float] = [:]
        for (k, y) in cap.h {
            let d = cap.edge[k] ?? 1
            // 가운데부터 돋고 가장자리는 늦게 돋는다.
            let late = (1 - Float(d) / Float(cap.deep)) * 0.5 + Self.noise(k) * 0.14, u = min(1, max(0, (amount - late) / 0.36))
            guard u > 0.02 else { continue }
            // 계단진 윗면을 이웃끼리 고르게 해 소복하게 만든다.
            var sum: Float = 0, n: Float = 0
            for x in -1...1 { for z in -1...1 { if let v = cap.h[k &+ SIMD2(x, z)] { sum += v; n += 1 } } }
            top[k] = max(y + 0.22 * u, y + (max(y, sum / n) - y) * u + full[min(4, d)] * u)
        }
        guard !top.isEmpty else { return nil }
        var v: [SCNVector3] = [], idx: [[Int32]] = [[], [], []]
        func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, _ m: Int) {
            let i = Int32(v.count); for p in [a, b, c, d] { v.append(SCNVector3(p.x, p.y, p.z)) }; idx[m] += [i, i+1, i+2, i, i+2, i+3]
        }
        let o: Float = 0.03
        for (k, t) in top {
            let x0 = Float(k.x) + cap.off.x, x1 = x0 + 1, z0 = Float(k.y) + cap.off.y, z1 = z0 + 1, y = cap.h[k]! - 0.02
            quad(SIMD3(x0, t, z0), SIMD3(x0, t, z1), SIMD3(x1, t, z1), SIMD3(x1, t, z0), 0)
            for (d, m) in [(SIMD2(0, 1), 1), (SIMD2(0, -1), 1), (SIMD2(1, 0), 2), (SIMD2(-1, 0), 2)] {
                let n = max(y, top[k &+ d] ?? y); guard n < t - 0.01 else { continue }
                if d.x == 0 { let z = d.y > 0 ? z1 + o : z0 - o; quad(SIMD3(x0, n, z), SIMD3(x1, n, z), SIMD3(x1, t, z), SIMD3(x0, t, z), m) }
                else { let x = d.x > 0 ? x1 + o : x0 - o; quad(SIMD3(x, n, z0), SIMD3(x, n, z1), SIMD3(x, t, z1), SIMD3(x, t, z0), m) }
            }
        }
        let g = SCNGeometry(sources: [SCNGeometrySource(vertices: v)], elements: idx.map { SCNGeometryElement(indices: $0, primitiveType: .triangles) }); g.materials = faces
        return g
    }
    // 쌓인 만큼(0에서 1)을 그린다. 16단계로 나눠 바뀔 때만 다시 만든다.
    private func drawCaps(_ key: String, _ parts: [String: SCNNode], _ open: () -> [String: [SIMD3<Float>]]) {
        let step = Int((snow * 16).rounded())
        let stale = capNodes.contains { parts[$0.cap.part] !== $0.own }
        if key != drawnKey || stale {
            capNodes.forEach { $0.node.removeFromParentNode() }; drawnKey = key; drawn = -1
            if plans[key] == nil { plans[key] = Self.plan(open(), small: !key.hasPrefix("turtle") && (key.contains("-baby-") || key.hasPrefix("baby") || key.contains("-little-"))) }
            capNodes = plans[key]!.compactMap { cap in guard let own = parts[cap.part] else { return nil }; let n = SCNNode(); n.categoryBitMask = PetEffects.effectMask; own.addChildNode(n); return (n, cap, own) }
        }
        guard step != drawn else { return }
        drawn = step
        for c in capNodes { c.node.geometry = step == 0 ? nil : build(c.cap, Float(step) / 16) }
    }
    // 털기, 쓰다듬기, 내려앉기로 눈과 물방울이 떨어진다. from부터 seconds 동안 keep만큼 남기고 줄어든다.
    private struct Fling { var from: Double, seconds: Double, keep: Double, power: Float, count: Int, start: Double, sent = 0 }
    private var fling: Fling?
    // 온몸을 털 때.
    func shake(at now: Double) { fling = Fling(from: now + 0.16, seconds: 0.85, keep: 0, power: 1, count: 34, start: snow) }
    // 놓은 몸이 바닥에 닿을 때.
    func thud(at now: Double) { fling = Fling(from: now, seconds: 0.22, keep: 0.35, power: 0.75, count: 16, start: snow) }
    // 쓰다듬는 동안 눈이 조금씩 떨어진다(사용자 결정, 2026-12-31). 비는 그대로다.
    func rub(at now: Double) { if !rain { fling = Fling(from: now + 0.15, seconds: 1.7, keep: 0.08, power: 0.45, count: 20, start: snow) } }
    func stopFling() { fling = nil }
    private func stepFling(_ now: Double, _ parts: [String: SCNNode], _ cells: [String: [SIMD3<Float>]]) {
        guard var f = fling, now >= f.from else { return }
        let u = min(1, (now - f.from) / f.seconds)
        snow = f.start * (1 - u) + f.start * f.keep * u
        let due = rain || f.start > 0.05 ? Int(Double(f.count) * u) : f.sent
        while f.sent < due {
            f.sent += 1
            let all = ["head", "head", "body", "tail", "cap"]
            // 눈은 쌓인 부위에서만 떨어진다. 모자를 쓰면 머리에서는 떨어지지 않는다. 쓰다듬을 때는 머리에 쌓인 눈부터 떨어진다.
            var names = rain ? all : all.filter { part in capNodes.contains { $0.cap.part == part } }
            if f.power < 0.7, names.contains("head") { names = ["head"] }
            if !rain, f.power >= 0.7, !names.contains("head"), f.sent % 2 == 0 { continue }
            guard let name = names.randomElement(), let node = parts[name], let top = cells[name]?.randomElement() else { continue }
            let q = node.presentation.simdWorldTransform * SIMD4(top.x, top.y + 0.5, top.z, 1), side: Float = q.x >= center ? 1 : -1
            // 창 끝에 닿기 전에 작아져 사라지도록 빠르기와 시간을 잡는다. 얼굴 앞이 아니라 옆과 뒤로 튄다.
            chip(SIMD3(q.x, q.y, min(q.z, front - 5)), SIMD3(side * .random(in: 3...11) * f.power, .random(in: 4...12) * f.power, .random(in: -4 ... -1)), .random(in: 0.5...0.8), size: rain ? .random(in: 1.4...2.3) : .random(in: 1.3...2.4))
        }
        fling = u >= 1 ? nil : f
    }
    // 장면에서 치운다.
    func clear() { capNodes.forEach { $0.node.removeFromParentNode() }; root.removeFromParentNode() }
}

// 비와 눈의 모든 조각을 그리는 메시 하나. 조각마다 노드를 두면 매 장 수십 개를 옮기느라 무거웠다(비는 전의 두 배).
// 정점만 메모리에 바로 쓴다. 그래픽 장치가 읽는 중인 것을 덮지 않게 세 벌을 돌려 쓴다.
@MainActor final class PetWeatherMesh {
    let node = SCNNode()
    private var sets: [(buffer: MTLBuffer, geometry: SCNGeometry)] = [], turnIndex = 0
    private var out: UnsafeMutablePointer<Float>?
    private let quads: Int
    init(colors: [SIMD3<Float>], device: MTLDevice? = MTLCreateSystemDefaultDevice()) {
        quads = colors.count
        guard let device else { return }
        let tint = SCNGeometrySource(data: colors.flatMap { c in (0..<4).flatMap { _ in [c.x, c.y, c.z] } }.withUnsafeBytes { Data($0) }, semantic: .color, vectorCount: quads * 4, usesFloatComponents: true, componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
        let index = SCNGeometryElement(indices: (0..<Int32(quads)).flatMap { q in [0, 1, 2, 0, 2, 3].map { q * 4 + $0 } }, primitiveType: .triangles)
        let paint = SCNMaterial(); paint.lightingModel = .constant; paint.isDoubleSided = true
        for _ in 0..<3 {
            guard let buffer = device.makeBuffer(length: quads * 48, options: .storageModeShared) else { return }
            memset(buffer.contents(), 0, quads * 48)
            let g = SCNGeometry(sources: [SCNGeometrySource(buffer: buffer, vertexFormat: .float3, semantic: .vertex, vertexCount: quads * 4, dataOffset: 0, dataStride: 12), tint], elements: [index])
            g.materials = [paint]; g.boundingBox = (SCNVector3(-60, -20, -40), SCNVector3(60, 80, 40)); sets.append((buffer, g))
        }
    }
    func begin() { guard !sets.isEmpty else { return }; turnIndex = (turnIndex + 1) % 3; let b = sets[turnIndex].buffer; memset(b.contents(), 0, b.length); out = b.contents().assumingMemoryBound(to: Float.self) }
    func end() { guard !sets.isEmpty else { return }; node.geometry = sets[turnIndex].geometry; out = nil }
    func quad(_ q: Int, _ p: SIMD3<Float>, _ turn: Float, _ size: SIMD2<Float>) {
        guard let out, q < quads else { return }
        let c = cos(turn), n = sin(turn), x = SIMD2(c, n) * size.x / 2, y = SIMD2(-n, c) * size.y / 2
        var at = q * 12
        for d in [-x - y, x - y, x + y, y - x] { out[at] = p.x + d.x; out[at + 1] = p.y + d.y; out[at + 2] = p.z; at += 3 }
    }
}
