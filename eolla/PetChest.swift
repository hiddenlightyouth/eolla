import AppKit
import SceneKit
import SwiftUI

// 보물상자(EOLLA-295, docs/feature-chests.md). 이벤트 때 선물과 코드로 나눠 주는 소모 아이템이다. 열면 알 하나가 성장 중 자리에 들어온다.
// 상자마다 나오는 것(pool)과 확률을 데이터로 적는다. 번들 상자는 items.json의 consumables에, 관리자가 만든 커스텀 상자는 서버가 선물에 실어 보낸다.
// 확률은 앱이 이 정의에서 직접 계산해 아이템 칸의 설명 창(포인터를 올리면 뜸)에 그대로 보인다. 화면에 보이는 숫자와 실제 뽑기가 같은 함수(outcomes)를 쓴다.
//
// 정의 예:
// "chest": {
//   "pool": [{ "group": "paid", "weight": 1 }],          // 특별 품종 전체가 같은 확률
//   "goldenChance": 0.05,                                // 금빛 특별 무늬 확률. 비우면 보통 알과 같은 1/20
//   "colors": { "wood": "3B2A5C", "trim": "F2B632", "gem": "E2475A", "glow": "FFD66B" }
// }
// pool의 항목 하나는 종(species) 하나이거나, 종족(family)과 묶음(group: paid 특별 품종, free 일반 품종, all 전체)으로 고른 여러 종이다.
// 항목의 비중(weight, 기본 1)을 그 항목이 고른 종들이 똑같이 나눈다. colors를 적으면 그 털색만 나오고, 비우면 그 종의 털색이 같은 확률로 나온다.
// 이 버전이 모르는 종, 종족, 털색이 하나라도 있으면 확률이 달라지므로 상자를 열지 않고 "앱을 업데이트하면 열 수 있어요"를 보인다.
nonisolated struct PetChest: Codable, Equatable, Sendable {
    struct Entry: Codable, Equatable, Sendable {
        var species: String?
        var family: String?
        // "paid"(특별 품종), "free"(일반 품종), "all"(전체). 비우면 전체다.
        var group: String?
        var colors: [String]?
        var weight: Double?
    }

    var pool: [Entry]
    var goldenChance: Double?
    // 상자 색(RRGGBB): wood 몸통, trim 금속 띠와 자물쇠, gem 자물쇠 보석, glow 여는 동안의 빛. 비우면 기본 색이다.
    var colors: [String: String]?

    static let defaultColors = ["wood": "4A2F6B", "trim": "F2B632", "gem": "E2475A", "glow": "FFD66B"]
    func color(_ role: String) -> String { colors?[role] ?? Self.defaultColors[role] ?? "FFFFFF" }
}

// 상자에서 나올 수 있는 것 하나(종 하나와 털색 범위)와 그 확률.
struct PetChestOutcome: Identifiable, Equatable {
    let species: String
    let family: String
    // 나올 수 있는 털색. 그 종의 모든 털색이면 allColors가 true다.
    let colors: [String]
    let allColors: Bool
    let paid: Bool
    let chance: Double

    var id: String { species + "|" + colors.joined(separator: ",") }

    var name: String { PetContent.species(species).map { PetContent.localized($0.name) } ?? species }
    var familyName: String { PetContent.family(family).map { PetContent.localized($0.name) } ?? family }
    // 털색을 정한 항목이면 "페르시안 (흰색)"처럼 이름 뒤에 붙인다.
    var title: String {
        guard !allColors else { return name }
        let names = colors.compactMap { PetContent.color(species: species, $0).map { PetContent.localized($0.name) } }
        return names.isEmpty ? name : name + " (" + names.joined(separator: PetContent.listSeparator) + ")"
    }
}

// 상자를 열 수 없는 까닭(PetStore.chestBlock). rawValue는 사용 통계 chest_blocked의 reason이다.
enum PetChestBlock: String, Error {
    // 자라는 펫이 이미 셋이다.
    case full
    // iCloud에서 기록을 처음 받는 중이라 자리를 셀 수 없다.
    case cloudLoading = "cloud_loading"
    // 이 버전이 모르는 종, 종족, 털색이 들어 있다.
    case updateRequired = "update_required"
    // 남은 상자가 없다.
    case empty
    // 남은 상자는 있지만 기한이 지났다.
    case expired

    var message: String {
        switch self {
        case .full: String(localized: "성장하지 않은 펫의 최대 수를 초과해 보물상자를 열 수 없어요. 하나의 펫이라도 모두 성장시켜 주세요!")
        case .cloudLoading: String(localized: "iCloud에서 펫을 불러오는 중이에요")
        case .updateRequired: String(localized: "앱을 업데이트하면 열 수 있어요")
        case .empty: String(localized: "남은 보물상자가 없어요")
        case .expired: String(localized: "기한이 지나 열 수 없어요")
        }
    }
}

