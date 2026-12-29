import AppKit
import SwiftUI
import Combine
import UserNotifications

struct PetRecord: Codable, Equatable, Identifiable {
    // 금빛 특별 무늬가 붙을 확률은 1/rareOdds(5%)다. 도감의 확률 화면(PetOddsView)이 이 값으로 숫자를 보인다.
    static let rareOdds = 20
    var id = UUID()
    var species: String
    var color: String = PetPalette.defaultID
    var activeSeconds: Double = 0
    var adoptedAt = Date()
    var isRare = Int.random(in: 0..<PetRecord.rareOdds) == 0
    // 이름이 없던 이전 저장 데이터도 읽을 수 있게 옵셔널로 둔다.
    var name: String?
    var renamedAt: Date?
    // 30분이 지나도 사용자가 눌러 깨기 전까지는 알로 기다린다. 값이 없는 이전 데이터(nil)는 깬 것으로 보되,
    // 아직 30분 전인 알은 불러올 때 false로 바꾼다(PetStore.init).
    var hatched: Bool? = false
    // 종족(도마뱀, 고양이 등). 종족이 하나뿐이던 이전 데이터(nil)는 기본 종족(도마뱀)으로 읽는다.
    var family: String?
    // 음식별로 먹은 횟수. 화면에는 아직 보이지 않고 나중의 기록 기능을 위해 모은다.
    var meals: [String: Int]?
    // 좋아하는 음식을 한 번이라도 먹었는지. 그 뒤로는 간식 메뉴에 작은 하트가 붙는다.
    var favoriteFound: Bool?
    var care: PetCareState?
    // 마지막으로 바탕화면에 나온 때. 메뉴 막대 "펫 바꾸기"에 최근 순서로 보여 준다(docs/feature-friends.md 5절). 이전 데이터는 nil이다.
    var lastOutAt: Date?
    // 무료 알에서 낮은 확률로 나온 유료 품종(docs/eolla-rules.md 7절). 산 품종이 아니라 알에 금빛 별을 붙이지 않고 깰 때 놀라게 한다.
    // 이전 데이터(nil)는 산 품종으로 본다.
    var lucky: Bool?
    // 사용자가 눌러 알을 깬 때. 함께한 시간은 여기서부터 센다. 알일 때는 시간이 흐르지 않는다(사용자 결정, 2026-11-18).
    // 이 값이 생기기 전에 깬 펫(nil)은 데려온 때부터 센다.
    var hatchedAt: Date?
    // 어른이 된 펫이 바탕화면과 관리 창에 보일 모습("baby", "little"). 비우면 어른 모습이다. 내 펫에서 고른다(EOLLA-204).
    // 진짜 단계(stage)는 그대로라 성장, 알이 오는 때, 자리, 도감, 통계는 바뀌지 않는다.
    // PetStage가 아니라 글자로 둔다. 나중 버전이 새 값을 써도 이 버전이 기록 전체를 손상으로 읽지 않고 어른 모습으로 둔다.
    var look: String?
    // 모습을 고른 때. 이름(renamedAt)처럼 iCloud로 합칠 때 나중에 고른 쪽을 따른다. 이 필드를 모르는 이전 버전 앱이 빼고 올려도
    // 시각이 없는 쪽이 지므로 고른 모습이 남는다.
    var lookChangedAt: Date?
    // 입은 치장 아이템(EOLLA-292). 자리(머리, 목, 몸통, 다리) id에서 받은 기록(PetOwnedOutfit) id로 간다. 자리마다 하나씩 동시에 입는다.
    // 모두 글자로 둔다. 나중 버전이 이 버전이 모르는 자리나 아이템을 써도 기록 전체를 손상으로 읽지 않는다(모르는 아이템은 그리지 않는다).
    var worn: [String: String]?
    // 입은 것을 마지막으로 바꾼 때. 자리별 시각(wornAt)이 없는 개발 중 기록을 합칠 때만 쓴다.
    var wornChangedAt: Date?
    // 자리마다 입거나 벗은 때. iCloud로 합칠 때 자리마다 나중에 바꾼 쪽을 따른다. 한 Mac에서 모자를, 다른 Mac에서 목줄을 입혀도 둘 다 남는다.
    var wornAt: [String: Date]?

    // 한 자리를 입히거나(id) 벗긴다(nil).
    mutating func setWorn(_ slot: String, _ id: String?, at date: Date) {
        var next = worn ?? [:]
        next[slot] = id
        worn = next.isEmpty ? nil : next
        var times = wornAt ?? [:]
        times[slot] = date
        wornAt = times
        wornChangedAt = date
    }

    // 두 기록의 입은 것을 자리마다 합친다. 자리별 시각(wornAt)이 아예 없는 개발 중 기록만 그 기록의 wornChangedAt을 쓴다.
    static func mergedWorn(_ mine: PetRecord, _ theirs: PetRecord) -> (worn: [String: String]?, at: [String: Date]?) {
        let slots = Set((mine.worn ?? [:]).keys).union((theirs.worn ?? [:]).keys).union((mine.wornAt ?? [:]).keys).union((theirs.wornAt ?? [:]).keys)
        var worn: [String: String] = [:], times: [String: Date] = [:]
        for slot in slots {
            let a = mine.wornAt.map { $0[slot] ?? .distantPast } ?? mine.wornChangedAt ?? .distantPast
            let b = theirs.wornAt.map { $0[slot] ?? .distantPast } ?? theirs.wornChangedAt ?? .distantPast
            // 시각이 같으면 입은 쪽을 남긴다.
            let chosen = a == b ? (mine.worn?[slot] != nil ? mine : theirs) : (a > b ? mine : theirs)
            if let id = chosen.worn?[slot] { worn[slot] = id }
            let time = max(a, b)
            if time > .distantPast { times[slot] = time }
        }
        return (worn.isEmpty ? nil : worn, times.isEmpty ? nil : times)
    }
    // 아이템 id마다 고른 크기("small", "medium", "large"). 1.2 개발 중에만 고를 수 있었고 지금은 읽지 않는다(EOLLA-298, 크기는 PetOutfit.size로 고정).
    // 개발 중 기록을 이전 버전이 버리지 않게 필드와 합치기는 남겨 둔다.
    struct ItemSize: Codable, Equatable {
        let value: String
        let changedAt: Date
    }
    var itemSizes: [String: ItemSize]?

    func wears(_ record: String) -> Bool { worn?.values.contains(record) ?? false }

    // 지금 그릴 아이템들(자리 순서). 입은 기록이 남아 있고, 기한이 남았고, 이 펫(종족, 종, 보이는 단계)에 맞을 때만 준다.
    // 기한이 지나도 입은 값은 지우지 않는다(기한을 늘린 기록은 다시 보인다).
    func wornOutfits(owned: [PetOwnedOutfit], at date: Date = Date()) -> [PetOutfit] {
        guard let worn else { return [] }
        let order = PetOutfits.categories.map(\.id)
        return worn.sorted { (order.firstIndex(of: $0.key) ?? .max, $0.key) < (order.firstIndex(of: $1.key) ?? .max, $1.key) }.compactMap { slot, id in
            guard let record = owned.first(where: { $0.id == id }), record.isValid(at: date), let item = PetOutfits.find(record.item),
                  item.slot == slot, item.fits(family: family, species: species, stage: shownStage) else { return nil }
            return item
        }
    }

    static let hatchSeconds = PetStage.baby.start
    // 다 자란 알이 사용자를 기다리는 중. 이때는 성장 시간을 더하지 않는다.
    var isEggWaiting: Bool { hatched == false && activeSeconds >= Self.hatchSeconds }

    var stage: PetStage { hatched == false ? .egg : PetStage(activeSeconds: activeSeconds) }
    // 보이는 단계. 어른이 고른 모습(look)이 아기나 꼬마면 그 단계이고, 아니면 진짜 단계다(EOLLA-204).
    // 모델, 무대 크기, 인사말이 이 값을 쓴다. 성장 규칙과 기록은 stage를 쓴다.
    var shownStage: PetStage {
        guard isGrown, let chosen = look.flatMap(PetStage.init(rawValue:)), Self.looks.contains(chosen) else { return stage }
        return chosen
    }
    // 어른이 고를 수 있는 모습. 알은 모든 종이 같은 모델이고 누르면 깨는 동작과 부딪혀 뺐다(사용자 결정, 2026-11-30).
    static let looks: [PetStage] = [.baby, .little, .grown]
    // 단계와 종에 맞는 모델 이름은 종족 데이터가 정한다.
    var modelID: String { modelID(for: shownStage) }
    func modelID(for stage: PetStage) -> String { PetContent.family(family)?.modelID(stage: stage, species: species) ?? stage.rawValue }
    // 장면이 펫 바꾸기 연출을 할지 가리는 값. 다른 펫이 나오거나 어른이 모습을 고르면 달라진다(PetSceneView.petKey).
    // 진짜 단계는 넣지 않는다. 넣었더니 알이 깨거나 단계가 오를 때도 바꾸기 연출(popIn)이 부화 연출과 성장 카메라 전환을 덮었다(EOLLA-257, 2026-12-01).
    var sceneKey: String { "\(id.uuidString)/\(shownStage == stage ? "" : shownStage.rawValue)" }
    // 다음 단계의 모델 이름. 다 자랐으면 nil이다. 바탕화면 장면이 미리 풀어 두어 알이 깨거나 자라는 순간 멈칫하지 않는다(EOLLA-42).
    var nextModelID: String? {
        guard let next = PetStage.allCases.first(where: { $0 > stage }) else { return nil }
        return PetContent.family(family)?.modelID(stage: next, species: species) ?? next.rawValue
    }
    var isGrown: Bool { activeSeconds >= PetStage.grown.start }
    // 장면에 칠할 색 이름("종/털색"). 상점에서 산 품종의 알은 금빛 별이 붙는다("paid:" 앞머리). 무료 알에서 나온 유료 품종은 붙지 않는다.
    var sceneColor: String {
        let name = Self.paintName(species: species, color: color)
        return stage == .egg && PetContent.species(species)?.paid == true && lucky != true ? PetTint.paidEgg(name) : name
    }
    // 종과 털색으로 장면에 칠할 이름. 털색 목록이 있는 종이면 "종/털색", 없으면 털색 그대로다.
    // 온보딩의 알도 이 이름으로 칠해야 받은 뒤의 알과 색이 같다(EOLLA-208).
    static func paintName(species: String, color: String) -> String {
        PetContent.species(species)?.colors == nil ? color : "\(species)/\(color)"
    }
    // 종족 데이터에 있는 종인지. 저장 데이터를 읽을 때 손상 여부를 가린다.
    var isKnownSpecies: Bool { PetContent.family(family)?.contains(species) == true }
    // 함께한 시간 대신 보일 알 문구. 깬 펫은 nil이다.
    // 알 모습이면 늘 알 문구다. hatched가 빠진 이전 기록(nil)도 성장 시간이 30분 전이면 알이다(내 펫 화면에서 알에 "3일"이 붙었다).
    var eggLabel: String? {
        guard stage == .egg else { return nil }
        return isEggWaiting ? String(localized: "깨워 주길 기다려요") : String(localized: "알 속에서 자라는 중")
    }
    // 함께한 시간을 세기 시작한 때.
    var togetherSince: Date { hatchedAt ?? adoptedAt }
}

struct PetPreferences: Codable, Equatable {
    var visible = true
    // 바탕화면 펫 크기 배율. 기본 100%이고 설정에서 70~180%로 조절한다.
    var size = 1.0
    static let sizeRange = 0.7...1.8
    var reducedMotion = false
    var positionX: Double?
    var positionY: Double?
    // iCloud 보관 동의. 이전 저장 데이터에는 없으므로 옵셔널이며 nil은 꺼짐이다.
    var cloudSync: Bool?
    // 날씨에 반응하기. nil은 켜짐이다(사용자 결정, 2026-11-14). 펫을 맞이한 뒤 위치 권한을 묻는다.
    var weather: Bool?
    // 같이 일하기(맥북 보기, PetWork.swift). nil은 켜짐이다. 끄면 키를 누른 횟수도 읽지 않는다.
    var workAlong: Bool?
    // 화면 공유와 녹화에서 펫 숨기기. nil은 꺼짐이며 사용자가 저장한 선택은 유지한다.
    var hideInShares: Bool?
    // 돌봄 알림. nil은 켜짐이다. 펫을 맞이한 뒤 알림 권한을 묻는다.
    var careReminders: Bool?
    var snackReminderHours: Int?
    var waterReminderHours: Int?
    // 펫 다루는 법 튜토리얼(PetGuideView)을 본 적이 있는지. 건너뛰거나 창을 닫아도 본 것으로 친다(EOLLA-46).
    // nil은 아직 못 봤다는 뜻이라, 이 필드가 없던 버전에서 업데이트한 사람도 알이 아니면 한 번 뜬다.
    // iCloud를 합칠 때 설정은 이 Mac의 것을 남기므로(merged) 이 Mac에 남는 기록이다.
    var guideSeen: Bool?
}

// 튜토리얼이 시작된 곳. 사용 통계 guide_begin의 source로 보낸다.
enum PetGuideSource: String { case hatch, launch, replay, debug }

// 튜토리얼 단계가 기다리는 실제 조작. 저장소가 그 조작을 처리할 때 알린다(PetStore.guideEvent).
enum PetGuideAction { case greet, pet }

struct PetGuideEvent: Equatable {
    let action: PetGuideAction
    let id: Int
}

struct SavedHabitat: Codable, Equatable {
    var version = 1
    // 저장 형식의 세부 번호(1.2부터). 이보다 큰 기록은 더 새로운 앱이 쓴 것이라 읽지도 덮지도 않고 "앱을 업데이트하면 다시 동기화합니다"를 보인다.
    // version을 올리면 이미 나간 1.0과 1.1도 같은 안내를 보이지만 그 Mac은 펫 동기화가 통째로 멈춘다. 그래서 형식이 바뀌어도 이전 앱이 읽을 수 있으면
    // version은 그대로 두고 이 번호만 올린다. 이전 기록에는 없다(0으로 본다).
    static let currentRevision = 1
    var revision: Int?
    var current: PetRecord?
    var collection: [PetRecord] = []
    // 우리 집에서 쉬는 친구들(아직 어른이 아닌 친구). 바탕화면에는 current 한 마리만 나오고, 나온 친구만 자란다(docs/feature-friends.md).
    // 이전 저장 데이터에는 없으므로 옵셔널이다.
    var resting: [PetRecord]?
    // 문 앞에 찾아와 기다리는 알 하나. 나온 친구가 꼬마, 어른이 될 때 찾아오고, 받을 때까지 사라지지 않는다.
    var doorEgg: PetRecord?
    // 예전 대기 칸. 두 Mac의 기록을 합쳐 자라는 펫이 셋을 넘으면 나머지가 여기서 기다렸다(2026-11-18).
    // 2026-12-01부터 넘친 펫은 지운다(EOLLA-45). 옛 기록을 읽어 merged가 정리하도록 읽기만 하고, 합친 결과에서는 늘 비운다.
    var waiting: [PetRecord]?
    // "재설정하기"를 누른 시각. iCloud를 합칠 때 그 전에 데려온 친구를 되살리지 않는다.
    var resetAt: Date?
    // 이전 앱이 기록한 초기화만 시각으로 판정한다. 새 초기화는 화면에서 비운 개체만 지운다.
    var removedPetIDs: [UUID]?
    var legacyResetAt: Date?
    var resetCutoff: Date? { removedPetIDs == nil ? resetAt : legacyResetAt }

    var ownedPets: [PetRecord] {
        [current].compactMap { $0 } + (resting ?? []) + collection + (waiting ?? [])
    }
    var preferences = PetPreferences()
    // 아래 아이템 필드(outfits부터 giftID까지)는 이 기록에 함께 들고 있지만 저장할 때는 따로 담는다(SavedItems, 키 eolla.items.v1).
    // 이전 버전 앱은 이 기록을 통째로 올리며 모르는 필드를 버린다. 따로 둔 키는 이전 앱이 건드리지 않아 아이템을 잃지 않는다.
    // 받은 치장 아이템(EOLLA-292). 펫마다가 아니라 집 전체의 것이라 어느 펫에게나 입힌다. 이전 데이터에는 없다.
    // 재설정해도 지우지 않는다. 선물과 코드로 받은 것이라 잃으면 다시 받을 길이 없다.
    // 같은 아이템을 또 받으면 기록이 하나 더 생기고 카드도 하나 더 보인다.
    var outfits: [PetOwnedOutfit]?
    // 받은 소모 아이템 묶음과 쓴 기록(EOLLA-292). 남은 수는 묶음의 개수에서 쓴 기록을 빼서 센다(PetOwnedConsumable).
    var consumables: [PetOwnedConsumable]?
    var consumableUses: [PetConsumableUse]?
    // 되돌린 쓴 기록(PetConsumableUse.id). 보물상자로 받은 알이 두 Mac 합치기에서 자리 셋을 넘어 지워지면 그 상자를 돌려준다(EOLLA-295).
    var refundedUses: [String]?
    // 사용자가 직접 지운(재설정, 디버그 지우기) 펫의 id(EOLLA-298, EOLLA-300에서 상자 알만이 아니라 모두). 펫 기록의 removedPetIDs에는 넘친 펫 정리로 지운 알도 섞이는데,
    // 이전 버전(1.1)은 넘쳐 지운 상자 알의 상자를 돌려주지 않는다. 여기 없는 지운 상자 알은 넘쳐 지운 것으로 보고 상자를 돌려준다(reconcileChestEggs).
    // 아이템 키에 두므로 이전 버전이 지우지 않는다.
    var releasedPets: [String]?
    // 사용자가 지운 받은 기록(치장과 소모 아이템 묶음)의 id. iCloud로 아직 그 기록을 가진 다른 Mac과 합쳐도 되살아나지 않게 남긴다(removedPetIDs와 같다).
    var removedItems: [String]?
    // 숨긴 카드(PetItemFlag). 지급 기록 id가 열쇠다. 이전 소모 아이템은 아이템 id를 쓴다.
    var itemFlags: [String: PetItemFlag]?
    // 선물 받는 번호. 관리자가 이 번호로 선물을 보낸다. 처음 아이템 화면을 열 때 무작위로 만들고 iCloud로 다른 Mac과 같이 쓴다.
    // 이름, 이메일, 기기와 이어지지 않는 무작위 값이다.
    var giftID: String?
    // 두 Mac이 iCloud로 이어지기 전에 따로 만든 선물 받는 번호를 모두 남긴다. 합치면 giftID는 하나로 모이지만, 다른 번호로 온 선물도 계속 받는다.
    var giftIDs: [String]?
    // 친구가 바뀌거나 이름, 색을 고친 시각. iCloud와 맞출 때 어느 쪽이 최신인지 가린다.
    var updatedAt: Date?

    // 펫 기록 키(eolla.habitat.v1)에 담을 것. 아이템 필드를 빼고 세부 번호를 붙인다.
    var core: SavedHabitat {
        var core = self
        core.revision = Self.currentRevision
        core.outfits = nil
        core.consumables = nil
        core.consumableUses = nil
        core.refundedUses = nil
        core.releasedPets = nil
        core.removedItems = nil
        core.itemFlags = nil
        core.giftID = nil
        core.giftIDs = nil
        return core
    }
}

// 아이템 기록(EOLLA-292). 펫 기록과 다른 키(eolla.items.v1)에 이 Mac과 iCloud 모두 따로 저장한다(SavedHabitat.core).
nonisolated struct SavedItems: Codable, Equatable {
    static let currentRevision = 2
    var revision: Int? = Self.currentRevision
    var outfits: [PetOwnedOutfit]?
    var consumables: [PetOwnedConsumable]?
    var consumableUses: [PetConsumableUse]?
    var refundedUses: [String]?
    var releasedPets: [String]?
    var removedItems: [String]?
    var itemFlags: [String: PetItemFlag]?
    var giftID: String?
    var giftIDs: [String]?

    init() {}

    // 저장된 아이템 기록을 읽은 결과. 세부 번호를 먼저 보고, 더 새로운 앱의 기록이면 나머지를 풀지 않는다.
    // 전에는 통째로 푼 뒤에 번호를 봐서, 새 앱이 필드 모양을 바꾸면 "깨진 기록"으로 잘못 보고 덮어썼다.
    enum Read { case ok(SavedItems), newer, corrupt }

    static func read(_ data: Data) -> Read {
        struct Revision: Decodable { let revision: Int? }
        guard let revision = try? JSONDecoder().decode(Revision.self, from: data) else { return .corrupt }
        if (revision.revision ?? 0) > currentRevision { return .newer }
        guard let items = try? JSONDecoder().decode(SavedItems.self, from: data) else { return .corrupt }
        return .ok(items)
    }

    init(_ habitat: SavedHabitat) {
        outfits = habitat.outfits
        consumables = habitat.consumables
        consumableUses = habitat.consumableUses
        refundedUses = habitat.refundedUses
        releasedPets = habitat.releasedPets
        removedItems = habitat.removedItems
        itemFlags = habitat.itemFlags
        giftID = habitat.giftID
        giftIDs = habitat.giftIDs
    }

    var newer: Bool { (revision ?? 0) > Self.currentRevision }

    func apply(to habitat: inout SavedHabitat) {
        habitat.outfits = outfits
        habitat.consumables = consumables
        habitat.consumableUses = consumableUses
        habitat.refundedUses = refundedUses
        habitat.releasedPets = releasedPets
        habitat.removedItems = removedItems
        habitat.itemFlags = itemFlags
        habitat.giftID = giftID
        habitat.giftIDs = giftIDs
    }

    // 두 쪽을 모두 남긴다. 어느 한쪽에서 지운 기록(removedItems)은 빼고 지운 목록도 합친다.
    // 소모 아이템은 받은 묶음과 쓴 기록을 모두 합친다(남은 수가 맞는다). 숨기기는 카드마다 나중에 바꾼 쪽을 따른다.
    // 선물 받는 번호는 문자 순서로 앞선 쪽을 따른다. 두 Mac이 따로 만들어도 같은 값으로 모인다.
    static func merged(_ local: SavedItems, _ remote: SavedItems) -> SavedItems {
        var result = SavedItems()
        let removed = Set((local.removedItems ?? []) + (remote.removedItems ?? []))
        if !removed.isEmpty { result.removedItems = removed.sorted() }
        func union<T: Identifiable>(_ a: [T]?, _ b: [T]?, keep: (T) -> Bool, order: (T, T) -> Bool) -> [T]? where T.ID == String {
            guard a != nil || b != nil else { return nil }
            var seen = Set<String>()
            return ((a ?? []) + (b ?? [])).filter { keep($0) && seen.insert($0.id).inserted }.sorted(by: order)
        }
        result.outfits = union(local.outfits, remote.outfits, keep: { !removed.contains($0.id) }) {
            $0.receivedAt != $1.receivedAt ? $0.receivedAt < $1.receivedAt : $0.id < $1.id
        }
        result.consumables = union(local.consumables, remote.consumables, keep: { !removed.contains($0.id) }) {
            $0.receivedAt != $1.receivedAt ? $0.receivedAt < $1.receivedAt : $0.id < $1.id
        }
        result.consumableUses = union(local.consumableUses, remote.consumableUses, keep: { !removed.contains($0.grant) }) {
            $0.at != $1.at ? $0.at < $1.at : $0.id < $1.id
        }
        if local.itemFlags != nil || remote.itemFlags != nil {
            result.itemFlags = (local.itemFlags ?? [:]).merging(remote.itemFlags ?? [:]) { mine, theirs in
                mine.changedAt == theirs.changedAt ? (mine.hidden ? mine : theirs) : (mine.changedAt > theirs.changedAt ? mine : theirs)
            }
        }
        let refunded = Set((local.refundedUses ?? []) + (remote.refundedUses ?? []))
        if !refunded.isEmpty { result.refundedUses = refunded.sorted() }
        let released = Set((local.releasedPets ?? []) + (remote.releasedPets ?? []))
        if !released.isEmpty { result.releasedPets = released.sorted() }
        // 선물 받는 번호는 하나로 모으되 두 쪽이 만든 번호를 모두 남긴다. 다른 번호로 보낸 선물도 계속 받는다(PetGiftInbox).
        let ids = Set([local.giftID, remote.giftID].compactMap { $0 } + (local.giftIDs ?? []) + (remote.giftIDs ?? []))
        result.giftID = [local.giftID, remote.giftID].compactMap { $0 }.min() ?? ids.min()
        if ids.count > 1 { result.giftIDs = ids.sorted() }
        return result
    }
}

