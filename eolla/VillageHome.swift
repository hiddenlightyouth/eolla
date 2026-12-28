import AppKit
import SceneKit
import simd

// 마을의 큰 집(docs/feature-village.md). 광장 북쪽에 한 채만 있고, 활짝 열린 문으로 걸어 들어간다(사용자 요청, 2026-12-28).
// 지붕은 안에 들어가도 그대로 있고, 카메라가 방 안에서 따라간다(사용자 의견, 2026-12-29). 벽에 바짝 붙어 서서 카메라가 벽 너머로 밀려났을 때만 그 벽이 비켜난다(VillageWorld.part). 자리는 여기서만 정한다.
nonisolated enum VillageHome {
    typealias V2 = SIMD2<Float>
    typealias V3 = SIMD3<Float>
    private typealias Paint = VillageMesh.Paint

    // 방의 가운데(땅 높이), 벽 안쪽까지의 반 크기, 벽의 두께와 높이, 마루의 높이. 모두 땅에서 센 칸이다.
    static let center = V3(0, VillageTerrain.lawn, -116)
    static let room = V2(64, 40)
    static let thick: Float = 4
    static let tall: Float = 44
    static let deck: Float = 2
    // 문의 반너비와 높이. 가장 큰 바다코끼리도 지나간다.
    static let door = V2(28, 40)
    // 벽 바깥까지의 반 크기와 용마루의 높이.
    static let outer = room + thick
    static let ridge = tall + 48

    // 방 안의 빛을 받는 자리. 안벽과 비스듬한 천장의 겉면까지 들고 지붕의 바깥은 들지 않는다. 셰이더가 쓴다. at은 세상의 자리이고, 세 값이 모두 0보다 크면 방 안이다.
    static func shader(_ name: String, at: String) -> String {
        """
        float3 \(name) = float3(\(room.x + 0.1), 0.0, \(room.y + 0.1)) - abs(\(at) - float3(\(center.x), 0.0, \(center.z)));
        \(name).y = min(\(at).y - \(center.y - 0.05), \(center.y + tall + 6) + \(name).z - \(at).y);
        """
    }

    // 번호는 꼭짓점에 적어 셰이더가 알아본다(VillageMesh.mark). 네 벽과 북쪽 벽에 붙은 살림(stand)은 카메라를 막을 때 비켜나고, 지붕과 마루는 늘 그대로다.
    enum Piece: Int, CaseIterable, Sendable { case north = 1, south, west, east, stand, top, floor }

    // 방 안인지. 문턱은 들지 않는다.
    static func inside(_ p: V3) -> Bool { abs(p.x - center.x) < room.x && abs(p.z - center.z) < room.y && p.y > center.y - 4 && p.y < center.y + tall }
    // 벽과 처마까지 집이 차지한 자리인지.
    static func covers(_ p: V3) -> Bool { abs(p.x - center.x) < outer.x + 5 && abs(p.z - center.z) < outer.y + 5 }

    // 그 자리를 막은 조각. 문은 열려 있어 막지 않는다.
    static func piece(at p: V3) -> Piece? {
        let q = p - center
        guard q.y > 0, abs(q.x) < outer.x + 4, abs(q.z) < outer.y + 4 else { return nil }
        // 지붕의 겉면까지. 안쪽은 용마루까지 트여 있다. 옆벽은 그 밑까지 세모로 올라간다.
        if q.y > tall, q.y >= max(slope(q) + 10, q.z > 0 ? tall + 36 - abs(q.x) : 0) { return nil }
        if q.y > max(tall, slope(q)) { return .top }
        if abs(q.x) > outer.x || abs(q.z) > outer.y { return nil }
        if q.z < -room.y { return .north }
        if q.z > room.y { return abs(q.x) < door.x && q.y < door.y ? nil : .south }
        return abs(q.x) < room.x ? nil : q.x < 0 ? .west : .east
    }

    // 방에서 올려다본 천장의 높이. q는 집 가운데에서 센 자리다.
    private static func slope(_ q: V3) -> Float { tall + room.y - abs(q.z) }

    // 방 안에서 그쪽으로 갈 수 있는 거리. wall은 벽이나 천장까지, roof는 벽을 지나쳤을 때 처마 높이까지다. 카메라가 벽에 스치지 않을 만큼 띄운다.
    // 방이 볼록해서 주인공이 움직이거나 카메라를 돌려도 이 거리는 끊기지 않고 이어진다.
    static func free(_ from: V3, _ way: V3) -> (wall: Float, roof: Float) {
        let q = from - center
        func far(_ gap: Float, _ rate: Float) -> Float { rate > 0.0001 ? max(0, gap) / rate : .infinity }
        // 구석을 지날 때 카메라가 꺾이지 않게 두 면이 만나는 데를 둥글게 돈다.
        func both(_ a: Float, _ b: Float) -> Float { a <= 0 || b <= 0 ? 0 : pow(pow(a, -6) + pow(b, -6), -1 / 6) }
        let side = both(far(room.x - 2.5 - (way.x < 0 ? -q.x : q.x), abs(way.x)), far(room.y - 2.5 + (way.z < 0 ? q.z : porch(q) - q.z), abs(way.z)))
        var roof = Float.infinity
        // 천장의 두 비탈과, 벽 위로 나온 처마.
        for sign in [Float(-1), 1] { roof = min(roof, far(tall + room.y - 3.5 - q.y - sign * q.z, way.y + sign * way.z)) }
        // 벽 너머에서는 처마보다 낮은 데까지만 물러난다. 더 올라가면 지붕이 화면을 덮는다.
        let hit = q + way * min(roof, 999)
        if abs(hit.z) > room.y { roof = far(tall - 3.5 - q.y, way.y) }
        return (both(side, roof), roof)
    }

    // 열린 문 가까이에서는 카메라가 문밖까지 물러날 수 있다. 문턱을 넘는 동안 벽이 발밑을 지나도 거리가 끊기지 않는다.
    private static func porch(_ q: V3) -> Float {
        let aside = max(1 - VillageActor.ease((abs(q.x) - 16) / 12), VillageActor.ease((q.z - room.y + 6) / 6))
        return 60 * aside * VillageActor.ease((q.z - 24) / 14)
    }

    // 주인공과 카메라 사이를 막는 조각. 주인공이 벽 안쪽에 있으면 카메라가 그 벽을 넘어갔을 때, 바깥에 있으면 카메라가 방 안에 있을 때다. 열린 문으로 보이면 벽은 그대로 있다.
    // slack은 이미 비켜난 조각을 조금 더 비켜 두는 여유다. 벽 바로 앞에서 오락가락하지 않는다.
    static func parts(_ piece: Piece, eye: V3, hero: V3, slack: Float) -> Bool {
        let e = eye - center, h = hero - center, edge = V2(room.x - 1.5 - slack, room.y - 1.5 - slack)
        // 눈길이 그 벽을 지나는 자리.
        func cross(_ from: Float, _ to: Float, _ plane: Float) -> V3 { h + (e - h) * (abs(to - from) < 0.01 ? 1 : min(1, max(0, (plane - from) / (to - from)))) }
        switch piece {
        case .north: return e.z < -edge.y && h.z > -outer.y || h.z < -outer.y && e.z > -outer.y
        case .south:
            guard e.z > edge.y && h.z < outer.y || h.z > outer.y && e.z < outer.y else { return false }
            let p = cross(h.z, e.z, room.y + thick / 2)
            return abs(p.x) > door.x - 5 - slack || p.y > door.y - 3 - slack
        case .west: return e.x < -edge.x && h.x > -outer.x || h.x < -outer.x && e.x > -outer.x
        case .east: return e.x > edge.x && h.x < outer.x || h.x > outer.x && e.x < outer.x
        // 방에서 남쪽을 보느라 카메라가 진열대 속에 들어섰거나, 비켜난 북쪽 벽 너머를 볼 때.
        case .stand: return parts(.north, eye: eye, hero: hero, slack: slack) || e.z < front + 1 + slack && h.z > front && abs(h.x) < outer.x && abs(e.x) < outer.x && cross(h.z, e.z, front).y < 37 + slack
        case .top, .floor: return false
        }
    }
    // 북쪽 벽에 붙은 살림의 앞면.
    private static let front = -room.y + 21

    // MARK: 벽과 지붕

    // 바깥벽은 그늘에서도 환하게 크림색보다 조금 밝다.
    private static let cream = Paint(color: VillageColor.hex(0xFFF6E6) * V3(1.15, 1.07, 1.03), .plain, .matter, grain: 0.006), timber = 0xB98A63, coral = 0xE8907F
    // 방 안의 것은 비와 눈에 물들지 않는다.
    private static let lining = Paint(0xFBEBD3, .plain, .still, grain: 0), wood = Paint(0xD8AE7C, .plain, .still, grain: 0.01), beam = Paint(timber, .plain, .still, grain: 0)

    // 조각마다 바깥벽과 안벽을 함께 담는다. 비켜난 벽의 자리에 남는 벽의 옆면이 보이도록 벽은 저마다 따로 쌓는다.
    static func shell() -> [(Piece, VillageModel)] {
        let base = Paint(VillageBuildings.stone, .stone)
        func slab(_ w: Int, _ d: Int, gap: ClosedRange<Int>? = nil) -> VillageMesh {
            var b = VillageBlocks(w, Int(tall) / 4, d, unit: 4)
            let skin = b.paint(cream), foot = b.paint(base)
            b.fill(0...w - 1, 0...b.h - 1, 0...d - 1, skin)
            b.fill(0...w - 1, 0...0, 0...d - 1, foot)
            if let gap { b.fill(gap, 0...Int(door.y) / 4 - 1, 0...d - 1, 0) }
            return b.mesh()
        }
        // 안벽 한 장과 그 밑의 걸레받이. face는 벽이 보는 쪽이다.
        func line(_ model: inout VillageModel, _ from: V2, _ to: V2, low: Float = deck, face: V2) {
            let long = abs(to.x - from.x) + abs(to.y - from.y), middle = (from + to) / 2 + face * 0.2, size = face.x == 0 ? V3(long, tall - low, 0.4) : V3(0.4, tall - low, long)
            model.solid.box(at: V3(middle.x, (tall + low) / 2, middle.y), size: size, paint: lining)
            guard low == deck else { return }
            model.solid.box(at: V3(middle.x + face.x * 0.4, deck + 1.6, middle.y + face.y * 0.4), size: face.x == 0 ? V3(long, 3.2, 0.8) : V3(0.8, 3.2, long), paint: beam)
        }
        func post(_ model: inout VillageModel, _ x: Float, _ z: Float) { model.solid.box(at: V3(x, tall / 2, z), size: V3(4.8, tall, 4.8), paint: Paint(timber, .plain)) }
        let wide = Int(outer.x) / 2, deep = Int(room.y) / 2, x = room.x, z = room.y

        var north = VillageModel()
        north.solid.stamp(slab(wide, 1), at: V3(0, 0, -z - 2))
        line(&north, V2(-x, -z), V2(x, -z), face: V2(0, 1))
        for side in [-x - 2, x + 2] { post(&north, side, -z - 2) }
        VillageBuildings.window(&north, at: V3(44, 26, -z + 0.4), size: V2(18, 12))
        for at in [-34, 0, 34] as [Float] { VillageBuildings.window(&north, at: V3(at, 15, -z - thick), size: V2(14, 15), turn: .pi) }

        var south = VillageModel()
        south.solid.stamp(slab(wide, 1, gap: (wide / 2 - Int(door.x) / 4)...(wide / 2 + Int(door.x) / 4 - 1)), at: V3(0, 0, z + 2))
        line(&south, V2(-x, z), V2(-door.x, z), face: V2(0, -1))
        line(&south, V2(door.x, z), V2(x, z), face: V2(0, -1))
        line(&south, V2(-door.x, z), V2(door.x, z), low: door.y, face: V2(0, -1))
        for side in [Float(-1), 1] {
            post(&south, side * (x + 2), z + 2)
            // 문틀과, 접어서 바깥벽에 붙여 둔 문짝.
            south.solid.box(at: V3(side * (door.x + 0.9), door.y / 2 + 0.8, z + 2), size: V3(3.2, door.y + 1.6, 5.4), paint: Paint(timber, .plain))
            let leaf = side * (door.x + 9.8)
            south.solid.box(at: V3(leaf, 19.6, z + thick + 1.3), size: V3(14, 37.2, 2.6), paint: Paint(0xC98B64, .plain))
            for (y, high) in [(10.4, 14.4), (28.4, 15.2)] as [(Float, Float)] { south.solid.box(at: V3(leaf, y, z + thick + 2.7), size: V3(9.6, high, 0.6), paint: Paint(0xD89B73, .plain)) }
            south.solid.box(at: V3(side * (door.x + 14.9), 19.2, z + thick + 3.1), size: V3(1.5, 1.5, 1.4), paint: Paint(0xF7D778, .plain, .still))
            VillageTrees.lantern(&south, at: V3(side * 47.8, 31, z + thick + 2.6), scale: 0.8)
            VillageBuildings.window(&south, at: V3(side * 56.6, 14, z + thick), size: V2(9, 16))
            VillageBuildings.window(&south, at: V3(side * 46, 15, z - 0.4), size: V2(18, 15), turn: .pi)
        }
        south.solid.box(at: V3(0, door.y + 1.4, z + 2), size: V3(door.x * 2 + 5, 2.8, 5.4), paint: Paint(timber, .plain))
        south.solid.box(at: V3(0, 0.5, z + thick + 6), size: V3(door.x * 2 + 8, 1, 12), paint: Paint(VillageBuildings.stone, .stone))

        // 옆벽은 지붕 밑까지 세모로 올라간다.
        func flank(_ side: Float) -> VillageModel {
            var model = VillageModel(), b = VillageBlocks(1, Int(tall) / 4 + deep / 2, deep, unit: 4)
            let skin = b.paint(cream), foot = b.paint(base)
            for k in 0..<deep { b.fill(0...0, 0...Int(tall) / 4 + min(k, deep - 1 - k), k...k, skin) }
            b.fill(0...0, 0...0, 0...deep - 1, foot)
            model.solid.stamp(b.mesh(), at: V3(side * (x + 2), 0, 0))
            line(&model, V2(side * x, -z), V2(side * x, z), face: V2(-side, 0))
            for level in 0..<deep / 2 { model.solid.box(at: V3(side * (x - 0.2), tall + Float(level) * 4 + 2, 0), size: V3(0.4, 4, z * 2 - Float(level) * 8), paint: lining) }
            for at in [-19, 19] as [Float] {
                VillageBuildings.window(&model, at: V3(side * (x + thick), 14, at), size: V2(14, 16), side: side)
                VillageBuildings.window(&model, at: V3(side * (x - 0.4), 15, at), size: V2(14, 15), side: -side)
            }
            return model
        }
        return [(.north, north), (.south, south), (.west, flank(-1)), (.east, flank(1)), (.top, roof())]
    }

    // 동서로 놓인 큰 지붕과 문 위의 작은 박공. 두 칸 두께의 껍질이라 방에서 올려다보면 용마루까지 트여 있다. 안쪽 칸은 널판자다.
    private static func roof() -> VillageModel {
        let w = Int(outer.x) / 2 + 2, d = Int(outer.y) / 2 + 2, first = w / 2 - 8, last = w / 2 + 7
        var b = VillageBlocks(w, 14, d, unit: 4)
        let tile = b.paint(Paint(coral, .roof, .roof, grain: 0.012)), rim = b.paint(Paint(color: VillageColor.hex(coral) * 0.84, .plain, .roof, grain: 0.006)), wall = b.paint(cream), board = b.paint(Paint(0xEFD3AC, .plain, .still, grain: 0.006))
        for k in 0..<d {
            for i in 0..<w {
                // 기둥마다 두 지붕 가운데 높은 쪽. 박공은 앞쪽 반에만 있다.
                let main = min(k + 1, d - k), gable = k >= d / 2 && i >= first && i <= last ? min(i - first + 1, last - i + 1) : 0, top = max(main, gable)
                let eave = k == 0 || k == d - 1 || i == 0 || i == w - 1, front = gable > main
                for y in max(0, main - 2)..<top {
                    let skin = y >= top - 2
                    // 처마는 벽보다 한 칸 나온다. 그 밑은 비어 있다.
                    if eave, !skin { continue }
                    let edge = i == 0 || i == w - 1 || front && k == d - 1 || top == d / 2
                    b[i, y, k] = y == main - 2 && !eave ? board : skin ? (edge ? rim : tile) : wall
                }
            }
        }
        var model = VillageModel()
        model.solid.stamp(b.mesh(floor: true), at: V3(0, tall, 0))
        // 마룻대와, 비탈을 받치는 도리.
        for (y, z) in [(room.y - 1.5, 0), (room.y / 2 - 1.5, -room.y / 2), (room.y / 2 - 1.5, room.y / 2)] as [(Float, Float)] { model.solid.box(at: V3(0, tall + y, z), size: V3(room.x * 2, 3, 3.6), paint: beam) }
        // 박공에 붙인 발바닥 간판.
        let sign = V3(0, tall + 11, outer.y + 0.8), pad = Paint(0xF0A79B, .plain, .still)
        model.solid.box(at: sign + V3(0, -3, 0), size: V3(8.4, 6.4, 1.6), paint: pad)
        for (x, y) in [(-6.8, 2.7), (-2.4, 6.4), (2.4, 6.4), (6.8, 2.7)] as [(Float, Float)] { model.solid.box(at: sign + V3(x, y, 0), size: V3(3.4, 3.7, 1.6), paint: pad) }
        VillageBuildings.chimney(&model, at: chimney - V3(0, 25, 0))
        return model
    }
    // 연기가 오르는 굴뚝 끝(집 가운데에서).
    static let chimney = V3(44, tall + 58, -16)

    // MARK: 방 안

    // 진열대의 두 단(윗면의 높이와 가운데의 z)과 놓이는 자리. 위 단부터 채우고, 아래 단은 반 칸씩 어긋나 이름이 겹치지 않는다.
    private static let stand = (x: Float(-20), wide: Float(84)), tiers: [(top: Float, z: Float, seats: Int)] = [(21, -36, 5), (11, -28, 4)]
    static let seats = tiers.reduce(0) { $0 + $1.seats }
    static let pitch: Float = 15.6
    static func seat(_ index: Int, of count: Int) -> V3 {
        let back = min(count, tiers[0].seats), upper = index < back, tier = tiers[upper ? 0 : 1], place = upper ? index : index - back, row = upper ? back : count - back
        // 위 단이 홀수이고 아래 단도 홀수면 자리가 겹치므로 아래 단을 반 칸 민다.
        let shift: Float = !upper && row % 2 == back % 2 ? 0.5 : 0
        return center + V3(stand.x + (Float(place) - Float(row - 1) / 2 + shift) * pitch, tier.top, tier.z)
    }
    // 책상 위 맥북의 자리. 뒤로 젖힌 뚜껑이 벽에 닿지 않게 앞으로 당겨 둔다.
    static let desk = V3(44, deck + 11, -28.4)

    // 막는 살림의 자리(가운데와 반 크기)와 높이.
    static let blocks: [(at: V2, half: V2, top: Float)] = [(V2(stand.x, -32), V2(42, 8), 21), (V2(desk.x, -30), V2(16, 10), desk.y)]

    // 마루, 진열대, 책상, 깔개, 방석. 벽에 붙은 것은 카메라가 그 속에 들어서면 비켜나게 따로 담는다.
    static func furniture() -> (open: VillageMesh, wall: VillageMesh) {
        var open = VillageMesh(), wall = VillageMesh()
        // 벽 밑까지 이어진 주춧돌 위에 널마루를 깐다.
        open.box(at: V3(0, 0.6, 0), size: V3(outer.x * 2, 1.2, outer.y * 2), paint: Paint(VillageBuildings.stone, .stone, .still))
        for row in 0..<10 { open.box(at: V3(0, deck / 2, -room.y + 4 + Float(row) * 8), size: V3(room.x * 2, deck, 8), paint: Paint(row % 2 == 0 ? 0xE3BD8E : 0xDDB584, .plain, .still, grain: 0)) }
        open.box(at: V3(0, deck / 2, room.y + 2), size: V3(door.x * 2, deck, 4), paint: wood)
        // 둥근 것은 네 칸 너비의 띠를 이어 만든다.
        func disc(_ at: V3, radius: Float, tall: Float, _ hex: Int) {
            for z in stride(from: -radius + 2, to: radius, by: 4) { open.box(at: at + V3(0, tall / 2, z), size: V3((sqrt(max(0, radius * radius - z * z)) / 2).rounded() * 4, tall, 4), paint: Paint(hex, .plain, .still, grain: 0)) }
        }
        disc(V3(0, deck, 6), radius: 26, tall: 0.5, 0xF2B5A7)
        disc(V3(0, deck, 6), radius: 20, tall: 0.8, 0xFFF3E2)
        disc(V3(-44, deck, 14), radius: 14, tall: 2.4, 0x9CC7E4)
        disc(V3(-44, deck, 14), radius: 10, tall: 3.2, 0xD9EBF6)

        // 두 단 진열대.
        for (index, tier) in tiers.enumerated() {
            let deep: Float = index == 0 ? 8 : 9
            wall.box(at: V3(stand.x, (tier.top - 1.6 + deck) / 2, tier.z), size: V3(stand.wide - 2, tier.top - 1.6 - deck, deep - 1), paint: wood)
            wall.box(at: V3(stand.x, tier.top - 0.8, tier.z), size: V3(stand.wide, 1.6, deep), paint: Paint(0xF1D6AE, .plain, .still, grain: 0))
        }
        // 책상.
        wall.box(at: V3(desk.x, desk.y - 0.8, -30), size: V3(33, 1.6, 19.6), paint: Paint(0xF1D6AE, .plain, .still, grain: 0))
        for x in [-14, 14] as [Float] { for z in [-7.6, 7.6] as [Float] { wall.box(at: V3(desk.x + x, (desk.y - 1.6 + deck) / 2, -30 + z), size: V3(2.4, desk.y - 1.6 - deck, 2.4), paint: beam) } }
        return (open, wall)
    }
}

