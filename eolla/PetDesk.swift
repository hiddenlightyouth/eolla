import SceneKit

// 키보드에 반응하기의 책상(EOLLA-355). 셋으로 나눠 둔다.
// 1. PetDeskPlan: 앉은 모델의 몸을 재서 책상, 노트북, 손의 자리를 정한다. 종 이름을 보지 않으므로 새 종도 그대로 앉는다.
// 2. PetDesk: 그 자리에 맞춰 블록 책상과 노트북을 만든다. 색은 PetDeskStyle 하나에 모아 둔다.
// 3. PetDeskMotion: 누른 키에 맞춰 손, 고개, 몸을 움직인다. 책상 모양은 모른다.
// 좌표는 모두 앉은 모델의 좌표다(+z가 앞, 블록 한 칸이 1).
struct PetDeskPlan: Equatable {
    // 자랄수록 능숙하게 친다. 아기는 두 손으로 팡팡(slam), 꼬마는 한 손으로 콕콕(poke), 어른은 두 손을 번갈아(alternate) 친다.
    enum Manner { case slam, poke, alternate }
    struct Limb: Equatable {
        // 어깨, 어깨에서 손끝까지, 손끝이 닿는 곳(누름, 듦, 쉼, 뚜껑이 열리는 동안 비켜 둠)
        var shoulder = SIMD3<Float>.zero
        // 책상 앞에서 어깨를 옮기는 거리. 거북은 어깨가 등딱지 옆에 있어 앞으로 당기고, 고양이와 강아지는 두 팔이 가슴 가운데에서 모이지 않게 조금 벌린다.
        var shift = SIMD3<Float>.zero
        var tip = SIMD3<Float>.zero
        var press = SIMD3<Float>.zero
        var hover = SIMD3<Float>.zero
        var hold = SIMD3<Float>.zero
        var ready = SIMD3<Float>.zero
        // 팔이 늘어나는 한도
        var stretch: Float = 1.3
        // 팔을 눕힐 때 발을 위로 올리는 정도. 다리가 굵은 종(푸들, 차우차우)은 올리면 팔 밑면이 보인다.
        var cuff: Float = 0
        var slim = SIMD2<Float>(1, 1)
        // 손이 붙은 자리(어깨에서 본 자리). 손목이 없으면 nil이다.
        var wrist: SIMD3<Float>?
        // 손의 방향. 도마뱀은 손을 든 동안에도 자판에 얹었을 때의 방향을 지킨다. nil이면 발바닥을 바닥과 나란히 둔다.
        var palm: simd_quatf?
        // 아래로 곧게 뻗은 팔인지. 옆으로 벌어진 지느러미는 아니다.
        var straight: Bool { abs(tip.y) > simd_length(tip) * 0.8 }
        // 곧은 팔의 가운데 줄은 어깨 축보다 반 칸 안쪽에 있다. 축에서 손을 겨누면 팔이 그만큼 바깥으로 기울어(아기는 14도까지) 가운데 줄에서 겨눈다.
        func middle(_ girth: Float) -> SIMD3<Float> { straight ? SIMD3(tip.x * girth * slim.x, 0, 0) : .zero }
        // 가운데 줄에서 본 팔 길이
        var length: Float { straight ? simd_length(SIMD2(tip.y, tip.z)) : simd_length(tip) }
        // 좌우를 바꾼 팔
        var flipped: Limb {
            let mirror = SIMD3<Float>(-1, 1, 1)
            var limb = self
            for path in [\Limb.shoulder, \.shift, \.tip, \.press, \.hover, \.hold, \.ready] { limb[keyPath: path] *= mirror }
            limb.wrist = wrist.map { $0 * mirror }
            limb.palm = palm.map { simd_quatf(ix: $0.imag.x, iy: -$0.imag.y, iz: -$0.imag.z, r: $0.real) }
            return limb
        }
    }
    // 왼쪽을 보고 앉을 때의 두 팔. 몸을 거울상으로 뒤집지 않는 거북만 쓴다. 책상은 노드째 뒤집는다(PetDesk.side).
    var flipped: PetDeskPlan {
        var plan = self
        (plan.left, plan.right) = (right?.flipped, left?.flipped)
        return plan
    }
    // 팔이 시작되는 자리
    func root(_ limb: Limb) -> SIMD3<Float> { limb.shoulder + limb.shift + limb.middle(girth) }

    var manner = Manner.alternate
    // 바닥 높이와, 몸이 앉은 곳에서 상판 윗면까지의 높이. 0이면 상 없이 바닥에 놓는다(아기).
    var floor: Float = 0
    var height: Float = 0
    // 의자 높이. 책상은 어른 5.68칸, 꼬마 4.2칸으로 종마다 같고, 앉은 몸이 낮으면 그만큼 의자에 올라앉는다(사용자 결정, 2026-12-26).
    // 책상을 몸에 맞춰 낮추면 납작한 거북과 물범은 책상 다리가 너무 짧다. 어른 높이는 키가 가장 큰 도마뱀에 맞춰 도마뱀만 의자 없이 앉는다.
    var chair: Float = 0
    // 의자에 닿는 몸의 왼쪽 뒤와 오른쪽 앞 끝
    var seatLo = SIMD3<Float>.zero
    var seatHi = SIMD3<Float>.zero
    // 상과 노트북이 놓이는 자리(상의 펫 쪽 모서리 가운데)와 앞뒤 길이, 너비, 다리 굵기
    var origin = SIMD3<Float>.zero
    var width: Float = 0
    var depth: Float = 0
    // 상판이 꼬리 쪽(오른쪽)으로 더 나간 길이
    var room: Float = 0
    var leg: Float = 0
    // 노트북의 배율과 상 모서리에서 떨어진 거리
    var scale: Float = 1
    var inset: Float = 0
    // 팔이 없는 몸은 nil이다. 고개만 까딱인다.
    var left: Limb?
    var right: Limb?

    // 책상을 돌려 자판이 보이게 한다. 펫이 비스듬히 앉은 각도에 더한다.
    // 턱 밑으로 들어가는 넓은 상(under)은 돌리면 한쪽 발이 모서리에서 멀어지므로, 상은 두고 노트북만 돌린다.
    var twist: Float = 0.3
    var laptopTwist: Float = 0
    // 책상 앞에서 머리를 드는 높이. 머리가 바닥에 붙은 바다거북과 물범이 상 위로 턱을 올린다.
    var raise: Float = 0
    static let tilt: Float = 0.22
    // 앞발 굵기 배율. 가는 앞발은 노트북 뒤에서 막대처럼 보여 조금 굵힌다.
    var girth: Float = 1
    // 곧게 뻗은 팔(고양이, 강아지, 도마뱀, 육지거북)의 손목(어깨에서 본 왼손 자리), 손목에서 발바닥까지의 두께, 손으로 보는 칸의 높이.
    // 손목이 없으면 팔을 들 때 발바닥이 네모판처럼 정면을 보고, 자판에 얹어도 손바닥이 자판을 보지 않았다(사용자 의견, 2026-12-24).
    struct Paw: Equatable { var wrist: SIMD3<Float>, depth: Float, line: Float, cuff: Float }
    var paw: Paw?
    // 책상 앞에서 팔의 너비와 두께 배율
    var slim = SIMD2<Float>(1, 1)
    // 발은 팔보다 조금 크게 그려 팔 끝을 감싼다.
    var pawSize: Float = 1.06
    // 노트북 뚜껑 높이 배율. 너비만 키우고 뚜껑은 낮춰 먼 쪽 손이 가려지지 않게 한다.
    var lid: Float = 0.82
    // 둥근 앞발로 얼굴 앞의 자판을 치는 몸(고양이, 강아지)
    var soft = false
    // 두 손을 한꺼번에 내리치는지. 고양이와 강아지는 아기도 한 발씩 친다.
    var both: Bool { manner == .slam && !soft }
    // 손목 아래의 손인 칸. 나머지는 팔이다.
    func isPaw(_ cell: VoxelModel.Cell) -> Bool { paw.map { cell.p[1] + cell.s[1] / 2 < $0.line } ?? false }

    // 팔인 칸. 아기와 꼬마는 앉은 가슴이 V로 좁아지게 앞다리 안쪽 윗칸을 비워 두어, 그대로 들면 장화처럼 꺾여 보인다. 빈칸을 채워 곧은 팔로 만든다.
    func sleeve(_ cells: [VoxelModel.Cell]) -> [VoxelModel.Cell] {
        let arm = cells.filter { !isPaw($0) }
        guard let paw, let top = arm.max(by: { $0.p[1] < $1.p[1] }), !arm.contains(where: { $0.p[1] == top.p[1] && $0.p[0] != top.p[0] }) else { return arm }
        let full = arm.filter { $0.p[1] < top.p[1] && $0.slot == top.slot && $0.s == top.s && abs($0.p[0] - top.p[0]) == 1 }
        guard let twin = full.first, paw.depth > 0 else { return arm }
        return arm + [VoxelModel.Cell(p: [twin.p[0], top.p[1], top.p[2]], s: top.s, slot: top.slot, part: top.part, r: top.r)]
    }

