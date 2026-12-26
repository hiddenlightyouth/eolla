import CoreGraphics
import Foundation
import simd

// 갈매기의 몸가짐(docs/eolla-rules.md 7-7절).
// 목이 세 마디라 부위마다 동작을 거는 대신 여기서 온몸의 자세를 한 번에 만든다. 장면(PetSceneController)은 지금 무엇을 하는지(Cue)만 알려 주고, 받은 자세를 부위에 그대로 넣는다.
// 하는 일마다 목표 자세를 만들고 세기(0에서 1)로 차례차례 섞는다. 세기는 늘 천천히 오르내리므로 무엇을 하다 끊겨도 자세가 한 프레임에 튀지 않는다.
// 길이는 칸, 각도는 라디안이다. 목과 고개와 발은 몸 기준이 아니라 바닥 기준으로 정한다. 몸이 흔들려도 고개는 제자리에 있고, 디딘 발은 바닥에 붙어 있다.
nonisolated struct PetGull: Sendable {
    typealias V3 = SIMD3<Float>

    // MARK: 뼈대
    // 모델에서 읽은 관절. 왼쪽과 오른쪽은 대칭이라 오른쪽(x가 양수) 값만 둔다.
    struct Rig: Equatable, Sendable {
        let stage: String?
        // 목 뿌리와, 마디마다 다음 관절까지의 거리.
        let root: V3
        let links: [V3]
        // 고개 관절에서 부리 끝까지.
        let bill: V3
        let hip: V3
        let ankle: V3
        // 발목에서 발끝까지의 길이와 배의 가장 낮은 높이.
        let toe: Float
        let belly: Float
        let shoulder: V3
        // 접은 날개와 꼬리의 관절.
        let panel: V3
        let tail: V3
        // 자란 정도. 고개 관절의 높이로 재며 어른이 1이고 꼬마는 0.74, 아기는 0.53쯤이다.
        let size: Float

        init?(_ model: VoxelModel) {
            func pivot(_ name: String) -> V3? { model.pivots[name].flatMap { $0.count == 3 ? V3($0[0], $0[1], $0[2]) : nil } }
            guard let a = pivot("neckA"), let b = pivot("neckB"), let c = pivot("neckC"), let head = pivot("head"), let hip = pivot("legBR"),
                  let ankle = pivot("footR"), let shoulder = pivot("wingR"), let panel = pivot("armR"), let tail = pivot("tail") else { return nil }
            func front(_ cell: VoxelModel.Cell) -> Float { cell.p[2] + cell.s[2] / 2 }
            stage = model.stage
            root = a
            links = [b - a, c - b, head - c]
            // 부리는 바탕(nose), 검은 띠(snout), 빨간 끝(rim)으로 되어 있다. 가장 앞의 칸이 부리 끝이다.
            let tip = model.cells.filter { $0.part == "head" && ["nose", "snout", "rim"].contains($0.slot) }.max { front($0) < front($1) }
            bill = tip.map { V3(0, $0.p[1], front($0)) - head } ?? V3(0, 1, 5)
            self.hip = hip
            self.ankle = ankle
            toe = (model.cells.filter { $0.part == "footR" }.map(front).max() ?? ankle.z + 2) - ankle.z
            belly = model.cells.filter { $0.part == "body" }.map { $0.p[1] - $0.s[1] / 2 }.min() ?? 2
            self.shoulder = shoulder
            self.panel = panel
            self.tail = tail
            size = min(1.2, head.y / 12)
        }

        // 목의 마디 하나(0에서 2)가 향하는 쪽.
        func link(_ neck: Neck, lean: Float, _ index: Int) -> simd_quatf {
            PetGull.spin(lean, Axis.z) * PetGull.spin(neck.turn, Axis.y) * PetGull.spin(neck.aim + neck.bend * Float(index - 1), Axis.x)
        }

        // 마디를 그릴 때의 방향. 향하는 쪽은 같고 제자리에서 비트는 정도만 줄인다. 고개를 등 뒤로 돌릴 때 목 밑동의 모서리가 가슴 밖으로 나오지 않게 한다.
        func slab(_ neck: Neck, lean: Float, _ index: Int) -> simd_quatf {
            link(neck, lean: lean, index) * PetGull.spin(max(-0.35, min(0.35, neck.turn)) - neck.turn, Axis.y)
        }

        // 마디 하나가 뻗은 거리. 목을 빼면 길이(위아래)만 늘어난다.
        func reach(_ neck: Neck, lean: Float, _ index: Int) -> V3 {
            link(neck, lean: lean, index).act(V3(links[index].x, links[index].y * neck.reach, links[index].z))
        }

        // 목 뿌리에서 고개 관절까지.
        func span(_ neck: Neck, lean: Float = 0) -> V3 { reach(neck, lean: lean, 0) + reach(neck, lean: lean, 1) + reach(neck, lean: lean, 2) }

        // 부리 끝을 바닥 기준의 자리(tip)에 두는 목. 고개(head)와 몸의 자리(body), 기울기(tilt)는 정해져 있다.
        // 목은 처음에는 서 있다가 끝으로 갈수록 숙는 활 모양이다. 닿지 않을 만큼 멀면 곧게 펴고 조금 늘인다.
        func neck(bill tip: V3, head: V3, body: V3, tilt: V3) -> Neck {
            let want = tip - PetGull.turn(head).act(bill) - body - PetGull.turn(tilt).act(root)
            let turn = abs(want.x) < 0.01 ? 0 : atan2(want.x, want.z)
            let goal = SIMD2(want.z * cos(turn) + want.x * sin(turn), want.y)
            func at(_ aim: Float, _ bend: Float, _ reach: Float = 1) -> SIMD2<Float> {
                let end = span(Neck(aim: aim, bend: bend, turn: 0, reach: reach))
                return SIMD2(end.z, end.y)
            }
            let far = simd_length(goal), longest = simd_length(at(0, 0)), offset = atan2(at(0, 0).x, at(0, 0).y)
            var aim = atan2(goal.x, goal.y) - offset
            guard far < longest * 0.99 else {
                let reach = min(1.25, far / longest)
                return Neck(aim: aim, bend: 0, turn: turn, reach: reach)
            }
            var bend = acos(max(-0.4, min(1, (far / (longest / 3) - 1) / 2)))
            for _ in 0..<8 {
                let miss = goal - at(aim, bend), step: Float = 0.002
                let a = (at(aim + step, bend) - at(aim, bend)) / step, b = (at(aim, bend + step) - at(aim, bend)) / step
                let det = a.x * b.y - a.y * b.x
                guard abs(det) > 0.001 else { bend += 0.05; continue }
                aim += max(-0.4, min(0.4, (miss.x * b.y - miss.y * b.x) / det))
                bend += max(-0.4, min(0.4, (a.x * miss.y - a.y * miss.x) / det))
            }
            return Neck(aim: aim, bend: bend, turn: turn, reach: 1)
        }

        // 부리 끝을 어깨 가까이에 두는 목. 꺾지 않고 움츠려 길이를 줄인다. 짧은 목을 심하게 꺾으면 밑동이 가슴을 뚫고 나온다.
        func tucked(bill tip: V3, head: V3, body: V3, tilt: V3) -> Neck {
            let want = tip - PetGull.turn(head).act(bill) - body - PetGull.turn(tilt).act(root)
            let goal = SIMD2(simd_length(SIMD2(want.x, want.z)), want.y)
            var neck = Neck(aim: atan2(goal.x, goal.y), bend: 0, turn: atan2(want.x, want.z), reach: 1)
            for _ in 0..<12 {
                let end = span(Neck(aim: neck.aim, bend: 0, turn: 0, reach: neck.reach))
                neck.reach = max(0.1, min(1.25, neck.reach * simd_length(goal) / simd_length(end)))
                neck.aim += atan2(goal.x, goal.y) - atan2(end.z, end.y)
            }
            return neck
        }

        // 발을 바닥에 붙인 채 몸을 숙일 때(angle) 엉덩이 관절이 제자리에 있도록 몸을 옮기는 거리.
        func bow(_ angle: Float) -> V3 { PetGull.pivot(angle, V3(0, hip.y, hip.z)) }

        // 발을 붙인 채 몸을 숙여 부리 끝을 바닥에서 height만큼 띄운 자세. 목이 짧아 고개만 숙여서는 바닥에 닿지 않으므로 몸을 앞으로 푹 숙인다.
        // 부리가 앞으로 나가는 거리는 목을 거의 다 폈을 때 닿는 만큼이다. tilt와 head는 몸과 고개를 숙이는 각도다.
        func bowed(to height: Float, tilt: Float = 0.62, head: Float = 0.7) -> Pose {
            var q = Pose()
            q.tilt.x = tilt
            q.body = bow(tilt)
            q.head.x = head
            let from = q.body + PetGull.turn(q.tilt).act(root), tip = PetGull.turn(q.head).act(bill)
            let long = simd_length(span(Neck())) * 0.95, drop = height - tip.y - from.y
            q.neck = neck(bill: V3(0, height, from.z + tip.z + sqrt(max(0.2, long * long - drop * drop))), head: q.head, body: q.body, tilt: q.tilt)
            q.tail.x = -tilt * 0.5
            return q
        }
        // 바닥의 것을 물 때와 그릇의 물을 뜰 때의 부리 높이. 바닥에서는 오물거리며 벌린 아랫부리가 바닥을 뚫지 않을 만큼 띄우고, 물은 그릇에 담긴 물까지만 숙인다. 물그릇은 몸이 작을수록 작다.
        var ground: Float { PetGull.mix(0.55, 0.75, size) }
        var water: Float { PetGull.mix(0.44, 0.98, size) }
        // 뛰어올라 받아먹을 때 발이 뜨는 높이. 아기는 아직 날개가 짧아 콩 뛰기만 한다.
        var leap: Float { stage == "baby" ? hip.y * 0.45 : hip.y * 0.68 }
        // 자판을 높이 at에 두었을 때 부리가 편하게 닿는 앞쪽 거리. 맥북을 여기에 놓는다.
        func desk(_ at: Float) -> Float {
            let q = bowed(to: at + 1.1, tilt: 0.44, head: 0.62)
            return PetGull.bill(q, on: self).z
        }
    }

    enum Axis {
        static let x = V3(1, 0, 0), y = V3(0, 1, 0), z = V3(0, 0, 1)
    }

    // MARK: 자세
    // 목. aim은 가운데 마디가 앞으로 숙은 각도, bend는 다음 마디로 갈 때마다 더 숙는 각도, turn은 옆으로 돌린 각도, reach는 길이 비율이다.
    struct Neck: Equatable, Sendable {
        var aim: Float = 0
        var bend: Float = 0
        var turn: Float = 0
        var reach: Float = 1
    }

    // 날개. open은 편 정도, flap은 위로 든 각도, bend는 손목 위아래, fold는 손목을 뒤로 접은 정도, twist는 앞날을 든 각도, sweep은 팔을 앞으로 내민 각도다.
    struct Wing: Equatable, Sendable {
        var open: Float = 0
        var flap: Float = 0
        var bend: Float = 0
        var fold: Float = 0
        var twist: Float = 0
        var sweep: Float = 0
    }

    // 기본값은 모델 그대로 선 자세다. 각도 셋은 (앞 숙임, 옆 돌림, 옆 기울기) 순서다.
    struct Pose: Equatable, Sendable {
        var body = V3.zero
        var tilt = V3.zero
        var neck = Neck()
        var lean: Float = 0
        var head = V3.zero
        var jaw: Float = 0
        // 발목이 선 자리에서 옮겨 간 거리와, 발의 (발끝 내림, 옆 돌림).
        var footL = V3.zero
        var footR = V3.zero
        var toeL = SIMD2<Float>.zero
        var toeR = SIMD2<Float>.zero
        // 꼬리의 (들기, 옆 돌림, 부채처럼 펴기).
        var tail = V3.zero
        var wingL = Wing()
        var wingR = Wing()
        var puff: Float = 1
        // 두 발이 함께 바닥에서 뜬 높이. 뛰어올라 받아먹을 때 그림자를 옅게 하는 데 쓴다.
        var leap: Float = 0
    }

    static func mix(_ a: Float, _ b: Float, _ w: Float) -> Float { a + (b - a) * w }
    static func mix(_ a: Neck, _ b: Neck, _ w: Float) -> Neck {
        Neck(aim: mix(a.aim, b.aim, w), bend: mix(a.bend, b.bend, w), turn: mix(a.turn, b.turn, w), reach: mix(a.reach, b.reach, w))
    }
    static func mix(_ a: Wing, _ b: Wing, _ w: Float) -> Wing {
        Wing(open: mix(a.open, b.open, w), flap: mix(a.flap, b.flap, w), bend: mix(a.bend, b.bend, w), fold: mix(a.fold, b.fold, w), twist: mix(a.twist, b.twist, w), sweep: mix(a.sweep, b.sweep, w))
    }
    static func mix(_ a: Pose, _ b: Pose, _ w: Float) -> Pose {
        if w <= 0 { return a }
        if w >= 1 { return b }
        return Pose(body: a.body + (b.body - a.body) * w, tilt: a.tilt + (b.tilt - a.tilt) * w, neck: mix(a.neck, b.neck, w), lean: mix(a.lean, b.lean, w),
                    head: a.head + (b.head - a.head) * w, jaw: mix(a.jaw, b.jaw, w),
                    footL: a.footL + (b.footL - a.footL) * w, footR: a.footR + (b.footR - a.footR) * w,
                    toeL: a.toeL + (b.toeL - a.toeL) * w, toeR: a.toeR + (b.toeR - a.toeR) * w,
                    tail: a.tail + (b.tail - a.tail) * w, wingL: mix(a.wingL, b.wingL, w), wingR: mix(a.wingR, b.wingR, w), puff: mix(a.puff, b.puff, w), leap: mix(a.leap, b.leap, w))
    }

    // 좌우를 바꾼 자세.
    static func mirrored(_ p: Pose) -> Pose {
        let side = V3(-1, 1, 1), angle = V3(1, -1, -1), toe = SIMD2<Float>(1, -1)
        return Pose(body: p.body * side, tilt: p.tilt * angle, neck: Neck(aim: p.neck.aim, bend: p.neck.bend, turn: -p.neck.turn, reach: p.neck.reach), lean: -p.lean,
                    head: p.head * angle, jaw: p.jaw, footL: p.footR * side, footR: p.footL * side, toeL: p.toeR * toe, toeR: p.toeL * toe,
                    tail: p.tail * V3(1, -1, 1), wingL: p.wingR, wingR: p.wingL, puff: p.puff, leap: p.leap)
    }

    // MARK: 부위에 놓기
    struct Joint: Sendable {
        var position: V3
        var rotation: simd_quatf
        var scale = V3(1, 1, 1)
        var hidden = false
    }

    // 부위마다의 자리와 방향을 put에 넘기고, 몸 전체의 자리와 방향을 돌려준다. 부위의 값은 몸 기준이고, 아랫부리(jaw)는 고개, 날개 끝(tip)은 날개 기준이다.
    @discardableResult
    static func place(_ pose: Pose, on rig: Rig, _ put: (String, Joint) -> Void) -> Joint {
        let still = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        let body = turn(pose.tilt), inner = body.inverse
        // 목: 뿌리는 몸을 따라가고 마디의 방향은 바닥 기준이다.
        var joint = pose.body + body.act(rig.root)
        for (index, name) in ["neckA", "neckB", "neckC"].enumerated() {
            put(name, Joint(position: inner.act(joint - pose.body), rotation: inner * rig.slab(pose.neck, lean: pose.lean, index), scale: V3(1, pose.neck.reach, 1)))
            joint += rig.reach(pose.neck, lean: pose.lean, index)
        }
        put("head", Joint(position: inner.act(joint - pose.body), rotation: inner * turn(pose.head)))
        put("jaw", Joint(position: .zero, rotation: spin(pose.jaw, Axis.x)))
        put("tail", Joint(position: rig.tail, rotation: spin(pose.tail.y, Axis.y) * spin(pose.tail.x, Axis.x), scale: V3(1 + 0.7 * pose.tail.z, 1, 1)))
        for side in [-1, 1] as [Float] {
            let name = side < 0 ? "L" : "R", flip = V3(side, 1, 1)
            // 다리: 엉덩이에서 발목까지를 잇는다. 발은 바닥 기준이라 몸이 기울어도 납작하다.
            let foot = side < 0 ? pose.footL : pose.footR, toes = side < 0 ? pose.toeL : pose.toeR
            let hip = rig.hip * flip, ankle = inner.act(rig.ankle * flip + foot - pose.body), shin = ankle - hip
            let long = max(0.05, simd_length(shin)), rest = max(0.05, rig.hip.y - rig.ankle.y)
            put("legB" + name, Joint(position: hip, rotation: arc(-Axis.y, shin / long), scale: V3(1, long / rest, 1)))
            put("foot" + name, Joint(position: ankle, rotation: inner * spin(toes.y, Axis.y) * spin(toes.x, Axis.x)))
            // 날개: 조금만 펼 때는 접은 판(arm)을 들고, 더 펴면 깃이 벌어진 편 날개(wing과 손목에서 꺾이는 tip)로 바꿔 보인다.
            // 덜 폈을 때의 편 날개는 팔이 옆구리를 따라 뒤로 눕고 윗면이 바깥을 봐서 접은 판과 같은 자리에 겹친다.
            let wing = side < 0 ? pose.wingL : pose.wingR, spread = wing.open > 0.2
            let back = 1 - smooth((wing.open - 0.2) / 0.8)
            let folded = spin(side * 1.42, Axis.y) * spin(1.42, Axis.x)
            put("wing" + name, Joint(position: rig.shoulder * flip, rotation: spin(side * wing.flap, Axis.z) * spin(-side * wing.sweep, Axis.y) * simd_slerp(still, folded, back) * spin(-wing.twist, Axis.x),
                                     scale: V3(1, 1, 1 - 0.5 * back), hidden: !spread))
            put("tip" + name, Joint(position: .zero, rotation: spin(side * wing.bend, Axis.z) * spin(side * wing.fold, Axis.y), hidden: !spread))
            let lift = min(0.2, max(0, wing.open))
            put("arm" + name, Joint(position: rig.panel * flip, rotation: spin(side * (wing.flap * lift * 2 + lift * 1.1), Axis.z) * spin(-side * lift * 0.9, Axis.y), hidden: spread))
        }
        return Joint(position: pose.body, rotation: body)
    }

    // 부리 끝의 자리(바닥 기준). 음식과 자판에 닿는지, 음표를 띄울 자리를 정할 때 쓴다.
    static func bill(_ pose: Pose, on rig: Rig) -> V3 {
        pose.body + turn(pose.tilt).act(rig.root) + rig.span(pose.neck, lean: pose.lean) + turn(pose.head).act(rig.bill)
    }

    // MARK: 셈
    static func spin(_ angle: Float, _ axis: V3) -> simd_quatf { simd_quatf(angle: angle, axis: axis) }
    // 옆 돌림, 앞 숙임, 옆 기울기를 차례로 겹친 회전.
    static func turn(_ angles: V3) -> simd_quatf { spin(angles.y, Axis.y) * spin(angles.x, Axis.x) * spin(angles.z, Axis.z) }
    // 한 방향에서 다른 방향으로 가는 가장 짧은 회전. 둘 다 길이가 1이다.
    static func arc(_ from: V3, _ to: V3) -> simd_quatf {
        let cross = simd_cross(from, to), dot = simd_dot(from, to)
        guard dot > -0.999 else { return spin(.pi, Axis.x) }
        return simd_normalize(simd_quatf(ix: cross.x, iy: cross.y, iz: cross.z, r: 1 + dot))
    }
    // 점 at을 축으로 앞으로 숙일 때 원점을 옮기는 거리.
    static func pivot(_ angle: Float, _ at: V3) -> V3 { at - spin(angle, Axis.x).act(at) }
    static func smooth(_ x: Float) -> Float {
        let u = min(1, max(0, x))
        return u * u * (3 - 2 * u)
    }
    // from에서 시작해 long초 뒤에 0으로 돌아오는 한 박.
    static func pulse(_ x: Float, _ from: Float, _ long: Float) -> Float {
        guard x > from, x < from + long else { return 0 }
        let s = sin((x - from) / long * .pi)
        return s * s
    }
    // 오르고 머물고 내리는 세기. 시작 전과 끝난 뒤는 0이다.
    static func window(_ x: Float, _ long: Float, rise: Float, fall: Float) -> Float { smooth(x / rise) * smooth((long - x) / fall) }

    // 적어 둔 (때, 값)을 차례로 부드럽게 잇는다. 처음과 끝에서는 그 값에 머문다.
    static func path(_ x: Float, _ keys: [(Float, Float)]) -> Float {
        guard var last = keys.first, x > last.0 else { return keys.first?.1 ?? 0 }
        for key in keys.dropFirst() {
            if x < key.0 { return mix(last.1, key.1, smooth((x - last.0) / (key.0 - last.0))) }
            last = key
        }
        return last.1
    }

    // MARK: 하는 일
    enum Work: Sendable { case typing, fast, thinking }

    // 날갯짓하는 동안의 몸가짐. 값의 뜻은 PetFlight.Pose와 같다.
    struct Air: Sendable {
        var pitch: Float = 0
        var legs: Float = 0
        var tail: Float = 0
        var fan: Float = 0
        var open: Float = 0
        var flap: Float = 0
        var beat: Float = 0
        var twist: Float = 0
        var crouch: Float = 0
        // 목을 앞으로 뻗은 정도, 달리는 정도, 편 날개를 활처럼 휘어 바람을 타는 정도.
        var neck: Float = 0
        var run: Float = 0
        var arch: Float = 0
        // 날갯짓 박자, 발이 떨어진 정도(0에서 1), 옆 기울기, 다리를 버둥거리는 크기와 박자, 고개.
        var phase: Float = 0
        var up: Float = 0
        var roll: Float = 0
        var kick: Float = 0
        var paddle: Float = 0
        var look = V3.zero
        // 외치는 세기.
        var call: Float = 0
    }

    struct Act: Equatable, Sendable {
        var name: String
        // 시작한 시각. 같은 짓을 다시 시작했는지 가른다.
        var start: Double
        var clock: Float
        // 먹는 음식을 담은 접시의 높이. 부리를 그 위까지만 숙인다. 바닥에 놓인 음식이면 0이다.
        var dish: Float = 0
        // 음식이 놓인 바닥이 갈매기의 발밑보다 높은 정도(PetSceneController.mealSpot).
        var floor: Float = 0
        // 몸이 보는 사람에게서 옆으로 돌아선 각도. 고개를 젖힐 때 이만큼 이쪽을 본다. 옆을 본 채로 젖히면 빨간 부리 끝이 한쪽 눈을 가린다.
        var aside: Float = 0
    }

    // 이번 프레임에 하는 일.
    struct Cue: Sendable {
        // 걷는 중인지와 빠르기(초당 칸). 제자리에서 도는 빠르기(초당 라디안).
        var walking = false
        var speed: Float = 0
        var turning: Float = 0
        // 볼 곳: 고개의 숙임, 돌림, 갸웃.
        var look = V3.zero
        var petted = false
        var sulky = false
        var cold = false
        var hot = false
        var dozing = false
        var asleep = false
        var work: Work?
        // 맥북 자판의 자리(높이, 앞). 바닥 기준이다.
        var desk: SIMD2<Float>?
        var act: Act?
        // 기지개의 세기.
        var stretch: Float = 0
        var air: Air?
    }

    // 버릇과 먹는 동작의 길이(초).
    static let lengths: [String: Double] = [
        "longcall": 2.3, "paddle": 3.7, "groom": 3.6, "oneleg": 6.5, "waggle": 1.3, "shake": 1.7, "lunge": 2.8, "toss": 1.25, "plead": 2.4, "peek": 3.2,
        "notice": 0.75, "snatch": 3.3, "munch": 2.8, "sip": 2.9, "sniff": 1.85, "savor": 1.05, "cheer": 1.9,
    ]
    // 튀어 오른 새우 과자를 받아먹는 때(snatch의 한 번 안에서). 봉지에서 튀어 오르고(pop), 뛰어오른 꼭대기에서 부리를 탁 닫고(snap), 고개를 젖혀 넘긴다(gone).
    static let pop: Float = 0.14
    static let snap: Float = 0.6
    static let gone: Float = 1.2
    // 바닥의 간식을 무는 때와 물어 드는 때. 물 때 음식이 줄고, 들면서 부리에 문 조각이 보이기 시작한다(morsel). 물자마자 보이면 부리 끝에 달린 조각이 바닥이나 접시를 뚫고 나왔다.
    static let grab = 0.5
    static let lift: Float = 0.7
    // 물 한 모금의 길이와, 세 모금째를 다 뜨고 부리를 떼는 때. 이때 물그릇을 치운다.
    static let gulp = 0.85
    static let drained = 2.2
    // 외칠 때 소리를 내는 때. 장면이 이때마다 음표를 띄운다.
    // held, flight, hover는 들렸을 때, 날아오를 때, 제자리에서 바람을 탈 때다.
    static let calls: [String: [Double]] = [
        "longcall": [0.66, 0.98, 1.28, 1.56], "cheer": [0.4, 0.72, 1.02], "plead": [0.42, 0.92, 1.42], "held": [0.15, 0.6], "flight": [0.34, 0.76], "hover": [0.5, 0.9],
    ]

    let rig: Rig
    // 바닥에 부리를 댄 자세와 날개 깃을 고르는 자세. 단계마다 몸의 비율이 달라 처음 한 번 계산해 둔다.
    let pecking: Pose
    let grooming: Pose
    private var desk: (spot: SIMD2<Float>, press: Pose, hover: Pose, watch: Pose)?

    private(set) var pose = Pose()
    // 흐른 시간. 장면마다 처음 값을 다르게 둬 여러 화면의 갈매기가 똑같이 움직이지 않는다.
    // 며칠씩 켜 두는 앱이라 Double로 센다. Float로 세면 사흘쯤 지나 한 프레임을 더해도 값이 바뀌지 않아 졸거나 자판을 쪼던 자세로 굳는다.
    private var clock: Double
    // 걸음 박자(2파이가 두 걸음)와 걸음의 세기, 제자리걸음의 세기.
    private(set) var stride: Float = 0
    private var gait: Float = 0
    private var shuffle: Float = 0
    // 고개가 지금 보는 곳과 옮겨 가는 빠르기.
    private var gaze = V3.zero
    private var gazeSpeed = V3.zero
    // 상태마다의 세기(0에서 1).
    private var pet: Float = 0
    private var sulk: Float = 0
    private var chill: Float = 0
    private var heat: Float = 0
    private var doze: Float = 0
    private var sleep: Float = 0
    private var busy: Float = 0
    private var flying: Float = 0
    private var working = Work.typing
    private var workBlend: (from: Pose, left: Float)?
    private var workPose = Pose()
    private var lastAir = Air()
    // 버둥거리는 두 다리의 박자에 더할 값. 거울상이 바뀌면 왼발과 오른발이 바뀌므로 반 바퀴 옮긴다.
    private var paddle: Float = 0
    // 하던 짓과 그 세기. 도중에 끊기면 그 자세를 남겨 0.25초에 걸쳐 거둔다.
    private var act: Act?
    private var actPose = Pose()
    private var actWeight: Float = 0
    private var ghost = Pose()
    private var ghostWeight: Float = 0
    private var ghostFade: Float = 0
    // 다듬거나 한 발로 설 때 쓰는 쪽. 보는 사람 쪽(-1)이고 거울상이 바뀌면 같이 뒤집는다.
    // 갸웃하거나 꼬리를 흔드는 것처럼 한쪽으로 치우친 움직임은 모두 이 쪽을 따른다.
    private var side: Float = -1
    // 졸 때, 잘 때, 쓰다듬을 때, 맥북 앞에서 갸웃하는 쪽(1이나 -1). 거울상이 바뀌면 뒤집었다가 0.5초에 걸쳐 1로 돌아온다. 바로 돌아오면 고개가 한 프레임에 반대로 꺾였다.
    private var hand: Float = 1
    private var tilting: Float { hand * (1.5 - 0.5 * hand * hand) }
    // 몸서리: 남은 시간과 크기.
    private var quake: (left: Float, long: Float, size: Float) = (0, 1, 0)

    init(_ rig: Rig, clock: Double = 0) {
        self.rig = rig
        self.clock = clock
        pecking = rig.bowed(to: rig.ground)
        // 깃 고르기: 고개를 왼쪽으로 돌려 부리 끝을 날개 앞쪽에 댄다. 목이 짧아 뒤까지 닿지 않으므로 가슴을 내밀고 날개를 조금 들어 부리에 가져다 댄다. 얼굴이 보는 사람 쪽에 남는다.
        var groom = Pose()
        groom.head = V3(0.62, -1.3, -0.1)
        groom.tilt = V3(-0.06, 0.1, -0.06)
        groom.neck = rig.tucked(bill: V3(-rig.shoulder.x - 1.2, rig.shoulder.y - 0.6 * rig.size, rig.shoulder.z + 1.1), head: groom.head, body: .zero, tilt: groom.tilt)
        // 목이 거의 바로 뒤로 눕는 단계가 있다. 어느 단계든 고개를 돌리는 왼쪽으로 돌아가게 한다.
        if groom.neck.turn > 0 { groom.neck.turn -= 2 * .pi }
        grooming = groom
    }
}

