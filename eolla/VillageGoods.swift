import AppKit
import SceneKit
import simd
import SwiftUI

// 큰 집의 진열대에 놓인 내 아이템과 그 이름표, 책상 위의 맥북(docs/feature-village.md).
// 방 안에 있는 동안 이름표가 모두 떠 있고, 아이템이나 이름표를 누르면 바로 입거나 먹이거나 연다(사용자 요청, 2026-12-29). 자리는 VillageHome이 정한다.

// 이번 프레임의 카메라. unit은 카메라에서 한 칸 떨어진 곳에서 화면 1pt가 차지하는 길이다.
nonisolated struct VillageLens {
    let eye: SIMD3<Float>, facing: simd_quatf, unit: Float, window: SIMD2<Float>

    // 화면에 놓이는 자리(보기의 왼쪽 위에서 센 pt)와 카메라에서의 깊이.
    func spot(_ point: SIMD3<Float>) -> (at: SIMD2<Float>, depth: Float) {
        let local = facing.inverse.act(point - eye), depth = -local.z, scale = 1 / (max(1, depth) * unit)
        return (SIMD2(window.x / 2 + local.x * scale, window.y / 2 - local.y * scale), depth)
    }

    // 화면의 네모를 그 깊이에 카메라를 보게 세운다. 한 변이 1인 판에 쓴다.
    func hang(_ node: SCNNode, on rect: CGRect, depth: Float) {
        let scale = unit * depth
        node.simdPosition = eye + facing.act(SIMD3((Float(rect.midX) - window.x / 2) * scale, (window.y / 2 - Float(rect.midY)) * scale, -depth))
        node.simdOrientation = facing
        node.simdScale = SIMD3(Float(rect.width) * scale, Float(rect.height) * scale, 1)
    }
}

