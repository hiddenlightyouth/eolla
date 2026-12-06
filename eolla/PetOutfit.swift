import AppKit
import SceneKit

// 펫이 입는 치장 아이템 하나(EOLLA-292). 앱 번들의 items.json에서 읽는다. docs/pet-development.md
// 아이템은 받아야 입는다(PetOwnedOutfit). 관리자가 프로모션 코드나 선물로 주고, 받는 순간 서버가 쓸 수 있는 기간을 정한다.
// 종류(category)가 입는 자리다(머리, 목, 몸통, 다리). 자리마다 하나씩 동시에 입고, 펫마다 PetRecord.worn에 자리별 받은 기록 id를 저장한다.
// 모양(shape)만 Swift에 있고, 이름, 색, 입을 수 있는 종족과 종과 단계는 데이터가 정한다.
nonisolated struct PetOutfit: Decodable, Identifiable, Sendable {
    let id: String
    // 블록 모양 이름. 지금은 "collar"(목줄)와 "santa-hat"(산타 모자) 둘이다. 이 버전이 모르는 모양의 아이템은 목록에서 뺀다.
    let shape: String
    // 입는 자리이자 아이템 화면에서 묶는 종류 id(items.json의 categories: head, neck, body, legs). 비우면 아이템 id를 자리로 쓴다.
    let category: String?
    let name: [String: String]
    // 아이템 화면 설명 창에 보이는 한두 줄 설명. 없으면 적지 않는다.
    let description: [String: String]?
    // 입을 수 있는 종족 id(종족 파일의 id). 비우면 모든 종족이다.
    let families: [String]?
    // 입을 수 있는 종 id. 비우면 위 종족의 모든 종이다.
    let species: [String]?
    // 입을 수 있는 보이는 단계("baby", "little", "grown"). 비우면 알을 뺀 모든 단계다. 알은 머리가 없어 어떤 아이템도 입지 않는다.
    let stages: [String]?
    // 모양의 두 색(RRGGBB). main은 바탕(모자 몸통, 목줄 띠), accent는 장식(모자 털, 목줄 방울)이다. 없으면 모양의 기본색이다.
    let colors: [String: String]?
    // 이 아이템을 그릴 수 있는 가장 낮은 앱 버전("1.2.0"). 서버의 아이템 표에도 같은 값을 두어, 이보다 옛 앱에는 선물과 코드를 주지 않는다.
    // 앱도 이 값보다 옛 버전이면 목록에서 뺀다(번들 데이터를 나중 버전에서 가져다 쓰는 경우를 막는다).
    let minVersion: String?
    // 모양을 붙일 몸 부위("head", "body"). 비우면 머리다. 몸통이나 다리 아이템은 "body"로 두면 고개를 숙여도 따라 움직이지 않는다.
    // 이 버전에 없는 부위 이름이면 목록에서 뺀다(supported).
    var attach: String? = nil

    static let parts: Set<String> = ["head", "body"]
    var part: String { attach ?? "head" }
    var supported: Bool { (minVersion.map { PetGifts.appVersion(atLeast: $0) } ?? true) && Self.parts.contains(part) }
    var slot: String { category ?? id }
    // 그릴 크기. 사용자가 고르지 않는다(EOLLA-298, 사용자 결정 2026-12-06). 머리에 쓰는 것(모자)은 가장 작게, 나머지(목줄 등)는 중간이다.
    var size: PetOutfitSize { slot == "head" ? .small : .medium }

    // 펫(종족, 종, 보이는 단계)이 이 아이템을 입을 수 있는지.
    func fits(family: String?, species: String, stage: PetStage) -> Bool {
        guard stage != .egg else { return false }
        if let families, !families.isEmpty, !families.contains(family ?? PetContent.defaultFamily) { return false }
        if let allowed = self.species, !allowed.isEmpty, !allowed.contains(species) { return false }
        if let stages, !stages.isEmpty, !stages.contains(stage.rawValue) { return false }
        return true
    }
}

