import Foundation
import AppKit

// 성장 단계: 알, 아기, 꼬마, 어른(docs/eolla-rules.md 2절). 앱을 켜 둔 누적 시간으로 정해지고 모든 종족이 같은 기준을 쓴다.
// 단계는 저장하지 않고 누적 시간에서 매번 계산하므로, 단계를 바꿔도 옛 저장 데이터를 옮길 필요가 없다.
// 종은 아기부터 드러난다(revealsSpecies, EOLLA-26). 알은 모든 종이 같은 모델이라 숨긴다. 어른이 마지막 단계이고, 그 뒤로 새 친구를 맞을 수 있다.
enum PetStage: String, CaseIterable, Comparable {
    case egg, baby, little, grown

    static func < (lhs: PetStage, rhs: PetStage) -> Bool { lhs.start < rhs.start }

    // 각 단계가 시작되는 누적 시간(초). 30분, 9시간, 27시간.
    var start: Double {
        switch self {
        case .egg: 0
        case .baby: 1800
        case .little: 32400
        case .grown: 97200
        }
    }

    // 화면에 쓰는 단계 이름.
    var title: String {
        switch self {
        case .egg: String(localized: "알")
        case .baby: String(localized: "아기")
        case .little: String(localized: "꼬마")
        case .grown: String(localized: "어른")
        }
    }

    // 이 단계부터 종(볏도마뱀붙이, 치즈 고양이 등)이 드러난다. 그 전에는 종족 이름(도마뱀)만 보인다.
    var revealsSpecies: Bool { self >= .baby }

    init(activeSeconds: Double) {
        self = Self.allCases.last { activeSeconds >= $0.start } ?? .egg
    }
}

// 종족 하나(도마뱀, 고양이 등)의 데이터. 앱 번들의 `<종족>.family.json`에서 읽는다.
// 새 종족은 이 파일과 모델 데이터만 더하면 되고 Swift 코드는 바꾸지 않는다(docs/feature-species-and-poses.md).
struct PetFamily: Decodable {
    struct Species: Decodable {
        let id: String
        let name: [String: String]
        // 태어날 확률의 비중. 모두 같으면 같은 확률이다.
        let weight: Double
        // 이 종의 털색(몸색) 몇 가지. 펫 색은 분양 때 이 안에서 무작위로 정해지고 알부터 어른까지 그대로다(docs/eolla-rules.md 6절).
        // coat는 색 역할별 RRGGBB이고 body만 꼭 있다. 나머지(배, 무늬, 얼룩, 발)는 몸색에서 만든다(PetTint).
        struct Color: Decodable {
            let id: String
            let name: [String: String]
            let coat: [String: String]
        }
        let colors: [Color]?
        // 유료 품종의 App Store 상품 id. 있으면 유료 품종이다. 산 사람은 상점에서 골라 받고(BreedShop), 무료 알에서는 3% 확률로만 나온다.
        let product: String?

        var paid: Bool { product != nil }
    }

    // 이 종족이 먹는 음식(foods.json의 id)과 종마다 좋아하는 음식 하나. docs/feature-feeding.md
    struct Diet: Decodable {
        let eats: [String]
        let favorites: [String: String]?
    }

    let id: String
    // 파충류, 포유류 같은 분류. 피그마 pet 페이지의 가장 큰 섹션과 같다.
    let `class`: String
    let name: [String: String]
    // 단계별 모델 이름. {species}는 종 이름으로 바뀐다. 예: "grown-{species}"
    let models: [String: String]
    let species: [Species]
    // 없앤 종을 남은 종으로 옮기는 표(없앤 종 id: 이어받을 종 id). 2026-11-13에 다섯 종을 두 종으로 줄이며 생겼다.
    // 저장 데이터를 읽을 때 옮기므로, 없앤 종을 키우던 사람도 친구를 잃지 않는다.
    let retired: [String: String]?
    let diet: Diet?
    // 개발자 전용 종족(바다거북). 새 알 뽑기, 문 앞 알, 도감, 상점에는 나오지 않고 디버그 창의 관리자 칸에서만 고른다.
    let hidden: Bool?