    // front는 몸통에 입은 아이템의 앞 끝이다. 배낭이나 옷처럼 앞으로 나온 아이템을 입으면 그만큼 책상을 민다.
    init(model: VoxelModel, front worn: Float? = nil) {
        struct Box { var lo = SIMD3<Float>(repeating: .infinity), hi = SIMD3<Float>(repeating: -.infinity) }
        var boxes: [String: Box] = [:]
        var eyes = Box()
        for cell in model.cells {
            let p = SIMD3(cell.p[0], cell.p[1], cell.p[2]), h = SIMD3(cell.s[0], cell.s[1], cell.s[2]) / 2
            boxes[cell.part, default: Box()].lo = simd_min(boxes[cell.part]?.lo ?? p, p - h)
            boxes[cell.part]!.hi = simd_max(boxes[cell.part]!.hi, p + h)
            if cell.part == "head", cell.slot == "eye" { eyes.lo = simd_min(eyes.lo, p - h); eyes.hi = simd_max(eyes.hi, p + h) }
        }
        let body = boxes["body"] ?? Box(lo: .zero, hi: SIMD3(repeating: 6))
        let head = boxes["head"] ?? body
        let arm = boxes["armL"]
        let stage = model.stage
        manner = stage == "baby" ? .slam : stage == "little" ? .poke : .alternate
        floor = min(body.lo.y, arm?.lo.y ?? .infinity)

        // 노트북은 머리보다 조금 넓다. 가슴과 앞발이 조금 가려져도 크게 둔다(사용자 요청, 2026-12-26).
        // 털이 풍성해 머리가 아주 넓은 종(차우차우, 메인쿤 등)에서 끝없이 커지지 않게 막는다.
        let widest: Float = stage == "baby" ? 8.8 : stage == "little" ? 11 : 14.4
        var laptop = min(widest, max(stage == "little" ? 8.6 : 4.6, (head.hi.x - head.lo.x) * (stage == "baby" ? 1.22 : 1.1)))
        if stage != "grown" {
            lid = 0.74
            // 팔이 가는 꼬마와 아기는 앞발도 팔 너비에 맞춘다. 발만 크면 장갑을 낀 것처럼 보였다(사용자 의견, 2026-12-24).
            pawSize = 0.92
        }
        let pivot = model.pivots["armL"].map { SIMD3($0[0], $0[1], $0[2]) } ?? SIMD3(-2, 4, 3)
        // 손끝: 어깨에서 가장 먼 칸.
        var tip = SIMD3<Float>(0, -4, 0)
        if arm != nil {
            let far = model.cells.filter { $0.part == "armL" }.map { SIMD3($0.p[0], $0.p[1], $0.p[2]) - pivot }
            tip = far.max { simd_length($0) < simd_length($1) } ?? tip
            // 아래로 곧게 뻗은 팔(고양이, 강아지, 도마뱀, 육지거북)은 발가락 한 칸이 아니라 팔 가운데 줄의 끝을 손끝으로 본다.
            if let arm, -tip.y > abs(tip.x) * 1.6 { tip = SIMD3((arm.lo.x + arm.hi.x) / 2 - pivot.x, arm.lo.y + 0.3 - pivot.y, 0) }
        }
        let reach = simd_length(tip), upright = -tip.y / max(reach, 0.01) > 0.8
        let shoulder = pivot.y - floor
        if upright, let arm {
            let under = model.cells.filter { $0.part == "armL" && $0.p[1] - $0.s[1] / 2 < arm.lo.y + 0.05 }
            let lo = SIMD3((under.map { $0.p[0] - $0.s[0] / 2 }.min() ?? 0) - pivot.x, arm.lo.y - pivot.y, (under.map { $0.p[2] - $0.s[2] / 2 }.min() ?? 0) - pivot.z)
            let hi = SIMD3((under.map { $0.p[0] + $0.s[0] / 2 }.max() ?? 0) - pivot.x, arm.lo.y - pivot.y, (under.map { $0.p[2] + $0.s[2] / 2 }.max() ?? 0) - pivot.z)
            // 바닥에 발가락만 닿는 도마뱀은 손이 가늘다. 발가락만 떼면 떨어져 보여 손등 칸까지 손으로 본다.
            soft = min(hi.x - lo.x, hi.z - lo.z) > 1.4
            girth = soft ? 1 : 1.1
            let line = arm.lo.y + (soft ? 1.3 : 2.3)
            let rest = model.cells.filter { $0.part == "armL" && $0.p[1] + $0.s[1] / 2 >= line }
            let top = rest.map { $0.p[1] - $0.s[1] / 2 }.min() ?? arm.lo.y, end = rest.filter { $0.p[1] - $0.s[1] / 2 < top + 0.05 }
            func span(_ axis: Int) -> (Float, Float) { (end.map { $0.p[axis] - $0.s[axis] / 2 }.min() ?? 0, end.map { $0.p[axis] + $0.s[axis] / 2 }.max() ?? 0) }
            func middle(_ axis: Int) -> Float { (span(axis).0 + span(axis).1) / 2 }
            paw = Paw(wrist: SIMD3(middle(0), top, soft ? middle(2) : span(2).1) - pivot, depth: top - arm.lo.y, line: line, cuff: soft ? max(0.25, 1.25 - (span(2).1 - span(2).0) / 2) : 0)
            if !soft { pawSize = 1 }
        }

        // 두 팔은 어깨너비쯤에서 나란히 뻗고 손만 노트북 안에 둔다. grip은 두 손 가운데에서 한 손까지의 거리다.
        // 손을 어깨보다 바깥에 두고 칠 때마다 옆 칸으로 옮겼더니 팔이 양옆으로 벌어져 보였다(사용자 의견, 2026-12-25).
        // 왼손이 자판 끝에 걸리면 손을 모으지 않고 노트북을 왼쪽으로 aside만큼 옮긴다.
        var grip: Float = 0, aside: Float = 0
        // 책상이 비스듬해 왼쪽 자판이 더 멀다. 왼손은 앞줄, 오른손은 뒷줄에 두어 두 팔의 길이를 맞춘다.
        func pawRow(_ side: Float) -> Float { 1.4 + side * grip * tan(twist) / scale }
        // 앉은 곳부터 잰 상 높이: 팔을 앞으로 뻗어 자판에 얹었을 때 어깨보다 조금 낮은 곳. 앉은키가 작으면 낮아지고 그만큼 의자가 높아진다.
        switch manner {
        case .slam: height = 0
        case .poke: height = max(1.4, shoulder - reach * 0.78)
        case .alternate: height = max(1.4, shoulder - reach * (soft ? 0.72 : upright ? 0.76 : 0.66))
        }
        if !upright, manner != .slam { height = min(height, manner == .poke ? 1.5 : 2) }
        var near = max(body.hi.z, upright ? pivot.z + 0.5 : 0, worn ?? -.infinity) + 0.9
        // 얼굴이 상보다 낮게 앞으로 나온 몸(거북, 엎드린 물범)은 노트북을 얼굴 앞에 놓는다.
        let low = head.hi.z > near && (head.lo.y - floor < max(height, 1) + 1.6 || (head.lo.y - floor < 3.6 && head.hi.z > near + 2.5))
        // 상은 턱 밑까지 넓게 들어와 양옆에 앞발을 얹는다. 얼굴 앞에만 놓으면 발이 상에 닿지 않는다(사용자 의견, 2026-12-23).
        // 아기는 상이 없어 얼굴 앞 바닥에 노트북만 놓는다.
        let under = low && manner != .slam
        if low {
            near = head.hi.z + 0.8
            height = 0
            girth = 1
            pawSize = 1.06
            soft = false
        }
        inset = manner == .slam ? 0 : 0.7
        if under {
            // 머리가 작아도 노트북은 같은 단계의 고양이만 하게 둔다. 납작한 몸 앞에서 작아 보였다(사용자 결정, 2026-12-28).
            laptop = stage == "little" ? 10 : 13.8
            height = min(2.4, max(1.4, head.lo.y - floor - 0.4))
            inset = 0
            twist = 0
            laptopTwist = 0.3
        }
        // 노트북 화면 위 끝이 눈 아래에 오게 한다. 볼과 입은 조금 가려져도 된다(사용자 결정, 2026-12-18).
        // 몸이 앞으로 기운 만큼(tilt) 앞에 놓인 것일수록 화면에서 낮게 보인다.
        func seen(_ y: Float, _ z: Float) -> Float { y * cos(Self.tilt) - z * sin(Self.tilt) }
        let eyeLow = eyes.lo.y.isFinite ? eyes.lo.y : (head.lo.y + head.hi.y) / 2
        func face(_ part: Float) -> Float { seen(head.lo.y + (eyeLow - head.lo.y) * part + raise, head.hi.z) }
        var cover: Float = under ? 0.9 : 0.5
        var limit: Float { face(cover) }
        func lidTop() -> Float {
            let k = laptop / PetDesk.laptopWidth
            return seen(floor + height + 3.6 * k * lid / 0.86, near + inset + 5 * k)
        }
        if under {
            // 상을 낮추고, 턱이 상 위로 오게 머리를 들고, 노트북을 앞으로 민다. 그래도 눈에 닿으면 노트북을 줄인다.
            // 턱을 상에서 띄워야 두 앞발이 얼굴 밑에서 자판을 치는 것이 보인다. 턱을 붙이면 상에 엎드려 상을 치는 것처럼 보였다(사용자 의견, 2026-12-23).
            raise = max(stage == "little" ? 1.6 : 2.2, floor + height + 0.4 - head.lo.y)
            while lidTop() > limit, height > 1.4 { height -= 0.1 }
            while lidTop() > face(0.45), raise < 3.4 { raise += 0.1 }
            while lidTop() > limit, near < head.hi.z + 3 { near += 0.2 }
        }
        // 얼굴이 낮은 어른 하프물범은 노트북을 줄였더니 혼자 작아 보였다. 줄이는 대신 고개를 조금 들고 볼까지 가린다(사용자 결정, 2026-12-28).
        let peeks = !upright && !low && lidTop() > limit
        if peeks {
            laptop = (head.hi.x - head.lo.x) * 1.22
            cover = 0.9
            while lidTop() > face(0.5), raise < 1.2 { raise += 0.1 }
        }
        while lidTop() > limit, laptop > 4.8 { laptop -= 0.2 }
        while lidTop() > limit, near < head.hi.z + 4 { near += 0.2 }
        // 그래도 눈에 닿으면 상을 낮춘다. 앉은 곳에서 1.4칸은 남긴다.
        while lidTop() > limit, height > 1.4 { height -= 0.1 }
        // 상은 턱 밑에서 시작한다. 노트북은 얼굴 앞에 그대로 둔다.
        if under {
            let edge = head.hi.z - 3.4
            inset = near - edge
            near = edge
        }
        // 다리가 아주 짧은 꼬마 웰시코기는 어깨가 상과 같은 높이라 팔이 턱 밑에 숨고 발만 떠 보였다.
        // 상을 조금 낮추고 고개를 들어 어깨를 올릴 자리를 만든다. 상은 아기만 없다(사용자 결정, 2026-12-25).
        let squat = soft && stage == "little" && shoulder < 3
        if squat {
            height = 0.9
            raise = 1
        }
        scale = laptop / PetDesk.laptopWidth
        // 둥근 앞발은 턱 밑 어깨에서 제 길이로 비스듬히 내려간다. 팔을 늘이는 대신 노트북을 팔이 닿는 곳에 놓는다(사용자 의견, 2026-12-24).
        var set = SIMD3<Float>.zero
        // 팔은 1.3배까지만 늘인다. 앞다리가 가장 짧은 웰시코기 아기와 꼬마는 그래도 자판에 닿지 않아 조금 더 늘인다.
        let most = reach * (soft && reach < 2.6 ? 1.5 : 1.3)
        func settleHands(_ shoulder: Float) {
            let hand = model.cells.filter { $0.part == "armL" && isPaw($0) }
            let wide = (hand.map { $0.p[0] + $0.s[0] / 2 }.max()! - hand.map { $0.p[0] - $0.s[0] / 2 }.min()!) / 2 * girth * pawSize
            grip = min(-shoulder * cos(twist), laptop / 2 - wide - 0.5)
            aside = max(0, min(laptop * 0.1, laptop / 2 - wide - grip - 0.3))
        }
        if soft, let paw {
            let half = model.cells.filter { $0.part == "body" && abs($0.p[1] - pivot.y) < 0.6 }.map { abs($0.p[0]) + $0.s[0] / 2 }.max() ?? 0
            set.x = -min(stage == "grown" ? 0.8 : 0.6, max(0, half - 1 - abs(pivot.x + tip.x)))
            // 목 털도 머리 칸이라 털이 풍성한 종은 머리 밑이 턱보다 훨씬 낮다. 그럴 때는 눈에서 턱을 잡는다.
            let chin = max(head.lo.y, eyeLow - 2.5)
            // 꼬마와 아기는 앞다리가 짧아 배 아래에서 토막처럼 나온다. 어깨를 턱 밑까지 올려 팔이 비스듬히 보이게 한다.
            if stage != "grown" { set.y = min(stage == "baby" ? 1.3 : 0.8, max(0, chin - (stage == "baby" ? 0 : 0.6) - pivot.y)) }
            if squat { set = SIMD3(set.x - 0.3, 1.8, 0) }
            // 어른 웰시코기도 다리가 짧아 팔이 노트북 뒤에 숨었다. 고개를 조금 들고 어깨를 턱 밑까지 올린다.
            if stage == "grown", simd_length(paw.wrist) < 5 {
                set.y = 1.6
                raise = 0.6
            }
            let long = simd_length(SIMD2(paw.wrist.y, paw.wrist.z))
            // 짧은 팔은 너비가 길이와 비슷해 뭉툭해 보이므로 가늘게 한다.
            slim = SIMD2(long < 5 ? 0.85 : 1, long < 5 ? 1 : 1.2)
            let from = pivot + set + SIMD3(paw.wrist.x * slim.x, 0, 0)
            settleHands(from.x)
            func far(_ side: Float) -> Float {
                origin = SIMD3(-near * 0.2 - aside, floor, near)
                return simd_length(place(side * grip + aside, floor + height + 0.6 * scale + paw.depth * girth, inset + pawRow(side) * scale) - SIMD3(from.x * -side, from.y, from.z))
            }
            // 꼬마와 아기는 노트북을 배 앞으로 당긴다. 멀리 두면 짧은 팔이 닿지 않아 손이 노트북 앞 모서리에 걸린다(2026-12-25).
            if stage != "grown" {
                let belly = max(body.hi.z, worn ?? -.infinity)
                near = min(near, max(belly, pivot.z - 0.2) + 0.4)
                while max(far(-1), far(1)) > most, near > belly + 0.7 { near -= 0.1 }
            }
            while min(far(-1), far(1)) < long * 1.04, near < head.hi.z + 6 { near += 0.1 }
        } else if upright, !low {
            settleHands(pivot.x + tip.x)
            if manner == .slam { near = max(body.hi.z, worn ?? -.infinity) + 0.4 }
        }

        if height > 0 {
            chair = max(0, (stage == "little" ? 4.2 : 5.68) - height)
            var seat = Box()
            for cell in model.cells where cell.p[1] - cell.s[1] / 2 < floor + 2.5 && !["head", "tail", "armL", "armR"].contains(cell.part) {
                let p = SIMD3(cell.p[0], cell.p[1], cell.p[2]), h = SIMD3(cell.s[0], cell.s[1], cell.s[2]) / 2
                seat.lo = simd_min(seat.lo, p - h)
                seat.hi = simd_max(seat.hi, p + h)
            }
            (seatLo, seatHi) = (seat.lo, seat.hi)
        }

        // 옆으로 벌어진 앞지느러미(물범)는 노트북 양옆 상판을 찰싹 친다. 그만큼 상을 넓힌다.
        let slaps = !upright && !low
        // 거북의 상은 더 넓히면 창 밖으로 나간다. 노트북이 커진 만큼 양옆을 줄인다.
        width = under ? min(16.7, laptop + 5.6) : laptop + (peeks ? 4.3 : slaps ? 5.6 : 2.4)
        // 책상은 꼬리 쪽이 넓다. 나중에 장식품(너비 3칸, 높이 4칸까지)을 하나 놓을 자리이고, 비어 있어도 처음부터 넓게 둔다(사용자 결정, 2026-12-25).
        // 노트북에서 상 끝까지 어른은 9칸, 꼬마는 6칸쯤 비운다. 5칸쯤이던 때는 장식품을 놓으면 꽉 찼다(사용자 요청, 2026-12-26).
        // 노트북 옆을 치는 지느러미는 그만큼 자리를 더 비운다.
        if manner != .slam { room = (stage == "little" ? 5 : 7.8) + (under || slaps ? 0.6 : 0) }
        // 노트북만 돌려 놓는 상(under)은 앞으로 나온 모서리까지 받친다.
        depth = PetDesk.laptopDepth * scale + inset + (under ? laptop / 2 * sin(laptopTwist) + 1.3 : 1.9)
        leg = manner == .poke ? 0.7 : 0.9
        // 어른 거북의 상은 창에 꽉 차서, 돌아앉으며 펴는 동안에도 오른쪽 끝이 잘리지 않게 왼쪽으로 조금 옮긴다.
        origin = SIMD3(under ? (stage == "little" ? 0 : -0.8) : -near * 0.2 - aside, floor, near)
        guard arm != nil else { return }

        let surface = floor + height, k = scale, thick = upright ? (arm.map { $0.hi.x - $0.lo.x } ?? 0) / 2 : 0.6
        if let paw, soft || low { tip = paw.wrist }
        var limb = Limb(shoulder: pivot, tip: tip)
        limb.wrist = paw?.wrist
        // 손목까지만 재면 팔이 발 두께만큼 짧아지므로, 다리가 짧은 웰시코기도 자판에 닿게 그만큼 더 늘인다.
        if soft, let paw {
            limb.stretch = most / limb.length
            limb.cuff = paw.cuff
            limb.slim = slim
            limb.shift = set
        } else if upright, manner == .slam {
            // 아기 도마뱀은 팔이 짧아 바닥에 놓인 자판에 닿지 않으므로 어깨를 조금 내린다.
            limb.shift.y = -0.5
            limb.stretch = 1.5
        }
        if low {
            // 어깨를 얼굴 옆으로 당겨 두 앞발로 자판을 친다. 제자리에 두면 상 양옆만 두드려 노트북을 치는 것으로 보이지 않았다(사용자 의견, 2026-12-23).
            limb = lying(pivot: pivot, tip: tip, side: -1, cells: model.cells, laptop: laptop, thick: thick)
        } else if slaps {
            // 넓은 노트북 옆까지 짧은 지느러미가 닿게 어깨를 조금 앞으로 옮긴다.
            if peeks { limb.shift = SIMD3(-0.5, 0, 1.3) }
            limb.press = place(-(laptop / 2 + 0.9), surface + 0.35, inset + 1.0 * k)
            limb.hover = spread(from: pivot + limb.shift, side: -1, reach: reach, over: limb.press.y)
            limb.ready = limb.hover
            limb.hold = limb.press + SIMD3(0, 0.1, 0)
        } else {
            let y = surface + 0.6 * k + (soft ? paw!.depth * girth : stage == "grown" ? 1.1 : 0.9)
            limb.press = place(aside - grip, y, inset + pawRow(-1) * k)
            limb.hold = limb.press + SIMD3(0, 0.25, 0)
        }
        left = limb
        // 오른손은 거울상이지만 책상이 비스듬하므로 닿는 곳은 따로 잡는다.
        let mirror = SIMD3<Float>(-1, 1, 1)
        var other = Limb(shoulder: pivot * mirror, tip: tip * mirror)
        other.wrist = limb.wrist.map { $0 * mirror }
        other.stretch = limb.stretch
        other.cuff = limb.cuff
        other.slim = limb.slim
        other.shift = limb.shift * mirror
        if low {
            other = lying(pivot: pivot * mirror, tip: tip * mirror, side: 1, cells: model.cells, laptop: laptop, thick: thick)
        } else if slaps {
            // 비스듬한 책상에서 오른쪽은 뚜껑 뒤로 숨으므로 더 바깥, 더 앞을 친다.
            other.press = place(laptop / 2 + 1.4, surface + 0.35, inset + 2.2 * k)
            other.hover = spread(from: pivot * mirror + other.shift, side: 1, reach: reach, over: other.press.y)
            other.ready = other.hover
            other.hold = other.press + SIMD3(0, 0.1, 0)
        } else {
            other.press = place(aside + grip, limb.press.y, inset + pawRow(1) * k)
            other.hold = other.press + SIMD3(0, 0.25, 0)
        }
        right = other
        let level = soft || low
        left = rested(left, cells: model.cells.filter { $0.part == "armL" }, level: level)
        right = rested(right, cells: model.cells.filter { $0.part == "armR" }, level: level)
        guard upright, !low else { return }
        // 앞발이 뚜껑 위로 1칸쯤 보이는 높이. 어깨보다 반 칸 위까지다. 칠 때는 이보다 낮게 든다(lifted).
        func lift(_ limb: Limb?, _ side: Float) -> Float {
            guard let limb else { return 0 }
            let edge = place(aside + side * grip, surface + (0.45 + 3.46 * lid) * k, inset + (3.8 + 1.3 * lid) * k)
            let above = seen(edge.y, edge.z) + (soft ? 0.5 : 0.2)
            return max(reach * 0.42, min(root(limb).y + 0.5, (above + limb.press.z * sin(Self.tilt)) / cos(Self.tilt)) - limb.press.y)
        }
        left = lifted(left, by: lift(left, -1))
        right = lifted(right, by: lift(right, 1))
    }

