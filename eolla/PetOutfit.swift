import AppKit
import SceneKit

// 펫이 입는 치장 아이템 하나(EOLLA-292). 앱 번들의 items.json에서 읽는다. docs/pet-development.md
// 아이템은 받아야 입는다(PetOwnedOutfit). 관리자가 선물이나 이벤트로 주고, 받는 순간 서버가 쓸 수 있는 기간을 정한다.
// 종류(category)가 입는 자리다(머리, 얼굴, 목, 몸통, 다리). 자리마다 하나씩 동시에 입고, 펫마다 PetRecord.worn에 자리별 받은 기록 id를 저장한다.
// 모양(shape)만 Swift에 있고, 이름, 색, 입을 수 있는 종족과 종과 단계는 데이터가 정한다.
nonisolated struct PetOutfit: Decodable, Identifiable, Sendable {
    let id: String
    // 블록 모양 이름. 지금은 "collar"(목줄), "santa-hat"(산타 모자), "knit-hat"(털모자), "sunglasses"(선글라스) 넷이다. 이 버전이 모르는 모양의 아이템은 목록에서 뺀다.
    let shape: String
    // 입는 자리이자 아이템 화면에서 묶는 종류 id(items.json의 categories: head, face, neck, body, legs). 비우면 아이템 id를 자리로 쓴다.
    // 모자(head)와 선글라스(face)처럼 자리가 다르면 같이 입는다.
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
    // 모양의 두 색(RRGGBB). main은 바탕(모자 몸통, 털실, 목줄 띠, 선글라스 테), accent는 장식(모자 털, 털 방울, 목줄 방울, 렌즈)이다. 없으면 모양의 기본색이다.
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

// 아이템 종류(머리, 얼굴, 목, 몸통, 다리, 음식, 기타). 아이템 화면 위쪽의 묶음 단추와 "전체"의 묶음 제목이 되고, 순서는 items.json에 적은 순서다.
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

// 흔들림 성질(EOLLA-302). 모자 끝이나 방울처럼 매달린 부분이 몸을 늦게 따라오며 출렁이는 정도다. PetSceneController.stepSway가 쓴다.
nonisolated struct PetSway: Sendable {
    // 1초에 흔들리는 횟수. 작을수록 느리고 크게 출렁인다. 걸음의 들썩임(강아지 초당 3.7번, 고양이 2.9번)과 가까우면
    // 걸음마다 흔들림이 쌓여 한계까지 휘둘리므로 그보다 빠르게 둔다.
    let frequency: Float
    // 흔들림이 잦아드는 빠르기. 0이면 끝없이 흔들리고, 1이면 흔들리지 않고 바로 돌아온다. 0.5 안팎이면 한두 번 출렁이고 멈춘다.
    let damping: Float
    // 바람 세기(1/초). 펫이 꾸준히 움직이면(바탕화면 걷기, 끌기) 그 빠르기에 곱한 만큼 끝을 반대로 민다. 걸을 때 모자 끝이 뒤로 살짝 남는다.
    let drag: Float
    // 쉴 때 방향에서 벗어날 수 있는 가장 큰 각도(라디안). 매달린 블록이 머리에서 떨어져 보이지 않게 막는다.
    let limit: Float
}

// 흔들리는 마디 하나(EOLLA-302). 장면이 치장 노드 안에서 이름(sway-0부터)으로 찾아 돌린다.
nonisolated struct PetSwayJoint: Sendable {
    let name: String
    // 쉴 때 마디 끝(매달린 블록들의 부피 가운데) 자리. 마디 노드 좌표이고 마디 축이 원점이다.
    let tip: SIMD3<Float>
    let sway: PetSway
    // tip의 x 가운데 옆으로 기운 만큼. 기울기(PetFlopPart)를 따라 반대쪽으로 옮겨 간다.
    var flop: Float = 0
}

// 한쪽으로 기운 치장(산타 모자)에서 옆으로 옮겨 가는 조각 하나(EOLLA-385). 장면이 치장 노드 안에서 이름(flop-0, sway-0부터)으로 찾는다.
// 펫이 정면을 지나 돌아서면 몸이 거울에 비친 모양으로 바뀐다. 좌우가 같은 머리는 티가 나지 않지만 한쪽으로 처진 모자 끝은 한 프레임에
// 반대쪽으로 튀었다. 그래서 기울기를 -1(거울에 비친 모양, 돌아서기 전에 보이던 자리)에서 1(만든 모양)까지 이어서 옮긴다.
nonisolated struct PetFlopPart: Sendable {
    let name: String
    // 만든 모양일 때 부모 노드 안의 자리.
    let rest: SIMD3<Float>
    // 그 x 가운데 모자 가운데 줄에서 옆으로 벗어난 만큼.
    let offset: Float
    // 가운데 줄을 지날 때 위로 올라가는 만큼. 방울이 모자 끝을 뚫지 않고 위로 넘어간다.
    let lift: Float

    func position(flop: Float) -> SIMD3<Float> { rest + [offset * (flop - 1), lift * (1 - flop * flop), 0] }
}

enum PetOutfits {
    // 이 버전이 그릴 줄 아는 모양.
    static let shapes: Set<String> = ["collar", "santa-hat", "knit-hat", "sunglasses"]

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

    // 블록 모양은 종족 파일에 두지 않고 모델의 머리와 몸 크기에서 측정한다. 그래서 새 종족과 품종도 Swift를 고치지 않고 입는다.
    // 모양은 머리 노드 안 좌표로 만들어 머리를 부모로 붙인다. 고개를 숙이거나 걷기, 잠, 들림 자세로 바뀌어도 머리를 따라간다.
    // 걷기와 들림 모델은 머리 블록과 머리 축을 같이 옮기므로(scripts/models/poses.mjs) 앉은 모델 하나로 측정해도 맞는다.
    // 목 자리가 다른 걷기 자세의 목줄과, 머리 축이 다른 잠 자세의 모자와 안경은 그 자세의 모델로 따로 맞춘다(fitsPose).
    // 흔들리는 마디(모자 끝, 방울)는 따로 합친 노드(sway-0부터)로 매달고, 장면이 joints를 보고 찾아 흔든다(EOLLA-302).
    // 옆으로 기운 조각은 flops를 보고 찾아, 돌아설 때 반대쪽으로 이어서 옮긴다(EOLLA-385).
    static func node(_ outfit: PetOutfit, base: VoxelModel, size: PetOutfitSize = .medium, shell: VoxelModel? = nil) -> Made? {
        let shell = shell.flatMap { outfit.part == "head" && tucked($0) ? $0 : nil }
        let key = "\(outfit.id)/\(base.id)/\(size.rawValue)" + (shell == nil ? "" : "/shell")
        if let ready = templates[key] { return ready.map { ($0.node.sceneCopy(), $0.joints, $0.flops) } }
        let made: Made? = layout(outfit, base: base, scale: size.scale).map { made, origin in
            let shape = shell.map { rest(made, origin: origin, on: $0) } ?? made
            let node = assemble(shape, origin: origin, flatten: true)
            node.name = "outfit"
            node.enumerateHierarchy { child, _ in child.categoryBitMask = PetEffects.foodMask }
            return (node, swayJoints(shape), flopParts(shape, origin: origin))
        }
        templates[key] = .some(made)
        return made.map { ($0.node.sceneCopy(), $0.joints, $0.flops) }
    }

    // 치장 블록의 윗면 가운데(부위 좌표). 비와 눈이 모자를 뚫지 않고 위에서 튀게 한다(EOLLA-407).
    static func tops(_ outfit: PetOutfit, base: VoxelModel, scale: Float) -> [SIMD3<Float>] {
        guard let (shape, origin) = layout(outfit, base: base, scale: scale) else { return [] }
        return shape.blocks.map { $0.center - origin + SIMD3(0, $0.size.y / 2, 0) }
    }

    typealias Made = (node: SCNNode, joints: [PetSwayJoint], flops: [PetFlopPart])
    private static var templates: [String: Made?] = [:]

    // 아이템 그림(PetItemArtwork)에 쓰는 블록 노드. 흔들리는 마디도 쉴 때 자리에 같이 놓는다.
    static func blocksNode(_ outfit: PetOutfit, base: VoxelModel, scale: Float) -> SCNNode? {
        layout(outfit, base: base, scale: scale).map { assemble($0.0, origin: $0.1, flatten: false) }
    }

    // 둥글게 몸을 만 잠 자세에서는 목이 바닥에 묻혀 목줄 고리가 얼굴 앞에 떠 보였다. 그 자세에서는 목줄을 숨긴다.
    // 머리를 등딱지에 넣고 자는 거북은 얼굴이 없으므로 선글라스를 숨긴다. 등딱지 앞 허공에 떠 보였다(EOLLA-404).
    static func hidden(_ outfit: PetOutfit, pose: VoxelModel) -> Bool {
        pose.id.hasSuffix("-sleep") && (outfit.shape == "collar" || outfit.shape == "sunglasses" && tucked(pose))
    }

    // 머리를 등딱지에 넣고 자는 모델인지(거북).
    private static func tucked(_ pose: VoxelModel) -> Bool {
        pose.id.hasSuffix("-sleep") && !pose.cells.contains { $0.part == "head" && $0.slot == "eye" }
    }

    // 자세 모델로 따로 맞추는 모양인지. 걷기 자세는 머리가 몸 앞 위에 얹혀 턱 밑이 비어 있어서,
    // 앉은 모델로 맞춘 목줄이 턱 밑 허공에 막대처럼 떴다(2026-12-09 사용자 의견). 목줄은 걷기 모델로 맞춰 가슴 앞에 붙인다.
    // 들림 자세는 몸을 세워 앉은 자세처럼 머리 밑에 몸이 오므로 앉은 모델로 맞춘다.
    // 잠 자세는 머리를 옆으로 눕히려고 머리 축이 볼 쪽 바닥에 있어서, 앉은 모델로 맞춘 모자와 안경이 머리 옆 허공에 떴다(EOLLA-378).
    // 잘 때 머리를 등딱지에 넣는 거북은 잠 모델에 얼굴이 없다. 앉은 모델로 만든 모자를 등딱지 앞쪽에 내려 얹는다(rest).
    static func fitsPose(_ outfit: PetOutfit, pose: VoxelModel) -> Bool {
        if outfit.shape == "collar" { return pose.id.hasSuffix("-walk") }
        return pose.id.hasSuffix("-sleep") && !tucked(pose)
    }

    private struct Block {
        var center: SIMD3<Float>
        var size: SIMD3<Float>
        var color: String
        // 붙은 마디. 0은 몸에 고정된 부분이고, 1부터는 Shape.joints의 그 번째 마디다.
        var joint = 0
        // 치장 가운데 줄에서 옆으로 기운 만큼(EOLLA-385). 0이면 돌아서도 옮기지 않는다.
        var flop: Float = 0
    }

    // 흔들리는 마디. pivot(모델 좌표)을 축으로 돈다. parent가 0이면 고정된 부분에, 아니면 그 번째 마디에 매달린다.
    private struct Joint {
        var pivot: SIMD3<Float>
        var parent = 0
        let sway: PetSway
        // 축이 치장 가운데 줄에서 옆으로 기운 만큼과, 반대쪽으로 넘어갈 때 가운데에서 올라가는 만큼.
        var flop: Float = 0
        var lift: Float = 0
    }

    private struct Shape {
        var blocks: [Block] = []
        var joints: [Joint] = []

        // anchor를 기준으로 키우고 줄인다. 머리에 얹힌 자리는 그대로다.
        func scaled(around anchor: SIMD3<Float>, by scale: Float) -> Shape {
            Shape(blocks: blocks.map { Block(center: anchor + ($0.center - anchor) * scale, size: $0.size * scale, color: $0.color, joint: $0.joint, flop: $0.flop * scale) },
                  joints: joints.map { Joint(pivot: anchor + ($0.pivot - anchor) * scale, parent: $0.parent, sway: $0.sway, flop: $0.flop * scale, lift: $0.lift * scale) })
        }
    }

    // 흔들림 성질. 산타 모자 몸통은 조금 느리고 크게, 끝 방울은 그보다 빠르게 한 번 더 출렁인다. 털모자 방울과 목줄 방울은 작게 흔들린다.
    // 걷는 동안 측정한 평균 기울기(2026-12-09): 산타 모자 몸통 4에서 6도, 끝 방울 7에서 12도, 털모자 방울 2에서 3도, 목줄 방울 1에서 2도.
    // 처음 값(초당 2.2에서 3.4번, 감쇠 0.12에서 0.18)은 걸음의 들썩임과 맞물려 걷는 내내 한계 각도에 닿아 휘둘렸다.
    private static let santaBody = PetSway(frequency: 3.6, damping: 0.5, drag: 12, limit: 0.32)
    private static let santaBall = PetSway(frequency: 5, damping: 0.5, drag: 8, limit: 0.6)
    private static let pompom = PetSway(frequency: 5, damping: 0.45, drag: 8, limit: 0.3)
    private static let bell = PetSway(frequency: 5, damping: 0.45, drag: 5, limit: 0.5)

    // 모양마다 데이터에 색이 없을 때 쓰는 기본색(main, accent).
    private static let defaultColors: [String: (main: String, accent: String)] = [
        "collar": ("D9373B", "F2B632"), "santa-hat": ("D9373B", "F7F4EE"), "knit-hat": ("E8D9BD", "9C7350"), "sunglasses": ("202027", "2E3A4F"),
    ]

    // 머리를 넣고 자는 거북의 등딱지 앞쪽에 모자를 내려 얹는다(EOLLA-404). 머리 자리에 두면 등딱지 앞 허공에 떴다.
    // 앞에서부터 반 칸씩 뒤로 옮기며, 모자 밑의 등딱지가 테두리에 가려질 만큼 고른 첫 자리에 놓는다.
    private static func rest(_ shape: Shape, origin: SIMD3<Float>, on shell: VoxelModel) -> Shape {
        guard let brim = shape.blocks.first, let pivot = shell.pivots["head"] else { return shape }
        // 모자는 머리 축에 매달리므로 앉은 모델과 자는 모델의 축 차이만큼 옮겨서 잰다.
        let shift = SIMD3<Float>(pivot[0], pivot[1], pivot[2]) - origin
        let half = brim.size / 2, middle = brim.center + shift
        func height(_ z: Float) -> Float? {
            shell.cells.filter { abs($0.p[0] - middle.x) < half.x * 0.6 + $0.s[0] / 2 && abs($0.p[2] - z) <= $0.s[2] / 2 }.map { $0.p[1] + $0.s[1] / 2 }.max()
        }
        let front = shell.cells.map { $0.p[2] + $0.s[2] / 2 }.max() ?? middle.z
        var best: (z: Float, bottom: Float, rise: Float)?
        for step in 0...Int(max(0, front * 2)) {
            let z = front - half.z - Float(step) / 2
            guard z >= 0 || best == nil, let a = height(z + half.z * 0.8), let b = height(z), let c = height(z - half.z * 0.8) else { continue }
            let low = min(a, b, c), rise = max(a, b, c) - low
            if best == nil || rise < best!.rise - 0.01 { best = (z, low - 0.3, rise) }
            if rise <= brim.size.y * 0.7 { break }
        }
        guard let best else { return shape }
        let by = SIMD3<Float>(0, best.bottom - (middle.y - half.y), best.z - middle.z)
        return Shape(blocks: shape.blocks.map { var block = $0; block.center += by; return block },
                     joints: shape.joints.map { var joint = $0; joint.pivot += by; return joint })
    }

    // 모양 블록과 붙일 부위의 축(모델 좌표). 알이나 머리가 없는 모델, 모양을 만들 수 없는 모델은 nil이다.
    private static func layout(_ outfit: PetOutfit, base: VoxelModel, scale: Float) -> (Shape, SIMD3<Float>)? {
        guard base.stage != "egg", let pivot = base.pivots[outfit.part] ?? (outfit.part == "body" ? [0, 0, 0] : nil) else { return nil }
        // 붙일 부위 노드 안 좌표로 만든다(PetSceneController.dressHead가 그 부위에 붙인다).
        let origin = SIMD3<Float>(pivot[0], pivot[1], pivot[2])
        let head = base.cells.filter { $0.part == "head" }
        let body = base.cells.filter { $0.part == "body" }
        guard !head.isEmpty else { return nil }
        let fallback = defaultColors[outfit.shape] ?? ("D9373B", "F7F4EE")
        let main = outfit.colors?["main"] ?? fallback.main
        let accent = outfit.colors?["accent"] ?? fallback.accent
        let shape: Shape = switch outfit.shape {
        case "santa-hat": santaHat(head: head, main: main, accent: accent, scale: scale)
        case "knit-hat": knitHat(head: head, main: main, accent: accent)
        case "sunglasses": sunglasses(head: head, main: main, accent: accent)
        case "collar": base.pivots["head"].map { collar(neck: SIMD3($0[0], $0[1], $0[2]), head: head, body: body, main: main, accent: accent, scale: scale) } ?? Shape()
        default: Shape()
        }
        guard !shape.blocks.isEmpty else { return nil }
        return (shape, origin)
    }

    // 블록을 상자로 만든다. 같은 색은 재질 하나를 같이 쓰고, 조명은 받되 클릭 판정에서는 빠진다(맥북과 같은 foodMask).
    // 고정된 블록은 바탕 노드에, 마디의 블록은 마디 축에 놓은 노드(sway-0부터)에 단다. flatten이면 층마다 하나로 합쳐 그리기를 줄인다.
    // 층의 축과 다르게 기운 블록은 합치지 않고, 가운데 줄에서 벗어난 만큼을 자리로 갖는 노드(flop-블록 번호)에 둔다(flopParts).
    private static func assemble(_ shape: Shape, origin: SIMD3<Float>, flatten: Bool) -> SCNNode {
        var materials: [String: SCNMaterial] = [:]
        func material(_ hex: String) -> SCNMaterial {
            if let made = materials[hex] { return made }
            let material = SCNMaterial()
            material.lightingModel = .lambert
            let color = Self.color(hex)
            material.diffuse.contents = color
            // 밝은 장식(흰 털, 금빛, 털실)은 펫의 배처럼 조금 스스로 밝혀 그늘에서 회색으로 죽지 않게 한다.
            let bright = (color.usingColorSpace(.sRGB)?.brightnessComponent ?? 0) > 0.85
            material.emission.contents = bright ? color.blended(withFraction: 0.82, of: .black) : NSColor.black
            materials[hex] = material
            return material
        }
        func merged(_ blocks: [Block], around anchor: SIMD3<Float>) -> SCNNode {
            let group = SCNNode()
            for block in blocks {
                let box = SCNBox(width: CGFloat(block.size.x), height: CGFloat(block.size.y), length: CGFloat(block.size.z), chamferRadius: 0)
                box.materials = [material(block.color)]
                let node = SCNNode(geometry: box)
                let local = block.center - anchor
                node.position = SCNVector3(local.x, local.y, local.z)
                group.addChildNode(node)
            }
            return flatten ? group.flattenedClone() : group
        }
        func level(_ index: Int) -> SCNNode {
            let anchor = index == 0 ? origin : shape.joints[index - 1].pivot
            let group = merged(shape.blocks.filter { $0.joint == index && slide($0, in: shape) == 0 }, around: anchor)
            for (number, block) in shape.blocks.enumerated() where block.joint == index {
                let offset = slide(block, in: shape)
                guard offset != 0 else { continue }
                let node = merged([block], around: anchor + [offset, 0, 0])
                node.position.x = CGFloat(offset)
                node.name = "flop-\(number)"
                group.addChildNode(node)
            }
            for (offset, joint) in shape.joints.enumerated() where joint.parent == index {
                let child = level(offset + 1)
                let at = joint.pivot - anchor
                child.position = SCNVector3(at.x, at.y, at.z)
                child.name = "sway-\(offset)"
                group.addChildNode(child)
            }
            return group
        }
        return level(0)
    }

    // 블록이 붙은 층의 축보다 옆으로 더 기운 만큼.
    private static func slide(_ block: Block, in shape: Shape) -> Float {
        block.flop - (block.joint == 0 ? 0 : shape.joints[block.joint - 1].flop)
    }

    // 돌아설 때 옆으로 옮겨 가는 조각들: 축보다 더 기운 블록(flop-)과, 부모보다 더 기운 마디(sway-). 이름과 자리는 assemble과 같다.
    private static func flopParts(_ shape: Shape, origin: SIMD3<Float>) -> [PetFlopPart] {
        let blocks = shape.blocks.enumerated().compactMap { number, block -> PetFlopPart? in
            let offset = slide(block, in: shape)
            return offset == 0 ? nil : PetFlopPart(name: "flop-\(number)", rest: [offset, 0, 0], offset: offset, lift: 0)
        }
        let joints = shape.joints.enumerated().compactMap { number, joint -> PetFlopPart? in
            let parent = joint.parent == 0 ? nil : shape.joints[joint.parent - 1]
            let offset = joint.flop - (parent?.flop ?? 0)
            return offset == 0 ? nil : PetFlopPart(name: "sway-\(number)", rest: joint.pivot - (parent?.pivot ?? origin), offset: offset, lift: joint.lift)
        }
        return blocks + joints
    }

    // 마디마다 쉴 때 끝 자리를 마디 축 기준으로 측정한다. 그 마디와 그 아래 매달린 마디의 블록 부피 가운데다.
    private static func swayJoints(_ shape: Shape) -> [PetSwayJoint] {
        shape.joints.enumerated().map { offset, joint in
            var members: Set<Int> = [offset + 1]
            var grew = true
            while grew {
                grew = false
                for (other, below) in shape.joints.enumerated() where members.contains(below.parent) && !members.contains(other + 1) {
                    members.insert(other + 1)
                    grew = true
                }
            }
            var sum = SIMD3<Float>.zero, flop: Float = 0, mass: Float = 0
            for block in shape.blocks where members.contains(block.joint) {
                let volume = block.size.x * block.size.y * block.size.z
                sum += block.center * volume
                flop += block.flop * volume
                mass += volume
            }
            guard mass > 0 else { return PetSwayJoint(name: "sway-\(offset)", tip: [0, 1, 0], sway: joint.sway) }
            return PetSwayJoint(name: "sway-\(offset)", tip: sum / mass - joint.pivot, sway: joint.sway, flop: flop / mass - joint.flop)
        }
    }

    static func color(_ hex: String) -> NSColor {
        let value = Int(hex, radix: 16) ?? 0
        return NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255, blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }

    // 바탕보다 한 단계 짙은 색(모자 끝, 목줄 고리).
    private static func darker(_ hex: String) -> String { shade(hex, 0.82) }

    // 색의 세 값에 factor를 곱한다(1보다 작으면 어둡다). 털모자 골 사이의 바탕에 쓴다.
    private static func shade(_ hex: String, _ factor: Double) -> String {
        let value = Int(hex, radix: 16) ?? 0
        let channels = [(value >> 16) & 0xFF, (value >> 8) & 0xFF, value & 0xFF].map { min(255, Int(Double($0) * factor)) }
        return String(format: "%02X%02X%02X", channels[0], channels[1], channels[2])
    }

    // 흰색을 amount만큼 섞은 색(털 방울 윗쪽 뭉치, 렌즈에 비친 빛).
    private static func lighter(_ hex: String, _ amount: Double) -> String {
        let value = Int(hex, radix: 16) ?? 0
        let channels = [(value >> 16) & 0xFF, (value >> 8) & 0xFF, value & 0xFF].map { Int(Double($0) + (255 - Double($0)) * amount) }
        return String(format: "%02X%02X%02X", channels[0], channels[1], channels[2])
    }

    // 머리 블록을 x 한 칸 단위 기둥으로 나눠 기둥마다 맨 위 높이를 측정한다. 귀와 볏처럼 솟은 기둥은 정수리가 아니다.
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
    // 첫 층 위를 축으로 위쪽 몸통이 흔들리고, 방울은 몸통 끝에 매달려 한 번 더 출렁인다(EOLLA-302).
    // 층마다 옆으로 기운 만큼(flop)을 적어 두어, 펫이 돌아설 때 모자가 똑바로 섰다가 반대쪽으로 이어서 넘어간다(EOLLA-385).
    private static func santaHat(head: [VoxelModel.Cell], main: String, accent: String, scale: Float) -> Shape {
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
        var shape = Shape(blocks: [Block(center: [middle, (brimBottom + brimTop) / 2, centerZ], size: [half * 2 + 0.5, brimTop - brimBottom, depth + 0.5], color: accent)])
        // 몸통: 세 층이 좁아지며 올라가고, 끝은 옆과 뒤로 꺾여 아래로 처진다. 끝의 방울이 그 아래에 매달린다.
        // 층마다 x(옆)와 z(뒤)로 조금씩 밀어 모자가 한쪽으로 기운다. -x 쪽은 바탕화면 기본 방향(yaw 0.5)에서 보는 사람 쪽이다.
        let layers: [(width: Float, rise: Float, side: Float, back: Float, height: Float)] = [
            (0.84, 0.0, 0.0, 0.0, 1.0), (0.62, 1.0, 0.1, 0.12, 0.9), (0.42, 1.85, 0.28, 0.3, 0.8), (0.3, 2.35, 0.62, 0.5, 0.6),
        ]
        let unit = max(1.0, half * 0.55)
        var tip = SIMD3<Float>(middle, brimTop, centerZ), peak = brimTop
        for (index, layer) in layers.enumerated() {
            let last = index == layers.count - 1
            let w = max(1, half * 2 * layer.width)
            let d = max(1, depth * layer.width)
            let h = unit * layer.height
            let y = brimTop + unit * layer.rise + h / 2
            let x = middle - half * layer.side
            let z = centerZ - half * layer.back
            var block = Block(center: [x, y, z], size: [w, h, d], color: last ? darker(main) : main, joint: index == 0 ? 0 : 1, flop: x - middle)
            if index == 1 {
                // 둘째 층 밑이 흔들리는 축이다. 기울어도 첫 층과 틈이 벌어지지 않게 아래로 늘려 첫 층 속에 묻는다(쉴 때는 보이지 않는다).
                // 돌아설 때처럼 한계 각도까지 기울면 층 모서리가 0.6칸쯤 들리므로 4분의 1단만큼 묻는다.
                shape.joints.append(Joint(pivot: [x, brimTop + unit * layer.rise, z], sway: santaBody, flop: x - middle))
                block.center.y -= unit * 0.25
                block.size.y += unit * 0.5
            }
            shape.blocks.append(block)
            tip = [x - w / 2, y, z]
            peak = y + h / 2
        }
        // 방울은 꺾인 끝의 바깥에 매달려 아래로 처진다.
        let ball = max(1.1, half * 0.42)
        let hang = SIMD3<Float>(tip.x - ball * 0.2, tip.y - ball * 0.55, tip.z)
        // 넘어가는 가운데에서는 방울이 모자 꼭대기 위에 얹힌 높이까지 올라간다.
        shape.joints.append(Joint(pivot: tip, parent: 1, sway: santaBall, flop: tip.x - middle, lift: peak + ball / 2 - hang.y))
        shape.blocks.append(Block(center: hang, size: [ball, ball, ball], color: accent, joint: 2, flop: hang.x - middle))
        // 크기: 테두리 아래 가운데를 기준으로 키우고 줄인다. 머리에 얹힌 자리는 그대로다.
        return shape.scaled(around: [middle, brimBottom, centerZ], by: scale)
    }

    // 털모자를 쓸 자리(모델 좌표, EOLLA-302). 털모자는 머리를 감싸 쓰므로 산타 모자와 따로 측정한다.
    private struct BeanieFit {
        var middle: Float
        // 접어 올린 단의 반너비.
        var half: Float
        // 단 아래 끝.
        var bottom: Float
        // 단이 감싸는 머리 블록의 앞뒤 끝.
        var minZ: Float
        var maxZ: Float
    }

    // 가운데 기둥에서 바깥으로 가며 덮을 기둥을 고른다. 정수리보다 0.85칸 넘게 솟은 기둥(귀, 볏)을 만나면 두 귀 사이에 얹고
    // 그 귀의 안쪽을 조금 덮는다(고양이, 코기, 차우차우, 포메라니안, 볏 도마뱀). 솟은 기둥 없이 정수리보다 1.1칸 넘게 낮아지는
    // 가장자리까지 가면 머리 윗부분을 감싼다(처진 귀 강아지, 비숑, 도마뱀, 거북). 처진 귀(mark 칸)는 감쌀 폭에서 빼서
    // 귀가 모자 옆으로 늘어지게 한다(몸통 폭을 측정할 때와 같다).
    private static func beanieFit(_ head: [VoxelModel.Cell]) -> BeanieFit {
        let tops = columnTops(head)
        let skull = columnTops(head.filter { $0.slot != "mark" })
        let minX = head.map { $0.p[0] - $0.s[0] / 2 }.min() ?? 0
        let maxX = head.map { $0.p[0] + $0.s[0] / 2 }.max() ?? 0
        let middle = (minX + maxX) / 2
        let column = Int(middle.rounded())
        let crown = tops[column] ?? (head.map { $0.p[1] + $0.s[1] / 2 }.max() ?? 0)
        var span: Float = 0.5, step = 1, lowest = crown, eared = false
        while let left = skull[column - step], let right = skull[column + step] {
            if max(tops[column - step] ?? left, tops[column + step] ?? right) >= crown + 0.85 { eared = true; break }
            if min(left, right) < crown - 1.1 { break }
            span = Float(step) + 0.5
            lowest = min(lowest, left, right)
            step += 1
        }
        let half: Float
        if eared {
            // 귀 사이가 아주 좁은 아기(가운데 한 칸만 낮은 머리)에서도 모자가 바늘처럼 보이지 않게 정수리 바로 아래 머리 폭의 30%보다 좁히지 않는다.
            let row = head.filter { $0.p[1] - $0.s[1] / 2 < crown - 0.5 && $0.p[1] + $0.s[1] / 2 > crown - 0.5 }
            let rowWidth = (row.map { $0.p[0] + $0.s[0] / 2 }.max() ?? maxX) - (row.map { $0.p[0] - $0.s[0] / 2 }.min() ?? minX)
            half = max(span + 0.9, rowWidth * 0.3)
        } else {
            half = span + 0.3
        }
        // 정수리보다 1.2칸(감싸는 기둥이 낮으면 그 아래 0.5칸)까지 눌러 쓰고, 눈과는 한 칸 띄운다.
        var bottom = min(crown - 1.2, lowest - 0.5)
        if let eyeTop = head.filter({ $0.slot == "eye" }).map({ $0.p[1] + $0.s[1] / 2 }).max() { bottom = max(bottom, eyeTop + 1.0) }
        let covered = head.filter { $0.p[1] + $0.s[1] / 2 > bottom + 0.05 && abs($0.p[0] - middle) < half + $0.s[0] / 2 && $0.slot != "mark" }
        let minZ = covered.map { $0.p[2] - $0.s[2] / 2 }.min() ?? -2
        let maxZ = covered.map { $0.p[2] + $0.s[2] / 2 }.max() ?? 2
        return BeanieFit(middle: middle, half: half, bottom: bottom, minZ: minZ, maxZ: maxZ)
    }

    // 털모자(EOLLA-302). 접어 올린 골지 단, 둥글게 오므라드는 꽈배기 몸통, 꼭대기의 둥근 털 방울 순서다. 방울만 흔들린다.
    // 머리를 감싸 써야 하므로 크기 값(size)으로 줄이지 않는다.
    private static func knitHat(head: [VoxelModel.Cell], main: String, accent: String) -> Shape {
        let fit = beanieFit(head)
        let middle = fit.middle
        let width = fit.half * 2
        let depth = fit.maxZ - fit.minZ + 0.6
        let centerZ = (fit.minZ + fit.maxZ) / 2
        let groove = shade(main, 0.86)
        // 접어 올린 단: 가는 골지. 몸통보다 조금 두꺼워 단 위에 턱이 진다.
        let cuffTop = fit.bottom + min(2.0, max(1.2, width * 0.22))
        var shape = Shape(blocks: ribbed(center: [middle, (fit.bottom + cuffTop) / 2, centerZ], size: [width, cuffTop - fit.bottom, depth], main: main, groove: groove))
        // 몸통: 단보다 양옆과 앞뒤로 0.25칸 안쪽에서 시작해 여섯 층으로 반구처럼 오므라든다. 아래 세 층은 굵은 꽈배기 골이다.
        // 층을 넷으로 나눴을 때는 층마다 턱이 커서 계단처럼 보였다.
        let inner = SIMD2<Float>(width - 0.5, depth - 0.5)
        let dome = min(4.0, max(1.6, width * 0.4))
        var y = cuffTop
        let layers: [(height: Float, scale: Float)] = [(0.34, 1.0), (0.2, 0.96), (0.16, 0.88), (0.12, 0.76), (0.1, 0.6), (0.08, 0.4)]
        for (index, layer) in layers.enumerated() {
            let h = dome * layer.height
            let center = SIMD3<Float>(middle, y + h / 2, centerZ)
            let size = SIMD3<Float>(max(1, inner.x * layer.scale), h, max(1, inner.y * layer.scale))
            shape.blocks += index < 3 ? ribbed(center: center, size: size, main: main, groove: groove, capped: false, pitch: 1.4, rib: 0.8) : [Block(center: center, size: size, color: main)]
            y += h
        }
        // 털 방울: 몸통 폭의 절반이 조금 넘는 둥근 공이다. 다섯 칸 너비의 공 모양으로 작은 블록을 쌓고, 위는 밝게 아래는 어둡게 하며
        // 밝은 털 끝을 드문드문 섞어 털 뭉치처럼 보이게 한다. 아래 끝은 몸통 꼭대기에 조금 묻힌다.
        let ball = min(4.6, max(2.0, inner.x * 0.56))
        let cell = ball / 5
        let pivot = SIMD3<Float>(middle, y, centerZ)
        shape.joints.append(Joint(pivot: pivot, sway: pompom))
        let center = pivot + SIMD3<Float>(0, ball / 2 - cell * 0.4, 0)
        for i in -2...2 {
            for j in -2...2 {
                for k in -2...2 {
                    func inside(_ a: Int, _ b: Int, _ c: Int) -> Bool { a * a + b * b + c * c <= 5 && abs(a) <= 2 && abs(b) <= 2 && abs(c) <= 2 }
                    guard inside(i, j, k) else { continue }
                    // 여섯 면이 모두 이웃에 덮인 속 칸은 보이지 않으므로 만들지 않는다.
                    if inside(i + 1, j, k) && inside(i - 1, j, k) && inside(i, j + 1, k) && inside(i, j - 1, k) && inside(i, j, k + 1) && inside(i, j, k - 1) { continue }
                    // 칸 자리를 곱하고 섞어 다섯 칸에 한 칸쯤 밝은 털 끝을 고른다. 칸 번호를 더하기만 하면 대각선 줄무늬가 생겨 솔방울처럼 보였다.
                    var hash = UInt32((i + 2) * 25 + (j + 2) * 5 + (k + 2)) &* 2_654_435_761
                    hash ^= hash >> 15
                    let tone = Double(j) * 0.07 + (hash % 5 == 0 ? 0.12 : 0)
                    let color = tone > 0 ? lighter(accent, tone * 1.5) : shade(accent, 1 + tone)
                    shape.blocks.append(Block(center: center + SIMD3<Float>(Float(i), Float(j), Float(k)) * cell, size: SIMD3(repeating: cell), color: color, joint: 1))
                }
            }
        }
        return shape
    }

    // 골지 덩어리. 조금 어두운 바탕(groove) 상자에 밝은 세로 골(main)을 앞뒤와 양옆으로 pitch칸마다 rib칸 너비로 세운다.
    // capped면 윗면을 매끈한 판으로 덮는다(접어 올린 단의 위 끝). 아니면 골이 윗면 가장자리까지 이어진다(몸통 층).
    // 바탕은 겉면보다 조금 안쪽이고 위아래도 조금 짧아, 골과 바탕의 면이 같은 자리에 겹쳐 깜빡이지 않는다.
    private static func ribbed(center: SIMD3<Float>, size: SIMD3<Float>, main: String, groove: String, capped: Bool = true, pitch: Float = 0.9, rib: Float = 0.5) -> [Block] {
        let cap: Float = capped ? 0.12 : 0
        let wall = SIMD3<Float>(center.x, center.y - cap / 2, center.z)
        let height = size.y - cap
        var blocks = [Block(center: wall, size: [size.x - 0.16, height - 0.02, size.z - 0.16], color: groove)]
        if capped { blocks.append(Block(center: [center.x, center.y + size.y / 2 - cap / 2, center.z], size: [size.x, cap, size.z], color: main)) }
        // 모서리에는 두지 않는다. 앞뒤 면의 골은 깊이 전체를, 옆면의 골은 폭 전체를 지나 맞은편 면에도 같이 보인다.
        func places(_ length: Float) -> [Float] {
            guard length > rib + 0.8 else { return [] }
            let count = Int((length - rib - 0.3) / pitch) + 1
            return (0..<count).map { (Float($0) - Float(count - 1) / 2) * pitch }
        }
        for x in places(size.x) { blocks.append(Block(center: wall + [x, 0, 0], size: [rib, height, size.z], color: main)) }
        for z in places(size.z) { blocks.append(Block(center: wall + [0, 0, z], size: [size.x, height, rib], color: main)) }
        return blocks
    }

    // 선글라스(EOLLA-302). 두 눈을 덮는 큰 까만 렌즈와 렌즈 윗쪽을 잇는 굵은 테다. 렌즈 왼쪽 위에 비친 빛 두 칸을 넣는다. 흔들리지 않는다.
    // 렌즈는 눈 블록(slot "eye")의 자리와 간격으로 맞춰 종족과 단계마다 크기가 다르다.
    // 테는 렌즈 바깥에서 끝낸다. 머리 옆까지 늘이면 비스듬히 볼 때 테 끝이 얼굴 밖으로 막대처럼 나왔다.
    // 다리는 얼굴이 테보다 조금만 넓을 때(거북, 아기) 머리 옆면을 따라 보이고, 얼굴이 넓으면 얼굴 속에 묻혀 보이지 않으므로 만들지 않는다.
    private static func sunglasses(head: [VoxelModel.Cell], main: String, accent: String) -> Shape {
        let eyes = head.filter { $0.slot == "eye" }.sorted { $0.p[0] < $1.p[0] }
        guard let left = eyes.first, let right = eyes.last, right.p[0] - left.p[0] > 1 else { return Shape() }
        let gap = right.p[0] - left.p[0]
        let eyeY = (left.p[1] + right.p[1]) / 2
        // 두 렌즈 사이는 한 칸쯤 띄운다.
        let lensW = min(4.2, max(1.6, gap - 1.0))
        let lensH = max(1.8, max(left.s[1], right.s[1]) + 0.6)
        let lensY = eyeY - 0.1
        let lensTop = lensY + lensH / 2
        let outerL = left.p[0] - lensW / 2 - 0.25, outerR = right.p[0] + lensW / 2 + 0.25
        // 얼굴 앞면: 렌즈와 테 자리에 걸친 머리 블록 가운데 가장 앞으로 나온 곳.
        let face = head.filter { cell in
            cell.p[0] + cell.s[0] / 2 > outerL && cell.p[0] - cell.s[0] / 2 < outerR
                && cell.p[1] + cell.s[1] / 2 > lensY - lensH / 2 && cell.p[1] - cell.s[1] / 2 < lensTop + 0.4
        }
        guard let front = face.map({ $0.p[2] + $0.s[2] / 2 }).max() else { return Shape() }
        var shape = Shape()
        let lensZ = front + 0.2
        let glint = lighter(accent, 0.6)
        let g = min(0.4, lensW * 0.12)
        for eye in [left, right] {
            let x = eye.p[0]
            // 아래가 조금 좁아지는 렌즈(넓은 윗판과 좁은 아랫판).
            shape.blocks.append(Block(center: [x, lensY + lensH * 0.18, lensZ], size: [lensW, lensH * 0.64, 0.3], color: accent))
            shape.blocks.append(Block(center: [x, lensY - lensH * 0.22, lensZ], size: [lensW * 0.8, lensH * 0.56, 0.3], color: accent))
            // 비친 빛: 렌즈 왼쪽 위에서 비스듬히 두 칸.
            let gx = x - lensW * 0.22, gy = lensTop - 0.6 - g
            shape.blocks.append(Block(center: [gx, gy, lensZ + 0.16], size: [g, g, 0.04], color: glint))
            shape.blocks.append(Block(center: [gx + g, gy - g, lensZ + 0.16], size: [g, g, 0.04], color: glint))
        }
        // 다리: 얼굴 옆면(눈 높이에서 앞 2칸 안에 있는 블록의 좌우 끝)이 테 끝에서 0.8칸 안이면 그 옆면을 따라 귀 쪽으로 간다.
        let barH: Float = 0.6
        let barY = lensTop - barH / 2 + 0.12
        let frameZ = front + 0.24
        let side = head.filter { abs($0.p[1] - eyeY) < 1.2 && $0.p[2] + $0.s[2] / 2 > front - 2 }
        let back = head.map { $0.p[2] - $0.s[2] / 2 }.min() ?? front - 6
        let length = max(1.5, (front - back) * 0.55)
        var reach = (outerL, outerR)
        if let edge = side.map({ $0.p[0] - $0.s[0] / 2 }).min(), outerL - edge < 0.8 {
            let x = min(edge, outerL) - 0.15
            shape.blocks.append(Block(center: [x, barY, front + 0.4 - length / 2], size: [0.3, 0.4, length], color: main))
            reach.0 = x - 0.15
        }
        if let edge = side.map({ $0.p[0] + $0.s[0] / 2 }).max(), edge - outerR < 0.8 {
            let x = max(edge, outerR) + 0.15
            shape.blocks.append(Block(center: [x, barY, front + 0.4 - length / 2], size: [0.3, 0.4, length], color: main))
            reach.1 = x + 0.15
        }
        // 테: 렌즈 윗쪽을 덮는 굵은 막대(다리가 있으면 다리까지)와, 렌즈 바깥 모서리를 감싸는 끝 조각이다.
        shape.blocks.append(Block(center: [(reach.0 + reach.1) / 2, barY, frameZ], size: [reach.1 - reach.0, barH, 0.42], color: main))
        let endH = lensH * 0.5
        for x in [outerL + 0.2, outerR - 0.2] {
            shape.blocks.append(Block(center: [x, barY - barH / 2 - endH / 2 + 0.05, frameZ], size: [0.4, endH, 0.42], color: main))
        }
        return shape
    }

    // 목줄. 턱 바로 밑에서 목을 두르는 가는 띠와, 앞 가운데 고리에 매단 방울이다(EOLLA-302에서 다시 맞춤).
    // 머리 피벗(목 관절)의 0.5칸 아래가 턱 밑이다(모든 고양이와 강아지 모델). 띠는 그 바로 아래 몸 단면 가운데 머리가 덮는 범위만 감싼다.
    // 전에는 머리 아래쪽 블록까지 함께 감싸 띠가 머리만큼 넓었고, 강아지는 주둥이 앞까지 나와 막대를 문 것처럼 보였다(2026-12-09 사용자 의견).
    // 갈기가 늘어진 품종(포메라니안, 페르시안)은 머리 블록 맨 아래(갈기 끝)를 턱으로 잡아 띠가 몸통 아래에 허리띠처럼 감겼다.
    // 턱 털이나 갈기가 띠 높이까지 내려온 품종은 앞쪽 띠만 털 밖으로 내고 옆과 뒤는 털 속에 묻는다. 방울은 띠 아래에 매달려 흔들린다.
    private static func collar(neck: SIMD3<Float>, head: [VoxelModel.Cell], body: [VoxelModel.Cell], main: String, accent: String, scale: Float) -> Shape {
        let band = 0.8 * scale
        let thick: Float = 0.45
        let margin: Float = 0.25
        // 턱 밑면에 붙인다. 아주 조금 내려 머리 밑면과 겹쳐 깜빡이지 않게 한다.
        let top = neck.y - 0.52
        let bottom = top - band
        func overlaps(_ cell: VoxelModel.Cell, _ axis: Int, _ low: Float, _ high: Float) -> Bool {
            cell.p[axis] + cell.s[axis] / 2 > low && cell.p[axis] - cell.s[axis] / 2 < high
        }
        let headX = (head.map { $0.p[0] - $0.s[0] / 2 }.min() ?? 0, head.map { $0.p[0] + $0.s[0] / 2 }.max() ?? 0)
        let headZ = (head.map { $0.p[2] - $0.s[2] / 2 }.min() ?? 0, head.map { $0.p[2] + $0.s[2] / 2 }.max() ?? 0)
        let slice = body.filter { overlaps($0, 1, bottom, top) && overlaps($0, 0, headX.0, headX.1) && overlaps($0, 2, headZ.0, headZ.1) }
        guard !slice.isEmpty else { return Shape() }
        let minX = max(headX.0, slice.map { $0.p[0] - $0.s[0] / 2 }.min() ?? 0) - margin
        let maxX = min(headX.1, slice.map { $0.p[0] + $0.s[0] / 2 }.max() ?? 0) + margin
        let minZ = max(headZ.0, slice.map { $0.p[2] - $0.s[2] / 2 }.min() ?? 0) - margin
        var maxZ = min(headZ.1, slice.map { $0.p[2] + $0.s[2] / 2 }.max() ?? 0) + margin
        let middle = (minX + maxX) / 2
        // 턱 털과 갈기(가운데 줄)가 띠 높이에 있으면 앞쪽 띠를 그 앞으로 낸다. 옆으로 늘어진 귀는 보지 않는다.
        let fur = head.filter { overlaps($0, 1, bottom, top) && abs($0.p[0] - middle) < 2 }
        if let front = fur.map({ $0.p[2] + $0.s[2] / 2 }).max() { maxZ = max(maxZ, front + margin) }
        let y = (top + bottom) / 2
        let w = maxX - minX
        // 옆 띠는 앞에서부터 갈기에 덮이는 자리까지만 두른다. 갈기 뒤로 다시 나온 끝이 옆구리에 빨간 조각으로 따로 떠 보였다
        // (걷는 차우차우와 포메라니안, EOLLA-405).
        let around = (body + head).filter { overlaps($0, 1, bottom, top) }
        func buried(_ side: Float) -> Float? {
            let face = side < 0 ? minX : maxX
            return stride(from: maxZ - 0.05, to: minZ, by: -0.5).first { z in
                let over = around.filter { side * ($0.p[0] - face) + $0.s[0] / 2 > 0.02 && abs($0.p[2] - z) < $0.s[2] / 2 }
                let high = over.map { $0.p[1] + $0.s[1] / 2 }.max() ?? 0, low = over.map { $0.p[1] - $0.s[1] / 2 }.min() ?? 0
                return min(high, top) - max(low, bottom) > band * 0.6
            }
        }
        let ends = (left: buried(-1), right: buried(1))
        var shape = Shape(blocks: [Block(center: [middle, y, maxZ - thick / 2], size: [w, band, thick], color: main)])
        if ends.left == nil, ends.right == nil { shape.blocks.append(Block(center: [middle, y, minZ + thick / 2], size: [w, band, thick], color: main)) }
        for (x, end) in [(minX + thick / 2, ends.left), (maxX - thick / 2, ends.right)] {
            let back = end ?? minZ
            shape.blocks.append(Block(center: [x, y, (back + maxZ) / 2], size: [thick, band, maxZ - back], color: main))
        }
        // 방울: 띠 앞의 짙은 고리에 매달린 둥근 방울이다. 고리는 띠에 붙어 있고 방울만 흔들린다. 방울 앞에 가는 홈이 있다.
        let size = max(1.0, min(1.5, w * 0.13)) * scale
        shape.blocks.append(Block(center: [middle, y - band * 0.15, maxZ + 0.08], size: [size * 0.5, band, 0.4], color: darker(main)))
        let pivot = SIMD3<Float>(middle, bottom + 0.05, maxZ + 0.2)
        shape.joints.append(Joint(pivot: pivot, sway: bell))
        let center = pivot + SIMD3<Float>(0, -size * 0.5, 0.05)
        shape.blocks.append(Block(center: center, size: [size, size * 0.72, size * 0.72], color: accent, joint: 1))
        shape.blocks.append(Block(center: center, size: [size * 0.72, size, size * 0.72], color: accent, joint: 1))
        shape.blocks.append(Block(center: center + SIMD3<Float>(0, -size * 0.18, size * 0.36), size: [size * 0.5, size * 0.1, 0.06], color: darker(accent), joint: 1))
        return shape
    }
}
