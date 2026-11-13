import Foundation

// 성장 단계: 알, 아기, 꼬마, 어른(docs/eolla-rules.md 2절). 앱을 켜 둔 누적 시간으로 정해지고 모든 종족이 같은 기준을 쓴다.
// 단계는 저장하지 않고 누적 시간에서 매번 계산하므로, 단계를 바꿔도 옛 저장 데이터를 옮길 필요가 없다.
// 종은 어른이 될 때 드러난다(revealsSpecies). 어른이 마지막 단계이고, 그 뒤로 새 친구를 맞을 수 있다.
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
    var revealsSpecies: Bool { self >= .grown }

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

    // 저장된 종 id를 지금 쓰는 종 id로. 없앤 종이면 이어받을 종을 돌려준다.
    func current(_ species: String) -> String { retired?[species] ?? species }

    func modelID(stage: PetStage, species: String) -> String {
        (models[stage.rawValue] ?? stage.rawValue).replacingOccurrences(of: "{species}", with: species)
    }

    func contains(_ species: String) -> Bool { self.species.contains { $0.id == species } }

    func speciesName(_ id: String) -> String? {
        species.first { $0.id == id }.map { PetContent.localized($0.name) }
    }

    // 아직 만나지 못한 종을 먼저, 그 안에서는 비중대로 뽑는다. 다 만났으면 전체에서 뽑는다.
    func draw(excluding met: Set<String>) -> String {
        let fresh = species.filter { !met.contains($0.id) }
        let pool = fresh.isEmpty ? species : fresh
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

    static func find(_ id: String) -> PetFood? { all.first { $0.id == id } }

    // 종족이 먹는 음식을 종족 파일에 적힌 순서대로 돌려준다.
    static func menu(family: String?, kind: Kind? = nil) -> [PetFood] {
        (PetContent.family(family)?.diet?.eats ?? []).compactMap(find).filter { kind == nil || $0.kind == kind }
    }
}

enum PetContent {
    static let defaultFamily = "lizard"

    static let families: [PetFamily] = {
        let urls = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? []
        return urls.filter { $0.lastPathComponent.hasSuffix(".family.json") }
            .compactMap { try? JSONDecoder().decode(PetFamily.self, from: Data(contentsOf: $0)) }
            .sorted { $0.id < $1.id }
    }()

    static func family(_ id: String?) -> PetFamily? {
        families.first { $0.id == (id ?? defaultFamily) }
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

    // 지금 언어의 이름. 없으면 영어, 그것도 없으면 아무 이름이나.
    static func localized(_ names: [String: String]) -> String {
        let language = Locale.current.language.languageCode?.identifier ?? "en"
        return names[language] ?? names["en"] ?? names.values.first ?? ""
    }
}
