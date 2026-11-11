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
        // 파양: 보관함에 넣지 않고 지우며, 다시 분양받을 수 있고 재실행 후에도 유지된다.
        let kept = store.habitat.collection.count
        store.updatePreferences { $0.positionX = 42 }
        store.abandon()
        precondition(store.current == nil && store.habitat.collection.count == kept, "파양한 친구는 보관하지 않음")
        precondition(store.habitat.preferences.positionX == nil, "파양 시 위치 초기화")
        precondition(PetStore(defaults: defaults, startTimer: false).current == nil, "파양 상태 저장")
        store.abandon()
        store.adopt()
        precondition(store.current?.modelID == "egg" && store.current?.name?.isEmpty == false, "파양 후 새 분양")
        // 온보딩: 미리 뽑은 종과 지은 이름으로 분양한다.
        store.abandon()
        let drawn = store.drawSpecies()
        store.adopt(species: drawn, name: "아주아주아주아주아주 긴 이름입니다")
        precondition(store.current?.species == drawn && store.current?.name?.count == PetStore.nameLimit, "지정한 종과 이름으로 분양")
        // iCloud 보관 동의는 기본이 꺼짐이고 설정으로 저장된다.
        precondition(!store.cloudSync, "동의 전에는 iCloud를 쓰지 않음")
        store.setCloudSync(true)
        precondition(PetStore(defaults: defaults, startTimer: false).cloudSync, "iCloud 보관 동의 저장")
        let corrupt = Data("broken".utf8)
        defaults.set(corrupt, forKey: "eolla.habitat.v1")
        let recovery = PetStore(defaults: defaults, startTimer: false)
        recovery.adopt()
        recovery.abandon()
        recovery.save()
        precondition(recovery.storageMessage != nil && recovery.current == nil)
        precondition(defaults.data(forKey: "eolla.habitat.v1") == corrupt, "손상 원본 보존")
        print("Passed: growth boundaries, adoption guard, persistence, unique species, next egg, abandon, chosen adoption, cloud consent, corrupt data preservation")
    }
}
