import AppKit
import SceneKit

// 키보드에 반응하기 책상 검사(EOLLA-355). 실행 방법은 docs/pet-development.md "그림 도구" 절의 검사와 같다. 창을 띄우지 않는다.
// 1. 앉은 몸 모두: 책상 자리와 높이, 눈 가림, 손이 닿는 거리, 든 손의 모양, 장식품 자리. 2. 치는 움직임. 3. 들기, 먹이, 성장, 잠, 끄기 도중에 책상과 팔이 남지 않는지.
// 4. 의자: 책상을 접으면 바닥으로 내려오는지, 모자와 하트가 창 위로 잘리지 않는지, 비가 바닥까지 내리는지. 5. 돌아앉는 중에 책상을 켜거나 접거나 기분이 바뀌어도 꼬리가 그대로인지. 6. 책상을 펴는 동안에도 창 안에 있는지.
@main
struct DeskCheck {
    static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        plans()
        motion()
        scenes()
        doze()
        seats()
        hats()
        tails()
        sides()
        opening()
        still()
        petted()
        print("Passed: desk plans, typing motion, desk scenes")
    }

    static var sitting: [String] {
        let url = Bundle.main.url(forResource: "pet-models", withExtension: "json")!
        let list = try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [[String: Any]]
        return list.compactMap { $0["id"] as? String }.filter { id in !id.hasPrefix("egg") && !["-walk", "-sleep", "-hold"].contains { id.hasSuffix($0) } }
    }

    static func plans() {
        precondition(sitting.count >= 70)
        for id in sitting {
            guard let model = PetSceneController.model(id) else { preconditionFailure(id) }
            let plan = PetDeskPlan(model: model)
            precondition(plan.left != nil && plan.right != nil, "\(id) 팔")
            precondition((plan.height == 0) == (model.stage == "baby"), "\(id) 아기만 상이 없음")
            // 책상 높이는 단계마다 같고, 모자란 만큼 의자에 올라앉는다(사용자 결정, 2026-12-26). 종잇장처럼 얇은 의자는 없다.
            if plan.height > 0 {
                precondition(abs(plan.height + plan.chair - (model.stage == "little" ? 4.2 : 5.68)) < 0.01, "\(id) 책상 높이 \(plan.height + plan.chair)")
                precondition(plan.chair == 0 || plan.chair > 1, "\(id) 의자 높이 \(plan.chair)")
                // 창 크기 100%에서 말풍선(34pt)이 의자에 앉은 머리에 닿지 않는다. 의자 없이 앉는 목도리도마뱀은 책상이 없을 때도 프릴 끝에 2pt쯤 닿는다.
                precondition(plan.chair == 0 || PetSceneController.headroom(modelID: id, seated: true) * 180 >= 34, "\(id) 말풍선 자리")
            }
            // 손끝이 닿는 곳까지의 거리가 늘릴 수 있는 팔 길이(1.3배)를 크게 넘지 않는다. 다리가 가장 짧은 웰시코기 꼬마(1.8배)는 자판 바로 위에서 친다.
            for limb in [plan.left!, plan.right!] {
                for spot in [limb.press, limb.hold] {
                    let ratio = simd_length(spot - plan.root(limb)) / (limb.length * limb.stretch / 1.3)
                    precondition(ratio < 1.85, "\(id) 팔이 닿지 않음 \(ratio)")
                }
            }
            // 화면 위 끝이 눈을 가리지 않는다. 화면 높이 = y cos - z sin(몸이 앞으로 기운 각도). 자판을 내려다볼 때 숙이는 만큼(아기와 꼬마는 더 숙인다) 고개를 돌려 잰다.
            let eyes = model.cells.filter { $0.part == "head" && $0.slot == "eye" }, neck = model.pivots["head"].map { SIMD3($0[0], $0[1], $0[2]) } ?? .zero
            let nod = simd_quatf(angle: model.stage == "grown" ? 0.15 : 0.21, axis: SIMD3(1, 0, 0))
            let eye = eyes.map { cell -> Float in
                let at = neck + nod.act(SIMD3(cell.p[0], cell.p[1] - cell.s[1] / 2, cell.p[2]) - neck)
                return (at.y + plan.raise) * cos(PetDeskPlan.tilt) - at.z * sin(PetDeskPlan.tilt)
            }.min()!
            let top = (plan.floor + plan.height + 3.6 * plan.scale) * cos(PetDeskPlan.tilt) - (plan.origin.z + plan.inset + 5 * plan.scale) * sin(PetDeskPlan.tilt)
            precondition(top < eye, "\(id) 노트북이 눈을 가림 \(top) \(eye)")
            // 바탕화면 창(220x180) 밖으로 나가지 않는다.
            let half = Float(PetSceneController.viewScale(id)) * 220 / 180
            precondition(plan.width / 2 + plan.room + abs(plan.origin.x) + plan.origin.z * 0.3 < half, "\(id) 창 밖")
            hands(id, model, plan)
        }
        // 몸통 아이템이 앞으로 나오면 책상도 밀린다.
        let cat = PetSceneController.model("cat-grown-cheese")!
        let bare = PetDeskPlan(model: cat), dressed = PetDeskPlan(model: cat, front: 9)
        precondition(dressed.origin.z > bare.origin.z)
    }

    // 든 손의 모양과, 손이 뚜껑이나 장식품 자리에 닿지 않는지.
    static func hands(_ id: String, _ model: VoxelModel, _ plan: PetDeskPlan) {
        let desk = PetDesk(plan: plan), right = plan.width / 2 + plan.room
        // 상 오른쪽 앞 모서리에서 0.4칸 들어온 너비 3칸, 높이 4칸 자리(사용자 결정, 2026-12-25). 점은 모델 좌표다.
        func onOrnament(_ point: SIMD3<Float>) -> Bool {
            let at = desk.node.simdConvertPosition(point, from: nil)
            return at.x > right - 3.4 && at.z > plan.depth - 3.4 && at.y > plan.height - 0.3 && at.y < plan.height + 4
        }
        // 뚜껑이 열리며 지나가는 곳. 발톱이 긴 어른 도마뱀이 0.1칸 스치는 것은 보이지 않아 그만큼 봐준다.
        func inLid(_ point: SIMD3<Float>) -> Bool {
            let at = desk.laptop.simdConvertPosition(point, from: nil)
            return abs(at.x) < PetDesk.laptopWidth / 2 && at.y > 0.45 && at.z < 3.9 && simd_length(SIMD2(at.z - 3.8, at.y - 0.45)) < 3.7 * plan.lid - 0.12
        }
        precondition((plan.room > 0) == (plan.height > 0), "\(id) 책상에 장식품 자리가 없음")
        // 노트북은 크게(어른은 머리보다 넓거나 14칸), 그 옆은 장식품(3칸)을 놓아도 양옆이 비게 둔다(사용자 요청, 2026-12-26).
        // 납작한 거북과 하프물범도 같은 단계의 고양이만 하게 둔다. 혼자 작아 보인 적이 있다(사용자 결정, 2026-12-28).
        let laptop = PetDesk.laptopWidth * plan.scale
        precondition(laptop > (model.stage == "baby" ? 8.4 : id.hasPrefix("turtle-") || id.hasSuffix("harp") ? (model.stage == "grown" ? 13.3 : 9.9) : model.stage == "grown" ? 10.7 : 8.1), "\(id) 노트북이 작음 \(laptop)")
        if plan.height > 0 {
            let half = PetDesk.laptopWidth / 2, k = plan.scale
            func spots(_ left: Float, _ right: Float, _ back: Float, _ front: Float) -> [SIMD3<Float>] {
                [(left, back), (left, front), (right, back), (right, front)].map { desk.node.simdConvertPosition(desk.laptop.simdConvertPosition(SIMD3($0.0, 0, $0.1), to: nil), from: nil) }
            }
            let free = right - spots(-half, half, 0, PetDesk.laptopDepth).map(\.x).max()!
            precondition(free > (model.stage == "grown" ? 8 : 5.5), "\(id) 노트북 옆 빈자리가 좁음 \(free)")
            // 매트가 상 밖으로 나가지 않는다. 여백에 노트북 배율이 곱해져 모서리로 삐져나온 적이 있다(2026-12-26).
            for at in spots(-half - 0.6 / k, half + 1.3 / k, -0.3 / k, PetDesk.laptopDepth + 1 / k) {
                precondition(at.x > -plan.width / 2 && at.x < right && at.z > 0 && at.z < plan.depth, "\(id) 매트가 상 밖으로 나감 \(at)")
            }
            let top = 0.45 + 3.7 * plan.lid * cos(Float(PetDesk.open)), back = 4.3 + 3.7 * plan.lid * sin(Float(PetDesk.open))
            for x in stride(from: -PetDesk.laptopWidth / 2, through: PetDesk.laptopWidth / 2, by: 0.2) {
                for (y, z) in [(Float(0.3), Float(0)), (0.3, 2), (0.3, 3.9), (top, back)] {
                    precondition(!onOrnament(desk.laptop.simdConvertPosition(SIMD3(x, y, z), to: nil)), "\(id) 노트북이 장식품 자리에 닿음")
                }
            }
        }
        arms(id, model, plan, desk)
        for (part, limb) in [("armL", plan.left!), ("armR", plan.right!)] {
            let cells = model.cells.filter { $0.part == part }
            precondition(!plan.corners(limb, at: limb.ready, cells: cells).contains(where: inLid), "\(id) \(part) 여는 뚜껑과 손이 겹침")
            // 든 팔은 뚜껑 위로 보이고, 앞발은 뚜껑 위로 높이 올라오지 않는다(사용자 의견, 2026-12-26).
            if plan.soft || limb.palm != nil {
                func seen(_ at: SIMD3<Float>) -> Float { at.y * cos(PetDeskPlan.tilt) - at.z * sin(PetDeskPlan.tilt) }
                let lid = 3.7 * plan.lid, x = desk.laptop.simdConvertPosition(limb.hover, from: nil).x
                let edge = seen(desk.laptop.simdConvertPosition(SIMD3(x, 0.45 + lid * cos(Float(PetDesk.open)), 3.8 + lid * sin(Float(PetDesk.open))), to: nil))
                let top = plan.corners(limb, at: limb.hover, cells: cells.filter(plan.isPaw)).map(seen).max()!, arm = plan.corners(limb, at: limb.hover, cells: cells).map(seen).max()!
                precondition(arm > edge + 0.4, "\(id) \(part) 든 팔이 뚜껑에 가려짐 \(arm - edge)")
                precondition(top < edge + 1, "\(id) \(part) 손을 너무 높이 듦 \(top - edge)")
            }
            for part in [Float(0), 0.5, 1, 1.25] where plan.height > 0 {
                let at = simd_mix(limb.press, limb.hover, SIMD3(repeating: part))
                precondition(!plan.corners(limb, at: at, cells: cells).contains(where: onOrnament), "\(id) 치는 손이 장식품 자리에 닿음 \(part)")
            }
            for side: Float in [-1, 1] {
                // 보는 사람 쪽 방향. 책상 앞에서는 옆으로 도는 각도가 평소의 0.6배다(PetSceneController.workTurn).
                let view = (simd_quatf(angle: side * Float(model.yaw) * 0.6, axis: SIMD3(0, 1, 0)) * simd_quatf(angle: PetDeskPlan.tilt, axis: SIMD3(1, 0, 0))).inverse.act(SIMD3(0, 0, 1))
                let way = limb.hover - plan.root(limb), shown = simd_length(way - simd_dot(way, view) * view) / simd_length(way)
                // 든 팔이 보는 사람을 똑바로 향하면 토막처럼 짧아 보이고, 지느러미는 어두운 밑면이 보인다(2026-12-25). 육지거북은 짧고 굵은 앞발을 그대로 드므로 재지 않는다.
                if plan.soft || limb.palm != nil { precondition(shown > 0.25, "\(id) \(part) 든 팔이 짧아 보임 \(shown)") }
                if plan.paw == nil { precondition(simd_dot(PetDeskMotion.aim(limb, at: limb.hover, girth: plan.girth).turn.act(SIMD3(0, -1, 0)), view) < 0.35, "\(id) \(part) 지느러미 밑면이 보임") }
            }
        }
    }

    // 고양이, 강아지, 도마뱀은 두 팔을 어깨너비쯤에서 나란히 뻗고 손을 노트북 안에 둔다. 팔이 양옆으로 벌어져 보이던 적이 있다(사용자 의견, 2026-12-25).
    static func arms(_ id: String, _ model: VoxelModel, _ plan: PetDeskPlan, _ desk: PetDesk) {
        guard let left = plan.left, let right = plan.right, plan.soft || left.palm != nil else { return }
        // 보는 사람에게 보이는 방향(x 오른쪽, y 위)
        let view = simd_quatf(angle: Float(model.yaw) * 0.6, axis: SIMD3(0, 1, 0)) * simd_quatf(angle: PetDeskPlan.tilt, axis: SIMD3(1, 0, 0))
        let shoulders = view.act(plan.root(right) - plan.root(left)).x
        for (a, b) in [(left.press, right.press), (left.hover, right.hover)] {
            let hands = view.act(b - a).x / shoulders
            precondition(hands > 0.85 && hands < 1.05, "\(id) 두 손 사이가 어깨너비의 \(hands)배")
        }
        let lean = [left, right].map { limb -> Float in
            let edge = view.act(PetDeskMotion.aim(limb, at: limb.press, girth: plan.girth).turn.act(SIMD3(0, -1, 0)))
            return atan2(edge.x, -edge.y) * 180 / .pi
        }
        precondition(abs(lean[0] - lean[1]) < 12, "\(id) 두 팔이 나란하지 않음 \(lean)")
        guard plan.soft else { return }
        for (part, limb) in [("armL", left), ("armR", right)] {
            for corner in plan.corners(limb, at: limb.press, cells: model.cells.filter { $0.part == part && plan.isPaw($0) }) {
                let at = desk.laptop.simdConvertPosition(corner, from: nil)
                precondition(abs(at.x) < PetDesk.laptopWidth / 2 + 0.05 && at.z < PetDesk.laptopDepth, "\(id) \(part) 손이 노트북 밖 \(at)")
            }
        }
    }

    static func motion() {
        var adult = PetDeskMotion(plan: PetDeskPlan(model: PetSceneController.model("cat-grown-cheese")!))
        // 손으로 친 것은 1초에 15번까지 친다.
        var hits = 0
        for frame in 0..<60 where adult.strike(at: 101 + Double(frame) / 60) { hits += 1 }
        precondition((14...16).contains(hits), "빨리 치기 한도 \(hits)")
        precondition(adult.isActive(at: 102.5) && !adult.isActive(at: 104), "멈추면 덜 그림")
        precondition(!adult.isGazing(at: 109) && adult.isGazing(at: 110.5) && !adult.isGazing(at: 112), "손을 내려놓는 동안만 다시 그림")
        // 손의 높이. 자판에 닿으면 0, 다 들면 1이다.
        func high(_ motion: PetDeskMotion, _ hand: Int) -> Float { [motion.plan.left, motion.plan.right][hand].map { (motion.hands[hand].y - $0.press.y) / ($0.hover.y - $0.press.y) } ?? 0 }
        // 멈추면 두 손을 자판 바로 위에 띄워 두었다가, 8초 넘게 쉬면 제자리에 내려놓는다(2026-12-26).
        for frame in 0..<300 { _ = adult.step(104 + Double(frame) / 60, dt: 1.0 / 60, dozing: false, calm: false) }
        precondition([0, 1].allSatisfy { abs(high(adult, $0) - PetDeskMotion.hoverHeight) < 0.02 }, "띄워 둔 손 \(high(adult, 0)) \(high(adult, 1))")
        for frame in 300..<600 { _ = adult.step(104 + Double(frame) / 60, dt: 1.0 / 60, dozing: false, calm: false) }
        let rest = adult.step(114, dt: 1.0 / 60, dozing: false, calm: false), still = PetDeskMotion.still(adult.plan)
        precondition(simd_distance(rest.left.scale, still.left.scale) < 0.01 && abs(simd_dot(rest.left.turn, still.left.turn)) > 0.9999, "멈춘 손")
        // 아무리 빨리 쳐도 두 손이 번갈아 크게 오르내린다. 누르는 시간이 치는 간격보다 길어 손이 내내 눌려 있던 적이 있다(2026-12-23).
        for id in ["cat-grown-cheese", "grown-gecko", "seal-grown-spotted", "turtle-grown-hawksbill", "cat-baby-cheese"] {
            var fast = PetDeskMotion(plan: PetDeskPlan(model: PetSceneController.model(id)!)), left: [SIMD3<Float>] = [], right: [SIMD3<Float>] = []
            for frame in 0..<120 {
                let now = 200 + Double(frame) / 60
                _ = fast.strike(at: now)
                let pose = fast.step(now, dt: 1.0 / 60, dozing: false, calm: false)
                if frame > 30 {
                    left.append(pose.left.turn.act(fast.plan.left!.tip * pose.left.scale))
                    right.append(pose.right.turn.act(fast.plan.right!.tip * pose.right.scale))
                }
            }
            for hand in [left, right] {
                let swing = hand.map(\.y).max()! - hand.map(\.y).min()!
                if CommandLine.arguments.contains("-v") { print(id, "빨리 칠 때 손이 오르내린 거리", swing) }
                precondition(swing > 0.8, "\(id) 빨리 칠 때 손이 안 움직임 \(swing)")
            }
        }
        // 꼬마와 어른은 빨리 쳐도 고개를 글자마다 흔들지 않고 몸통만 천천히 좌우로 옮긴다. 고개가 1초에 3.4번 흔들려 떠는 것처럼 보였다(2026-12-26).
        for id in ["cat-grown-cheese", "grown-gecko", "seal-grown-spotted", "turtle-grown-hawksbill", "cat-little-cheese"] {
            var fast = PetDeskMotion(plan: PetDeskPlan(model: PetSceneController.model(id)!)), head: [CGFloat] = [], body: [CGFloat] = []
            for frame in 0..<900 {
                let now = 250 + Double(frame) / 60
                if frame % 6 == 0 { _ = fast.strike(at: now) }
                let pose = fast.step(now, dt: 1.0 / 60, dozing: false, calm: false)
                if frame > 60 { head.append(pose.head.z + pose.lean.z); body.append(pose.lean.z) }
            }
            let nod = head.max()! - head.min()!, sway = body.max()! - body.min()!
            if CommandLine.arguments.contains("-v") { print(id, "빨리 칠 때 기운 정도: 고개", nod, "몸통", sway) }
            precondition(nod < 0.03 && sway > 0.05, "\(id) 빨리 칠 때 고개 \(nod) 몸통 \(sway)")
        }
        // 누른 손과 쉬는 손이 자판에서 뜨지 않는다. 도마뱀은 1.7칸 떠서 허공을 쳤다(사용자 의견, 2026-12-24).
        for id in sitting {
            guard let model = PetSceneController.model(id) else { continue }
            let plan = PetDeskPlan(model: model)
            for (part, limb) in [("armL", plan.left), ("armR", plan.right)] {
                guard let limb else { continue }
                let cells = model.cells.filter { $0.part == part }
                // 곧게 뻗은 팔은 손목에서 꺾어 든 손의 손바닥이 정면을 보지 않는다(사용자 의견, 2026-12-24). 도마뱀은 자판에 얹은 방향 그대로 든다.
                if let paw = plan.paw {
                    let raised = PetDeskMotion.aim(limb, at: limb.hover, girth: plan.girth, bend: Float(PetDeskMotion.droop)).paw
                    precondition(limb.palm == nil ? raised.act(SIMD3(0, -1, 0)).z < 0.05 : raised == limb.palm!, "\(id) \(part) 손바닥이 앞을 봄")
                    precondition(paw.depth > 0.5)
                }
                precondition((plan.paw == nil) == (id.hasPrefix("seal-") || id.hasSuffix("hawksbill") || id.hasSuffix("coral")), "\(id) 손목")
                precondition(plan.soft == (id.hasPrefix("cat-") || id.hasPrefix("dog-")), "\(id) 둥근 앞발")
                let press = plan.gap(limb, at: limb.press, cells: cells), hold = plan.gap(limb, at: limb.hold, cells: cells)
                precondition(press < 0.3 && hold < 0.4, "\(id) \(part) 손이 자판에서 뜸 \(press) \(hold)")
            }
        }
        // 키 하나에 손 하나. 1초 1타부터 11타까지 빠지지 않고, 띄엄띄엄 칠 때는 친 손이 다른 손보다 크게 움직인다(사용자 요청, 2026-12-23).
        for id in ["cat-grown-cheese", "grown-gecko", "turtle-grown-hawksbill", "seal-grown-spotted"] {
            for rate in [1.0, 4, 8, 11] {
                var motion = PetDeskMotion(plan: PetDeskPlan(model: PetSceneController.model(id)!)), keys = PetDeskKeys()
                var sent = 0, struck = 0, own: Float = 0, other: Float = 0, before = motion.hands
                for frame in 0..<620 {
                    let now = 300 + Double(frame) / 60, due = min(Int(rate * 10), Int(Double(frame) / 60 * rate))
                    if keys.tick(due - sent, at: now), motion.strike(at: now) { keys.pending -= 1; struck += 1 }
                    sent = due
                    _ = motion.step(now, dt: 1.0 / 60, dozing: false, calm: false)
                    own += abs(motion.hands[motion.hand].y - before[motion.hand].y)
                    other += abs(motion.hands[1 - motion.hand].y - before[1 - motion.hand].y)
                    before = motion.hands
                }
                precondition(struck == sent, "\(id) 1초 \(rate)타: 키 \(sent) 손 \(struck)")
                if rate == 1 { precondition(own > other * 3, "\(id) 친 손이 덜 움직임 \(own) \(other)") }
            }
        }
        // 누른 순간 바로 친다. 먼저 들었다 치던 때는 0.13초 뒤에 닿아 느리게 느껴졌다(사용자 의견, 2026-12-24).
        // 쉬었다 쳐도 내려칠 자리가 있어야 한다. 손이 자판에 놓여 있으면 누르는 순간 먼저 올라갔다(2026-12-26).
        for id in ["cat-grown-cheese", "grown-gecko", "turtle-grown-hawksbill", "seal-grown-spotted", "cat-little-cheese", "cat-baby-cheese"] {
            for gap in [3.0, 1, 0.5, 0.25] {
                let plan = PetDeskPlan(model: PetSceneController.model(id)!)
                var motion = PetDeskMotion(plan: plan), now = 500.0, struck = 500.0, late = 0.0, peak: Float = 0, room: Float = 1
                // 이어 칠 때 두 손이 자리를 바꾸는 몸은 친 손을 눌러 두고 다음에 칠 손을 든다.
                let trades = gap < 0.7 && plan.manner != .poke && !plan.both
                for frame in 0..<Int(gap * 60 * 6) {
                    now += 1.0 / 60
                    if frame % Int(gap * 60) == 0 {
                        precondition(motion.strike(at: now)); struck = now
                        if frame > 0 { room = min(room, high(motion, motion.hand)) }
                    }
                    _ = motion.step(now, dt: 1.0 / 60, dozing: false, calm: false)
                    let up = high(motion, motion.hand)
                    if now < motion.downUntil, up > 0.15 { late = max(late, now - struck + 1.0 / 60) }
                    if frame > Int(gap * 60) { peak = max(peak, trades ? high(motion, 1 - motion.hand) : up) }
                }
                precondition(late < 0.018, "\(id) \(gap)초마다 칠 때 늦게 닿음 \(late)")
                precondition(room > 0.35, "\(id) \(gap)초마다 칠 때 누르기 전 손 높이 \(room)")
                // 이어서 칠 때는 크게 튀고, 띄엄띄엄 칠 때는 띄워 두는 높이까지만 오른다.
                precondition(gap < 0.7 ? peak > 0.8 && peak < 1.3 : abs(peak - PetDeskMotion.hoverHeight) < 0.1, "\(id) \(gap)초마다 칠 때 튀는 높이 \(peak)")
            }
        }
        // 빨리 칠 때(1초 7.5타) 손이 움직이는 것은 누른 장면에 몰려 있다. 내내 고르게 움직이면 언제 눌렀는지 보이지 않는다(2026-12-26).
        for id in ["cat-grown-cheese", "grown-gecko", "turtle-grown-hawksbill", "seal-grown-spotted", "cat-little-cheese", "cat-baby-cheese"] {
            var motion = PetDeskMotion(plan: PetDeskPlan(model: PetSceneController.model(id)!)), moved = [Float](repeating: 0, count: 8)
            for frame in 0..<480 {
                let now = 600 + Double(frame) / 60, before = motion.hands
                if frame % 8 == 0 { precondition(motion.strike(at: now)) }
                _ = motion.step(now, dt: 1.0 / 60, dozing: false, calm: false)
                if frame >= 80 { moved[frame % 8] += simd_length(motion.hands[0] - before[0]) + simd_length(motion.hands[1] - before[1]) }
            }
            let rest = moved.dropFirst().reduce(0, +) / 7
            if CommandLine.arguments.contains("-v") { print(id, "누른 장면이 다른 장면보다", moved[0] / rest, "배 움직임") }
            precondition(moved[0] > rest * 2.5, "\(id) 누른 순간이 도드라지지 않음 \(moved[0] / rest)")
        }
        // 꾹 누른 키는 시스템 반복 박자로 알아보고 한 손으로 누르고 있는다. 떼면 풀리고, 손으로 빨리 친 것은 꾹 누름으로 보지 않는다.
        for (delay, interval) in [(0.5, 0.09), (0.25, 0.03), (0.375, 0.083)] {
            var keys = PetDeskKeys(), motion = PetDeskMotion(plan: adult.plan), sent = 0, switched = 0, heldFor = 0, hand = -1
            keys.delay = delay; keys.interval = interval
            for frame in 0..<240 {
                let now = 700 + Double(frame) / 60, age = min(2.5, Double(frame) / 60)
                let due = 1 + (age < delay ? 0 : 1 + Int((age - delay) / interval))
                if keys.tick(due - sent, at: now), motion.strike(at: now) { keys.pending -= 1 }
                sent = due
                if keys.held { motion.hold(at: now); heldFor += 1; if hand >= 0, hand != motion.hand { switched += 1 }; hand = motion.hand }
                _ = motion.step(now, dt: 1.0 / 60, dozing: false, calm: false)
            }
            precondition(heldFor > 60 && switched == 0 && !keys.held, "꾹 누름 \(delay) \(interval): \(heldFor) \(switched)")
        }
        for rate in [3.0, 6, 9, 11] {
            var keys = PetDeskKeys(), next = 800.0, wrong = 0
            keys.delay = 0.5; keys.interval = 0.09
            for frame in 0..<1800 {
                let now = 800 + Double(frame) / 60
                var count = 0
                while next <= now { count += 1; next += .random(in: 0.6...1.4) / rate }
                _ = keys.tick(count, at: now)
                if keys.held { wrong += 1 }
            }
            precondition(wrong < 18, "1초 \(rate)타를 꾹 누름으로 봄 \(wrong)")
        }
        // 뚜껑이 열리는 동안 누른 키는 버리지 않고, 다 열린 뒤에 친다.
        var opening = PetDeskMotion(plan: adult.plan), early = PetDeskKeys(), after = 0
        opening.open(at: 900)
        for frame in 0..<90 {
            let now = 900 + Double(frame) / 60
            if early.tick(frame == 3 || frame == 12 ? 1 : 0, at: now), opening.strike(at: now) {
                precondition(now >= 900 + PetDeskMotion.openFor, "뚜껑이 열리기 전에 침")
                early.pending -= 1
                after += 1
            }
            _ = opening.step(now, dt: 1.0 / 60, dozing: false, calm: false)
        }
        precondition(after == 2, "여는 동안 누른 키를 버림 \(after)")
        // 졸다 깨면 고개를 퍼뜩 들었다가 돌아온다.
        for frame in 0..<180 { _ = opening.step(910 + Double(frame) / 60, dt: 1.0 / 60, dozing: true, calm: false) }
        let woken = (0..<60).map { opening.step(913 + Double($0) / 60, dt: 1.0 / 60, dozing: false, calm: false).head.x }
        precondition(woken.min()! < 0 && woken.last! > 0, "깨는 고개 \(woken.min()!) \(woken.last!)")
        // 꼬마는 한 손으로 친다.
        var little = PetDeskMotion(plan: PetDeskPlan(model: PetSceneController.model("cat-little-cheese")!))
        _ = little.strike(at: 10); let hand = little.hand; _ = little.strike(at: 10.3)
        precondition(little.hand == hand)
    }

    static func find(_ name: String, in root: SCNNode) -> SCNNode? { root.childNode(withName: name, recursively: true) }

    static func scenes() {
        let meal = PetMeal(id: 1, food: "water", reaction: .normal, variant: 0, side: 1)
        // 상황마다 장면을 하나씩 두고 함께 돌린다. 치는 도중에 바꾼다. 가운데 값은 바꾼 뒤에도 책상이 있어야 하는지다.
        let cases: [(String, Bool, (PetSceneController, String) -> Void)] = [
            ("끄기", false, { c, m in c.update(modelID: m, color: color(m), mood: .idle, reduced: false) }),
            ("들기", false, { c, m in c.update(modelID: m, color: color(m), mood: .held, reduced: false) }),
            ("먹이", false, { c, m in c.update(modelID: m, color: color(m), mood: .idle, reduced: false, meal: meal) }),
            ("잠", false, { c, m in c.update(modelID: m, color: color(m), mood: .asleep, reduced: false) }),
            ("움직임 줄이기에서 끄기", false, { c, m in c.update(modelID: m, color: color(m), mood: .idle, reduced: true) }),
            ("성장", true, { c, _ in c.update(modelID: "cat-grown-cheese", color: color("cat-grown-cheese"), mood: .idle, reduced: false, work: .desk) }),
            ("펫 바꾸기", true, { c, _ in c.update(modelID: "seal-grown-spotted", color: color("seal-grown-spotted"), mood: .idle, reduced: false, work: .desk) }),
        ]
        var live: [(String, String, PetSceneController, SCNRenderer, (PetSceneController, String) -> Void, Bool)] = []
        for (name, stays, act) in cases {
            for model in ["cat-little-cheese", "turtle-grown-hawksbill", "grown-gecko"] {
                let c = PetSceneController(), start = CACurrentMediaTime()
                c.keyCounter = { UInt32((CACurrentMediaTime() - start) * 6) }
                c.update(modelID: model, color: color(model), mood: .idle, reduced: false, work: .desk)
                let r = SCNRenderer(device: nil, options: nil)
                r.scene = c.scene
                r.pointOfView = c.camera
                live.append((name, model, c, r, act, stays))
            }
        }
        run(1.6, live.map(\.3))
        for item in live { precondition(item.2.deskCount == 1, "\(item.0) \(item.1) 책상을 폄 \(item.2.deskCount)") }
        for item in live { item.4(item.2, item.1) }
        run(3, live.map(\.3))
        for item in live {
            precondition(item.2.deskCount == (item.5 ? 1 : 0), "\(item.0) \(item.1) 뒤 책상 수 \(item.2.deskCount)")
            if !item.5 { precondition(item.2.armsAreOwnSize, "\(item.0) \(item.1) 뒤 팔 길이나 머리 높이가 돌아오지 않음") }
        }
    }

    // 졸면 화면 불빛이 꺼지고, 졸다가 키를 누르면 앱에 알려 바로 깨운다. 깨면 불빛이 돌아온다.
    static func doze() {
        let c = PetSceneController(), model = "cat-grown-cheese", r = SCNRenderer(device: nil, options: nil)
        var count: UInt32 = 0, woken = 0
        func show(_ work: PetWork) { c.update(modelID: model, color: color(model), mood: work == .dozing ? .sleepy : .idle, reduced: false, work: work) }
        c.keyCounter = { count }
        c.onDeskWake = { woken += 1; show(.desk) }
        r.scene = c.scene
        r.pointOfView = c.camera
        show(.desk)
        run(1.4, [r])
        var glow: CGFloat { find(PetDesk.nodeName, in: c.scene.rootNode)?.childNodes { node, _ in node.light != nil }.first?.light?.intensity ?? -1 }
        precondition(glow == PetDesk.glow, "편 뒤 화면 불빛 \(glow)")
        count += 1
        run(0.3, [r])
        precondition(woken == 0, "치는 중에는 깨우지 않음")
        show(.dozing)
        run(1.2, [r])
        precondition(glow == 0, "졸 때 화면 불빛 \(glow)")
        count += 1
        run(0.6, [r])
        precondition(woken == 1 && glow == PetDesk.glow, "졸다가 키를 누르면 깸 \(woken) \(glow)")
    }

    // 보이는 도형의 아래 끝과 위 끝(그린 값, 칸). mask에 드는 노드만 본다.
    static func span(_ root: SCNNode, _ mask: Int) -> (low: Float, high: Float) {
        var low = Float.infinity, high = -Float.infinity
        root.enumerateHierarchy { node, _ in
            guard node.categoryBitMask & mask != 0, let (a, b) = node.geometry?.boundingBox else { return }
            var up: SCNNode? = node
            while let now = up { if now.isHidden || now.opacity < 0.05 { return }; up = now.parent }
            let place = node.presentation.simdWorldTransform
            for x in [a.x, b.x] { for y in [a.y, b.y] { for z in [a.z, b.z] {
                let at = (place * SIMD4<Float>(Float(x), Float(y), Float(z), 1)).y
                low = min(low, at)
                high = max(high, at)
            } } }
        }
        return (low, high)
    }

    // 펫은 의자 높이만큼 올라앉고, 책상을 접으면 바닥으로 내려온다. 처음에는 먹는 동안 공중에 떠 있었다(2026-12-26).
    static func seats() {
        let meal = PetMeal(id: 1, food: "water", reaction: .normal, variant: 0, side: 1)
        typealias Act = (PetSceneController, String) -> Void
        func show(_ mood: PetMood, _ work: PetWork? = nil, reduced: Bool = false, meal: PetMeal? = nil, petting: Bool = false) -> Act {
            { c, m in c.update(modelID: m, color: color(m), mood: mood, reduced: reduced, meal: meal, work: work, petting: petting) }
        }
        // (이름, 바탕화면인지, 처음 할 일, 0.5초 뒤 할 일, 끝에 앉아 있는지)
        let cases: [(name: String, roams: Bool, first: Act, second: Act?, seated: Bool)] = [
            ("접기", false, show(.idle), nil, false), ("잠", false, show(.asleep), nil, false), ("놓기", false, show(.held), show(.idle), false),
            ("먹이", false, show(.idle, meal: meal), nil, false), ("걸어가 먹기", true, show(.idle, meal: meal), nil, false),
            ("움직임 줄이기", false, show(.idle, .desk, reduced: true), nil, true), ("줄이고 접기", false, show(.idle, .desk, reduced: true), show(.idle, reduced: true), false),
            ("접다 폄", false, { show(.idle)($0, $1); show(.idle, .desk)($0, $1) }, nil, true),
            ("쓰다듬기", true, show(.idle, .desk, petting: true), nil, true), ("비", false, { c, _ in c.updateWeather(.rain, reduced: false) }, nil, true),
        ]
        let live = cases.flatMap { item in
            (["turtle-grown-coral", "cat-grown-cheese", "cat-little-cheese"] + (item.name == "놓기" ? ["turtle-grown-tortoise"] : [])).map { model -> (at: Int, model: String, c: PetSceneController, r: SCNRenderer) in
                let c = PetSceneController(), r = SCNRenderer(device: nil, options: nil)
                c.roams = item.roams
                // 실제 키보드 횟수를 읽으면, 도는 동안 누가 타자를 칠 때 펫이 따라 치며 몸을 기울여 높이가 달라진다.
                c.keyCounter = { 0 }
                c.frame(scale: PetSceneController.viewScale(model), height: PetSceneController.viewHeight(model))
                r.scene = c.scene
                r.pointOfView = c.camera
                return (cases.firstIndex { $0.name == item.name }!, model, c, r)
            }
        }
        for pet in live { show(.idle)(pet.c, pet.model) }
        run(0.8, live.map(\.r))
        let floor = live.map { span($0.c.scene.rootNode, PetEffects.petMask).low }
        for pet in live { show(.idle, .desk)(pet.c, pet.model) }
        run(1.6, live.map(\.r))
        func rise(_ i: Int) -> Float { span(live[i].c.scene.rootNode, PetEffects.petMask).low - floor[i] }
        let chairs = live.map { PetDeskPlan(model: PetSceneController.model($0.model)!).chair }
        for i in live.indices { precondition(abs(rise(i) - chairs[i]) < 0.5, "\(live[i].model) 의자에 올라앉음 \(rise(i))") }
        func head(_ c: PetSceneController) -> SCNVector3 {
            let node = find("head", in: c.scene.rootNode)!, (lo, hi) = node.geometry!.boundingBox
            return node.convertPosition(SCNVector3((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, (lo.z + hi.z) / 2), to: nil)
        }
        for pet in live {
            let before = head(pet.c)
            cases[pet.at].first(pet.c, pet.model)
            // 들어 올리는 순간 머리는 보이던 자리에서 이어진다(EOLLA-392). 의자 높이를 빼는 프레임에도 튀지 않는다.
            guard cases[pet.at].name == "놓기" else { continue }
            let after = head(pet.c)
            precondition(hypot(after.x - before.x, after.y - before.y) < 0.5, "\(pet.model) 책상 앞에서 들 때 머리 \(after.y - before.y)")
        }
        run(0.5, live.map(\.r))
        for pet in live {
            let before = head(pet.c)
            cases[pet.at].second?(pet.c, pet.model)
            // 걷는 거북은 놓는 순간 의자 높이를 떨어지는 몸에 넘긴다. 남아 있으면 중력이 두 번 걸린다(2026-12-27).
            guard cases[pet.at].name == "놓기", pet.model == "turtle-grown-tortoise" else { continue }
            precondition(pet.c.seatHeight == 0 && abs(head(pet.c).y - before.y) < 0.1, "\(pet.model) 놓을 때 의자 높이 \(pet.c.seatHeight) 머리 \(head(pet.c).y - before.y)")
        }
        // 책상을 접는 0.5초가 지난 뒤부터 본다.
        run(0.6, live.map(\.r))
        var rain = live.map { _ in Float.infinity }
        for _ in 0..<12 {
            run(0.1, live.map(\.r))
            for (i, pet) in live.enumerated() {
                let item = cases[pet.at], root = pet.c.scene.rootNode, what = "\(item.name) \(pet.model)"
                // 먹이로 걸어가는 동안에는 자세마다 몸이 뜨는 만큼 달라(헤엄치는 바다거북) 의자 높이만 본다.
                precondition(item.seated ? abs(rise(i) - chairs[i]) < 0.8 : pet.c.seatHeight == 0 && (item.roams || rise(i) < 1.2), "\(what) 펫 높이 \(rise(i)) \(pet.c.seatHeight)")
                if item.name.hasSuffix("먹이") || item.name.hasSuffix("먹기") {
                    let bowl = root.childNodes.filter { find("head", in: $0) == nil }.map { span($0, PetEffects.foodMask).low }.min()!
                    precondition(abs(bowl - floor[i]) < 2, "\(what) 그릇 높이 \(bowl - floor[i])")
                }
                if item.name == "쓰다듬기" { precondition(span(root, -1).high < top(pet.model), "\(what) 하트가 창 위로 잘림") }
                if item.name == "비", let drops = find("weather", in: root) { rain[i] = min(rain[i], span(drops, -1).low) }
            }
        }
        for i in live.indices where cases[live[i].at].name == "비" { precondition(rain[i] < floor[i] + 2, "\(live[i].model) 비가 바닥까지 내림 \(rain[i] - floor[i])") }
    }

    // 바탕화면 창의 위 끝
    static func top(_ model: String) -> Float { Float(PetSceneController.viewHeight(model) + PetSceneController.viewScale(model)) }

    // 높은 모자를 쓰고 의자에 앉아도 창 위로 잘리지 않는다. 털모자를 쓴 어른 비숑은 2pt 잘렸다(2026-12-26).
    static func hats() {
        for model in sitting where PetSceneController.model(model)?.stage != "baby" {
            for hat in ["santa-hat", "knit-hat"] {
                let c = PetSceneController(), item = PetOutfits.find(hat)!
                c.dress([PetWornOutfit(item: item.id, size: item.size)])
                c.update(modelID: model, color: color(model), mood: .idle, reduced: true, work: .desk)
                let high = span(c.scene.rootNode, PetEffects.petMask).high
                precondition(high < top(model), "\(model) \(hat) 위 끝 \(high)")
            }
        }
    }

    // 돌아앉을 때는 꼬리를 줄여 몸 뒤로 넘긴다. 그 도중에 책상을 켜거나 접거나 기분이 바뀌면 꼬리가 한 프레임 제 크기로 커졌다 줄었다(2026-12-27).
    static func tails() {
        let turns: [(name: String, first: PetWork?, mood: PetMood, then: PetWork?)] = [("책상 켜기", nil, .idle, .desk), ("책상 접기", .desk, .idle, nil), ("기분 바뀜", nil, .rainy, nil)]
        var pets = ["grown-gecko", "cat-grown-cheese", "dog-grown-nureong"].flatMap { model in turns.map { (model: model, turn: $0, c: PetSceneController()) } }
        PetSceneController.debugFacing = 1
        defer { PetSceneController.debugFacing = nil }
        for pet in pets { pet.c.update(modelID: pet.model, color: color(pet.model), mood: .idle, reduced: false) }
        run(0.8, [])
        PetSceneController.debugFacing = -1
        for pet in pets { pet.c.update(modelID: pet.model, color: color(pet.model), mood: .idle, reduced: false, work: pet.turn.first) }
        let end = Date().addingTimeInterval(3)
        while !pets.isEmpty, Date() < end {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            pets.removeAll { pet in
                guard let tail = find("tail", in: pet.c.scene.rootNode), tail.scale.x < 0.9 else { return false }
                let size = tail.scale.x
                pet.c.update(modelID: pet.model, color: color(pet.model), mood: pet.turn.mood, reduced: false, work: pet.turn.then)
                precondition(abs(tail.scale.x - size) < 0.001, "\(pet.model) 돌아앉다 \(pet.turn.name) 꼬리 크기 \(size)에서 \(tail.scale.x)")
                return true
            }
        }
        precondition(pets.isEmpty, "돌아앉으며 꼬리를 줄이지 않음 \(pets.map(\.model))")
    }

    // 책상은 펫이 보는 쪽에 있어야 한다. 거북은 몸을 뒤집지 않아서 왼쪽에서도 오른쪽으로 돌아앉아 화면 바깥을 봤다(EOLLA-398).
    static func sides() {
        defer { PetSceneController.debugFacing = nil }
        for model in ["turtle-grown-hawksbill", "turtle-grown-tortoise", "turtle-little-coral", "seal-grown-spotted", "cat-grown-cheese"] {
            for side in [CGFloat(1), -1] {
                PetSceneController.debugFacing = side
                let c = PetSceneController(), root = c.scene.rootNode
                c.keyCounter = { 0 }
                c.update(modelID: model, color: color(model), mood: .idle, reduced: true, work: .desk)
                guard let desk = find(PetDesk.nodeName, in: root), let head = find("head", in: root), let armL = find("armL", in: root), let armR = find("armR", in: root) else { preconditionFailure("\(model) 책상이 없음") }
                let wide = desk.convertPosition(SCNVector3(8, 0, 0), to: nil).x - desk.convertPosition(SCNVector3Zero, to: nil).x
                precondition(wide * side > 0, "\(model) \(side > 0 ? "오른쪽" : "왼쪽")에서 책상의 넓은 쪽 \(wide)")
                let ahead = head.convertVector(SCNVector3(0, 0, 1), to: nil).x
                precondition(ahead * side > 0, "\(model) \(side > 0 ? "오른쪽" : "왼쪽")에서 고개 방향 \(ahead)")
                // 거북은 등 위 나무와 산호가 튀지 않게 뒤집지 않는다(EOLLA-359).
                let flipped = simd_determinant(head.simdWorldTransform) < 0
                precondition(flipped == (side < 0 && !model.hasPrefix("turtle-")), "\(model) 거울상 \(flipped)")
                precondition(simd_determinant(armL.simdWorldTransform) * simd_determinant(armR.simdWorldTransform) > 0, "\(model) 한쪽 팔만 뒤집힘")
            }
        }
    }

    // 다 편 책상은 plans()가 보고, 여기서는 펴는 동안을 본다. 어른 거북의 넓은 상은 돌아앉으며 펴질 때 오른쪽 끝이 6pt까지 잘렸다(2026-12-27).
    static func opening() {
        let pets = ["turtle-grown-hawksbill", "turtle-grown-tortoise"].flatMap { model in ["들었다 놓고", "걷다가"].map { (model: model, name: $0, c: PetSceneController()) } }
        func show(_ mood: PetMood, _ work: PetWork? = nil, walks: Bool = false) {
            for pet in pets {
                pet.c.frame(scale: PetSceneController.viewScale(pet.model), height: PetSceneController.viewHeight(pet.model))
                pet.c.update(modelID: pet.model, color: color(pet.model), mood: pet.name == "걷다가" ? .idle : mood, reduced: false, walking: walks && pet.name == "걷다가" ? 1 : 0, work: work)
            }
        }
        for pet in pets { pet.c.roams = true; pet.c.keyCounter = { 0 } }
        show(.idle)
        run(0.5, [])
        show(.held, walks: true)
        run(2, [])
        show(.idle)
        run(0.02, [])
        show(.idle, .desk)
        var most = pets.map { _ in -Float.infinity }
        let end = Date().addingTimeInterval(2)
        while Date() < end {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            for (i, pet) in pets.enumerated() {
                guard let desk = find(PetDesk.nodeName, in: pet.c.scene.rootNode), !desk.isHidden else { continue }
                desk.enumerateHierarchy { node, _ in
                    guard let (a, b) = node.geometry?.boundingBox else { return }
                    for x in [a.x, b.x] { for y in [a.y, b.y] { for z in [a.z, b.z] { most[i] = max(most[i], Float(node.convertPosition(SCNVector3(x, y, z), to: nil).x)) } } }
                }
            }
        }
        for (i, pet) in pets.enumerated() {
            let half = Float(PetSceneController.viewScale(pet.model)) * 220 / 180
            precondition(most[i] > 0 && most[i] < half, "\(pet.model) \(pet.name) 책상을 펴는 동안 창 밖 \(most[i] - half)")
        }
    }

    // 움직임 줄이기에서 다시 그려도 방향이 그대로인지, 책상 앞에서 갈아입어도 앞발이 자판에 있는지(EOLLA-400).
    static func still() {
        for model in ["turtle-grown-hawksbill", "turtle-grown-tortoise", "cat-grown-cheese", "dog-grown-bichon"] {
            func show(_ c: PetSceneController) {
                c.keyCounter = { 0 }
                c.update(modelID: model, color: color(model), mood: .idle, reduced: true, work: .desk)
            }
            func turn(_ c: PetSceneController) -> CGFloat { find(PetDesk.nodeName, in: c.scene.rootNode)?.parent?.eulerAngles.y ?? .nan }
            func paws(_ c: PetSceneController) -> [SIMD3<Float>] {
                find("armL", in: c.scene.rootNode)?.parent?.childNodes.filter { $0.name == nil && $0.geometry != nil }.map(\.simdPosition) ?? []
            }
            let once = PetSceneController()
            show(once)
            let before = turn(once)
            show(once)
            precondition(abs(turn(once) - before) < 0.001, "\(model) 다시 그리면 \(before)에서 \(turn(once))로 돌아감")
            for item in PetOutfits.all {
                let worn = [PetWornOutfit(item: item.id, size: item.size)]
                let late = PetSceneController(), early = PetSceneController()
                show(late)
                late.dress(worn)
                early.dress(worn)
                show(early)
                precondition(abs(turn(late) - turn(early)) < 0.001, "\(model) \(item.id) 갈아입은 뒤 방향 \(turn(late))")
                let far = zip(paws(late), paws(early)).map { simd_distance($0, $1) }.max() ?? 0
                precondition(paws(late).count == paws(early).count && far < 0.05, "\(model) \(item.id) 갈아입은 뒤 앞발이 \(far)칸 벗어남")
            }
        }
    }

    // 쓰다듬는 동안에는 키를 눌러도 치지 않고, 손을 뗀 뒤에도 그사이 누른 키를 몰아 치지 않는다(EOLLA-402).
    static func petted() {
        let model = "cat-grown-cheese", c = PetSceneController()
        var count: UInt32 = 0
        c.keyCounter = { count }
        c.roams = true
        func show(_ petting: Bool) { c.update(modelID: model, color: color(model), mood: .idle, reduced: false, work: .desk, petting: petting) }
        show(false)
        run(1.5, [])
        show(true)
        for _ in 0..<6 { count += 1; run(0.15, []) }
        precondition(c.deskPhase.age > 0.9, "쓰다듬는 동안 침 \(c.deskPhase.age)")
        show(false)
        run(0.5, [])
        precondition(c.deskPhase.age > 1.4, "손을 뗀 뒤 밀린 키를 침 \(c.deskPhase.age)")
        count += 1
        run(0.3, [])
        precondition(c.deskPhase.age < 0.4, "손을 뗀 뒤 누른 키를 안 침 \(c.deskPhase.age)")
    }

    static func color(_ model: String) -> String {
        let base = model.split(separator: "-").last.map(String.init) ?? ""
        return PetContent.species(base)?.colors?.first.map { "\(base)/\($0.id)" } ?? PetPalette.defaultID
    }

    static func run(_ seconds: Double, _ renderers: [SCNRenderer]) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            for r in renderers { _ = r.snapshot(atTime: CACurrentMediaTime(), with: CGSize(width: 8, height: 8), antialiasingMode: .none) }
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        }
    }
}
