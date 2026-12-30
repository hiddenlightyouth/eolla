import Foundation
import os
import SceneKit
import simd

// 마을에 사는 한 마리. 저장된 펫에서 그리는 데 필요한 것만 뽑아 그리는 스레드로 넘긴다(docs/feature-village.md).
nonisolated struct VillageFolk: Sendable, Equatable {
    let id: UUID
    var name: String
    let family: String
    let species: String
    // 보이는 단계(egg, baby, little, grown)와 앉은 모델의 이름. 알은 모델도 "egg"다.
    let stage: String
    let modelID: String
    let color: String
    let rare: Bool
    // 알에 간 금의 수(0에서 2)와 깨어날 준비가 됐는지, 지금 깨어나는 중인지.
    var cracks = 0
    var ready = false
    var hatching = false

    var isEgg: Bool { modelID == "egg" }
    // 겉모습이 같은지. 다르면 몸을 새로 세운다.
    func looksLike(_ other: VillageFolk) -> Bool { modelID == other.modelID && color == other.color && rare == other.rare }
}

extension VillageFolk {
    // 저장된 펫에서 만든다. 이름이 없으면 종 이름을 쓴다(내 펫 화면과 같다).
    @MainActor init(_ pet: PetRecord, hatching: Bool = false) {
        id = pet.id
        name = pet.name.flatMap { $0.isEmpty ? nil : $0 } ?? (pet.stage.revealsSpecies ? PetContent.family(pet.family)?.speciesName(pet.species) : nil) ?? pet.stage.title
        family = pet.family ?? PetContent.defaultFamily
        species = pet.species
        stage = pet.shownStage.rawValue
        modelID = pet.modelID
        color = pet.sceneColor
        rare = pet.isRare
        guard pet.modelID == "egg" else { return }
        switch EggPhase(activeSeconds: pet.activeSeconds) {
        case .calm: cracks = 0
        case .cracked: cracks = 1
        default: cracks = 2
        }
        ready = pet.isEggWaiting
        self.hatching = hatching
    }
}

// 마을에서 서로 견준 몸의 크기. 모델은 어느 종이나 비슷한 키로 그려져 있어, 그대로 세우면 참새와 바다코끼리가 같은 크기로 보인다.
// 고양이(1)에 견준 실제 몸길이와 키의 비율이다(사용자 요청, 2026-12-29). 도마뱀붙이는 너무 작아 보이지 않으므로 조금 키우고(실제 0.27), 바다코끼리는 큰 집의 문을 지나도록 줄였다(실제 5.6).
// 자라는 비율이 달라지지 않게 단계마다 같은 값을 쓴다.
nonisolated enum VillageSize {
    // 고양이 한 마리가 집과 문과 맥북 옆에서 고양이만 해 보이는 크기. 모든 종이 이 위에서 줄거나 커진다.
    static let base: Float = 0.72
    private static let kinds: [String: Float] = [
        "sparrow": 0.5, "owl": 0.92, "seagull": 0.95, "eagle": 1.5,
        "gecko": 0.36, "frilled": 0.75,
        "russianblue": 0.9, "persian": 1.07, "ragdoll": 1.15, "mainecoon": 1.03,
        "pomeranian": 0.68, "bichon": 0.9, "poodle": 0.95, "corgi": 1.15, "chowchow": 1.6, "nureong": 1.95, "baekgu": 1.95, "spotty": 1.9,
        "tortoise": 0.8, "hawksbill": 1.6, "coral": 1.75, "forest": 2,
        "spotted": 2.5, "harp": 2.9, "walrus": 3.4
    ]
    // 알은 무엇이 나올지 드러나지 않게 모두 같다. 표에 없는 새 종은 고양이와 같은 비율로 선다.
    static func ratio(_ folk: VillageFolk) -> Float { folk.isEgg ? 1 : kinds[folk.species] ?? 1 }
    static func scale(_ folk: VillageFolk) -> Float { base * ratio(folk) }
}

// 종마다 다른 빠르기(초당 칸). 걷기, 달리기, 헤엄, 빠른 헤엄이다. 새가 나는 빠르기는 VillageWings에 있다.
nonisolated struct VillagePace: Sendable {
    var walk: Float = 18
    var run: Float = 44
    var swim: Float = 16
    var dash: Float = 24
    // Shift를 누르면 달리기와 빠른 헤엄이 이만큼 더 빨라진다(사용자 요청, 2026-12-29).
    static let sprint: Float = 1.55
    // 뛰어오르는 높이의 배율. 고양이와 참새는 땅에서 높이 뛰고, 거북과 물범은 땅에서는 들썩일 뿐이지만 물범은 물 위로 솟구친다.
    var leap: Float = 1
    var breach: Float = 0.6

    // scale은 몸의 크기(VillageSize)다. 큰 몸은 걸음이 넓어 조금 빠르고, 작은 몸은 조금 느린 대신 발을 재게 놀린다.
    init(_ gait: VillageBody.Gait, kind: String, stage: String, scale: Float = 1) {
        switch gait {
        case .paws:
            switch kind {
            case "dog": (walk, run) = (20, 54)
            case "turtle": (walk, run, swim, dash, leap) = (10, 22, 12, 20, 0.5)
            case "cat": (walk, run, leap) = (18, 52, 1.2)
            default: (walk, run) = (16, 45)
            }
        case .crawl: (walk, run, swim, dash, leap, breach) = (12, 21, 26, 52, 0.35, 0.9)
        case .paddle: (walk, run, swim, dash, leap, breach) = (9, 15, 21, 42, 0.25, 0.7)
        case .hop: (walk, run, swim, dash, leap) = (14, 38, 10, 17, 1.2)
        case .strut: (walk, run, swim, dash) = (14, 42, 10, 17)
        case .gull: (walk, run, swim, dash) = (14, 38, 16, 28)
        case .toddle: (walk, run, swim, dash) = (11, 31, 10, 16)
        case .egg: (walk, run, swim, dash) = (12, 16, 8, 10)
        }
        let size = (stage == "baby" ? 0.78 : stage == "little" ? 0.9 : 1) * 0.94 * pow(scale / VillageSize.base, 0.3)
        walk *= size
        run *= size
        swim *= size
        dash *= size
    }
}