enum PetMood: String, CaseIterable {
    // sleepy는 앉아서 꾸벅 조는 모습, asleep은 C자로 웅크려 푹 자는 모습이다.
    // rainy, snowy, cold는 바깥 날씨 반응이다. 바깥이 더우면 컴퓨터 발열과 같은 warm을 쓴다.
    case idle, happy, sleepy, asleep, warm, held, rainy, snowy, cold

    // 평소처럼 둘러보고 돌아다니는 기분. 비, 눈, 추위에도 가만히 굳어 있지 않고 움직인다(사용자 요청, 2026-11-14).
    var roams: Bool { self == .idle || self == .rainy || self == .snowy || self == .cold }
}

// 관리 화면 이름 밑의 상태 표시 하나(PetStore.statusTags). bright는 부화와 자람처럼 놓치면 아쉬운 순간이다.
struct PetStatusTag: Hashable {
    let symbol: String
    let title: String
    var bright = false

    init(_ symbol: String, _ title: String, bright: Bool = false) {
        self.symbol = symbol
        self.title = title
        self.bright = bright
    }
}

// 먹이 한 번. 장면은 이 값을 받아 음식을 떨어뜨리고, 걸어가 먹고, 반응한 뒤 PetStore.finishMeal을 부른다.
struct PetMeal: Equatable {
    enum Reaction: String { case favorite, normal, full }

    let id: Int
    // 음식 id(foods.json). 음식 아이템이면 아이템 id(items.json)다.
    let food: String
    // 음식 아이템의 블록 모델(food-models.json). nil이면 음식의 모델을 쓴다.
    var model: String? = nil
    let reaction: Reaction
    // 같은 반응도 매번 같지 않도록 두 가지 중 하나를 고른다.
    let variant: Int
    // 음식이 떨어지는 쪽. -1은 왼쪽, 1은 오른쪽.
    let side: Int
}

// 알의 모습. 금이 15분과 25분에 하나씩 늘고, 30분부터 움찔하며 기다리다가 누르면 부화한다.
enum EggPhase: String, CaseIterable {
    case calm, cracked, cracking, ready, hatching

    init(activeSeconds: Double) {
        switch activeSeconds {
        case ..<900: self = .calm
        case ..<1500: self = .cracked
        case ..<PetRecord.hatchSeconds: self = .cracking
        default: self = .ready
        }
    }
}

// 바탕화면 펫의 걷기 상태(PetStore.walking). 바탕화면 펫 화면(DesktopPetView)만 관찰한다.
@MainActor
final class DesktopMotion: ObservableObject {
    @Published var walking = 0
    // 새가 말풍선 자리까지 높이 날고 있는지. 이때는 말풍선이 얼굴을 가려서 내려앉으면서 띄운다.
    @Published var soaring = false
}

@MainActor
final class PetStore: ObservableObject {
    // 언어마다 다른 이름 목록을 쓴다. 쉼표로 구분한 한 문자열로 번역한다.
    static var randomNames: [String] { String(localized: "모찌,콩이,보리,두부,호두,밤이,초코,구름,감자,토리,라임,쑥이,단추,몽이,후추,자두").split(separator: ",").map(String.init) }
    static let nameLimit = 12
    @Published var homePage: PetHomePage? {
        didSet { if live, homePage != oldValue { PetAnalytics.shared.screen(homePage.map { "\($0)" } ?? "home") } }
    }
    @Published var habitat: SavedHabitat
    // tick이 본 마지막 아이템. 기한이 지나 바뀌면 장면을 다시 그리게 한다.
    private var lastSceneOutfits: [PetWornOutfit] = []
    @Published var mood: PetMood = .idle
    @Published var greeting = false
    // 인사할 때 말풍선에 띄우는 한마디. 같은 말이 연달아 나오지 않게 고른다(greetingLines).
    @Published private(set) var greetingLine = ""
    // 말풍선이 떠 있을 때까지. 기쁜 표정(reactionUntil)과 따로 둔다. 연달아 누를 때는 표정은 그대로 두고 말만 바뀐다(FB-19).
    private var bubbleUntil = Date.distantPast
    // 첫 만남이 끝나 바탕화면에 알이 처음 나왔을 때 한 번 콩닥 뛰게 한다(연출 1번).
    @Published private(set) var welcomeBeats = 0
    // 4초 안에 다시 누르면 반응이 점점 작아진다. 0은 폴짝과 버릇, 1은 갸웃, 2는 깜빡이며 살짝 돌아앉기(2026-11-22 사용자 결정).
    // 0일 때만 기분(.happy)을 바꾸고, 1과 2는 greets를 올려 바탕화면 펫이 작은 반응만 하게 한다.
    @Published private(set) var greets = 0
    @Published private(set) var greetLevel = 0
    private var greetedAt = Date.distantPast
    func welcome() { welcomeBeats += 1 }
    // 알이 깨지는 짧은 연출이 도는 동안 true. 연출이 끝나면 아기로 바뀐다.
    @Published var hatching = false
    // 깨우기마다 올리는 번호. 깨는 중에 펫을 바꾸면(bringOut) 올려서, 앞 작업이 뒤 깨우기의 연출을 일찍 끝내지 않게 한다.
    private var hatchToken = 0
    // 값이 바뀔 때마다 펫 둘레에 반짝임이 한 번 퍼진다. 단계가 오를 때 같은 축하 연출에 쓴다.
    @Published var celebration = 0
    // 바탕화면에서 걷는 방향. 0이면 서 있고, 1과 -1은 걷기, 2와 -2는 달리기다(오른쪽이 +). DesktopPetController가 정한다.
    // 위아래로 걷는 중(사다리 타듯 등을 보임). 1이면 위로, -1이면 아래로, 0이면 옆 걸음이나 멈춤(DesktopPetController).
    // 바탕화면 펫만 보는 값이라 따로 발행한다(motion). 여기서 발행하면 걸음을 떼고 멈출 때마다 관리 창, 메뉴 막대, 디버그 창이 모두 다시 계산됐다.
    let motion = DesktopMotion()
    var walking: Int {
        get { motion.walking }
        set { if motion.walking != newValue { motion.walking = newValue } }
    }
    // 쓰다듬기. 펫 위에서 커서를 좌우로 문지르면 켜지고, 문지르기를 멈추면 0.9초 뒤 꺼진다(rub).
    @Published private(set) var petting = false
    private var rubLastX: CGFloat?
    private var rubDirection: CGFloat = 0
    private var rubTurns: [Double] = []
    private var lastRubAt = 0.0
    private var restingRub = false
    private var idleBeforeRub: Double = 0
    private(set) var lastMoodIdle: Double = 0
    struct SleepLimits {
        var doze: Int
        var sleep: Int
        static let day = Self(doze: 180, sleep: 600)
        static let night = Self(doze: 60, sleep: 180)
    }
    struct SleepSimulation {
        var night: Bool
        var idleSeconds: Int
        var batteryLevel: Int
        var onPower: Bool
        var allowNaps = true
        var lowBattery = PetBattery.low
        var dayLimits = SleepLimits.day
        var nightLimits = SleepLimits.night
        var limits: SleepLimits {
            get { night ? nightLimits : dayLimits }
            set { if night { nightLimits = newValue } else { dayLimits = newValue } }
        }
    }
    @Published var sleepSimulation: SleepSimulation?
    private(set) var sleepReason = "판정 대기"
    var sleepIsNight: Bool {
        if let sleepSimulation { return sleepSimulation.night }
        let hour = Calendar.current.component(.hour, from: Date())
        return hour >= 23 || hour < 6
    }
    var sleepBattery: PetBattery.Reading? {
        guard let sleepSimulation else { return battery }
        return .init(level: sleepSimulation.batteryLevel, onPower: sleepSimulation.onPower)
    }
    private var sleepBatteryIsLow: Bool {
        guard let reading = sleepBattery else { return false }
        return !reading.onPower && reading.level <= (sleepSimulation?.lowBattery ?? PetBattery.low)
    }
    func startSleepSimulation() {
        guard DebugAccess.shared.allowed else { return }
        sleepSimulation = .init(night: sleepIsNight, idleSeconds: min(1200, Int(Self.idleSeconds)), batteryLevel: battery?.level ?? 100, onPower: battery?.onPower ?? true)
    }
    private var pettedAt: Date?
    private var wokeAt: Date?
    // 달리기를 3번에 1번으로 올리는 때: 깨어난 직후, 맛있게 먹은 뒤, 쓰다듬은 뒤 1분(2026-11-22 사용자 결정). 평소에는 10번에 1번이다.
    var feelsLively: Bool {
        let recent = { (date: Date?) in date.map { Date().timeIntervalSince($0) < 60 } ?? false }
        return recent(wokeAt) || recent(pettedAt) || (lastMeal?.reaction != .full && recent(lastMeal?.at))
    }
    // 배터리(PetBattery.swift). 노트북에서만 값이 있다. 낮으면 졸고, 충전을 시작하면 반긴다.
    @Published private(set) var battery: PetBattery.Reading?
    // 바탕화면 펫의 그리기를 멈출 때와 전원 상태(updateRendering).
    @Published private(set) var renderRest = false
    @Published private(set) var power: PetPower = .plugged
    private var lastBatteryCheck = -10.0
    private var lockedAt: Date? { didSet { updateOutsideRest() } }
    private var sessionLocked = false { didSet { updateOutsideRest() } }
    // 맥북 보기(PetWork.swift). nil이면 맥북이 없다. 일하는 동안은 돌아다니지 않고 낮잠도 미룬다.
    @Published private(set) var work: PetWork?
    private var typing = TypingMeter()
    private var workRestUntil = 0.0
    // 같이 일하다 잠깐 쉬기(TypingMeter.breakEvery). 사용자가 계속 쳐도 펫은 가끔 손을 멈춘다.
    private var nextBreak = 0.0
    private var breakUntil = 0.0
    // 지금 먹고 있는 먹이. 먹는 동안은 돌아다니기, 잠, 인사가 끼어들지 않는다.
    @Published private(set) var meal: PetMeal?
    // 배부름 계산용 최근 간식 시각. 저장하지 않는다.
    private var recentSnacks: [Date] = []
    // 방금 있었던 일 한 줄(메뉴 막대)에 쓰는 마지막 먹이. 저장하지 않는다.
    private(set) var lastMeal: (food: String, reaction: PetMeal.Reaction, at: Date)?
    private var mealCount = 0
    static let fullLimit = 3
    static let fullWindow: TimeInterval = 600
    @Published var storageMessage: String?
    // 바깥 날씨와 날씨 받기 상태(PetWeather.swift).
    @Published private(set) var weather: PetWeather?
    @Published private(set) var weatherAccess: LocationAccess = .off
    private var weatherWatcher: WeatherWatcher?
    // 지운 장소 기억하기(EOLLA-185)가 이 Mac에 남긴 칸별 머문 시간. 위치 기록이 남지 않게 실행할 때마다 지운다(없으면 그냥 지나간다).
    private static let removedPlacesKey = "eolla.places.v1"
    private let defaults: UserDefaults
    private var lastLocalData: Data?
    private var lastPersistedHabitat: SavedHabitat?
    // 사용 통계에 마지막으로 설정 확인을 맡긴 때의 설정. 같으면 저장할 때 다시 맡기지 않는다(EOLLA-188).
    private var analyticsPreferences: PetPreferences?
    private var timer: Timer?
    // 실제 앱에서 도는 저장소인지. 검증 프로그램과 미리보기에서는 위치와 알림 권한을 건드리지 않는다.
    private var live = false
    // 사용 통계(PetAnalytics). 미리보기처럼 타이머 없이 만든 store는 보내지 않는다.
    private func track(_ name: String, _ parameters: [String: Any] = [:]) {
        guard live else { return }
        PetAnalytics.shared.log(name, parameters)
    }
    // 이벤트마다 붙이는 지금 펫의 정보. 이름은 보내지 않는다.
    private func petParameters(_ pet: PetRecord?) -> [String: Any] {
        guard let pet else { return [:] }
        return ["species": pet.species, "family": pet.family ?? PetContent.defaultFamily, "stage": pet.stage.rawValue,
                "color": pet.color, "rare": pet.isRare, "lucky": pet.lucky == true, "active_hours": Int(pet.activeSeconds / 3600),
                "days_since_adopted": max(0, Calendar.current.dateComponents([.day], from: pet.adoptedAt, to: Date()).day ?? 0)]
    }
    private var lastTick = ProcessInfo.processInfo.systemUptime
    // 성장 시간과 머문 시간은 매초 늘지만 화면은 단계가 바뀔 때만 달라진다. @Published 값에 매초 쓰면 모든 화면이 매초 다시 그려지므로,
    // 여기에 모았다가 화면에 보이는 것이 달라질 때(milestones)와 저장할 때만 옮긴다(flushGrowth).
    private var pendingGrowth = 0.0
    private var pendingCare = 0.0
    private var careRequest: Task<Void, Never>?
    private var lastCareAttempt = -60.0
    private var lockObservers: [NSObjectProtocol] = []
    private static let milestones: [Double] = [900, 1500] + PetStage.allCases.map(\.start) + [PetStage.grown.start + 1800]
    private var lastSave = ProcessInfo.processInfo.systemUptime
    private var reactionUntil = Date.distantPast
    // 낮잠: 사용자가 컴퓨터를 쓰는 동안에도 25분에서 45분마다 3분에서 6분 잔다. 인사하거나 들거나 먹이를 주면 깬다.
    private var napFrom = Date.distantPast
    private var napUntil = Date.distantPast
    private var nextNap = Date().addingTimeInterval(.random(in: 1500...2700))
    private var sleeping = false { didSet { updateOutsideRest() } }
    private var observers: [NSObjectProtocol] = []
    private var canPersist = true
    private static let key = "eolla.habitat.v1"
    // 아이템 기록(SavedItems). 이 Mac과 iCloud 모두 펫 기록과 따로 둔다.
    private static let itemsKey = "eolla.items.v1"
    // iCloud 올리기 보호(출시 전 점검, 2026-11-17).
    // 1. 새 Mac에서 iCloud의 첫 내려받기가 끝나기 전에 올리면 빈 기록이 진짜 백업을 덮는다. 원격 기록을 한 번 봤거나,
    //    첫 내려받기 알림이 왔거나, 이 Mac이 이 iCloud 계정으로 전에 올린 적이 있거나, 기다린 지 10분이 지나야(정말 처음 쓰는 사람) 올린다.
    // 2. 원격 기록이 새 버전 앱의 것(버전이 더 높거나 모르는 종)이면 덮지 않고 올리기를 멈춘다. 앱을 업데이트하면 다시 읽혀 풀린다.
    //    아예 깨져 읽을 수 없는 기록은 이 Mac에 원본을 따로 보관한 뒤 덮어도 된다(멈추면 영영 백업을 못 한다).
    // 3. 마지막으로 올린 것과 같으면 다시 올리지 않는다.
    private static let cloudUploadedKey = "eolla.cloud.uploaded"
    private static let cloudAccountKey = "eolla.cloud.account"
    private static let cloudBrokenKey = "eolla.cloud.unreadable"
    // 화면의 알 받기 버튼이 다시 그려지도록 발행한다(cloudLoading).
    @Published private var cloudSeenRemote = false
    private var receivedInitialSync = false
    private(set) var cloudBlocked = false
    private var cloudWaitSince = ProcessInfo.processInfo.systemUptime
    private var lastCloudData: Data?
    private var lastCloudItemsData: Data?
    private var lastLocalItemsData: Data?
    // iCloud의 아이템 기록이 더 새로운 앱이 쓴 것이면 아이템만 올리지 않는다(펫 기록은 계속 오간다).
    private var cloudItemsBlocked = false
    // 이 Mac의 아이템 기록이 더 새로운 앱의 것이면 아이템을 읽지도 쓰지도 않는다. 펫은 그대로 오간다. 앱을 업데이트하면 풀린다.
    private(set) var itemsLocked = false
    // 아이템 화면 위에 보일 안내. 아이템 기록만 잠기거나 받은 아이템을 저장하지 못했을 때 쓴다.
    @Published var itemsMessage: String?
    private static let itemsBrokenKey = "eolla.items.unreadable"
    private static let cloudItemsBrokenKey = "eolla.cloud.items.unreadable"
    // 아이템을 바꿀 수 있는지. 펫 기록을 못 읽었거나 아이템 기록이 잠겼으면 바꾸지 않는다.
    var canEditItems: Bool { canPersist && !itemsLocked }

    private func lockItems() {
        if !itemsLocked { track("storage_items_newer") }
        itemsLocked = true
        itemsMessage = String(localized: "더 새로운 버전에서 저장한 아이템이 있어요. 앱을 업데이트하면 다시 보여요.")
    }

    // 읽지 못한 아이템 기록의 원본을 한 번 보관한다. 같은 원본을 다시 보관하지 않는다.
    private func keepBrokenItems(_ data: Data, key: String, reason: String) {
        guard defaults.data(forKey: key) != data else { return }
        defaults.set(data, forKey: key)
        PetAnalytics.shared.log("cloud_record_unreadable", ["reason": reason])
    }
    private var cloudReady: Bool {
        if current == nil, habitat.resetAt == nil { return cloudSeenRemote || receivedInitialSync }
        return cloudSeenRemote || defaults.bool(forKey: Self.cloudUploadedKey) || ProcessInfo.processInfo.systemUptime - cloudWaitSince >= 600
    }
    private let cloud: NSUbiquitousKeyValueStore?
    private var cloudObserver: NSObjectProtocol?
    private var lastCloudSave = ProcessInfo.processInfo.systemUptime
    var desktop: DesktopPetController?
    // 관리 창을 여는 길. AppDelegate가 넣는다(showHome). 튜토리얼을 띄울 때 창이 닫혀 있으면 연다.
    var showHome: ((String) -> Void)?
    // 튜토리얼(PetGuideView). 도는 동안 값이 있고, 그동안 바탕화면 펫은 잠깐 숨는다(visible 설정은 그대로다).
    @Published private(set) var guide: PetGuideSource?
    // 튜토리얼 단계가 기다리는 조작(인사, 쓰다듬기)이 일어날 때마다 번호를 올려 알린다.
    @Published private(set) var guideEvent: PetGuideEvent?
    // 튜토리얼을 띄울 조건이 처음 맞은 때. 켜자마자 바로 덮지 않고 조금 뒤에 띄운다.
    private var guideDueSince: Date?