// 받은 아이템 하나(EOLLA-292). 선물이나 코드로 받을 때마다 하나씩 생기고 SavedHabitat.outfits에 모은다(iCloud로 다른 Mac과 같이 쓴다).
// 서버는 받는 순간에만 확인한다. 받은 때와 끝나는 때를 서버가 정해 주고, 그 뒤로는 이 기기의 시계로 남은 시간을 센다.
// 끝나는 때가 없으면 무기한이다. 기한이 지나도 기록은 지우지 않는다(같은 아이템을 다시 받으면 새 기록이 생긴다).
nonisolated struct PetOwnedOutfit: Codable, Equatable, Identifiable, Sendable {
    // 받은 기록의 id. 서버가 준 id(선물, 코드)라 두 Mac에서 합쳐도 겹치지 않는다.
    let id: String
    // 아이템 id(items.json). 이 버전이 모르는 아이템이어도 기록은 지키고 화면에만 안 보인다.
    let item: String
    let receivedAt: Date
    let expiresAt: Date?
    var name: [String: String]? = nil
    var description: [String: String]? = nil
    var source: String?
    // 관리자가 선물이나 코드에 붙인 메시지. 아이템 설명 창에 아이템 종류와 상관없이 보인다(2026-12-06).
    var message: String? = nil

    func isValid(at date: Date = Date()) -> Bool { expiresAt.map { date < $0 } ?? true }
}

// 쓰면 없어지는 아이템(EOLLA-292). 예: 슈퍼푸드는 먹이면 포만감이 바로 가득 찬다. 여러 개를 가질 수 있다.
// 효과(effect)만 Swift에 있고 이름, 설명, 그림(음식 블록 모델)은 데이터가 정한다. 이 버전이 모르는 효과의 아이템은 목록에서 뺀다.
// 보물상자(EOLLA-295)도 소모 아이템이다. 효과가 "open-chest"이고 chest에 나오는 것과 확률을 적는다(docs/feature-chests.md).
// 관리자가 만든 커스텀 상자는 번들에 없으므로 서버가 이 정의를 통째로 선물과 코드에 실어 보내고, 받은 기록(PetOwnedConsumable.definition)에 같이 저장한다.
nonisolated struct PetConsumable: Codable, Equatable, Identifiable, Sendable {
    let id: String
    var category: String?
    // "fill-needs": 배고픔과 목마름을 모두 가득 채우고 먹는 모습을 보인다. "open-chest": 보물상자를 열어 알 하나를 받는다.
    let effect: String
    // food-models.json의 블록 모델. 카드 그림과 먹는 모습에 쓴다. 보물상자는 비우고 chest.colors로 상자를 그린다.
    var model: String?
    let name: [String: String]
    var description: [String: String]?
    var minVersion: String?
    // 보물상자의 내용(effect가 "open-chest"일 때).
    var chest: PetChest?

    var kind: PetConsumableEffect? { PetConsumableEffect(rawValue: effect) }
    // 이 버전이 쓸 줄 아는 효과이고, 그 효과에 필요한 내용이 있어야 보인다. 내용이 빠진 상자(chest 없음)를 쓰면 보상 없이 하나가 줄었다.
    var supported: Bool {
        guard let kind, minVersion.map({ PetGifts.appVersion(atLeast: $0) }) ?? true else { return false }
        return kind != .openChest || chest != nil
    }
    var isChest: Bool { kind == .openChest && chest != nil }
}

// 소모 아이템 효과(EOLLA-292, EOLLA-295). 새 효과는 여기에 사례를 더하고 PetStore.useConsumable의 실행과 칸의 안내(PetItemState)를 같이 정한다.
// 음식이 아닌 효과(교환권, 바로 적용하는 아이템)가 먹이 조건과 "먹여요" 안내를 따라가지 않도록 효과마다 따로 정한다.
nonisolated enum PetConsumableEffect: String, CaseIterable, Sendable {
    // 배고픔과 목마름을 모두 채우고 먹는 모습을 보인다.
    case fillNeeds = "fill-needs"
    // 보물상자를 열어 알 하나를 받는다(여는 화면에서 연다).
    case openChest = "open-chest"

    // 펫이 먹는 효과인지. 먹는 효과는 지금 펫이 알이 아니고 먹이를 줄 수 있을 때만 쓴다.
    var feeds: Bool { self == .fillNeeds }
}

// 펫 우클릭 메뉴의 "아이템"에 보이는 음식 아이템 한 줄(PetStore.menuFoods). grantID는 누르면 먼저 쓸 묶음이다.
nonisolated struct PetMenuFood: Equatable, Sendable {
    let item: String
    let grantID: String
    let name: String
    var count: Int
    let usable: Bool
}