    // 저장된 종 id를 지금 쓰는 종 id로. 없앤 종이면 이어받을 종을 돌려준다.
    func current(_ species: String) -> String { retired?[species] ?? species }

    func modelID(stage: PetStage, species: String) -> String {
        (models[stage.rawValue] ?? stage.rawValue).replacingOccurrences(of: "{species}", with: species)
    }

    func contains(_ species: String) -> Bool { self.species.contains { $0.id == species } }

    func speciesName(_ id: String) -> String? {
        species.first { $0.id == id }.map { PetContent.localized($0.name) }
    }

    // 무작위 알에서 나올 수 있는 종(무료 품종).
    var freeSpecies: [Species] { species.filter { !$0.paid } }

    // 무료 알에서 유료 품종이 나올 확률(docs/eolla-rules.md 7절, 사용자 결정 2026-11-18). 특별 무늬(5%)보다 드물게 둔다.
    static let paidChance = 0.03

    // 아직 만나지 못한 무료 종을 먼저, 그 안에서는 비중대로 뽑는다. 다 만났으면 무료 종 전체에서 뽑는다.
    // 유료 품종(3%)은 종족을 고르기 전에 PetContent.drawSpecies가 먼저 굴린다.
    func draw(excluding met: Set<String>) -> String {
        let free = freeSpecies
        let fresh = free.filter { !met.contains($0.id) }
        let pool = fresh.isEmpty ? free : fresh
        var pick = Double.random(in: 0..<max(pool.reduce(0) { $0 + $1.weight }, .leastNonzeroMagnitude))
        for item in pool {
            pick -= item.weight
            if pick < 0 { return item.id }
        }
        return pool[pool.count - 1].id
    }
}

// 음식 하나. 앱 번들의 foods.json에서 읽는다. 어느 종족이 먹는지는 종족 파일의 diet가 정한다.
struct PetFood: Decodable, Identifiable {
    enum Kind: String, Decodable { case snack, drink }

    let id: String
    let name: [String: String]
    let kind: Kind
    // food-models.json의 블록 모델 이름.
    let model: String

    var localizedName: String { PetContent.localized(name) }

    static let all: [PetFood] = {
        struct File: Decodable { let foods: [PetFood] }
        guard let url = Bundle.main.url(forResource: "foods", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else { return [] }
        return file.foods
    }()

    private static let index = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    static func find(_ id: String) -> PetFood? { index[id] }

    // 종족이 먹는 음식을 종족 파일에 적힌 순서대로 돌려준다.
    static func menu(family: String?, kind: Kind? = nil) -> [PetFood] {
        (PetContent.family(family)?.diet?.eats ?? []).compactMap(find).filter { kind == nil || $0.kind == kind }
    }
}

enum PetContent {
    static let defaultFamily = "lizard"

    // 번들의 모든 종족(숨긴 종족 포함). 기록을 읽고 모델과 색을 찾을 때 쓴다.
    static let allFamilies: [PetFamily] = {
        let urls = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? []
        return urls.filter { $0.lastPathComponent.hasSuffix(".family.json") }
            .compactMap { try? JSONDecoder().decode(PetFamily.self, from: Data(contentsOf: $0)) }
            .sorted { $0.id < $1.id }
    }()
    // 사용자에게 보이는 종족. 새 알, 도감, 상점은 이것만 쓴다(숨긴 개발자 전용 종족 제외).
    static let families: [PetFamily] = allFamilies.filter { $0.hidden != true }