// 집 안에 놓인 내 아이템과 맥북. 아이템은 보관함에 있는 것을 그대로 보여 주고, 쓰거나 기한이 지나면 진열대에서 빠진다.
nonisolated final class VillageGoods: @unchecked Sendable {
    typealias V3 = SIMD3<Float>

    // 진열대에 올릴 아이템 하나. node는 이 장면만 쓰는 도형이고 low와 high는 그 크기다.
    struct Good { let name: String; let node: SCNNode; let low: V3; let high: V3 }
    struct Laptop { let node: SCNNode; let lines: [SCNNode] }

    let node = SCNNode()
    // 카메라가 진열대 속에 들어서면 함께 감춘다.
    private var goods: [(seat: V3, top: Float, tag: VillageTag)] = []
    private let shelf = SCNNode()
    private let font: CTFont
    private var lines: [SCNNode] = []
    private var typeAt: Double = 0
    // 아이템이 하나도 없을 때 진열대 위에 뜨는 글.
    private var empty: VillageTag?

    // 방 안의 불빛. 진열대와 맥북만 비춘다. 방이 늘 환하므로 밤에 문밖에서 보아도 아이템이 어둡지 않다.
    static let mask = 8

    init(font: CTFont) {
        self.font = font
        node.isHidden = true
        node.addChildNode(shelf)
        for (from, color) in [(V3(0.35, 1, 0.8), V3(1, 0.94, 0.84) * 0.5), (V3(-0.8, 0.3, 0.6), V3(1, 0.94, 0.84) * 0.34), (V3(0, -1, 0.3), V3(1, 0.78, 0.52) * 0.2)] {
            let light = SCNNode()
            light.light = SCNLight()
            light.light?.type = .directional
            light.light?.categoryBitMask = Self.mask
            light.light?.shine(color)
            light.simdOrientation = simd_quatf(from: V3(0, 0, -1), to: -simd_normalize(from))
            node.addChildNode(light)
        }
    }

    func furnish(_ next: [Good], none: String) {
        for child in shelf.childNodes { child.removeFromParentNode() }
        for good in goods { good.tag.node.removeFromParentNode() }
        empty?.node.removeFromParentNode()
        empty = nil
        goods = []
        let shown = next.prefix(VillageHome.seats)
        for (index, good) in shown.enumerated() {
            let seat = VillageHome.seat(index, of: shown.count), size = good.high - good.low, scale = min(12.5 / max(0.1, size.x), min(11 / max(0.1, size.y), 10 / max(0.1, size.z)))
            good.node.simdScale = V3(repeating: scale)
            good.node.simdPosition = seat - V3((good.low.x + good.high.x) / 2, good.low.y, (good.low.z + good.high.z) / 2) * scale
            shelf.addChildNode(good.node)
            let tag = VillageTag(good.name, main: false, font: font)
            node.addChildNode(tag.node)
            goods.append((seat, size.y * scale, tag))
        }
        if shown.isEmpty {
            let tag = VillageTag(none, main: false, font: font)
            node.addChildNode(tag.node)
            empty = tag
        }
    }

    func place(_ laptop: Laptop) {
        guard lines.isEmpty else { return }
        laptop.node.simdPosition = VillageHome.center + VillageHome.desk
        // 화면이 방 가운데를 본다. 만든 그대로는 -x를 본다(PetLaptop).
        laptop.node.simdOrientation = simd_quatf(angle: .pi / 2 - 0.1, axis: V3(0, 1, 0))
        laptop.node.simdScale = V3(repeating: 3.3)
        node.addChildNode(laptop.node)
        lines = laptop.lines
        desk = laptop.node
    }
    private var desk: SCNNode?

    // 진열대 앞에 서면 바로 앞 아이템의 이름만 뜬다. shut은 진열대가 비켜난 정도다.
    func step(_ clock: Double, dt: Float, hero: V3?, eye: V3, facing: simd_quatf, unit: Float, shut: Float, calm: Bool) {
        // 집에서 멀면 문 안이 보이지 않는다.
        let away = simd_length(eye - VillageHome.center) > 420
        if node.isHidden != away { node.isHidden = away }
        guard !away else { return }
        let gone = shut > 0.5
        for child in [shelf, desk].compactMap({ $0 }) where child.isHidden != gone { child.isHidden = gone }
        let near = hero.flatMap { hero in VillageHome.inside(hero) && !gone && hero.z - goodsLine < 34 ? hero : nil }
        let pick = near.flatMap { hero in goods.indices.min { abs(goods[$0].seat.x - hero.x) < abs(goods[$1].seat.x - hero.x) }.flatMap { abs(goods[$0].seat.x - hero.x) < 12 ? $0 : nil } }
        for (index, good) in goods.enumerated() {
            good.tag.place(at: good.seat + V3(0, good.top + 1.5, 0), eye: eye, facing: facing, unit: unit, marked: index == pick, covered: index != pick, dt: calm ? 0 : dt)
        }
        empty?.place(at: VillageHome.seat(0, of: 1) + V3(0, 3, 0), eye: eye, facing: facing, unit: unit, marked: true, covered: near == nil, dt: calm ? 0 : dt)
        guard !calm, !gone, clock > typeAt, !lines.isEmpty else { return }
        // 화면의 코드 줄이 이따금 길어진다.
        typeAt = clock + .random(in: 0.5...1.6)
        let line = lines[Int.random(in: 0..<lines.count)]
        line.scale.z = line.scale.z > 0.85 ? 0.2 : min(1, line.scale.z + .random(in: 0.15...0.4))
    }
    private let goodsLine = VillageHome.center.z - VillageHome.room.y + 16
}

