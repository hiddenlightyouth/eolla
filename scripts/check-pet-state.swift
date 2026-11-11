import Foundation

@main
struct PetStateChecks {
    @MainActor static func main() throws {
        let cases: [(Double, String)] = [(0, "egg"), (1799, "egg"), (1800, "baby"), (32399, "baby"), (32400, "child"), (97199, "child"), (97200, "teen-gecko"), (259199, "teen-gecko"), (259200, "gecko")]
        for (seconds, expected) in cases {
            var pet = PetRecord(species: "gecko")
            pet.activeSeconds = seconds
            precondition(pet.modelID == expected, "잘못된 성장 경계: \(seconds)")
        }
        let suite = "dev.hidly.eolla.checks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PetStore(defaults: defaults, startTimer: false)
        precondition(store.current == nil)
        store.adopt()
        let first = store.current!.id
        store.adopt()
        precondition(store.current?.id == first, "성장 중 교체 금지")
        store.setColor("blue")
        store.updatePreferences { $0.visible = false; $0.size = 1.3; $0.positionX = 42 }
        let restored = PetStore(defaults: defaults, startTimer: false)
        precondition(restored.current?.id == first && restored.color == "blue")
        precondition(!restored.isVisible && restored.habitat.preferences.positionX == 42)
        for _ in 0..<4 {
            store.habitat.current?.activeSeconds = 259200
            store.adopt()
        }
        let all = store.habitat.collection.map(\.species) + [store.current!.species]
        precondition(Set(all).count == 5, "모든 종을 만나기 전 중복 배정 금지")
        store.habitat.current?.activeSeconds = 259200
        store.adopt()
        precondition(store.habitat.collection.count == 5 && store.current?.modelID == "egg")
        let corrupt = Data("broken".utf8)
        defaults.set(corrupt, forKey: "eolla.habitat.v1")
        let recovery = PetStore(defaults: defaults, startTimer: false)
        recovery.adopt()
        recovery.save()
        precondition(recovery.storageMessage != nil && recovery.current == nil)
        precondition(defaults.data(forKey: "eolla.habitat.v1") == corrupt, "손상 원본 보존")
        print("Passed: growth boundaries, adoption guard, persistence, unique species, next egg, corrupt data preservation")
    }
}