    // 손바닥이 자판 위에 떠 있으면 닿을 때까지 손을 내린다. 앞발 두께가 종마다 달라 같은 높이로 두면
    // 앞발이 가는 도마뱀과 러시안블루는 허공을 쳤다(사용자 의견, 2026-12-24). 든 손의 높이는 그대로라 그만큼 크게 움직인다.
    // level이 false면(도마뱀) 손을 바닥과 나란히 펴지 않고 팔을 따라 기울인 채 얹는다.
    private func rested(_ limb: Limb?, cells: [VoxelModel.Cell], level: Bool) -> Limb? {
        guard var limb else { return nil }
        func settle(_ limb: inout Limb) { if !level, paw != nil { limb.palm = PetDeskMotion.aim(limb, at: limb.press, girth: girth).turn } }
        settle(&limb)
        var best = limb
        // 팔이 짧아 내려도 닿지 않으면(아기 도마뱀) 손을 자판 앞쪽으로 조금씩 당긴다.
        for pull in 0..<6 {
            best = limb
            best.press.z -= Float(pull) * 0.3
            settle(&best)
            for _ in 0..<4 {
                let gap = gap(best, at: best.press, cells: cells)
                guard gap > 0 else { break }
                best.press.y -= gap + 0.1
                settle(&best)
            }
            if gap(best, at: best.press, cells: cells) <= 0.1 { break }
        }
        guard best.press != limb.press else { return limb }
        best.hold = limb.hold + best.press - limb.press
        // 팔은 한도(stretch)까지만 늘어난다. 그보다 먼 곳을 겨누면 손이 내려오다 말고 멈춰 보인다.
        let from = root(best), most = best.length * best.stretch
        func within(_ spot: SIMD3<Float>) -> SIMD3<Float> {
            simd_length(spot - from) > most ? from + simd_normalize(spot - from) * most : spot
        }
        best.press = within(best.press)
        best.hold = within(best.hold)
        settle(&best)
        return best
    }