// 상자 하나를 연 결과. 쓴 기록(PetConsumableUse.result)에도 남겨, 펫 기록이 늦게 오거나 빠져도 같은 알을 되살린다.
nonisolated struct PetChestDraw: Codable, Equatable, Sendable {
    let species: String
    let family: String
    let color: String
    let golden: Bool
}

extension PetChest {
    var golden: Double { min(1, max(0, goldenChance.flatMap { $0.isFinite ? $0 : nil } ?? 1 / Double(PetRecord.rareOdds))) }

    // 나올 수 있는 것과 확률. 정의가 비었거나 이 버전이 모르는 종, 종족, 털색이 있으면 nil이다(열 수 없음).
    // 같은 종과 같은 털색 범위가 여러 항목에서 나오면 확률을 더해 한 줄로 보인다.
    func outcomes() -> [PetChestOutcome]? {
        var weighted: [(entry: Entry, species: [PetFamily.Species], family: [String: String])] = []
        for entry in pool {
            let weight = entry.weight ?? 1
            guard weight.isFinite, weight > 0 else { return nil }
            var picked: [(PetFamily, PetFamily.Species)] = []
            if let id = entry.species {
                guard let family = PetContent.family(of: id), PetContent.families.contains(where: { $0.id == family.id }),
                      let species = family.species.first(where: { $0.id == id }) else { return nil }
                if let only = entry.family, only != family.id { return nil }
                picked = [(family, species)]
            } else {
                let families: [PetFamily]
                if let id = entry.family {
                    guard let family = PetContent.families.first(where: { $0.id == id }) else { return nil }
                    families = [family]
                } else {
                    families = PetContent.families
                }
                picked = families.flatMap { family in family.species.map { (family, $0) } }
            }
            switch entry.group ?? "all" {
            case "paid": picked = picked.filter { $0.1.paid }
            case "free": picked = picked.filter { !$0.1.paid }
            case "all": break
            default: return nil
            }
            if let colors = entry.colors, !colors.isEmpty {
                // 정한 털색이 하나도 없는 종은 뺀다. 종을 콕 집었는데 그 털색이 없으면 이 버전이 모르는 털색이다.
                let known = picked.filter { pair in colors.contains { id in pair.1.colors?.contains { $0.id == id } ?? false } }
                if entry.species != nil, known.count != picked.count { return nil }
                if colors.contains(where: { id in !picked.contains { $0.1.colors?.contains { $0.id == id } ?? false } }) { return nil }
                picked = known
            }
            guard !picked.isEmpty else { return nil }
            weighted.append((entry, picked.map(\.1), Dictionary(picked.map { ($0.1.id, $0.0.id) }, uniquingKeysWith: { a, _ in a })))
        }
        // 비중이 너무 커서 합이 무한대가 되면 확률이 모두 0으로 계산되고 마지막 품종만 나온다. 그런 정의는 열지 않는다.
        let total = weighted.reduce(0) { $0 + ($1.entry.weight ?? 1) }
        guard total.isFinite, total > 0 else { return nil }
        var merged: [String: PetChestOutcome] = [:]
        var order: [String] = []
        for item in weighted {
            let share = (item.entry.weight ?? 1) / total / Double(item.species.count)
            for species in item.species {
                let own = (species.colors ?? []).map(\.id)
                let wanted = item.entry.colors.flatMap { $0.isEmpty ? nil : $0 }
                let colors = wanted.map { list in own.filter { list.contains($0) } } ?? own
                let outcome = PetChestOutcome(species: species.id, family: item.family[species.id] ?? "", colors: colors, allColors: wanted == nil || colors == own,
                                              paid: species.paid, chance: share)
                if let old = merged[outcome.id] {
                    merged[outcome.id] = PetChestOutcome(species: old.species, family: old.family, colors: old.colors, allColors: old.allColors,
                                                         paid: old.paid, chance: old.chance + share)
                } else {
                    merged[outcome.id] = outcome
                    order.append(outcome.id)
                }
            }
        }
        return order.compactMap { merged[$0] }
    }

    var canOpen: Bool { outcomes() != nil }

    // 확률대로 하나를 뽑는다. random은 0 이상 1 미만의 수를 준다(검사에서 정해진 값을 넣는다).
    func draw(using random: () -> Double = { Double.random(in: 0..<1) }) -> PetChestDraw? {
        guard let outcomes = outcomes(), !outcomes.isEmpty else { return nil }
        var pick = random() * outcomes.reduce(0) { $0 + $1.chance }
        var chosen = outcomes[outcomes.count - 1]
        for outcome in outcomes {
            pick -= outcome.chance
            if pick < 0 { chosen = outcome; break }
        }
        let color: String
        if chosen.colors.isEmpty {
            color = PetContent.randomColor(species: chosen.species)
        } else {
            color = chosen.colors[min(chosen.colors.count - 1, Int(random() * Double(chosen.colors.count)))]
        }
        return PetChestDraw(species: chosen.species, family: chosen.family, color: color, golden: random() < golden)
    }
}