    // 모델 이름과 먹이 메뉴를 고를 때마다(돌아다니는 동안에는 매 프레임) 찾으므로 사전으로 둔다.
    private static let familyIndex = Dictionary(allFamilies.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    private static let speciesIndex: [String: PetFamily] = {
        var index: [String: PetFamily] = [:]
        for family in allFamilies { for species in family.species where index[species.id] == nil { index[species.id] = family } }
        return index
    }()

    static func family(_ id: String?) -> PetFamily? { familyIndex[id ?? defaultFamily] }

    // 종 id로 종을 찾는다.
    static func species(_ id: String) -> PetFamily.Species? { family(of: id)?.species.first { $0.id == id } }

    // 종의 털색 하나. 모르는 색이면 첫 색.
    // 모든 종이 같이 쓰는 판타지 색(파랑, 보라, 분홍, 청록, 초록)과 나올 확률. 얼라의 정체성인 실제에 없는 색이고,
    // 예전 9색 팔레트의 진한 톤 그대로다(사용자 결정: 파스텔은 너무 흐림). 앱 번들의 colors.json에서 읽는다.
    private struct Fantasy: Decodable {
        struct Item: Decodable {
            let id: String
            let name: [String: String]
            // 예전 9색 팔레트의 색 이름. 몸색은 그 팔레트 색을 앱의 몸색 공식으로 칠한 진한 색이다.
            let palette: String
        }
        let fantasyChance: Double
        let fantasy: [Item]
    }
    private static let fantasy: Fantasy? = {
        guard let url = Bundle.main.url(forResource: "colors", withExtension: "json"), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Fantasy.self, from: data)
    }()
    // 분양 때 판타지 색이 나올 확률(colors.json의 fantasyChance, 20%). 도감의 확률 화면이 쓴다.
    static var fantasyChance: Double { fantasy?.fantasyChance ?? 0 }
    static let fantasyColors: [PetFamily.Species.Color] = (fantasy?.fantasy ?? []).map { item in
        let body = PetTint(item.palette).body.usingColorSpace(.sRGB) ?? .gray
        let hex = String(format: "%02X%02X%02X", Int(round(body.redComponent * 255)), Int(round(body.greenComponent * 255)), Int(round(body.blueComponent * 255)))
        return PetFamily.Species.Color(id: item.id, name: item.name, coat: ["body": hex])
    }

    // 종이 가질 수 있는 모든 색: 그 종의 실제 털색, 그다음 판타지 색. 털색이 없는 종(시험 종족)은 빈 목록.
    static func colors(species: String) -> [PetFamily.Species.Color] {
        guard let own = self.species(species)?.colors, !own.isEmpty else { return [] }
        return own + fantasyColors
    }

    // 종의 색 하나. 모르는 색이면 첫 털색.
    static func color(species: String, _ id: String) -> PetFamily.Species.Color? {
        let colors = colors(species: species)
        return colors.first { $0.id == id } ?? colors.first
    }

    // 분양 때 쓰는 무작위 색. 대부분은 그 종의 실제 털색이고, fantasyChance(20%)만큼 판타지 색이 나온다.
    // 털색이 없는 종이면 예전 9색 팔레트에서 뽑는다.
    static func randomColor(species: String) -> String {
        guard let own = self.species(species)?.colors, !own.isEmpty else { return PetPalette.random() }
        if let fantasy, !fantasy.fantasy.isEmpty, Double.random(in: 0..<1) < fantasy.fantasyChance { return fantasy.fantasy.randomElement()!.id }
        return own.randomElement()!.id
    }

    // 저장된 색을 지금 종의 색으로 맞춘다. 예전 9색 이름 중 판타지 색(파랑, 보라, 분홍, 청록, 초록)은 그대로 두고,
    // 나머지(주황, 노랑, 갈색, 회색)는 색상이 가장 가까운 실제 털색으로 옮긴다.
    static func resolveColor(species: String, _ id: String) -> String {
        let all = colors(species: species)
        guard let own = self.species(species)?.colors, !own.isEmpty else { return PetPalette.resolve(id) }
        if all.contains(where: { $0.id == id }) { return id }
        let legacy = PetPalette.resolve(id)
        if let match = fantasy?.fantasy.first(where: { $0.palette == legacy }) { return match.id }
        let target = PetPalette.color(id).usingColorSpace(.sRGB)?.hueComponent ?? 0
        func distance(_ c: PetFamily.Species.Color) -> CGFloat {
            guard let hex = c.coat["body"], let n = Int(hex, radix: 16) else { return 1 }
            let hue = NSColor(srgbRed: CGFloat((n >> 16) & 255) / 255, green: CGFloat((n >> 8) & 255) / 255, blue: CGFloat(n & 255) / 255, alpha: 1).hueComponent
            let d = abs(hue - target)
            return min(d, 1 - d)
        }
        return own.min { distance($0) < distance($1) }!.id
    }