// MARK: 자세 만들기
nonisolated extension PetGull {
    // 이번 프레임의 자세를 만든다.
    mutating func step(_ cue: Cue, dt: Float) -> Pose {
        clock += Double(dt)
        Self.ramp(&sleep, cue.asleep, dt, rise: 1.1, fall: 0.7)
        // 푹 자는 동안에도 조는 세기를 함께 둔다. 빼면 앉아 졸다 잠들 때 몸이 한 번 솟았다 내려앉는다.
        Self.ramp(&doze, cue.dozing || cue.asleep, dt, rise: 1, fall: 0.7)
        Self.ramp(&sulk, cue.sulky, dt, rise: 0.6, fall: 0.5)
        Self.ramp(&chill, cue.cold, dt, rise: 0.7, fall: 0.6)
        Self.ramp(&heat, cue.hot, dt, rise: 0.6, fall: 0.4)
        Self.ramp(&pet, cue.petted && !cue.dozing && !cue.asleep, dt, rise: 0.3, fall: 0.4)
        Self.ramp(&busy, cue.work != nil, dt, rise: 0.4, fall: 0.35)
        Self.ramp(&flying, cue.air != nil, dt, rise: 0.2, fall: 0.25)
        Self.follow(&gaze, &gazeSpeed, to: cue.look, time: sulk > 0.5 || doze > 0.5 ? 0.42 : 0.2, dt: dt)
        hand = min(1, hand + dt * 4)

        var p = standing()
        p = Self.mix(p, sulking(p), Self.smooth(sulk))
        p = Self.mix(p, chilled(p), Self.smooth(chill))
        p = Self.mix(p, dozing(p), Self.smooth(doze))
        strut(&p, cue, dt: dt)
        p = perform(p, cue, dt: dt)
        p = Self.mix(p, stretched(p), cue.stretch)
        p = Self.mix(p, petted(p), Self.smooth(pet))
        if busy > 0 { p = Self.mix(p, atWork(p, cue, dt: dt), Self.smooth(busy)) } else { workBlend = nil }
        if flying > 0 {
            if let air = cue.air {
                // 손에서 놓는 순간 버둥거리던 다리와 고개가 한 프레임에 멈추지 않게 조금 늦게 따라간다.
                let before = lastAir, w = 1 - exp(-dt / 0.1)
                lastAir = air
                lastAir.kick = Self.mix(before.kick, air.kick, w)
                lastAir.look = before.look + (air.look - before.look) * w
            }
            p = Self.mix(p, flapping(p, lastAir, dt: dt), Self.smooth(flying))
        }
        p = Self.mix(p, sleeping(p), Self.smooth(sleep))
        // 더우면 부리를 조금 벌리고 목을 잘게 떨며 헐떡인다.
        let hot = Self.smooth(heat) * (1 - Self.smooth(sleep))
        if hot > 0 {
            p.jaw += (0.16 + 0.05 * rock(22)) * hot
            p.neck.reach += 0.008 * rock(22) * hot
        }
        // 몸서리.
        if quake.left > 0 {
            quake.left -= dt
            let x = quake.long - quake.left, w = Self.window(x, quake.long, rise: 0.12, fall: 0.2) * quake.size
            p.tilt.z += sin(x * 62) * w
            p.lean -= sin(x * 62 - 0.8) * w * 0.8
            p.head.z += sin(x * 62 - 1.4) * w
        }
        pose = p
        return p
    }

    // 추워서 부르르 떤다.
    mutating func shiver(_ size: Float, _ long: Float) { quake = (long, long, size) }

    // 거울상이 바뀌는 순간 보이는 모습이 그대로 이어지게 좌우 값을 모두 뒤집는다. 왼발과 오른발이 바뀌므로 걸음은 반 바퀴 옮긴다.
    mutating func flip() {
        gaze *= V3(1, -1, -1)
        gazeSpeed *= V3(1, -1, -1)
        stride += .pi
        side = -side
        hand = -hand
        ghost = Self.mirrored(ghost)
        actPose = Self.mirrored(actPose)
        workPose = Self.mirrored(workPose)
        if let blend = workBlend { workBlend = (Self.mirrored(blend.from), blend.left) }
        lastAir.roll = -lastAir.roll
        lastAir.look *= V3(1, -1, -1)
        paddle = paddle == 0 ? .pi : 0
        quake.size = -quake.size
        pose = Self.mirrored(pose)
    }

    // 정해진 때의 자세 하나. 움직임 줄이기처럼 프레임마다 그리지 않는 화면이 쓴다.
    mutating func still(_ cue: Cue) -> Pose {
        var pose = Pose()
        for _ in 0..<40 { pose = step(cue, dt: 0.1) }
        return pose
    }

    // 걷는 빠르기(크기 1일 때 초당 pt). 바탕화면 창을 옮기는 쪽과 발을 놀리는 쪽이 같은 값을 써서 발이 미끄러지지 않는다.
    // 몸이 작은 아기는 종종걸음으로 바삐 걷는다.
    static func pace(_ stage: String?, sulky: Bool) -> CGFloat {
        let pace: CGFloat = stage == "baby" ? 36 : stage == "little" ? 38 : 40
        return pace * (sulky ? 0.62 : 1)
    }

    // 먹이 앞에 섰을 때 부리 끝이 몸 가운데에서 앞으로 나가는 거리. 음식을 이만큼 떨어뜨려 놓으면 부리가 닿는다.
    var biteReach: Float { Self.bill(pecking, on: rig).z }

    // 흐른 시간에 맞춰 -1과 1 사이를 오가는 값. rate는 초당 라디안이다.
    private func rock(_ rate: Double) -> Float { Float(sin(clock * rate)) }
    // long초마다 되풀이하는 박자. 몇 번째인지와 그 안에서 지난 정도(0에서 1)를 돌려준다.
    private func beat(_ long: Double) -> (count: Int, at: Float) {
        let turns = clock / long, whole = floor(turns)
        return (Int(whole), Float(turns - whole))
    }

    private static func ramp(_ value: inout Float, _ on: Bool, _ dt: Float, rise: Float, fall: Float) {
        value = on ? min(1, value + dt / rise) : max(0, value - dt / fall)
    }

    // 목표를 부드럽게 따라간다. 출발과 도착에서 모두 천천히 움직이고, 도중에 목표가 바뀌어도 빠르기가 이어진다(임계 감쇠 스프링).
    static func follow(_ value: inout V3, _ speed: inout V3, to goal: V3, time: Float, dt: Float) {
        let pace = 2 / time, fade = exp(-pace * dt), gap = value - goal, push = (speed + pace * gap) * dt
        speed = (speed - pace * push) * fade
        value = goal + (gap + push) * fade
        // 거의 닿았으면 멈춘다. 가만히 서 있을 때 화면을 다시 그리지 않게 한다.
        if simd_length(value - goal) < 0.0004, simd_length(speed) < 0.002 { (value, speed) = (goal, .zero) }
    }

    // 서 있기. 고개를 돌리면 목도 반쯤 따라 돈다.
    private func standing() -> Pose {
        var p = Pose()
        p.head = gaze
        p.neck.turn = gaze.y * 0.5
        p.neck.aim = max(-0.12, gaze.x * 0.35)
        p.neck.bend = gaze.x * 0.2
        p.lean = -gaze.z * 0.22
        return p
    }

    // 배고프거나 목마르면 목을 어깨에 묻고 고개를 떨군 채 가끔 한숨 쉬듯 더 숙인다.
    private func sulking(_ p: Pose) -> Pose {
        let sigh = max(0, rock(0.9))
        var q = p
        q.body.y -= rig.hip.y * 0.05
        q.neck = Neck(aim: 0.34 + 0.08 * sigh, bend: 0.12, turn: p.neck.turn * 0.6, reach: 0.7)
        q.head = V3(0.2 + 0.09 * sigh, p.head.y * 0.6, p.head.z * 0.5)
        q.tail.x = -0.25
        return q
    }

    // 추우면 목을 어깨 속에 묻고 깃털을 부풀린다.
    private func chilled(_ p: Pose) -> Pose {
        var q = p
        q.neck = Neck(aim: 0, bend: 0.1, turn: p.neck.turn, reach: 0.42)
        q.body.y -= rig.hip.y * 0.2
        q.tail.x = -0.16
        q.puff = 1.07
        return q
    }

    // 졸리면 배를 깔고 앉아 꾸벅꾸벅 존다. 고개가 스르르 내려갔다가 흠칫 다시 선다.
    private func dozing(_ p: Pose) -> Pose {
        let x = beat(5.6).at, nod = Self.smooth(x / 0.72) * (1 - Self.smooth((x - 0.8) / 0.1))
        var q = p
        q.body = V3(0, -rig.belly, 0)
        q.tilt = .zero
        q.neck = Neck(aim: 0.06 + 0.3 * nod, bend: 0.08 + 0.06 * nod, turn: 0, reach: 0.6 - 0.12 * nod)
        q.head = V3(0.1 + 0.26 * nod, 0, 0.08 * tilting)
        q.lean = 0
        q.tail.x = -0.1
        return q
    }

    // 푹 잘 때는 배를 바닥에 붙이고 목을 접어 고개를 깃털 속에 파묻는다.
    private func sleeping(_ p: Pose) -> Pose {
        var q = Pose()
        q.body = V3(0, -rig.belly, 0)
        q.neck = Neck(aim: 0.12, bend: 0.1, turn: 0, reach: Self.mix(0.45, 0.24, Self.smooth((rig.size - 0.53) / 0.47)))
        q.head = V3(0.12, 0.12 * tilting, 0.14 * tilting)
        q.tail.x = -0.08
        q.puff = 1.02
        // 자는 동안에도 가끔 하는 짓(꼬리 털기)은 그대로 얹는다.
        q.tail += p.tail * V3(0, 1, 1)
        return q
    }

    // 쓰다듬으면 목을 조금 움츠려 손 쪽으로 고개를 기대고 꼬리를 살랑인다.
    private func petted(_ p: Pose) -> Pose {
        let sway = rock(3.2), way = tilting
        var q = p
        q.neck = Neck(aim: 0.1, bend: 0.1, turn: 0, reach: 0.74 + 0.03 * sway)
        q.lean = (-0.1 - 0.04 * sway) * way
        q.head = V3(0.02, 0, (0.24 + 0.05 * sway) * way)
        q.tilt.z += 0.035 * sway * way
        q.tail = V3(0.12, 0.34 * rock(10) * way, 0.2)
        return q
    }

    // 기지개: 두 날개를 등 위로 높이 치켜들고 목을 앞으로 쭉 뻗는다.
    private func stretched(_ p: Pose) -> Pose {
        var q = p
        q.tilt = V3(0.18, 0, 0)
        q.body = rig.bow(0.18)
        q.neck = Neck(aim: 1.12, bend: 0.08, turn: 0, reach: 1.24)
        q.head = V3(-0.06, 0, 0)
        q.lean = 0
        q.wingL = Wing(open: 1, flap: 1.12, bend: -0.3, fold: 0.6, twist: 0.35)
        q.wingR = q.wingL
        q.tail = V3(0.05, 0, 0.7)
        return q
    }

    // MARK: 당당하게 걷기
    // 가슴을 내밀고 두 발을 번갈아 성큼성큼 내딛는다. 디딘 발은 몸이 나아가는 만큼 정확히 뒤로 가서 바닥에서 미끄러지지 않는다.
    // 뗀 발은 발끝을 늘어뜨렸다가 내려놓기 전에 살짝 들어 물갈퀴로 바닥을 찰싹 딛는다. 몸은 거의 흔들리지 않고 고개만 걸음마다 앞뒤로 조금 까딱인다.
    // 제자리에서 돌 때도 몸이 미끄러지지 않게 발을 동동 구른다(shuffle).
    private mutating func strut(_ p: inout Pose, _ cue: Cue, dt: Float) {
        Self.ramp(&gait, cue.walking, dt, rise: 0.25, fall: 0.3)
        Self.ramp(&shuffle, !cue.walking && abs(cue.turning) > 0.35 && cue.air == nil, dt, rise: 0.14, fall: 0.26)
        let g = Self.smooth(gait), w = max(g, 0.62 * Self.smooth(shuffle))
        guard w > 0 else {
            // 달리는 동안(flapping)은 걸음 박자를 거기서 센다.
            if flying == 0 { stride = 0 }
            return
        }
        let duty: Float = 0.56, far = rig.hip.y * 0.52
        // 디딘 발이 뒤로 가는 빠르기가 걷는 빠르기와 같도록 박자를 정한다. 몸을 비스듬히 두고 걸으므로 발은 그만큼 더 간다.
        let pace = max(cue.speed / 0.913, 2.6 * (1 - g) + 1.2)
        stride += dt * (cue.walking ? .pi * duty * pace / far : 2 * .pi * 2)
        let u = stride / (2 * .pi)
        let left = Self.tread(u, duty: duty), right = Self.tread(u + 0.5, duty: duty)
        let lift = rig.hip.y * 0.2
        func foot(_ step: (z: Float, up: Float, toe: Float), _ side: Float) -> (V3, SIMD2<Float>) {
            // 발끝을 늘어뜨리면 그만큼 발목을 더 들어 발끝이 바닥을 뚫지 않게 한다.
            let toe = step.toe * w
            return (V3(-side * 0.25 * g, step.up * lift * w + rig.toe * sin(max(0, toe)), step.z * far * g), SIMD2(toe, -side * 0.08 * g))
        }
        let (footL, toeL) = foot(left, -1), (footR, toeR) = foot(right, 1)
        p.footL += footL
        p.footR += footR
        p.toeL += toeL
        p.toeR += toeR
        // 왼발로 선 가운데가 1, 오른발로 선 가운데가 -1이다. 아기는 아직 걸음이 서툴러 몸이 더 흔들린다.
        let phase = 2 * .pi * (u - duty / 2), on = cos(phase), twist = sin(phase)
        let calm: Float = cue.sulky ? 0.7 : 1, small = Self.smooth((1 - rig.size) / 0.47)
        let roll = (0.065 + 0.055 * small) * calm, slide = rig.hip.y * 0.08
        p.body.x -= slide * on * w
        p.body.y += rig.hip.y * (-0.03 + 0.03 * cos(2 * phase)) * w
        p.tilt += V3(-0.05 * g * calm, -(0.05 + 0.05 * small) * twist * w, roll * on * w)
        p.lean -= (0.05 + 0.04 * small) * on * w
        p.neck.aim += (0.05 + 0.1 * cos(2 * phase - 0.7)) * g
        p.head += V3(0.02 * cos(2 * phase - 1.1) * g, 0.03 * twist * w, -0.02 * on * w)
        p.tail += V3(0.06 * g, 0.14 * sin(phase - 0.5) * w, 0)
    }

    // 발 하나의 한 걸음(u는 한 바퀴에 1). 앞뒤 자리(-1에서 1), 든 정도, 발끝을 내린 각도를 돌려준다.
    private static func tread(_ u: Float, duty: Float) -> (z: Float, up: Float, toe: Float) {
        let u = u - floor(u)
        if u < duty { return (1 - 2 * u / duty, 0, 0) }
        // 뒤에서 앞으로 가져온다. 뗄 때와 디딜 때의 빠르기가 바닥에 붙은 발과 이어진다.
        let x = (u - duty) / (1 - duty), slope = -2 * (1 - duty) / duty, x2 = x * x, x3 = x2 * x
        let z = -(2 * x3 - 3 * x2 + 1) + slope * (x3 - 2 * x2 + x) + (3 * x2 - 2 * x3) + slope * (x3 - x2)
        let arch = sin(x * .pi)
        return (z, arch * arch, 0.52 * pulse(x, 0, 0.8) - 0.2 * pulse(x, 0.62, 0.38))
    }

    // MARK: 하는 짓
    // 새 짓을 시작하거나 하던 짓이 끊기면 그때의 자세를 남겨(ghost) 0.25초에 걸쳐 거둔다.
    private mutating func perform(_ p: Pose, _ cue: Cue, dt: Float) -> Pose {
        if cue.act?.start != act?.start || cue.act?.name != act?.name {
            let old = ghostWeight * Self.smooth(ghostFade), total = 1 - (1 - old) * (1 - actWeight)
            if total > 0.001 {
                ghost = Self.mix(ghost, actPose, actWeight / total)
                ghostWeight = total
                ghostFade = 1
            } else {
                ghostWeight = 0
            }
            actWeight = 0
            // 새 짓은 늘 보는 사람 쪽에서 시작한다. 거울상으로 뒤집어도 모델의 왼쪽(-1)이 보는 사람 쪽이다.
            side = -1
        }
        act = cue.act
        var q = p
        if ghostWeight > 0 {
            q = Self.mix(q, ghost, ghostWeight * Self.smooth(ghostFade))
            ghostFade -= dt / 0.25
            if ghostFade <= 0 { ghostWeight = 0 }
        }
        guard let act else { actWeight = 0; return q }
        (actPose, actWeight) = play(act, on: p)
        return Self.mix(q, actPose, actWeight)
    }

    // 외치는 때마다 목을 앞으로 내지르는 세기.
    static func call(_ name: String, _ x: Float) -> Float {
        (calls[name] ?? []).reduce(0) { max($0, smooth((x - Float($1)) / 0.09) * smooth((Float($1) + 0.38 - x) / 0.22)) }
    }

    private func play(_ act: Act, on p: Pose) -> (Pose, Float) {
        let x = act.clock, long = Float(Self.lengths[act.name] ?? 1)
        // 갸웃하고 꼬리를 흔드는 쪽. 하는 도중에 거울상이 바뀌면 같이 뒤집혀 보이는 모습이 이어진다.
        let way = -side
        var q = p
        switch act.name {
        case "longcall", "cheer":
            return (calling(x, p, way, act), Self.window(x, long, rise: 0.05, fall: 0.36))
        case "paddle":
            // 발 구르기: 바닥을 내려다보며 두 발을 번갈아 동동 구르고, 고개를 갸웃해 들여다보다가 콕 쪼아 본다. 갈매기는 이렇게 땅속의 벌레를 불러낸다.
            let go = Self.window(x - 0.4, 1.8, rise: 0.25, fall: 0.25), step = sin(x * 27) * way, lift = rig.hip.y * 0.27
            q.tilt.x = 0.1
            q.body = rig.bow(0.1) + V3(0, -rig.hip.y * 0.05 * go * (1 + 0.7 * cos(x * 54)), 0)
            q.neck = Neck(aim: 0.55, bend: 0.1, turn: 0, reach: 0.95)
            q.head = V3(0.44, 0, 0.3 * way * Self.window(x - 2, 0.8, rise: 0.16, fall: 0.2))
            q.tilt.z += 0.055 * step * go
            q.footL.y += lift * max(0, step) * go
            q.footR.y += lift * max(0, -step) * go
            q.tail = V3(0.05, 0.12 * step * go, 0.15)
            let peck = Self.pulse(x, 2.5, 0.62)
            q = Self.mix(q, pecking, peck)
            q.jaw = 0.3 * Self.pulse(x, 2.66, 0.24)
            return (q, Self.window(x, long, rise: 0.4, fall: 0.45))
        case "munch":
            return (munching(x, p, way, act), Self.window(x, long, rise: 0.05, fall: 0.12))
        case "snatch":
            return (snatching(x, p, way), Self.window(x, long, rise: 0.05, fall: 0.12))
        case "groom":
            // 깃 고르기: 고개를 돌려 살짝 든 날개의 깃을 부리로 잘근잘근 다듬는다. 도중에 자리를 옮긴다.
            q = side < 0 ? grooming : Self.mirrored(grooming)
            let nib = sin(x * 21) * Self.window(x, long, rise: 0.7, fall: 0.7), move = Self.smooth((x - 1.6) / 0.35)
            q.neck.aim -= 0.06 * move
            q.neck.turn *= 1 - 0.1 * move
            q.head += V3(0.06 * nib - 0.1 * move, 0, (0.04 * nib + 0.12 * move) * side)
            q.jaw = 0.2 * max(0, nib)
            q.tail = V3(0.05, 0.3 * sin(x * 28) * Self.pulse(x, 2.5, 0.7) * way, 0.2)
            let lifted = Wing(open: 0.16 + 0.03 * nib)
            if side < 0 { q.wingL = lifted } else { q.wingR = lifted }
            return (q, Self.window(x, long, rise: 0.55, fall: 0.6))
        case "oneleg":
            // 한 발로 서기: 보는 사람 쪽 발을 배 깃 속에 넣고 남은 발 위로 몸을 옮긴다. 도중에 한 번 기우뚱하며 날개로 균형을 잡는다.
            let slip = Self.pulse(x, 3.1, 1.3), wobble = sin((x - 3.1) * 9) * slip * way
            q.body.x = -side * rig.hip.x * 0.7 + 0.25 * wobble
            q.tilt.z = side * 0.05 + 0.09 * wobble
            q.lean = -side * 0.03 - 0.1 * wobble
            q.neck.reach = p.neck.reach * 0.86
            q.wingL.open += 0.14 * slip
            q.wingR.open += 0.14 * slip
            let tucked = V3(-side * 0.5, max(0, rig.hip.y - rig.ankle.y - 0.5), 0.3), under = SIMD2<Float>(-0.1, 0)
            if side < 0 { (q.footL, q.toeL) = (tucked, under) } else { (q.footR, q.toeR) = (tucked, under) }
            return (q, Self.window(x, long, rise: 0.6, fall: 0.55))
        case "waggle":
            // 꼬리 털기: 엉덩이까지 같이 씰룩인다.
            let beat = sin(x * 33) * way
            q.tail = V3(0.24, 0.55 * beat, 0.45)
            q.tilt.y -= 0.045 * beat
            q.tilt.z += 0.02 * beat
            return (q, Self.window(x, long, rise: 0.16, fall: 0.35))
        case "shake":
            // 푸르르 털기: 고개에서 시작한 떨림이 목과 몸을 지나 꼬리까지 내려간다.
            func wave(_ late: Float) -> Float { sin((x - late) * 47) * Self.window(x - late, 1.15, rise: 0.25, fall: 0.45) * way }
            q.head += V3(0, 0.1 * wave(0), 0.32 * wave(0))
            q.lean += 0.11 * wave(0.07)
            q.tilt.z += 0.1 * wave(0.16)
            q.tail = V3(0.1, 0.5 * wave(0.3), 0.4)
            q.neck.reach = p.neck.reach * 0.92
            q.puff = 1 + 0.07 * Self.window(x, long, rise: 0.4, fall: 0.5)
            q.wingL.open += 0.09 + 0.05 * wave(0.16)
            q.wingR.open += 0.09 - 0.05 * wave(0.16)
            return (q, Self.window(x, long, rise: 0.2, fall: 0.3))
        case "lunge":
            // 한쪽 기지개: 보는 사람 쪽 날개와 다리를 함께 뒤로 쭉 뻗는다.
            q.body = V3(-side * rig.hip.x * 0.55, 0, 0.3) + rig.bow(0.1)
            q.tilt = V3(0.1, 0, side * 0.09)
            q.neck = Neck(aim: 0.5, bend: 0.06, turn: -side * 0.1, reach: 1.15)
            q.head = V3(0, -side * 0.12, 0)
            let wing = Wing(open: 1, flap: -0.3, bend: -0.12, fold: 0.6, twist: 0.1)
            let foot = V3(side * 0.5, rig.toe * sin(0.75) + 0.3, -rig.hip.y * 1.05), toe = SIMD2<Float>(0.75, 0)
            if side < 0 { (q.wingL, q.footL, q.toeL) = (wing, foot, toe) } else { (q.wingR, q.footR, q.toeR) = (wing, foot, toe) }
            q.tail = V3(0, 0, 0.5)
            return (q, Self.window(x, long, rise: 0.75, fall: 0.65))
        case "toss":
            // 인사: 부리를 위로 톡톡 두 번 치켜든다.
            let flick = Self.pulse(x, 0.16, 0.34) + 0.85 * Self.pulse(x, 0.56, 0.34)
            q.neck = Neck(aim: 0.12 - 0.14 * flick, bend: 0.04, turn: p.neck.turn * 0.6, reach: 1.02 + 0.16 * flick)
            q.head = V3(0.1 - 0.52 * flick, p.head.y * 0.6 - 0.9 * act.aside, 0.08 * way)
            q.jaw = 0.24 * flick
            q.tail.y += 0.3 * sin(x * 28) * Self.pulse(x, 0.5, 0.6) * way
            return (q, Self.window(x, long, rise: 0.16, fall: 0.24))
        case "plead":
            // 조르기: 어깨를 움츠리고 날개를 잘게 떨며 부리를 자꾸 치켜든다. 어린 갈매기가 어미에게 먹이를 달라고 하는 몸짓이다.
            let flick = Self.pulse(x, 0.28, 0.44) + Self.pulse(x, 0.78, 0.44) + Self.pulse(x, 1.28, 0.44), quiver = 0.035 * sin(x * 50) * way
            q.body.y -= rig.hip.y * 0.13
            q.neck = Neck(aim: 0.26 - 0.24 * flick, bend: 0.1, turn: p.neck.turn * 0.5, reach: 0.62 + 0.3 * flick)
            q.head = V3(0.12 - 0.54 * flick, p.head.y * 0.5 - 0.9 * act.aside, 0)
            q.jaw = 0.55 * Self.call(act.name, x)
            q.wingL.open += 0.13 + quiver
            q.wingR.open += 0.13 - quiver
            q.tail = V3(0.05, 0.12 * sin(x * 25) * way, 0.2)
            return (q, Self.window(x, long, rise: 0.25, fall: 0.35))
        case "peek":
            // 기웃거리기: 목을 쭉 빼고 몸을 기울여 이쪽에서 한 번, 저쪽에서 한 번 빤히 들여다본다. 넉살 좋은 성격이 드러난다.
            let over = way * Self.path(x, [(1.4, 1), (1.62, -1)]), nib = 0.05 * sin(x * 5)
            q.tilt.x = 0.13
            q.body = rig.bow(0.13)
            q.neck = Neck(aim: 0.55 + nib, bend: 0.02, turn: 0.34 * over, reach: 1.42)
            q.head = V3(0.1, 0.16 * over, -0.34 * over)
            q.lean = -0.05 * over
            q.tail = V3(0.16, 0, 0.1)
            return (q, Self.window(x, long, rise: 0.36, fall: 0.42))
        case "notice":
            // 먹이를 알아챈다: 목을 쑥 빼고 고개를 갸웃하며 날개를 들썩인다.
            q.neck.reach = 1.34
            q.neck.aim = 0.02
            q.head.z = 0.18 * way
            q.head.x = 0.08
            q.wingL.open += 0.12
            q.wingR.open += 0.12
            return (q, Self.window(x, long, rise: 0.14, fall: 0.25))
        case "sip":
            return (sipping(x, p, act), Self.window(x, long, rise: 0.05, fall: 0.12))
        case "sniff":
            // 배부름: 냄새만 맡고 고개를 돌려 도리도리한다.
            let away = Self.smooth((x - 0.62) / 0.3), sniff = sin(x * 19) * (1 - away) * Self.smooth(x / 0.4)
            q = Self.mix(p, pecking, 0.42 * Self.smooth(x / 0.4) * (1 - away))
            q.neck.turn += 0.5 * away * side
            q.head += V3(0.03 * sniff - 0.08 * away, (0.62 + 0.16 * sin((x - 0.8) * 13) * Self.window(x - 0.8, 0.8, rise: 0.15, fall: 0.2)) * away * side, 0)
            return (q, Self.window(x, long, rise: 0.05, fall: 0.3))
        case "savor":
            // 음미하기: 눈을 감고 고개를 갸웃한 채 꼬리를 살랑인다.
            q.neck = Neck(aim: 0.02, bend: 0.08, turn: 0, reach: 0.88)
            q.head = V3(-0.06, 0, 0.24 * way)
            q.lean = -0.06 * way
            q.tail = V3(0.14, 0.34 * sin(x * 24) * way, 0.25)
            return (q, Self.window(x, long, rise: 0.25, fall: 0.25))
        default:
            return (p, 0)
        }
    }

    // 길게 외치기: 부리를 가슴 아래까지 푹 숙였다가 고개를 하늘로 치켜들고 끼룩끼룩끼룩 외친다. 갈매기를 대표하는 몸짓이다.
    // 좋아하는 간식을 먹고 외칠 때(cheer)는 살짝만 숙였다가 바로 치켜들고 꼬리를 흔든다.
    private func calling(_ x: Float, _ p: Pose, _ way: Float, _ act: Act) -> Pose {
        let first = Float(Self.calls[act.name]?.first ?? 0.5), c = Self.call(act.name, x), glad: Float = act.name == "cheer" ? 1 : 0
        let dip = (1 - 0.6 * glad) * Self.smooth(x / (first - 0.3)) * (1 - Self.smooth((x - first + 0.28) / 0.22)), up = Self.smooth((x - first + 0.24) / 0.22)
        var low = p, high = p
        low.tilt.x = 0.34
        low.body = rig.bow(0.34)
        low.head = V3(1, 0, 0)
        // 몸이 작은 아기는 부리가 바닥을 뚫지 않게 키만큼만 숙인다.
        low.neck = rig.neck(bill: V3(0, 1.1 + 2 * rig.size, 12 * rig.size), head: low.head, body: low.body, tilt: low.tilt)
        low.neck.turn = p.neck.turn * 0.5
        low.head.y = p.head.y * 0.5
        low.tail.x = 0.15
        high.tilt.x = -0.1
        high.body = rig.bow(-0.1)
        high.neck = Neck(aim: -0.1 + 0.3 * c, bend: 0, turn: p.neck.turn * 0.5, reach: 1.24 + 0.12 * c)
        // 더 젖히면 빨간 부리 끝이 눈을 가린다.
        high.head = V3(-0.5 + 0.06 * c, p.head.y * 0.5 - 0.9 * act.aside, 0)
        high.jaw = 0.72 * c
        high.tail = V3(0.12 + 0.26 * c, 0.4 * glad * sin(x * 30) * (1 - c) * way, 0.2 + 0.3 * c)
        high.puff = 1 + 0.03 * c
        high.wingL.open += 0.1 + 0.07 * c
        high.wingR.open += 0.1 + 0.07 * c
        return Self.mix(Self.mix(p, high, up), low, dip)
    }

    // 새우 과자 낚아채기: 봉지에서 튀어 오른 과자를 올려다보다가 날개를 펴고 뛰어올라 공중에서 덥석 문다.
    // 날개를 편 채 사뿐히 내려앉아 고개를 뒤로 젖혀 통째로 넘긴다. 두 번 되풀이한다. 과자가 날아오는 길은 장면이 부리 끝에 맞춰 그린다(PetSceneController.holdMorsel).
    private func snatching(_ x: Float, _ p: Pose, _ way: Float) -> Pose {
        let t = Self.bite(x).at, up = rig.leap * Self.vault(t), air = Self.smooth(up / (0.6 * rig.leap))
        let coil = Self.smooth(t / 0.18) * (1 - Self.smooth((t - 0.22) / 0.1)), land = Self.pulse(t, 0.94, 0.32)
        var q = p
        q.tilt = V3(Self.path(t, [(0, 0), (0.2, 0.1), (0.44, -0.36), (0.68, -0.2), (0.98, 0.05), (1.2, -0.06), (1.6, 0)]), 0, 0)
        q.body = rig.bow(q.tilt.x)
        q.body.y += up - rig.hip.y * (0.26 * coil + 0.2 * land)
        q.leap = up
        // 뜬 발은 뒤로 늘어뜨린다. 발끝을 내린 만큼 발목을 들어 바닥을 뚫지 않게 한다.
        let toe = 0.6 * air
        for left in [true, false] {
            let foot = V3(0, up + 0.7 * rig.toe * sin(toe), (-1.15 + 0.25 * (left ? way : -way)) * air)
            if left { q.footL += foot; q.toeL.x += toe } else { q.footR += foot; q.toeR.x += toe }
        }
        // 고개는 과자를 올려다보다가 물면서 탁 당기고, 내려앉은 뒤에 뒤로 젖힌다.
        q.neck = Neck(aim: Self.path(t, [(0, 0.04), (0.2, 0.1), (0.54, 0.34), (0.72, 0.12), (1, 0.05), (1.14, -0.08), (1.6, 0.04)]), bend: 0, turn: 0,
                      reach: Self.path(t, [(0, 1), (0.2, 0.8), (0.54, 1.4), (0.72, 1.1), (0.98, 0.92), (1.14, 1.22), (1.3, 1.1), (1.6, 1)]))
        q.head = V3(Self.path(t, [(0, 0), (0.16, -0.36), (0.5, -0.56), (0.6, -0.4), (0.68, -0.08), (0.98, -0.05), (1.14, -0.66), (1.32, -0.58), (1.6, 0)]), 0, 0)
        q.jaw = Self.path(t, [(0.24, 0), (0.46, 0.8), (0.55, 0.8), (Self.snap, 0)]) + 0.26 * Self.pulse(t, 1.08, 0.24)
        // 날개를 치켜들었다가 힘껏 내려치며 뜨고, 바람을 안은 채 내려앉아 접는다.
        q.wingL = Wing(open: Self.path(t, [(0.04, 0), (0.2, 1), (1, 1), (1.24, 0)]),
                       flap: Self.path(t, [(0.04, 0), (0.24, 1.1), (0.44, -0.5), (0.66, 0.5), (0.94, 0.62), (1.24, 0)]),
                       bend: Self.path(t, [(0.04, 0), (0.24, -0.3), (0.34, 0.34), (0.48, 0.05), (0.7, -0.55), (0.96, -0.5), (1.2, 0)]),
                       fold: Self.path(t, [(0.04, 0.4), (0.24, 0.3), (0.38, 0), (0.7, 0.3), (1, 0.4), (1.24, 0.4)]),
                       twist: Self.path(t, [(0.04, 0), (0.24, 0.3), (0.5, 0.1), (0.8, 0.45), (1.2, 0)]))
        q.wingR = q.wingL
        q.tail = V3(-0.12 * air, 0.35 * sin(x * 26) * Self.pulse(t, 1.05, 0.5) * way, air + 0.2)
        return q
    }

    // 받아먹기 한 번(0이나 1)과 그 안에서 지난 시간.
    private static func bite(_ x: Float) -> (count: Int, at: Float) {
        let one = Float(lengths["snatch"]! / 2), count = min(1, floor(x / one))
        return (Int(count), x - one * count)
    }

    // 뛰어오른 높이(0에서 1). 힘껏 튀어 올라 부리를 닫는 순간(snap) 꼭대기에 닿고, 편 날개로 바람을 안고 사뿐히 내려온다.
    private static func vault(_ t: Float) -> Float {
        guard t > 0.26, t < 0.98 else { return 0 }
        return t < snap ? sin((t - 0.26) / (snap - 0.26) * .pi / 2) : (1 + cos((t - snap) / (0.98 - snap) * .pi)) / 2
    }

    // 간식 두 입: 부리로 집어 고개를 들고, 뒤로 젖혀 꿀꺽 삼킨다. 새는 씹지 못해 통째로 넘긴다.
    // 접시에 담긴 음식은 접시 위까지만 숙인다. 한 입 먹으면 음식이 접시째 0.6배로 줄어든다(gullEats).
    private func munching(_ x: Float, _ p: Pose, _ way: Float, _ act: Act) -> Pose {
        let one = Float(Self.lengths["munch"]! / 2), t = x - one * floor(min(x, one * 1.99) / one)
        let low = rig.bowed(to: rig.ground + act.floor + act.dish * (x < one ? 1 : 0.6))
        let down = Self.smooth(t / 0.32) * (1 - Self.smooth((t - 0.6) / 0.4)), toss = Self.smooth((t - 0.76) / 0.28) * (1 - Self.smooth((t - 1.14) / 0.26))
        let nib = sin(t * 27) * Self.window(t - 0.26, 0.4, rise: 0.08, fall: 0.1)
        var up = p
        up.tilt.x = -0.08
        up.body = rig.bow(-0.08)
        up.neck = Neck(aim: -0.08, bend: 0, turn: 0, reach: 1.2)
        up.head = V3(-0.62, 0, 0)
        var q = Self.mix(p, low, down)
        q = Self.mix(q, up, toss)
        q.footL = p.footL
        q.footR = p.footR
        q.head += V3(0.05 * nib, 0.07 * nib * way, 0)
        // 집을 때와 넘길 때 부리를 벌린다.
        q.jaw = 0.34 * max(0, nib) + 0.3 * Self.pulse(t, 0.94, 0.22) + 0.24 * Self.pulse(t, 0.12, 0.2)
        q.neck.reach -= 0.12 * Self.pulse(t, 1.1, 0.22)
        q.tail = V3(0.1, 0.35 * sin(x * 26) * toss * way, 0.2)
        return q
    }

    // 물 세 모금: 모든 종족처럼 고개를 세 번 숙인다. 부리로 뜰 때마다 몸을 반쯤 일으키고 고개를 젖혀 흘려 넘기고, 마지막에는 다 일어서서 삼킨다.
    private func sipping(_ x: Float, _ p: Pose, _ act: Act) -> Pose {
        let one = Float(Self.gulp), index = min(2, floor(x / one)), t = x - one * index
        let down = Self.smooth(t / 0.3) * (1 - Self.smooth((t - 0.42) / 0.3)), low = rig.bowed(to: rig.water + act.floor)
        var half = Self.mix(p, low, 0.5), up = p
        half.head = V3(-0.3, 0, 0)
        up.neck = Neck(aim: -0.04, bend: 0, turn: 0, reach: 1.14)
        up.head = V3(-0.56, 0, 0)
        // 모금 사이에는 반쯤 든 자세(half)로, 마지막 모금 뒤에는 고개를 젖힌 자세(up)로 간다.
        var q = Self.mix(p, half, Self.smooth(x / 0.3) * (1 - Self.smooth((x - 2 * one - 0.42) / 0.3)))
        q = Self.mix(q, low, down)
        if index == 2 { q = Self.mix(q, up, Self.smooth((t - 0.5) / 0.28) * (1 - Self.smooth((t - 0.92) / 0.26))) }
        q.footL = p.footL
        q.footR = p.footR
        q.jaw = 0.16 * Self.pulse(t, 0.22, 0.3) + 0.12 * Self.pulse(t, index == 2 ? 0.72 : 0.54, 0.26)
        return q
    }

    // 부리에 문 간식 조각의 크기(0이면 없음). 고개를 들기 시작해서 넘기는 순간까지 보인다. 튀어 오른 과자는 봉지에서 나올 때부터 보인다.
    static func morsel(_ act: Act?) -> Float {
        guard let act else { return 0 }
        if act.name == "snatch" {
            let t = bite(act.clock).at
            return smooth((t - pop) / 0.06) * (1 - smooth((t - gone + 0.1) / 0.1))
        }
        guard act.name == "munch" else { return 0 }
        let one = Float(lengths["munch"]! / 2), t = act.clock - one * floor(min(act.clock, one * 1.99) / one)
        return smooth((t - lift) / 0.1) * (1 - smooth((t - 1.06) / 0.1))
    }

    // 튀어 오른 과자가 부리까지 날아온 정도(0에서 1). 부리에 물려 있으면 1이다.
    static func tossed(_ act: Act?) -> Float {
        guard let act, act.name == "snatch" else { return 1 }
        return min(1, max(0, (bite(act.clock).at - pop) / (snap - pop)))
    }

    // MARK: 맥북 앞
    // 몸을 숙여 부리로 자판을 콕콕 쫀다. 쪼지 않을 때는 몸을 세우고 화면을 본다.
    private mutating func atWork(_ p: Pose, _ cue: Cue, dt: Float) -> Pose {
        let work = cue.work ?? working, spot = cue.desk ?? desk?.spot ?? SIMD2(1, rig.desk(1))
        if desk?.spot != spot { desk = reaching(spot) }
        guard let desk else { return p }
        if work != working {
            workBlend = (workPose, 1)
            working = work
        }
        var q = desk.hover
        switch work {
        case .typing:
            // 세 번 쪼고 목을 들어 화면을 보며 갸웃한다.
            let turn = beat(2.1), x = turn.at * 2.1, side: Float = turn.count % 2 == 0 ? 1 : -1
            let down = Self.pulse(x, 0, 0.36) + Self.pulse(x, 0.36, 0.36) + Self.pulse(x, 0.72, 0.36)
            let look = Self.smooth((x - 1.1) / 0.22) * (1 - Self.smooth((x - 1.86) / 0.22))
            q = Self.mix(Self.mix(q, desk.press, down), desk.watch, look)
            q.head.z = 0.17 * side * look * tilting
            q.jaw = 0.12 * down
        case .fast:
            // 쉬지 않고 쪼며 꼬리를 바삐 흔들고 날개를 들썩인다.
            let down = Self.pulse(beat(1 / 3.6).at, 0, 1)
            q = Self.mix(q, desk.press, down)
            q.head.z = 0.05 * rock(2.3) * tilting
            q.tail = V3(0.25, 0.5 * rock(24) * tilting, 0.3)
            q.wingL.open = 0.1 + 0.08 * down
            q.wingR.open = q.wingL.open
        case .thinking:
            // 몸을 세우고 고개를 이쪽저쪽 갸웃하며 화면을 내려다본다.
            let tilt = max(-1, min(1, rock(1.1) * 5)) * tilting
            q = desk.watch
            q.head += V3(0, 0.1 * tilt, 0.24 * tilt)
            q.lean = -0.05 * tilt
        }
        if let blend = workBlend {
            q = Self.mix(q, blend.from, Self.smooth(blend.left))
            workBlend = blend.left - dt / 0.25 > 0 ? (blend.from, blend.left - dt / 0.25) : nil
        }
        workPose = q
        return q
    }

    // 자판의 자리(높이, 앞)에 맞춘 세 자세: 자판을 쪼는 자세(press), 다음에 쫄 곳 위로 부리를 든 자세(hover), 몸을 세워 화면을 보는 자세(watch).
    private func reaching(_ spot: SIMD2<Float>) -> (spot: SIMD2<Float>, press: Pose, hover: Pose, watch: Pose) {
        func pose(_ tilt: Float, _ head: Float, _ tip: V3) -> Pose {
            var q = Pose()
            q.tilt.x = tilt
            q.body = rig.bow(tilt)
            q.head.x = head
            q.neck = rig.neck(bill: tip, head: q.head, body: q.body, tilt: q.tilt)
            q.tail.x = -0.1
            return q
        }
        return (spot, pose(0.44, 0.62, V3(0, spot.x + 1.1, spot.y)), pose(0.32, 0.42, V3(0, spot.x + 4.2 * rig.size, spot.y - 0.9 * rig.size)),
                pose(0.1, 0.3, Self.bill(Pose(), on: rig) + V3(0, -2.2, 1.4) * rig.size))
    }

    // MARK: 날갯짓
    // 발이 바닥에 있으면 달리거나 딛고 서고, 떨어지면 몸 가운데를 축으로 기울인다. 앞으로 날 때는 고개를 앞으로 내밀고 다리를 뒤로 모은다.
    private mutating func flapping(_ p: Pose, _ air: Air, dt: Float) -> Pose {
        let up = air.up, swing = sin(air.phase), rising = cos(air.phase)
        var q = Pose()
        q.tilt = V3(air.pitch, 0, air.roll)
        // 날개를 내려치면 몸이 조금 솟는다.
        let ground = rig.bow(air.pitch), middle = Self.pivot(air.pitch, V3(0, rig.shoulder.y * 0.8, 0))
        q.body = ground + (middle - ground) * up
        q.body.y -= air.crouch * rig.hip.y * 0.34 * (1 - up) + sin(air.phase - 0.6) * air.beat * 0.6 * up
        q.neck = Neck(aim: Self.mix(0.04 - air.pitch * 0.25, 1.05, air.neck) + 0.12 * air.call * (1 - air.neck), bend: Self.mix(0.06, 0.03, air.neck),
                      turn: air.look.y * 0.4, reach: 1 + 0.08 * air.neck + 0.12 * air.call)
        q.head = air.look + V3(-0.2 * air.call, 0, 0)
        q.jaw = 0.66 * air.call
        // 제자리에서 퍼덕일 때는 발끝으로 서서 날개를 내려칠 때마다 몸이 들썩인다.
        let tip = air.beat * (1 - up) * (1 - air.run), heel = 0.34 * tip * (0.7 - 0.3 * sin(air.phase - 0.6)), rise = rig.toe * sin(heel)
        if tip > 0 {
            q.body.y += rise
            q.footL.y = rise
            q.footR.y = rise
            q.toeL.x = heel
            q.toeR.x = heel
        }
        // 달리기: 걸음보다 크고 빠르게 발을 놀린다.
        if air.run > 0.01, up < 1 {
            stride += dt * 2 * .pi * 2.7
            let u = stride / (2 * .pi), left = Self.tread(u, duty: 0.4), right = Self.tread(u + 0.5, duty: 0.4), far = rig.hip.y * 0.66, r = air.run * (1 - up)
            for (step, side) in [(left, Float(-1)), (right, 1)] {
                let foot = V3(0, step.up * rig.hip.y * 0.3 + rig.toe * sin(max(0, step.toe)), step.z * far) * r, toe = SIMD2(step.toe, 0) * r
                if side < 0 { q.footL += foot; q.toeL += toe } else { q.footR += foot; q.toeR += toe }
            }
            let on = cos(2 * .pi * (u - 0.2))
            q.tilt.z += 0.07 * on * r
            q.lean -= 0.05 * on * r
        }
        // 떠 있는 동안의 다리: 엉덩이에서 legs만큼 뒤로 뻗는다(음수면 앞으로). 발끝도 같이 뒤를 향한다.
        if up > 0 {
            let body = Self.turn(q.tilt), long = rig.hip.y - rig.ankle.y
            for side in [-1, 1] as [Float] {
                let swim = air.kick * sin(air.paddle + paddle + (side < 0 ? 0 : .pi)), angle = air.legs + swim
                let hip = q.body + body.act(rig.hip * V3(side, 1, 1))
                let ankle = hip + Self.spin(angle, Axis.x).act(V3(side * 0.25, -long * 0.92, 0))
                let foot = ankle - rig.ankle * V3(side, 1, 1), toe = SIMD2(angle > 0 ? angle * 1.7 : angle * 0.7, 0)
                if side < 0 {
                    q.footL += (foot - q.footL) * up
                    q.toeL += (toe - q.toeL) * up
                } else {
                    q.footR += (foot - q.footR) * up
                    q.toeR += (toe - q.toeR) * up
                }
            }
        }
        // 날개 끝은 어깨보다 늦게 따라온다. 올릴 때는 손목을 뒤로 접으며 끝이 처지고, 내려칠 때는 활짝 펴져 위로 휜다.
        // 바람을 탈 때(arch)는 팔을 들어 앞으로 내밀고 손목 밖을 내려 뒤로 젖힌다. 앞에서 보면 활이나 납작한 M자처럼 휘어 갈매기로 보인다.
        let wing = Wing(open: air.open, flap: (air.flap + air.beat * swing + 0.32 * air.arch) * min(1, air.open / 0.3), bend: (-0.1 - 0.42 * rising) * air.beat - 0.62 * air.arch,
                        fold: 0.36 * max(0, rising) * air.beat + 0.3 * air.arch, twist: air.twist + 0.2 * rising * air.beat, sweep: 0.22 * air.arch)
        q.wingL = wing
        q.wingR = wing
        q.tail = V3(air.tail + 0.05 * swing * air.beat, 0, air.fan)
        return q
    }
}
