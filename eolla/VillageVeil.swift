import Foundation
import SceneKit
import simd

// 카메라를 가리면 통째로 비켜나는 물건 하나(docs/feature-village.md). 나무, 바위, 풍차, 가로등, 큰 집의 벽마다 하나씩이다.
nonisolated struct VillageThing: Sendable {
    typealias V3 = SIMD3<Float>

    // 물건이 담긴 도형(VillagePlan)과 그 속의 자리.
    enum Sheet: Hashable, Sendable { case props(Int), home, glow }
    struct Part: Sendable { let sheet: Sheet; let range: Range<Int> }

    // 꼭짓점에 적힌 번호. 1부터 센다. 앞의 다섯은 큰 집의 벽과 살림이다(VillageHome.Piece).
    let id: UInt8
    var parts: [Part] = []
    // 차지한 자리. 칸마다 채운 높이를 VillageGrid와 같은 비트로 적는다.
    private(set) var low = V3(repeating: .infinity)
    private(set) var high = V3(repeating: -.infinity)
    private(set) var cells: [Int: UInt64] = [:]

    init(id: UInt8) { self.id = id }

    mutating func fill(_ mesh: VillageMesh, _ range: Range<Int>) {
        VillageGrid.layers(mesh, range) { at, bits in cells[at, default: 0] |= bits }
        mesh.faces(range) { low = simd_min(low, $0); high = simd_max(high, $1) }
    }

    func hides(_ p: V3) -> Bool {
        guard let level = VillageGrid.level(p.y), let at = VillageGrid.index(p.x, p.z), let bits = cells[at] else { return false }
        return bits >> UInt64(level) & 1 == 1
    }
    // 두 자리를 귀퉁이로 하는 네모에 걸치는지.
    func touches(_ from: V3, _ to: V3) -> Bool { simd_reduce_max(from - high) < 0 && simd_reduce_max(low - to) < 0 }
}

// 비켜난 정도. 물건의 번호마다 0(그대로)에서 1(없다)까지이고, 0인 것은 적지 않는다.
nonisolated struct VillageClearing: Sendable {
    // 풀이 비켜 눕는 자리(주인공)와 카메라의 자리.
    var hero = SIMD3<Float>(0, -999, 0)
    var eye = SIMD3<Float>.zero
    fileprivate(set) var gone: [UInt8: Float] = [:]

    func gone(_ piece: VillageHome.Piece) -> Float { gone[UInt8(piece.rawValue)] ?? 0 }
    // 큰 집의 북, 남, 서, 동쪽 벽과 진열대.
    var walls: SIMD4<Float> { SIMD4(gone(.north), gone(.south), gone(.west), gone(.east)) }
    var stand: Float { gone(.stand) }
}

// 카메라를 가리는 물건을 통째로 옅게 했다가 치운다. 전에는 둘레만 점점이 뚫어 보였는데, 점무늬가 지직거리고 잎이 토막 나 보였다(사용자 의견, 2026-12-29).
// 비켜나는 동안 도형 덩어리에서는 그 물건을 빼고(VillageShade), 같은 자리에 그 물건만 따로 그려 옅게 한다. 먼저 깊이만 그려 두어 뒤쪽 면이 비쳐 겹치지 않는다. 땅의 그림자는 그대로 둔다.
nonisolated final class VillageVeil: @unchecked Sendable {
    let node = SCNNode()
    private(set) var clearing = VillageClearing()
    private let scenery: VillageScenery
    private let things: [UInt8: VillageThing]
    // 물건을 따라 움직여 따로 그리는 것(풍차의 날개).
    private let followers: [UInt8: SCNNode]
    private var ghosts: [UInt8: SCNNode] = [:]
    // 비켜난 뒤로 그 자리를 지키는 남은 시간. 나무 사이를 지날 때 깜빡이지 않는다.
    private var stays: [UInt8: Float] = [:]
    private var look: VillageLook
    // 처음 비켜날 때 화면이 멈칫하지 않게, 보이기 전에 한 번 그려 그래픽 장치가 준비하게 한다.
    private var warm: SCNNode?
    private var frames = 0

    init(_ things: [VillageThing], scenery: VillageScenery, followers: [UInt8: SCNNode] = [:]) {
        self.things = Dictionary(uniqueKeysWithValues: things.map { ($0.id, $0) })
        self.scenery = scenery
        self.followers = followers
        look = scenery.look
        warm = things.first { thing in thing.parts.contains { $0.sheet == .glow } }.map { ghost($0, everywhere: true) }
        if let warm { warm.opacity = 0.01; node.addChildNode(warm) }
    }

    // leaving은 지금 가리는 물건이다. dt가 0이거나 움직임을 줄였으면 바로 바뀐다.
    func step(_ dt: Float, leaving: Set<UInt8>, hero: SIMD3<Float>, eye: SIMD3<Float>, calm: Bool) {
        frames += 1
        if frames > 3, let old = warm { old.removeFromParentNode(); warm = nil }
        (clearing.hero, clearing.eye) = (hero, eye)
        if look != scenery.look { repaint() }
        let quick = dt == 0 || calm
        for id in leaving { stays[id] = id <= UInt8(VillageHome.Piece.stand.rawValue) ? 0 : 0.5 }
        for id in Set(stays.keys).union(clearing.gone.keys) {
            let left = stays[id] ?? -1
            if !leaving.contains(id) { stays[id] = left > dt && !quick ? left - dt : nil }
            let away = stays[id] != nil, now = clearing.gone[id] ?? 0
            let next = quick ? (away ? 1 : 0) : min(1, max(0, now + (away ? dt / 0.2 : -dt / 0.32)))
            clearing.gone[id] = next > 0 ? next : nil
            show(id, next)
        }
    }

    private func show(_ id: UInt8, _ gone: Float) {
        let left = CGFloat(1 - VillageActor.ease(gone))
        if let follower = followers[id] { (follower.opacity, follower.isHidden) = (left, gone >= 1) }
        guard gone > 0, gone < 1, let thing = things[id] else { ghosts.removeValue(forKey: id)?.removeFromParentNode(); return }
        let ghost = ghosts[id] ?? ghost(thing)
        if ghosts[id] == nil { ghosts[id] = ghost; node.addChildNode(ghost) }
        ghost.opacity = left
    }

    // 물건 하나만 그리는 도형. everywhere면 화면 밖에 있어도 그린다.
    private func ghost(_ thing: VillageThing, everywhere: Bool = false) -> SCNNode {
        let root = SCNNode(), skirt = SIMD3<Float>(repeating: 4), box = everywhere ? (SCNVector3(-6000, -6000, -6000), SCNVector3(6000, 6000, 6000)) : (SCNVector3(thing.low - skirt), SCNVector3(thing.high + skirt))
        for part in thing.parts {
            for (material, order) in [(scenery.shade.depth, 6), (part.sheet == .glow ? scenery.shade.paleGlow : scenery.shade.pale, 7)] {
                guard let geometry = scenery.part(part, material) else { continue }
                geometry.boundingBox = box
                let child = SCNNode(geometry: geometry)
                child.castsShadow = false
                child.renderingOrder = order
                root.addChildNode(child)
            }
        }
        return root
    }

    // 날씨가 바뀌면 도형의 색도 바뀐다.
    private func repaint() {
        look = scenery.look
        for (id, old) in ghosts {
            old.removeFromParentNode()
            guard let thing = things[id] else { continue }
            let new = ghost(thing)
            new.opacity = old.opacity
            ghosts[id] = new
            node.addChildNode(new)
        }
    }
}