// 아이템 하나의 이름표. 펫의 이름은 외곽선만 두른 글자이고, 이것은 누를 수 있는 것이라 화면의 버튼과 같은 흰 알약이다. 커서를 올리면 누르면 할 일로 바뀐다.
nonisolated final class VillageLabel: @unchecked Sendable {
    // 메인 스레드에서 그려 온 그림과 그 크기(pt).
    struct Look: @unchecked Sendable { let image: CGImage; let size: SIMD2<Float> }

    let node = SCNNode(geometry: SCNPlane(width: 1, height: 1))
    private let paint = SCNMaterial()
    private var idle: Look?, hover: Look?
    private var hovered = false
    private var opacity: Float = 0
    // 옆 이름표와 겹쳐 물러난 줄 수와, 거기까지 옮겨 가는 중인 높이.
    private var row = 0
    private var slide: Float = 0
    // 화면에 놓인 자리. 거두었으면 비어 있다.
    private(set) var rect = CGRect.null

    init() {
        paint.lightingModel = .constant
        paint.isDoubleSided = true
        paint.writesToDepthBuffer = false
        paint.blendMode = .alpha
        paint.diffuse.mipFilter = .linear
        node.geometry?.firstMaterial = paint
        node.castsShadow = false
        node.isHidden = true
        // 펫의 이름(60, 61)이 그 앞에 보인다.
        node.renderingOrder = 58
    }

    func write(idle: Look?, hover: Look?) {
        (self.idle, self.hover) = (idle, hover)
        show()
    }
    private func show() { paint.diffuse.contents = (hovered ? hover ?? idle : idle)?.image }

    // 물러날 수 있는 줄의 수와 한 줄의 높이. 진열대를 비스듬히 보면 이름이 겹치므로 계단처럼 어긋나게 둔다.
    private static let rows = 4, step: Float = 29

    // 창의 맨 위(제목 막대)를 비워 둔다.
    private static let brim: Float = 32

    // at에서 위(up)나 아래로 띄운다. foot은 아이템이 놓인 자리다. 가까이 서서 이름표가 창 위로 나갈 때와 버튼 줄에 닿을 때는 아이템이 보이는 동안 그 밑에 붙잡아 둔다. taken은 같은 단에서 먼저 놓은 이름표의 자리다. 네 줄로도 못 피하거나 화면의 글과 버튼(covers)에 가리면 거둔다.
    func place(at point: SIMD3<Float>, foot: SIMD3<Float>, up: Bool, lens: VillageLens, shown: Bool, hovered: Bool, taken: inout [CGRect], covers: [CGRect], dt: Float) {
        if hovered != self.hovered { self.hovered = hovered; show() }
        let (spot, depth) = lens.spot(point), size = (hovered ? hover ?? idle : idle)?.size ?? .zero, sole = lens.spot(foot).at.y
        // 겹치지 않았을 때의 높이. 물러난 줄과 창 끝에서 비켜선 만큼은 slide로 더한다.
        let level = up ? spot.y - 4 - size.y : spot.y + 4
        func seat(_ shift: Float) -> CGRect { CGRect(x: CGFloat(spot.x - size.x / 2), y: CGFloat(level + shift), width: CGFloat(size.x), height: CGFloat(size.y)) }
        // 창 끝이나 위에 놓인 버튼 줄에 닿으면 그 밑으로 내려온다. 그만한 자리가 없으면 거둔다.
        var stop = min(Self.brim, sole - size.y)
        if up {
            let edge = seat(max(0, stop - level)).insetBy(dx: -4, dy: -4)
            for cover in covers where cover.intersects(edge) && Float(cover.maxY) + 5 + size.y < sole + 6 { stop = max(stop, Float(cover.maxY) + 5) }
        }
        func shift(_ row: Int) -> Float { up ? max(stop - level, -Float(row) * Self.step) : Float(row) * Self.step }
        var visible = shown && depth > 12 && size.x > 0
        if visible {
            // 한번 물러난 이름표는 넉넉히 비었을 때만 돌아온다. 카메라가 조금 움직일 때마다 오르내리지 않는다.
            let open = (0..<Self.rows).first { index in
                let room = seat(shift(index)).insetBy(dx: index < row ? -9 : -2, dy: 0)
                return !taken.contains { $0.intersects(room) }
            }
            if let open { row = open } else { visible = hovered }
            if visible { taken.append(seat(shift(row))) }
        }
        let goal = shift(row)
        slide = dt == 0 || opacity < 0.02 ? goal : goal + (slide - goal) * exp(-dt / 0.07)
        let next = seat(slide)
        if visible, !hovered, covers.contains(where: { $0.insetBy(dx: -2, dy: -2).intersects(next) }) { visible = false }
        opacity += ((visible ? 1 : 0) - opacity) * (dt == 0 ? 1 : 1 - exp(-dt / 0.1))
        let hidden = opacity < 0.02 || depth <= 6
        if node.isHidden != hidden { node.isHidden = hidden }
        rect = visible ? next : .null
        guard !hidden else { return }
        node.opacity = CGFloat(opacity)
        // 제 아이템과 앞판에 파묻히지 않게 카메라 쪽으로 조금 당긴다. 앞을 지나는 펫보다는 뒤에 있다.
        lens.hang(node, on: next, depth: max(4, depth - (up ? 7 : 3)))
    }
}