// 보관함의 아이템을 진열대에 올릴 도형으로 만든다. 털색과 도형을 푸는 일이 메인 스레드의 것이라 여기서 다 만들어 넘긴다.
@MainActor extension VillageGoods {
    // 진열대에 올릴 것. 이 목록이 그대로면 도형을 다시 만들지 않는다.
    struct Owned: Equatable { let item: String; let name: String; let outfit: Bool }

    // 지금 쓸 수 있고 숨기지 않은 아이템을 내 아이템 화면과 같은 순서로, 같은 아이템은 한 번만 담는다.
    static func owned(_ store: PetStore, at now: Date = Date()) -> [Owned] {
        var list: [Owned] = []
        for item in PetOutfits.all {
            guard let record = store.ownedOutfits.first(where: { $0.item == item.id && $0.isValid(at: now) && !store.isHidden($0.id) }) else { continue }
            list.append(Owned(item: item.id, name: PetContent.localized(record.name ?? item.name), outfit: true))
        }
        for item in store.consumableDefinitions {
            guard let record = store.ownedConsumables.first(where: { $0.item == item.id && $0.isValid(at: now) && !store.isHidden($0.id) && store.remaining(in: $0) > 0 }) else { continue }
            list.append(Owned(item: item.id, name: PetContent.localized(record.name ?? item.name), outfit: false))
        }
        return Array(list.prefix(VillageHome.seats))
    }