    // 종 id로 종족을 찾는다. 종 id는 모든 종족에서 겹치지 않게 짓는다.
    static func family(of species: String) -> PetFamily? { speciesIndex[species] }

    // 새 알의 종. 아직 만나지 못한 종이 남은 종족 가운데 하나를 같은 확률로 고르고, 그 안에서 비중대로 뽑는다.
    // 종족마다 종 수가 달라도(도마뱀 둘, 고양이 셋) 종족끼리는 같은 확률로 찾아온다.
    // 그보다 먼저 3% 확률로 모든 종족의 유료 품종 가운데 하나를 같은 확률로 뽑는다. 종족을 고른 뒤에 굴리면 유료 품종이 없는 종족(도마뱀)이
    // 뽑혔을 때 기회가 사라져 안내한 3%보다 낮아진다(출시 전 점검, 2026-11-18). 무료 알에서 나온 유료 품종은 산 것으로 치지 않는다.
    static func drawSpecies(excluding met: Set<String>, allowPaid: Bool = true) -> String? {
        if allowPaid, Double.random(in: 0..<1) < PetFamily.paidChance,
           let lucky = families.flatMap({ $0.species.filter(\.paid) }).randomElement() { return lucky.id }
        let open = families.filter { family in family.freeSpecies.contains { !met.contains($0.id) } }
        return (open.isEmpty ? families : open).filter { !$0.freeSpecies.isEmpty }.randomElement()?.draw(excluding: met)
    }

    // 종족마다 지금 나올 확률. drawSpecies와 같은 순서로 계산한다: 유료(3%)가 아니면, 아직 못 만난 품종이 남은 종족 가운데
    // 하나를 같은 확률로 고른다. 새 알 확률 화면(PetOddsView)이 쓴다. 품종별로 보이면 한 종족의 남은 품종 하나만 크게 튀어
    // 헷갈려서 종족별로 묶었다(사용자 의견, 2026-11-20). 그 안에서 못 만난 품종이 먼저라는 것은 화면 설명이 말한다.
    static func familyOdds(excluding met: Set<String>) -> [(family: PetFamily, chance: Double)] {
        let free = 1 - (families.contains { $0.species.contains(where: \.paid) } ? PetFamily.paidChance : 0)
        let open = families.filter { family in family.freeSpecies.contains { !met.contains($0.id) } }
        let picked = (open.isEmpty ? families : open).filter { !$0.freeSpecies.isEmpty }
        return picked.map { ($0, free / Double(picked.count)) }
    }

    // 분류(class) 이름. 분류는 몇 개 안 되고 잘 바뀌지 않아 번역 문구로 둔다.
    static func className(_ id: String) -> String {
        switch id {
        case "reptile": String(localized: "파충류")
        case "mammal": String(localized: "포유류")
        case "bird": String(localized: "조류")
        case "fish": String(localized: "어류")
        default: id
        }
    }

    // 지금 화면 언어의 이름. 키는 AppLanguage의 rawValue(ko, en, ja, zh-Hans)다. 없으면 영어, 그것도 없으면 아무 이름이나.
    static func localized(_ names: [String: String]) -> String {
        names[AppLanguage.running.rawValue] ?? names["en"] ?? names.values.first ?? ""
    }

    // 짧은 낱말(상태, 종과 단계, 털색 이름)을 나열할 때의 구분자. 일본어와 중국어는 반각 쉼표 대신 "、"를 쓴다(2026-11-18).
    static var listSeparator: String { [.ja, .zhHans].contains(AppLanguage.running) ? "、" : ", " }

    // 소개 사이트(eolla-intro)는 언어마다 주소가 따로 있다. 앱 언어와 같은 언어의 페이지를 연다(2026-11-18).
    // 영어는 맨 앞(/), 나머지는 /ko/, /ja/, /zh-Hans/ 아래다. path는 "privacy/"처럼 끝에 /를 붙인다.
    static func site(_ path: String = "") -> URL {
        let prefix = switch AppLanguage.running {
        case .ko: "ko/"
        case .ja: "ja/"
        case .zhHans: "zh-Hans/"
        default: ""
        }
        return URL(string: "https://eolla.hidly.dev/\(prefix)\(path)")!
    }
}
