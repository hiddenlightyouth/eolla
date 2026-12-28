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

// 종마다 다른 빠르기(초당 칸). 걷기, 달리기, 헤엄, 빠른 헤엄이다. 새도 마을에서는 날지 않고 걷고 달린다.
nonisolated struct VillagePace: Sendable {
    var walk: Float = 18
    var run: Float = 44
    var swim: Float = 16
    var dash: Float = 24

    init(_ gait: VillageBody.Gait, kind: String, stage: String) {
        switch gait {
        case .paws:
            switch kind {
            case "dog": (walk, run) = (20, 54)
            case "turtle": (walk, run, swim, dash) = (10, 22, 12, 20)
            case "cat": (walk, run) = (18, 52)
            default: (walk, run) = (16, 45)
            }
        case .crawl: (walk, run, swim, dash) = (12, 21, 26, 52)
        case .paddle: (walk, run, swim, dash) = (9, 15, 21, 42)
        case .hop: (walk, run, swim, dash) = (14, 38, 10, 17)
        case .strut: (walk, run, swim, dash) = (14, 42, 10, 17)
        case .gull: (walk, run, swim, dash) = (14, 38, 16, 28)
        case .toddle: (walk, run, swim, dash) = (11, 31, 10, 16)
        case .egg: (walk, run, swim, dash) = (12, 16, 8, 10)
        }
        let size: Float = stage == "baby" ? 0.78 : stage == "little" ? 0.9 : 1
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