    static func make(_ owned: [Owned], definition: (String) -> PetConsumable?) -> [Good] {
        owned.compactMap { item in
            let made: SCNNode?
            if item.outfit {
                // 아이템 그림(PetItemArtwork)과 같은 몸에 맞춘 도형이다.
                made = PetSceneController.model("dog-grown-nureong").flatMap { base in PetOutfits.find(item.item).flatMap { PetOutfits.blocksNode($0, base: base, scale: 1) } }.map(flat)
            } else if let definition = definition(item.item) {
                if definition.isChest, let chest = definition.chest { made = flat(PetChestModel.closed(chest)) } else { made = FoodModel.all.first { $0.id == definition.model }?.node() }
            } else { made = nil }
            guard let made, let (low, high) = bounds(made) else { return nil }
            let holder = SCNNode()
            holder.addChildNode(made)
            made.enumerateHierarchy { child, _ in child.categoryBitMask = mask }
            return Good(name: item.name, node: holder, low: low, high: high)
        }
    }

    // 겹겹이 매달린 블록을 하나로 합친다. flattenedClone은 겹친 층의 자리를 잃어 모자의 방울이 챙 밑으로 내려오므로, 먼저 한 층으로 편다.
    private static func flat(_ node: SCNNode) -> SCNNode {
        let group = SCNNode()
        node.enumerateHierarchy { child, _ in
            guard let shape = child.geometry else { return }
            let leaf = SCNNode(geometry: shape)
            leaf.simdTransform = node.simdConvertTransform(matrix_identity_float4x4, from: child)
            group.addChildNode(leaf)
        }
        return group.flattenedClone().sceneCopy()
    }

