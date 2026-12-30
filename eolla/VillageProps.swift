import Foundation
import simd

// 마을 살림살이의 도형: 가로등, 사진기, 벤치, 다리, 모닥불, 배, 파라솔(docs/feature-village.md).
// 앞이 +z이고 원점은 바닥 가운데다. 가짓수를 적게 두고 하나하나를 몇 조각으로만 만든다.
nonisolated enum VillageProps {
    typealias Paint = VillageMesh.Paint
    typealias V3 = SIMD3<Float>

    private static func spin(_ angle: Float) -> simd_quatf { simd_quatf(angle: angle, axis: V3(0, 1, 0)) }
    private static func roll(_ angle: Float) -> simd_quatf { simd_quatf(angle: angle, axis: V3(0, 0, 1)) }
    private static func nod(_ angle: Float) -> simd_quatf { simd_quatf(angle: angle, axis: V3(1, 0, 0)) }
    private static let wood = 0xD8AE7C, beam = 0xB98A63

    // MARK: 길가

    // 가로등. 등불은 밤에 빛난다.
    static func lamp() -> VillageModel {
        var model = VillageModel()
        let metal = Paint(0x7C919A, .plain, .matter, grain: 0)
        model.solid.box(at: V3(0, 1.2, 0), size: V3(5, 2.4, 5), paint: metal)
        model.solid.box(at: V3(0, 15, 0), size: V3(2, 27, 2), paint: metal)
        model.solid.box(at: V3(0, 28.6, 0), size: V3(6.4, 1.2, 6.4), paint: metal)
        model.glow.box(at: V3(0, 32, 0), size: V3(5, 5.8, 5), paint: Paint(0xFFE9B4, .plain, .still, grain: 0))
        model.solid.box(at: V3(0, 35.5, 0), size: V3(7.6, 1.4, 7.6), paint: metal)
        model.solid.box(at: V3(0, 36.9, 0), size: V3(4, 1.4, 4), paint: metal)
        return model
    }

    // 광장의 사진기(VillagePhoto). 세 다리 위에 렌즈가 앞(+z)을 본다.
    static func camera() -> VillageMesh {
        var mesh = VillageMesh()
        func skin(_ hex: Int) -> Paint { Paint(hex, .plain, .matter, grain: 0) }
        let leg = Paint(beam, .plain), shell = skin(0xFFF3E2), hide = skin(0xEE9A86), dark = skin(0x59646C), glass = Paint(0xA9D8F2, .plain, .still, grain: 0)
        for index in 0..<3 {
            let turn = spin(Float(index) * 2 * .pi / 3 + .pi) * nod(-0.3)
            mesh.box(at: V3(0, 12.6, 0) + turn.act(V3(0, -6.5, 0)), size: V3(1, 13.4, 1), paint: leg, turn: turn)
        }
        mesh.box(at: V3(0, 12.6, 0), size: V3(3, 1.2, 3), paint: dark)
        mesh.box(at: V3(0, 13.6, 0), size: V3(11, 0.8, 4), paint: shell)
        mesh.box(at: V3(0, 15.6, 0), size: V3(11, 3.2, 4), paint: hide)
        mesh.box(at: V3(0, 17.9, 0), size: V3(11, 1.4, 4), paint: shell)
        // 눈을 대는 창, 셔터, 돌리는 단추.
        mesh.box(at: V3(0, 19.3, 0), size: V3(4, 1.4, 3.4), paint: shell)
        mesh.box(at: V3(0, 19.2, -1.9), size: V3(2.2, 1, 0.6), paint: dark)
        mesh.box(at: V3(3.9, 18.9, 0), size: V3(1.6, 0.6, 1.6), paint: hide)
        mesh.box(at: V3(-3.9, 18.9, 0), size: V3(2, 0.6, 2), paint: dark)
        // 앞에는 렌즈, 뒤에는 화면.
        mesh.box(at: V3(0, 15.8, 2.7), size: V3(5, 5, 1.6), paint: dark)
        mesh.box(at: V3(0, 15.8, 3.8), size: V3(4, 4, 0.8), paint: shell)
        mesh.box(at: V3(0, 15.8, 4.3), size: V3(2.8, 2.8, 0.6), paint: glass)
        mesh.box(at: V3(1, 15.6, -2.1), size: V3(6.6, 3.2, 0.4), paint: dark)
        mesh.box(at: V3(1, 15.6, -2.4), size: V3(5.4, 2.2, 0.4), paint: glass)
        for y in [16.4, 14.8] as [Float] { mesh.box(at: V3(-3.9, y, -2.1), size: V3(0.9, 0.9, 0.4), paint: shell) }
        return mesh
    }

    // 벤치의 앉는 판과 등받이의 높이. 등받이는 앉는 판의 뒤에 서 있어, 걸어 다니는 칸으로 앉는 판이 두 줄, 등받이가 한 줄이다.
    static let seat: Float = 6.5, back: Float = 12.8
    static func bench() -> VillageMesh {
        var mesh = VillageMesh()
        let leg = Paint(beam, .plain), board = Paint(wood, .plain)
        for x in [-10, 10] as [Float] { mesh.box(at: V3(x, 2.6, 0), size: V3(1.8, 5.2, 6), paint: leg); mesh.box(at: V3(x, 7.4, -5.2), size: V3(1.8, 10.2, 1.4), paint: leg) }
        mesh.box(at: V3(0, seat - 0.7, 0), size: V3(26, 1.4, 8), paint: board)
        mesh.box(at: V3(0, back - 2, -4.8), size: V3(26, 4, 1.2), paint: board)
        return mesh
    }

    // 시냇물을 건너는 나무다리. 가운데가 볼록하다. 길이는 x축 방향이다. 널 한 장이 걸어 다니는 칸 하나와 같아야 발이 널에 묻히거나 뜨지 않는다.
    // 양쪽 끝의 한 칸씩은 난간의 자리다. 난간이 선 칸만 막혀야 펫의 옆구리가 난간에 묻히지도, 난간에 닿기 전에 멈추지도 않는다.
    static let bridgeLong: Float = 40, bridgeWide: Float = 24
    static func rise(_ x: Float) -> Float { (3 * (1 - pow(min(1, abs(x) / (bridgeLong / 2)), 2)) * 2).rounded() / 2 }
    static func bridge() -> VillageMesh {
        var mesh = VillageMesh()
        let count = Int(bridgeLong / 4), post = Paint(beam, .plain), board = Paint(wood, .plain)
        for index in 0..<count {
            let x = -bridgeLong / 2 + 2 + Float(index) * 4
            mesh.box(at: V3(x, rise(x) - 0.8, 0), size: V3(3.8, 1.6, bridgeWide), paint: board)
            for z in [-1, 1] as [Float] { mesh.box(at: V3(x, rise(x) + 7.4, z * (bridgeWide / 2 - 0.4)), size: V3(4.1, 1.4, 1.4), paint: board); mesh.box(at: V3(x, rise(x) - 2.4, z * (bridgeWide / 2 - 2)), size: V3(4.1, 2.4, 2), paint: post) }
        }
        for z in [-1, 1] as [Float] { for x in stride(from: -bridgeLong / 2 + 1, through: bridgeLong / 2 - 1, by: 19) { mesh.box(at: V3(x, rise(x) + 3.4, z * (bridgeWide / 2 - 0.4)), size: V3(2.2, 11, 2.2), paint: post) } }
        return mesh
    }

    // 모닥불 둘레의 그루터기(불에서 떨어진 칸)와 앉는 높이. 광장과 처음 화면이 보는 동남쪽은 비워 불꽃이 바로 보이게 한다. 막는 칸(VillageGrid)과 길을 찾는 칸(VillagePaths)에 꼭 맞는 자리다.
    static let stumps = [SIMD2<Float>(16, -12), SIMD2(-8, -20), SIMD2(-24, 4)], stool: Float = 7.15
    static func campfire() -> VillageModel {
        var model = VillageModel(), pit = VillageMesh()
        for index in 0..<9 { let turn = spin(Float(index) * 2 * .pi / 9); pit.box(at: turn.act(V3(0, 1.3 + Float(index % 3) * 0.1, 7.4)), size: V3(4, 2.6 + Float(index % 3) * 0.2, 3), paint: Paint(0xC6C8C4, .stone), turn: turn) }
        for index in 0..<3 { let turn = spin(Float(index) * 1.05); pit.box(at: V3(0, 2.4 + Float(index) * 0.7, 0), size: V3(2.2, 2.2, 12), paint: Paint(0x9C7355, .plain), turn: turn * nod(0.2)) }
        for (at, size, hex) in [(V3(0, 5, 0), V3(4, 5, 4), 0xFF9E4A), (V3(0.6, 8, 0.4), V3(2.8, 4, 2.8), 0xFFC25C), (V3(-0.4, 10.6, 0), V3(1.6, 3, 1.6), 0xFFE58A)] as [(V3, V3, Int)] { model.glow.box(at: at, size: size, paint: Paint(hex, .plain, .still, grain: 0), turn: spin(0.6)) }
        model.glow.sway(0.8, from: 3, over: 9, leaf: 1)
        // 불가의 돌과 장작에는 눈이 앉지 않는다.
        model.solid.stamp(pit, at: .zero, open: 0)
        for (index, spot) in stumps.enumerated() { model.solid.stamp(VillageTrees.stump(), at: V3(spot.x, 0, spot.y), turns: index, open: 0.24) }
        return model
    }

    // MARK: 물가

    // 배의 그 자리(가운데에서)에서 발을 딛는 높이. 배 밖이면 nil이다. 뱃전, 걸터앉는 널, 바닥의 세 높이다.
    static func deck(_ at: SIMD2<Float>) -> Float? {
        let side = abs(at.x), ahead = at.y - 14
        guard side < (ahead < 0 ? 9.4 : 8.6 - ahead * 0.75), at.y > -16.4, ahead < 8.6 else { return nil }
        if side > 5.6 || at.y < -12.6 || ahead > -1 { return 7.5 }
        return abs(at.y + 6) < 2.6 || abs(at.y - 5) < 2.6 ? 5.6 : 2
    }
    static func boat() -> VillageMesh {
        var mesh = VillageMesh()
        let hull = Paint(0xF2A596, .plain), inside = Paint(wood, .plain), rail = Paint(0xFFF7E9, .plain, .matter, grain: 0)
        mesh.box(at: V3(0, 1, 0), size: V3(13, 2, 27), paint: inside)
        for x in [-7, 7] as [Float] { mesh.box(at: V3(x, 3.6, 0), size: V3(1.8, 6, 28), paint: hull); mesh.box(at: V3(x, 7, 0), size: V3(2.4, 1, 28.4), paint: rail) }
        mesh.box(at: V3(0, 3.6, -14), size: V3(15, 6, 1.8), paint: hull); mesh.box(at: V3(0, 7, -14), size: V3(16, 1, 2.4), paint: rail)
        for (index, width) in [12.6, 9.6, 6.4, 3].enumerated() as EnumeratedSequence<[Float]> { mesh.box(at: V3(0, 3.8 + Float(index) * 0.5, 14.8 + Float(index) * 2), size: V3(width, 6, 2.1), paint: hull); mesh.box(at: V3(0, 7.2 + Float(index) * 0.5, 14.8 + Float(index) * 2), size: V3(width + 1, 1, 2.2), paint: rail) }
        for z in [-6, 5] as [Float] { mesh.box(at: V3(0, 5, z), size: V3(13, 1.1, 4), paint: inside) }
        return mesh
    }

    // 파라솔과 수건.
    static func parasol() -> VillageModel {
        var model = VillageModel()
        let lean = roll(-0.12), cloth = [Paint(0xF6B5A6, .plain, .roof, grain: 0), Paint(0xFBD0C4, .plain, .roof, grain: 0)]
        model.solid.box(at: lean.act(V3(0, 18, 0)), size: V3(1.4, 38, 1.4), paint: Paint(0xFFF6E8, .plain, .matter, grain: 0), turn: lean)
        for index in 0..<8 {
            let turn = lean * spin(Float(index) * .pi / 4), paint = cloth[index % 2]
            model.solid.box(at: lean.act(V3(0, 35, 0)) + turn.act(V3(0, -0.8, 5.4)), size: V3(6.6, 0.9, 11), paint: paint, turn: turn * nod(0.24)); model.solid.box(at: lean.act(V3(0, 35, 0)) + turn.act(V3(0, -4.2, 14)), size: V3(12.6, 0.9, 8), paint: paint, turn: turn * nod(0.46))
        }
        // 깔개는 얇아야 앉은 펫이 묻히지 않는다.
        model.solid.box(at: V3(15, 0, 0.2), size: V3(12, 0.2, 24), paint: Paint(0xA9D3EA, .plain, .still, grain: 0))
        return model
    }
}