// 소모 아이템(보물상자 말고)을 지금 쓸 수 없는 까닭(PetStore.useBlock). 아이템 화면의 설명 창과 VoiceOver가 이 글을 읽는다.
nonisolated enum PetUseBlock: String, Sendable {
    // 남은 것이 없다.
    case empty
    // 남은 것은 있지만 기한이 지났다.
    case expired
    // 이 버전이 모르는 효과다.
    case updateRequired = "update_required"
    // 나온 펫이 없다.
    case noPet = "no_pet"
    // 나온 펫이 아직 알이다.
    case egg
    // 먹는 중이거나 지금 먹일 수 없다(PetStore.canFeed).
    case cannotFeed = "cannot_feed"
    // 보물상자는 여는 화면에서 연다(PetStore.chestBlock).
    case chest

    var message: String {
        switch self {
        case .empty: String(localized: "남은 아이템이 없어요")
        case .expired: String(localized: "기한이 지나 쓸 수 없어요")
        case .updateRequired: String(localized: "앱을 업데이트하면 쓸 수 있어요")
        case .noPet: String(localized: "펫을 데리고 나오면 쓸 수 있어요")
        case .egg: String(localized: "알에서 깨어나면 쓸 수 있어요")
        case .cannotFeed: String(localized: "지금은 먹일 수 없어요")
        case .chest: String(localized: "누르면 보물상자를 열어요")
        }
    }
}

// 받은 소모 아이템 묶음 하나. 선물이나 코드 한 번에 count개를 받는다. 남은 수는 이 묶음을 쓴 기록(PetConsumableUse)을 빼서 센다.
// 수를 직접 줄여 저장하지 않는다. 두 Mac이 iCloud로 합칠 때 받은 기록과 쓴 기록을 모두 합치기만 하면 남은 수가 맞는다.
nonisolated struct PetOwnedConsumable: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let item: String
    let count: Int
    let receivedAt: Date
    let expiresAt: Date?
    var name: [String: String]? = nil
    var description: [String: String]? = nil
    var source: String?
    // 관리자가 선물이나 코드에 붙인 메시지. 아이템 설명 창에 아이템 종류와 상관없이 보인다(2026-12-06).
    var message: String? = nil
    // 서버가 같이 보낸 아이템 정의(관리자가 만든 커스텀 보물상자처럼 앱 번들에 없는 아이템). 번들에 같은 id가 있으면 번들을 따른다.
    var definition: PetConsumable? = nil

    func isValid(at date: Date = Date()) -> Bool { expiresAt.map { date < $0 } ?? true }
}

// 소모 아이템을 한 번 쓴 기록. 어느 묶음(grant)에서 썼는지 남긴다.
// 보물상자는 어떤 알(pet)이 나왔는지와 그 결과(result)를 같이 남긴다. 쓴 기록(아이템 키)과 알(펫 키)은 다른 키에 저장되므로,
// 한쪽만 다른 Mac에 닿거나 넘친 펫 정리로 알이 지워져도 이 기록으로 같은 알을 되살리거나 상자를 돌려준다(PetStore.reconcileChestEggs).
nonisolated struct PetConsumableUse: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let grant: String
    let at: Date
    var pet: UUID? = nil
    var result: PetChestDraw? = nil
}

// 카드 숨기기(EOLLA-292). 지급 기록 id로 구분한다. 나중에 바꾼 쪽이 이기도록 시각을 같이 둔다.
nonisolated struct PetItemFlag: Codable, Equatable, Sendable {
    var hidden: Bool
    var changedAt: Date
}

// 장면에 입힐 아이템 하나(아이템 id와 크기). 자리마다 하나씩 여럿을 준다.
nonisolated struct PetWornOutfit: Equatable, Sendable {
    let item: String
    let size: PetOutfitSize
}

// 서버가 준 받은 기록(선물, 코드). kind로 치장과 소모 아이템을 나눈다. 서버가 kind를 주지 않으면 이 버전의 데이터로 가린다.
nonisolated struct PetGrant: Equatable, Sendable {
    enum Kind: String, Sendable { case outfit, consumable }
    let id: String
    let item: String
    let kind: Kind
    let count: Int
    let receivedAt: Date
    let expiresAt: Date?
    let source: String
    var name: [String: String]? = nil
    var description: [String: String]? = nil
    // 앱 번들에 없는 소모 아이템(커스텀 보물상자)의 정의. 서버가 준다.
    var definition: PetConsumable? = nil
    // 관리자 메시지. 선물은 선물의 메시지, 코드는 코드에 붙인 메시지다.
    var message: String? = nil
}