// 상자 블록 모델. 몸통(base)과 뚜껑(lid)을 따로 만들어 여는 화면에서 뚜껑만 연다. 뚜껑의 원점은 뒤쪽 경첩이다.
// 블록 한 칸은 1이고 바닥 가운데가 원점이다. 색은 PetChest.colors를 따른다(커스텀 상자도 색만 바꿔 같은 모양을 쓴다).
enum PetChestModel {
    static let width: Float = 8, depth: Float = 6, baseHeight: Float = 4, lidHeight: Float = 2.6
    // 상자 전체를 감싸는 구(그림 찍기에 쓴다).
    static let center = SCNVector3(0, (baseHeight + lidHeight) / 2, 0)
    static let radius: CGFloat = 6.4

    private struct Block {
        var center: SIMD3<Float>
        var size: SIMD3<Float>
        var color: String
        var glow = false
    }

    static func base(_ chest: PetChest) -> SCNNode {
        let wood = chest.color("wood"), trim = chest.color("trim"), gem = chest.color("gem")
        let dark = shade(wood, 0.72)
        let w = width, d = depth, h = baseHeight
        var blocks = [
            Block(center: [0, h / 2, 0], size: [w, h, d], color: wood),
            // 아래 띠와 위 테두리.
            Block(center: [0, 0.3, 0], size: [w + 0.3, 0.6, d + 0.3], color: dark),
            Block(center: [0, h - 0.25, 0], size: [w + 0.2, 0.5, d + 0.2], color: trim),
        ]
        // 세로 금속 띠 둘과 네 모서리.
        for x in [-w * 0.3, w * 0.3] { blocks.append(Block(center: [x, h / 2, 0], size: [0.7, h, d + 0.25], color: trim)) }
        for x in [-w / 2, w / 2] { for z in [-d / 2, d / 2] { blocks.append(Block(center: [x, h / 2, z], size: [0.55, h + 0.1, 0.55], color: shade(trim, 0.85))) } }
        // 앞 자물쇠판과 보석.
        blocks.append(Block(center: [0, h - 1.1, d / 2 + 0.2], size: [1.8, 1.9, 0.4], color: trim))
        blocks.append(Block(center: [0, h - 1.2, d / 2 + 0.45], size: [0.8, 0.8, 0.3], color: gem))
        blocks.append(Block(center: [0, h - 1.9, d / 2 + 0.45], size: [0.3, 0.5, 0.2], color: shade(trim, 0.5)))
        // 안쪽 빛. 뚜껑이 닫혀 있으면 가려지고 열면 위로 빛난다. 여는 화면이 밝기를 바꾼다(name "glow").
        let node = make(blocks)
        let light = SCNBox(width: CGFloat(w - 0.8), height: 0.1, length: CGFloat(d - 0.8), chamferRadius: 0)
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = PetOutfits.color(chest.color("glow"))
        light.materials = [material]
        let glow = SCNNode(geometry: light)
        glow.name = "glow"
        glow.position = SCNVector3(0, h - 0.05, 0)
        node.addChildNode(glow)
        return node
    }

    // 뚜껑. 계단처럼 좁아지는 세 층으로 둥근 윗면을 흉내 낸다. 원점이 뒤쪽 아래 모서리(경첩)라 x축으로 돌리면 열린다.
    static func lid(_ chest: PetChest) -> SCNNode {
        let wood = chest.color("wood"), trim = chest.color("trim")
        let w = width, d = depth
        let hinge = SIMD3<Float>(0, 0, -d / 2)
        var blocks = [
            Block(center: [0, 0.6, 0], size: [w, 1.2, d], color: wood),
            Block(center: [0, 1.6, 0], size: [w, 0.8, d * 0.78], color: shade(wood, 1.08)),
            Block(center: [0, 2.25, 0], size: [w, 0.5, d * 0.48], color: shade(wood, 1.16)),
            Block(center: [0, 0.15, 0], size: [w + 0.2, 0.3, d + 0.2], color: trim),
        ]
        for x in [-w * 0.3, w * 0.3] {
            blocks.append(Block(center: [x, 0.6, 0], size: [0.7, 1.25, d + 0.25], color: trim))
            blocks.append(Block(center: [x, 1.6, 0], size: [0.7, 0.85, d * 0.78 + 0.2], color: trim))
            blocks.append(Block(center: [x, 2.25, 0], size: [0.7, 0.55, d * 0.48 + 0.2], color: trim))
        }
        // 앞 걸쇠. 몸통의 자물쇠판 위로 내려온다.
        blocks.append(Block(center: [0, 0.2, d / 2 + 0.2], size: [1.2, 1.2, 0.4], color: shade(trim, 0.85)))
        let node = make(blocks.map { Block(center: $0.center - hinge, size: $0.size, color: $0.color) })
        let pivot = SCNNode()
        pivot.name = "lid"
        pivot.position = SCNVector3(hinge.x, baseHeight, hinge.z)
        pivot.addChildNode(node)
        return pivot
    }

