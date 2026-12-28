import Foundation
import simd

// 마을에 선 집과 큰 물건의 도형: 종족마다의 집, 풍차, 분수, 새집, 벌집(docs/feature-village.md).
// 모두 앞이 +z이고 원점은 바닥 가운데다. 덩어리는 블록으로 쌓고, 창과 문과 간판은 얇은 상자로 덧댄다.
// 한 채에 색은 벽, 지붕, 문의 세 가지만 쓰고 장식을 붙이지 않는다. 누구 집인지는 지붕 모양으로 알아본다.
nonisolated struct VillageModel: Sendable {
    var solid = VillageMesh()
    // 밤에 빛나는 것(창문, 등불). 재질이 따로다.
    var glow = VillageMesh()

    mutating func stamp(_ other: VillageModel, at offset: SIMD3<Float>, turns: Int = 0, scale: Float = 1) {
        solid.stamp(other.solid, at: offset, turns: turns, scale: scale)
        if !other.glow.isEmpty { glow.stamp(other.glow, at: offset, turns: turns, scale: scale) }
    }
}

nonisolated enum VillageBuildings {
    typealias Paint = VillageMesh.Paint
    typealias V3 = SIMD3<Float>

    static let cream = 0xFFF6E6, timber = 0xB98A63, stone = 0xDAD6CC, glass = 0xFFEFC8
    private static func spin(_ angle: Float) -> simd_quatf { simd_quatf(angle: angle, axis: V3(0, 1, 0)) }
    private static func roll(_ angle: Float) -> simd_quatf { simd_quatf(angle: angle, axis: V3(0, 0, 1)) }
    private static func nod(_ angle: Float) -> simd_quatf { simd_quatf(angle: angle, axis: V3(1, 0, 0)) }

    // MARK: 집

    // 벽과 박공지붕이 있는 기본 집. 지붕 마루는 앞뒤로 놓여 앞에서 세모가 보인다.
    private static func cottage(wide w: Int, deep d: Int, wall h: Int, roof hex: Int) -> VillageBlocks {
        let m = 2, layers = w / 2 + 2
        var b = VillageBlocks(w + m * 2, h + layers + 2, d + m * 2, unit: 4)
        let base = b.paint(Paint(stone, .stone)), wall = b.paint(Paint(cream, .plain, .matter, grain: 0.006)), roof = b.paint(Paint(hex, .roof, .roof, grain: 0.012)), edge = b.paint(Paint(color: VillageColor.hex(hex) * 0.84, .plain, .roof, grain: 0.006))
        b.fill(m...m + w - 1, 0...h - 1, m...m + d - 1, wall)
        b.fill(m...m + w - 1, 0...0, m...m + d - 1, base)
        // 지붕은 한 칸씩 안으로 들며 오른다. 처마는 벽보다 한 칸 나온다.
        for layer in 0..<layers {
            let left = m - 1 + layer, right = m + w - layer, y = h - 1 + layer
            guard left <= right else { break }
            if left + 1 <= right - 1 { b.fill(left + 1...right - 1, y...y, m...m + d - 1, wall) }
            for z in m - 1...m + d {
                // 박공 쪽 가장자리 한 줄과 용마루는 조금 짙다.
                let rim = z == m - 1 || z == m + d
                for x in Set([left, min(left + 1, right), max(right - 1, left), right]) where layer > 0 || x == left || x == right || rim { b[x, y, z] = rim ? edge : roof }
                if left >= right - 1 { for x in left...right { b[x, y + 1, z] = edge } }
            }
        }
        return b
    }

    // 문. at은 문의 아래 가운데다. 위에 작은 처마가 있고 옆에 밤에 켜지는 등이 걸린다. lamp는 등이 걸리는 쪽이고 0이면 없다.
    private static func door(_ model: inout VillageModel, at: V3, wide: Float = 13, tall: Float = 20, paint: Int, eave: Int? = nil, lamp: Float = 1) {
        model.solid.box(at: at + V3(0, tall / 2 + 0.8, 0.3), size: V3(wide + 3.6, tall + 1.6, 1.8), paint: Paint(timber, .plain, .still))
        model.solid.box(at: at + V3(0, tall / 2, 0.8), size: V3(wide, tall, 2), paint: Paint(paint, .plain, .still))
        model.solid.box(at: at + V3(wide / 2 - 2.6, tall * 0.44, 2.3), size: V3(1.5, 1.5, 1.2), paint: Paint(0xF7D778, .plain, .still))
        model.solid.box(at: at + V3(0, 0.9, 5), size: V3(wide + 7, 1.8, 10), paint: Paint(stone, .stone))
        if let eave { model.solid.box(at: at + V3(0, tall + 5, 4.8), size: V3(wide + 9, 2, 11), paint: Paint(eave, .plain, .roof), turn: nod(0.3)) }
        guard lamp != 0 else { return }
        VillageTrees.lantern(&model, at: at + V3(lamp * (wide / 2 + 5.6), tall * 0.8, 2.6), scale: 0.72)
    }

    // 창. at은 창의 아래 가운데다. side는 옆벽이 보는 쪽(동쪽 1, 서쪽 -1)이고 0이면 앞벽이다.
    private static func window(_ model: inout VillageModel, at: V3, size: SIMD2<Float> = SIMD2(10, 10), side: Float = 0, turn: Float = 0) {
        let face = side == 0 ? spin(turn) : spin(side * .pi / 2), wood = Paint(timber, .plain, .still)
        func put(_ x: Float, _ y: Float, _ z: Float) -> V3 { at + face.act(V3(x, size.y / 2 + y, z)) }
        model.solid.box(at: put(0, 0, 0.2), size: V3(size.x + 3, size.y + 3, 1.7), paint: wood, turn: face)
        model.glow.box(at: put(0, 0, 0.7), size: V3(size.x, size.y, 1.5), paint: Paint(glass, .plain, .still, grain: 0), turn: face)
        model.solid.box(at: put(0, 0, 0.9), size: V3(1, size.y, 1.5), paint: wood, turn: face)
        model.solid.box(at: put(0, 0, 0.9), size: V3(size.x, 1, 1.5), paint: wood, turn: face)
    }

    private static func chimney(_ model: inout VillageModel, at: V3) {
        model.solid.box(at: at + V3(0, 9, 0), size: V3(8, 24, 8), paint: Paint(0xD9A58C, .plain))
        model.solid.box(at: at + V3(0, 21.6, 0), size: V3(10, 2.8, 10), paint: Paint(stone, .plain))
    }

    // 고양이 집: 지붕 앞에 귀 두 개, 문 위에 발바닥 간판.
    static func catHouse() -> VillageModel {
        let red = 0xE8907F
        var b = cottage(wide: 13, deep: 11, wall: 8, roof: red)
        let ear = b.paint(Paint(red, .plain, .roof)), inner = b.paint(Paint(0xFFD3CB, .plain))
        // 귀는 박공 위 양쪽 비탈에 선다.
        for foot in [4, 12] {
            for (row, half) in [2, 1, 1, 0].enumerated() {
                for x in foot - half...foot + half { for z in 12...13 { b[x, 11 + row + 1, z] = ear } }
                if half > 0 { b[foot, 11 + row + 1, 13] = inner }
            }
        }
        var model = VillageModel(solid: b.mesh())
        let front: Float = 22
        door(&model, at: V3(0, 0, front), paint: 0xC98B64, eave: red)
        for x in [-17, 17] as [Float] { window(&model, at: V3(x, 13, front)) }
        for x in [-26, 26] as [Float] { window(&model, at: V3(x, 13, 0), side: x < 0 ? -1 : 1) }
        // 발바닥 간판.
        let sign = V3(0, 40, front + 0.8), pad = Paint(0xF0A79B, .plain, .still)
        model.solid.box(at: sign + V3(0, -1.8, 0), size: V3(5, 3.8, 1.4), paint: pad)
        for (x, y) in [(-4, 1.6), (-1.4, 3.8), (1.4, 3.8), (4, 1.6)] as [(Float, Float)] { model.solid.box(at: sign + V3(x, y, 0), size: V3(2, 2.2, 1.4), paint: pad) }
        chimney(&model, at: V3(-14, 44, -10))
        return model
    }

    // 강아지 집: 파란 지붕과 뼈다귀 간판. 옆으로 늘어진 처마가 귀처럼 보인다.
    static func dogHouse() -> VillageModel {
        let blue = 0x7FB2D8
        var b = cottage(wide: 14, deep: 11, wall: 8, roof: blue)
        let flap = b.paint(Paint(color: VillageColor.hex(blue) * 0.84, .plain, .roof))
        for x in [0, 17] { for y in 4...7 { for z in 9...13 { b[x, y, z] = flap } } }
        var model = VillageModel(solid: b.mesh())
        let front: Float = 22
        door(&model, at: V3(0, 0, front), wide: 14, tall: 21, paint: 0xC98B64, eave: blue, lamp: -1)
        for x in [-19, 19] as [Float] { window(&model, at: V3(x, 13, front)) }
        for x in [-28, 28] as [Float] { window(&model, at: V3(x, 13, 0), side: x < 0 ? -1 : 1) }
        // 뼈다귀 간판.
        let sign = V3(0, 42, front + 0.8), bone = Paint(0xA9CDE6, .plain, .still)
        model.solid.box(at: sign, size: V3(11, 3.4, 1.4), paint: bone)
        for x in [-6, 6] as [Float] { for y in [-2.5, 2.5] as [Float] { model.solid.box(at: sign + V3(x, y, 0), size: V3(3.8, 3.6, 1.4), paint: bone) } }
        chimney(&model, at: V3(15, 44, -10))
        return model
    }

    // 거북 집: 등딱지처럼 둥근 지붕에 육각 무늬.
    static func turtleHouse() -> VillageModel {
        let unit: Float = 3, n = 25, green = 0x8CC994
        var b = VillageBlocks(n, 20, n, unit: unit)
        let wall = b.paint(Paint(cream, .plain, .matter, grain: 0.006)), base = b.paint(Paint(stone, .stone)), rim = b.paint(Paint(0xF1DDA8, .plain, .roof))
        let shell = b.paint(Paint(green, .plain, .roof, grain: 0.012)), line = b.paint(Paint(0x76B582, .plain, .roof, grain: 0.006))
        let c = Float(n - 1) / 2
        for y in 0..<20 {
            for z in 0..<n {
                for x in 0..<n {
                    let p = SIMD2(Float(x) - c, Float(z) - c) * unit, r = simd_length(p), a = atan2(p.y, p.x)
                    if y < 6 {
                        if r < 27 { b[x, y, z] = y == 0 ? base : wall }
                        continue
                    }
                    if y == 6 { if r < 35.5 { b[x, y, z] = rim }; continue }
                    let dome = sqrt(max(0, 1 - pow(Float(y - 7) / 11.6, 2))) * 34
                    guard r < dome else { continue }
                    // 등딱지의 판: 위에서 본 육각 칸의 경계만 조금 짙다.
                    let sector = (a / (.pi / 3)).rounded(), along = r * cos(a - sector * .pi / 3), side = r * abs(sin(a - sector * .pi / 3))
                    b[x, y, z] = abs(along - 16) < 1.8 || (along > 16 && side > along * 0.577 - 2) ? line : shell
                }
            }
        }
        var model = VillageModel(solid: b.mesh())
        model.solid.round(center: V3(0, 10, 0), amount: 0.34)
        // 앞으로 나온 문간.
        model.solid.box(at: V3(0, 10.5, 26), size: V3(21, 21, 8), paint: Paint(cream, .plain, .matter, grain: 0))
        model.solid.box(at: V3(0, 22, 27), size: V3(26, 3, 13), paint: Paint(green, .plain, .roof))
        door(&model, at: V3(0, 0, 30), wide: 11, tall: 15, paint: 0xC98B64)
        for x in [-19, 19] as [Float] {
            let turn: Float = x > 0 ? 0.6 : -0.6
            model.solid.box(at: V3(x, 10.4, 19), size: V3(12, 15, 7), paint: Paint(cream, .plain, .matter, grain: 0), turn: spin(turn))
            window(&model, at: V3(x, 6.6, 19) + spin(turn).act(V3(0, 0, 3)), size: SIMD2(7, 7), turn: turn)
        }
        return model
    }

    // 도마뱀 집: 햇볕에 데워진 흙집. 지붕을 따라 등지느러미 같은 볏이 솟는다.
    static func lizardHouse() -> VillageModel {
        var b = VillageBlocks(18, 17, 15, unit: 4)
        let clay = b.paint(Paint(0xF6D2AC, .plain, .matter, grain: 0.006)), band = b.paint(Paint(0xDFA583, .plain, .matter, grain: 0.006)), base = b.paint(Paint(0xE3C6A6, .stone)), crest = b.paint(Paint(0x7CCBB6, .plain, .roof))
        b.fill(1...16, 0...7, 2...12, clay)
        b.fill(1...16, 0...0, 2...12, base)
        b.fill(3...14, 8...11, 3...11, clay)
        b.fill(1...16, 8...8, 2...2, band); b.fill(1...16, 8...8, 12...12, band)
        b.fill(1...1, 8...8, 2...12, band); b.fill(16...16, 8...8, 2...12, band)
        b.fill(3...14, 12...12, 3...11, band)
        for (index, x) in stride(from: 3, through: 13, by: 2).enumerated() { b.fill(x...x + 1, 13...12 + [1, 2, 3, 3, 2, 1][index], 7...7, crest) }
        var model = VillageModel(solid: b.mesh())
        let front: Float = (13 - 7.5) * 4
        door(&model, at: V3(-8, 0, front), wide: 12, tall: 19, paint: 0x6DBBA8, eave: 0x7CCBB6)
        window(&model, at: V3(16, 12, front), size: SIMD2(12, 9))
        for x in [-8, 9] as [Float] { window(&model, at: V3(x, 36, front - 4), size: SIMD2(7, 6)) }
        for x in [-32, 32] as [Float] { window(&model, at: V3(x, 12, 0), side: x < 0 ? -1 : 1) }
        return model
    }

    // 물범 굴: 하얀 눈벽돌로 쌓은 둥근 굴.
    static func sealDen() -> VillageModel {
        let unit: Float = 3, n = 21
        var b = VillageBlocks(n, 11, n, unit: unit)
        let ice = b.paint(Paint(0xF4FBFD, .ice, .matter, grain: 0.006)), blue = b.paint(Paint(0xDDF0F7, .ice, .matter, grain: 0.006)), hole = b.paint(Paint(0x7FA8BC, .plain, .still))
        let c = Float(n - 1) / 2
        for y in 0..<11 {
            for z in 0..<n {
                for x in 0..<n {
                    let p = V3(Float(x) - c, Float(y) * 0.95, Float(z) - c)
                    if simd_length(p) < 9.4 { b[x, y, z] = ice }
                    // 앞으로 튀어나온 입구.
                    if z >= 14, abs(p.x) < 5, y < 8, simd_length(SIMD2(p.x, p.y)) < 6.4 { b[x, y, z] = blue }
                }
            }
        }
        for y in 0..<5 { for x in 7...13 where !(y == 4 && (x == 7 || x == 13)) { b[x, y, n - 1] = hole } }
        var model = VillageModel(solid: b.mesh())
        model.solid.round(center: V3(0, 0, 0), amount: 0.4)
        return model
    }

    // 벌집: 짚을 둥글게 엮어 올린 집. 꽃밭의 곤충이 드나든다.
    static func hive() -> VillageModel {
        let n = 13
        var b = VillageBlocks(n, 16, n, unit: 2)
        let straw = b.paint(Paint(0xF6D68E, .plain, .roof)), band = b.paint(Paint(0xEBC677, .plain, .roof)), hole = b.paint(Paint(0x7A5A45, .plain, .still))
        let c = Float(n - 1) / 2
        for y in 0..<16 {
            let t = Float(y) / 15.5, radius = 6.5 * sqrt(max(0, 1 - t * t))
            for z in 0..<n { for x in 0..<n where simd_length(SIMD2(Float(x) - c, Float(z) - c)) < radius { b[x, y, z] = y % 4 == 3 ? band : straw } }
        }
        for y in 2...5 { for x in 4...8 where abs(Float(x) - 6) + abs(Float(y) - 3.5) < 3.2 { for z in 10...12 where b[x, y, z] > 0 { b[x, y, z] = z == 12 || b[x, y, z + 1] == 0 ? hole : b[x, y, z] } } }
        var model = VillageModel()
        for x in [-9, 9] as [Float] { for z in [-9, 9] as [Float] { model.solid.box(at: V3(x, 2, z), size: V3(3, 4, 3), paint: Paint(timber, .plain)) } }
        model.solid.box(at: V3(0, 4.8, 0), size: V3(28, 2, 28), paint: Paint(timber, .plain))
        var dome = b.mesh()
        dome.round(center: V3(0, 6, 0), amount: 0.4)
        model.solid.stamp(dome, at: V3(0, 5.8, 0))
        return model
    }

    // 새집: 기둥 위의 작은 집. 마을 나무 밑에 하나 있다.
    static func birdHouse() -> VillageModel {
        var model = VillageModel()
        let wood = Paint(timber, .plain), roof = Paint(0xF3D08A, .plain, .roof)
        model.solid.box(at: V3(0, 15, 0), size: V3(3, 30, 3), paint: wood)
        model.solid.box(at: V3(0, 30, 0), size: V3(18, 2, 15), paint: wood)
        model.solid.box(at: V3(0, 37, 0), size: V3(13, 12, 11), paint: Paint(cream, .plain))
        model.solid.box(at: V3(0, 37.6, 5.5), size: V3(4.6, 4.6, 0.6), paint: Paint(0x7A5A45, .plain, .still))
        for (index, width) in [18, 14, 10, 6, 2.4].enumerated() as EnumeratedSequence<[Float]> { model.solid.box(at: V3(0, 43.6 + Float(index) * 2.2, 0), size: V3(width, 2.4, 15), paint: roof) }
        return model
    }

    // 풍차의 탑. 날개는 따로 돈다(millSails).
    static func mill() -> VillageModel {
        let unit: Float = 3, n = 19
        var b = VillageBlocks(n, 37, n, unit: unit)
        let wall = b.paint(Paint(cream, .plain, .matter, grain: 0.006)), base = b.paint(Paint(stone, .stone)), roof = b.paint(Paint(0xE9A585, .plain, .roof, grain: 0.012))
        let c = Float(n - 1) / 2
        for y in 0..<37 {
            let radius: Float = y < 27 ? 8 - Float(y) * 0.105 : 7.6 - Float(y - 27) * 0.78
            for z in 0..<n { for x in 0..<n where simd_length(SIMD2(Float(x) - c, Float(z) - c)) < radius { b[x, y, z] = y < 2 ? base : y >= 27 ? roof : wall } }
        }
        var solid = b.mesh()
        solid.round(center: V3(0, 50, 0), amount: 0.25)
        var model = VillageModel(solid: solid)
        door(&model, at: V3(0, 0, 23), wide: 12, tall: 19, paint: 0xC98B64, eave: 0xE9A585)
        window(&model, at: V3(0, 44, 19.4), size: SIMD2(8, 8))
        model.solid.box(at: V3(0, 74, 20), size: V3(5, 5, 14), paint: Paint(timber, .plain))
        return model
    }

    static let millHub = V3(0, 74, 28)
    static func millSails() -> VillageMesh {
        var mesh = VillageMesh()
        let wood = Paint(timber, .plain)
        mesh.box(at: .zero, size: V3(7, 7, 4), paint: wood)
        for index in 0..<4 {
            let turn = roll(Float(index) * .pi / 2)
            mesh.box(at: turn.act(V3(0, 26, 0)), size: V3(2.4, 48, 2), paint: wood, turn: turn)
            mesh.box(at: turn.act(V3(6, 30, -0.4)), size: V3(10, 36, 0.8), paint: Paint(0xFFFBF2, .plain, .still, grain: 0), turn: turn)
        }
        return mesh
    }

    // 분수: 낮고 둥근 수반 가운데에 작은 받침 접시가 있어 물이 여덟 갈래로 떨어진다. 다 자란 펫보다 낮아 앞에 선 펫을 가리지 않는다. 물은 따로 그린다(VillageWater).
    static let basins: [(radius: Float, level: Float)] = [(20.4, 7.3), (9.6, 15.3)]
    static func fountain() -> VillageMesh {
        let n = 19
        var b = VillageBlocks(n, 5, n, unit: 3)
        let edge = b.paint(Paint(0xE9E4D9, .plain, .matter, grain: 0.006)), rim = b.paint(Paint(0xF7F3EA, .plain, .matter, grain: 0.006)), inner = b.paint(Paint(0xB5E1E3, .plain, .still))
        let c = Float(n - 1) / 2
        for z in 0..<n {
            for x in 0..<n {
                let r = simd_length(SIMD2(Float(x) - c, Float(z) - c))
                if r < 9.2 { b[x, 0, z] = r < 7.2 ? inner : edge }
                if r < 9.2, r >= 6.9 { b[x, 1, z] = edge; b[x, 2, z] = rim }
                if r < 1.6 { for y in 1...3 { b[x, y, z] = edge } }
                if r < 3.7 { b[x, 4, z] = rim }
            }
        }
        return b.mesh()
    }
}