// 아이템 종류(머리, 목, 몸통, 다리, 음식, 기타). 아이템 화면 위쪽의 묶음 단추와 "전체"의 묶음 제목이 되고, 순서는 items.json에 적은 순서다.
// 새 종류는 데이터에 더하기만 하면 된다.
nonisolated struct PetOutfitCategory: Decodable, Identifiable, Sendable {
    let id: String
    let name: [String: String]
}

nonisolated enum PetOutfitSize: String, CaseIterable, Identifiable, Sendable {
    case small, medium, large
    var id: String { rawValue }
    var scale: Float {
        switch self {
        case .small: 0.8
        case .medium: 1
        case .large: 1.22
        }
    }
}

enum PetOutfits {
    // 이 버전이 그릴 줄 아는 모양.
    static let shapes: Set<String> = ["collar", "santa-hat"]

    // 이 버전이 쓸 줄 아는 소모 아이템 효과.
    nonisolated static let effects: Set<String> = Set(PetConsumableEffect.allCases.map(\.rawValue))

    // 항목 하나를 읽지 못해도 나머지는 읽는다. 전에는 한 항목의 오타로 종류, 치장, 소모 아이템이 모두 비었다.
    // 읽지 못한 항목은 invalidEntries에 남고, 상태 검사(scripts/check-pet-state.swift)가 출시 전에 잡는다.
    private struct Lossy<T: Decodable>: Decodable {
        let value: T?
        let problem: String?
        init(from decoder: Decoder) throws {
            do {
                value = try T(from: decoder)
                problem = nil
            } catch {
                value = nil
                let id = (try? decoder.container(keyedBy: Key.self).decode(String.self, forKey: Key(stringValue: "id")!)) ?? "?"
                problem = "\(T.self) \(id): \(error)"
            }
        }
        private struct Key: CodingKey {
            var stringValue: String
            var intValue: Int? { nil }
            init?(stringValue: String) { self.stringValue = stringValue }
            init?(intValue: Int) { nil }
        }
    }

    private struct File: Decodable {
        let outfits: [Lossy<PetOutfit>]?
        let consumables: [Lossy<PetConsumable>]?
        let categories: [Lossy<PetOutfitCategory>]?
    }