    // 닫힌 상자 하나(아이템 칸 그림).
    static func closed(_ chest: PetChest) -> SCNNode {
        let group = SCNNode()
        group.addChildNode(base(chest))
        group.addChildNode(lid(chest))
        return group
    }

    private static func make(_ blocks: [Block]) -> SCNNode {
        let group = SCNNode()
        var materials: [String: SCNMaterial] = [:]
        for block in blocks {
            let material = materials[block.color] ?? {
                let material = SCNMaterial()
                material.lightingModel = .lambert
                let color = PetOutfits.color(block.color)
                material.diffuse.contents = color
                let bright = (color.usingColorSpace(.sRGB)?.brightnessComponent ?? 0) > 0.85
                material.emission.contents = bright ? color.blended(withFraction: 0.8, of: .black) : NSColor.black
                return material
            }()
            materials[block.color] = material
            let box = SCNBox(width: CGFloat(block.size.x), height: CGFloat(block.size.y), length: CGFloat(block.size.z), chamferRadius: 0)
            box.materials = [material]
            let node = SCNNode(geometry: box)
            node.position = SCNVector3(block.center.x, block.center.y, block.center.z)
            group.addChildNode(node)
        }
        return group
    }

    static func shade(_ hex: String, _ factor: Double) -> String {
        let value = Int(hex, radix: 16) ?? 0
        let channels = [(value >> 16) & 0xFF, (value >> 8) & 0xFF, value & 0xFF].map { min(255, Int(Double($0) * factor)) }
        return String(format: "%02X%02X%02X", channels[0], channels[1], channels[2])
    }
}

// 상자의 확률 목록. 아이템 칸의 설명 창(PetItemTooltip)이 보인다(사용자 결정, 2026-12-05). 숫자는 PetChest.outcomes에서 온다.
// 품종마다 한 줄, 맨 아래에 금빛 특별 무늬 한 줄이다. VoiceOver는 칸이 같은 내용(oddsText)을 읽는다.
struct PetChestOddsList: View {
    let chest: PetChest
    // 보일 품종 줄 수. 넘으면 "외 N가지"를 적는다. nil이면 모두 보인다.
    var limit: Int? = nil
    static let tooltipRows = 6

    var body: some View {
        if let outcomes = chest.outcomes() {
            let shown = limit.map { Array(outcomes.prefix($0)) } ?? outcomes
            VStack(alignment: .leading, spacing: 7) {
                ForEach(shown) { outcome in
                    line(outcome.title, PetOddsView.percent(outcome.chance))
                }
                if shown.count < outcomes.count {
                    Text("외 \(outcomes.count - shown.count)가지. 오른쪽 클릭의 확률 보기에서 모두 볼 수 있어요.")
                        .petFont(11).foregroundStyle(HabitatStyle.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
                line(String(localized: "금빛 특별 무늬"), PetOddsView.percent(chest.golden))
            }
        } else {
            Label { Text("앱을 업데이트하면 열 수 있어요") } icon: { Image(systemName: "arrow.down.circle") }
                .labelStyle(PetItemInfoStyle())
        }
    }

    private func line(_ name: String, _ value: String) -> some View {
        HStack(spacing: 8) {
            Text(verbatim: name).petFont(12).foregroundStyle(HabitatStyle.secondary).lineLimit(1)
            Spacer(minLength: 8)
            Text(verbatim: value).petFont(12, .semibold).monospacedDigit().foregroundStyle(HabitatStyle.ink)
        }
    }
}

extension PetChest {
    // VoiceOver로 읽는 확률 전체. "페르시안 11.11%, ..., 금빛 특별 무늬 5%".
    var oddsText: String {
        guard let outcomes = outcomes() else { return String(localized: "앱을 업데이트하면 열 수 있어요") }
        let rows = outcomes.map { "\($0.title) \(PetOddsView.percent($0.chance))" } + [String(localized: "금빛 특별 무늬") + " " + PetOddsView.percent(golden)]
        return rows.joined(separator: PetContent.listSeparator)
    }
}