    // 든 손은 자판 위로 곧장 올린 자리다. 어깨를 축으로 바깥으로 벌리며 들었더니 두 팔이 양옆으로 벌어져 보였다(사용자 의견, 2026-12-25).
    private func lifted(_ limb: Limb?, by height: Float) -> Limb? {
        guard var limb else { return nil }
        // 칠 때는 0.7배만 든다(사용자 의견, 2026-12-26). 발끝은 뚜껑 끝에 걸리고 움직이는 팔이 보인다. 0.5배는 친 손과 든 손이 거의 같아 보인다.
        limb.hover = limb.press + SIMD3(0, height * 0.7, 0)
        // 노트북이 열리는 동안 기다리는 자리. 뚜껑에 닿지 않게 다 든다.
        limb.ready = SIMD3(limb.hover.x, limb.press.y + height, min(limb.hover.z, origin.z + inset - 1.9))
        return limb
    }

    // 앉은 물범이 든 지느러미. 앞으로 들면 어두운 밑면이 정면을 봐서 옆으로 펼치며 든다(2026-12-25).
    // 어깨가 낮은 하프물범은 상 아래로 내려가지 않게 상보다 위로 든다.
    private func spread(from shoulder: SIMD3<Float>, side: Float, reach: Float, over surface: Float) -> SIMD3<Float> {
        var hand = shoulder + simd_normalize(SIMD3(side * 0.9, -0.2, 0.35)) * reach
        hand.y = max(hand.y, surface + 1.6)
        return hand
    }

    // 손을 at에 두었을 때 앞발의 가장 낮은 곳이 자판 윗면에서 뜬 높이. 상 위에 있는 칸만 본다.
    func gap(_ limb: Limb, at hand: SIMD3<Float>, cells: [VoxelModel.Cell]) -> Float {
        let low = corners(limb, at: hand, cells: cells).filter { $0.z > origin.z + inset - 0.2 }.map(\.y).min()
        return low.map { $0 - (floor + height + 0.6 * scale) } ?? 0
    }

    // 손을 at에 두었을 때 팔과 앞발을 이루는 칸의 모서리
    func corners(_ limb: Limb, at hand: SIMD3<Float>, cells: [VoxelModel.Cell]) -> [SIMD3<Float>] {
        let arm = PetDeskMotion.aim(limb, at: hand, girth: girth), from = limb.shoulder + limb.shift + arm.nudge
        return cells.flatMap { cell in
            (0..<8).map { corner in
                let half = SIMD3(cell.s[0] * (corner & 1 == 0 ? -0.5 : 0.5), cell.s[1] * (corner & 2 == 0 ? -0.5 : 0.5), cell.s[2] * (corner & 4 == 0 ? -0.5 : 0.5))
                let point = SIMD3(cell.p[0], cell.p[1], cell.p[2]) + half - limb.shoulder
                guard let wrist = limb.wrist, isPaw(cell) else { return from + arm.turn.act(point * arm.scale) }
                return from + arm.turn.act(wrist * arm.scale) + arm.slip + arm.paw.act((point - wrist) * girth * pawSize)
            }
        }
    }

    // 얼굴이 낮은 몸의 앞발. 노트북은 비스듬히 놓이므로 닿는 곳은 노트북을 따라 돌리고, 어깨는 거기에 닿을 만큼만 당긴다.
    private func lying(pivot: SIMD3<Float>, tip: SIMD3<Float>, side: Float, cells: [VoxelModel.Cell], laptop: Float, thick: Float) -> Limb {
        let c = cos(twist + laptopTwist), s = sin(twist + laptopTwist), x = side * laptop * 0.42, z = 1.3 * scale
        let press = SIMD3(origin.x + x * c + z * s, floor + height + 0.6 * scale + (paw?.depth ?? 0.5), origin.z + inset - x * s + z * c)
        let reach = simd_length(tip), high = press.y + (paw == nil ? min(1.2, reach * 0.3) : 0.9)
        // 어깨는 그 높이의 볼에 반쯤 묻는다. 머리에서 가장 넓은 곳에 맞추면 턱이 좁은 바다코끼리는 팔이 몸에서 떨어져 보였다(2026-12-25).
        let cheek = cells.filter { $0.part == "head" && abs($0.p[1] + raise - high) < 1.2 }.map { abs($0.p[0]) + $0.s[0] / 2 }.max() ?? 0
        let from = SIMD3(press.x + side * min(reach * 0.85, max(0, cheek + thick - 0.5 - abs(press.x))), high, press.z)
        let across = simd_length(SIMD2(from.x - press.x, from.y - press.y))
        let shoulder = SIMD3(from.x, from.y, press.z - sqrt(max(1, reach * reach * 1.4 - across * across)))
        var limb = Limb(shoulder: pivot, tip: tip)
        limb.shift = shoulder - pivot
        limb.press = press
        limb.hold = press + SIMD3(0, 0.2, 0)
        if paw != nil {
            // 육지거북은 뭉툭한 앞발을 든다. 팔이 짧아 어깨를 돌리는 것만으로는 거의 들리지 않는다.
            limb.wrist = tip
            limb.hover = press + SIMD3(side * 0.9, 1.2, 0)
            limb.ready = press + SIMD3(side * 2.5, 0.9, -2)
            return limb
        }
        // 납작한 지느러미는 얼굴 바깥으로 펼치며 든다. 앞으로 높이 들면 어두운 밑면이 정면을 봤다(2026-12-25).
        // 끝이 꺾인 지느러미(바다코끼리)는 높이 펼치면 V자로 꺾여 보여 낮게 든다.
        let bent = -tip.y / reach > 0.5
        limb.hover = shoulder + simd_normalize(SIMD3(side * (bent ? 0.6 : 0.75), bent ? -0.1 : 0.15, bent ? 0.8 : 0.6)) * reach * (bent ? 0.9 : 1)
        limb.ready = shoulder + simd_normalize(SIMD3(side, 0.15, 0.1)) * reach
        return limb
    }

    // 상 모서리 가운데를 원점으로 한 자리(가로 x, 앞 z)를 모델 좌표로 옮긴다.
    private func place(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> {
        let c = cos(twist), s = sin(twist)
        return SIMD3(origin.x + x * c + z * s, y, origin.z - x * s + z * c)
    }
}

// 책상과 노트북의 색. 나중에 책상을 아이템으로 내면 이 값만 갈아 끼운다.
struct PetDeskStyle {
    var top = 0xDCB98F, edge = 0xA87C50, front = 0xCFA679, gap = 0x94693F, leg = 0xB98F63, foot = 0xEBDCC0, knob = 0xF4EBD6, mat = 0x8C9E8B
    var shell = 0xC9CED6, tray = 0x3A3F48, keys = 0xE9ECF1, pad = 0xB4BAC4
    static let desk = PetDeskStyle()
}

final class PetDesk {
    static let nodeName = "desk"
    static let laptopWidth: Float = 7.6
    static let laptopDepth: Float = 3.9
    // 자판 한 칸의 너비와 줄 사이
    static let pitch: Float = (laptopWidth - 1) / 8
    static let rowGap: Float = 0.65
    // 뚜껑 각도(x축). 닫으면 자판 위에 눕고, 열면 뒤로 젖혀 선다.
    static let closed: CGFloat = -1.5
    static let open: CGFloat = 0.36
    // 화면에서 펫 쪽으로 비추는 푸르스름한 빛의 세기.
    static let glow: CGFloat = 200

    let plan: PetDeskPlan
    let node = SCNNode()
    // 책상이 보는 쪽(오른쪽 1, 왼쪽 -1). 몸을 거울상으로 뒤집지 않는 거북이 왼쪽을 볼 때만 -1이다.
    var side: CGFloat = 1
    let laptop = SCNNode()
    let lid = SCNNode()
    let light = SCNNode()
    private var lines: [SCNNode] = []
    // 칠 때마다 떨리는 뚜껑
    private var shake = PetSpring()
    // 뚜껑의 얼라 알에 겹쳐 둔 불빛과 그 밝기(0에서 1). 칠수록 은은하게 밝아지고 멈추면 옅어진다(EOLLA-416).
    private let egg = SCNNode()
    private var warmth: CGFloat = 0
    private var warmedAt: CFTimeInterval = 0
    private static let lineLength: CGFloat = 5.6

