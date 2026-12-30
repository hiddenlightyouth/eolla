import Foundation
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

    // 방 안의 등(사용자 요청, 2026-12-30). 용마루에서 내려온 한지등 하나와, 양 옆벽과 진열대 옆의 벽등, 책상 위의 작은 등이다. 옆벽의 등은 가장 큰 펫의 머리보다 높다.
    // at은 등의 가운데(집 가운데에서), reach는 빛이 반으로 줄어드는 거리, power는 등 가까이의 밝기다.
    struct Lamp: Sendable { let at: V3; let reach: Float; let power: Float }
    static let pendant = Lamp(at: V3(0, tall + 11, 0), reach: 40, power: 0.8)
    static let sconces: [(piece: Piece, lamp: Lamp)] = [(.west, side(-1)), (.east, side(1)), (.north, Lamp(at: V3(27.8, 35, 4.4 - room.y), reach: 17, power: 0.8))]
    static let reading = Lamp(at: V3(57, desk.y + 7.6, -34.4), reach: 11, power: 0.6)
    private static func side(_ sign: Float) -> Lamp { Lamp(at: V3(sign * (room.x - 4.4), 40, 0), reach: 22, power: 0.8) }

    // 그 자리(at)의 up을 보는 면이 방 안의 등에서 받는 빛의 합. 셰이더가 쓴다. 등이 몇 개 안 되므로 자리를 그대로 적는다.
    static func pools(_ name: String, at: String, up: String) -> String {
        "float \(name) = 0.0;\n" + ([pendant, reading] + sconces.map(\.lamp)).map { lamp in
            """
            { float3 gap = float3(\(center.x + lamp.at.x), \(center.y + lamp.at.y), \(center.z + lamp.at.z)) - \(at); float far = dot(gap, gap);
            \(name) += \(lamp.power) * (0.62 + 0.38 * dot(\(up), gap) / sqrt(far + 0.01)) / (1.0 + far / \(lamp.reach * lamp.reach)); }

            """
        }.joined()
    }

    // 번호는 꼭짓점에 적어 셰이더가 알아본다(VillageThing). 네 벽과 북쪽 벽에 붙은 살림(stand)은 카메라를 막을 때 비켜나고, 지붕과 마루는 늘 그대로다.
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
    // 그 자리의 천장(세상의 높이). 용마루까지 트여 있어 새는 벽보다 높이 날아오르기도 한다.
    static func ceiling(_ p: V3) -> Float { center.y + max(tall, slope(p - center)) }
    // 방 안에서 나는 새의 몸 가운데가 오르는 높이(세상의 높이). 비스듬한 천장 밑에서도 카메라가 way 쪽으로 far만큼 떨어져 조금 밑에서 올려다볼 자리를 남긴다(VillageWorld.stoop).
    static func perch(_ p: V3, way: V3, far: Float) -> Float {
        let q = p - center
        func under(_ sign: Float) -> Float { tall + room.y - 5.5 - sign * q.z - max(0, far * (way.y + sign * way.z)) }
        return center.y + min(under(1), under(-1))
    }
    // 천장 가까이 나는 새를 밑에서 올려다보는 가장 큰 각도.
    static let lookup: Float = 0.36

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

    // 두 자리를 잇는 눈길이 벽과 지붕 밑을 지나는지.
    static func crosses(_ a: V3, _ b: V3) -> Bool {
        let from = a - center, way = b - a
        var (start, end) = (Float(0), Float(1))
        for (axis, wall) in [(0, outer.x), (2, outer.y)] {
            if abs(way[axis]) < 0.001 { if abs(from[axis]) > wall { return false } } else {
                let one = (-wall - from[axis]) / way[axis], other = (wall - from[axis]) / way[axis]
                (start, end) = (max(start, min(one, other)), min(end, max(one, other)))
            }
        }
        return start < end && from.y + min(way.y * start, way.y * end) < tall + room.y
    }

    // from에서 p 쪽으로 걸어 닿을 자리. 방의 벽 앞에서 몸(body)만큼 떨어져 멈추고, 문으로만 드나든다.
    static func within(_ p: V3, from: V3, body: V2) -> V3 {
        guard inside(from), !(abs(from.x - center.x) < door.x && p.z > from.z) else { return p }
        func stop(_ to: Float, _ now: Float, _ wall: Float) -> Float { min(max(wall, now), max(min(-wall, now), to)) }
        return V3(center.x + stop(p.x - center.x, from.x - center.x, room.x - body.x), p.y, center.z + stop(p.z - center.z, from.z - center.z, room.y - body.y))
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
            // 방 안의 펫을 문 앞을 벗어난 자리에서 보면, 펫은 문으로 보여도 문 옆의 벽이 화면 한쪽을 덮는다.
            if h.z < room.y, abs(e.x) > door.x - 4 - slack { return true }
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
        hang(&north, .north)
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
        // 문 위의 도리. 벽의 밑면과 높이가 같으면 올려다볼 때 두 면이 얼룩덜룩하게 번갈아 비치므로 조금 내려 둔다.
        south.solid.box(at: V3(0, door.y + 1.1, z + 2), size: V3(door.x * 2 + 5, 3.4, 5.4), paint: Paint(timber, .plain))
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
            hang(&model, side < 0 ? .west : .east)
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
    // 연기가 오르는 굴뚝 끝(집 가운데에서). 옆면이 지붕의 층과 한 평면에 놓이지 않게 조금 비켜 둔다.
    static let chimney = V3(44, tall + 58, -16.4)

    // MARK: 방 안의 등

    // 늘 켜 둔 등이다. 유리와 달리 낮에도 빛나는 것을 leaf에 적는다(VillageShade).
    private static func shine(_ model: inout VillageModel, _ lamp: VillageModel) {
        var lamp = lamp
        lamp.glow.sway(0, over: 1, leaf: 1)
        model.stamp(lamp, at: .zero)
    }
    private static let paper = Paint(0xFFE3AC, .plain, .still, grain: 0), dark = Paint(0x8A6A52, .plain, .still, grain: 0)

    // 벽에서 나온 팔에 매단 등. 그 벽과 함께 비켜난다.
    private static func hang(_ model: inout VillageModel, _ piece: Piece) {
        for sconce in sconces where sconce.piece == piece {
            let at = sconce.lamp.at, out = piece == .north ? V3(0, 0, 1) : V3(at.x < 0 ? 1 : -1, 0, 0), aside = V3(abs(out.z), 0, abs(out.x)), wall = at - out * 4
            var lamp = VillageModel()
            VillageTrees.lantern(&lamp, at: at)
            lamp.solid.box(at: wall + V3(0, 3.6, 0), size: aside * 3.2 + V3(0, 7.2, 0) + simd_abs(out) * 0.9, paint: dark)
            lamp.solid.box(at: wall + out * 2.2 + V3(0, 5.5, 0), size: aside * 1.1 + V3(0, 1.1, 0) + simd_abs(out) * 5.4, paint: dark)
            lamp.solid.box(at: at + V3(0, 4.6, 0), size: V3(0.8, 1.4, 0.8), paint: dark)
            shine(&model, lamp)
        }
    }

    // 용마루에서 늘어뜨린 한지등. 카메라를 가리면 저 혼자 비켜나므로 벽이나 지붕과 따로 담는다.
    static func chandelier() -> VillageModel {
        var lamp = VillageModel(), model = VillageModel()
        let at = pendant.at, top = tall + room.y - 3
        for (y, wide, high) in [(-4.6, 11, 2.6), (0, 17, 6.6), (4.6, 11, 2.6)] as [(Float, Float, Float)] { lamp.glow.box(at: at + V3(0, y, 0), size: V3(wide, high, wide), paint: paper) }
        // 살과 위아래의 테.
        for y in [-3.4, 3.4] as [Float] { lamp.solid.box(at: at + V3(0, y, 0), size: V3(17.8, 0.8, 17.8), paint: dark) }
        for y in [-6.3, 6.3] as [Float] { lamp.solid.box(at: at + V3(0, y, 0), size: V3(7, 1.2, 7), paint: dark) }
        lamp.solid.box(at: V3(at.x, (at.y + 6 + top) / 2, at.z), size: V3(0.8, top - at.y - 6, 0.8), paint: dark)
        shine(&model, lamp)
        return model
    }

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
    // 그 자리의 이름표가 놓이는 곳과 위로 뜨는지(up). 위 단은 아이템(top은 그 키) 위에 뜨고, 아래 단은 앞판에 붙어 위 단의 아이템을 가리지 않는다.
    static func sign(_ index: Int, of count: Int, top: Float) -> (at: V3, up: Bool) {
        let seat = seat(index, of: count), up = index < tiers[0].seats
        return (up ? seat + V3(0, top + 1.2, 0) : seat + V3(0, -2, 4.6), up)
    }
    // 책상 상판의 가운데와 그 위에 놓인 맥북의 자리. 맥북은 뒤로 젖힌 뚜껑이 벽에 닿지 않게 앞으로 당기고, 오른쪽의 등갓을 뚫지 않게 왼쪽으로 비켜 둔다.
    static let desk = V3(44, deck + 11, -30), laptop = desk + V3(-3, 0, 1.6)

    // 방석의 네모 셋(가운데와 반 크기)과 마루에서 센 높이. 펫이 그 위에 올라앉으므로 딛는 판에도 같은 높이로 적는다(VillagePlan.hall).
    static let cushion: [(at: V2, half: V2)] = [(V2(-44, 16), V2(12, 8)), (V2(-44, 6), V2(8, 2)), (V2(-44, 26), V2(8, 2))], plump: Float = 2.4

    // 막는 살림의 자리(가운데와 반 크기)와 높이.
    static let blocks: [(at: V2, half: V2, top: Float)] = [(V2(stand.x, -32), V2(42, 8), 21), (V2(desk.x, desk.z), V2(16, 10), desk.y)]

    // 마루, 진열대, 책상과 그 위의 등, 깔개, 방석. 벽에 붙은 것은 카메라가 그 속에 들어서면 비켜나게 따로 담는다.
    static func furniture() -> (open: VillageMesh, wall: VillageModel) {
        var open = VillageMesh(), wall = VillageMesh()
        // 벽 밑까지 이어진 주춧돌 위에 널마루를 깐다.
        open.box(at: V3(0, 0.6, 0), size: V3(outer.x * 2, 1.2, outer.y * 2), paint: Paint(VillageBuildings.stone, .stone, .still))
        for row in 0..<10 { open.box(at: V3(0, deck / 2, -room.y + 4 + Float(row) * 8), size: V3(room.x * 2, deck, 8), paint: Paint(row % 2 == 0 ? 0xE3BD8E : 0xDDB584, .plain, .still, grain: 0)) }
        open.box(at: V3(0, deck / 2, room.y + 2), size: V3(door.x * 2, deck, 4), paint: wood)
        // 둥근 깔개는 네 칸 너비의 띠를 이어 만든다. 작은 도마뱀은 한 칸이 0.36이라, 조금만 두꺼워도 발과 꼬리가 파묻힌다(사용자 의견, 2026-12-29). 종이처럼 얇게 깐다.
        func disc(_ at: V3, radius: Float, tall: Float, _ hex: Int) {
            for z in stride(from: -radius + 2, to: radius, by: 4) { open.box(at: at + V3(0, tall / 2, z), size: V3((sqrt(max(0, radius * radius - z * z)) / 2).rounded() * 4, tall, 4), paint: Paint(hex, .plain, .still, grain: 0)) }
        }
        disc(V3(0, deck, 6), radius: 26, tall: 0.05, 0xF2B5A7)
        disc(V3(0, deck, 6), radius: 20, tall: 0.1, 0xFFF3E2)
        for part in cushion { open.box(at: V3(part.at.x, deck + plump / 2, part.at.y), size: V3(part.half.x * 2, plump, part.half.y * 2), paint: Paint(0x9CC7E4, .plain, .still, grain: 0)) }
        open.box(at: V3(cushion[0].at.x, deck + plump, cushion[0].at.y), size: V3(16, 0.1, 16), paint: Paint(0xD9EBF6, .plain, .still, grain: 0))

        // 두 단 진열대.
        for (index, tier) in tiers.enumerated() {
            let deep: Float = index == 0 ? 8 : 9
            wall.box(at: V3(stand.x, (tier.top - 1.6 + deck) / 2, tier.z), size: V3(stand.wide - 2, tier.top - 1.6 - deck, deep - 1), paint: wood)
            wall.box(at: V3(stand.x, tier.top - 0.8, tier.z), size: V3(stand.wide, 1.6, deep), paint: Paint(0xF1D6AE, .plain, .still, grain: 0))
        }
        // 책상.
        wall.box(at: V3(desk.x, desk.y - 0.8, desk.z), size: V3(33, 1.6, 19.6), paint: Paint(0xF1D6AE, .plain, .still, grain: 0))
        for x in [-14, 14] as [Float] { for z in [-7.6, 7.6] as [Float] { wall.box(at: V3(desk.x + x, (desk.y - 1.6 + deck) / 2, desk.z + z), size: V3(2.4, desk.y - 1.6 - deck, 2.4), paint: beam) } }
        var fixed = VillageModel(solid: wall), lamp = VillageModel()
        let at = reading.at
        lamp.solid.box(at: V3(at.x, desk.y + 0.4, at.z), size: V3(4.6, 0.8, 4.6), paint: dark)
        lamp.solid.box(at: V3(at.x, desk.y + 3, at.z), size: V3(0.9, 5, 0.9), paint: dark)
        lamp.glow.box(at: at, size: V3(5.2, 4.2, 5.2), paint: paper)
        for y in [-2.3, 2.3] as [Float] { lamp.solid.box(at: at + V3(0, y, 0), size: V3(5.8, 0.6, 5.8), paint: dark) }
        shine(&fixed, lamp)
        return (open, fixed)
    }
}