    private static let file: File? = {
        guard let url = Bundle.main.url(forResource: "items", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(File.self, from: data)
    }()

    // 아이템을 붙일 수 있는 몸 부위(PetOutfit.attach).
    static var attachParts: Set<String> { PetOutfit.parts }

    // items.json에서 읽지 못한 항목(종류와 id, 까닭). 비어 있어야 정상이다.
    static var invalidEntries: [String] {
        guard let file else { return ["items.json"] }
        return (file.outfits ?? []).compactMap(\.problem) + (file.consumables ?? []).compactMap(\.problem) + (file.categories ?? []).compactMap(\.problem)
    }

    static let all: [PetOutfit] = (file?.outfits ?? []).compactMap(\.value).filter { shapes.contains($0.shape) && $0.supported }
    static let consumables: [PetConsumable] = (file?.consumables ?? []).compactMap(\.value).filter(\.supported)

    // 종류 전체(데이터 순서). 아이템이 아직 없는 종류(몸통, 다리, 기타)도 단추는 보인다.
    static let categories: [PetOutfitCategory] = (file?.categories ?? []).compactMap(\.value)
    // 종류가 없거나 이 버전이 모르는 종류인 아이템은 "기타"에 보인다.
    static let otherCategory = "etc"
    static func displayCategory(_ id: String?) -> String {
        guard let id, categories.contains(where: { $0.id == id }) else { return otherCategory }
        return id
    }

    static func find(_ id: String?) -> PetOutfit? { id.flatMap { id in all.first { $0.id == id } } }
    static func consumable(_ id: String?) -> PetConsumable? { id.flatMap { id in consumables.first { $0.id == id } } }
    static func isConsumable(_ id: String) -> Bool { file?.consumables?.contains { $0.value?.id == id } ?? false }

    // 블록 모양은 종족 파일에 두지 않고 모델의 머리와 몸 크기에서 잰다. 그래서 새 종족과 품종도 Swift를 고치지 않고 입는다.
    // 모양은 머리 노드 안 좌표로 만들어 머리를 부모로 붙인다. 고개를 숙이거나 걷기, 잠, 들림 자세로 바뀌어도 머리를 따라간다.
    // 자세 모델은 머리 블록을 앉은 모델에서 그대로 옮기므로(scripts/models/poses.mjs) 앉은 모델 하나로 재면 모든 자세에 맞는다.
    static func node(_ outfit: PetOutfit, base: VoxelModel, size: PetOutfitSize = .medium) -> SCNNode? {
        let key = "\(outfit.id)/\(base.id)/\(size.rawValue)"
        if let ready = templates[key] { return ready?.clone() }
        let made = blocksNode(outfit, base: base, scale: size.scale)?.flattenedClone()
        made?.name = "outfit"
        made?.categoryBitMask = PetEffects.foodMask
        templates[key] = .some(made)
        return made?.clone()
    }

    private static var templates: [String: SCNNode?] = [:]

    private struct Block {
        var center: SIMD3<Float>
        var size: SIMD3<Float>
        var color: String
    }

    // 머리 노드 안 좌표의 블록 목록을 같은 색끼리 묶어 노드 하나로 합친다. 조명은 받되 클릭 판정에서는 빠진다(맥북과 같은 foodMask).
    // 둥글게 몸을 만 잠 자세에서는 목이 바닥에 묻혀 목줄 고리가 얼굴 앞에 떠 보였다. 그 자세에서는 목줄을 숨긴다.
    static func hidden(_ outfit: PetOutfit, pose id: String) -> Bool {
        outfit.shape == "collar" && id.hasSuffix("-sleep")
    }

    static func blocksNode(_ outfit: PetOutfit, base: VoxelModel, scale: Float) -> SCNNode? {
        guard base.stage != "egg", let pivot = base.pivots[outfit.part] ?? (outfit.part == "body" ? [0, 0, 0] : nil) else { return nil }
        // 붙일 부위 노드 안 좌표로 만든다(PetSceneController.dressHead가 그 부위에 붙인다).
        let origin = SIMD3<Float>(pivot[0], pivot[1], pivot[2])
        let head = base.cells.filter { $0.part == "head" }
        let body = base.cells.filter { $0.part == "body" }
        guard !head.isEmpty else { return nil }
        let main = outfit.colors?["main"] ?? "D9373B"
        let accent = outfit.colors?["accent"] ?? (outfit.shape == "collar" ? "F2B632" : "F7F4EE")
        let blocks = switch outfit.shape {
        case "santa-hat": santaHat(head: head, main: main, accent: accent, scale: scale)
        case "collar": collar(head: head, body: body, main: main, accent: accent, scale: scale)
        default: [Block]()
        }
        guard !blocks.isEmpty else { return nil }
        let group = SCNNode()
        var materials: [String: SCNMaterial] = [:]
        for block in blocks {
            let material = materials[block.color] ?? {
                let material = SCNMaterial()
                material.lightingModel = .lambert
                let color = Self.color(block.color)
                material.diffuse.contents = color
                // 밝은 장식(흰 털, 금빛)은 펫의 배처럼 조금 스스로 밝혀 그늘에서 회색으로 죽지 않게 한다.
                let bright = (color.usingColorSpace(.sRGB)?.brightnessComponent ?? 0) > 0.85
                material.emission.contents = bright ? color.blended(withFraction: 0.82, of: .black) : NSColor.black
                return material
            }()
            materials[block.color] = material
            let box = SCNBox(width: CGFloat(block.size.x), height: CGFloat(block.size.y), length: CGFloat(block.size.z), chamferRadius: 0)
            box.materials = [material]
            let node = SCNNode(geometry: box)
            let local = block.center - origin
            node.position = SCNVector3(local.x, local.y, local.z)
            group.addChildNode(node)
        }
        return group
    }

    static func color(_ hex: String) -> NSColor {
        let value = Int(hex, radix: 16) ?? 0
        return NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255, blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }

    // 바탕보다 한 단계 짙은 색(모자 끝, 목줄 고리).
    private static func darker(_ hex: String) -> String {
        let value = Int(hex, radix: 16) ?? 0
        let channels = [(value >> 16) & 0xFF, (value >> 8) & 0xFF, value & 0xFF].map { Int(Double($0) * 0.82) }
        return String(format: "%02X%02X%02X", channels[0], channels[1], channels[2])
    }

    // 머리 블록을 x 한 칸 단위 기둥으로 나눠 기둥마다 맨 위 높이를 잰다. 귀와 볏처럼 솟은 기둥은 정수리가 아니다.
    private static func columnTops(_ head: [VoxelModel.Cell]) -> [Int: Float] {
        var tops: [Int: Float] = [:]
        for cell in head {
            let column = Int(cell.p[0].rounded())
            tops[column] = max(tops[column] ?? -.infinity, cell.p[1] + cell.s[1] / 2)
        }
        return tops
    }

    // 산타 모자. 흰 털 테두리, 위로 갈수록 좁아지며 뒤로 꺾이는 빨간 몸통, 끝의 흰 방울 순서다.
    // 테두리 폭은 정수리(가운데 기둥) 높이와 한 칸 안팎으로 같은 기둥까지만 덮는다. 고양이 귀처럼 솟은 기둥은 모자 옆으로 나온다.
    // 그래도 머리 폭의 30%에서 38% 사이로 둔다. 너무 좁으면 볏이 있는 도마뱀에서 모자가 바늘처럼 보였다.
    private static func santaHat(head: [VoxelModel.Cell], main: String, accent: String, scale: Float) -> [Block] {
        let tops = columnTops(head)
        let minX = head.map { $0.p[0] - $0.s[0] / 2 }.min() ?? 0
        let maxX = head.map { $0.p[0] + $0.s[0] / 2 }.max() ?? 0
        let width = maxX - minX
        let middle = (minX + maxX) / 2
        let column = Int(middle.rounded())
        let crown = tops[column] ?? (head.map { $0.p[1] + $0.s[1] / 2 }.max() ?? 0)
        var span: Float = 0.5
        var step = 1
        while let left = tops[column - step], let right = tops[column + step], max(left, right) <= crown + 1.1 {
            span = Float(step) + 0.5
            step += 1
        }
        // 털이 풍성해 머리가 아주 넓은 품종(페르시안)에서 모자가 지나치게 커지지 않게 4.2칸을 넘기지 않는다.
        let half = min(max(span + 0.5, width * 0.3), width * 0.38, 4.2)
        // 테두리는 덮는 기둥 가운데 가장 높은 곳까지 올라가고, 아래로는 정수리보다 조금 내려와 틈이 보이지 않게 한다.
        let covered = tops.filter { Float($0.key) >= middle - half && Float($0.key) <= middle + half }.values
        let top = covered.max() ?? crown
        let brimBottom = crown - 0.4
        // 귀가 정수리보다 훨씬 높은 종(코기)에서 테두리가 귀 끝까지 올라가면 요리사 모자처럼 두꺼웠다. 2.6칸을 넘기지 않고, 넘는 귀는 테두리 밖으로 나온다.
        let brimTop = min(max(top + 0.6, crown + 1.4), crown + 2.2)
        // 앞뒤는 정수리 근처 블록의 깊이를 따른다. 얼굴 쪽으로 너무 나오면 눈을 가리므로 머리 가운데에서 조금 뒤로 둔다.
        let upper = head.filter { $0.p[1] + $0.s[1] / 2 >= crown - 1.5 }
        let minZ = upper.map { $0.p[2] - $0.s[2] / 2 }.min() ?? -2
        let maxZ = upper.map { $0.p[2] + $0.s[2] / 2 }.max() ?? 2
        let depth = min(maxZ - minZ, half * 2) * 0.86
        let centerZ = (minZ + maxZ) / 2 - 0.3
        var blocks = [Block(center: [middle, (brimBottom + brimTop) / 2, centerZ], size: [half * 2 + 0.5, brimTop - brimBottom, depth + 0.5], color: accent)]
        // 몸통: 세 층이 좁아지며 올라가고, 끝은 옆과 뒤로 꺾여 아래로 처진다. 끝의 방울이 그 아래에 매달린다.
        // 층마다 x(옆)와 z(뒤)로 조금씩 밀어 모자가 한쪽으로 기운다. -x 쪽은 바탕화면 기본 방향(yaw 0.5)에서 보는 사람 쪽이다.
        let layers: [(width: Float, rise: Float, side: Float, back: Float, height: Float)] = [
            (0.84, 0.0, 0.0, 0.0, 1.0), (0.62, 1.0, 0.1, 0.12, 0.9), (0.42, 1.85, 0.28, 0.3, 0.8), (0.3, 2.35, 0.62, 0.5, 0.6),
        ]
        let unit = max(1.0, half * 0.55)
        var tip = SIMD3<Float>(middle, brimTop, centerZ)
        for (index, layer) in layers.enumerated() {
            let last = index == layers.count - 1
            let w = max(1, half * 2 * layer.width)
            let d = max(1, depth * layer.width)
            let h = unit * layer.height
            let y = brimTop + unit * layer.rise + h / 2
            let x = middle - half * layer.side
            let z = centerZ - half * layer.back
            blocks.append(Block(center: [x, y, z], size: [w, h, d], color: last ? darker(main) : main))
            tip = [x - w / 2, y, z]
        }
        // 방울은 꺾인 끝의 바깥에 매달려 아래로 처진다.
        let ball = max(1.1, half * 0.42)
        blocks.append(Block(center: [tip.x - ball * 0.2, tip.y - ball * 0.55, tip.z], size: [ball, ball, ball], color: accent))
        // 크기: 테두리 아래 가운데를 기준으로 키우고 줄인다. 머리에 얹힌 자리는 그대로다.
        let anchor = SIMD3<Float>(middle, brimBottom, centerZ)
        return blocks.map { Block(center: anchor + ($0.center - anchor) * scale, size: $0.size * scale, color: $0.color) }
    }

    // 목줄. 머리 바로 아래 목을 한 바퀴 두르는 띠와, 앞 가운데에 매단 방울 순서다.
    // 띠는 목 높이의 몸 단면과 턱 아래 머리 단면을 함께 감싼다. 털이 풍성해 머리가 몸을 덮는 품종(페르시안 등)도 띠가 보인다.
    private static func collar(head: [VoxelModel.Cell], body: [VoxelModel.Cell], main: String, accent: String, scale: Float) -> [Block] {
        let chin = head.map { $0.p[1] - $0.s[1] / 2 }.min() ?? 0
        let neck = body.filter { $0.p[1] + $0.s[1] / 2 >= chin - 0.9 && $0.p[1] - $0.s[1] / 2 <= chin }
        let jaw = head.filter { $0.p[1] - $0.s[1] / 2 <= chin + 0.9 }
        let ring = neck + jaw
        guard !ring.isEmpty else { return [] }
        let minX = ring.map { $0.p[0] - $0.s[0] / 2 }.min()! - 0.3
        let maxX = ring.map { $0.p[0] + $0.s[0] / 2 }.max()! + 0.3
        let minZ = ring.map { $0.p[2] - $0.s[2] / 2 }.min()! - 0.3
        let maxZ = ring.map { $0.p[2] + $0.s[2] / 2 }.max()! + 0.3
        let band: Float = 1.0 * scale
        let thick: Float = 0.7 * min(scale, 1.1)
        let y = chin - 0.25
        let midX = (minX + maxX) / 2, midZ = (minZ + maxZ) / 2
        let w = maxX - minX, d = maxZ - minZ
        var blocks = [
            Block(center: [midX, y, maxZ - thick / 2], size: [w, band, thick], color: main),
            Block(center: [midX, y, minZ + thick / 2], size: [w, band, thick], color: main),
            Block(center: [minX + thick / 2, y, midZ], size: [thick, band, d], color: main),
            Block(center: [maxX - thick / 2, y, midZ], size: [thick, band, d], color: main),
        ]
        // 방울: 띠 앞의 짙은 고리와, 가로와 세로로 겹친 두 블록(둥근 느낌)이다.
        let bell = max(1.1, min(1.8, w * 0.14)) * scale
        let bellY = y - band / 2 - bell * 0.4
        let bellZ = maxZ + 0.2
        blocks.append(Block(center: [midX, y, maxZ + 0.05], size: [bell * 0.55, band * 1.1, 0.4], color: darker(main)))
        blocks.append(Block(center: [midX, bellY, bellZ], size: [bell, bell * 0.7, bell * 0.7], color: accent))
        blocks.append(Block(center: [midX, bellY, bellZ], size: [bell * 0.7, bell, bell * 0.7], color: accent))
        return blocks
    }
}