    init(defaults: UserDefaults = .standard, cloud: NSUbiquitousKeyValueStore? = nil, startTimer: Bool = true) {
        self.defaults = defaults
        self.cloud = cloud
        if let data = defaults.data(forKey: "eolla.habitat.v1") {
            lastLocalData = data
            do {
                var saved = Self.migrated(try JSONDecoder().decode(SavedHabitat.self, from: data))
                guard saved.version == 1, (saved.revision ?? 0) <= SavedHabitat.currentRevision, Self.isValid(saved) else { throw CocoaError(.coderReadCorrupt) }
                // 아이템은 따로 둔 키에서 읽어 합친다. 더 새로운 앱이 쓴 기록이면 펫 기록처럼 읽지 않고 원본을 보관한다.
                // 아이템 기록이 더 새로운 앱의 것이어도 펫은 그대로 읽는다. 아이템만 잠그고(itemsLocked) 원본은 건드리지 않는다.
                // 깨진 아이템 기록은 원본을 따로 보관하고 이어 간다. 전에는 둘 다 펫까지 통째로 못 읽었다.
                var unreadItems: SavedItems.Read?
                if let itemsData = defaults.data(forKey: Self.itemsKey) {
                    lastLocalItemsData = itemsData
                    let read = SavedItems.read(itemsData)
                    if case .ok(let items) = read { SavedItems.merged(SavedItems(saved), items).apply(to: &saved) } else { unreadItems = read }
                }
                habitat = saved
                if case .newer = unreadItems { lockItems() }
                if case .corrupt = unreadItems, let itemsData = lastLocalItemsData { keepBrokenItems(itemsData, key: Self.itemsBrokenKey, reason: "local_items_corrupt") }
                habitat.preferences.size = min(PetPreferences.sizeRange.upperBound, max(PetPreferences.sizeRange.lowerBound, habitat.preferences.size))
            } catch {
                PetAnalytics.shared.error("storage_read", error)
                habitat = SavedHabitat()
                storageMessage = String(localized: "저장된 펫을 읽지 못했어요. 원본 데이터는 그대로 보관하고 있어요.")
                canPersist = false
            }
        } else { habitat = SavedHabitat() }
        if habitat.current != nil, (habitat.current?.name ?? "").isEmpty { habitat.current?.name = Self.randomNames.randomElement() }
        // 이전 버전에서 이름을 비운 채 바꿔 쉬게 된 펫과 도감 펫도 이름을 채운다.
        for index in (habitat.resting ?? []).indices where (habitat.resting?[index].name ?? "").isEmpty { habitat.resting?[index].name = Self.randomNames.randomElement() }
        for index in habitat.collection.indices where (habitat.collection[index].name ?? "").isEmpty { habitat.collection[index].name = Self.randomNames.randomElement() }
        // 다 자란 펫을 데리고 나온 기록과 도감 기록이 겹친 이전 데이터를 정리한다(normalized).
        habitat = Self.normalized(habitat)
        ensureDoorEgg()
        // 부화 단계가 생기기 전에 분양받은 알도 아직 30분이 안 됐다면 눌러서 깨우도록 맞춘다.
        // 나온 펫만 맞추던 것을 쉬는 펫과 문 앞 알에도 맞춘다(2026-11-20).
        func settleEgg(_ pet: inout PetRecord) { if pet.hatched == nil, pet.activeSeconds < PetRecord.hatchSeconds { pet.hatched = false } }
        if habitat.current != nil { settleEgg(&habitat.current!) }
        for index in (habitat.resting ?? []).indices { settleEgg(&habitat.resting![index]) }
        if habitat.doorEgg != nil { settleEgg(&habitat.doorEgg!) }
        if let cloud, canPersist {
            cloudObserver = NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud, queue: .main) { [weak self] note in
                let reason = note.userInfo?[NSUbiquitousKeyValueStoreChangeReasonKey] as? Int
                Task { @MainActor [weak self] in
                    if reason == NSUbiquitousKeyValueStoreQuotaViolationChange {
                        self?.cloudSyncFailed = true
                        self?.cloudStatus = "iCloud 저장 공간을 확인한 뒤 다시 시도해 주세요"
                        self?.track("cloud_quota_exceeded")
                        return
                    }
                    // 계정이 바뀌면 그 계정의 기록을 처음부터 다시 기다린다.
                    if reason == NSUbiquitousKeyValueStoreAccountChange {
                        self?.receivedInitialSync = false
                        self?.resetCloudWait()
                    }
                    // 첫 내려받기가 끝났으면 원격이 비어 있어도 올려도 된다.
                    if reason == NSUbiquitousKeyValueStoreInitialSyncChange { self?.receivedInitialSync = true; self?.cloudSeenRemote = true }
                    // 처음 내려받거나 계정이 바뀌면 iCloud의 기록을 따른다.
                    self?.mergeCloud(preferCloud: reason == NSUbiquitousKeyValueStoreInitialSyncChange || reason == NSUbiquitousKeyValueStoreAccountChange)
                }
            }
            if cloudSync { checkCloudAccount() }
            cloud.synchronize()
            mergeCloud(preferCloud: false)
        }
        defaults.removeObject(forKey: Self.removedPlacesKey)
        guard startTimer else { return }
        live = true
        if !canPersist { track("storage_read_failed") }
        // 온보딩 중에는 권한을 묻지 않는다. 펫이 있을 때만 시작하고, 첫 분양에서는 adopt가 시작한다.
        if current != nil { startOutside() }
        // 메뉴 막대 메뉴, 오른쪽 클릭 메뉴, 슬라이더를 끄는 동안에도 돌도록 common 모드에 넣는다. 기본 모드면 그동안 멈춰 성장 시간이 빠졌다.
        let tickTimer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        tickTimer.tolerance = 0.1
        RunLoop.main.add(tickTimer, forMode: .common)
        timer = tickTimer
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                let next = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                guard Self.systemReducesMotion != next else { return }
                Self.systemReducesMotion = next
                self?.objectWillChange.send()
                self?.desktop?.sync()
            }
        })
        let distributed = DistributedNotificationCenter.default()
        for (name, locked) in [("com.apple.screenIsLocked", true), ("com.apple.screenIsUnlocked", false)] {
            lockObservers.append(distributed.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.sessionLocked = locked
                    if locked { PetCareNotifications.shared.cancel() }
                    self.lastTick = ProcessInfo.processInfo.systemUptime
                    // 잠금 화면 뒤로 미뤄 둔 반기기를 잠금이 풀린 뒤에 한다(EOLLA-264).
                    if !locked, self.welcomeAfterUnlock {
                        self.welcomeAfterUnlock = false
                        self.welcomeWhenShown()
                    }
                }
            })
        }
        let center = NSWorkspace.shared.notificationCenter
        // 화면이 꺼졌다 켜질 때. 30초 넘게 꺼져 있다가 켜지면 펫이 반긴다(welcomeBack). 공개 알림만 쓴다.
        observers.append(center.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.lockedAt = Date(); self?.welcomeAfterUnlock = false; PetCareNotifications.shared.cancel() }
        })
        // 화면이 켜질 때 잠금 화면이 떠 있으면 반기기를 잠금이 풀릴 때까지 미룬다(EOLLA-264).
        // 전에는 잠금 화면 뒤에서 바로 반겨, 그리기가 멈춘 채 2초가 지나 비밀번호로 푸는 사람은 폴짝을 보지 못했다.
        observers.append(center.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let locked = self.lockedAt else { return }
                self.lockedAt = nil
                guard Date().timeIntervalSince(locked) >= 30 else { return }
                if self.sessionLocked { self.welcomeAfterUnlock = true } else { self.welcomeWhenShown() }
            }
        })
        observers.append(center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.sleeping = true; self?.save(); PetCareNotifications.shared.cancel() }
        })
        observers.append(center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.sleeping = false
                self?.lastTick = ProcessInfo.processInfo.systemUptime
            }
        })
    }

    var current: PetRecord? { habitat.current }
    var modelID: String { current?.modelID ?? "egg" }
    var eggPhase: EggPhase? {
        guard let pet = current, pet.modelID == "egg" else { return nil }
        return hatching ? .hatching : EggPhase(activeSeconds: pet.activeSeconds)
    }
    var isEggWaiting: Bool { current?.isEggWaiting == true && !hatching }
    var color: String { current?.color ?? PetPalette.defaultID }
    // 여러 친구(docs/feature-friends.md). 아직 어른이 아닌 친구는 나온 친구와 우리 집을 합쳐 세 마리까지 키운다.
    static let raisingLimit = 3
    var resting: [PetRecord] { habitat.resting ?? [] }
    var doorEgg: PetRecord? { habitat.doorEgg }
    var raisingCount: Int { (current.map { $0.isGrown ? 0 : 1 } ?? 0) + resting.count }
    // 새 친구를 하나 더 들일 자리가 있는지. 나온 친구가 어른이면 도감으로 가므로 자리를 차지하지 않는다.
    var hasRoom: Bool { raisingCount < Self.raisingLimit && !cloudLoading }
    // iCloud를 켰는데 이 Mac이 아직 기록을 한 번도 받지 못했다(새 Mac). 다른 Mac의 펫을 모르는 채 알을 받으면 자리가 셋을 넘으므로 그동안 알 받기를 막는다.
    // 10분이 지나면(cloudReady) 기록이 없는 것으로 보고 푼다.
    var cloudLoading: Bool { cloudSync && cloud != nil && !cloudReady && current != nil }
    // 알을 받을 수 없을 때 버튼 대신 보일 말.
    var noRoomMessage: String {
        cloudLoading ? String(localized: "iCloud에서 펫을 불러오는 중이에요") : String(localized: "자라는 펫이 이미 3마리예요")
    }

    // 펫 바꾸기(docs/feature-friends.md 5절). 다 자란 펫도 언제든 다시 데리고 나온다. 나와 있는 동안은 collection에서 빠져 한 곳에만 있다.
    // 다 자란 펫은 몇 마리든 둘 수 있고 자리 셋에 들어가지 않는다.
    var grownPets: [PetRecord] { habitat.collection }
    private static func recent(_ a: PetRecord, _ b: PetRecord) -> Bool { (a.lastOutAt ?? a.adoptedAt) > (b.lastOutAt ?? b.adoptedAt) }
    // 내 펫 화면 순서: 나온 펫, 쉬는 펫, 다 자란 펫(각각 최근에 나온 순서).
    var allPets: [PetRecord] { [current].compactMap { $0 } + resting.sorted(by: Self.recent) + grownPets.sorted(by: Self.recent) }
    // 도감에 오른 펫: 종이 드러난(알이 아닌) 모든 내 펫. 나온 펫이 먼저, 그다음 최근에 나온 순서다(EOLLA-26).
    // 전에는 도감 화면이 다 자란 펫만 따로 골라 아기와 꼬마가 내 펫에만 보였다.
    var dexPets: [PetRecord] {
        ([current].compactMap { $0 } + (resting + grownPets).sorted(by: Self.recent)).filter { $0.stage.revealsSpecies }
    }
    // 이 펫을 지금 데리고 나올 수 있는지. 쉬는 펫이거나 아는 종의 다 자란 펫이어야 한다.
    func canBringOut(_ id: UUID) -> Bool {
        guard canPersist, current?.id != id else { return false }
        if resting.contains(where: { $0.id == id }) { return true }
        return grownPets.contains { $0.id == id && $0.isKnownSpecies && $0.isGrown && $0.activeSeconds.isFinite }
    }
    var sceneColor: String { current?.sceneColor ?? PetPalette.defaultID }
    // 지금 모습을 펫이 직접 말하듯 전하는 한 줄(관리 화면). 나이, 단계, 남은 시간은 말하지 않는다(기획안).
    // 말투는 해요체다. 명사로 끝나는 딱딱한 표현("조는 중") 대신 펫이 하는 말로 쓴다(사용자 결정, 2026-11-14).
    var statusLine: String {
        guard current != nil else { return String(localized: "대기 중") }
        if !isVisible { return String(localized: "잠깐 숨어서 쉬고 있어요") }
        if hatching { return String(localized: "지금 나가고 있어요!") }
        if let phase = eggPhase {
            switch phase {
            case .ready: return String(localized: "톡톡, 이제 나가고 싶어요")
            case .cracked, .cracking: return String(localized: "꼼지락, 안에서 움직이고 있어요")
            default: return String(localized: "알 속에서 자라고 있어요")
            }
        }
        if meal != nil { return isDrinking ? String(localized: "꿀꺽꿀꺽, 물 마시고 있어요") : String(localized: "냠냠, 맛있게 먹고 있어요") }
        if petting { return String(localized: "쓰다듬어 주니까 너무 좋아요") }
        if mood == .sleepy, sleepBatteryIsLow { return String(localized: "배터리가 없어서 저도 졸려요") }
        // 자라는 순간: 어른이 되어 종이 드러난 뒤 30분 동안 한 번 받아 준다.
        if let pet = current, growthMoment != nil, mood == .idle || mood == .happy {
            if let species = PetContent.family(pet.family)?.speciesName(pet.species) {
                return Self.revealLine(name: pet.name ?? "", species: species)
            }
            return String(localized: "저 이제 다 컸어요!")
        }
        switch mood {
        case .happy: return String(localized: "지금 기분 최고예요!")
        case .sleepy: return String(localized: "꾸벅꾸벅, 졸려요")
        case .asleep: return String(localized: "쿨쿨, 자고 있어요")
        case .warm: return weather == .hot ? String(localized: "오늘 너무 더워요") : String(localized: "Mac이 뜨거워서 저도 더워요")
        case .held: return String(localized: "으악, 어디 가는 거예요?")
        case .rainy: return String(localized: "밖에 비가 와요")
        case .snowy: return String(localized: "눈이 와요! 신나요!")
        case .cold: return String(localized: "으으, 오늘 좀 추워요")
        case .idle: break
        }
        // 게이지가 20% 아래로 떨어지면 먼저 말한다.
        if let needLine { return needLine }
        if let petted = pettedAt, Date().timeIntervalSince(petted) < 600 { return String(localized: "아까 쓰다듬어 줘서 기분이 좋아요") }
        if let last = lastMeal, Date().timeIntervalSince(last.at) < 900, let food = PetFood.find(last.food) {
            if last.reaction == .full { return String(localized: "배불러서 더는 못 먹어요") }
            if last.reaction == .favorite { return String(localized: "\(food.localizedName) 정말 좋아해요!") }
            return food.kind == .drink ? String(localized: "물 마시니까 시원해요") : String(localized: "\(food.localizedName) 잘 먹었어요")
        }
        // 음식 아이템(슈퍼푸드)은 foods.json에 없으므로 아이템 이름으로 말한다.
        if let last = lastMeal, Date().timeIntervalSince(last.at) < 900, let item = consumableDefinition(last.food) {
            return String(localized: "\(PetContent.localized(item.name)) 잘 먹었어요")
        }
        return Self.idleLine(at: Date())
    }

    // 관리 화면 이름 밑의 상태 표시. 펫이 하는 짧은 말 한 줄로 지금 모습을 보여 준다(사용자 문구, 2026-11-27, EOLLA-155. 전에는 "졸림" 같은 짧은 낱말을 여러 개 이었다).
    // 첫째는 지금 하는 일이나 기분, 그 뒤는 배고픔과 목마름이다. 문장(statusLine)은 VoiceOver 알림과 디버그 창에 남는다.
    var statusTags: [PetStatusTag] {
        guard current != nil else { return [] }
        if !isVisible { return [.init("eye.slash", String(localized: "집사님의 집중을 돕는 중"))] }
        if hatching { return [.init("sparkles", String(localized: "세상에 한 발짝 내디뎌 보는 중"), bright: true)] }
        if let phase = eggPhase {
            switch phase {
            case .ready: return [.init("hand.tap", String(localized: "이제 집사님을 만날 준비가 다 되었어요!"), bright: true)]
            case .cracked, .cracking: return [.init("waveform.path", String(localized: "집사님은 어떤 모습일까요?"))]
            default: return [.init("hourglass", String(localized: "알 속에 생명체가 감지됨"))]
            }
        }
        var tags: [PetStatusTag] = []
        if meal != nil {
            tags.append(isDrinking ? .init("drop.fill", String(localized: "물 마시는 중")) : .init("fork.knife", String(localized: "간식 먹는 중")))
        } else if petting {
            tags.append(.init("hand.raised.fill", String(localized: "집사님이 저를 사랑하나 봐요!")))
        } else if growthMoment != nil, mood == .idle || mood == .happy {
            tags.append(.init("sparkles", String(localized: "저도 이제 어른이 되었어요!"), bright: true))
        } else {
            switch mood {
            case .happy: tags.append(.init("face.smiling", String(localized: "야호! 기분이 너무 좋아요!")))
            case .sleepy:
                if sleepBatteryIsLow { tags.append(.init("battery.25percent", String(localized: "체력이 방전될 위기"))) }
                tags.append(.init("powersleep", String(localized: "졸려요…")))
            case .asleep: tags.append(.init("moon.zzz.fill", String(localized: "쿨쿨")))
            case .warm: tags.append(.init("thermometer.sun.fill", weather == .hot ? String(localized: "밖이 너무 더워요!") : String(localized: "집사님, Mac이 너무 뜨거워요!")))
            case .held: tags.append(.init("hand.raised.fingers.spread", String(localized: "집사에게 끌려가는 중")))
            case .rainy: tags.append(.init("cloud.rain.fill", String(localized: "밖에 비가 오고 있어요")))
            case .snowy: tags.append(.init("snowflake", String(localized: "밖에 눈이 오고 있어요")))
            case .cold: tags.append(.init("thermometer.snowflake", String(localized: "밖이 너무 추워요!")))
            case .idle: break
            }
        }
        if fullnessPercent <= Self.needPercent { tags.append(.init("fork.knife", String(localized: "집사님, 너무 배고파요"))) }
        if hydrationPercent <= Self.needPercent { tags.append(.init("drop", String(localized: "집사님, 너무 목말라요"))) }
        if tags.isEmpty {
            let petted = pettedAt.map { Date().timeIntervalSince($0) < 600 } == true
            tags.append(petted ? .init("heart.fill", String(localized: "히히! 집사님이 저를 사랑하나 봐요!")) : .init("leaf", String(localized: "오늘은 무슨 일이 생길까요?")))
        }
        // 여러 개가 겹쳐도 맨 앞 하나만 보인다(사용자 결정, 2026-11-27: 너무 많이 뜬다). 순서가 곧 우선순위다.
        return Array(tags.prefix(1))
    }

    // 종이 드러나는 한 줄. 한국어는 이름과 종 이름의 받침에 맞춰 조사를 고른다(구름은, 턱수염도마뱀이었어요).
    static func revealLine(name: String, species: String) -> String {
        switch AppLanguage.running {
        case .ja: return "\(name)は\(species)でした！"
        case .zhHans: return "原来\(name)是\(species)！"
        case .ko: break
        default: return "Meet \(name), the \(species)!"
        }
        func hasBatchim(_ word: String) -> Bool {
            guard let last = word.unicodeScalars.last?.value, (0xAC00...0xD7A3).contains(last) else { return false }
            return (last - 0xAC00) % 28 != 0
        }
        return "\(name)\(hasBatchim(name) ? "은" : "는") \(species)\(hasBatchim(species) ? "이었어요" : "였어요")!"
    }

    static func hasBatchim(_ word: String) -> Bool {
        guard let last = word.unicodeScalars.last?.value, (0xAC00...0xD7A3).contains(last) else { return false }
        return (last - 0xAC00) % 28 != 0
    }

    // 평소 문구는 10분마다 바뀐다. 시간대에 맞는 문구가 섞인다(햇볕은 낮에만, 밤에는 밤 문구).
    static func idleLine(at date: Date) -> String {
        var lines = [
            String(localized: "화면 구경하고 있어요"),
            String(localized: "꼬리를 살랑살랑 흔들고 있어요"),
            String(localized: "여기서 같이 있을게요")
        ]
        let hour = Calendar.current.component(.hour, from: date)
        if (6..<11).contains(hour) { lines.append(String(localized: "좋은 아침이에요!")) }
        if (10..<17).contains(hour) { lines.append(String(localized: "햇볕이 따뜻해서 좋아요")) }
        if (18..<23).contains(hour) { lines.append(String(localized: "오늘도 수고 많았어요")) }
        if hour >= 23 || hour < 6 { lines.append(String(localized: "밤이 조용해서 좋아요")) }
        return lines[Int(date.timeIntervalSince1970 / 600) % lines.count]
    }

    // 메뉴 막대 아이콘(MenuBarIcon.swift). 늘 알이다. 부화를 기다릴 때는 금이 가고, 숨긴 동안은 빈 알껍데기, 자는 동안은 z가 뜬다.
    var menuBarIcon: MenuBarIcon {
        guard current != nil else { return .egg }
        if !isVisible { return .away }
        if isEggWaiting { return .eggReady }
        return mood == .asleep ? .asleep : .egg
    }
    // 메뉴 막대 알의 느낌표(EOLLA-251). 관리 창 첫 화면의 분수 위에 놓인 새 알과 같은 조건이라, 알을 받거나 알이 지나가면 함께 사라진다.
    var menuBarNewEgg: Bool { doorEgg != nil && hasRoom }
    // 인사하거나 먹이를 먹을 때마다 늘어난다. 메뉴 막대 알이 이 값을 보고 폴짝 한 번 뛴다. 화면에 그리는 값이 아니라 @Published가 아니다.
    private(set) var menuBarHops = 0
    var name: String { current?.name ?? "" }
    // 실제 만난 시각부터 지난 시간을 짧은 단위로 표시한다.
    // 내 펫 카드처럼 좁은 곳에 쓰는 짧은 함께한 시간. 가장 큰 단위 하나만 적는다(사용자 의견, 2026-11-17: 영어 "Together for 5 days and 6 hours"가 너무 길다).
    static func togetherShortLabel(since adopted: Date, now: Date) -> String {
        let minutes = max(0, Int(now.timeIntervalSince(adopted) / 60))
        if minutes < 1 { return String(localized: "함께한 지 1분 미만") }
        if minutes < 60 { return String(localized: "함께한 지 \(minutes)분") }
        if minutes < 24 * 60 { return String(localized: "함께한 지 \(minutes / 60)시간") }
        return String(localized: "함께한 지 \(minutes / 1440)일")
    }

    static func togetherLabel(since adopted: Date, now: Date) -> String {
        let minutes = max(0, Int(now.timeIntervalSince(adopted) / 60))
        if minutes < 1 { return String(localized: "함께한 지 1분 미만") }
        if minutes < 60 { return String(localized: "함께한 지 \(minutes)분") }
        let hours = minutes / 60
        if hours < 24 {
            let remainder = minutes % 60
            return remainder == 0 ? String(localized: "함께한 지 \(hours)시간")
                : String(localized: "함께한 지 \(hours)시간 \(remainder)분")
        }
        let days = hours / 24
        let remainder = hours % 24
        return remainder == 0 ? String(localized: "함께한 지 \(days)일")
            : String(localized: "함께한 지 \(days)일 \(remainder)시간")
    }
    @Published private(set) var cloudSyncFailed = false
    @Published private(set) var cloudStatus: LocalizedStringKey = "자동으로 동기화합니다"

    func syncCloudNow() {
        guard cloudSync, canPersist else { return }
        guard let cloud else {
            cloudSyncFailed = true
            cloudStatus = "동기화를 요청하지 못했습니다"
            return
        }
        guard FileManager.default.ubiquityIdentityToken != nil else {
            cloudSyncFailed = true
            cloudStatus = "시스템 설정에서 iCloud 계정을 확인해 주세요"
            return
        }
        mergeCloud(preferCloud: false)
        save()
        cloudSyncFailed = !cloud.synchronize()
        if cloudBlocked { return }
        cloudStatus = cloudSyncFailed ? "동기화를 요청하지 못했습니다" : cloudReady ? "동기화를 요청함" : "iCloud에서 기록을 받는 중입니다"
    }
    var snackReminderHours: Int { [2, 4, 6, 8].contains(habitat.preferences.snackReminderHours ?? 4) ? habitat.preferences.snackReminderHours ?? 4 : 4 }
    var waterReminderHours: Int { [1, 2, 4, 6].contains(habitat.preferences.waterReminderHours ?? 2) ? habitat.preferences.waterReminderHours ?? 2 : 2 }
    var careState: PetCareState {
        var care = current?.care ?? PetCareState()
        care.advance(pendingCare)
        return care
    }
    var hungerPercent: Int { careState.hunger.percent(interval: Double(snackReminderHours) * 3600) }
    var thirstPercent: Int { careState.thirst.percent(interval: Double(waterReminderHours) * 3600) }

    var fullnessPercent: Int { 100 - hungerPercent }
    var hydrationPercent: Int { 100 - thirstPercent }

    // 한 번 줄 때 게이지가 차는 양. 한 번에 가득 차지 않고 간식은 세 번(배부름 한도와 같다), 물은 두 번이면 가득 찬다.
    static let snackFill = 0.35
    static let drinkFill = 0.5
    // 게이지가 이 값 이하로 떨어지면 배고프거나 목마른 티를 낸다(상태 한 줄, 바탕화면의 생각 풍선).
    static let needPercent = 20
    // 배고프거나 목마를 때 펫이 하는 말. 상태 한 줄과 바탕화면 펫의 VoiceOver 값에 쓴다. 알은 nil이다.
    var needLine: String? {
        guard let pet = current, pet.stage != .egg else { return nil }
        let hungry = fullnessPercent <= Self.needPercent, thirsty = hydrationPercent <= Self.needPercent
        if hungry, thirsty { return String(localized: "배도 고프고 목도 말라요") }
        if hungry { return String(localized: "배고파요, 간식 주세요") }
        if thirsty { return String(localized: "목말라요, 물 주세요") }
        return nil
    }
    // 지금 떠올리는 음식 id. 배고프면 종족 메뉴의 첫 간식, 목마르면 첫 음료이고 간식이 먼저다.
    // 좋아하는 음식은 알려 주지 않으므로 늘 메뉴의 첫 음식을 쓴다. 알과 펫이 없을 때는 비어 있다.
    @Published private(set) var craving: [String] = []
    private func refreshCraving() {
        var next: [String] = []
        if fullnessPercent <= Self.needPercent, let snack = foods(.snack).first { next.append(snack.id) }
        if hydrationPercent <= Self.needPercent, let drink = foods(.drink).first { next.append(drink.id) }
        if next != craving { craving = next }
    }

    // 기본으로 켜 둔 바깥 기능을 시작한다: 날씨, 돌봄 알림. 권한을 아직 답하지 않았으면 이때 묻는다.
    private func startOutside() {
        guard live else { return }
        if habitat.preferences.weather != false { startWeather() }
        if habitat.preferences.careReminders != false {
            Task { await PetCareNotifications.shared.authorizeIfNeeded() }
        }
    }

    func setCareReminders(_ enabled: Bool) {
        if !enabled { PetCareNotifications.shared.cancel() }
        updatePreferences { $0.careReminders = enabled }
    }

    // 숨긴 펫은 먹일 수 없으므로(canFeed) 간식과 물을 달라고 알리지 않는다(EOLLA-329). 전에는 숨겨 둔 동안에도 알림이 왔다.
    // 게이지는 숨긴 동안에도 그대로 줄고(성장과 같다), 다시 보이면 평소 규칙대로 알린다.
    private func checkCareReminder(_ now: TimeInterval) {
        guard habitat.preferences.careReminders != false, petShown, !sleeping, !sessionLocked, lockedAt == nil,
              meal == nil, let pet = current, pet.stage != .egg,
              careRequest == nil, now - lastCareAttempt >= 60 else { return }
        let care = careState
        let hunger = care.hunger.isDue(interval: Double(snackReminderHours) * 3600)
        let thirst = care.thirst.isDue(interval: Double(waterReminderHours) * 3600)
        guard hunger || thirst else { return }
        lastCareAttempt = now
        careRequest = Task { [weak self] in
            let sent = await PetCareNotifications.shared.send(name: pet.name ?? String(localized: "Eolla"), hunger: hunger, thirst: thirst)
            guard let self else { return }
            if sent { self.track("care_reminder_sent", ["hunger": hunger, "thirst": thirst]) }
            defer { self.careRequest = nil }
            guard sent, self.current?.id == pet.id, self.habitat.preferences.careReminders != false else { return }
            self.flushGrowth()
            var updated = self.habitat.current?.care ?? PetCareState()
            if hunger, updated.hunger.lastCareAt == care.hunger.lastCareAt { updated.hunger.remindedAt = updated.hunger.elapsed }
            if thirst, updated.thirst.lastCareAt == care.thirst.lastCareAt { updated.thirst.remindedAt = updated.thirst.elapsed }
            self.habitat.current?.care = updated
            self.save(toCloud: false)
        }
    }

    var cloudSync: Bool { habitat.preferences.cloudSync == true }
    var isVisible: Bool { habitat.preferences.visible }
    // 바탕화면 펫이 실제로 떠 있는지. 튜토리얼 동안은 숨겨 둔다(visible 설정은 그대로다).
    var desktopShown: Bool { isVisible && guide == nil }
    // 펫이 어딘가에 보이는지. 튜토리얼 동안은 관리 창 카드에 보이므로 숨겨 둔 펫도 먹이고 쓰다듬을 수 있다.
    var petShown: Bool { isVisible || guide != nil }
    var reducedMotion: Bool { habitat.preferences.reducedMotion || Self.systemReducesMotion }
    // 시스템 설정의 동작 줄이기. 바탕화면 펫이 매 프레임 묻기 때문에 값을 기억해 두고, 시스템 설정이 바뀔 때만 다시 읽는다.
    // 전에는 바꿔도 다른 변화가 생길 때까지 펫이 알아채지 못했다. 이제 바뀌는 즉시 화면을 다시 맞춘다.
    private(set) static var systemReducesMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

    // 사지 않았는데 나온 유료 품종이면 true. 아니면 nil로 두어 저장 데이터를 늘리지 않는다.
    static func isLucky(_ species: String, bought: Bool) -> Bool? {
        !bought && PetContent.species(species)?.paid == true ? true : nil
    }

    // 아직 만나지 못한 종을 먼저 뽑는다. 지금 친구가 어른이라면 곧 보관될 것이므로 만난 종으로 센다.
    // allowPaid가 false면 유료 품종(3%)을 빼고 뽑는다. 첫 알은 무료 품종으로 시작한다.
    func drawSpecies(allowPaid: Bool = true) -> String {
        // 종족 데이터는 앱 번들에 늘 들어 있다. 번들이 깨진 경우에만 첫 도마뱀 종으로 버틴다.
        PetContent.drawSpecies(excluding: metSpecies, allowPaid: allowPaid) ?? "gecko"
    }

    // 뽑기에서 만난 종으로 치는 것. 새 알 확률 화면도 같은 값으로 지금 확률을 보여 준다.
    var metSpecies: Set<String> {
        var met = Set(habitat.collection.map(\.species))
        if let pet = current { met.insert(pet.species) }
        for pet in resting { met.insert(pet.species) }
        if let egg = doorEgg { met.insert(egg.species) }
        return met
    }

    // 온보딩은 미리 뽑은 종과 사용자가 지은 이름을 넘긴다. 비우면 무작위로 정한다.
    // 색은 종처럼 분양 순간에 무작위로 정해지고, 그 뒤에는 바꿀 수 없다(피드백 11번). 온보딩은 미리 뽑은 색을 넘긴다.
    // 첫 알을 받기 전에 iCloud의 기존 기록이 내려오기를 기다리는 중인지(EOLLA-282). 새 Mac에서 첫 내려받기보다 먼저 알을 받으면
    // 그 알이 다른 Mac에서 키우던 친구의 자리를 차지했다.
    var awaitingFirstCloudRecord: Bool {
        cloudSync && current == nil && (cloudBlocked || !(cloudSeenRemote || receivedInitialSync))
    }

    // 빈 iCloud 계정은 첫 내려받기 알림을 보내지 않는다. 온보딩에서 기다리다 "새 알 받기"를 고르면 빈 기록으로 보고 받는다.
    // 아직 내려받지 않은 기록이 있었다면 iCloud가 이 Mac의 첫 올리기를 버리고 첫 내려받기 알림과 함께 기록을 내려 주며,
    // 그때 iCloud 쪽을 따라 합치므로 기존 친구는 나온 자리에 남고 새 알은 우리 집으로 간다.
    // 더 새로운 버전의 기록이 있으면(cloudBlocked) 건너뛰지 않는다.
    func skipFirstCloudWait() {
        guard cloudSync, !cloudBlocked else { return }
        receivedInitialSync = true
        objectWillChange.send()
    }

    func adopt(species: String? = nil, color: String? = nil, name: String? = nil, firstOnly: Bool = false) {
        flushGrowth()
        guard canPersist else { return }
        // 유료 품종은 산 경우에만 고를 수 있다. 사지 않은 유료 품종을 넘기면 무작위 무료 종으로 받는다.
        let paid = species.flatMap { id -> String? in
            guard let item = PetContent.species(id) else { return nil }
            return !item.paid || BreedShop.shared.owns(id) ? id : nil
        }
        // 무작위 새 알은 처음이거나 지금 친구가 어른일 때만 받는다(키우는 중에는 문 앞에 찾아온 알로 늘어난다).
        // 산 유료 품종은 자리만 있으면 언제든 받는다.
        let isPaidChoice = paid.flatMap { PetContent.species($0)?.paid } == true
        // 다른 Mac에서 받은 펫이 이미 이 Mac에 내려와 있을 수 있으니, 자리를 세기 전에 최신 기록과 합친다.
        mergeCloud(preferCloud: false)
        guard !awaitingFirstCloudRecord, !firstOnly || current == nil else { return }
        // 어른인 친구는 도감으로 가므로 자리를 차지하지 않는다(hasRoom이 이미 센다).
        guard current == nil || ((current?.isGrown == true || isPaidChoice) && hasRoom) else { return }
        // 어른이 된 친구가 새 알을 받을 때 문 앞에 알이 있으면 그 알을 데려온다.
        let first = current == nil && habitat.collection.isEmpty && resting.isEmpty
        if paid == nil, species == nil, var egg = doorEgg {
            habitat.doorEgg = nil
            // 문 앞 알은 찾아온 때가 아니라 받은 때를 데려온 때로 적는다. 오래 기다린 알이 받자마자 "함께한 지 3일"이 되던 문제(2026-11-18).
            egg.adoptedAt = Date()
            bringOut(egg)
            track("pet_adopted", petParameters(egg).merging(["source": "door_egg", "paid": false, "first_pet": first]) { $1 })
            return
        }
        let chosen = paid ?? drawSpecies()
        var pet = PetRecord(species: chosen, color: color.map { PetContent.resolveColor(species: chosen, $0) } ?? PetContent.randomColor(species: chosen), name: name.map { String($0.prefix(Self.nameLimit)) } ?? Self.randomNames.randomElement(), family: PetContent.family(of: chosen)?.id ?? PetContent.defaultFamily)
        pet.lucky = Self.isLucky(chosen, bought: isPaidChoice)
        bringOut(pet)
        // 온보딩만 이름을 넘긴다.
        let source = isPaidChoice ? "shop" : name != nil || first ? "onboarding" : "new_egg"
        track("pet_adopted", petParameters(pet).merging(["source": source, "paid": isPaidChoice, "first_pet": first, "cloud_sync": cloudSync]) { $1 })
    }

    // 나온 친구가 바뀔 때 부른다(데리고 나오기, 재설정하기, iCloud 합치기).
    private func clearPetInteraction() {
        // 앞 친구의 순간 상태(깨는 연출, 먹던 것, 배부름, 쓰다듬은 기분, 디버그 되돌리기)는 새 친구에게 넘기지 않는다.
        // 깨던 알은 깨지 않은 채 우리 집에서 기다리고, 다시 데려오면 눌러 깨운다.
        hatching = false
        hatchToken += 1
        meal = nil
        recentSnacks.removeAll()
        lastMeal = nil
        pettedAt = nil
        restingRub = false
        idleBeforeRub = 0
        lastMoodIdle = 0
        rubLastX = nil
        rubTurns.removeAll()
        lastRubAt = 0
        petting = false
        debugBackup = nil
        greeting = false
        reactionUntil = .distantPast
        mood = .idle
        PetCareNotifications.shared.cancel()
    }

    // 친구 하나를 바탕화면에 데리고 나온다. 지금 친구는 아직 자라는 중이면 우리 집에서 쉬고, 어른이면 도감에 남는다.
    private func bringOut(_ pet: PetRecord) {
        flushGrowth()
        clearPetInteraction()
        if var old = current {
            // 이름을 다 지운 채 바꾸면 빈 이름으로 남지 않게 무작위 이름을 준다.
            if (old.name ?? "").trimmingCharacters(in: .whitespaces).isEmpty { old.name = Self.randomNames.randomElement() }
            // 다 자란 순간(30분)이 끝나기 전에 도감으로 가면, 나중에 다시 데리고 나왔을 때 "저도 이제 어른이 되었어요!"가 또 나오지 않게 그 순간을 마친 것으로 둔다.
            if old.isGrown { old.activeSeconds = max(old.activeSeconds, PetStage.grown.start + Self.growthMomentSeconds) }
            if old.isGrown { habitat.collection.append(old) } else { habitat.resting = resting + [old] }
        }
        habitat.resting = resting.filter { $0.id != pet.id }
        // 다 자란 펫을 데리고 나오면 도감 기록(collection)에서 빼 두고, 다른 펫으로 바꿀 때 다시 돌아간다.
        habitat.collection.removeAll { $0.id == pet.id }
        var pet = pet
        pet.lastOutAt = Date()
        habitat.current = pet
        // 산 품종을 받아 자리가 꽉 차면 기다리던 문 앞 알은 지나간다(EOLLA-45).
        if raisingCount >= Self.raisingLimit, let egg = habitat.doorEgg {
            habitat.doorEgg = nil
            markRemoved([egg.id])
        }
        habitat.preferences.visible = true
        habitat.updatedAt = Date()
        save()
        desktop?.sync()
        startOutside()
    }

    // 문 앞 알을 데려온다(자리가 있을 때). 알이 바탕화면에 나오고 지금 친구는 우리 집에서 쉰다.
    func takeDoorEgg() {
        mergeCloud(preferCloud: false)
        guard canPersist, var egg = doorEgg, hasRoom else { return }
        habitat.doorEgg = nil
        egg.adoptedAt = Date()
        let previous = current
        bringOut(egg)
        track("door_egg_taken", petParameters(egg).merging(["previous_stage": previous?.stage.rawValue ?? "none", "raising": raisingCount]) { $1 })
    }

    // 쉬는 펫이나 다 자란 펫과 바꿔 데리고 나온다. source는 어디서 바꿨는지다(menu, my_pets, chest, village).
    func bringOut(id: UUID, source: String) {
        guard canBringOut(id), let pet = resting.first(where: { $0.id == id }) ?? grownPets.first(where: { $0.id == id }) else { return }
        let previous = current
        bringOut(pet)
        track("pet_switched", petParameters(pet).merging(["previous_stage": previous?.stage.rawValue ?? "none", "raising": raisingCount, "grown": pet.isGrown, "source": source]) { $1 })
    }

    func bringOutResting(_ id: UUID) { bringOut(id: id, source: "menu") }

    // 지금 나와 있는 펫이 그릴 아이템과 크기(PetSceneView.outfits). 맞지 않거나 기한이 지난 것은 뺀다.
    var sceneOutfits: [PetWornOutfit] {
        guard let pet = current else { return [] }
        return pet.wornOutfits(owned: ownedOutfits).map { PetWornOutfit(item: $0.id, size: $0.size) }
    }
    var ownedOutfits: [PetOwnedOutfit] { habitat.outfits ?? [] }
    var ownedConsumables: [PetOwnedConsumable] { habitat.consumables ?? [] }

    func outfitRecord(_ id: String) -> PetOwnedOutfit? { ownedOutfits.first { $0.id == id } }

    // 선물 받는 번호. 없으면 만들어 저장한다. 서버에 선물을 묻거나 받을 때만 쓴다.
    func ensureGiftID() -> String? {
        if let id = habitat.giftID { return id }
        guard canEditItems else { return nil }
        let id = UUID().uuidString.lowercased()
        habitat.giftID = id
        habitat.updatedAt = Date()
        save()
        // 번호를 만들자마자 푸시를 등록한다(EOLLA-330). 번호를 관리자에게 알려 주면 곧 선물이 오기 때문이다.
        Task { await PetPush.shared.sync() }
        return id
    }

    // 선물을 물어볼 번호 전부. 두 Mac이 따로 만든 번호가 합쳐졌으면 둘 다다(SavedItems.merged).
    var giftIDs: [String] {
        let all = (habitat.giftIDs ?? []) + [habitat.giftID].compactMap { $0 }
        return Array(Set(all)).sorted { $0 == habitat.giftID ? true : $1 == habitat.giftID ? false : $0 < $1 }
    }

    // 이 받은 기록(선물, 코드, 이벤트 보상의 id)을 이미 가졌거나 가졌다가 지웠는지.
    func hasGrant(_ id: String) -> Bool {
        (habitat.removedItems ?? []).contains(id) || ownedOutfits.contains(where: { $0.id == id }) || ownedConsumables.contains(where: { $0.id == id })
    }

    // 받은 아이템을 보관함에 넣는다. 같은 기록(id)은 두 번 넣지 않고, 지운 기록도 다시 넣지 않는다.
    // 치장은 같은 아이템이어도 기록이 하나 더 생긴다. 소모 아이템은 묶음 하나가 생겨 남은 수가 count만큼 는다.
    // 이 Mac에 저장까지 끝나야 true다. 이미 가진 기록과 지운 기록도 true다(서버의 받기는 같은 사람이 다시 해도 같은 기록을 준다).
    // false면 선물함이 선물을 지우지 않고 다시 받게 한다(PetGiftInbox.claim).
    @discardableResult
    func receive(_ grant: PetGrant) -> Bool {
        guard canEditItems else { return false }
        if hasGrant(grant.id) { return true }
        switch grant.kind {
        case .outfit:
            habitat.outfits = ownedOutfits + [PetOwnedOutfit(id: grant.id, item: grant.item, receivedAt: grant.receivedAt, expiresAt: grant.expiresAt, name: grant.name, description: grant.description, source: grant.source, message: grant.message)]
        case .consumable:
            // 번들에 없는 아이템(관리자가 만든 커스텀 보물상자)은 서버가 같이 보낸 정의를 기록에 함께 둔다. 오프라인과 다른 Mac에서도 열 수 있다.
            let definition = PetOutfits.consumable(grant.item) == nil && grant.definition?.id == grant.item ? grant.definition : nil
            habitat.consumables = ownedConsumables + [PetOwnedConsumable(id: grant.id, item: grant.item, count: grant.count, receivedAt: grant.receivedAt,
                                                                       expiresAt: grant.expiresAt, name: grant.name, description: grant.description, source: grant.source, message: grant.message, definition: definition)]
            // 다 써서 숨겨 둔 소모 아이템을 새로 받으면 다시 보인다.
            if isHidden(grant.id) { setHidden(grant.id, false, track: false) }
        }
        habitat.updatedAt = Date()
        save()
        guard lastPersistedHabitat == habitat else {
            itemsMessage = String(localized: "받은 아이템을 저장하지 못했어요. 다시 받기를 누르면 이어서 받아요.")
            return false
        }
        track("item_received", ["item": grant.item, "kind": grant.kind.rawValue, "count": grant.count, "source": grant.source,
                                "days": grant.expiresAt.map { Int(($0.timeIntervalSince(grant.receivedAt) / 86400).rounded()) } ?? -1])
        return true
    }

    // 소모 아이템 정의. 번들(items.json)을 먼저 보고, 없으면 받은 기록에 실려 온 정의(커스텀 보물상자)를 쓴다.
    // 같은 id로 정의가 여럿 오면 가장 나중에 받은 것을 따른다. 여는 화면의 확률과 실제 뽑기가 모두 이 정의를 쓴다.
    func consumableDefinition(_ item: String) -> PetConsumable? {
        if let bundled = PetOutfits.consumable(item) { return bundled }
        return ownedConsumables.filter { $0.item == item }.compactMap(\.definition).last { $0.id == item && $0.supported }
    }

    func definition(for record: PetOwnedConsumable) -> PetConsumable? {
        PetOutfits.consumable(record.item) ?? record.definition.flatMap { $0.id == record.item && $0.supported ? $0 : nil }
    }

    // 카드로 보일 수 있는 소모 아이템 정의 전부. 번들 순서, 그다음 커스텀 아이템을 받은 순서로 둔다.
    var consumableDefinitions: [PetConsumable] {
        var list = PetOutfits.consumables
        for record in ownedConsumables where !list.contains(where: { $0.id == record.item }) {
            if let definition = consumableDefinition(record.item) { list.append(definition) }
        }
        return list
    }

    // 확률 화면(PetOddsView)에 보일 보물상자: 번들 상자와 가진 커스텀 상자.
    var knownChests: [PetConsumable] { consumableDefinitions.filter(\.isChest) }

    // 소모 아이템의 남은 수. 기한이 지난 묶음과 지운 묶음은 세지 않는다.
    func consumableCount(_ item: String, at date: Date = Date()) -> Int {
        ownedConsumables.filter { $0.item == item && $0.isValid(at: date) }.reduce(0) { $0 + remaining(in: $1) }
    }

    // 되돌린 쓴 기록(refundedUses)은 세지 않는다. 묶음마다 쓴 수를 한 번 세어 두고 기록이 바뀔 때만 다시 센다.
    func remaining(in grant: PetOwnedConsumable) -> Int {
        max(0, grant.count - useCounts[grant.id, default: 0])
    }

    private var useCountsKey: ([PetConsumableUse]?, [String]?) = (nil, nil)
    private var useCountsCache: [String: Int] = [:]
    private var useCounts: [String: Int] {
        let uses = habitat.consumableUses, refunded = habitat.refundedUses
        if useCountsKey.0 == uses, useCountsKey.1 == refunded { return useCountsCache }
        let skip = Set(refunded ?? [])
        var counts: [String: Int] = [:]
        for use in uses ?? [] where !skip.contains(use.id) { counts[use.grant, default: 0] += 1 }
        useCountsKey = (uses, refunded)
        useCountsCache = counts
        return counts
    }

    // 소모 아이템을 하나 쓴다. 먼저 끝나는 묶음, 그다음 먼저 받은 묶음에서 쓴다. 쓰면 true다.
    // 슈퍼푸드(fill-needs): 배고픔과 목마름을 모두 가득 채우고 먹는 모습을 보인다(사용자 결정, 2026-12-05). 배부름(10분에 3번) 제한은 받지 않는다. 먹이를 줄 수 없을 때(canFeed)는 쓰지 않는다.
    // 효과마다 쓸 수 있는 조건을 먼저 보고, 맞을 때만 하나를 뺀다(useBlock). 이 버전이 모르는 효과와 보물상자는 여기서 쓰지 않는다.
    @discardableResult
    func useConsumable(_ item: String, grantID: String? = nil, source: String = "items") -> Bool {
        let now = Date()
        guard canEditItems, useBlock(item, grantID: grantID) == nil, let pet = current,
              let grant = consumableSource(item, grantID: grantID, at: now), let consumable = definition(for: grant) else { return false }
        switch consumable.kind {
        case .fillNeeds:
            habitat.consumableUses = (habitat.consumableUses ?? []) + [PetConsumableUse(id: UUID().uuidString.lowercased(), grant: grant.id, at: now)]
            flushGrowth()
            var care = habitat.current?.care ?? PetCareState()
            care.hunger.satisfy(1, interval: Double(snackReminderHours) * 3600)
            care.thirst.satisfy(1, interval: Double(waterReminderHours) * 3600)
            habitat.current?.care = care
            refreshCraving()
            PetCareNotifications.shared.cancel()
            // 종족이 먹는 음식과 상관없이 카드 그림과 같은 모델을 먹는다. 전에는 모델 이름(food-fruit)을 음식 id(fruit) 목록에서 찾다가 못 찾아
            // 모든 종족이 자기 첫 간식(거북은 해파리)을 먹었다(EOLLA-349).
            if let model = consumable.model, FoodModel.all.contains(where: { $0.id == model }) {
                serveMeal(food: item, model: model)
            } else {
                serveMeal(food: foods(.snack).first?.id ?? "fruit")
            }
        case .openChest, nil:
            return false
        }
        habitat.updatedAt = now
        save()
        track("item_used", petParameters(pet).merging(["item": item, "left": consumableCount(item), "source": source]) { $1 })
        return true
    }

    // 펫 우클릭 메뉴의 "아이템"에 보일 음식 아이템(먹이는 효과). 알이면 비운다.
    // 기한 안이고 남은 수가 있고 숨기지 않은 묶음만 센다. 같은 아이템과 같은 이름이면 한 줄로 합쳐 개수를 더하고,
    // 누르면 그 줄에서 먼저 끝나는 묶음부터 쓴다(consumableSource와 같은 순서). 먹이를 줄 수 없을 때는 줄을 흐리게 둔다.
    var menuFoods: [PetMenuFood] {
        guard let pet = current, pet.stage != .egg else { return [] }
        let now = Date()
        var rows: [PetMenuFood] = []
        let grants = ownedConsumables.filter { $0.isValid(at: now) && remaining(in: $0) > 0 && !isHidden($0.id) }
            .sorted { ($0.expiresAt ?? .distantFuture, $0.receivedAt, $0.id) < ($1.expiresAt ?? .distantFuture, $1.receivedAt, $1.id) }
        for grant in grants {
            guard let item = definition(for: grant), item.kind?.feeds == true else { continue }
            let name = PetContent.localized(grant.name ?? item.name)
            if let index = rows.firstIndex(where: { $0.item == item.id && $0.name == name }) {
                rows[index].count += remaining(in: grant)
            } else {
                rows.append(PetMenuFood(item: item.id, grantID: grant.id, name: name, count: remaining(in: grant), usable: useBlock(item.id, grantID: grant.id) == nil))
            }
        }
        return rows
    }

    // 우클릭 메뉴에서 음식 아이템 하나를 먹인다. 아이템 화면과 같이 VoiceOver에 알린다.
    func useMenuFood(_ food: PetMenuFood) {
        guard useConsumable(food.item, grantID: food.grantID, source: "menu") else { return }
        AccessibilityNotification.Announcement(String(localized: "\(food.name) 하나를 먹였어요")).post()
    }

    // 남은 수는 있는데 기한이 지난 묶음만 있는지. 못 쓰는 까닭을 "없음"이 아니라 "기한이 지남"으로 알린다.
    private func hasExpired(_ item: String, grantID: String?) -> Bool {
        let now = Date()
        return ownedConsumables.contains { $0.item == item && (grantID == nil || $0.id == grantID) && !$0.isValid(at: now) && remaining(in: $0) > 0 }
    }

    // 소모 아이템을 하나 쓸 묶음. 먼저 끝나는 묶음, 그다음 먼저 받은 묶음이다.
    private func consumableSource(_ item: String, grantID: String?, at now: Date) -> PetOwnedConsumable? {
        ownedConsumables.filter { $0.item == item && (grantID == nil || $0.id == grantID) && $0.isValid(at: now) && remaining(in: $0) > 0 }
            .min { ($0.expiresAt ?? .distantFuture, $0.receivedAt, $0.id) < ($1.expiresAt ?? .distantFuture, $1.receivedAt, $1.id) }
    }

    // 소모 아이템(보물상자 말고)을 지금 쓸 수 없는 까닭. nil이면 쓸 수 있다. 아이템 화면이 버튼과 안내를 이것으로 정한다.
    // 새 효과를 더하면 여기에 그 효과의 조건을 더한다.
    func useBlock(_ item: String, grantID: String? = nil) -> PetUseBlock? {
        guard let source = consumableSource(item, grantID: grantID, at: Date()) else { return hasExpired(item, grantID: grantID) ? .expired : .empty }
        guard let consumable = definition(for: source), let kind = consumable.kind else { return .updateRequired }
        switch kind {
        case .fillNeeds:
            guard let pet = current else { return .noPet }
            if pet.stage == .egg { return .egg }
            if !canFeed { return .cannotFeed }
            return nil
        case .openChest:
            return .chest
        }
    }

    // 보물상자를 열 수 없는 까닭(EOLLA-295). nil이면 열 수 있다.
    // 자라는 펫(아직 어른이 아닌 펫)이 이미 셋이면 열 수 없다. 알이 자리 셋을 넘지 않게 하는 규칙(docs/feature-friends.md)과 같다.
    func chestBlock(_ item: String, grantID: String? = nil) -> PetChestBlock? {
        guard let source = consumableSource(item, grantID: grantID, at: Date()) else { return hasExpired(item, grantID: grantID) ? .expired : .empty }
        guard let definition = definition(for: source), definition.isChest else { return .updateRequired }
        guard definition.chest?.canOpen == true else { return .updateRequired }
        if cloudLoading || awaitingFirstCloudRecord { return .cloudLoading }
        if raisingCount >= Self.raisingLimit { return .full }
        return nil
    }

    // 보물상자 하나를 열어 알 하나를 받는다. 알은 성장 중 자리(우리 집)에 들어가고, 나온 펫이 없으면 바로 바탕화면에 나온다.
    // 쓴 기록과 알을 한 번에 저장하므로 여는 연출 도중 앱을 꺼도 알은 남는다. 뽑기는 화면에 보인 확률(PetChest.outcomes)대로다.
    func openChest(_ item: String, grantID: String? = nil) -> Result<PetRecord, PetChestBlock> {
        flushGrowth()
        guard canEditItems else { return .failure(itemsLocked ? .updateRequired : .empty) }
        // 다른 Mac에서 받은 펫이 이미 내려와 있을 수 있으니 자리를 세기 전에 최신 기록과 합친다(adopt와 같다).
        mergeCloud(preferCloud: false)
        if let block = chestBlock(item, grantID: grantID) {
            trackChestBlocked(item, block)
            return .failure(block)
        }
        let now = Date()
        guard let source = consumableSource(item, grantID: grantID, at: now), let chest = definition(for: source)?.chest, let draw = chest.draw() else { return .failure(.updateRequired) }
        let pet = Self.chestPet(draw, id: UUID(), at: now)
        // 쓴 기록에 받은 알의 id와 뽑은 결과를 같이 둔다. 펫 기록과 아이템 기록은 다른 키라 한쪽만 남을 수 있는데,
        // 알이 사라졌으면 이 기록으로 같은 알을 되살리고 자리가 없으면 상자를 돌려준다(reconcileChestEggs).
        habitat.consumableUses = (habitat.consumableUses ?? []) + [PetConsumableUse(id: UUID().uuidString.lowercased(), grant: source.id, at: now, pet: pet.id, result: draw)]
        if current == nil {
            bringOut(pet)
        } else {
            habitat.resting = resting + [pet]
            // 자리가 꽉 차면 기다리던 문 앞 알은 지나간다(EOLLA-45, bringOut과 같다).
            if raisingCount >= Self.raisingLimit, let egg = habitat.doorEgg {
                habitat.doorEgg = nil
                markRemoved([egg.id])
            }
            habitat.updatedAt = now
            save()
        }
        track("chest_opened", ["item": item, "species": draw.species, "family": draw.family, "color": draw.color, "golden": draw.golden,
                               "custom": PetOutfits.consumable(item) == nil, "left": consumableCount(item), "raising": raisingCount])
        return .success(pet)
    }

    // 보물상자를 열지 못한 까닭을 남긴다. 카드에서 막힌 때(아이템 화면)와 여는 화면에서 막힌 때 모두 부른다.
    func trackChestBlocked(_ item: String, _ block: PetChestBlock) {
        track("chest_blocked", ["item": item, "reason": block.rawValue, "raising": raisingCount])
    }

    // 보물상자에서 나온 알. 상점에서 산 품종이 아니므로 알에 금빛 별을 붙이지 않는다(무료 알에서 나온 특별 품종과 같다).
    private static func chestPet(_ draw: PetChestDraw, id: UUID, at date: Date) -> PetRecord {
        var pet = PetRecord(species: draw.species, color: draw.color, name: randomNames.randomElement(), family: draw.family)
        pet.id = id
        pet.adoptedAt = date
        pet.isRare = draw.golden
        pet.lucky = isLucky(draw.species, bought: false)
        return pet
    }

    // 보물상자를 쓴 기록과 알을 맞춘다(EOLLA-295). 쓴 기록은 있는데 알이 없으면(아이템 기록만 저장되었거나 먼저 내려옴) 같은 id로 알을 되살린다.
    // 자리가 꽉 찼으면 상자를 돌려준다(refundedUses). 사용자가 지운 펫과 지나간 알(removedPetIDs)은 되살리지 않는다.
    // iCloud 첫 기록을 기다리는 동안은 하지 않는다. 다른 Mac의 펫 기록이 곧 내려올 수 있다.
    private func reconcileChestEggs() {
        applyPendingReleased()
        guard canEditItems, !cloudLoading, !awaitingFirstCloudRecord, let uses = habitat.consumableUses, uses.contains(where: { $0.pet != nil }) else { return }
        let refunded = Set(habitat.refundedUses ?? [])
        let removed = Set(habitat.removedPetIDs ?? [])
        let released = Set(habitat.releasedPets ?? [])
        var known = Set(habitat.ownedPets.map(\.id))
        if let egg = habitat.doorEgg { known.insert(egg.id) }
        let grants = Set(ownedConsumables.map(\.id))
        var changed = false
        for use in uses where !refunded.contains(use.id) && grants.contains(use.grant) {
            guard let id = use.pet, !known.contains(id), let draw = use.result else { continue }
            if removed.contains(id) {
                // 사용자가 지운 알은 그대로 둔다. 그 밖의 지운 알은 다른 Mac(이전 버전)이 넘친 펫 정리로 지운 것이라 상자를 돌려준다.
                guard !released.contains(id.uuidString) else { continue }
                habitat.refundedUses = ((habitat.refundedUses ?? []) + [use.id]).sorted()
                track("chest_refunded", ["reason": "removed"])
            } else if raisingCount >= Self.raisingLimit {
                habitat.refundedUses = ((habitat.refundedUses ?? []) + [use.id]).sorted()
                track("chest_refunded", ["reason": "full"])
            } else {
                let pet = Self.chestPet(draw, id: id, at: use.at)
                if habitat.current == nil {
                    habitat.current = pet
                    habitat.current?.lastOutAt = Date()
                    startOutside()
                } else {
                    habitat.resting = resting + [pet]
                }
                // 자리가 꽉 차면 기다리던 문 앞 알은 지나간다(EOLLA-45, openChest와 같다).
                if raisingCount >= Self.raisingLimit, let egg = habitat.doorEgg {
                    habitat.doorEgg = nil
                    markRemoved([egg.id])
                }
                track("chest_restored")
            }
            known.insert(id)
            changed = true
        }
        guard changed else { return }
        habitat.updatedAt = Date()
        desktop?.sync()
    }

    // 숨긴 카드인지. 지급별 설정이 없으면 기존 아이템 단위 설정을 따른다.
    func isHidden(_ key: String) -> Bool {
        if let flag = habitat.itemFlags?[key] { return flag.hidden }
        guard let item = ownedConsumables.first(where: { $0.id == key })?.item else { return false }
        return habitat.itemFlags?[item]?.hidden ?? false
    }

    func setHidden(_ key: String, _ hidden: Bool, track tracking: Bool = true) {
        guard canEditItems, isHidden(key) != hidden else { return }
        var flags = habitat.itemFlags ?? [:]
        flags[key] = PetItemFlag(hidden: hidden, changedAt: Date())
        habitat.itemFlags = flags
        habitat.updatedAt = Date()
        save()
        if tracking { track(hidden ? "item_hidden" : "item_unhidden") }
    }

    // 치장 기록 하나를 지운다(아이템 화면의 지우기). 입고 있던 펫은 벗긴다. 지운 id를 남겨 iCloud로 합쳐도 되살아나지 않는다.
    func removeOutfit(record id: String) {
        guard canEditItems, let record = outfitRecord(id) else { return }
        habitat.outfits = ownedOutfits.filter { $0.id != id }
        habitat.removedItems = Set((habitat.removedItems ?? []) + [id]).sorted()
        habitat.itemFlags?[id] = nil
        let now = Date()
        if let pet = habitat.current, pet.wears(id) {
            for (slot, value) in pet.worn ?? [:] where value == id { habitat.current?.setWorn(slot, nil, at: now) }
        }
        habitat.updatedAt = now
        save()
        track("item_deleted", ["item": record.item, "kind": "outfit", "expired": !record.isValid(at: now)])
    }

    // 소모 아이템을 모두 지운다. 그 아이템의 묶음을 모두 지운 기록으로 남긴다.
    func removeConsumable(_ item: String, grantID: String? = nil) {
        let grants = ownedConsumables.filter { $0.item == item && (grantID == nil || $0.id == grantID) }
        guard canEditItems, !grants.isEmpty else { return }
        let ids = Set(grants.map(\.id))
        let left = grants.reduce(0) { $0 + remaining(in: $1) }
        habitat.consumables = ownedConsumables.filter { !ids.contains($0.id) }
        habitat.consumableUses = habitat.consumableUses?.filter { !ids.contains($0.grant) }
        habitat.removedItems = Set((habitat.removedItems ?? []) + ids).sorted()
        for id in ids { habitat.itemFlags?[id] = nil }
        if grantID == nil { habitat.itemFlags?[item] = nil }
        habitat.updatedAt = Date()
        save()
        track("item_deleted", ["item": item, "kind": "consumable", "left": left])
    }

    // 치장 기록을 입히거나 벗긴다(EOLLA-292). 같은 자리에 다른 것을 입었으면 바꾼다. 다른 자리의 아이템은 그대로 둔다.
    // 맞지 않거나 기한이 지난 기록은 입히지 않는다. 벗기는 언제든 된다.
    func toggleWear(record id: String, source: String = "items") {
        guard canPersist, var pet = habitat.current, let record = outfitRecord(id), let item = PetOutfits.find(record.item) else { return }
        let wearing = pet.worn?[item.slot] == id
        if !wearing {
            guard item.fits(family: pet.family, species: pet.species, stage: pet.shownStage), record.isValid() else { return }
        }
        pet.setWorn(item.slot, wearing ? nil : id, at: Date())
        let worn = pet.worn ?? [:]
        habitat.current = pet
        habitat.updatedAt = Date()
        save()
        track(wearing ? "outfit_removed" : "outfit_worn", petParameters(pet).merging(["outfit": item.id, "slot": item.slot, "worn_count": worn.count, "source": source]) { $1 })
    }

    // 모두 벗긴다.
    func undressAll() {
        guard canPersist, var pet = habitat.current, let worn = pet.worn, !worn.isEmpty else { return }
        let now = Date()
        for slot in worn.keys { pet.setWorn(slot, nil, at: now) }
        habitat.current = pet
        habitat.updatedAt = Date()
        save()
    }

    // 어른 펫의 모습을 고른다(EOLLA-204). 나와 있는 펫이면 바로 바뀌고(바꾸는 연출), 아니면 다음에 나올 때 그 모습이다.
    // 다시 고르기 전까지 그대로다. 어른이 아니거나 고를 수 없는 단계면 하지 않는다.
    func setLook(_ stage: PetStage, id: UUID) {
        guard canPersist, PetRecord.looks.contains(stage) else { return }
        let look = stage == .grown ? nil : stage.rawValue
        func change(_ pet: inout PetRecord) -> Bool {
            guard pet.id == id, pet.isGrown, pet.shownStage != stage else { return false }
            pet.look = look
            pet.lookChangedAt = Date()
            track("pet_look_changed", petParameters(pet).merging(["look": stage.rawValue, "out": current?.id == id]) { $1 })
            return true
        }
        var changed = false
        if var pet = habitat.current, change(&pet) { habitat.current = pet; changed = true }
        // 기록을 복사해 고친 뒤 되돌려 넣는다. 저장소 안의 기록을 inout으로 넘기면 change 안의 current 읽기와 겹쳐 접근 충돌이 난다.
        if let index = habitat.collection.firstIndex(where: { $0.id == id }) {
            var pet = habitat.collection[index]
            if change(&pet) { habitat.collection[index] = pet; changed = true }
        }
        guard changed else { return }
        habitat.updatedAt = Date()
        save()
        desktop?.sync()
    }

    // 나온 친구가 꼬마, 어른이 되는 순간 문 앞에 알 하나가 찾아온다. 이미 기다리는 알이 있으면 쌓지 않고 지나간다.
    // 자리가 꽉 차 있어도 지나가고 나중에 다시 주지 않는다(EOLLA-45). 전에는 꽉 차도 찾아와 내 펫에 받을 수 없는 알 카드가 보였다.
    // 어른이 되는 순간에는 나온 펫이 이미 자리에서 빠져 있어 알이 온다. 그래서 다 채운 뒤에는 어른 한 마리마다 알 하나다.
    private func eggVisits(from before: Double, to after: Double) {
        guard habitat.doorEgg == nil, current?.hatched != false, raisingCount < Self.raisingLimit else { return }
        let crossed = [PetStage.little.start, PetStage.grown.start].contains { before < $0 && after >= $0 }
        guard crossed else { return }
        makeDoorEgg()
    }

    // 새 알 칸은 문 앞 알이 있을 때만 보인다(2026-11-20). 그 전 버전에서 알을 받지 않은 채 모두 어른이 된 기록은
    // 자라는 펫도 문 앞 알도 없어 새 알을 받을 길이 없으므로, 불러올 때 알 하나를 찾아오게 한다.
    private func ensureDoorEgg() {
        guard habitat.doorEgg == nil, current?.isGrown == true, raisingCount == 0 else { return }
        makeDoorEgg()
    }

    private func makeDoorEgg() {
        let species = drawSpecies()
        habitat.doorEgg = PetRecord(species: species, color: PetContent.randomColor(species: species), name: Self.randomNames.randomElement(), family: PetContent.family(of: species)?.id ?? PetContent.defaultFamily)
        habitat.doorEgg?.lucky = Self.isLucky(species, bought: false)
        habitat.updatedAt = Date()
        track("door_egg_arrived", ["egg_species": species, "has_room": hasRoom])
    }

    // 설정의 "재설정". 이 Mac과 iCloud 백업의 펫 기록을 모두 지우고 첫 화면으로 돌아간다(EOLLA-181).
    // 다 자란 펫과 도감, 문 앞 알, 기억한 위치까지 지운다. 전에는 다 자란 펫이 남아 "모두 지운다"는 이름과 달랐다.
    // 크기, 알림, 백업 같은 설정과 동의는 남겨 첫 만남에서 다시 묻지 않는다. 산 품종은 App Store 구입이라 그대로 남는다.
    func abandon() {
        guard canPersist, current != nil else { return }
        track("pet_reset", petParameters(current).merging(["resting": resting.count, "grown_pets": habitat.collection.count, "door_egg": doorEgg != nil]) { $1 })
        pendingGrowth = 0
        pendingCare = 0
        clearPetInteraction()
        markRemoved((habitat.ownedPets + [doorEgg].compactMap { $0 }).map(\.id), released: true)
        habitat.current = nil
        stopWeather()
        habitat.resting = nil
        habitat.waiting = nil
        habitat.collection = []
        habitat.doorEgg = nil
        habitat.resetAt = Date()
        habitat.preferences.positionX = nil
        habitat.preferences.positionY = nil
        habitat.updatedAt = Date()
        save()
        desktop?.sync()
    }

    // 켜면 iCloud의 기록과 합친 뒤 올린다. 꺼도 iCloud에 이미 올라간 기록은 지우지 않는다.
    func setCloudSync(_ on: Bool) {
        guard canPersist else { return }
        habitat.preferences.cloudSync = on
        cloudSyncFailed = false
        cloudStatus = "자동으로 동기화합니다"
        if on {
            resetCloudWait()
            cloud?.synchronize()
            mergeCloud(preferCloud: false)
        }
        save()
    }

    // 앱이 꺼진 동안 iCloud 계정이 바뀌면 계정 변경 알림이 오지 않을 수 있다. 실행할 때 계정 표시를 견주어 다르면 처음부터 기다린다.
    private func checkCloudAccount() {
        let token = FileManager.default.ubiquityIdentityToken.flatMap { try? NSKeyedArchiver.archivedData(withRootObject: $0, requiringSecureCoding: false) }
        if defaults.data(forKey: Self.cloudAccountKey) != token {
            if defaults.data(forKey: Self.cloudAccountKey) != nil { resetCloudWait() }
            defaults.set(token, forKey: Self.cloudAccountKey)
        }
    }

    private func resetCloudWait() {
        cloudSeenRemote = false
        cloudBlocked = false
        lastCloudData = nil
        cloudWaitSince = ProcessInfo.processInfo.systemUptime
        defaults.set(false, forKey: Self.cloudUploadedKey)
    }

    // 날씨 반응을 켜고 끈다. 켜면 위치 권한을 묻고 날씨를 받기 시작한다.
    func setWeather(_ on: Bool) {
        habitat.preferences.weather = on
        save(toCloud: false)
        if on, current != nil { startWeather() } else { stopWeather() }
    }

    // 화면이 잠겼거나 꺼졌거나 시스템이 잠든 동안은 아무도 펫을 보지 않으므로 날씨를 받지 않는다(최적화, EOLLA-41).
    // 그동안 건너뛴 차례가 있으면 풀리는 즉시 받는다. 자리만 비운 경우는 돌아왔을 때 반응이 늦지 않도록 그대로 받는다.
    private func updateOutsideRest() {
        weatherWatcher?.resting = sessionLocked || lockedAt != nil || sleeping
    }

    private func stopWeather() {
        weatherWatcher?.stop()
        weatherWatcher = nil
    }

    private func startWeather() {
        if weatherWatcher == nil {
            weatherWatcher = WeatherWatcher { [weak self] weather, access in
                if let self, weather != self.weather, let weather { self.track("weather_reaction", ["weather": "\(weather)"]) }
                if let self, access != self.weatherAccess { self.track("location_access", ["feature": "weather", "access": "\(access)"]) }
                self?.weather = weather
                self?.weatherAccess = access
            }
        }
        updateOutsideRest()
        weatherWatcher?.start()
    }

    // 설정의 위치 권한 버튼. 거절했으면 시스템 설정의 위치 서비스를 열고, 아직 답하지 않았으면 시스템 창을 다시 띄운다.
    // 날씨 받기에 실패했을 때의 다시 시도도 같은 길이다.
    func requestLocation() {
        if weatherAccess == .denied {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")!)
            return
        }
        weatherWatcher?.retry()
    }

    func updatePreferences(_ change: (inout PetPreferences) -> Void) {
        let wasShown = petShown
        change(&habitat.preferences)
        // 숨기면 이미 보낸 돌봄 알림도 알림 센터에서 지운다(EOLLA-329). 보내는 중인 알림은 cancel이 세대를 올려 스스로 지운다.
        if wasShown, !petShown { PetCareNotifications.shared.cancel() }
        save(toCloud: false)
        desktop?.sync()
    }

    func setColor(_ color: String) {
        guard let pet = current, PetContent.resolveColor(species: pet.species, color) == color else { return }
        habitat.current?.color = color
        habitat.updatedAt = Date()
        save()
    }

    // 입력 중에는 이 Mac에만 저장하고, 입력을 마치면 iCloud에도 올린다.
    func setName(_ name: String, finished: Bool = false) {
        guard current != nil else { return }
        habitat.current?.name = String(name.prefix(Self.nameLimit))
        let now = Date()
        habitat.current?.renamedAt = now
        habitat.updatedAt = now
        save(toCloud: finished)
        // 이름 글자는 보내지 않고 길이만 남긴다.
        if finished { track("pet_renamed", petParameters(current).merging(["name_length": name.count]) { $1 }) }
    }

    // 이 펫이 먹을 수 있는 음식. 알은 먹지 않는다.
    func foods(_ kind: PetFood.Kind) -> [PetFood] {
        guard let pet = current, pet.stage != .egg else { return [] }
        return PetFood.menu(family: pet.family, species: pet.species, kind: kind)
    }

    // 10분 안에 간식을 다 먹어 배부른 동안. 간식 버튼을 흐리게 한다(물은 그대로).
    var isFull: Bool { recentSnacks.filter { Date().timeIntervalSince($0) <= Self.fullWindow }.count >= Self.fullLimit }

    // 자라는 순간(어른이 되어 종이 드러난 뒤 30분). 메뉴 막대가 이 순간을 크게 받아 준다.
    static let growthMomentSeconds: Double = 1800
    var growthMoment: PetStage? {
        guard let pet = current, pet.stage == .grown, pet.shownStage == .grown, pet.activeSeconds - pet.stage.start < Self.growthMomentSeconds else { return nil }
        return pet.stage
    }

    func isKnownFavorite(_ food: String) -> Bool {
        guard let pet = current, pet.favoriteFound == true else { return false }
        return PetContent.family(pet.family)?.diet?.favorites?[pet.species] == food
    }

    // 지금 먹이를 줄 수 있는지. 먹는 중, 먹다가 들려 쉬는 중, 들려 있을 때, 깨어나는 중, 숨어 있을 때는 줄 수 없다.
    // 숨어 있으면 먹는 모습이 어디에도 보이지 않아 빼 두었다(2026-11-19, 사용자 점검. Windows PetStore.CanFeed와 같다).
    var canFeed: Bool { meal == nil && !mealResting && mood != .held && !hatching && petShown && current != nil }

    // 먹다가 들려 연출이 끊겨도, 먹기가 원래 끝났을 때(먹이를 준 뒤 mealLength초)까지는 다음 먹이를 줄 수 없다.
    // 들었다 놓으면 바로 또 줄 수 있어서, 물처럼 횟수 제한이 없는 먹이로 게이지를 한 번에 채울 수 있었다(2026-11-22, 사용자 점검. Windows PetStore.MealResting과 같다).
    @Published private(set) var mealResting = false
    static let mealLength: Double = 5

    private func restAfterMeal() {
        guard let at = lastMeal?.at else { return }
        let left = Self.mealLength - Date().timeIntervalSince(at)
        guard left > 0 else { return }
        mealResting = true
        let token = mealCount
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(left))
            if self?.mealCount == token { self?.mealResting = false }
        }
    }

    // 10분 안에 간식을 3번 먹었으면 네 번째부터 귀엽게 거절한다. 물은 세지 않는다. 거절하면 횟수도 세지 않는다.
    func feed(_ id: String, side: Int? = nil) {
        guard canFeed, let pet = current, let food = foods(.snack).first(where: { $0.id == id }) ?? foods(.drink).first(where: { $0.id == id }) else { return }
        let now = Date()
        recentSnacks.removeAll { now.timeIntervalSince($0) > Self.fullWindow }
        let favorite = PetContent.family(pet.family)?.diet?.favorites?[pet.species]
        let reaction: PetMeal.Reaction = food.kind == .snack && recentSnacks.count >= Self.fullLimit ? .full
            : favorite == food.id ? .favorite : .normal
        if reaction == .favorite { habitat.current?.favoriteFound = true }
        track("pet_fed", petParameters(pet).merging([
            "food": food.id, "kind": food.kind == .drink ? "drink" : "snack", "reaction": reaction.rawValue,
            "fullness": fullnessPercent, "hydration": hydrationPercent, "craving": craving.contains(food.id),
            "first_favorite": reaction == .favorite && pet.favoriteFound != true,
        ]) { $1 })
        if reaction != .full {
            flushGrowth()
            var care = habitat.current?.care ?? PetCareState()
            if food.kind == .drink {
                care.thirst.satisfy(Self.drinkFill, interval: Double(waterReminderHours) * 3600)
            } else {
                care.hunger.satisfy(Self.snackFill, interval: Double(snackReminderHours) * 3600)
            }
            habitat.current?.care = care
            refreshCraving()
            PetCareNotifications.shared.cancel()
            if food.kind == .snack { recentSnacks.append(now) }
            habitat.current?.meals = (pet.meals ?? [:]).merging([food.id: 1], uniquingKeysWith: +)
            save(toCloud: false)
        }
        serveMeal(food: food.id, reaction: reaction, side: side)
    }

    // 먹는 모습을 시작한다(간식, 물, 슈퍼푸드). 게이지는 부르는 쪽이 채운다.
    private func serveMeal(food: String, model: String? = nil, reaction: PetMeal.Reaction = .normal, side: Int? = nil) {
        mealCount += 1
        lastMeal = (food, reaction, Date())
        greeting = false
        reactionUntil = .distantFuture
        mood = .idle
        let next = PetMeal(id: mealCount, food: food, model: model, reaction: reaction, variant: Int.random(in: 0...1), side: side ?? desktop?.feedingSide ?? 1)
        meal = next
        // 장면이 끝을 알리지 못하는 경우(창을 숨김 등)에도 먹기 상태가 남지 않게 한다.
        // 자던 갈매기가 깨어나 좋아하는 간식을 먹고 퍼덕이기까지 10초가 넘게 걸리므로 그보다 길게 기다린다.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(13))
            self?.finishMeal(next.id)
        }
    }

    // 지금 먹는 것이 물인지. 물은 "먹는 중"이 아니라 "마시는 중"으로 적는다.
    var isDrinking: Bool { (meal?.food ?? (mealResting ? lastMeal?.food : nil)).flatMap { PetFood.find($0) }?.kind == .drink }

    func finishMeal(_ id: Int) {
        guard meal?.id == id else { return }
        if lastMeal?.reaction != .full { menuBarHops += 1 }
        meal = nil
        reactionUntil = Date().addingTimeInterval(1.5)
    }

    // 관리 창이나 메뉴 막대에서 연출이 끝난 경우. 바탕화면 펫이 보이면 바탕화면이 끝을 알린다(걸어가는 만큼 더 길다).
    func finishMealOffDesktop(_ id: Int) {
        if !desktopShown { finishMeal(id) }
    }

    func greet() {
        // 기다리는 알을 누르면 인사 대신 부화한다. 먹는 동안은 인사하지 않는다.
        if current?.isEggWaiting == true { hatch(); return }
        guard meal == nil else { return }
        track("pet_greeted", ["stage": current?.stage.rawValue ?? "none", "mood": mood.rawValue])
        noteGuide(.greet)
        let now = Date()
        greetLevel = current?.stage != .egg && now.timeIntervalSince(greetedAt) < 4 ? min(greetLevel + 1, 2) : 0
        greetedAt = now
        // 말은 누를 때마다 한다. 연달아 누를 때 작아지는 건 동작뿐이다. 1.1.0에서 말까지 같이 막혀 가끔만 말한다는 의견이 있었다(FB-19).
        // 인사말은 보이는 모습을 따른다. 아기 모습을 고른 어른은 아기 말을 한다(EOLLA-204).
        let stage = current?.shownStage
        // 제 소리가 있는 종족(새)은 두 번에 한 번 그 소리로 인사한다. 소리는 종마다 다르다(참새의 "짹짹!", 갈매기의 "끼룩끼룩!").
        // 제 말이 따로 있는 종(독수리)은 연달아 눌러도 그 말만 한다.
        let family = stage == .egg ? nil : current.flatMap { PetContent.family($0.family) }
        let own = current.flatMap { family?.ownLines($0.species, baby: stage == .baby) } ?? []
        let voice = family?.voice(current?.species) ?? []
        let lines = !own.isEmpty ? own
            : greetLevel == 2 ? Self.playfulLines(stage: stage)
            : !voice.isEmpty && Bool.random() ? voice
            : Self.greetingLines(stage: stage, at: now, hungry: hungerPercent >= 100, thirsty: thirstPercent >= 100)
        greetingLine = pickLine(lines)
        bubbleUntil = now.addingTimeInterval(2)
        greeting = true
        guard greetLevel == 0 else { greets += 1; return }
        menuBarHops += 1
        reactionUntil = now.addingTimeInterval(2)
        mood = .happy
    }

    // 한 바퀴를 다 말하기 전에는 같은 말을 다시 하지 않는다. 바로 전 말만 피하면 서너 마디가 금방 되풀이됐다(FB-19).
    private var spokenLines: Set<String> = []
    private func pickLine(_ lines: [String]) -> String {
        var fresh = lines.filter { !spokenLines.contains($0) && $0 != greetingLine }
        if fresh.isEmpty {
            spokenLines.subtract(lines)
            fresh = lines.filter { $0 != greetingLine }
        }
        let line = fresh.randomElement() ?? lines[0]
        spokenLines.insert(line)
        return line
    }

    // 말풍선에 한 줄을 띄우고 잠깐 기뻐한다. 인사, 잠금 해제, 충전이 같이 쓴다.
    // 들린 동안은 반기지 않는다. 기쁨으로 바뀌면 버둥대던 펫이 앉은 모습으로 끌려다녔다(EOLLA-212).
    private func cheer(_ lines: [String]) {
        guard current != nil, isVisible, !hatching, meal == nil, mood != .held else { return }
        menuBarHops += 1
        reactionUntil = Date().addingTimeInterval(2)
        mood = .happy
        greetingLine = lines.filter { $0 != greetingLine }.randomElement() ?? lines[0]
        bubbleUntil = .distantPast
        greeting = true
    }

    // 화면 잠금을 풀었을 때. 알은 아직 말을 못 하므로 톡 하고만 반응한다.
    func welcomeBack() {
        guard let pet = current, !pet.isEggWaiting else { return }
        if pet.stage == .egg { cheer([String(localized: "톡."), String(localized: "…톡톡")]); return }
        var lines = [String(localized: "다녀왔어요?"), String(localized: "기다렸어요"), String(localized: "어서 와요")]
        let hour = Calendar.current.component(.hour, from: Date())
        if (6..<11).contains(hour) { lines.append(String(localized: "좋은 아침이에요!")) }
        cheer(lines)
    }

    // 반기기를 펫이 다시 그려지기 시작한 뒤에 한다. 잠금이 풀리거나 화면이 켜지는 순간에는 그리기 멈춤(renderRest)과
    // 창 가려짐이 아직 풀리지 않아, 바로 반기면 폴짝이 멈춘 장면에 걸렸다(EOLLA-264).
    private var welcomeAfterUnlock = false
    private func welcomeWhenShown() {
        updateRendering()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, !self.sessionLocked, self.lockedAt == nil else { return }
            self.welcomeBack()
        }
    }

    // 하루 종일 켜 두는 앱이라 보는 사람이 없을 때는 그리지 않고, 배터리와 저전력 모드에서는 덜 그린다(출시 후 다듬기, 2026-11-20).
    // 1. 화면이 잠겼거나 꺼졌을 때는 그 모습 그대로 멈춘다. 화면이 켜지고 잠금이 풀리면 다시 움직인다.
    //    화면이 켜져 있으면 푹 자는 동안에도 멈추지 않고 쉬는 박자(15장, 배터리와 저전력 10장)로 숨을 쉰다.
    //    전에는 10분 넘게 입력이 없으면 화면이 켜져 있어도 멈춰, 화면을 켜 두는 사람(Amphetamine, 발표 화면)에게 자는 펫이 정지 화면으로 보였다(EOLLA-264).
    // 2. 전원 상태를 바탕화면 펫의 그리기 박자에 넘긴다(PetSceneController.refreshFrameRate).
    private func updateRendering() {
        let rest = sessionLocked || lockedAt != nil
        if renderRest != rest { renderRest = rest }
        let info = ProcessInfo.processInfo
        let next: PetPower = info.isLowPowerModeEnabled || info.thermalState == .serious || info.thermalState == .critical ? .saver
            : battery.map { !$0.onPower } == true ? .battery : .plugged
        if power != next { power = next }
    }

    // 배터리는 5초마다 읽는다. 전원을 꽂는 순간(배터리로 쓰다가) 반긴다.
    private func updateBattery(_ now: Double) {
        guard now - lastBatteryCheck >= 5 else { return }
        lastBatteryCheck = now
        let next = PetBattery.read()
        if let next, let previous = battery, !previous.onPower, next.onPower, current?.stage != .egg {
            cheer([String(localized: "힘이 나요!"), "\u{26A1}\u{FE0F}"])
        }
        if next != battery { battery = next }
    }

    // 쓰다듬기: 펫 위에서 커서를 좌우로 문지른다. 0.5초 넘게 멈췄다가 다시 움직이면 새로 센다.
    // 1.6초 안에 방향을 세 번 바꾸면 쓰다듬는 중이 되고, 문지르기를 0.9초 멈추면 끝난다. 깨어 있으면 기뻐하고 졸거나 자면 그대로 쉰다.
    // 바탕화면은 펫 표면 위에서만(DesktopPetController), 메뉴 막대와 관리 창은 무대 위에서 커서 위치를 넘긴다.
    func rub(x: CGFloat) {
        guard current != nil, petShown, !hatching, meal == nil, mood != .held else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if rubLastX == nil || now - lastRubAt > 0.5 {
            rubLastX = nil
            rubDirection = 0
            rubTurns.removeAll()
            if !petting {
                restingRub = mood == .sleepy || mood == .asleep
                idleBeforeRub = restingRub ? lastMoodIdle : 0
            }
        }
        lastRubAt = now
        if let last = rubLastX {
            let dx = x - last
            guard abs(dx) >= 3 else { return }
            let direction: CGFloat = dx > 0 ? 1 : -1
            if rubDirection != 0, direction != rubDirection { rubTurns.append(now) }
            rubDirection = direction
        }
        rubLastX = x
        rubTurns.removeAll { now - $0 > 1.6 }
        if !petting, rubTurns.count >= 3 {
            petting = true
            greeting = false
            finishPettingLater()
        }
    }

    private func finishPettingLater() {
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(0.5))
            guard let self, self.petting else { return }
            guard ProcessInfo.processInfo.systemUptime - self.lastRubAt >= 0.9 else { self.finishPettingLater(); return }
            self.finishPetting(react: true)
        }
    }

    // 쓰다듬기를 마친다. 깨어서 다 받으면 폴짝 기뻐하고(react), 받는 도중에 들리면 기뻐하지 않고 들린 채로 둔다.
    // 문지르기를 멈추고 1초 안에 집어 들면 들린 뒤에 기뻐하기가 와서 버둥거림이 앉은 자세로 바뀌었다(EOLLA-205).
    private func finishPetting(react: Bool) {
        petting = false
        let quiet = restingRub || mood == .sleepy || mood == .asleep
        restingRub = false
        if !quiet { pettedAt = Date() }
        track("pet_petted", ["stage": current?.stage.rawValue ?? "none"])
        noteGuide(.pet)
        guard react && !quiet else { return }
        menuBarHops += 1
        reactionUntil = Date().addingTimeInterval(1.5)
        mood = .happy
    }

    // 펫 다루는 법 튜토리얼(PetGuideView, EOLLA-46). 쓰다듬기처럼 해 보지 않으면 모르는 조작을 관리 창에서 한 번 알려 준다.
    // 알이 아닌 펫이 있고 아직 본 적이 없으면 띄운다. 알이 깨는 순간과, 이 기능이 생긴 버전으로 업데이트한 뒤 처음 켤 때 여기에 걸린다.
    var guideDue: Bool {
        live && canPersist && guide == nil && habitat.preferences.guideSeen != true
            && current.map { $0.stage != .egg } == true && !hatching
    }

    // 1초마다 부른다(tick). 켜자마자 덮지 않고 1.5초 뒤에, 막 깨어난 아기는 깨는 연출과 종이 드러나는 줄을 본 뒤(4.5초)에 띄운다.
    private func checkGuide() {
        guard guideDue else { guideDueSince = nil; return }
        let now = Date()
        let since = guideDueSince ?? now
        guideDueSince = since
        if let hatchedAt = current?.hatchedAt, now.timeIntervalSince(hatchedAt) < 15 {
            if now.timeIntervalSince(hatchedAt) >= 4.5 { beginGuide(.hatch) }
        } else if now.timeIntervalSince(since) >= 1.5 {
            beginGuide(.launch)
        }
    }

    // 관리 창을 열고(닫혀 있으면) 튜토리얼을 덮는다. 펼쳐 둔 화면은 닫고, 바탕화면 펫은 끝날 때까지 숨긴다.
    func beginGuide(_ source: PetGuideSource) {
        guard guide == nil, current.map({ $0.stage != .egg }) == true, !hatching else { return }
        guideDueSince = nil
        homePage = nil
        greeting = false
        guide = source
        track("guide_begin", ["source": source.rawValue, "stage": current?.stage.rawValue ?? "none"])
        desktop?.sync()
        showHome?("guide")
    }

    // 끝까지 했든 건너뛰었든(창을 닫아도) 본 것으로 남긴다. step은 끝난 단계 번호, reason은 건너뛴 길(button, escape, closed)이다.
    func endGuide(finished: Bool, step: Int, reason: String = "button") {
        guard guide != nil else { return }
        guide = nil
        if finished { track("guide_complete") } else { track("guide_skip", ["step": step, "reason": reason]) }
        if habitat.preferences.guideSeen != true {
            habitat.preferences.guideSeen = true
            save(toCloud: false)
        }
        desktop?.sync()
    }

    // 단계 하나를 마쳤을 때. by는 실제로 해 봤는지(action), 다음 버튼으로 넘겼는지(button)다.
    func trackGuideStep(_ step: Int, name: String, by: String) {
        track("guide_step", ["step": step, "name": name, "by": by])
    }

    // 관리 창의 마을에서 창을 연 뒤 처음 걸었을 때(VillageHost.walk). 이 화면을 실제로 돌아다녀 보는지 본다.
    func trackVillageWalk() {
        track("village_walked", petParameters(current).merging(["pets": allPets.count]) { $1 })
    }
    func trackVillagePhoto() {
        track("village_photo", petParameters(current).merging(["pets": allPets.count]) { $1 })
    }

    // 단계를 마쳐 칭찬할 때 폴짝 기뻐한다. 인사로 마친 단계는 이미 기뻐하고 있다.
    // 들린 채로 쓰다듬기 단계를 마치면 기뻐하지 않는다. 들린 동안 기뻐하면 버둥대던 자세가 앉은 자세로 바뀐다(EOLLA-205).
    func guideHop() {
        guard guide != nil, meal == nil, mood != .happy, mood != .held else { return }
        reactionUntil = Date().addingTimeInterval(1.5)
        mood = .happy
    }

    private var guideEvents = 0
    private func noteGuide(_ action: PetGuideAction) {
        guard guide != nil else { return }
        guideEvents += 1
        guideEvent = PetGuideEvent(action: action, id: guideEvents)
    }

    // 펫이 직접 하는 짧은 말. 단계와 시간대마다 몇 줄씩 섞어서 누를 때마다 다르게 들린다.
    // 짧은 해요체로, 꾸미거나 설명하지 않는다. 처음 만든 말(헤헤, 왔어요?, 꼬리 봐요)의 결을 따른다(FB-19).
    static func greetingLines(stage: PetStage?, at date: Date, hungry: Bool = false, thirsty: Bool = false) -> [String] {
        switch stage {
        case .egg, nil:
            return [String(localized: "톡."), String(localized: "…톡톡"), String(localized: "안에 누가 있을까요?"),
                    String(localized: "꼼지락"), String(localized: "…톡?")]
        case .baby:
            var lines = [String(localized: "응!"), String(localized: "꺄"), String(localized: "…?"), String(localized: "헤헤"),
                         String(localized: "우와"), String(localized: "음?"), String(localized: "히히"), String(localized: "나 여기!")]
            if hungry { lines.append(String(localized: "냠…?")) }
            if thirsty { lines.append(String(localized: "물…")) }
            return lines
        default:
            var lines = [String(localized: "헤헤"), String(localized: "왔어요?"), String(localized: "여기 있어요!"),
                         String(localized: "심심했어요"), String(localized: "반가워요"), String(localized: "꼬리 봐요"),
                         String(localized: "불렀어요?"), String(localized: "뭐 해요?"), String(localized: "옆에 있을게요"),
                         String(localized: "오늘도 수고해요"), String(localized: "좋아요"), String(localized: "같이 있어요")]
            let hour = Calendar.current.component(.hour, from: date)
            if (6..<11).contains(hour) { lines.append(String(localized: "좋은 아침이에요!")) }
            if hour >= 23 || hour < 5 { lines.append(String(localized: "아직 안 자요?")) }
            // 배고프거나 목마를 때 섞는다. 한 바퀴에 한 번씩만 나와 조르지 않는다.
            if hungry { lines.append(String(localized: "배고파요")) }
            if thirsty { lines.append(String(localized: "목말라요")) }
            return lines
        }
    }

    // 4초 안에 세 번째부터 누르면 하는 장난 말. 계속 누르는 재미가 있게 한다(FB-19).
    static func playfulLines(stage: PetStage?) -> [String] {
        stage == .baby
            ? [String(localized: "꺄르르"), String(localized: "히히 또!"), String(localized: "간질간질")]
            : [String(localized: "간지러워요!"), String(localized: "히히 또요?"), String(localized: "알았어요, 알았어요"),
               String(localized: "그만 그만"), String(localized: "그러다 정들어요")]
    }

    // 연출은 2초 안에 끝낸다. 연출 중에 앱이 꺼져도 알은 그대로 기다리고, 다시 누르면 부화한다.
    func hatch() {
        guard canPersist, current?.isEggWaiting == true, !hatching else { return }
        hatching = true
        greeting = false
        hatchToken += 1
        let token = hatchToken
        let eggID = current?.id
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(self?.reducedMotion == true ? 0.4 : 1.5))
            guard let self, self.hatching, self.hatchToken == token, self.current?.id == eggID else { return }
            self.hatching = false
            self.habitat.current?.hatched = true
            self.habitat.current?.hatchedAt = Date()
            self.habitat.updatedAt = Date()
            self.track("pet_hatched", self.petParameters(self.current))
            // 깨는 동안 알을 들었으면 들린 채로 둔다. 기뻐하기가 들림을 덮으면 1.5초 뒤 앉은 모습으로 끌려다녔다(EOLLA-212).
            if self.mood != .held {
                self.reactionUntil = Date().addingTimeInterval(1.5)
                self.mood = .happy
            }
            self.save()
        }
    }

    func hold(_ held: Bool) {
        if held, mood != .held { track("pet_picked_up", ["stage": current?.stage.rawValue ?? "none"]) }
        if held, petting { finishPetting(react: false) }
        if held, let meal { finishMeal(meal.id); restAfterMeal() }
        reactionUntil = held ? .distantFuture : Date().addingTimeInterval(1)
        mood = held ? .held : .happy
    }

    // 나온 친구에게 성장 시간을 더한다(점검과 디버그용). 평소처럼 단계 경계를 넘으면 문 앞에 알이 찾아온다.
    func addGrowth(_ seconds: Double) {
        guard current?.isEggWaiting == false else { return }
        pendingGrowth += max(0, seconds)
        flushGrowth()
    }

    // 모아 둔 성장 시간과 머문 시간을 기록에 옮긴다. 친구가 바뀌기 전과 저장하기 전에 부른다.
    private func flushGrowth() {
        if let pet = current {
            var updated = pet
            if pendingCare > 0 {
                var care = pet.care ?? PetCareState()
                care.advance(pendingCare)
                updated.care = care
            }
            if pendingGrowth > 0 {
                var seconds = pet.activeSeconds + pendingGrowth
                // 아직 깨지 않은 알은 30분에서 멈춰 기다린다.
                if pet.hatched == false { seconds = min(seconds, PetRecord.hatchSeconds) }
                updated.activeSeconds = seconds
            }
            // 성장과 돌봄을 한 번에 알려 관리 화면의 중복 갱신을 줄인다.
            if updated != pet { habitat.current = updated }
            if updated.activeSeconds != pet.activeSeconds { eggVisits(from: pet.activeSeconds, to: updated.activeSeconds) }
            // 부화(알에서 아기)는 hatch가 남긴다. 여기서는 꼬마, 어른이 되는 순간과 알이 깰 준비를 마친 순간이다.
            if updated.stage != pet.stage {
                track("pet_stage_reached", petParameters(updated))
                // 꼬마나 어른이 되는 순간 바탕화면에서도 반짝임을 퍼뜨린다. 예전에는 모델만 바뀌고 끝났다.
                if pet.stage != .egg { celebration += 1 }
            }
            if pet.activeSeconds < PetRecord.hatchSeconds, updated.activeSeconds >= PetRecord.hatchSeconds, updated.hatched == false { track("egg_ready", petParameters(updated)) }
        }
        pendingCare = 0
        pendingGrowth = 0
    }

    func save(toCloud: Bool = true) {
        flushGrowth()
        // 설정이 바뀌었을 때만 사용 통계에 2초 뒤 확인을 맡긴다(EOLLA-188). 전에는 1분마다 도는 자동 저장마다 맡겨서,
        // 설정을 그대로 두어도 1분마다 사용자 속성을 두 번(이것과 PetAnalytics.sample) 다시 계산했다.
        // 펫 단계, 종족, 펫 수와 설정 밖의 값(로그인 시 자동 실행, 앱 언어)은 sample이 1분마다 맞춘다.
        if live, habitat.preferences != analyticsPreferences {
            analyticsPreferences = habitat.preferences
            PetAnalytics.shared.preferencesMayHaveChanged()
        }
        guard canPersist else { return }
        if let data = defaults.data(forKey: Self.key), data != lastLocalData {
            guard let disk = try? JSONDecoder().decode(SavedHabitat.self, from: data),
                  disk.version == 1, (disk.revision ?? 0) <= SavedHabitat.currentRevision, Self.isValid(Self.migrated(disk)) else {
                canPersist = false
                storageMessage = String(localized: "저장된 펫을 읽지 못했어요. 원본 데이터는 그대로 보관하고 있어요.")
                return
            }
            applyMerged(Self.migrated(disk), preferRemote: false)
            lastLocalData = data
            lastPersistedHabitat = nil
        }
        // 다른 창이나 프로세스가 이 Mac의 아이템 기록을 바꿨으면 먼저 합친다.
        // 더 새로운 앱의 기록이면 아이템만 잠그고 펫은 계속 저장한다. 깨진 기록은 원본을 보관하고 이 Mac의 기록으로 덮는다.
        if !itemsLocked, let data = defaults.data(forKey: Self.itemsKey), data != lastLocalItemsData {
            switch SavedItems.read(data) {
            case .ok(let disk): mergeItems(disk)
            case .newer: lockItems()
            case .corrupt: keepBrokenItems(data, key: Self.itemsBrokenKey, reason: "local_items_corrupt")
            }
            lastLocalItemsData = data
            lastPersistedHabitat = nil
        }
        if toCloud, cloudSync, let data = cloud?.data(forKey: Self.key), data != lastCloudData {
            receiveCloud(data, preferCloud: false)
        }
        if toCloud, cloudSync, let data = cloud?.data(forKey: Self.itemsKey), data != lastCloudItemsData {
            receiveCloudItems(data)
        }
        reconcileChestEggs()
        let localChanged = lastPersistedHabitat != habitat
        // 로컬 변경이 없어도 사용자가 요청한 iCloud 전송은 유지한다.
        guard localChanged || (toCloud && cloudSync && cloud != nil) else { return }
        do {
            // 키를 정렬해 같은 내용이면 늘 같은 바이트가 되게 한다. 그래야 iCloud에 같은 것을 다시 올리지 않는다.
            // 펫 기록과 아이템 기록은 다른 키에 담는다(SavedHabitat.core, SavedItems).
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            let data = try encoder.encode(habitat.core)
            let itemsData = try encoder.encode(SavedItems(habitat))
            if localChanged {
                defaults.set(data, forKey: Self.key)
                if !itemsLocked { defaults.set(itemsData, forKey: Self.itemsKey) }
                lastPersistedHabitat = habitat
                lastLocalData = data
                if !itemsLocked { lastLocalItemsData = itemsData }
            }
            if toCloud, cloudSync, let cloud, cloudReady {
                if !cloudBlocked, data != lastCloudData {
                    cloud.set(data, forKey: Self.key)
                    lastCloudData = data
                    lastCloudSave = ProcessInfo.processInfo.systemUptime
                    if !defaults.bool(forKey: Self.cloudUploadedKey) { defaults.set(true, forKey: Self.cloudUploadedKey) }
                }
                if !cloudItemsBlocked, !itemsLocked, itemsData != lastCloudItemsData {
                    cloud.set(itemsData, forKey: Self.itemsKey)
                    lastCloudItemsData = itemsData
                }
            }
        } catch {
            storageMessage = String(localized: "변경 사항을 저장하지 못했어요. 앱을 종료하기 전에 다시 확인해 주세요.")
            PetAnalytics.shared.error("storage_save", error)
        }
    }

    // 없앤 종(PetFamily.retired)을 키우던 기록을 이어받을 종으로 옮긴다. 성장 시간, 이름, 색은 그대로다.
    static func migrated(_ saved: SavedHabitat) -> SavedHabitat {
        var habitat = saved
        func move(_ pet: inout PetRecord) {
            if let family = PetContent.family(pet.family) { pet.species = family.current(pet.species) }
            if PetPalette.recognizes(pet.color) { pet.color = PetContent.resolveColor(species: pet.species, pet.color) }
        }
        if habitat.current != nil { move(&habitat.current!) }
        if habitat.doorEgg != nil { move(&habitat.doorEgg!) }
        for i in habitat.collection.indices { move(&habitat.collection[i]) }
        if let resting = habitat.resting { habitat.resting = resting.map { var pet = $0; move(&pet); return pet } }
        if let waiting = habitat.waiting { habitat.waiting = waiting.map { var pet = $0; move(&pet); return pet } }
        return habitat
    }

    // 저장 데이터가 온전한지. 나온 친구, 우리 집, 문 앞 알 모두 아는 종이고 시간이 올바라야 한다.
    static func isValid(_ saved: SavedHabitat) -> Bool {
        let pets = saved.ownedPets + [saved.doorEgg].compactMap { $0 }
        return pets.allSatisfy { $0.isKnownSpecies && $0.activeSeconds.isFinite && $0.activeSeconds >= 0 }
    }

    // iCloud의 기록을 이 Mac의 기록과 합친다. 크기와 위치 같은 설정은 기기마다 따로 둔다.
    func mergeCloud(preferCloud: Bool) {
        flushGrowth()
        guard canPersist, cloudSync, let cloud else { return }
        let data = cloud.data(forKey: Self.key), items = cloud.data(forKey: Self.itemsKey)
        guard data != nil || items != nil else { return }
        if let data { receiveCloud(data, preferCloud: preferCloud) }
        if let items { receiveCloudItems(items) }
        reconcileChestEggs()
        save(toCloud: false)
    }

    // iCloud의 아이템 기록을 합친다. 더 새로운 앱이 쓴 기록이면 합치지 않고 아이템만 올리기를 멈춘다.
    // 세부 번호를 먼저 본다. 깨진 기록은 원본을 이 Mac에 보관한 뒤 다음 저장 때 이 Mac의 기록으로 덮는다.
    private func receiveCloudItems(_ data: Data) {
        guard !itemsLocked else { return }
        switch SavedItems.read(data) {
        case .corrupt:
            keepBrokenItems(data, key: Self.cloudItemsBrokenKey, reason: "items_corrupt")
        case .newer:
            if !cloudItemsBlocked { track("cloud_record_unreadable", ["reason": "items_newer"]) }
            cloudItemsBlocked = true
            cloudStatus = "다른 Mac에 더 새로운 버전의 기록이 있습니다. 앱을 업데이트하면 다시 동기화합니다"
        case .ok(let remote):
            if cloudItemsBlocked { cloudItemsBlocked = false; if !cloudBlocked { cloudStatus = "자동으로 동기화합니다" } }
            lastCloudItemsData = data
            mergeItems(remote)
        }
    }

    private func mergeItems(_ other: SavedItems) {
        var next = habitat
        SavedItems.merged(SavedItems(habitat), other).apply(to: &next)
        if next != habitat { habitat = next }
    }

    private func applyMerged(_ other: SavedHabitat, preferRemote: Bool) {
        let next = Self.merged(local: habitat, remote: other, preferCloud: preferRemote)
        if next.current?.id != current?.id { clearPetInteraction() }
        guard next != habitat else { return }
        let hadPet = current != nil
        habitat = next
        if hadPet && current == nil { stopWeather() }
        if !hadPet && current != nil { startOutside() }
        desktop?.sync()
    }

    private func receiveCloud(_ data: Data, preferCloud: Bool) {
        cloudSeenRemote = true
        guard let remote = (try? JSONDecoder().decode(SavedHabitat.self, from: data)).map(Self.migrated), remote.version == 1,
              (remote.revision ?? 0) <= SavedHabitat.currentRevision, Self.isValid(remote) else {
            struct Version: Decodable { let version: Int? }
            let version = (try? JSONDecoder().decode(Version.self, from: data))?.version
            let newer = (version ?? 0) > 1 || (version == 1 && (try? JSONDecoder().decode(SavedHabitat.self, from: data)) != nil)
            if newer {
                // 새 버전 앱의 기록은 덮지 않는다. 이 Mac의 기록은 그대로 두고 올리기만 멈춘다.
                if !cloudBlocked { track("cloud_record_unreadable", ["reason": "newer"]) }
                cloudBlocked = true
                cloudStatus = "다른 Mac에 더 새로운 버전의 기록이 있습니다. 앱을 업데이트하면 다시 동기화합니다"
            } else if defaults.data(forKey: Self.cloudBrokenKey) != data {
                // 깨진 기록은 원본을 이 Mac에 보관해 두고, 다음 저장 때 이 Mac의 기록으로 덮는다.
                defaults.set(data, forKey: Self.cloudBrokenKey)
                track("cloud_record_unreadable", ["reason": "corrupt"])
            }
            return
        }
        if cloudBlocked { cloudBlocked = false; if !cloudItemsBlocked { cloudStatus = "자동으로 동기화합니다" } }
        // 원격과 같은 내용이면 다시 올리지 않는다.
        lastCloudData = data
        applyMerged(remote, preferRemote: preferCloud)
    }

    // 두 기록을 합친 결과. 어느 쪽이 더 최근인지로 나온 친구, 우리 집, 문 앞 알을 정하되, 키우던 친구는 잃지 않는다.
    // 한쪽에만 있는 친구(다른 Mac에서 바꿔 나온 친구, 우리 집 칸이 없는 이전 버전 기록)는 우리 집(어른이면 도감)에 남긴다.
    // "재설정하기" 전에 데려온 친구는 되살리지 않는다(resetAt).
    // 같은 펫의 두 기록을 합친다. 더 많이 자란 시간, 깬 것, 좋아하는 음식, 음식별 큰 횟수, 돌봄, 늦게 나온 때를 남긴다.
    static func mergedRecord(_ mine: PetRecord, _ theirs: PetRecord, preferTheirs: Bool) -> PetRecord {
        var merged = preferTheirs ? theirs : mine
        if mine.renamedAt != theirs.renamedAt {
            let named = (mine.renamedAt ?? .distantPast) > (theirs.renamedAt ?? .distantPast) ? mine : theirs
            merged.name = named.name
            merged.renamedAt = named.renamedAt
        }
        merged.activeSeconds = max(theirs.activeSeconds, mine.activeSeconds)
        // 한쪽이라도 깼으면 깬 것이다. hatched가 빠진 이전 기록(nil)은 성장 시간이 30분을 넘었을 때만 깬 것으로 본다.
        // 예전에는 nil을 모두 깬 것으로 봐서 알 모습인 펫이 깬 펫으로 합쳐졌다.
        let hatchedIn = { (pet: PetRecord) in pet.hatched == true || (pet.hatched == nil && pet.activeSeconds >= PetRecord.hatchSeconds) }
        if hatchedIn(theirs) || hatchedIn(mine) { merged.hatched = true } else if merged.hatched == nil { merged.hatched = false }
        if theirs.favoriteFound == true || mine.favoriteFound == true { merged.favoriteFound = true }
        if theirs.meals != nil || mine.meals != nil { merged.meals = (theirs.meals ?? [:]).merging(mine.meals ?? [:], uniquingKeysWith: max) }
        if theirs.care != nil || mine.care != nil { merged.care = (mine.care ?? PetCareState()).merged(with: theirs.care ?? PetCareState()) }
        let out = [mine.lastOutAt, theirs.lastOutAt].compactMap { $0 }.max()
        if let out { merged.lastOutAt = out }
        // 이전 버전 앱을 거치면 lucky가 빠진 채 돌아온다. 한쪽이라도 알고 있으면 지킨다.
        merged.lucky = mine.lucky ?? theirs.lucky
        // 두 Mac에서 따로 깼다면 먼저 깬 때를 남긴다.
        if let hatchedAt = [mine.hatchedAt, theirs.hatchedAt].compactMap({ $0 }).min() { merged.hatchedAt = hatchedAt }
        // 모습은 나중에 고른 쪽을 따른다(EOLLA-204). 이 필드를 모르는 이전 버전 앱을 거친 기록은 시각이 없어 진다.
        if mine.lookChangedAt != theirs.lookChangedAt {
            let chosen = (mine.lookChangedAt ?? .distantPast) > (theirs.lookChangedAt ?? .distantPast) ? mine : theirs
            merged.look = chosen.look
            merged.lookChangedAt = chosen.lookChangedAt
        }
        // 아이템과 크기도 나중에 바꾼 쪽을 따른다(EOLLA-292). 이전 버전 앱을 거친 기록은 시각이 없어 진다.
        // 입은 것은 자리마다 나중에 바꾼 쪽을 따른다.
        if mine.worn != theirs.worn || mine.wornAt != theirs.wornAt {
            let next = PetRecord.mergedWorn(mine, theirs)
            merged.worn = next.worn
            merged.wornAt = next.at
            merged.wornChangedAt = [mine.wornChangedAt, theirs.wornChangedAt].compactMap { $0 }.max()
        }
        if mine.itemSizes != nil || theirs.itemSizes != nil {
            merged.itemSizes = (mine.itemSizes ?? [:]).merging(theirs.itemSizes ?? [:]) { local, remote in
                if local.changedAt == remote.changedAt { return local.value >= remote.value ? local : remote }
                return local.changedAt > remote.changedAt ? local : remote
            }
        }
        return merged
    }

    // 한 펫이 두 칸에 겹치지 않게 정리한다. 다 자란 펫을 데리고 나온 기록과 도감 기록이 겹치면(이전 버전 앱이나 다른 Mac) 나온 쪽에 합친다.
    // collection 안의 같은 펫도 하나로 합친다. 불러올 때와 iCloud 합치기 끝에 부른다.
    static func normalized(_ saved: SavedHabitat) -> SavedHabitat {
        merged(local: saved, remote: saved, preferCloud: false)
    }

    static func merged(local: SavedHabitat, remote: SavedHabitat, preferCloud: Bool) -> SavedHabitat {
        let localTime = local.updatedAt ?? .distantPast
        let remoteTime = remote.updatedAt ?? .distantPast
        let tiedRemote = remoteTime == localTime && (remote.current?.id.uuidString ?? "") > (local.current?.id.uuidString ?? "")
        let useRemote = preferCloud || remoteTime > localTime || tiedRemote || (local.current == nil && local.updatedAt == nil)
        let preferred = useRemote ? remote : local
        let other = useRemote ? local : remote
        var result = preferred
        result.preferences = local.preferences
        result.resetAt = [local.resetAt, remote.resetAt].compactMap { $0 }.max()
        let cutoff = [local.resetCutoff, remote.resetCutoff].compactMap { $0 }.max()
        let removed = Set((local.removedPetIDs ?? []) + (remote.removedPetIDs ?? []))
        if local.removedPetIDs != nil || remote.removedPetIDs != nil {
            result.removedPetIDs = removed.sorted { $0.uuidString < $1.uuidString }
            result.legacyResetAt = cutoff
        }
        // 재설정으로 지운 ID는 다 자란 펫이어도 되살리지 않는다(EOLLA-181). 예전 재설정은 다 자란 펫을 남겼고 그 ID를 적지 않았으므로,
        // 예전 초기화 시각(cutoff)보다 먼저 데려온 다 자란 펫은 계속 남는다.
        func retained(_ pet: PetRecord) -> Bool {
            !removed.contains(pet.id) && (pet.isGrown || pet.adoptedAt > (cutoff ?? .distantPast))
        }

        // 소유 기록을 먼저 모두 합친 뒤 자리를 정한다. 같은 ID의 미수령 알은 후보에서 빠진다.
        var records: [UUID: PetRecord] = [:]
        for pet in preferred.ownedPets + other.ownedPets {
            if let first = records[pet.id] {
                records[pet.id] = mergedRecord(first, pet, preferTheirs: false)
            } else {
                records[pet.id] = pet
            }
        }
        let ownedIDs = Set(records.keys)
        records = records.filter { retained($0.value) }
        result.current = preferred.current.flatMap { records.removeValue(forKey: $0.id) }
        if result.current == nil, preferred.resetAt == nil, let fallback = other.current {
            result.current = records.removeValue(forKey: fallback.id)
        }
        // 나온 펫도 자라는 중이면 자리 다툼에 같이 넣는다. 먼저 남겨 두었더니 새 Mac에서 받은 알이 다른 Mac에서 오래 키운 펫을 밀어내 지웠다(EOLLA-257, 2026-12-01).
        var shownID: UUID?
        if let shown = result.current, !shown.isGrown {
            records[shown.id] = shown
            shownID = shown.id
            result.current = nil
        }
        let ranked = records.values.filter { !$0.isGrown }.sorted {
            if $0.activeSeconds != $1.activeSeconds { return $0.activeSeconds > $1.activeSeconds }
            return $0.id.uuidString < $1.id.uuidString
        }
        // 두 Mac이 서로 모른 채 받은 펫을 합쳐 자라는 펫이 셋을 넘으면 많이 자란 셋만 남기고 나머지는 지운다(EOLLA-45, 사용자 결정 2026-12-01).
        // 전에는 대기 칸(waiting)에 흐리게 두어 자라는 펫이 넷 보였다. 옛 기록의 대기 칸 펫도 불러올 때(normalized) 여기서 같이 정리된다.
        var raising = Array(ranked.prefix(raisingLimit))
        if result.current == nil, !raising.isEmpty {
            result.current = raising.remove(at: raising.firstIndex { $0.id == shownID } ?? 0)
        }
        result.resting = raising
        let overflow = ranked.dropFirst(raisingLimit).map(\.id)
        var dropped = overflow
        result.waiting = nil
        result.collection = records.values.filter(\.isGrown).sorted {
            if $0.adoptedAt != $1.adoptedAt { return $0.adoptedAt < $1.adoptedAt }
            return $0.id.uuidString < $1.id.uuidString
        }
        result.doorEgg = result.current == nil ? nil : [preferred.doorEgg, other.doorEgg].compactMap { $0 }.first {
            !ownedIDs.contains($0.id) && retained($0)
        }
        // 자리가 꽉 찼으면 문 앞 알은 지나간다(EOLLA-45). 예전 버전이 남긴 기록과 합친 결과도 같다.
        let raisingCount = (result.current?.isGrown == false ? 1 : 0) + (result.resting?.count ?? 0)
        if let egg = result.doorEgg, raisingCount >= raisingLimit {
            result.doorEgg = nil
            dropped.append(egg.id)
        }
        // 아이템(EOLLA-292)은 두 쪽을 모두 남긴다(SavedItems.merged). 지금은 따로 둔 키로 오가지만, 개발 중 기록처럼 펫 기록 안에 든 것도 같이 합친다.
        SavedItems.merged(SavedItems(local), SavedItems(remote)).apply(to: &result)
        // 넘쳐 지운 펫이 보물상자에서 나온 알이면 그 상자를 돌려준다(EOLLA-295). 두 Mac이 같은 결과를 내므로 돌려준 기록도 같다.
        if !overflow.isEmpty, let uses = result.consumableUses {
            let gone = Set(overflow)
            let back = uses.filter { $0.pet.map(gone.contains) == true }.map(\.id)
            if !back.isEmpty { result.refundedUses = Set((result.refundedUses ?? []) + back).sorted() }
        }
        // 지운 펫과 지나간 알의 ID를 남겨, 아직 가진 다른 Mac과 다시 합쳐도 되살아나지 않게 한다.
        if !dropped.isEmpty {
            result.removedPetIDs = removed.union(dropped).sorted { $0.uuidString < $1.uuidString }
            result.legacyResetAt = cutoff
        }
        return result
    }

    func tick(keyCount: UInt32? = nil) {
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = max(0, min(now - lastTick, 5))
        lastTick = now
        // 입은 아이템의 기한이 지나는 순간 장면이 바로 벗기도록 알린다(EOLLA-292). 기한은 이 기기 시계로 센다.
        let outfitsNow = sceneOutfits
        if outfitsNow != lastSceneOutfits { lastSceneOutfits = outfitsNow; objectWillChange.send() }
        if !sleeping, !sessionLocked, lockedAt == nil, current?.stage != .egg, current != nil { pendingCare += elapsed }
        refreshCraving()
        checkGuide()
        checkCareReminder(now)
        // 성장 멈춤은 디버그 창을 열 수 있는 빌드에서만 듣는다. App Store판으로 바꿔 깔면 평소처럼 자란다.
        let growing = !(debugHoldGrowth && DebugAccess.shared.allowed)
        if growing, !sleeping, let pet = current, !pet.isEggWaiting {
            pendingGrowth += elapsed
            var seconds = pet.activeSeconds + pendingGrowth
            if pet.hatched == false { seconds = min(seconds, PetRecord.hatchSeconds) }
            // 알의 금, 부화 대기, 단계, 자라는 순간처럼 화면이 달라지는 경계를 넘을 때만 바로 옮긴다.
            let passed = { (value: Double) in Self.milestones.filter { value >= $0 }.count }
            var live = passed(seconds) != passed(pet.activeSeconds)
            live = live || debugLive
            if live { flushGrowth() }
        }
        // 같은 틱의 입력으로 수면과 노트북을 함께 판단한다.
        let canWork = habitat.preferences.workAlong != false && isVisible && !hatching && current.map { $0.stage != .egg } == true
        if canWork && debugWork == nil {
            typing.sample(keyCount ?? TypingMeter.keyCount, at: now)
        } else {
            typing.reset()
        }
        let wantsWork = canWork && meal == nil && !petting && now >= workRestUntil
            && typing.quietSeconds(at: now) < TypingMeter.thinkAfter
            && (work != nil || typing.keys(in: TypingMeter.window) >= TypingMeter.startKeys)
        if greeting, Date() > max(reactionUntil, bubbleUntil) { greeting = false }
        if Date() > reactionUntil {
            if restingRub && !petting && now - lastRubAt > 0.5 {
                restingRub = false
                idleBeforeRub = 0
            }
            let inputIdle = Self.idleSeconds
            // 문지른 마우스 이동도 시스템의 무입력 시간을 0으로 돌린다. 다른 입력이 들어올 때까지만 잠들기 전 시간을 잇는다.
            if (mood != .asleep && mood != .sleepy) || inputIdle + 0.15 < now - lastRubAt {
                idleBeforeRub = 0
            }
            lastMoodIdle = inputIdle + idleBeforeRub
            let idle = sleepSimulation.map { Double($0.idleSeconds) } ?? lastMoodIdle
            let thermal = ProcessInfo.processInfo.thermalState
            // 사용자가 컴퓨터를 쓰는 동안은 밤에도 깨어 있다. 입력이 3분 없으면 꾸벅 졸고 10분 없으면 웅크려 푹 잔다.
            // 밤(23시부터 6시)에는 더 빨리 잠든다: 1분이면 졸고 3분이면 푹 잔다.
            // 순서: 컴퓨터 발열, 잠, 바깥 날씨. 날씨 반응은 깨어 있을 때만 보인다.
            let limits = sleepSimulation?.limits ?? (sleepIsNight ? SleepLimits.night : .day)
            // 배터리가 낮으면(전원 없이 15% 이하) 깨어 있어도 꾸벅 존다.
            var next: PetMood
            if thermal == .serious || thermal == .critical {
                next = .warm
                sleepReason = "발열 반응 중"
            } else if idle > Double(limits.sleep) {
                next = .asleep
                sleepReason = "무입력 시간이 잠 기준을 넘음"
            } else if idle > Double(limits.doze) {
                next = .sleepy
                sleepReason = "무입력 시간이 졸기 기준을 넘음"
            } else if wantsWork {
                next = Self.mood(for: weather)
                sleepReason = "함께 타이핑 중"
            } else if sleepBatteryIsLow {
                next = .sleepy
                sleepReason = "배터리 \(sleepSimulation?.lowBattery ?? PetBattery.low)% 이하, 전원 미연결"
            } else {
                next = Self.mood(for: weather)
                sleepReason = "수면 조건에 해당하지 않음"
            }
            // 낮잠. 깨어 있을 차례이고 알이 아닐 때만 든다. 처음 20초는 꾸벅 졸다가 웅크려 푹 잔다.
            let date = Date()
            let awake = next != .warm && next != .asleep && next != .sleepy
            if wantsWork && next != .sleepy && next != .asleep { napUntil = .distantPast }
            if awake, sleepSimulation?.allowNaps != false, let pet = current, pet.stage != .egg {
                if date >= nextNap, work != nil || wantsWork {
                    // 같이 일하는 동안은 낮잠을 5분 뒤로 미룬다.
                    nextNap = date.addingTimeInterval(300)
                } else if date >= nextNap {
                    napFrom = date
                    napUntil = date.addingTimeInterval(.random(in: 180...360))
                    nextNap = napUntil.addingTimeInterval(.random(in: 1500...2700))
                }
                if date < napUntil {
                    next = date.timeIntervalSince(napFrom) < 20 ? .sleepy : .asleep
                    sleepReason = "낮잠 시간"
                }
            }
            if restingRub, petting || now - lastRubAt < 0.5,
               mood == .sleepy || mood == .asleep {
                next = mood
                sleepReason = "쓰다듬는 동안 수면 유지"
            }
            if mood == .asleep, next != .asleep { wokeAt = date }
            if mood != next { mood = next }
        } else {
            sleepReason = "다른 동작이나 디버그 기분 유지 중"
            // 인사, 들기, 먹이 같은 반응이 시작되면 낮잠에서 깬다.
            if napUntil > Date() { napUntil = .distantPast }
        }
        updateBattery(now)
        updateWork(now, canWork: canWork)
        updateRendering()
        // 저장은 1분마다 한다. 저장할 때마다 관찰하는 화면이 다시 계산되므로 15초에서 늘렸다(출시 전 최적화, 2026-11-17).
        // 잠자기, 종료, 먹이, 단계 변화 같은 순간에는 따로 바로 저장한다. iCloud는 잦은 쓰기를 제한하므로 15분 간격으로만 올린다.
        // 5분이면 Mac이 깨어 있는 내내 하루 최대 288번 올렸다. 중요한 순간은 따로 바로 올리므로 늘려도 잃는 것이 거의 없다(출시 전 점검, 2026-11-18).
        if now - lastSave >= 60 {
            save(toCloud: now - lastCloudSave >= 900)
            lastSave = now
        }
    }

    // 맥북 규칙(TypingMeter의 숫자). 1초마다 부른다.
    // 밤, 졸거나 잘 때, 들려 있을 때, 먹는 중, 알, 숨긴 동안에는 꺼내지 않고, 꺼내 둔 맥북도 넣는다. 알과 숨긴 동안에는 키 횟수도 읽지 않는다.
    private func updateWork(_ now: Double, canWork: Bool) {
        guard canWork else {
            if work != nil {
                workRestUntil = now + TypingMeter.restAfterClose
                work = nil
            }
            return
        }
        let calm: Set<PetMood> = [.idle, .happy, .warm, .rainy, .snowy, .cold]
        // 밤(23시에서 6시)에도 꺼낸다. 밤에 일하는 사람 옆에서도 같이 친다(FB-21, 2026-12-03 사용자 결정).
        var able = meal == nil && calm.contains(mood) && (!isNapping || sleepSimulation?.allowNaps == false)
        if let forced = debugWork {
            let next = able ? forced : nil
            if work != next { work = next }
            return
        }
        let quiet = typing.quietSeconds(at: now)
        var next: PetWork?
        if work == nil {
            // 쓰다듬는 중에는 새로 꺼내지 않는다. 이미 꺼낸 맥북은 쓰다듬어도 그대로 둔다(FB-21).
            guard able, !petting, now >= workRestUntil, quiet < TypingMeter.thinkAfter, typing.keys(in: TypingMeter.window) >= TypingMeter.startKeys else { return }
            nextBreak = now + .random(in: TypingMeter.breakEvery)
            next = .typing
        } else {
            if quiet >= TypingMeter.closeAfter { able = false }
            if !able {
                // 들려서 내려놓은 맥북은 1분 쉬지 않는다. 놓은 뒤에도 키를 치고 있으면 바로 다시 꺼낸다.
                // 전에는 덮기와 같이 1분을 쉬어서, 꼬리를 떨어뜨리려고 흔든 도마뱀이 꼬리가 다시 자랄 때까지 맥북을 안 하는 것처럼 보였다(FB-22, EOLLA-271).
                if mood != .held && mood != .sleepy && mood != .asleep { workRestUntil = now + TypingMeter.restAfterClose }
                work = nil
                return
            }
            if now < breakUntil {
                next = .thinking
            } else if now >= nextBreak {
                // 쉬는 동작은 화면 보며 갸웃이다. 기지개는 어색해 보여 뺐다(FB-21).
                breakUntil = now + .random(in: TypingMeter.breakFor)
                nextBreak = now + .random(in: TypingMeter.breakEvery)
                next = .thinking
            } else if quiet >= TypingMeter.thinkAfter {
                next = .thinking
            } else {
                next = typing.keys(in: 30) >= TypingMeter.fastKeys ? .fast : .typing
            }
        }
        if work != next { work = next }
    }

    static func mood(for weather: PetWeather?) -> PetMood {
        switch weather {
        case .rain: .rainy
        case .snow: .snowy
        case .cold: .cold
        case .hot: .warm
        case nil: .idle
        }
    }

    // 마지막 키보드나 마우스 입력 이후 지난 초. 모든 입력 종류(kCGAnyInputEventType)를 본다.
    // `.null`을 넘기면 입력이 아니라 null 이벤트 이후 시간이 와서 늘 수 시간으로 나온다.
    static var idleSeconds: Double {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }

    func stop() {
        careRequest?.cancel()
        careRequest = nil
        for observer in lockObservers { DistributedNotificationCenter.default().removeObserver(observer) }
        lockObservers.removeAll()
        desktop?.stop()
        weatherWatcher?.stop()
        timer?.invalidate()
        timer = nil
        for observer in observers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        observers.removeAll()
        if let cloudObserver { NotificationCenter.default.removeObserver(cloudObserver) }
        cloudObserver = nil
        save()
    }

    // 디버그 패널(Cmd+D) 전용. 개발 빌드와 TestFlight에서만 열린다(DebugAccess).
    @Published var debugBounds = false
    // 디버그 패널이 열려 있는 동안은 성장 시간을 매초 기록에 옮겨 시계가 흐르는 것을 보여 준다.
    var debugLive = false
    // 관리자: 지금 단계에 머물게 성장을 멈춘다(원하는 모습으로 계속 키우기). 껐다 켜도 남는다.
    @Published var debugHoldGrowth = UserDefaults.standard.bool(forKey: "debugHoldGrowth") {
        didSet { UserDefaults.standard.set(debugHoldGrowth, forKey: "debugHoldGrowth") }
    }
    static let stageStarts: [(name: String, seconds: Double)] = PetStage.allCases.map { stage in
        (stage.title, stage.start)
    }

    // 디버그로 시간을 처음 바꾸기 직전의 기록. "원래대로"로 되돌린다.
    @Published private(set) var debugBackup: (seconds: Double, hatched: Bool?)?

    func debugRestore() {
        guard let backup = debugBackup else { return }
        pendingGrowth = 0
        debugBackup = nil
        hatching = false
        habitat.current?.activeSeconds = backup.seconds
        habitat.current?.hatched = backup.hatched
        save(toCloud: false)
    }

    // 버그 제보에 붙이기 좋게 지금 상태를 한 덩어리 글로 만든다.
    var debugSnapshot: String {
        let pet = current
        return [
            "model: \(modelID)", "species: \(pet?.species ?? "-")", "rare: \(pet?.isRare ?? false)",
            "activeSeconds: \(Int(pet?.activeSeconds ?? 0))", "hatched: \(pet?.hatched.map(String.init) ?? "nil")",
            "eggPhase: \(eggPhase?.rawValue ?? "-")", "mood: \(mood.rawValue)", "walking: \(walking)", "weather: \(weather?.rawValue ?? "-") (\(String(describing: weatherAccess)))", "meal: \(meal.map { "\($0.food) \($0.reaction.rawValue)" } ?? "-")", "work: \(work?.rawValue ?? "-") (keys/min \(typing.keys(in: 60)))", "petting: \(petting)", "battery: \(battery.map { "\($0.level)% \($0.onPower ? "power" : "battery")" } ?? "-")",
            "meals: \(pet?.meals?.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ") ?? "-")", "color: \(color)",
            "thermal: \(ProcessInfo.processInfo.thermalState.rawValue)", "reducedMotion: \(reducedMotion)"
        ].joined(separator: "\n")
    }

    // 실제 성장 기록을 바꾼다. 깨지 않은 알은 30분을 넘기지 않는다.
    func debugAdvance(_ seconds: Double) {
        flushGrowth()
        guard let pet = current else { return }
        var next = pet.activeSeconds + seconds
        if pet.hatched == false { next = min(next, PetRecord.hatchSeconds) }
        // 문 앞 알도 평소처럼 찾아오게 성장 시간으로 더한다.
        if pet.hatched != false { addGrowth(next - pet.activeSeconds); save(); desktop?.sync(); return }
        debugSetAge(next, hatched: pet.hatched)
    }

    // 단계의 시작 시각으로 옮긴다. 알 단계와 "알 30분"은 깨지 않은 알, 그 밖은 깬 것으로 둔다.
    func debugSetAge(_ seconds: Double, hatched: Bool? = nil) {
        flushGrowth()
        guard let pet = current else { return }
        if debugBackup == nil { debugBackup = (pet.activeSeconds, pet.hatched) }
        hatching = false
        habitat.current?.activeSeconds = max(0, seconds)
        habitat.current?.hatched = hatched ?? (seconds >= PetRecord.hatchSeconds + 1)
        habitat.updatedAt = Date()
        save(toCloud: false)
    }

    func debugMood(_ next: PetMood) {
        reactionUntil = Date().addingTimeInterval(5)
        greeting = false
        mood = next
    }

    func debugCelebrate() { celebration += 1 }

    // 튜토리얼(디버그 창 동작 탭). 띄우기는 본 기록과 상관없이 바로 띄우고, 기록 지우기는 다음 1.5초 뒤에 저절로 뜨게 한다.
    func debugGuide() { beginGuide(.debug) }
    func debugForgetGuide() {
        habitat.preferences.guideSeen = nil
        save(toCloud: false)
    }

    // 관리자(디버그 창 "관리자" 칸): 지금 친구의 종을 바로 바꾼다. 유료 품종도 사지 않고 고를 수 있다.
    // 성장 시간, 이름은 그대로 두고, 색은 새 종의 색으로 맞춘다. 개발 빌드와 TestFlight에서만 쓴다.
    func debugSetSpecies(_ id: String) {
        flushGrowth()
        guard current != nil, let family = PetContent.family(of: id) else { return }
        habitat.current?.species = id
        habitat.current?.family = family.id
        habitat.current?.color = PetContent.resolveColor(species: id, current?.color ?? "")
        habitat.updatedAt = Date()
        save(toCloud: false)
        desktop?.sync()
    }

    // 개발하며 생긴 펫을 지운다(디버그 창 관리자 탭). 나와 있는 펫은 지우지 않는다. 사용자 화면에는 지우는 기능이 없다(펫은 사라지지 않는다, EOLLA-35).
    // 지운 ID를 남긴다. 전에는 남기지 않아 iCloud로 다른 Mac의 기록과 합치면 되살아났다(2026-11-30).
    func debugRemovePet(_ id: UUID) {
        guard canPersist, current?.id != id else { return }
        habitat.resting = resting.filter { $0.id != id }
        habitat.collection.removeAll { $0.id == id }
        markRemoved([id], released: true)
        habitat.updatedAt = Date()
        save()
    }

    // 지운 펫의 ID를 남겨 다른 Mac의 기록과 합칠 때 되살아나지 않게 한다(merged의 retained). 재설정과 디버그 펫 지우기가 같이 쓴다.
    // removedPetIDs가 처음 생기면 예전 재설정 기준이 resetAt에서 legacyResetAt으로 넘어가므로(resetCutoff), 먼저 지금 기준을 옮겨 둔다.
    // released가 true면 사용자가 직접 지운 것이다. releasedPets에도 남겨 그 가운데 보물상자 알의 상자를 돌려주지 않게 한다(reconcileChestEggs).
    private func markRemoved(_ ids: [UUID], released: Bool = false) {
        habitat.legacyResetAt = habitat.resetCutoff
        habitat.removedPetIDs = Set((habitat.removedPetIDs ?? []) + ids).sorted { $0.uuidString < $1.uuidString }
        guard released, !ids.isEmpty else { return }
        // 상자 알만 고르지 않고 지운 펫을 모두 적는다. 상자를 연 기록이 iCloud로 아직 오지 않았어도 나중에 상자를 돌려주지 않는다(EOLLA-300).
        let names = ids.map(\.uuidString)
        guard canEditItems else {
            // 아이템 기록이 잠겼으면(더 새 버전이 쓴 기록) 이 Mac에 따로 적어 두고, 아이템을 다시 바꿀 수 있을 때 옮긴다(applyPendingReleased).
            let pending = defaults.stringArray(forKey: Self.pendingReleasedKey) ?? []
            defaults.set(Array(Set(pending + names)).sorted(), forKey: Self.pendingReleasedKey)
            return
        }
        habitat.releasedPets = Set((habitat.releasedPets ?? []) + names).sorted()
    }

    // 아이템 기록이 잠겨 있던 동안 사용자가 지운 펫(markRemoved)을 releasedPets로 옮긴다. 상자 돌려주기(reconcileChestEggs)보다 먼저 한다.
    private static let pendingReleasedKey = "eolla.items.pendingReleased"
    private func applyPendingReleased() {
        guard canEditItems, let pending = defaults.stringArray(forKey: Self.pendingReleasedKey), !pending.isEmpty else { return }
        habitat.releasedPets = Set((habitat.releasedPets ?? []) + pending).sorted()
        habitat.updatedAt = Date()
        defaults.removeObject(forKey: Self.pendingReleasedKey)
    }

    // 관리자: 문 앞에 알을 바로 부른다(이미 있으면 새 알로 바꾼다).
    func debugDoorEgg() {
        let species = drawSpecies()
        habitat.doorEgg = PetRecord(species: species, color: PetContent.randomColor(species: species), name: Self.randomNames.randomElement(), family: PetContent.family(of: species)?.id ?? PetContent.defaultFamily)
        habitat.doorEgg?.lucky = Self.isLucky(species, bought: false)
        habitat.updatedAt = Date()
        save(toCloud: false)
    }

    // 관리자: 특별 무늬(금빛)를 켜고 끈다.
    func debugToggleRare() {
        habitat.current?.isRare.toggle()
        habitat.updatedAt = Date()
        save(toCloud: false)
        desktop?.sync()
    }

    // 쓰다듬기를 3초 동안 흉내 낸다.
    func debugPet() {
        restingRub = mood == .sleepy || mood == .asleep
        petting = true
        greeting = false
        lastRubAt = ProcessInfo.processInfo.systemUptime + 2.1
        finishPettingLater()
    }

    // 배터리 상태를 흉내 낸다. 다음 배터리 읽기(5초 뒤)가 오면 실제 값으로 돌아간다.
    func debugBattery(level: Int, onPower: Bool) {
        let next = PetBattery.Reading(level: level, onPower: onPower)
        let plugged = battery.map { !$0.onPower && onPower } == true
        battery = next
        lastBatteryCheck = ProcessInfo.processInfo.systemUptime + 25
        reactionUntil = .distantPast
        // 반기기는 기분을 되돌린 뒤에 건다. 앞에서 걸면 바로 뒤의 reactionUntil이 지워 말풍선이 뜨지 않았다(2026-11-30 VM 점검).
        if plugged { cheer([String(localized: "힘이 나요!"), "\u{26A1}\u{FE0F}"]) }
        tick()
    }

    func debugHop() {
        menuBarHops += 1
        objectWillChange.send()
    }

    // 맥북을 바로 꺼내 정한 모습으로 둔다. nil이면 실제 타이핑 규칙으로 돌아간다.
    @Published var debugWork: PetWork? {
        didSet { if debugWork == nil { work = nil; workRestUntil = 0 } }
    }
    // 디버그 패널에 띄우는 타이핑 숫자: 최근 1분, 3분, 30초 키 수와 마지막 키 이후 초.
    var debugTyping: (minute: Int, three: Int, half: Int, quiet: Double) {
        (typing.keys(in: 60), typing.keys(in: TypingMeter.window), typing.keys(in: 30), typing.quietSeconds(at: ProcessInfo.processInfo.systemUptime))
    }

    // 낮잠을 바로 재우거나 깨운다.
    var isNapping: Bool { Date() < napUntil }
    func debugNap() {
        reactionUntil = .distantPast
        if isNapping {
            napUntil = .distantPast
        } else {
            napFrom = Date()
            napUntil = Date().addingTimeInterval(240)
        }
    }

    // 바깥 날씨를 바꾼다. 다음 날씨 받기(30분마다)가 오면 실제 날씨로 돌아간다.
    func debugWeather(_ next: PetWeather?) {
        weather = next
        reactionUntil = .distantPast
        tick()
    }

    // 설정 화면의 위치 권한 안내를 실제 권한과 상관없이 바꿔 본다. 다음 위치 받기가 오면 실제 상태로 돌아간다.
    func debugLocation(_ access: LocationAccess) {
        weatherAccess = access
    }

    // 돌봄 게이지를 원하는 값으로 맞춘다. nil은 그대로 둔다.
    func debugCare(fullness: Int? = nil, hydration: Int? = nil) {
        guard current != nil else { return }
        flushGrowth()
        var care = habitat.current?.care ?? PetCareState()
        if let fullness {
            care.hunger.elapsed = Double(100 - fullness) / 100 * Double(snackReminderHours) * 3600
            care.hunger.remindedAt = 0
        }
        if let hydration {
            care.thirst.elapsed = Double(100 - hydration) / 100 * Double(waterReminderHours) * 3600
            care.thirst.remindedAt = 0
        }
        habitat.current?.care = care
        refreshCraving()
    }

    // 알림 결과를 디버그 패널에 보여 준다.
    @Published private(set) var debugNotice = ""

    // 돌봄 알림을 조건과 상관없이 바로 보낸다. 권한을 아직 답하지 않았으면 먼저 묻는다.
    func debugNotify(hunger: Bool, thirst: Bool) {
        let name = current?.name ?? String(localized: "Eolla")
        debugNotice = "보내는 중"
        Task {
            await PetCareNotifications.shared.authorizeIfNeeded()
            let sent = await PetCareNotifications.shared.send(name: name, hunger: hunger, thirst: thirst)
            debugNotice = sent ? "보냄" : PetCareNotifications.shared.denied ? "권한 거절됨" : "보내지 못함"
        }
    }

    // 실제 규칙대로 확인한다: 두 게이지를 0%로 만들고 1분 간격 제한을 풀어 바로 확인한다.
    // 돌봄 알림 설정이 꺼져 있거나 숨긴 중, 자는 중, 먹는 중, 알이면 규칙대로 나가지 않는다.
    func debugCareDue() {
        debugCare(fullness: 0, hydration: 0)
        lastCareAttempt = -60
        debugNotice = habitat.preferences.careReminders == false ? "돌봄 알림이 꺼져 있음" : petShown ? "규칙 확인함" : "펫이 숨어 있어 보내지 않음"
        checkCareReminder(ProcessInfo.processInfo.systemUptime)
    }

    // 아이템을 서버 없이 바로 받는다(EOLLA-292). seconds가 nil이면 무기한이다. 기한이 지나는 순간을 보려고 1분짜리도 준다.
    func debugGrantOutfit(_ item: String, seconds: TimeInterval?) {
        let now = Date()
        receive(PetGrant(id: "debug-\(UUID().uuidString.lowercased())", item: item, kind: .outfit, count: 1, receivedAt: now,
                         expiresAt: seconds.map { now.addingTimeInterval($0) }, source: "debug"))
    }

    // 디버그 패널: 자라는 펫 자리가 셋이 될 때까지 쉬는 알을 넣는다. 보물상자를 열 수 없는 경우를 본다.
    func debugFillRaising() {
        while raisingCount < Self.raisingLimit {
            let species = drawSpecies(allowPaid: false)
            habitat.resting = resting + [PetRecord(species: species, color: PetContent.randomColor(species: species), name: Self.randomNames.randomElement(),
                                                   family: PetContent.family(of: species)?.id ?? PetContent.defaultFamily)]
        }
        habitat.updatedAt = Date()
        save()
    }

    // 디버그 패널: 커스텀 보물상자를 서버에서 받은 것처럼 정의와 함께 넣는다.
    func debugGrantConsumable(_ item: String, count: Int) {
        receive(PetGrant(id: "debug-\(UUID().uuidString.lowercased())", item: item, kind: .consumable, count: count, receivedAt: Date(),
                         expiresAt: nil, source: "debug"))
    }

    // 치장 기록 하나를 지금 끝나게 한다(기한 지난 모습 확인).
    func debugExpireOutfit(record id: String) {
        debugEditOutfit(id) { _ in Date().addingTimeInterval(-1) }
    }

    // 치장 기록 하나의 남은 기간을 seconds만큼 늘리거나 줄인다. 무기한 기록은 지금부터 센다. 기한이 지난 기록도 지금부터 센다.
    func debugShiftOutfit(record id: String, by seconds: TimeInterval) {
        debugEditOutfit(id) { end in max(end ?? Date(), Date()).addingTimeInterval(seconds) }
    }

    func debugMakeOutfitPermanent(record id: String) {
        debugEditOutfit(id) { _ in nil }
    }

    private func debugEditOutfit(_ id: String, _ end: (Date?) -> Date?) {
        habitat.outfits = ownedOutfits.map {
            $0.id == id ? PetOwnedOutfit(id: $0.id, item: $0.item, receivedAt: $0.receivedAt, expiresAt: end($0.expiresAt), name: $0.name, description: $0.description, source: $0.source, message: $0.message) : $0
        }
        habitat.updatedAt = Date()
        save()
    }

    // 선물 받는 번호를 지운다. 다음에 아이템 화면을 열면 새로 만든다.
    func debugResetGiftID() {
        habitat.giftID = nil
        habitat.giftIDs = nil
        habitat.updatedAt = Date()
        save()
    }

    // 받은 아이템, 쓴 기록, 지운 기록, 숨기기, 입은 아이템과 크기를 모두 비운다.
    func debugClearOutfits() {
        habitat.outfits = nil
        habitat.consumables = nil
        habitat.consumableUses = nil
        habitat.refundedUses = nil
        habitat.releasedPets = nil
        habitat.removedItems = nil
        habitat.itemFlags = nil
        habitat.current?.itemSizes = nil
        let now = Date()
        for slot in habitat.current?.worn?.keys.sorted() ?? [] { habitat.current?.setWorn(slot, nil, at: now) }
        habitat.updatedAt = Date()
        save()
    }

    // 함께한 시간 문구를 보려고 만난 시각을 앞당긴다.
    func debugMeetEarlier(_ seconds: TimeInterval) {
        habitat.current?.adoptedAt.addTimeInterval(-seconds)
        habitat.current?.hatchedAt?.addTimeInterval(-seconds)
    }

    // 저장된 선택을 지워 날씨, 돌봄 알림, 함께 일하기를 기본값(켜짐)으로 되돌린다.
    func debugResetDefaults() {
        updatePreferences { $0.weather = nil; $0.careReminders = nil; $0.workAlong = nil }
        startOutside()
    }

    // 배부름을 비워 바로 다시 먹게 한다.
    func debugResetFull() { recentSnacks.removeAll() }
    var debugSnackCount: Int { recentSnacks.filter { Date().timeIntervalSince($0) <= Self.fullWindow }.count }
}