nonisolated final class VillageGoods: @unchecked Sendable {
    typealias V2 = SIMD2<Float>
    typealias V3 = SIMD3<Float>

    // 진열대에 올릴 아이템 하나. node는 이 장면만 쓰는 도형이고 low와 high는 그 크기다. id는 놓을 때마다 새로 짓고, 마을에서 가리킨 것을 가려내는 데 쓴다(VillageWorld.Pick).
    struct Good { let item: String; let node: SCNNode; let low: V3; let high: V3; let id = UUID() }
    // 이름표에 쓸 그림. 아이템마다 하나씩이고, 입거나 써서 모습이 바뀌면 이것만 바꾼다. worn이면 펫이 입고 있어 진열대에는 이름표만 남는다.
    struct Sign: Sendable { let item: String; let name: String; let worn: Bool; let idle: VillageLabel.Look; let hover: VillageLabel.Look }
    struct Laptop { let node: SCNNode; let lines: [SCNNode] }

    // 진열대에 놓인 것 하나. size는 놓인 크기, swell은 커서를 올려 커진 정도, there는 진열대에 있는 정도다(펫이 입고 있으면 0).
    private struct Seat { let id: UUID; let item: String; let node: SCNNode; let at: V3; let size: V3; let scale: Float; let label: VillageLabel; let sign: (at: V3, up: Bool); var swell: Float = 0; var there: Float = 1 }

    let node = SCNNode()
    private var goods: [Seat] = []
    private var signs: [String: Sign] = [:]
    // 카메라가 진열대 속에 들어서면 함께 감춘다.
    private let shelf = SCNNode()
    private var lines: [SCNNode] = []
    private var typeAt: Double = 0
    // 아이템이 하나도 없을 때 진열대 위에 뜨는 글.
    private let empty = VillageLabel()

    // 방 안의 불빛. 진열대와 맥북만 비춘다. 방이 늘 환하므로 밤에 문밖에서 보아도 아이템이 어둡지 않다.
    static let mask = 8

    init() {
        node.isHidden = true
        node.addChildNode(shelf)
        node.addChildNode(empty.node)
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

    func furnish(_ next: [Good]) {
        for good in goods { for old in [good.node, good.label.node] { old.removeFromParentNode() } }
        let shown = next.prefix(VillageHome.seats)
        goods = shown.enumerated().map { index, good in
            let seat = VillageHome.seat(index, of: shown.count), size = good.high - good.low, scale = min(12.5 / max(0.1, size.x), min(11 / max(0.1, size.y), 10 / max(0.1, size.z)))
            // 가운데 아래를 축으로 커지게 한 겹 더 담는다.
            let holder = SCNNode(), label = VillageLabel()
            good.node.simdPosition = V3((good.low.x + good.high.x) / -2, -good.low.y, (good.low.z + good.high.z) / -2)
            holder.addChildNode(good.node)
            holder.simdScale = V3(repeating: scale)
            holder.simdPosition = seat
            shelf.addChildNode(holder)
            node.addChildNode(label.node)
            return Seat(id: good.id, item: good.item, node: holder, at: seat, size: size * scale, scale: scale, label: label, sign: VillageHome.sign(index, of: shown.count, top: size.y * scale))
        }
        name()
    }

    // 이름표를 새로 쓴다. none은 아이템이 하나도 없을 때의 글이다.
    func write(_ next: [Sign], none: VillageLabel.Look?) {
        signs = Dictionary(next.map { ($0.item, $0) }, uniquingKeysWith: { $1 })
        empty.write(idle: none, hover: nil)
        name()
    }
    private func name() { for good in goods { good.label.write(idle: signs[good.item]?.idle, hover: signs[good.item]?.hover) } }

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

    // home은 주인공이 방 안에 있는지다. 그동안 이름표가 모두 떠 있다. shut은 진열대가 비켜난 정도, hover는 커서가 가리킨 것, names는 화면에 뜬 펫의 이름이다. 그 자리는 비켜서 놓는다.
    func step(_ clock: Double, dt: Float, lens: VillageLens, home: Bool, shut: Float, hover: UUID?, names: [CGRect], covers: [CGRect], calm: Bool) {
        // 집에서 멀면 문 안이 보이지 않는다.
        let away = simd_length(lens.eye - VillageHome.center) > 420
        if node.isHidden != away { node.isHidden = away }
        guard !away else { near = false; return }
        let gone = shut > 0.5, rate = calm ? 0 : dt
        for child in [shelf, desk].compactMap({ $0 }) where child.isHidden != gone { child.isHidden = gone }
        near = home && !gone
        for up in [true, false] {
            var taken = names
            for index in goods.indices where goods[index].sign.up == up {
                let good = goods[index]
                good.label.place(at: good.sign.at, foot: good.at, up: up, lens: lens, shown: near, hovered: good.id == hover, taken: &taken, covers: covers, dt: rate)
            }
        }
        var taken: [CGRect] = []
        empty.place(at: VillageHome.seat(0, of: 1) + V3(0, 2, 0), foot: VillageHome.seat(0, of: 1), up: true, lens: lens, shown: near && goods.isEmpty, hovered: false, taken: &taken, covers: covers, dt: rate)
        // 가리킨 아이템은 조금 커진다. 펫이 입은 것은 진열대에서 빠졌다가 벗으면 돌아온다. 이름표에 따로 표시하지 않아도 어디 있는지 보인다(사용자 의견, 2026-12-29).
        func ease(_ now: Float, _ goal: Float) -> Float { rate == 0 || abs(goal - now) < 0.01 ? goal : now + (goal - now) * (1 - exp(-rate / 0.07)) }
        for index in goods.indices {
            let good = goods[index], swell = ease(good.swell, near && good.id == hover ? 1 : 0), there = ease(good.there, signs[good.item]?.worn == true ? 0 : 1)
            guard swell != good.swell || there != good.there else { continue }
            (goods[index].swell, goods[index].there) = (swell, there)
            good.node.simdScale = V3(repeating: good.scale * (1 + 0.1 * swell) * max(0.01, there))
            good.node.isHidden = there == 0
        }
        guard !calm, !gone, clock > typeAt, !lines.isEmpty else { return }
        // 화면의 코드 줄이 이따금 길어진다.
        typeAt = clock + .random(in: 0.5...1.6)
        let line = lines[Int.random(in: 0..<lines.count)]
        line.scale.z = line.scale.z > 0.85 ? 0.2 : min(1, line.scale.z + .random(in: 0.15...0.4))
    }
    private var near = false

    // 이름표를 모두 걷는다(VillageWorld.bare).
    func bare() { for label in goods.map(\.label) + [empty] { label.node.isHidden = true } }

    // 지금 누를 수 있는 아이템: 화면에 놓인 도형(rect)과 이름표(label), 카메라에서의 거리. 방 밖에서는 없다.
    func picks(_ lens: VillageLens) -> [VillageWorld.Pick] {
        guard near else { return [] }
        let screen = CGRect(x: 0, y: 0, width: CGFloat(lens.window.x), height: CGFloat(lens.window.y))
        return goods.compactMap { good in
            let (spot, depth) = lens.spot(good.at + V3(0, good.size.y / 2, 0)), scale = 1 / (max(1, depth) * lens.unit)
            let half = V2(max(good.size.x * scale / 2, 9), max(good.size.y * scale / 2, 9))
            let body = depth > 8 && good.there > 0.5 ? CGRect(x: CGFloat(spot.x - half.x), y: CGFloat(spot.y - half.y), width: CGFloat(half.x * 2), height: CGFloat(half.y * 2)) : .null
            guard body.intersects(screen) || good.label.rect.intersects(screen) else { return nil }
            return VillageWorld.Pick(id: good.id, name: signs[good.item]?.name ?? "", rect: body, label: good.label.rect, far: simd_length(good.at - lens.eye), main: false, egg: false, item: good.item)
        }
    }
}

// 보관함의 아이템을 진열대에 올릴 도형으로 만든다. 털색과 도형을 푸는 일이 메인 스레드의 것이라 여기서 다 만들어 넘긴다.
@MainActor extension VillageGoods {
    // 누르면 할 일.
    enum Act {
        case wear, takeOff, feed, open
        var title: String {
            switch self {
            case .wear: String(localized: "입기")
            case .takeOff: String(localized: "벗기")
            case .feed: String(localized: "먹이기")
            case .open: String(localized: "열기")
            }
        }
    }

    // 진열대에 올릴 것. record는 누르면 입거나 쓸 기록이고, count는 소모 아이템의 남은 수, block은 지금 할 수 없는 까닭이다.
    struct Owned: Equatable {
        let item: String
        let name: String
        let outfit: Bool
        var record = ""
        var count = 1
        var worn = false
        var act = Act.wear
        var block: String?
    }

    // 지금 쓸 수 있고 숨기지 않은 아이템을 내 아이템 화면과 같은 순서로, 같은 아이템은 한 번만 담는다.
    static func owned(_ store: PetStore, at now: Date = Date()) -> [Owned] {
        var list: [Owned] = []
        let pet = store.current
        for item in PetOutfits.all {
            // 같은 것이 여럿이면 입고 있는 것, 그다음 오래 쓸 수 있는 것을 고른다.
            let records = store.ownedOutfits.filter { $0.item == item.id && $0.isValid(at: now) && !store.isHidden($0.id) }
            guard let record = records.first(where: { pet?.wears($0.id) == true }) ?? records.max(by: { $0.expiresAt ?? .distantFuture < $1.expiresAt ?? .distantFuture }) else { continue }
            let worn = pet?.wears(record.id) == true, fits = pet.map { item.fits(family: $0.family, species: $0.species, stage: $0.shownStage) } ?? false
            let block = worn || fits ? nil : pet == nil || pet?.stage == .egg ? String(localized: "알에서 깨어나면 아이템을 입을 수 있어요.") : String(localized: "이 펫에게는 맞지 않아요")
            list.append(Owned(item: item.id, name: PetContent.localized(record.name ?? item.name), outfit: true, record: record.id, worn: worn, act: worn ? .takeOff : .wear, block: block))
        }
        for item in store.consumableDefinitions {
            // 먼저 끝나는 묶음부터 쓴다(PetStore.menuFoods와 같다).
            let grants = store.ownedConsumables.filter { $0.item == item.id && $0.isValid(at: now) && !store.isHidden($0.id) && store.remaining(in: $0) > 0 }
            guard let grant = grants.min(by: { ($0.expiresAt ?? .distantFuture, $0.receivedAt, $0.id) < ($1.expiresAt ?? .distantFuture, $1.receivedAt, $1.id) }) else { continue }
            // 보물상자를 열 수 없는 까닭은 길어서, 눌렀을 때 알림으로 알린다(VillageHost.use).
            list.append(Owned(item: item.id, name: PetContent.localized(grant.name ?? item.name), outfit: false, record: grant.id, count: grants.reduce(0) { $0 + store.remaining(in: $1) },
                              act: item.isChest ? .open : .feed, block: item.isChest ? nil : store.useBlock(item.id, grantID: grant.id)?.message))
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
            return Good(item: item.item, node: holder, low: low, high: high)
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

// MARK: 이름표의 그림과 버튼

// 이름표 하나. 모두 같은 흰 알약이다. 입고 있는 것은 진열대에서 빠지므로 글씨만 조금 옅게 쓰고, 소모 아이템은 남은 수를 적는다. 커서를 올리면 누르면 할 일이나 할 수 없는 까닭을 보인다.
struct VillageItemPill: View {
    let thing: VillageGoods.Owned
    var hovered = false
    @Environment(\.petGround) private var ground

    static let height: CGFloat = 26

    var body: some View {
        PetWhole {
            HStack(spacing: 5) {
                if hovered { Text(verbatim: thing.block ?? thing.act.title) } else {
                    Text(verbatim: Self.short(thing.name))
                    if !thing.outfit, thing.count > 1 { Text(verbatim: "\(thing.count)").foregroundStyle(PetPill.color(ground == .plate ? PetPill.deepInk : Self.soft)) }
                }
            }
            .petFont(12.5, .medium).monospacedDigit().lineLimit(1).fixedSize()
        }
        .foregroundStyle(PetPill.color(ground == .plate ? PetPill.deepInk : thing.worn && !hovered ? Self.soft : PetPill.ink))
        .padding(.horizontal, 11).frame(height: Self.height)
    }
    // 옅은 글씨. 흰 알약에서 대비가 5.8이다.
    private static let soft: UInt32 = 0x6B645E

    // 긴 이름은 옆 아이템을 덮지 않게 줄인다.
    private static func short(_ name: String) -> String {
        let font = PetFont.drawn(12.5) as NSFont, limit: CGFloat = 150
        func wide(_ text: String) -> CGFloat { (text as NSString).size(withAttributes: [.font: font]).width }
        guard wide(name) > limit else { return name }
        var text = name
        while !text.isEmpty, wide(text + "…") > limit { text.removeLast() }
        return text + "…"
    }

    // 아이템이 하나도 없을 때의 글.
    static func none(plated: Bool) -> VillageLabel.Look? { drawn(Text("아이템이 없어요").petFont(12.5, .medium).foregroundStyle(PetPill.color(PetPill.ink)).padding(.horizontal, 11).frame(height: height), tone: .milk, plated: plated) }

    // 메인 스레드에서 한 번 그려 둔다. 커서를 올렸을 때 판이 줄어들면 가장자리에 둔 커서가 들락날락하므로 이름보다 좁게 그리지 않는다.
    static func drawn(_ thing: VillageGoods.Owned, plated: Bool) -> VillageGoods.Sign? {
        guard let idle = drawn(VillageItemPill(thing: thing), tone: .milk, plated: plated),
              let hover = drawn(VillageItemPill(thing: thing, hovered: true).frame(minWidth: CGFloat(idle.size.x) - margin * 2), tone: .milk, hovered: true, faded: thing.block != nil, plated: plated) else { return nil }
        return VillageGoods.Sign(item: thing.item, name: thing.name, worn: thing.worn, idle: idle, hover: hover)
    }

    // 둘레가 잘리지 않게 한 점 넓게 그린다.
    private static let margin: CGFloat = 1
    static func drawn(_ view: some View, tone: PetPill.Tone, hovered: Bool = false, faded: Bool = false, plated: Bool) -> VillageLabel.Look? {
        let renderer = ImageRenderer(content: view.background { PetPill(tone: tone, hovered: hovered, faded: faded) }.padding(margin).environment(\.petGround, plated ? .plate : .village))
        renderer.scale = 3
        guard let image = renderer.cgImage else { return nil }
        return .init(image: image, size: SIMD2(Float(image.width), Float(image.height)) / 3)
    }
}

// 이름표와 같은 자리에 두는 보이지 않는 버튼. VoiceOver와 음성 명령과 키보드로도 아이템을 입고 쓴다. 마우스는 마을이 받는다(VillageHost.use).
struct VillageGoodsMarks: View {
    @ObservedObject private var host = VillageHost.shared

    var body: some View {
        GeometryReader { window in
            // 아이템이 화면 어디에 있는지는 그리는 스레드가 적어 둔다(VillageWorld.picks).
            TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                let screen = CGRect(origin: .zero, size: window.size)
                let spots = Dictionary((host.world?.picks ?? []).compactMap { pick in pick.item.map { ($0, pick.label.union(pick.rect).intersection(screen)) } }, uniquingKeysWith: { $1 })
                ZStack {
                    ForEach(host.goods ?? [], id: \.item) { thing in
                        if let spot = spots[thing.item], !spot.isNull { mark(thing, spot) }
                    }
                }
            }
        }
        .ignoresSafeArea()
    }

    private func mark(_ thing: VillageGoods.Owned, _ spot: CGRect) -> some View {
        Button { host.use(thing.item) } label: { Color.clear.frame(width: spot.width, height: spot.height) }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: thing.name))
            .accessibilityValue(thing.outfit ? thing.worn ? Text("사용 중") : Text(verbatim: "") : Text("\(thing.count)개"))
            .accessibilityHint(Text(verbatim: thing.block ?? thing.act.title))
            .accessibilityInputLabels([Text(verbatim: thing.name), Text(verbatim: thing.act.title + " " + thing.name)])
            .allowsHitTesting(false).position(x: spot.midX, y: spot.midY)
    }
}

// 진열대의 보물상자를 눌렀을 때 창 전체를 덮는 여는 연출과, 열 수 없을 때의 알림. 아이템 화면과 같다(PetItemsView).
struct VillageChestLayer: View {
    let calm: Bool
    @ObservedObject private var host = VillageHost.shared

    var body: some View {
        ZStack {
            if let chest = host.chest {
                PetChestOpeningView(item: chest.item, grantID: chest.grant, grantedName: chest.name) { host.chest = nil }.transition(.opacity)
            }
        }
        .animation(calm ? nil : .easeOut(duration: 0.25), value: host.chest?.grant)
        .petChestAlert($host.chestBlock)
    }
}

#Preview("아이템 이름표") {
    VStack(spacing: 12) {
        ForEach([VillageGoods.Owned(item: "a", name: "산타 모자", outfit: true), .init(item: "b", name: "털모자", outfit: true, worn: true, act: .takeOff), .init(item: "c", name: "슈퍼푸드", outfit: false, count: 3, act: .feed)], id: \.item) { thing in
            HStack {
                VillageItemPill(thing: thing).background { PetPill(tone: .milk) }
                VillageItemPill(thing: thing, hovered: true).background { PetPill(tone: .milk, hovered: true) }
            }
        }
    }
    .padding(40).background(Color(red: 0.96, green: 0.86, blue: 0.7)).environment(\.petGround, .village)
}
