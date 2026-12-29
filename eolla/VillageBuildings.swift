import Foundation
import simd

// 마을에 선 큰 물건의 도형: 풍차, 분수, 새집, 벌집(docs/feature-village.md). 들어갈 수 있는 큰 집은 따로 있다(VillageHome).
// 모두 앞이 +z이고 원점은 바닥 가운데다. 덩어리는 블록으로 쌓고, 창과 문은 얇은 상자로 덧댄다.
// 하나에 색은 벽, 지붕, 문의 세 가지만 쓰고 장식을 붙이지 않는다.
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

    // MARK: 문과 창

    // 문. at은 문의 아래 가운데다. 위에 작은 처마가 있고 옆에 밤에 켜지는 등이 걸린다. lamp는 등이 걸리는 쪽이고 0이면 없다.
    static func door(_ model: inout VillageModel, at: V3, wide: Float = 13, tall: Float = 20, paint: Int, eave: Int? = nil, lamp: Float = 1) {
        model.solid.box(at: at + V3(0, tall / 2 + 0.8, 0.3), size: V3(wide + 3.6, tall + 1.6, 1.8), paint: Paint(timber, .plain, .still))
        model.solid.box(at: at + V3(0, tall / 2, 0.8), size: V3(wide, tall, 2), paint: Paint(paint, .plain, .still))
        model.solid.box(at: at + V3(wide / 2 - 2.6, tall * 0.44, 2.3), size: V3(1.5, 1.5, 1.2), paint: Paint(0xF7D778, .plain, .still))
        model.solid.box(at: at + V3(0, 0.9, 5), size: V3(wide + 7, 1.8, 10), paint: Paint(stone, .stone))
        if let eave { model.solid.box(at: at + V3(0, tall + 5, 4.8), size: V3(wide + 9, 2, 11), paint: Paint(eave, .plain, .roof), turn: nod(0.3)) }
        guard lamp != 0 else { return }
        VillageTrees.lantern(&model, at: at + V3(lamp * (wide / 2 + 5.6), tall * 0.8, 2.6), scale: 0.72)
    }

    // 창. at은 창의 아래 가운데다. side는 옆벽이 보는 쪽(동쪽 1, 서쪽 -1)이고 0이면 앞벽이다.
    static func window(_ model: inout VillageModel, at: V3, size: SIMD2<Float> = SIMD2(10, 10), side: Float = 0, turn: Float = 0) {
        let face = side == 0 ? spin(turn) : spin(side * .pi / 2), wood = Paint(timber, .plain, .still)
        func put(_ x: Float, _ y: Float, _ z: Float) -> V3 { at + face.act(V3(x, size.y / 2 + y, z)) }
        model.solid.box(at: put(0, 0, 0.2), size: V3(size.x + 3, size.y + 3, 1.7), paint: wood, turn: face)
        model.glow.box(at: put(0, 0, 0.7), size: V3(size.x, size.y, 1.5), paint: Paint(glass, .plain, .still, grain: 0), turn: face)
        // 창살의 끝은 유리의 옆면보다 조금 안쪽이다. 한 평면에 놓이면 두 색이 번갈아 비친다.
        model.solid.box(at: put(0, 0, 0.9), size: V3(1, size.y - 0.3, 1.5), paint: wood, turn: face)
        model.solid.box(at: put(0, 0, 0.9), size: V3(size.x - 0.3, 1, 1.5), paint: wood, turn: face)
    }

    static func chimney(_ model: inout VillageModel, at: V3) {
        model.solid.box(at: at + V3(0, 9, 0), size: V3(8, 24, 8), paint: Paint(0xD9A58C, .plain))
        model.solid.box(at: at + V3(0, 21.6, 0), size: V3(10, 2.8, 10), paint: Paint(stone, .plain))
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
        for (index, width) in [18, 14, 10, 6, 2.4].enumerated() as EnumeratedSequence<[Float]> { model.solid.box(at: V3(0, 43.6 + Float(index) * 2.2, 0), size: V3(width, 2.2, 15), paint: roof) }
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