    init(plan: PetDeskPlan) {
        self.plan = plan
        let style = PetDeskStyle.desk
        node.name = Self.nodeName
        node.simdPosition = plan.origin
        node.eulerAngles.y = CGFloat(plan.twist)
        if plan.height > 0 {
            // 몸과 노트북은 앉은 높이를 원점으로 두고, 책상 다리와 의자만 그 아래로 내려간다.
            let table = table(style).flattenedClone()
            table.position.y = -CGFloat(plan.chair)
            node.addChildNode(table)
            if plan.chair > 0 { node.addChildNode(seat(style)) }
        }
        let k = CGFloat(plan.scale)
        laptop.position = SCNVector3(0, CGFloat(plan.height), CGFloat(plan.inset))
        laptop.eulerAngles.y = CGFloat(plan.laptopTwist)
        laptop.scale = SCNVector3(k, k, k)
        node.addChildNode(laptop)
        let w = CGFloat(Self.laptopWidth), d = CGFloat(Self.laptopDepth)
        let base = SCNNode()
        add(to: base, color: style.shell, size: (w, 0.5, d), at: (0, 0.25, d / 2))
        // 노트북 밑에 매트를 깔아 상판과 나눈다. 여백은 노트북 크기와 상관없이 왼쪽 0.6칸, 오른쪽 1.3칸, 앞 1칸, 뒤 0.3칸이다. 바닥에 놓는 아기에게는 없다.
        if plan.height > 0 { add(to: base, color: style.mat, size: (w + 1.9 / k, 0.12, d + 1.3 / k), at: (0.35 / k, 0.06, d / 2 + 0.35 / k)) }
        add(to: base, color: style.tray, size: (w - 0.8, 0.06, 2.1), at: (0, 0.53, 2.35))
        add(to: base, color: style.pad, size: (2.4, 0.05, 0.9), at: (0, 0.52, 0.65))
        for row in 0..<3 {
            for column in 0..<8 {
                let pitch = CGFloat(Self.pitch)
                add(to: base, color: style.keys, size: (pitch - 0.16, 0.22, 0.5), at: ((CGFloat(column) - 3.5) * pitch, 0.64, 1.7 + CGFloat(row) * CGFloat(Self.rowGap)))
            }
        }
        laptop.addChildNode(base.flattenedClone())

        // 뚜껑은 경첩을 원점으로 둔다. 바깥판은 보는 사람 쪽(+z), 화면은 펫 쪽(-z)이다.
        lid.position = SCNVector3(0, 0.45, d - 0.1)
        lid.scale.y = CGFloat(plan.lid)
        lid.eulerAngles.x = Self.closed
        let shell = SCNNode()
        add(to: shell, color: style.shell, size: (w, 3.7, 0.35), at: (0, 1.85, 0.18))
        // 뚜껑 바깥에는 상표 대신 얼라 알 스티커를 붙인다(메뉴 막대 아이콘과 같은 알).
        for (row, width) in [0.55, 0.95, 1.15, 1.15, 0.95].enumerated() {
            add(to: shell, color: 0xF4EBD6, size: (width * 1.2, 0.32, 0.06), at: (0, 2.5 - CGFloat(row) * 0.32, 0.38))
        }
        add(to: shell, color: 0xC9B48A, size: (0.24, 0.24, 0.05), at: (0.3, 2.0, 0.4))
        add(to: shell, color: 0xC9B48A, size: (0.17, 0.17, 0.05), at: (-0.25, 1.55, 0.4))
        lid.addChildNode(shell.flattenedClone())
        for (row, width) in [0.55, 0.95, 1.15, 1.15, 0.95].enumerated() {
            let piece = SCNNode(geometry: SCNBox(width: width * 1.2, height: 0.32, length: 0.06, chamferRadius: 0))
            piece.geometry?.materials = [Self.lit]
            piece.position = SCNVector3(0, 2.5 - CGFloat(row) * 0.32, 0.43)
            egg.addChildNode(piece)
        }
        let halo = SCNNode(geometry: SCNPlane(width: 4.4, height: 3.5))
        halo.geometry?.materials = [Self.halo]
        halo.position = SCNVector3(0, 1.86, 0.4)
        egg.addChildNode(halo)
        egg.isHidden = true
        lid.addChildNode(egg)
        let screen = Self.box(size: (w - 0.6, 3.2, 0.05), color: 0x1B2236, glow: 0x0E1426)
        screen.position = SCNVector3(0, 1.9, -0.02)
        lid.addChildNode(screen)
        // 화면의 코드 줄. 왼쪽 끝을 축으로 두어 길이만 바꾼다.
        for (index, color) in [0x7FE0A8, 0xF6C35B, 0x8FB8FF, 0xF08A8A, 0x7FE0A8].enumerated() {
            let line = Self.box(size: (Self.lineLength, 0.3, 0.05), color: color, glow: color)
            line.pivot = SCNMatrix4MakeTranslation(Self.lineLength / 2, 0, 0)
            line.position = SCNVector3(Self.lineLength / 2, 3.1 - CGFloat(index) * 0.58, -0.07)
            line.scale.x = .random(in: 0.3...0.95)
            lid.addChildNode(line)
            lines.append(line)
        }
        laptop.addChildNode(lid)

        // 점광원(국소 조명)을 쓰면 SceneKit 셰이더가 u_lightIndicesBuffer를 묶지 않은 채 그려
        // 디버그 실행의 Metal 검증에서 멈추므로 방향광만 쓴다(EOLLA-69). 펫(petMask)만 비춘다.
        light.light = SCNLight()
        light.light?.type = .directional
        light.light?.color = NSColor(srgbRed: 0.68, green: 0.82, blue: 1, alpha: 1)
        light.light?.intensity = 0
        light.position = SCNVector3(0, 2.6, 2)
        light.look(at: SCNVector3(0, 1.8, -4))
        laptop.addChildNode(light)
        // 조명은 받되 클릭 판정에서는 빠진다(음식과 같다). 책상 위를 눌러도 뒤에 있는 창이 받는다.
        node.enumerateHierarchy { child, _ in child.categoryBitMask = PetEffects.foodMask }
        light.light?.categoryBitMask = PetEffects.petMask
    }

    // 책상. 모서리를 깎은 도톰한 상판 밑에 짙은 테를 둘러 떠 보이게 하고, 다리는 안으로 들여 밝은 발을 신긴다(사용자 요청, 2026-12-26).
    // 넓게 비운 장식품 자리 밑에는 서랍장을 두어 비어 있어도 허전하지 않다. 서랍은 어른이 두 칸, 꼬마가 한 칸이다.
    private func table(_ style: PetDeskStyle) -> SCNNode {
        let table = SCNNode(), h = CGFloat(plan.height + plan.chair), d = CGFloat(plan.depth), leg = CGFloat(plan.leg)
        let left = -CGFloat(plan.width) / 2, right = CGFloat(plan.width / 2 + plan.room), w = right - left, middle = (left + right) / 2
        let board: CGFloat = 0.8, band: CGFloat = 0.24, cut: CGFloat = 0.6
        add(to: table, color: style.top, size: (w - 2 * cut, board, d), at: (middle, h - board / 2, d / 2))
        for x in [left + cut / 2, right - cut / 2] { add(to: table, color: style.top, size: (cut, board, d - 2 * cut), at: (x, h - board / 2, d / 2)) }
        add(to: table, color: style.edge, size: (w - 0.7, band, d - 0.7), at: (middle, h - board - band / 2, d / 2))
        let under = h - board - band, foot: CGFloat = 0.4
        let box = min(CGFloat(plan.room) - 0.6, 5.8), x = right - 0.6 - box / 2, tall = under - foot, front = d - 0.55
        // 손잡이는 얼라 알 색이다.
        let drawers = plan.manner == .poke ? 1 : 2, each = tall / CGFloat(drawers)
        add(to: table, color: style.leg, size: (box, tall, front - 0.4), at: (x, foot + tall / 2, (front + 0.4) / 2))
        for index in 0..<drawers {
            let y = foot + each * (CGFloat(index) + 0.5)
            add(to: table, color: style.gap, size: (box - 0.3, each - 0.16, 0.06), at: (x, y, front + 0.02))
            add(to: table, color: style.front, size: (box - 0.5, each - 0.34, 0.14), at: (x, y, front + 0.06))
            add(to: table, color: style.knob, size: (0.9, min(0.4, each * 0.36), 0.3), at: (x, y, front + 0.2))
        }
        for side in [x - box / 2 + 0.45, x + box / 2 - 0.45] { for z in [0.85, front - 0.45] { add(to: table, color: style.foot, size: (0.7, foot, 0.7), at: (side, foot / 2, z)) } }
        for z in [leg / 2 + 0.5, d - leg / 2 - 0.5] {
            let x = left + leg / 2 + 0.5
            add(to: table, color: style.leg, size: (leg, tall, leg), at: (x, foot + tall / 2, z))
            add(to: table, color: style.foot, size: (leg - 0.16, foot, leg - 0.16), at: (x, foot / 2, z))
        }
        return table
    }

    // 의자. 노트북 매트와 같은 색 방석 밑에 짧은 다리 넷을 둔다. 몸은 정면을 보고 앉으므로 비스듬한 책상을 따라 돌리지 않는다.
    private func seat(_ style: PetDeskStyle) -> SCNNode {
        let seat = SCNNode(), h = CGFloat(plan.chair), lo = plan.seatLo, hi = plan.seatHi
        // 앞은 책상과 겹치지 않게 책상 앞에서 멈춘다.
        let w = CGFloat(hi.x - lo.x) * 0.86, d = CGFloat(min(hi.z, plan.origin.z - 0.3) - lo.z)
        let x = CGFloat(lo.x + hi.x) / 2, z = CGFloat(lo.z) + d / 2, top = CGFloat(plan.origin.y)
        let pad = min(1.1, h * 0.4), rim = min(0.6, h * 0.2), cut: CGFloat = 0.6, leg = h - pad - rim
        for (wide, deep) in [(w - 2 * cut, d), (w, d - 2 * cut)] { add(to: seat, color: style.mat, size: (wide, pad, deep), at: (x, top - pad / 2, z)) }
        add(to: seat, color: style.leg, size: (w - 1.2, rim, d - 1.2), at: (x, top - pad - rim / 2, z))
        for side in [-1.0, 1] {
            for end in [-1.0, 1] {
                add(to: seat, color: style.leg, size: (1.1, leg, 1.1), at: (x + side * (w / 2 - 1.4), top - h + leg / 2, z + end * (d / 2 - 1.4)))
            }
        }
        let flat = seat.flattenedClone()
        flat.simdTransform = node.simdTransform.inverse
        return flat
    }

    // 칠 때마다 맨 윗줄이 길어지고, 다 차면 줄이 하나씩 내려간다.
    func scribble() {
        guard let first = lines.first else { return }
        let next = first.scale.x + 0.09
        guard next > 1 else { first.scale.x = next; return }
        for index in lines.indices.dropFirst().reversed() { lines[index].scale.x = lines[index - 1].scale.x }
        first.scale.x = 0.08
    }

    // 치면 뚜껑이 살짝 떨렸다 멎는다. 보는 사람에게는 자판보다 뚜껑이 크게 보여서 부딪힌 느낌이 여기서 난다.
    func knock(_ force: Float) { shake.velocity += CGFloat(force) * 5 }

    func stepLid(dt: CGFloat) {
        guard shake.velocity != 0, !lid.hasActions else { return }
        shake.step(to: 0, response: 0.15, bounce: 0.62, dt: dt)
        if abs(shake.value) < 0.001, abs(shake.velocity) < 0.03 { shake = PetSpring() }
        lid.eulerAngles.x = Self.open + shake.value
    }