    // 합친 노드는 처음 그릴 때까지 크기를 모른다. sceneCopy가 합쳐 둔 꼭짓점에서 읽는다.
    private static func bounds(_ node: SCNNode) -> (V3, V3)? {
        var low = V3(repeating: .infinity), high = V3(repeating: -.infinity)
        node.enumerateHierarchy { child, _ in
            guard let shape = child.geometry else { return }
            let (a, b) = shape.boundingBox
            for x in [a.x, b.x] { for y in [a.y, b.y] { for z in [a.z, b.z] {
                let p = V3(node.simdConvertPosition(V3(Float(x), Float(y), Float(z)), from: child))
                (low, high) = (simd_min(low, p), simd_max(high, p))
            } } }
        }
        guard low.x < high.x else { return nil }
        let place = node.simdPosition
        return (low + place, high + place)
    }

    // 펫이 바탕화면에서 쓰는 것과 같은 맥북. 그 화면 빛(방향광)은 마을의 펫을 모두 비추므로 뗀다.
    static func laptop() -> Laptop {
        let laptop = PetLaptop()
        // 바탕화면보다 뚜껑을 세워 멀리서도 화면이 보인다.
        laptop.lid.eulerAngles.z = -0.22
        let lid = laptop.node.childNodes.firstIndex(of: laptop.lid)!, copy = laptop.node.sceneCopy()
        let lines = Array(copy.childNodes[lid].childNodes.suffix(laptop.lines.count))
        for child in copy.childNodes where child.light != nil { child.removeFromParentNode() }
        copy.enumerateHierarchy { child, _ in child.categoryBitMask = mask }
        return Laptop(node: copy, lines: lines)
    }
}