// 펫의 모델을 백그라운드에서 풀어 털색까지 구워 둔다. 같은 종과 같은 색이면 하나를 나눠 쓴다.
nonisolated final class VillageCaster: @unchecked Sendable {
    let material: SCNMaterial = {
        let material = SCNMaterial()
        material.lightingModel = .lambert
        return material
    }()

    private struct Shelf {
        var ready: [String: VillageCast] = [:]
        var waiting: [String: [@Sendable (VillageCast) -> Void]] = [:]
    }
    private let shelf = OSAllocatedUnfairLock(uncheckedState: Shelf())
    private let queue = DispatchQueue(label: "eolla.village.cast", qos: .userInitiated)

    static func key(_ modelID: String, _ color: String, _ rare: Bool) -> String { "\(modelID)|\(color)|\(rare)" }

    func ready(_ modelID: String, color: String, rare: Bool) -> VillageCast? {
        shelf.withLockUnchecked { $0.ready[Self.key(modelID, color, rare)] }
    }

    // 이 자세를 그릴 모델. 알은 선 몸뿐이고, 자세 모델이 없는 종은 앉은 모델로 선다.
    @MainActor static func model(_ folk: VillageFolk, _ stance: VillageActor.Stance) -> String? {
        let pose = folk.modelID + (folk.isEgg || stance == .sit ? "" : stance == .sleep ? "-sleep" : "-walk")
        if folk.isEgg, stance != .stand { return nil }
        return PetSceneController.hasModel(pose) ? pose : stance == .stand ? folk.modelID : nil
    }
    // 마을을 짓는 동안 식구의 몸을 미리 굽는다. 주인공부터 굽고, 앉거나 자던 펫은 그 몸도 굽는다.
    @MainActor func warm(_ folks: [VillageFolk], first: UUID?, place: VillageWorld.Place?) {
        for folk in folks.sorted(by: { $0.id == first && $1.id != first }) {
            let stance = folk.id == place?.id ? place?.stance : place?.others[folk.id]?.stance
            for stance in stance == nil || stance == .stand ? [.stand] : [.stand, stance!] {
                if let model = Self.model(folk, stance) { load(model, color: folk.color, rare: folk.rare) { _ in } }
            }
        }
    }

    // 다 구우면 done을 부른다. 이미 있으면 바로, 아니면 백그라운드에서 부른다. 모델을 풀고, 메인에서 털색을 정하고, 다시 백그라운드에서 굽는다.
    @MainActor func load(_ modelID: String, color: String, rare: Bool, done: @escaping @Sendable (VillageCast) -> Void) {
        let key = Self.key(modelID, color, rare)
        enum Answer { case ready(VillageCast), wait, start }
        let answer: Answer = shelf.withLockUnchecked { shelf in
            if let cast = shelf.ready[key] { return .ready(cast) }
            let first = shelf.waiting[key] == nil
            shelf.waiting[key, default: []].append(done)
            return first ? .start : .wait
        }
        switch answer {
        case .ready(let cast): done(cast)
        case .wait: break
        case .start:
            guard let unpack = PetSceneController.unpacker(modelID) else { _ = shelf.withLockUnchecked { $0.waiting.removeValue(forKey: key) }; return }
            queue.async { [self] in
                guard let model = unpack() else { _ = shelf.withLockUnchecked { $0.waiting.removeValue(forKey: key) }; return }
                DispatchQueue.main.async { [self] in
                    let fur = VillageFur(model: model, color: color, rare: rare)
                    queue.async { [self] in
                        let cast = VillageCast(model, fur: fur, material: material)
                        let calls = shelf.withLockUnchecked { shelf in
                            shelf.ready[key] = cast
                            return shelf.waiting.removeValue(forKey: key) ?? []
                        }
                        for call in calls { call(cast) }
                    }
                }
            }
        }
    }

    // 더는 마을에 없는 펫의 몸을 놓아 준다.
    func trim(keeping folks: [VillageFolk]) {
        let keep = Set(folks.flatMap { folk in ["", "-walk", "-sleep"].map { Self.key(folk.modelID + $0, folk.color, folk.rare) } })
        shelf.withLockUnchecked { shelf in shelf.ready = shelf.ready.filter { keep.contains($0.key) } }
    }
}