    // 누른 키 수만큼 알을 밝힌다. 다 밝아지면 더 밝아지지 않는다.
    func warm(_ count: Int, at now: CFTimeInterval) {
        for _ in 0..<count { warmth = min(1, warmth + 0.42 * (1.05 - warmth)) }
        warmedAt = now
    }

    func stepEgg(_ now: CFTimeInterval, dt: CGFloat) {
        guard warmth > 0 else { return }
        warmth *= exp(-dt / (now - warmedAt < 0.5 ? 0.9 : 0.55))
        if warmth < 0.01 { warmth = 0 }
        egg.opacity = warmth
        egg.isHidden = warmth == 0
    }

    // 화면 불빛을 천천히 켜고 끈다. 졸면 꺼지고 깨면 켜진다.
    func shine(_ on: Bool, seconds: Double, after wait: Double = 0) {
        let from = light.light?.intensity ?? 0, to = on ? Self.glow : 0
        light.runAction(.sequence([.wait(duration: wait), .customAction(duration: seconds) { node, elapsed in
            node.light?.intensity = from + (to - from) * min(1, elapsed / CGFloat(seconds))
        }]), forKey: "shine")
    }

    private func add(to parent: SCNNode, color: Int, size: (CGFloat, CGFloat, CGFloat), at position: (CGFloat, CGFloat, CGFloat)) {
        let node = Self.box(size: size, color: color)
        node.position = SCNVector3(position.0, position.1, position.2)
        parent.addChildNode(node)
    }

    private static let lit: SCNMaterial = {
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = rgb(0xFFF1CF)
        return material
    }()
    // 알 둘레로 번지는 빛. 가장자리가 보이지 않게 끝으로 갈수록 천천히 옅어진다.
    private static let halo: SCNMaterial = {
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.writesToDepthBuffer = false
        material.diffuse.contents = NSImage(size: CGSize(width: 128, height: 128), flipped: false) { rect in
            let color = rgb(0xFFE2A8)
            NSGradient(colors: [0.6, 0.2, 0.04, 0].map { color.withAlphaComponent($0) }, atLocations: [0, 0.4, 0.75, 1], colorSpace: .sRGB)?
                .draw(in: NSBezierPath(ovalIn: rect), relativeCenterPosition: .zero)
            return true
        }
        return material
    }()

    private static var materials: [String: SCNMaterial] = [:]

    private static func box(size: (CGFloat, CGFloat, CGFloat), color: Int, glow: Int? = nil) -> SCNNode {
        let key = "\(color) \(glow ?? -1)"
        let material = materials[key] ?? {
            let material = SCNMaterial()
            material.lightingModel = .lambert
            material.diffuse.contents = rgb(color)
            if let glow { material.emission.contents = rgb(glow) }
            return material
        }()
        materials[key] = material
        let box = SCNBox(width: size.0, height: size.1, length: size.2, chamferRadius: 0)
        box.materials = [material]
        return SCNNode(geometry: box)
    }

    private static func rgb(_ value: Int) -> NSColor {
        NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255, blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}

// 감쇠 스프링. response는 목표에 닿기까지의 시간(초), bounce는 넘쳤다 돌아오는 정도다(0이면 넘치지 않는다).
// 목표가 도중에 바뀌어도 속도가 이어져, 치다 멈추거나 다시 칠 때 고개와 몸이 꺾이지 않는다.
struct PetSpring {
    var value: CGFloat = 0
    var velocity: CGFloat = 0
    mutating func step(to goal: CGFloat, response: CGFloat, bounce: CGFloat, dt: CGFloat) {
        let omega = 2 * .pi / response, damping = 2 * (1 - bounce) * omega
        // 한 프레임이 길어도(15장) 튀지 않게 잘게 나눠 푼다.
        let steps = max(1, Int((dt * 240).rounded(.up))), h = dt / CGFloat(steps)
        for _ in 0..<steps {
            velocity += (omega * omega * (goal - value) - damping * velocity) * h
            value += velocity * h
        }
    }

    // 손처럼 세 방향을 함께 움직일 때 쓴다.
    static func move(_ value: inout SIMD3<Float>, _ velocity: inout SIMD3<Float>, to goal: SIMD3<Float>, response: CGFloat, bounce: CGFloat, dt: CGFloat) {
        let omega = Float(2 * .pi / response), damping = Float(2 * (1 - bounce)) * omega
        let steps = max(1, Int((dt * 240).rounded(.up))), h = Float(dt) / Float(steps)
        for _ in 0..<steps {
            velocity += (omega * omega * (goal - value) - damping * velocity) * h
            value += velocity * h
        }
    }

    // SCNAction에 쓸 스프링 곡선(0에서 1). 끝에서 정확히 1이 되게 남은 차이를 고르게 나눈다.
    static func curve(response: CGFloat, bounce: CGFloat, seconds: CGFloat) -> SCNActionTimingFunction {
        var spring = PetSpring(), values: [Float] = [0]
        for _ in 0..<60 { spring.step(to: 1, response: response, bounce: bounce, dt: seconds / 60); values.append(Float(spring.value)) }
        let miss = 1 - values[60]
        return { x in
            let at = max(0, min(1, x)) * 60, i = min(59, Int(at))
            return values[i] + (values[i + 1] - values[i]) * (at - Float(i)) + miss * max(0, min(1, x))
        }
    }
}

// 0에서 1 사이를 정한 시간에 오가는 세기. 멈춰 있다 출발하면 처음과 끝이 부드럽다(smoothstep).
// 가던 중에 되돌리면 그때 값과 빠르기에서 이어 돌아선다. 빠르기를 버리면 한 프레임에 얼어붙거나 뒤로 꺾여 튄다(EOLLA-355).
struct PetBlend {
    private(set) var value: CGFloat = 0
    private var speed: CGFloat = 0
    private var goal: CGFloat = 0
    // 방향을 바꾼 때의 값과 빠르기
    private(set) var from: (value: CGFloat, speed: CGFloat) = (0, 0)
    private var x: CGFloat = 1

    mutating func step(to goal: CGFloat, seconds: CGFloat, dt: CGFloat) {
        if goal != self.goal {
            self.goal = goal
            from = (value, speed)
            x = 0
        }
        guard x < 1, dt > 0 else { return }
        let before = value
        x = min(1, x + dt / seconds)
        value = min(1, max(0, Self.curve(from.value, to: goal, speed: from.speed * seconds, x)))
        speed = x < 1 ? (value - before) / dt : 0
    }

    // from에서 goal까지 가는 길. x는 지난 시간의 비율(0에서 1), speed는 출발할 때의 빠르기(걸릴 시간 동안 갈 거리)다.
    static func curve(_ from: CGFloat, to goal: CGFloat, speed: CGFloat, _ x: CGFloat) -> CGFloat {
        let u = min(1, max(0, x))
        return from + (goal - from) * u * u * (3 - 2 * u) + speed * u * (1 - u) * (1 - u)
    }
}

// 아직 손으로 보여 주지 않은 키 수. 몰아 치면 잠깐 밀렸다가 따라잡는다.
// 셋까지만 쌓아 손이 자판보다 0.2초 넘게 늦지 않게 한다.
struct PetDeskKeys {
    var pending = 0
    // 꾹 누른 키는 시스템이 정한 시간만큼 기다렸다가 정한 간격으로 다시 들어온다. 어떤 키인지는 몰라도 이 박자로 알아본다.
    var delay = NSEvent.keyRepeatDelay
    var interval = NSEvent.keyRepeatInterval
    private var chain = 0
    private var lastAt: CFTimeInterval = -100
    private var recent: [CFTimeInterval] = []
    private(set) var held = false

    // 칠 것이 남았으면 true.
    mutating func tick(_ count: Int, at now: CFTimeInterval) -> Bool {
        recent.removeAll { now - $0 > 0.5 }
        if count > 0 {
            let gap = now - lastAt
            if chain > 0, abs(gap / Double(count) - interval) < 0.022 { chain += 1 } else { chain = abs(gap - delay) < 0.04 ? 1 : 0 }
            lastAt = now
            recent.append(contentsOf: repeatElement(now, count: count))
        }
        // 1초에 28번 넘게 들어와도 손으로 친 것이 아니다.
        held = now - lastAt < max(0.12, interval + 0.08) && (chain >= 4 || recent.count >= 14)
        pending = held ? 0 : min(3, pending + count)
        return pending > 0
    }
}

// 누른 키에 맞춰 움직이는 손, 고개, 몸. 장면(PetSceneController.sitPose)이 프레임마다 step을 부르고 값을 부위에 넣는다.
struct PetDeskMotion {
    struct Arm {
        var turn = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        var scale = SIMD3<Float>(repeating: 1)
        // 앞발의 배율. 팔은 너비와 두께를 따로 바꾸므로 발은 이 값을 쓴다.
        var thick: Float = 1
        // 둥근 앞발이 몸을 기준으로 보는 방향. 팔이 어디를 향하든 손바닥은 아래를 본다.
        var paw = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        // 팔이 누울수록 발을 위와 뒤로 당겨 팔 끝을 덮는다. 그러지 않으면 팔 끝 단면이 발 옆에 어두운 네모로 보인다.
        var slip = SIMD3<Float>.zero
        // 가운데 줄을 축으로 돌리느라 팔을 옮긴 거리
        var nudge = SIMD3<Float>.zero
    }
    struct Pose {
        var head = SCNVector3Zero
        var left = Arm()
        var right = Arm()
        // 몸의 높이와 기울기(x 앞뒤, z 좌우), 꼬리
        var lift: CGFloat = 0
        var lean = SCNVector3Zero
        var tail: CGFloat = 0
        // 한참 치다 멈춘 순간 한 번 true. 장면이 눈을 깜빡인다.
        var blink = false
    }

    let plan: PetDeskPlan
    private(set) var lastStrike: CFTimeInterval = -100
    private var strikes: [CFTimeInterval] = []
    // 지금 치는 손(0 왼손, 1 오른손)과 떼는 시각
    private(set) var hand = 0
    private var heldAt: CFTimeInterval = -100
    private(set) var downUntil: CFTimeInterval = 0
    private(set) var hands: [SIMD3<Float>]
    private var speeds = [SIMD3<Float>](repeating: .zero, count: 2)
    // 이번 타의 세기(튀어 오르는 높이)와, 요즘 타 사이 시간. 빨리 칠수록 짧게 튄다.
    private(set) var force: Float = 1
    private var tempo: CFTimeInterval = 0.3
    // 뚜껑이 다 열리는 시각. 그때까지는 손을 비켜 둔다.
    private var openAt: CFTimeInterval = -100
    // 졸다가 깬 시각
    private var asleep = false
    private var wokeAt: CFTimeInterval = -100
    private var headX = PetSpring(), headZ = PetSpring(), lift = PetSpring()
    // 손목을 꺾은 정도(라디안). 양수면 발끝이 아래로 처진다.
    private var wrists = [PetSpring(), PetSpring()]
    private var leanX = PetSpring(), leanZ = PetSpring(), tail = PetSpring()
    // 몸통을 옮긴 시각과 쪽(1 왼쪽, -1 오른쪽), 다음에 옮기기까지의 시간
    private var swayAt: CFTimeInterval = -100
    private var swaySide: CGFloat = 1
    private var swayFor: CFTimeInterval = 0.6
    // 쉬었다 치는 첫 타의 시각. 이때만 몸을 싣는다.
    private var firstAt: CFTimeInterval = -100
    // 쉬는 동안 화면을 읽는 고개. 위에서 아래로 몇 번에 걸쳐 숙이고 다시 든다. 길이를 매번 다르게 해 시계추처럼 보이지 않게 한다.
    private var gaze = SCNVector3(0.1, 0, 0)
    private var line = 0
    private var gazeAt: CFTimeInterval = 0
    private var nextGaze: CFTimeInterval = 0
    private var typed = false
    // 쉬지 않고 이어 친 횟수와, 한참 친 뒤 뿌듯해하기 시작한 시각
    private var run = 0
    private var proudAt: CFTimeInterval = -100
    // 조는 고갯짓의 시작 시각과 길이
    private var nodAt: CFTimeInterval = 0
    private var nodFor: CFTimeInterval = 5

    // 키 하나에 손 하나가 움직인다. 두 타 사이는 60장 화면에서 네 장(1초 15타)까지 좁아지고, 그 절반은 누르고 절반은 뗀다.
    // 0.11초로 묶으면 1초 11타로 칠 때 넷 중 하나가 보이지 않는다(2026-12-23 측정).
    // 누르는 순간을 받게 되면서 0.064초에서 줄였다. 빠르게 친 키가 밀리지 않는다(EOLLA-416).
    static let strikeGap: CFTimeInterval = 0.03
    // 누르고 있는 시간. 자판에 놓여 있던 손은 이미 닿아 있으므로 더 빨리 뗀다.
    // 누른 순간 바로 내려친다. 먼저 들었다 치면 한 타는 잘 보이지만 0.13초 늦게 닿아 느리게 느껴진다(사용자 의견, 2026-12-24).
    static let pressFor: CFTimeInterval = 0.07
    static let tapFor: CFTimeInterval = 0.045
    // 마지막 키 뒤 이만큼은 이어 치는 것으로 본다.
    static let waitFor: CFTimeInterval = 0.3
    // 치고 나서 이만큼은 두 손을 자판 바로 위에 띄워 두고, 더 쉬면 천천히 내려놓는다. 높이는 다 들었을 때(hover)를 1로 본 것이다.
    // 바로 내려놓으면 다음 키에 내려칠 곳이 없어 손이 먼저 올라간다(2026-12-26 측정).
    // 8초 만에 내려놓던 때는 쉬었다 친 첫 타가 0.15초쯤 늦었다. 3분이면 졸기 시작하므로 깨어 있는 동안은 늘 띄워 둔다(EOLLA-416).
    static let hoverFor: CFTimeInterval = 200
    static let hoverHeight: Float = 0.45
    // 손을 띄우고 몸이 제자리로 오기까지의 시간. 이 뒤로는 그리는 장 수를 줄인다.
    static let settleFor: CFTimeInterval = 1.2
    // 이만큼 이어 치고 멈추면 고개를 들고 꼬리를 흔든다. 자주 하면 거슬리므로 간격을 둔다.
    static let proudAfter = 40
    static let proudGap: CFTimeInterval = 60
    static let proudFor: CFTimeInterval = 1.4

    // 책상을 펴기 시작해 뚜껑이 다 열리기까지의 시간
    static let openFor: CFTimeInterval = 0.5
    // 이만큼 이어 치고 멈추면 눈을 한 번 깜빡인다.
    static let blinkAfter = 8

    // 손을 다 들었을 때 손목을 꺾는 정도
    static let droop: CGFloat = 0.3

    init(plan: PetDeskPlan) {
        self.plan = plan
        hands = [plan.left, plan.right].map { $0?.hold ?? .zero }
    }

    // 책상을 펴기 시작했다.
    mutating func open(at now: CFTimeInterval) { openAt = now + Self.openFor }

    // 키를 눌렀다. 손이 움직였으면 true(화면에 글자를 더한다). 뚜껑이 열리는 동안 누른 키는 손을 얹은 뒤에 친다.
    mutating func strike(at now: CFTimeInterval) -> Bool {
        let gap = now - lastStrike
        guard gap >= Self.strikeGap, now >= openAt else { return false }
        // 꼬마는 한 손으로만 친다. 쉬었다 다시 치면 손을 바꾼다.
        if plan.manner != .poke || gap > 2 { hand = 1 - hand }
        run = gap > 3 ? 1 : run + 1
        let resting = [plan.left, plan.right][hand].map { hands[hand].y - $0.press.y < ($0.hover.y - $0.press.y) * 0.35 } ?? false
        lastStrike = now
        // 몸통은 글자마다 흔들지 않고 0.5초에서 1초에 한 번만 치는 손 쪽으로 옮긴다. 꼬마는 한 손으로만 쳐서 손을 따라가면 몸이 한쪽에 멈추므로 아무 쪽으로나 옮긴다.
        if gap > 0.6 { firstAt = now }
        if gap > 0.6 || now - swayAt > swayFor {
            swayAt = now
            swayFor = .random(in: 0.5...0.95)
            swaySide = (plan.manner == .poke ? Bool.random() : hand == 0) ? 1 : -1
        }
        // 쉬었다 치는 첫 타가 가장 크고, 이어 치는 타는 조금씩 다르다. 늘 같은 높이로 들면 기계처럼 보인다.
        force = gap > 1.2 ? 1 : .random(in: 0.78...1)
        tempo = gap > 0.6 ? 0.3 : tempo + (gap - tempo) * 0.5
        // 이어서 빨리 치면 누르는 시간도 간격에 맞춰 줄인다.
        downUntil = now + min(resting ? Self.tapFor : Self.pressFor, max(0.03, gap * 0.5))
        strikes.removeAll { now - $0 > 6 }
        strikes.append(now)
        return true
    }

    // 키를 꾹 누르고 있다. 한 손을 자판에 누른 채 그쪽으로 기댄다.
    mutating func hold(at now: CFTimeInterval) {
        if now - heldAt > 0.2, plan.manner == .alternate { hand = 1 }
        heldAt = now
        // 떼면 손이 한 번 튀어 오르고 내려온다.
        lastStrike = now
    }

    // 그리는 장 수를 올려야 하는 동안(치는 중, 손을 내려놓는 중, 뿌듯해하는 중).
    func isActive(at now: CFTimeInterval) -> Bool { now - max(lastStrike, openAt, wokeAt) < Self.settleFor || now - proudAt < Self.proudFor }

    // 쉬다가 고개를 옮기거나 띄워 둔 손을 내려놓는 동안. 이때만 평소 장 수로 그린다.
    func isGazing(at now: CFTimeInterval) -> Bool {
        let lowering = now - max(lastStrike, openAt, wokeAt) - Self.hoverFor
        return now - gazeAt < 1.2 || lowering > 0 && lowering < 1.5
    }

    // calm이면(쓰다듬는 중) 손을 자판에 얹은 채 멈춘다.
    mutating func step(_ now: CFTimeInterval, dt: CGFloat, dozing: Bool, calm: Bool) -> Pose {
        let holding = now - heldAt < 0.05 && !dozing && !calm
        let typing = (holding || now - lastStrike < Self.waitFor) && !dozing && !calm
        let down = holding || now < downUntil
        let opening = now < openAt
        if asleep, !dozing { wokeAt = now }
        asleep = dozing
        let blink = typed && !typing && !calm && !dozing && run >= Self.blinkAfter
        // 멈추면 화면 맨 위부터 다시 읽는다.
        if typed, !typing { line = 0; nextGaze = now }
        typed = typing
        // 이어서 치는 중인지. 띄엄띄엄 치면 친 손만 움직이고, 이어서 치면 다른 손을 미리 들어 둔다.
        let flowing = strikes.count { now - $0 < 0.7 } >= 2
        let fast = typing && strikes.count { now - $0 < 1.2 } >= 7
        // 이어 치는 동안에는 키마다 두 손이 자리를 바꾼다. 친 손은 눌러 둔 채 두고, 다른 손은 들고 다음 키를 기다린다. 바뀌는 순간 말고는 멈춰 있어 키와 박자가 맞아 보인다.
        // 한 손으로 치는 꼬마와 두 손을 한꺼번에 내리치는 아기는 친 손이 다시 튀어 오른다.
        let trading = flowing && !holding && !dozing && !calm && !opening && plan.manner != .poke && !plan.both
        let hovering = !dozing && !calm && now - max(lastStrike, openAt, wokeAt) < Self.hoverFor
        var goals = [plan.left, plan.right].map { limb in limb.map { hovering ? simd_mix($0.press, $0.hover, SIMD3(repeating: Self.hoverHeight)) : $0.hold } ?? .zero }
        var headGoal = SCNVector3(0.1, 0, 0), bob: CGFloat = 0
        // 어른은 화면만 보고 친다. 아기와 꼬마는 자판을 내려다보고 치고, 멈추면 화면을 올려다본다.
        let peeks = plan.manner != .alternate
        // 꼬마와 어른은 고개를 수평으로 두고 몸통을 움직인다. 아기는 온몸으로 친다.
        let level = plan.manner != .slam, first = now - firstAt < 0.09
        // 고개와 몸은 손보다 조금 늦게 따라가고 조금 넘쳤다 멈춘다. 쉴 때와 졸 때는 넘치지 않는다.
        var response: CGFloat = 0.5, bounce: CGFloat = 0
        var leanGoal = SCNVector3Zero, wag: CGFloat = 0
        if typing {
            response = down ? 0.14 : 0.24
            bounce = 0.15
            let side: CGFloat = plan.both ? 0 : hand == 0 ? 1 : -1
            if level {
                // 고개를 글자마다 끄덕이면 빨리 칠 때 1초에 3.4번 흔들려 떠는 것처럼 보였다(2026-12-26 측정). 몸통만 천천히 좌우로 옮겨 가고,
                // 많이 칠수록 화면 쪽으로 조금 숙인다. 쉬었다 치는 첫 타에는 몸을 싣는다.
                let focus = min(1, CGFloat(strikes.count { now - $0 < 6 }) / 24)
                headGoal = SCNVector3(peeks ? 0.15 : 0.1, 0, 0)
                leanGoal = SCNVector3(0.025 + 0.045 * focus + (first ? 0.05 : 0), 0, swaySide * 0.05)
                bob = first ? -0.22 : 0
            } else {
                // 치는 손 쪽으로 고개와 몸이 따라가고, 치는 순간 몸이 살짝 눌렸다 튄다. 두 손으로 치는 도마뱀, 거북, 물범 아기는 앞으로만 숙인다.
                headGoal = SCNVector3(down ? 0.21 : 0.14, 0, side * 0.035)
                leanGoal = SCNVector3(down ? 0.045 : 0.02, 0, side * (fast ? 0.03 : 0.015))
                bob = down ? 0 : plan.both ? 0.45 : fast ? 0.32 : 0.12
            }
            if fast { wag = sin(now * 9) * 0.15 }
            // 친 손은 눌렀다가 튀어 올라 다음 키를 기다린다. 이어서 칠 때만 크게 튄다.
            // 띄엄띄엄 칠 때 다른 손까지 들면 엉뚱한 손이 반응하는 것처럼 보였다(사용자 의견, 2026-12-23).
            for (index, limb) in [plan.left, plan.right].enumerated() where index == hand || plan.both {
                if let limb { goals[index] = down ? limb.press : simd_mix(limb.press, limb.hover, SIMD3(repeating: flowing ? force : Self.hoverHeight)) }
            }
            // 꾹 누르는 동안은 누른 손 쪽으로 기댄다.
            if holding {
                headGoal = SCNVector3(0.14, 0, side * 0.08)
                leanGoal = SCNVector3(0.06, 0, side * 0.05)
                response = 0.4
                bounce = 0
            }
        } else if dozing {
            // 책상 앞에서 꾸벅. 고개가 천천히 떨어졌다가 퍼뜩 든다. 길이를 매번 다르게 해 시계추처럼 보이지 않게 한다.
            if now >= nodAt + nodFor { nodAt = now; nodFor = .random(in: 4.5...8) }
            let x = CGFloat((now - nodAt) / nodFor)
            headGoal = SCNVector3(0.12 + 0.2 * min(1, x * x * 1.3), 0, 0.05)
            response = x < 0.12 ? 0.26 : 0.8
        } else if !calm {
            // 한참 치고 손을 놓으면 고개를 들고 꼬리를 흔든다.
            if run >= Self.proudAfter, now - proudAt > Self.proudGap { proudAt = now; run = 0 }
            let proud = now - proudAt
            if proud < Self.proudFor {
                headGoal = SCNVector3(-0.07, 0, 0.09)
                response = 0.4
                bounce = 0.25
                bob = proud < 0.5 ? abs(sin(proud * .pi * 4)) * 0.45 : 0
                wag = sin(proud * 14) * 0.22
                nextGaze = now
            } else {
                if now >= nextGaze {
                    gazeAt = now
                    nextGaze = now + .random(in: 2.5...6.5)
                    // 맨 위에서는 가끔 갸웃하며 생각한다.
                    let tilt: CGFloat = line == 0 && Bool.random() ? 0.1 : .random(in: 0.01...0.04)
                    gaze = SCNVector3((peeks ? -0.02 : 0.02) + 0.03 * CGFloat(line), 0, line % 2 == 0 ? tilt : -tilt)
                    line = line >= Int.random(in: 3...4) ? 0 : line + 1
                }
                headGoal = gaze
                response = 0.8
            }
        }
        if trading {
            for (index, limb) in [plan.left, plan.right].enumerated() {
                if let limb { goals[index] = index == hand ? limb.press : simd_mix(limb.press, limb.hover, SIMD3(repeating: force)) }
            }
        }
        // 뚜껑이 열리는 동안 고개를 숙여 보며 두 손을 비켜 둔다.
        if opening, !calm, !dozing {
            for (index, limb) in [plan.left, plan.right].enumerated() { if let limb { goals[index] = limb.ready } }
            headGoal = SCNVector3(0.2, 0, 0)
            response = 0.3
        }
        // 졸다 깨면 고개를 퍼뜩 든다.
        if now - wokeAt < 0.35, !calm {
            headGoal = SCNVector3(-0.08, 0, 0)
            response = 0.24
            bounce = 0.3
            if now - wokeAt < 0.15 { bob = 0.5 }
        }
        headX.step(to: headGoal.x, response: response, bounce: bounce, dt: dt)
        headZ.step(to: headGoal.z, response: response, bounce: bounce, dt: dt)
        lift.step(to: bob, response: down ? 0.12 : 0.2, bounce: 0.2, dt: dt)
        leanX.step(to: leanGoal.x, response: level ? (first ? 0.14 : 0.7) : 0.24, bounce: level ? 0 : 0.15, dt: dt)
        leanZ.step(to: leanGoal.z, response: level ? 0.55 : 0.3, bounce: level ? 0 : 0.15, dt: dt)
        tail.step(to: wag, response: 0.26, bounce: 0, dt: dt)
        // 내려칠 때는 그 자리에서 바로 닿는다. 두 장에 걸쳐 내려가면 한 장(0.017초) 늦다.
        // 튀어 오를 때는 목표를 조금 넘었다가 돌아오고, 쉴 때는 천천히 내려놓는다. 자리를 바꾸는 손은 세 장 만에 든다.
        let rise = CGFloat(min(0.2, max(0.09, tempo * (plan.manner == .alternate ? 1.1 : 0.8))))
        for index in hands.indices {
            if down, typing, index == hand || plan.both {
                hands[index] = goals[index]
                speeds[index] = .zero
            } else {
                PetSpring.move(&hands[index], &speeds[index], to: goals[index], response: trading ? 0.07 : typing ? rise : hovering ? 0.3 : 1.3, bounce: trading ? 0.1 : typing ? (flowing ? 0.35 : 0.15) : 0, dt: dt)
            }
            // 든 손은 손목에 힘을 빼고, 자판에 닿을 때는 손바닥을 편다.
            guard let limb = [plan.left, plan.right][index] else { continue }
            let up = min(1, max(0, (goals[index].y - limb.hold.y) / max(0.1, limb.hover.y - limb.hold.y)))
            wrists[index].step(to: CGFloat(up) * Self.droop, response: up > 0 ? 0.26 : 0.08, bounce: up > 0 ? 0.25 : 0, dt: dt)
        }
        // 몸통이 기운 만큼 고개를 반대로 돌려 머리를 수평으로 둔다.
        let head = SCNVector3(headX.value - (level ? leanX.value * 0.6 : 0), 0, headZ.value - (level ? leanZ.value * 0.85 : 0))
        return Pose(head: head, left: Self.aim(plan.left, at: hands[0], girth: plan.girth, bend: Float(wrists[0].value)), right: Self.aim(plan.right, at: hands[1], girth: plan.girth, bend: Float(wrists[1].value)), lift: lift.value, lean: SCNVector3(leanX.value, 0, leanZ.value), tail: tail.value, blink: blink)
    }

    // 움직임 줄이기: 손을 자판에 얹은 채 멈춘 자세.
    static func still(_ plan: PetDeskPlan) -> Pose {
        var motion = PetDeskMotion(plan: plan)
        var pose = motion.step(0, dt: 0, dozing: false, calm: true)
        pose.head = SCNVector3(0.1, 0, 0)
        return pose
    }

    // x축이 direction을 보고 윗면이 되도록 위를 보는 자세.
    private static func flat(_ direction: SIMD3<Float>) -> simd_quatf {
        let up = simd_normalize(SIMD3(0, 1, 0) - direction * direction.y)
        return simd_quatf(simd_float3x3(direction, up, simd_cross(direction, up)))
    }

    // 손끝이 정한 곳에 닿게 어깨를 돌리고 팔 길이를 조금 맞춘다.
    static func aim(_ limb: PetDeskPlan.Limb?, at hand: SIMD3<Float>, girth: Float, bend: Float = 0) -> Arm {
        guard let limb else { return Arm() }
        let middle = limb.middle(girth), tip = limb.straight ? SIMD3(0, limb.tip.y, limb.tip.z) : limb.tip
        let want = hand - limb.shoulder - limb.shift - middle, length = simd_length(want), own = limb.length
        guard length > 0.01, own > 0.01 else { return Arm() }
        var turn = simd_quatf(from: tip / own, to: want / length)
        // 앞으로 당긴 넓적한 지느러미(바다거북)는 납작하게 눕힌 채 돌린다. 짧은 길로 돌리면 옆으로 뒤집혀 얼굴을 가렸다.
        if limb.shift != .zero, !limb.straight { turn = flat(want / length) * flat(tip / own).inverse }
        // 곧게 뻗은 팔은 길이만, 옆으로 벌어진 지느러미는 전체 크기를 맞춘다.
        if limb.straight {
            // 옆 방향을 먼저 맞추고 앞으로 든다. 짧은 길로 한 번에 돌리면 팔이 제 축으로 비틀려 모서리가 지붕처럼 서고 어두운 밑면이 보였다.
            // 손이 어깨 바로 아래나 뒤에 있으면(웰시코기 아기, 노트북을 펴는 동안) 옆 방향이 정해지지 않아 팔이 제 축으로 돈다. 그만큼 되돌린다.
            let level = simd_length(SIMD2(want.x, want.z)) / length, around = atan2(want.x, want.z)
            turn = simd_quatf(angle: around, axis: SIMD3(0, 1, 0))
                * simd_quatf(angle: -atan2(simd_length(SIMD2(want.x, want.z)), -want.y), axis: SIMD3(1, 0, 0))
                * simd_quatf(angle: -around * max(0, 1 - max(0, want.z) / length * 2.5), axis: SIMD3(0, 1, 0))
                * simd_quatf(from: tip / own, to: SIMD3(0, -1, 0))
            let yaw = simd_quatf(angle: atan2(want.x, max(length * 0.6, want.z)) * 0.5, axis: SIMD3(0, 1, 0))
            return Arm(turn: turn, scale: SIMD3(girth * limb.slim.x, min(limb.stretch, max(0.55, length / own)), girth * limb.slim.y), thick: girth, paw: limb.palm ?? yaw * simd_quatf(angle: bend, axis: SIMD3(1, 0, 0)), slip: limb.palm != nil ? .zero : yaw.act(SIMD3(0, limb.cuff, -0.35)) * girth * level, nudge: middle - turn.act(middle))
        }
        return Arm(turn: turn, scale: SIMD3(repeating: min(1.3, max(0.85, length / own))))
    }
}
