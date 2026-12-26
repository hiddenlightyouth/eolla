import AppKit
import SceneKit
import CoreLocation
import Foundation
import Combine

private final class CountingDefaults: UserDefaults {
    nonisolated(unsafe) var habitatWrites = 0

    override func set(_ value: Any?, forKey defaultName: String) {
        if defaultName == "eolla.habitat.v1" { habitatWrites += 1 }
        super.set(value, forKey: defaultName)
    }
}

// iCloud 키 값 저장소 흉내. 실제 iCloud에 닿지 않고 메모리에만 둔다.
private final class FakeCloud: NSUbiquitousKeyValueStore {
    nonisolated(unsafe) var values: [String: Data] = [:]
    nonisolated(unsafe) var writes = 0
    override func data(forKey aKey: String) -> Data? { values[aKey] }
    override func set(_ aData: Data?, forKey aKey: String) { values[aKey] = aData; writes += 1 }
    override func synchronize() -> Bool { true }
}

// 갈매기 모델의 칸 꼭짓점을 자세(PetGull)대로 옮긴 자리. 발과 부리가 바닥을 뚫거나 한 프레임에 튀지 않는지 본다. 안 보이는 부위는 뺀다.
private struct GullShape {
    let rig: PetGull.Rig
    private let parts: [(name: String, parent: String?, pivot: SIMD3<Float>, corners: [SIMD3<Float>])]

    init?(_ id: String) {
        guard let model = PetSceneController.model(id), let rig = PetGull.Rig(model) else { return nil }
        self.rig = rig
        func pivot(_ name: String) -> SIMD3<Float> { model.pivots[name].map { SIMD3($0[0], $0[1], $0[2]) } ?? .zero }
        let ways = (-2...2).flatMap { x in (-2...2).flatMap { y in (-2...2).map { SIMD3<Float>(Float(x), Float(y), Float($0)) } } }
        let parents = ["jaw": "head", "tipL": "wingL", "tipR": "wingR", "eyesClosed": "head", "eyesDroop": "head", "cheek": "head"]
        // 도마뱀이 날름거리는 혀(tongue)는 모든 모델에 있지만 갈매기는 늘 숨겨 둔다. 갈매기의 혀는 아랫부리(jaw)에 붙어 있다.
        parts = Dictionary(grouping: model.cells.filter { $0.part != "tongue" }, by: \.part).map { name, cells in
            let base = pivot(name), corners = cells.flatMap { cell in
                (0..<8).map { i in
                    SIMD3<Float>(cell.p[0] + cell.s[0] * (i & 1 == 0 ? -0.5 : 0.5), cell.p[1] + cell.s[1] * (i & 2 == 0 ? -0.5 : 0.5), cell.p[2] + cell.s[2] * (i & 4 == 0 ? -0.5 : 0.5)) - base
                }
            }
            // 부위는 통째로 움직이므로 바깥으로 가장 튀어나온 꼭짓점들만 따라간다. 모두 따라가면 이 검사만 4분 가까이 걸린다.
            let outer = Set(ways.compactMap { way in corners.indices.max { simd_dot(corners[$0], way) < simd_dot(corners[$1], way) } })
            return (name, parents[name], base - (parents[name].map(pivot) ?? .zero), outer.sorted().map { corners[$0] })
        }.sorted { $0.name < $1.name }
    }

    func points(_ pose: PetGull.Pose) -> [String: [SIMD3<Float>]] {
        var joints: [String: PetGull.Joint] = [:]
        let whole = PetGull.place(pose, on: rig) { joints[$0] = $1 }
        return parts.reduce(into: [:]) { all, part in
            let own = joints[part.name], above = part.parent.flatMap { joints[$0] }
            guard own?.hidden != true, above?.hidden != true else { return }
            all[part.name] = part.corners.map { corner in
                var point = own.map { $0.rotation.act($0.scale * corner) } ?? corner
                point += part.parent == nil ? own?.position ?? part.pivot : part.pivot
                if let above { point = above.position + above.rotation.act(above.scale * point) }
                return whole.position + whole.rotation.act(point)
            }
        }
    }

    // 부리에 문 간식 조각(PetSceneController.hold와 같은 자리와 크기)의 가장 낮은 높이. size는 PetGull.morsel이다.
    func morsel(_ pose: PetGull.Pose, _ size: Float) -> Float {
        var head = PetGull.Joint(position: .zero, rotation: simd_quatf(angle: 0, axis: [0, 1, 0]))
        let whole = PetGull.place(pose, on: rig) { if $0 == "head" { head = $1 } }
        return (0..<8).map { i in
            let corner = SIMD3<Float>(i & 1 == 0 ? -0.46 : 0.46, i & 2 == 0 ? -0.46 : 0.46, i & 4 == 0 ? -1.3 : 1.3) * size * (0.5 + 0.5 * rig.size)
            let point = rig.bill + [0, -0.3, 0.5] + simd_quatf(angle: 0.35, axis: [1, 0, 0]).act(corner)
            return (whole.position + whole.rotation.act(head.position + head.rotation.act(point))).y
        }.min() ?? 0
    }
}

@main
struct PetStateChecks {
    @MainActor static func main() async throws {
        let met = Date(timeIntervalSince1970: 0)
        let durations: [TimeInterval] = [0, 31 * 60, 2 * 3600 + 15 * 60, 26 * 3600, 24 * 3600]
        let labels = durations.map { PetStore.togetherLabel(since: met, now: met.addingTimeInterval($0)) }
        precondition(Set(labels).count == durations.count, "분과 시간 및 일 단위로 함께한 시간 구분")
        precondition(PetStore.togetherLabel(since: met, now: met.addingTimeInterval(-60)) == labels[0], "미래 시각은 1분 미만으로 표시")
        let cases: [(Double, String)] = [(0, "egg"), (1799, "egg"), (1800, "baby"), (32399, "baby"), (32400, "little"), (97199, "little"), (97200, "grown-gecko"), (999999, "grown-gecko")]
        for (seconds, expected) in cases {
            var pet = PetRecord(species: "gecko")
            pet.hatched = true
            pet.activeSeconds = seconds
            precondition(pet.modelID == expected, "잘못된 성장 경계: \(seconds)")
        }
        // 종족 데이터: 도마뱀 종족이 번들에 있고, 시험용 거북이 종족은 데이터 파일만으로 들어온다(Swift 수정 없음).
        guard let lizard = PetContent.family("lizard"), let turtle = PetContent.family("test-turtle") else { preconditionFailure("검증 번들에 lizard.family.json과 시험용 test-turtle.family.json이 필요합니다") }
        precondition(lizard.species.count == 2 && lizard.class == "reptile", "도마뱀 종족 데이터")
        // 없앤 종(턱수염도마뱀, 코모도)을 키우던 기록은 남은 종으로 옮겨 읽는다.
        var retired = SavedHabitat()
        retired.current = PetRecord(species: "bearded", family: "lizard")
        retired.collection = [PetRecord(species: "komodo", family: "lizard")]
        let moved = PetStore.migrated(retired)
        precondition(moved.current?.species == "frilled" && moved.collection.first?.species == "gecko" && moved.current?.isKnownSpecies == true, "없앤 종 옮기기")
        var shell = PetRecord(species: "box", family: "test-turtle")
        shell.hatched = true
        shell.activeSeconds = PetStage.grown.start
        precondition(shell.isKnownSpecies && shell.modelID == "grown-gecko" && turtle.speciesName("sea") != nil, "데이터만으로 새 종족 추가")
        precondition(PetStage(activeSeconds: 0) == .egg && PetStage(activeSeconds: 32399) == .baby && PetStage(activeSeconds: 259200) == .grown, "단계 경계")
        precondition(PetRecord(species: "unknown").isKnownSpecies == false, "모르는 종은 손상 데이터")
        var draws: [String: Int] = [:]
        for _ in 0..<400 { draws[turtle.draw(excluding: []), default: 0] += 1 }
        precondition((draws["box"] ?? 0) > (draws["sea"] ?? 0) * 2, "종 비중대로 뽑기")
        precondition(lizard.draw(excluding: Set(lizard.species.dropFirst().map(\.id))) == lizard.species[0].id, "아직 만나지 못한 종 먼저")
        // 부화: 새 알은 30분이 지나도 누르기 전까지 알이다. hatched가 없던 이전 저장 데이터는 이미 깬 것으로 본다.
        var waiting = PetRecord(species: "gecko")
        waiting.activeSeconds = 1800
        precondition(waiting.modelID == "egg" && waiting.isEggWaiting, "누르기 전에는 알로 기다림")
        let legacy = try JSONDecoder().decode(PetRecord.self, from: Data(#"{"id":"\#(UUID().uuidString)","species":"gecko","color":"grove","activeSeconds":1800,"adoptedAt":0,"isRare":false}"#.utf8))
        precondition(legacy.hatched == nil && legacy.modelID == "baby", "이전 데이터는 부화한 것으로 처리")
        precondition(PetPalette.resolve("sage") == "grove" && PetPalette.resolve("clay") == "ember" && PetPalette.resolve("unknown") == PetPalette.defaultID, "예전 색 이름 이전")
        precondition(EggPhase(activeSeconds: 0) == .calm && EggPhase(activeSeconds: 900) == .cracked && EggPhase(activeSeconds: 1500) == .cracking && EggPhase(activeSeconds: 1800) == .ready, "알 단계 경계")
        let suite = "dev.hidly.eolla.checks.\(UUID().uuidString)"
        let defaults = CountingDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        // 이전 버전에서 분양받은 알이 30분 전이면 눌러서 깨우는 알이 된다.
        defaults.set(Data(#"{"version":1,"collection":[],"preferences":{"visible":true,"size":1,"reducedMotion":false},"current":{"id":"\#(UUID().uuidString)","species":"gecko","color":"sage","activeSeconds":600,"adoptedAt":0,"isRare":false,"name":"콩이"}}"#.utf8), forKey: "eolla.habitat.v1")
        let migrated = PetStore(defaults: defaults, startTimer: false).current
        precondition(migrated?.hatched == false, "이전 버전의 알도 부화 대기")
        precondition(PetContent.colors(species: "gecko").contains { $0.id == migrated?.color }, "저장된 예전 색 이름(sage)은 가장 가까운 실제 털색으로 이전")
        defaults.removeObject(forKey: "eolla.habitat.v1")
        let store = PetStore(defaults: defaults, startTimer: false)
        precondition(store.current == nil)
        store.adopt()
        // 시간대와 배터리 조건을 따로 바꿔 경계값과 판정 우선순위를 확인한다.
        for (night, idle, level, plugged, expected) in [
            (false, 0, 15, false, PetMood.sleepy), (false, 0, 15, true, .idle),
            (false, 180, 16, false, .idle), (false, 181, 80, false, .sleepy),
            (true, 60, 80, false, .idle), (true, 61, 80, false, .sleepy),
            (true, 181, 6, false, .asleep), (false, 601, 80, false, .asleep)
        ] {
            store.sleepSimulation = .init(night: night, idleSeconds: idle, batteryLevel: level, onPower: plugged, allowNaps: false)
            store.tick()
            precondition(store.mood == expected, "모의 수면 조건 판정")
        }
        store.sleepSimulation = .init(night: true, idleSeconds: 0, batteryLevel: 6, onPower: false, allowNaps: false, lowBattery: 5)
        store.tick()
        precondition(store.mood == .idle)
        store.sleepSimulation?.limits = .init(doze: 5, sleep: 10)
        store.sleepSimulation?.idleSeconds = 11
        store.tick()
        precondition(store.mood == .asleep)
        store.habitat.current?.activeSeconds = PetStage.grown.start
        store.habitat.current?.hatched = true
        store.sleepSimulation = .init(night: true, idleSeconds: 0, batteryLevel: 6, onPower: false)
        store.tick(keyCount: 100)
        precondition(store.mood == .sleepy && store.work == nil)
        store.tick(keyCount: 190)
        precondition(store.mood.roams && store.work == .typing, "타이핑 시작이 저전지 졸음보다 먼저")
        store.sleepSimulation?.idleSeconds = 181
        store.tick(keyCount: 190)
        precondition(store.mood == .asleep && store.work == nil)
        store.sleepSimulation?.idleSeconds = 0
        store.tick(keyCount: 191)
        precondition(store.work != nil && store.mood.roams, "다시 타이핑하면 잠에서 깨어 함께 일하기")
        store.sleepSimulation?.batteryLevel = 80
        store.debugNap()
        store.tick(keyCount: 192)
        precondition(!store.isNapping && store.work != nil)
        store.habitat.current?.activeSeconds = 0
        store.habitat.current?.hatched = false
        store.tick(keyCount: 192)
        store.sleepSimulation = nil
        for mood in [PetMood.sleepy, .asleep, .idle] {
            store.mood = mood
            let hops = store.menuBarHops
            for x: CGFloat in [0, 10, 0, 10, 0] { store.rub(x: x) }
            precondition(store.petting)
            if mood != .idle {
                store.tick()
                precondition(store.mood == mood, "수면 중 문지르는 동안 자세 유지")
            }
            try await Task.sleep(for: .seconds(1.6))
            precondition(!store.petting)
            if mood == .idle {
                precondition(store.mood == .happy && store.menuBarHops == hops + 1)
            } else {
                precondition(store.mood == mood && store.menuBarHops == hops, "졸거나 자는 펫은 쓰다듬은 뒤에도 쉰다")
            }
        }
        let first = store.current!.id
        store.adopt()
        precondition(store.current?.id == first, "성장 중 교체 금지")
        precondition(PetContent.colors(species: store.current!.species).isEmpty ? PetPalette.colors.contains { $0.id == store.current?.color } : PetContent.colors(species: store.current!.species).contains { $0.id == store.current?.color }, "분양 때 종의 실제 털색 안에서 정해짐")
        precondition(PetPreferences().size == 1 && PetPreferences.sizeRange.contains(1), "기본 크기 100%")
        let tryColor = PetContent.species(store.current!.species)?.colors?.last?.id ?? store.current!.color
        store.setColor(tryColor)
        store.updatePreferences { $0.visible = false; $0.size = 1.3; $0.positionX = 42 }
        let restored = PetStore(defaults: defaults, startTimer: false)
        precondition(restored.current?.id == first && restored.color == tryColor)
        precondition(!restored.isVisible && restored.habitat.preferences.positionX == 42)
        // 30분 직전의 알은 30분에서 멈추고, 누르면 짧은 연출 뒤 아기가 된다.
        store.habitat.current?.activeSeconds = 1799.95
        try await Task.sleep(for: .milliseconds(300))
        store.tick()
        precondition(store.current?.activeSeconds == PetRecord.hatchSeconds && store.isEggWaiting, "부화 전 성장 멈춤")
        store.tick()
        precondition(store.current?.activeSeconds == PetRecord.hatchSeconds, "기다리는 동안 시간 정지")
        store.greet()
        precondition(store.hatching && store.eggPhase == .hatching && !store.greeting, "누르면 부화 시작")
        // 깨는 동안 들면 다 깬 뒤에도 들린 채로 버둥댄다(EOLLA-212).
        store.hold(true)
        try await Task.sleep(for: .seconds(2))
        precondition(!store.hatching && store.current?.hatched == true && store.current?.stage == .baby, "부화 후 아기")
        precondition(store.mood == .held, "깨는 동안 들면 부화가 끝나도 들림 유지: \(store.mood)")
        store.hold(false)
        precondition(PetStore(defaults: defaults, startTimer: false).current?.hatched == true, "부화 상태 저장")
        // 4초 안에 다시 누르면 반응이 점점 작아진다: 폴짝(기분 .happy), 갸웃, 깜빡이며 돌아앉기.
        store.greet()
        precondition(store.greetLevel == 0 && store.mood == .happy && store.greeting, "첫 인사는 폴짝과 말풍선")
        let greetsBefore = store.greets
        // 동작은 작아져도 말은 누를 때마다 바뀌고, 세 번째부터는 장난 말을 한다(FB-19).
        var said = [store.greetingLine]
        for _ in 0..<3 { store.greet(); said.append(store.greetingLine); precondition(store.greeting, "연달아 눌러도 말풍선") }
        precondition(store.greetLevel == 2 && store.greets == greetsBefore + 3, "연달아 누르면 갸웃 뒤 깜빡임으로 작아짐")
        precondition(zip(said, said.dropFirst()).allSatisfy { $0 != $1 }, "누를 때마다 다른 말: \(said)")
        // 한 바퀴를 다 말하기 전에는 같은 말을 다시 하지 않는다.
        let pool = PetStore.playfulLines(stage: store.current?.shownStage)
        var round = Array(said[2...])
        while round.count < pool.count { store.greet(); round.append(store.greetingLine) }
        precondition(round.allSatisfy(pool.contains), "세 번째부터 장난 말: \(said)")
        precondition(Set(round).count == pool.count, "장난 말 한 바퀴에 겹치지 않음: \(round)")
        for _ in 0..<1 {
            store.habitat.current?.activeSeconds = 259200
            store.habitat.current?.hatched = true
            store.adopt()
        }
        let all = store.habitat.collection.map(\.species) + [store.current!.species]
        precondition(Set(all).count == 2, "모든 종을 만나기 전 중복 배정 금지")
        store.habitat.current?.activeSeconds = 259200
        store.adopt()
        precondition(store.habitat.collection.count == 2 && store.current?.modelID == "egg")
        // 재설정(abandon, EOLLA-181): 다 자란 펫과 도감까지 모두 지우고, 다시 분양받을 수 있고 재실행 후에도 유지된다.
        precondition(!store.habitat.collection.isEmpty, "재설정 전에는 도감 기록이 있음")
        store.updatePreferences { $0.positionX = 42; $0.size = 1.4 }
        store.abandon()
        precondition(store.current == nil && store.habitat.collection.isEmpty && store.dexPets.isEmpty && store.metSpecies.isEmpty, "재설정하면 다 자란 펫과 도감도 지움")
        precondition(store.habitat.preferences.size == 1.4, "재설정해도 설정은 남음")
        precondition(store.habitat.preferences.positionX == nil, "다시 시작 시 위치 초기화")
        precondition(PetStore(defaults: defaults, startTimer: false).current == nil, "다시 시작 상태 저장")
        store.abandon()
        store.adopt()
        precondition(store.current?.modelID == "egg" && store.current?.name?.isEmpty == false, "다시 시작 후 새 분양")
        // 바뀌지 않은 저장은 생략하고, 설정이 바뀌면 바로 기록한다.
        store.save(toCloud: false)
        let writes = defaults.habitatWrites
        store.save(toCloud: false)
        store.save(toCloud: false)
        precondition(defaults.habitatWrites == writes, "같은 기록 중복 저장 생략")
        store.updatePreferences { $0.positionY = 73 }
        precondition(defaults.habitatWrites == writes + 1, "설정 변경은 바로 저장")
        // 성장과 돌봄이 함께 쌓여도 habitat 변경 알림은 한 번이다.
        store.habitat.current?.hatched = true
        store.habitat.current?.activeSeconds = PetStage.baby.start + 60
        try await Task.sleep(for: .milliseconds(20))
        store.tick()
        var publications = 0
        let observation = store.$habitat.dropFirst().sink { _ in publications += 1 }
        store.save(toCloud: false)
        precondition(publications == 1, "성장과 돌봄 갱신 묶기")
        precondition((store.current?.care?.hunger.elapsed ?? 0) > 0, "돌봄 시간 저장 유지")
        observation.cancel()
        // 여러 친구(docs/feature-friends.md): 나온 친구가 꼬마, 어른이 될 때 문 앞에 알이 하나 찾아오고, 쌓이지 않는다.
        store.habitat.current?.hatched = true
        store.habitat.current?.activeSeconds = PetStage.little.start - 1
        store.addGrowth(5)
        store.save()
        precondition(store.doorEgg != nil && store.raisingCount == 1, "꼬마가 되면 문 앞에 알")
        // 첫 화면 알약과 메뉴 막대 느낌표는 같은 조건이다(EOLLA-251).
        precondition(store.menuBarNewEgg, "알이 오면 메뉴 막대 느낌표")
        let firstDoor = store.doorEgg!.id
        store.habitat.current?.activeSeconds = PetStage.grown.start - 1
        store.addGrowth(5)
        store.save()
        precondition(store.doorEgg?.id == firstDoor, "문 앞 알은 하나만 기다리고 쌓이지 않음")
        // 어른이 아닌 친구로 되돌려 데려오기를 확인한다: 알이 나오고 지금 친구는 우리 집에서 쉰다.
        store.habitat.current?.activeSeconds = PetStage.little.start
        let walker = store.current!.id
        store.takeDoorEgg()
        precondition(store.current?.id == firstDoor && store.resting.map(\.id) == [walker] && store.doorEgg == nil && store.raisingCount == 2, "문 앞 알 데려오기")
        precondition(!store.menuBarNewEgg, "알을 받으면 메뉴 막대 느낌표 사라짐")
        // 우리 집 친구와 바꾸기. 나온 친구만 자란다.
        let restingBefore = store.resting.first!.activeSeconds
        store.bringOutResting(walker)
        store.addGrowth(60)
        store.save()
        precondition(store.current?.id == walker && store.resting.first?.id == firstDoor && store.resting.first!.activeSeconds == 0 && store.current!.activeSeconds >= restingBefore + 60, "친구 바꾸기와 나온 친구만 자람")
        // 자리는 세 마리까지. 꽉 차면 문 앞 알을 데려올 수 없다.
        store.habitat.resting = (store.resting) + [PetRecord(species: "gecko", family: "lizard")]
        store.habitat.doorEgg = PetRecord(species: "frilled", family: "lizard")
        precondition(store.raisingCount == 3 && !store.hasRoom, "자리 셋")
        precondition(!store.menuBarNewEgg, "받을 수 없는 알은 메뉴 막대 느낌표 없음")
        store.takeDoorEgg()
        precondition(store.doorEgg != nil && store.current?.id == walker, "꽉 차면 데려오지 않음")
        // 저장하고 다시 읽어도 우리 집이 남는다. 꽉 찬 채 남은 문 앞 알은 불러올 때 지나간다(EOLLA-45).
        store.save()
        let reloaded = PetStore(defaults: defaults, startTimer: false)
        precondition(reloaded.resting.count == 2 && reloaded.doorEgg == nil, "우리 집 저장, 꽉 찬 채 남은 문 앞 알은 지나감")
        // 친구를 바꾸면 앞 친구의 순간 상태(깨는 연출, 먹던 것, 배부름)는 넘어가지 않는다.
        store.hatching = true
        store.bringOutResting(store.resting[0].id)
        precondition(!store.hatching && store.meal == nil && !store.isFull, "바꾼 친구에게 앞 친구 상태가 넘어가지 않음")
        // 펫 바꾸기 개편(docs/feature-friends.md 5절): 다 자란 펫도 다시 데리고 나오고, 한 곳에만 있으며, 자리 셋에 들어가지 않는다.
        func grownPet(_ species: String = "gecko") -> PetRecord { var pet = PetRecord(species: species, family: "lizard"); pet.hatched = true; pet.activeSeconds = PetStage.grown.start + 100; return pet }
        let adult = grownPet()
        store.habitat.collection.append(adult)
        let slotsBefore = store.raisingCount
        let speciesBefore = Set(store.habitat.collection.map(\.species))
        precondition(store.canBringOut(adult.id), "자리가 차 있어도 다 자란 펫은 데리고 나올 수 있음")
        store.bringOut(id: adult.id, source: "check")
        precondition(store.current?.id == adult.id && !store.grownPets.contains { $0.id == adult.id } && store.current?.lastOutAt != nil, "다 자란 펫 데리고 나오기와 한 곳에만 있음")
        precondition(store.raisingCount == slotsBefore, "다 자란 펫은 자리 셋에 들어가지 않음")
        precondition(Set(store.habitat.collection.map(\.species) + [store.current].compactMap { $0?.isGrown == true ? $0?.species : nil }) == speciesBefore, "데리고 나와도 도감 종 기록(다 자란 나온 펫 포함)은 그대로")
        let doorBefore = store.doorEgg?.id
        store.addGrowth(600)
        precondition(store.doorEgg?.id == doorBefore, "다 자란 펫이 자라도 문 앞 알이 새로 오지 않음")
        store.bringOut(id: store.resting[0].id, source: "check")
        precondition(store.grownPets.filter { $0.id == adult.id }.count == 1 && store.current?.id != adult.id, "바꾸면 다 자란 펫은 도감 기록으로 한 번만 돌아감")
        precondition(store.allPets.dropFirst().first(where: \.isGrown)?.id == adult.id, "내 펫 목록은 최근에 나온 순서")
        // 도감(EOLLA-26): 알이 아닌 내 펫은 단계와 칸에 상관없이 모두 오르고, 나온 펫이 먼저다.
        let dex = store.dexPets
        precondition(dex.first?.id == store.current?.id || store.current?.stage == .egg, "도감은 나온 펫이 먼저")
        precondition(Set(dex.map(\.id)) == Set(store.habitat.ownedPets.filter { $0.stage != .egg }.map(\.id)), "도감은 알을 뺀 모든 내 펫")
        precondition(PetStage.baby.revealsSpecies && PetStage.little.revealsSpecies && !PetStage.egg.revealsSpecies, "종은 아기부터 드러남")
        var stranger = grownPet(); stranger.species = "unknown"
        store.habitat.collection.append(stranger)
        precondition(!store.canBringOut(stranger.id), "모르는 종의 다 자란 펫은 데리고 나오지 않음")
        store.habitat.collection.removeAll { $0.id == stranger.id }
        // iCloud: 한 Mac에서는 데리고 나왔고 다른 Mac에서는 도감 기록에 있으면 겹치지 않고 합친다. 두 Mac이 서로 다른 다 자란 펫을 데리고 나와도 잃지 않는다.
        var outHere = SavedHabitat(); var outThere = grownPet("frilled")
        outHere.current = adult; outHere.current?.meals = ["fruit": 2]; outHere.updatedAt = Date()
        var stored = SavedHabitat(); stored.collection = [adult, outThere]; stored.collection[0].meals = ["cricket": 1]; stored.updatedAt = Date().addingTimeInterval(-60)
        let joined = PetStore.merged(local: outHere, remote: stored, preferCloud: false)
        precondition(joined.current?.id == adult.id && !joined.collection.contains { $0.id == adult.id } && joined.current?.meals == ["fruit": 2, "cricket": 1] && joined.collection.contains { $0.id == outThere.id }, "다른 Mac의 도감 기록과 나온 다 자란 펫이 겹치지 않음")
        outThere.lastOutAt = Date()
        var otherMac = SavedHabitat(); otherMac.current = outThere; otherMac.collection = [adult]; otherMac.updatedAt = Date().addingTimeInterval(60)
        let both = PetStore.merged(local: outHere, remote: otherMac, preferCloud: false)
        precondition(both.current?.id == outThere.id && both.collection.filter { $0.id == adult.id }.count == 1, "두 Mac이 서로 다른 다 자란 펫을 데리고 나와도 잃지 않음")
        var resetThere = SavedHabitat(); resetThere.resetAt = Date().addingTimeInterval(30); resetThere.updatedAt = resetThere.resetAt
        precondition(PetStore.merged(local: outHere, remote: resetThere, preferCloud: false).collection.contains { $0.id == adult.id }, "예전 재설정(지운 ID 없음)은 다 자란 펫을 남김")
        // EOLLA-181: 다른 Mac에서 재설정해 지운 다 자란 펫은 이 Mac 기록과 합쳐도 되살아나지 않는다. 어느 쪽이 최신이어도 같다.
        var wipedThere = SavedHabitat(); wipedThere.resetAt = Date().addingTimeInterval(30); wipedThere.removedPetIDs = [adult.id, outThere.id]; wipedThere.updatedAt = wipedThere.resetAt
        for prefer in [false, true] {
            let wiped = PetStore.merged(local: outHere, remote: wipedThere, preferCloud: prefer)
            precondition(!wiped.ownedPets.contains { $0.id == adult.id || $0.id == outThere.id }, "재설정으로 지운 다 자란 펫은 되살아나지 않음")
        }
        var doubled = SavedHabitat(); doubled.collection = [adult, adult]
        precondition(PetStore.normalized(doubled).collection.count == 1, "이전 버전이 겹쳐 둔 도감 기록 정리")
        // iCloud 합치기: 어느 쪽이 최신이든 키우던 친구는 잃지 않고, 같은 친구가 겹치지 않으며, 처음부터 다시 한 친구는 되살리지 않는다.
        func raising(_ seconds: Double, _ species: String = "gecko") -> PetRecord { var pet = PetRecord(species: species, family: "lizard"); pet.hatched = true; pet.activeSeconds = seconds; return pet }
        var mine = SavedHabitat()
        mine.current = raising(50000); mine.resting = [raising(100)]; mine.doorEgg = PetRecord(species: "frilled", family: "lizard"); mine.updatedAt = Date()
        var theirs = SavedHabitat()
        theirs.current = raising(2000, "frilled"); theirs.updatedAt = Date().addingTimeInterval(60)
        let newer = PetStore.merged(local: mine, remote: theirs, preferCloud: false)
        precondition(newer.current?.id == theirs.current?.id && Set((newer.resting ?? []).map(\.id)) == [mine.current!.id, mine.resting![0].id], "다른 Mac의 친구가 최신이어도 이 Mac의 친구를 잃지 않음")
        precondition(newer.doorEgg == nil, "합쳐서 자리가 차면 문 앞 알은 지나감(EOLLA-45)")
        var oldVersion = mine
        oldVersion.resting = nil; oldVersion.doorEgg = nil; oldVersion.updatedAt = Date().addingTimeInterval(60)
        let fromOld = PetStore.merged(local: mine, remote: oldVersion, preferCloud: false)
        precondition(fromOld.resting?.count == 1 && fromOld.doorEgg != nil, "우리 집 칸이 없는 이전 버전 기록이 우리 집을 지우지 않음")
        var took = SavedHabitat()
        took.current = mine.doorEgg; took.resting = [mine.current!] + mine.resting!; took.updatedAt = Date().addingTimeInterval(90)
        let afterTake = PetStore.merged(local: mine, remote: took, preferCloud: false)
        precondition(afterTake.doorEgg == nil && afterTake.current?.id == mine.doorEgg?.id && afterTake.resting?.count == 2, "다른 Mac에서 데려온 문 앞 알이 겹치지 않음")
        var reset = SavedHabitat()
        reset.resetAt = Date().addingTimeInterval(30); reset.updatedAt = reset.resetAt
        let afterReset = PetStore.merged(local: mine, remote: reset, preferCloud: false)
        precondition(afterReset.current == nil && (afterReset.resting ?? []).isEmpty && afterReset.doorEgg == nil, "다른 Mac에서 처음부터 다시 한 친구는 되살리지 않음")
        // EOLLA-29: 우선하는 기록에 같은 ID가 문 앞 알로 남아 있어도 이미 키운 펫을 잃거나 알로 되돌리지 않는다.
        var hodu = raising(3000); var maru = raising(40000)
        maru.name = "마루"; hodu.name = "호두"
        var keeper = SavedHabitat(); keeper.current = hodu; keeper.resting = [maru]; keeper.updatedAt = Date()
        var stale = SavedHabitat(); stale.current = hodu; stale.doorEgg = maru; stale.doorEgg?.activeSeconds = 0; stale.doorEgg?.hatched = false; stale.updatedAt = Date().addingTimeInterval(60)
        for prefer in [false, true] {
            let kept = PetStore.merged(local: keeper, remote: stale, preferCloud: prefer)
            precondition(kept.resting?.first { $0.id == maru.id }?.activeSeconds == 40000 && kept.doorEgg?.id != maru.id, "문 앞 알과 ID가 겹쳐도 키운 펫을 지킴")
            let again = PetStore.merged(local: kept, remote: stale, preferCloud: prefer)
            precondition(again.ownedPets.contains { $0.id == maru.id }, "다시 합쳐도 키운 펫이 남음")
        }
        // 어른 기록과 다른 Mac의 쉬는 꼬마 기록이 만나면 어른으로 남는다.
        var grownMaru = maru; grownMaru.activeSeconds = PetStage.grown.start + 10
        var adultSide = SavedHabitat(); adultSide.current = hodu; adultSide.collection = [grownMaru]; adultSide.updatedAt = Date()
        var kidSide = SavedHabitat(); kidSide.current = hodu; kidSide.resting = [maru]; kidSide.updatedAt = Date().addingTimeInterval(60)
        let grownBack = PetStore.merged(local: adultSide, remote: kidSide, preferCloud: false)
        precondition(grownBack.collection.contains { $0.id == maru.id && $0.isGrown } && !(grownBack.resting ?? []).contains { $0.id == maru.id }, "어른이 꼬마로 돌아가지 않음")
        // 이름은 마지막으로 고친 쪽을 따른다. 우선하는 기록이 아니어도 그렇다.
        var renamed = grownMaru; renamed.name = "보리"; renamed.renamedAt = Date().addingTimeInterval(30)
        var renamedSide = SavedHabitat(); renamedSide.current = hodu; renamedSide.collection = [renamed]; renamedSide.updatedAt = Date().addingTimeInterval(-60)
        precondition(PetStore.merged(local: adultSide, remote: renamedSide, preferCloud: false).collection.first { $0.id == maru.id }?.name == "보리", "나중에 고친 이름을 따름")
        // 우선하는 기록의 나온 칸이 비어 있으면 반대쪽에서 나와 있던 어른을 그대로 데리고 나온다.
        var emptySide = SavedHabitat(); emptySide.updatedAt = Date().addingTimeInterval(60)
        var adultOut = SavedHabitat(); adultOut.current = grownMaru; adultOut.updatedAt = Date()
        precondition(PetStore.merged(local: adultOut, remote: emptySide, preferCloud: false).current?.id == maru.id, "나와 있던 어른이 빈 칸에 밀려나지 않음")
        // 새 초기화는 화면에서 비운 개체만 지운다. 시계가 늦은 Mac에서 초기화 전 시각으로 데려온 새 펫도 남는다.
        var cleared = SavedHabitat(); cleared.resetAt = Date().addingTimeInterval(120); cleared.removedPetIDs = [hodu.id]; cleared.updatedAt = cleared.resetAt
        var skewed = SavedHabitat(); skewed.current = maru; skewed.resting = [hodu]; skewed.updatedAt = Date()
        let afterSkew = PetStore.merged(local: skewed, remote: cleared, preferCloud: false)
        precondition(afterSkew.ownedPets.contains { $0.id == maru.id } && !afterSkew.ownedPets.contains { $0.id == hodu.id }, "초기화로 비운 개체만 지움")
        // 수정 시각이 같으면 어느 쪽에서 합쳐도 같은 펫이 나온다.
        var tieA = SavedHabitat(); tieA.current = hodu; tieA.updatedAt = Date(timeIntervalSinceReferenceDate: 800_000_000)
        var tieB = SavedHabitat(); tieB.current = maru; tieB.updatedAt = tieA.updatedAt
        precondition(PetStore.merged(local: tieA, remote: tieB, preferCloud: false).current?.id == PetStore.merged(local: tieB, remote: tieA, preferCloud: false).current?.id, "같은 시각이면 같은 결과")
        // 이 빌드가 모르는 종이 도감에 있으면 손상 데이터로 보고 덮지 않는다. 모르는 털색은 바꾸지 않고 둔다.
        var unknownGrown = SavedHabitat(); unknownGrown.current = hodu; unknownGrown.collection = [PetRecord(species: "future-species", family: "lizard")]
        precondition(!PetStore.isValid(unknownGrown), "도감의 모르는 종도 손상 데이터")
        var oddColor = SavedHabitat(); oddColor.current = hodu; oddColor.current?.color = "future-color"
        precondition(PetStore.migrated(oddColor).current?.color == "future-color", "모르는 털색은 그대로 둠")
        // 우리 집에 모르는 종이 있으면 손상 데이터로 보고 원본을 지킨다.
        var broken = store.habitat
        broken.resting = [PetRecord(species: "unknown", family: "lizard")]
        precondition(!PetStore.isValid(broken) && PetStore.isValid(store.habitat), "우리 집 손상 데이터")
        // 디버그 펫 지우기는 지운 ID를 남겨, 지우기 전 기록이 남은 다른 Mac과 합쳐도 되살아나지 않는다(EOLLA-35).
        let debugGrown = grownPet()
        store.habitat.collection.append(debugGrown)
        var beforeRemove = store.habitat; beforeRemove.updatedAt = Date().addingTimeInterval(-60)
        let oldCutoff = store.habitat.resetCutoff
        store.debugRemovePet(debugGrown.id)
        precondition(!store.grownPets.contains { $0.id == debugGrown.id }, "디버그 펫 지우기는 어른을 지움")
        precondition(store.habitat.resetCutoff == oldCutoff, "지운 ID를 처음 남겨도 예전 재설정 기준은 그대로")
        for preferCloud in [false, true] {
            let afterMerge = PetStore.merged(local: store.habitat, remote: beforeRemove, preferCloud: preferCloud)
            precondition(!afterMerge.ownedPets.contains { $0.id == debugGrown.id }, "디버그로 지운 펫은 iCloud 합치기에서 되살아나지 않음")
        }
        // 어른 펫의 모습 고르기(EOLLA-204). 보이는 모습만 바뀌고 진짜 단계와 기록은 그대로다.
        var styled = grownPet()
        precondition(styled.shownStage == .grown && styled.look == nil, "이전 데이터는 어른 모습")
        let plainJSON = String(decoding: try JSONEncoder().encode(styled), as: UTF8.self)
        precondition(!plainJSON.contains("look"), "모습을 고르지 않으면 저장 JSON이 그대로")
        styled.look = "baby"
        precondition(styled.shownStage == .baby && styled.stage == .grown && styled.isGrown && styled.modelID == styled.modelID(for: .baby), "아기 모습을 고른 어른")
        for odd in ["egg", "future-stage", "grown"] {
            styled.look = odd
            precondition(styled.shownStage == .grown && styled.modelID == styled.modelID(for: .grown), "모르는 모습이나 알은 어른 모습으로")
        }
        let futureJSON = String(decoding: try JSONEncoder().encode(styled), as: UTF8.self).replacingOccurrences(of: "\"look\":\"grown\"", with: "\"look\":\"teen\"")
        let futureRecord = try JSONDecoder().decode(PetRecord.self, from: Data(futureJSON.utf8))
        precondition(futureRecord.shownStage == .grown, "나중 버전의 모습 값도 읽힘")
        var young = PetRecord(species: "gecko", family: "lizard"); young.hatched = true; young.activeSeconds = PetStage.little.start; young.look = "baby"
        precondition(young.shownStage == .little, "어른이 아니면 고른 모습을 쓰지 않음")
        // 알이 깨거나 단계가 올라도 장면 키는 그대로다. 바뀌면 펫 바꾸기 연출이 부화와 성장 연출을 덮는다.
        var growing = PetRecord(species: "gecko", family: "lizard"); growing.hatched = false
        let growingKey = growing.sceneKey
        growing.hatched = true
        for seconds in [0, PetStage.little.start, PetStage.grown.start] { growing.activeSeconds = seconds; precondition(growing.sceneKey == growingKey, "부화와 성장에는 장면 키가 그대로") }
        let lookPet = grownPet()
        store.habitat.collection.append(lookPet)
        let lookKey = lookPet.sceneKey
        store.setLook(.egg, id: lookPet.id)
        precondition(store.grownPets.first { $0.id == lookPet.id }?.look == nil, "알 모습은 고를 수 없음")
        store.setLook(.little, id: lookPet.id)
        let chosenLook = store.grownPets.first { $0.id == lookPet.id }
        precondition(chosenLook?.shownStage == .little && chosenLook?.lookChangedAt != nil && chosenLook?.sceneKey != lookKey, "다 자란 펫의 모습 고르기")
        store.bringOut(id: lookPet.id, source: "check")
        precondition(store.current?.shownStage == .little && store.modelID == lookPet.modelID(for: .little) && store.dexPets.contains { $0.id == lookPet.id && $0.stage == .grown }, "고른 모습으로 나오고 도감은 어른")
        precondition(store.growthMoment == nil, "고른 모습이면 다 자란 순간 문구 없음")
        store.setLook(.grown, id: lookPet.id)
        precondition(store.current?.look == nil && store.current?.shownStage == .grown, "나와 있는 펫을 어른 모습으로 되돌림")
        if let raising = store.resting.first {
            store.setLook(.baby, id: raising.id)
            precondition(store.resting.first { $0.id == raising.id }?.look == nil, "자라는 펫은 모습을 고를 수 없음")
        }
        // iCloud 합치기: 나중에 고른 모습을 따르고, 이 필드를 모르는 이전 버전이 빼고 올린 기록에는 지지 않는다.
        var picked = grownPet(); picked.look = "baby"; picked.lookChangedAt = Date()
        var unaware = picked; unaware.look = nil; unaware.lookChangedAt = nil; unaware.activeSeconds += 600
        var reverted = picked; reverted.look = nil; reverted.lookChangedAt = Date().addingTimeInterval(60)
        for preferTheirs in [false, true] {
            precondition(PetStore.mergedRecord(picked, unaware, preferTheirs: preferTheirs).look == "baby" && PetStore.mergedRecord(unaware, picked, preferTheirs: preferTheirs).look == "baby", "이전 버전 기록과 합쳐도 고른 모습 유지")
            precondition(PetStore.mergedRecord(picked, reverted, preferTheirs: preferTheirs).look == nil && PetStore.mergedRecord(reverted, picked, preferTheirs: preferTheirs).look == nil, "나중에 어른으로 되돌린 쪽을 따름")
        }
        var laterSave = SavedHabitat(); laterSave.collection = [unaware]; laterSave.updatedAt = Date().addingTimeInterval(120)
        var earlierSave = SavedHabitat(); earlierSave.collection = [picked]; earlierSave.updatedAt = Date()
        precondition(PetStore.merged(local: earlierSave, remote: laterSave, preferCloud: true).collection.first?.look == "baby", "더 최근인 이전 버전 저장과 합쳐도 고른 모습 유지")
        // 처음부터 다시 하면 모두 비운다.
        let grownOut = grownPet("frilled")
        store.habitat.collection.append(grownOut)
        store.bringOut(id: grownOut.id, source: "check")
        store.abandon()
        precondition(store.resting.isEmpty && store.doorEgg == nil, "재설정하면 쉬는 펫과 문 앞 알도 비움")
        precondition(!store.grownPets.contains { $0.id == grownOut.id } && store.habitat.removedPetIDs?.contains(grownOut.id) == true, "재설정하면 데리고 나와 있던 다 자란 펫도 지우고 ID를 남김")
        store.adopt()
        // 온보딩: 미리 뽑은 종과 지은 이름으로 분양한다. 온보딩처럼 무료 종만 뽑는다(ContentView, allowPaid: false).
        // 유료까지 뽑으면 3% 확률로 사지 않은 유료 품종이 걸려 adopt가 다른 무료 종으로 바꿔 주고, 이 검사가 가끔 멈췄다.
        store.abandon()
        let drawn = store.drawSpecies(allowPaid: false)
        store.adopt(species: drawn, color: "rose", name: "아주아주아주아주아주 긴 이름입니다")
        precondition(store.current?.color == PetContent.resolveColor(species: drawn, "rose") && (PetContent.colors(species: drawn).isEmpty || PetContent.colors(species: drawn).contains { $0.id == store.current?.color }), "온보딩에서 뽑은 색으로 분양(털색이 없는 시험 종족은 예전 팔레트)")
        precondition(store.current?.species == drawn && store.current?.name?.count == PetStore.nameLimit, "지정한 종과 이름으로 분양")
        // 먹이: 알은 먹지 않고, 종족이 먹는 음식만 메뉴에 나오며, 10분 안 네 번째 간식은 거절한다.
        precondition(store.foods(.snack).isEmpty && store.foods(.drink).isEmpty, "알은 먹이 메뉴 없음")
        store.habitat.current?.activeSeconds = PetStage.grown.start
        store.habitat.current?.hatched = true
        store.habitat.current?.species = "gecko"
        store.habitat.current?.family = "lizard"
        precondition(store.foods(.snack).map(\.id) == ["cricket", "fruit"] && store.foods(.drink).map(\.id) == ["water"], "도마뱀 음식 메뉴")
        precondition(PetFood.menu(family: "test-turtle").map(\.id) == ["sponge", "water"], "종족마다 다른 음식")
        precondition(PetFood.menu(family: "cat").map(\.id) == ["fish", "chicken", "water"] && PetFood.menu(family: "dog").map(\.id) == ["bone", "sweetpotato", "water"] && PetFood.menu(family: "turtle").map(\.id) == ["jellyfish", "fruit", "water"] && PetFood.menu(family: "seal").map(\.id) == ["fish", "clam", "water"], "종족마다 간식 둘과 물")
        precondition(PetContent.family(of: "cheese")?.id == "cat" && PetContent.family(of: "nureong")?.id == "dog", "종으로 종족 찾기")
        // 유료 품종: 무작위 알에서는 나오지 않고, 사지 않았으면 골라도 무료 종으로 받는다. 없앤 품종은 남은 무료 품종으로 옮긴다.
        for family in ["cat", "dog"] {
            guard let item = PetContent.family(family) else { preconditionFailure("\(family) 종족 데이터") }
            precondition(item.freeSpecies.count == 3 && item.species.filter(\.paid).count >= 4 && item.species.allSatisfy { ($0.colors?.count ?? 0) >= 2 }, "\(family) 무료 셋, 유료 넷 이상, 종마다 털색 둘 이상")
            for _ in 0..<200 { precondition(PetContent.species(item.draw(excluding: []))?.paid == false, "\(family) 유료 품종은 무작위로 나오지 않음") }
        }
        // 무료 알에서 유료 품종은 3%로만 나온다(2026-11-18). 첫 알처럼 allowPaid가 false면 나오지 않는다.
        for _ in 0..<200 { precondition(PetContent.drawSpecies(excluding: [], allowPaid: false).flatMap(PetContent.species)?.paid == false, "첫 알 뽑기에서는 유료 품종 없음") }
        // 새 알 확률 화면의 종족별 확률은 합이 97%이고, 무료 품종을 다 만난 종족은 0%로 남는다(PetContent.familyOdds).
        let odds = PetContent.familyOdds(excluding: [])
        precondition(abs(odds.reduce(0) { $0 + $1.chance } - (1 - PetFamily.paidChance)) < 0.0001, "종족별 확률의 합")
        let catFree = Set(PetContent.family("cat")?.freeSpecies.map(\.id) ?? [])
        let catOdds = PetContent.familyOdds(excluding: catFree)
        precondition(catOdds.first { $0.family.id == "cat" }?.chance == 0, "다 만난 종족은 0%로 남음")
        precondition(abs(catOdds.reduce(0) { $0 + $1.chance } - (1 - PetFamily.paidChance)) < 0.0001, "다 만난 종족이 있어도 합은 같음")
        // hatched가 빠진 이전 기록: 30분 전이면 알로 합치고, 넘으면 깬 것으로 합친다.
        var oldEgg = PetRecord(species: "gecko", color: "olive"); oldEgg.hatched = nil; oldEgg.activeSeconds = 60
        var newEgg = oldEgg; newEgg.hatched = false
        precondition(PetStore.mergedRecord(oldEgg, newEgg, preferTheirs: false).hatched == false && oldEgg.eggLabel != nil, "이전 기록의 알은 알로 남음")
        precondition(!BreedShop.shared.owns("corgi") && PetContent.species("corgi")?.product == "dev.hidly.eolla.breed.corgi", "산 적 없는 유료 품종")
        // 판타지 색 없앰(EOLLA-159): 새 알은 실제 털색만 받고, 예전 판타지 색(파랑, 보라, 분홍, 청록, 초록)과 그 옛 이름은
        // 털색이 있는 모든 종에서 실제 털색으로 옮긴다. 같은 입력이면 늘 같은 털색이라 두 Mac이 합쳐도 색이 오가지 않는다.
        for family in PetContent.allFamilies {
            for species in family.species where !(species.colors ?? []).isEmpty {
                let own = Set(species.colors!.map(\.id))
                precondition(PetContent.colors(species: species.id).map(\.id) == species.colors!.map(\.id), "\(species.id) 색 목록은 실제 털색뿐")
                for _ in 0..<50 { precondition(own.contains(PetContent.randomColor(species: species.id)), "\(species.id) 새 알은 실제 털색") }
                for old in ["blue", "iris", "rose", "ocean", "grove", "sky", "lavender", "peach", "mint", "sage"] {
                    let moved = PetContent.resolveColor(species: species.id, old)
                    precondition(own.contains(moved) && moved == PetContent.resolveColor(species: species.id, old), "\(species.id) 예전 판타지 색 \(old)은 실제 털색으로")
                }
                for real in own { precondition(PetContent.resolveColor(species: species.id, real) == real, "\(species.id) 실제 털색 \(real)은 그대로") }
            }
        }
        precondition(PetContent.resolveColor(species: "cheese", "ember") != "ember", "예전 주황도 실제 털색으로")
        // 같은 종의 털색끼리는 흰 털 보정을 거친 칠한 색으로 CIELAB 거리 12 이상 달라야 한다(EOLLA-255, docs/eolla-rules.md 7-3).
        // 비숑 세 색이 보정에 걸려 한 색으로 보였다. 포인트와 얼룩 품종(랙돌, 점박이)은 몸색이 같아도 무늬 색이 다르면 된다. 원래 흰 품종은 뺀다.
        func lab(_ c: NSColor) -> [CGFloat] {
            let c = c.usingColorSpace(.sRGB)!
            let lin = { (v: CGFloat) in v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            let (r, g, b) = (lin(c.redComponent), lin(c.greenComponent), lin(c.blueComponent))
            let f = { (t: CGFloat) in t > 0.008856 ? pow(t, 1.0 / 3) : 7.787 * t + 16.0 / 116 }
            let x: CGFloat = f((0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047)
            let y: CGFloat = f(0.2126 * r + 0.7152 * g + 0.0722 * b)
            let z: CGFloat = f((0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883)
            return [116 * y - 16, 500 * (x - y), 200 * (y - z)]
        }
        func distance(_ a: NSColor, _ b: NSColor) -> CGFloat { zip(lab(a), lab(b)).map { ($0 - $1) * ($0 - $1) }.reduce(0, +).squareRoot() }
        for family in PetContent.allFamilies {
            for species in family.species where !["snow", "baekgu"].contains(species.id) {
                let tints = (species.colors ?? []).map { PetTint("\(species.id)/\($0.id)") }
                for i in tints.indices { for j in tints.indices where j > i {
                    let gap = max(distance(tints[i].body, tints[j].body), distance(tints[i].stripe, tints[j].stripe), distance(tints[i].color(slot: "mark"), tints[j].color(slot: "mark")))
                    precondition(gap >= 12, "\(species.id) 털색 \(species.colors![i].id)와 \(species.colors![j].id)가 너무 비슷함(\(Int(gap)))")
                } }
            }
        }
        // 이미 판타지 색을 가진 펫: 나온 펫, 쉬는 펫, 기다리는 펫, 다 자란 펫, 문 앞 알 모두 읽을 때 실제 털색으로 바뀐다.
        var fantasyPets = SavedHabitat()
        fantasyPets.current = PetRecord(species: "cheese", color: "iris", family: "cat")
        fantasyPets.resting = [PetRecord(species: "nureong", color: "blue", family: "dog")]
        fantasyPets.waiting = [PetRecord(species: "corgi", color: "rose", family: "dog")]
        fantasyPets.collection = [PetRecord(species: "gecko", color: "grove", family: "lizard")]
        fantasyPets.doorEgg = PetRecord(species: "snow", color: "ocean", family: "cat")
        let realPets = PetStore.migrated(fantasyPets)
        for pet in realPets.ownedPets + [realPets.doorEgg].compactMap({ $0 }) {
            precondition(PetContent.colors(species: pet.species).contains { $0.id == pet.color }, "가진 판타지 색 펫 \(pet.species)도 실제 털색으로")
        }
        // 알 색: 무료 알은 펫 색(9색 중 하나), 유료로 고른 알은 품종 털색 알이고, 부화하면 펫 색으로 돌아간다.
        var paidEgg = PetRecord(species: "corgi", color: "sable", family: "dog")
        precondition(paidEgg.sceneColor == "paid:corgi/sable" && PetRecord(species: "nureong", color: "golden", family: "dog").sceneColor == "nureong/golden", "유료 알은 펫 색 알에 금빛 별")
        paidEgg.hatched = true
        paidEgg.activeSeconds = PetStage.baby.start
        precondition(paidEgg.sceneColor == "corgi/sable", "부화한 유료 품종은 펫 색")
        var oldCats = SavedHabitat()
        oldCats.current = PetRecord(species: "calico", family: "cat")
        oldCats.collection = [PetRecord(species: "badugi", family: "dog")]
        let movedCats = PetStore.migrated(oldCats)
        precondition(movedCats.current?.species == "cheese" && movedCats.collection.first?.species == "spotty", "없앤 고양이와 강아지 품종 옮기기")
        var reactions: [PetMeal.Reaction] = []
        for food in ["cricket", "fruit", "water", "fruit", "cricket"] {
            store.feed(food, side: 1)
            reactions.append(store.meal!.reaction)
            store.finishMeal(store.meal!.id)
        }
        precondition(reactions == [.favorite, .normal, .normal, .normal, .full], "좋아하는 음식, 물은 배부름에 안 셈, 네 번째 간식 거절: \(reactions)")
        store.feed("water", side: 1)
        precondition(store.meal?.reaction == .normal, "배불러도 물은 마심")
        store.feed("fruit", side: 1)
        precondition(store.meal?.food == "water", "먹는 중에는 새 먹이를 받지 않음")
        store.hold(true)
        store.hold(false)
        precondition(store.meal == nil, "끌면 먹기를 멈춤")
        // 들고 있는 동안 화면 잠금 해제 반기기가 와도 들린 채로 버둥댄다. 기쁨으로 바뀌면 앉은 모델이 끌려다녔다(EOLLA-212).
        store.hold(true)
        store.welcomeBack()
        precondition(store.mood == .held, "들린 동안 반기기가 들림을 덮지 않음: \(store.mood)")
        store.hold(false)
        store.feed("water", side: 1)
        precondition(store.meal == nil && store.mealResting && !store.canFeed, "끌어서 멈춰도 먹이를 준 뒤 5초 안에는 다시 주지 못함")
        store.feed("bone", side: 1)
        precondition(store.meal == nil, "종족이 먹지 않는 음식은 주지 못함")
        precondition(store.current?.meals == ["cricket": 1, "fruit": 2, "water": 2], "거절한 간식은 세지 않고 먹은 횟수 저장: \(store.current?.meals ?? [:])")
        precondition(PetStore(defaults: defaults, startTimer: false).current?.meals?["water"] == 2, "먹은 횟수 저장")
        // 성장 시간은 매초 기록에 쓰지 않고 모았다가, 저장할 때 옮긴다(화면을 매초 다시 그리지 않게).
        let grown = store.current!.activeSeconds
        try await Task.sleep(for: .milliseconds(200))
        store.tick()
        precondition(store.current!.activeSeconds == grown, "경계를 넘지 않으면 기록을 바로 바꾸지 않음")
        store.save()
        precondition(store.current!.activeSeconds > grown, "저장할 때 모아 둔 성장 시간을 옮김")
        // 날씨: 비와 눈이 기온보다 먼저, 5도 이하 추움, 30도 이상 더움. 더우면 발열과 같은 모습.
        precondition(PetWeather.classify(condition: "heavyRain", celsius: 2) == .rain && PetWeather.classify(condition: "flurries", celsius: 10) == .snow, "비와 눈")
        precondition(PetWeather.classify(condition: "clear", celsius: 5) == .cold && PetWeather.classify(condition: "mostlyClear", celsius: 31) == .hot && PetWeather.classify(condition: "cloudy", celsius: 18) == nil, "기온")
        precondition(PetStore.mood(for: .hot) == .warm && PetStore.mood(for: nil) == .idle, "날씨 기분")
        // 지운 장소 기억하기(EOLLA-185): 이전 버전이 남긴 칸별 머문 시간은 저장소를 열 때 지우고, 설정에 남은 places 값이 있어도 읽힌다.
        defaults.set(Data("{}".utf8), forKey: "eolla.places.v1")
        _ = PetStore(defaults: defaults, startTimer: false)
        precondition(defaults.data(forKey: "eolla.places.v1") == nil, "이전 버전의 장소 기록을 지움")
        let oldPreferences = try! JSONDecoder().decode(PetPreferences.self, from: Data(#"{"visible":true,"size":1,"reducedMotion":false,"places":true}"#.utf8))
        precondition(oldPreferences.visible, "places가 남은 이전 설정도 읽음")
        // iCloud 보관 동의는 기본이 꺼짐이고 설정으로 저장된다.
        precondition(!store.cloudSync, "동의 전에는 iCloud를 쓰지 않음")
        store.setCloudSync(true)
        precondition(PetStore(defaults: defaults, startTimer: false).cloudSync, "iCloud 보관 동의 저장")
        // 돌봄 수치는 실제 사용 시간만 누적하고 간격마다 한 번 알린다.
        var care = PetCareState()
        care.advance(7200)
        precondition(care.hunger.percent(interval: 14400) == 50 && care.thirst.percent(interval: 7200) == 100, "간식 4시간과 물 2시간")
        precondition(!care.hunger.isDue(interval: 14400) && care.thirst.isDue(interval: 7200), "종류별 알림 경계")
        care.thirst.remindedAt = care.thirst.elapsed
        care.advance(7199)
        precondition(!care.thirst.isDue(interval: 7200), "반복 알림 간격 유지")
        care.advance(1)
        precondition(care.thirst.isDue(interval: 7200) && care.hunger.isDue(interval: 14400), "동시 알림 판정")
        let oldCare = care
        care.thirst.satisfy()
        precondition(care.merged(with: oldCare).thirst.elapsed == 0, "새 물 주기 기록이 오래된 동기화보다 우선")
        care.advance(.nan)
        precondition(care.thirst.elapsed == 0, "잘못된 경과 시간 무시")
        var carePet = PetRecord(species: "gecko")
        carePet.hatched = true
        carePet.activeSeconds = PetStage.baby.start
        carePet.care = oldCare
        var careHabitat = SavedHabitat()
        careHabitat.current = carePet
        defaults.set(try JSONEncoder().encode(careHabitat), forKey: "eolla.habitat.v1")
        let careStore = PetStore(defaults: defaults, startTimer: false)
        precondition(careStore.hungerPercent == 100 && careStore.thirstPercent == 100, "돌봄 수치 복원")
        precondition(careStore.snackReminderHours == 4 && careStore.waterReminderHours == 2, "기본 알림 간격")
        careStore.feed(careStore.foods(.drink).first!.id)
        precondition(careStore.hydrationPercent == 50 && careStore.hungerPercent == 100, "물 한 번은 수분을 절반만 채우고 포만감은 그대로")
        precondition(careStore.craving == [careStore.foods(.snack).first!.id], "배고프면 첫 간식을 떠올림")
        careStore.finishMeal(careStore.meal!.id)
        careStore.feed(careStore.foods(.drink).first!.id)
        precondition(careStore.hydrationPercent == 100, "물 두 번이면 가득 참")
        careStore.finishMeal(careStore.meal!.id)
        careStore.feed(careStore.foods(.snack).first!.id)
        precondition(careStore.fullnessPercent == 35, "간식 한 번은 포만감을 35%만 채움")
        precondition(careStore.craving.isEmpty, "돌본 뒤에는 떠올리는 음식 없음")
        careStore.finishMeal(careStore.meal!.id)
        careStore.feed(careStore.foods(.snack).first!.id)
        careStore.finishMeal(careStore.meal!.id)
        careStore.feed(careStore.foods(.snack).first!.id)
        precondition(careStore.fullnessPercent == 100, "간식 세 번이면 가득 참")
        careStore.updatePreferences { $0.snackReminderHours = 6; $0.waterReminderHours = 4; $0.careReminders = true }
        let restoredCare = PetStore(defaults: defaults, startTimer: false)
        precondition(restoredCare.snackReminderHours == 6 && restoredCare.waterReminderHours == 4 && restoredCare.habitat.preferences.careReminders == true, "알림 설정 저장")
        precondition(restoredCare.hungerPercent == 0 && restoredCare.thirstPercent == 0, "돌봄 후 수치 저장")
        let corrupt = Data("broken".utf8)
        defaults.set(corrupt, forKey: "eolla.habitat.v1")
        let recovery = PetStore(defaults: defaults, startTimer: false)
        recovery.adopt()
        recovery.abandon()
        recovery.save()
        precondition(recovery.storageMessage != nil && recovery.current == nil)
        precondition(defaults.data(forKey: "eolla.habitat.v1") == corrupt, "손상 원본 보존")
        // 거북은 공개한 종족이다(2026-12-17). 무료는 대모거북과 육지거북, 유료는 숲 정원과 산호 정원 거북이고 유료 둘은 전체 해금 묶음에 든다.
        precondition(PetContent.family(of: "hawksbill")?.id == "turtle" && PetContent.families.contains { $0.id == "turtle" }, "거북 종족 공개")
        precondition(PetContent.species("forest")?.paid == true && PetContent.species("coral")?.paid == true && PetContent.species("tortoise")?.paid == false && PetContent.species("hawksbill")?.paid == false, "거북 유료 둘, 무료 둘")
        precondition(BreedShop.bundleSpecies.isSuperset(of: ["forest", "coral", "russianblue", "poodle"]), "전체 해금 묶음에 모든 유료 품종")
        precondition(PetContent.allFamilies.filter { $0.hidden == true }.allSatisfy { family in family.species.allSatisfy { !BreedShop.bundleSpecies.contains($0.id) } }, "숨긴 종족의 유료 품종은 묶음에 넣지 않음")
        precondition(PetSceneController.hasModel("turtle-grown-hawksbill-walk") && PetSceneController.hasModel("turtle-baby-hawksbill-sleep"), "바다거북 자세 모델")
        // 물범은 1.2.0부터 보이는 종족이다. 바다코끼리는 유료 품종이라 무료 알에서는 3%로만 나온다.
        precondition(PetContent.families.contains { $0.id == "seal" } && PetContent.species("walrus")?.paid == true && PetContent.species("harp")?.paid == false, "물범 종족 공개, 바다코끼리 유료")
        // 모든 종족(숨긴 종족 포함)의 종마다 단계 모델이 있어야 한다. 종족 JSON에 종을 더하고 pet-models.json을 다시 만들지 않으면 디버그 창에서 그 종으로 바꿨을 때 펫이 사라졌다(물범, 2026-12-17).
        for family in PetContent.allFamilies { for item in family.species { for stage in PetStage.allCases where stage != .egg {
            precondition(PetSceneController.hasModel(family.modelID(stage: stage, species: item.id)), "\(family.id)/\(item.id) \(stage.rawValue) 모델이 pet-models.json에 없음")
        } } }
        // 등 위 친구(숲 정원의 새, 산호 정원의 물고기)는 어른 앉기와 걷기 모델에만 있고, 길을 따라가는 동안 끊기지 않고 등 위의 어떤 칸도 뚫지 않는다(EOLLA-263).
        for id in ["turtle-baby-forest", "turtle-little-coral", "turtle-grown-forest-sleep", "turtle-grown-coral-sleep", "turtle-grown-hawksbill"] {
            precondition(PetSceneController.model(id)?.buddy == nil, "\(id)에는 등 위 친구가 없음")
        }
        for id in ["turtle-grown-forest", "turtle-grown-forest-walk", "turtle-grown-coral", "turtle-grown-coral-walk"] {
            guard let model = PetSceneController.model(id), let plan = model.buddy else { preconditionFailure("\(id) 등 위 친구의 길") }
            // 길이 여럿이면(무작위로 고르는 길) 모두 같은 첫 점에서 시작해 돌아오고, 하나하나 끊기거나 뚫지 않아야 한다.
            precondition((plan.loops?.count ?? 1) >= 3, "\(id) 친구의 길은 여럿")
            for index in 0..<(plan.loops?.count ?? 1) {
                let total = PetSceneController.buddyLength(plan.loop(index))
                let start = PetSceneController.buddyPose(plan, loop: index, at: 0)
                precondition(simd_distance(start.position, SIMD3(plan.center[0], plan.center[1], plan.center[2])) < 0.001 && abs(start.yaw) < 0.001, "\(id) \(index)번 길 친구는 만든 자리에서 출발")
                let loop = PetSceneController.buddyPose(plan, loop: index, at: total)
                precondition(simd_distance(loop.position, start.position) < 0.001 && abs(remainder(loop.yaw, 2 * .pi)) < 0.001, "\(id) \(index)번 길 친구의 길은 한 바퀴 돌아 제자리와 처음 방향")
                let mine = model.cells.filter { $0.part == "buddy" }, rest = model.cells.filter { $0.part != "buddy" }
                var last = start
                for k in 1...Int(total * 120) {
                    let pose = PetSceneController.buddyPose(plan, loop: index, at: Double(k) / 120)
                    precondition(simd_distance(pose.position, last.position) < 0.1 && abs(remainder(pose.yaw - last.yaw, 2 * .pi)) < 0.2, "\(id) \(index)번 길 친구가 \(Double(k) / 120)초에 튐")
                    last = pose
                    guard k % 6 == 0 else { continue }
                    // 위에서 본 돌린 칸과 곧은 칸의 분리축 검사, 높이 구간 검사.
                    let co = cos(pose.yaw), si = sin(pose.yaw)
                    for cell in mine {
                        let lx = cell.p[0] - plan.center[0], ly = cell.p[1] - plan.center[1], lz = cell.p[2] - plan.center[2]
                        let c = SIMD2(pose.position.x + lx * co + lz * si, pose.position.z - lx * si + lz * co), y = pose.position.y + ly
                        let h = SIMD2(cell.s[0] / 2, cell.s[2] / 2), u = SIMD2(co, -si), v = SIMD2(si, co)
                        for other in rest where abs(other.p[1] - y) < (other.s[1] + cell.s[1]) / 2 - 0.02 {
                            let d = SIMD2(other.p[0], other.p[2]) - c, oh = SIMD2(other.s[0] / 2, other.s[2] / 2)
                            let apart = [SIMD2<Float>(1, 0), SIMD2(0, 1), u, v].contains { ax in
                                let reach = h.x * abs(simd_dot(ax, u)) + h.y * abs(simd_dot(ax, v)) + oh.x * abs(ax.x) + oh.y * abs(ax.y)
                                return abs(simd_dot(d, ax)) >= reach - 0.02
                            }
                            precondition(apart, "\(id) \(index)번 길 친구가 \(Double(k) / 120)초에 \(other.part) \(other.slot) 칸을 뚫음")
                        }
                    }
                }
            }
        }
        do {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try Data().write(to: directory)
            defer { try? FileManager.default.removeItem(at: directory) }
            let queue = PetFeedbackOutbox(fileURL: directory.appendingPathComponent("outbox.json"))
            let previous = UserDefaults.standard.object(forKey: "eolla.feedback.lastQueuedAt") as? Double
            do {
                try queue.enqueue(id: UUID(), body: Data())
                preconditionFailure("쓸 수 없는 대기열에 저장 성공")
            } catch {
                precondition((UserDefaults.standard.object(forKey: "eolla.feedback.lastQueuedAt") as? Double) == previous)
            }
        }
        // iCloud 올리기 보호: 새 Mac에서 첫 내려받기 전에는 올리지 않고, 읽을 수 없는 기록은 덮지 않고, 같은 내용은 다시 올리지 않는다.
        do {
            let suite = "eolla.check.cloud"
            let local = UserDefaults(suiteName: suite)!; local.removePersistentDomain(forName: suite)
            let empty = FakeCloud()
            let fresh = PetStore(defaults: local, cloud: empty, startTimer: false)
            fresh.setCloudSync(true)
            fresh.adopt(species: "cheese", name: "치즈")
            precondition(fresh.current == nil, "첫 조회 전에는 로컬에도 알을 만들지 않는다")
            var existing = SavedHabitat()
            var adult = PetRecord(species: "gecko")
            adult.activeSeconds = PetStage.grown.start
            adult.hatched = true
            existing.current = adult
            existing.doorEgg = PetRecord(species: "gecko")
            fresh.save()
            precondition(empty.values["eolla.habitat.v1"] == nil, "첫 내려받기 전에는 iCloud에 올리지 않음")
            empty.values["eolla.habitat.v1"] = try JSONEncoder().encode(existing)
            fresh.adopt(species: "cheese", name: "치즈", firstOnly: true)
            precondition(fresh.current?.id == adult.id && fresh.doorEgg?.id == existing.doorEgg?.id)
            precondition(fresh.habitat.collection.isEmpty && fresh.resting.isEmpty)
            local.removePersistentDomain(forName: suite)

            let confirmed = FakeCloud()
            let first = PetStore(defaults: local, cloud: confirmed, startTimer: false)
            first.setCloudSync(true)
            NotificationCenter.default.post(name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: confirmed,
                userInfo: [NSUbiquitousKeyValueStoreChangeReasonKey: NSUbiquitousKeyValueStoreInitialSyncChange])
            await Task.yield()
            first.adopt(species: "cheese", firstOnly: true)
            precondition(first.current?.species == "cheese", "빈 계정의 첫 동기화가 끝나면 알을 받는다")
            local.removePersistentDomain(forName: suite)

            // 빈 계정은 첫 내려받기 알림이 오지 않는다. 온보딩에서 "알 받기"를 고르면 기다림을 건너뛰고 받는다.
            let silent = FakeCloud()
            let skipping = PetStore(defaults: local, cloud: silent, startTimer: false)
            skipping.setCloudSync(true)
            precondition(skipping.awaitingFirstCloudRecord, "알림이 없으면 기다린다")
            skipping.skipFirstCloudWait()
            precondition(!skipping.awaitingFirstCloudRecord, "건너뛰면 기다리지 않는다")
            skipping.adopt(species: "cheese", firstOnly: true)
            precondition(skipping.current?.species == "cheese", "건너뛴 뒤 알을 받는다")
            local.removePersistentDomain(forName: suite)

            let broken = FakeCloud(); let garbage = Data("{\"version\":9}".utf8)
            broken.values["eolla.habitat.v1"] = garbage
            let blocked = PetStore(defaults: local, cloud: broken, startTimer: false)
            blocked.setCloudSync(true)
            blocked.adopt(species: "cheese", name: "치즈")
            precondition(blocked.current == nil, "더 새로운 원격 기록을 기다리는 동안 입양 차단")
            blocked.save()
            precondition(broken.values["eolla.habitat.v1"] == garbage, "읽을 수 없는 iCloud 기록은 덮지 않음")
            local.removePersistentDomain(forName: suite)

            // 아예 깨진 기록은 원본을 이 Mac에 보관하고 이 Mac의 기록으로 덮는다(멈추면 영영 백업을 못 한다).
            let corrupt = FakeCloud(); let junk = Data("not json".utf8)
            corrupt.values["eolla.habitat.v1"] = junk
            let healer = PetStore(defaults: local, cloud: corrupt, startTimer: false)
            healer.setCloudSync(true)
            healer.adopt(species: "cheese", name: "치즈")
            healer.save()
            precondition(local.data(forKey: "eolla.cloud.unreadable") == junk, "깨진 iCloud 기록 원본 보관")
            precondition(corrupt.values["eolla.habitat.v1"] != junk, "깨진 iCloud 기록은 이 Mac의 기록으로 덮음")
            local.removePersistentDomain(forName: suite)

            let source = UserDefaults(suiteName: suite + ".src")!; source.removePersistentDomain(forName: suite + ".src")
            let other = PetStore(defaults: source, startTimer: false)
            other.adopt(species: "nureong", name: "누렁"); other.save()
            let good = FakeCloud(); good.values["eolla.habitat.v1"] = source.data(forKey: "eolla.habitat.v1")
            let joined = PetStore(defaults: local, cloud: good, startTimer: false)
            joined.setCloudSync(true)
            precondition(joined.current?.name == "누렁", "원격 기록을 받아 이어서 키움")
            joined.addGrowth(60); joined.save()
            let afterFirst = good.writes
            precondition(afterFirst >= 1, "원격 기록을 본 뒤에는 올림")
            joined.save()
            precondition(good.writes == afterFirst, "같은 내용은 다시 올리지 않음")
            // EOLLA-29: 다른 Mac의 변경이 내려왔지만 알림을 처리하기 전에 저장해도, 원격에만 있는 펫을 지우지 않는다.
            other.takeDoorEgg(); other.adopt(species: "cheese", name: "마루"); other.save()
            let maruID = other.current!.id
            good.values["eolla.habitat.v1"] = source.data(forKey: "eolla.habitat.v1")
            joined.setName("누렁이", finished: true)
            let uploaded = try JSONDecoder().decode(SavedHabitat.self, from: good.values["eolla.habitat.v1"]!)
            precondition(uploaded.ownedPets.contains { $0.id == maruID } && joined.habitat.ownedPets.contains { $0.id == maruID }, "알림 전에 저장해도 원격의 펫을 지키며 올림")
            // 같은 저장소를 쓰는 다른 저장 객체가 먼저 쓴 내용도 덮지 않는다.
            let twin = PetStore(defaults: local, startTimer: false)
            twin.adopt(species: "gecko", name: "쌍둥이"); twin.save()
            let twinID = twin.current!.id
            joined.addGrowth(60); joined.save(toCloud: false)
            precondition(PetStore(defaults: local, startTimer: false).habitat.ownedPets.contains { $0.id == twinID }, "다른 저장 객체가 쓴 펫을 덮지 않음")
            local.removePersistentDomain(forName: suite); source.removePersistentDomain(forName: suite + ".src")
        }
        print("Passed: cloud upload guard")
        // EOLLA-292: 아이템 기록은 펫 기록과 다른 키(eolla.items.v1)에 따로 둔다. 이전 버전 앱이 펫 기록을 통째로 올려도 아이템을 잃지 않고,
        // 더 새로운 세부 번호(revision)의 아이템 기록은 덮지 않는다.
        do {
            let suite = "eolla.check.items"
            let local = UserDefaults(suiteName: suite)!; local.removePersistentDomain(forName: suite)
            let source = UserDefaults(suiteName: suite + ".src")!; source.removePersistentDomain(forName: suite + ".src")
            let fresh = UserDefaults(suiteName: suite + ".fresh")!; fresh.removePersistentDomain(forName: suite + ".fresh")
            let other = PetStore(defaults: source, startTimer: false)
            other.adopt(species: "nureong", name: "누렁"); other.save()
            let cloud = FakeCloud(); cloud.values["eolla.habitat.v1"] = source.data(forKey: "eolla.habitat.v1")
            let mac = PetStore(defaults: local, cloud: cloud, startTimer: false)
            mac.setCloudSync(true)
            mac.debugGrantOutfit("santa-hat", seconds: nil)
            mac.debugGrantOutfit("santa-hat", seconds: nil)
            mac.debugGrantConsumable("superfood", count: 3)
            mac.save()
            let habitatJSON = String(decoding: cloud.values["eolla.habitat.v1"]!, as: UTF8.self)
            precondition(!habitatJSON.contains("santa-hat") && !habitatJSON.contains("superfood"), "펫 기록 키에는 아이템을 담지 않음")
            precondition(String(decoding: local.data(forKey: "eolla.habitat.v1")!, as: UTF8.self).contains("\"revision\":1"), "펫 기록에 세부 번호를 붙임")
            let items = try JSONDecoder().decode(SavedItems.self, from: cloud.values["eolla.items.v1"]!)
            precondition(items.outfits?.count == 2 && items.consumables?.first?.count == 3, "같은 치장 둘과 슈퍼푸드 셋을 아이템 키에 올림")
            precondition(PetStore(defaults: local, startTimer: false).ownedOutfits.count == 2, "이 Mac의 아이템 키에서 다시 읽음")
            // 이전 버전 앱(세부 번호와 아이템 필드를 모름)이 펫 기록을 통째로 올린 뒤, 로컬 사본이 없는 새 Mac이 받는다.
            var oldUpload = try JSONDecoder().decode(SavedHabitat.self, from: cloud.values["eolla.habitat.v1"]!)
            oldUpload.revision = nil
            oldUpload.updatedAt = Date().addingTimeInterval(60)
            cloud.values["eolla.habitat.v1"] = try JSONEncoder().encode(oldUpload)
            let newMac = PetStore(defaults: fresh, cloud: cloud, startTimer: false)
            newMac.setCloudSync(true)
            precondition(newMac.ownedOutfits.count == 2 && newMac.consumableCount("superfood") == 3, "로컬 사본이 없어도 따로 둔 키에서 아이템을 되살림")
            let title = ["ko": String(repeating: "긴 아이템 이름 ", count: 50)]
            let description = ["ko": "관리자가 작성한 설명"]
            for (id, source) in [("first-box", "gift"), ("second-box", "code")] {
                newMac.receive(PetGrant(id: id, item: "rare-chest", kind: .consumable, count: 2, receivedAt: Date(), expiresAt: nil,
                                        source: source, name: title, description: description))
            }
            let restored = PetStore(defaults: fresh, startTimer: false)
            guard let selected = restored.ownedConsumables.first(where: { $0.id == "second-box" }) else { preconditionFailure("코드 지급 기록") }
            precondition(selected.name == title && selected.description == description && selected.source == "code")
            guard case .success = restored.openChest("rare-chest", grantID: selected.id) else { preconditionFailure("선택한 상자 열기") }
            precondition(restored.remaining(in: selected) == 1 && restored.consumableCount("rare-chest") == 3)
            restored.removeConsumable("rare-chest", grantID: selected.id)
            precondition(restored.chestBlock("rare-chest", grantID: selected.id) == .empty && restored.consumableCount("rare-chest") == 2)
            // 지운 기록은 합쳐도 되살아나지 않는다.
            let removedID = newMac.ownedOutfits[0].id
            newMac.removeOutfit(record: removedID)
            mac.save()
            precondition(!mac.ownedOutfits.contains { $0.id == removedID }, "다른 Mac에서 지운 치장은 되살아나지 않음")
            // 더 새로운 앱이 쓴 아이템 기록은 덮지 않고 아이템만 올리기를 멈춘다.
            var future = try JSONDecoder().decode(SavedItems.self, from: cloud.values["eolla.items.v1"]!)
            future.revision = SavedItems.currentRevision + 1
            cloud.values["eolla.items.v1"] = try JSONEncoder().encode(future)
            newMac.debugGrantOutfit("collar", seconds: nil); newMac.save()
            let kept = try JSONDecoder().decode(SavedItems.self, from: cloud.values["eolla.items.v1"]!)
            precondition(kept.newer, "더 새로운 아이템 기록은 덮지 않음")
            // 더 새로운 앱이 쓴 펫 기록도 덮지 않는다.
            var futureHabitat = oldUpload
            futureHabitat.revision = SavedHabitat.currentRevision + 1
            let futureData = try JSONEncoder().encode(futureHabitat)
            cloud.values["eolla.habitat.v1"] = futureData
            newMac.setName("바뀜", finished: true)
            precondition(cloud.values["eolla.habitat.v1"] == futureData, "더 새로운 펫 기록은 덮지 않음")
            for name in [suite, suite + ".src", suite + ".fresh"] { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }
        }
        print("Passed: items storage")
        // EOLLA-295: 보물상자. 확률은 정의에서 계산하고(화면과 뽑기가 같은 값), 자라는 펫이 셋이면 열지 않으며, 커스텀 상자는 정의를 기록에 담아 합쳐도 남는다.
        do {
            guard let rare = PetOutfits.consumable("rare-chest"), let chest = rare.chest, let outcomes = chest.outcomes() else { preconditionFailure("번들에 희귀 보물상자가 있어야 함") }
            let paid = PetContent.families.flatMap { $0.species.filter(\.paid) }
            precondition(outcomes.count == paid.count && outcomes.allSatisfy(\.paid), "희귀 보물상자는 특별 품종만")
            precondition(outcomes.allSatisfy { abs($0.chance - 1 / Double(paid.count)) < 1e-9 }, "특별 품종마다 같은 확률")
            precondition(abs(chest.golden - 0.05) < 1e-9, "금빛 특별 무늬는 보통 알과 같은 5%")
            for value in stride(from: 0.0, to: 1.0, by: 0.05) {
                guard let draw = chest.draw(using: { value }) else { preconditionFailure("뽑기") }
                precondition(paid.contains { $0.id == draw.species } && PetContent.color(species: draw.species, draw.color) != nil, "특별 품종과 그 종의 털색")
            }
            // 커스텀 상자 예(관리자가 만든 상자). 개발 빌드의 가짜 서버를 지운 뒤(2026-12-06) 검사 안에 둔다.
            let customChest = PetConsumable(
                id: "custom-cat-chest", category: "etc", effect: "open-chest", model: nil,
                name: ["ko": "고양이 보물상자"], description: nil, minVersion: "1.2.0",
                chest: PetChest(pool: [PetChest.Entry(species: "russianblue", weight: 3), PetChest.Entry(species: "mainecoon", weight: 3),
                                       PetChest.Entry(species: "ragdoll", weight: 3), PetChest.Entry(species: "persian", colors: ["white"], weight: 1)],
                                goldenChance: 0.2, colors: nil))
            let custom = customChest.chest!
            guard let customOdds = custom.outcomes() else { preconditionFailure("커스텀 상자 확률") }
            let persian = customOdds.first { $0.species == "persian" }
            precondition(persian?.colors == ["white"] && abs((persian?.chance ?? 0) - 0.1) < 1e-9 && abs(custom.golden - 0.2) < 1e-9, "비중과 털색 지정, 금빛 확률")
            precondition(abs(customOdds.reduce(0) { $0 + $1.chance } - 1) < 1e-9, "확률의 합은 1")
            precondition(custom.draw(using: { 0.999 })?.color == "white", "털색을 정한 항목은 그 털색만")
            // 이 버전이 모르는 종, 묶음, 털색, 잘못된 비중이 있으면 열지 않는다(확률이 달라지므로).
            for bad in [PetChest.Entry(species: "dragon"), PetChest.Entry(group: "legendary"), PetChest.Entry(species: "persian", colors: ["rainbow"]),
                        PetChest.Entry(group: "paid", weight: 0), PetChest.Entry(family: "unicorn")] {
                precondition(PetChest(pool: [PetChest.Entry(group: "paid"), bad]).outcomes() == nil, "모르는 내용이 있으면 열 수 없음")
            }
            precondition(PetChest(pool: []).outcomes() == nil, "빈 상자는 열 수 없음")

            let suite = "eolla.check.chest"
            let local = UserDefaults(suiteName: suite)!; local.removePersistentDomain(forName: suite)
            let store = PetStore(defaults: local, startTimer: false)
            store.adopt(species: "gecko", name: "첫째"); store.hatch(); store.save()
            store.debugGrantConsumable("rare-chest", count: 2)
            precondition(store.chestBlock("rare-chest") == nil && store.consumableCount("rare-chest") == 2, "자리가 있으면 열 수 있음")
            guard case .success(let egg) = store.openChest("rare-chest") else { preconditionFailure("보물상자 열기") }
            precondition(egg.stage == .egg && egg.lucky == true && PetContent.species(egg.species)?.paid == true, "특별 품종 알, 산 품종 표시 없음")
            precondition(store.resting.contains { $0.id == egg.id } && store.current?.name == "첫째", "알은 성장 중 자리로, 나온 펫은 그대로")
            precondition(store.consumableCount("rare-chest") == 1 && store.raisingCount == 2, "상자 하나를 쓰고 자리 하나를 차지")
            precondition(PetStore(defaults: local, startTimer: false).resting.contains { $0.id == egg.id }, "연 결과를 바로 저장")
            // 자라는 펫이 셋이면 열지 않고 상자도 쓰지 않는다.
            store.debugFillRaising()
            precondition(store.chestBlock("rare-chest") == .full, "자라는 펫이 셋이면 열 수 없음")
            guard case .failure(.full) = store.openChest("rare-chest") else { preconditionFailure("셋이면 막음") }
            precondition(store.consumableCount("rare-chest") == 1 && store.raisingCount == PetStore.raisingLimit, "막으면 상자를 쓰지 않음")
            // 나온 펫이 어른이면 자리를 차지하지 않는다.
            let roomy = PetStore(defaults: UserDefaults(suiteName: suite + ".grown")!, startTimer: false)
            roomy.adopt(species: "gecko", name: "어른"); roomy.hatch(); roomy.debugSetAge(PetStage.grown.start + 3600, hatched: true)
            roomy.debugFillRaising()
            precondition(roomy.raisingCount == PetStore.raisingLimit && roomy.current?.isGrown == true, "어른 하나와 자라는 셋")
            // 커스텀 상자: 서버가 보낸 정의를 기록에 담고, iCloud로 합쳐도 정의가 남아 다른 Mac에서도 열 수 있다.
            store.receive(PetGrant(id: "debug-custom-chest", item: customChest.id, kind: .consumable, count: 1, receivedAt: Date(),
                                   expiresAt: nil, source: "debug", definition: customChest))
            precondition(store.consumableDefinition("custom-cat-chest")?.chest == custom && store.knownChests.contains { $0.id == "custom-cat-chest" }, "커스텀 상자 정의를 기록에서 읽음")
            let items = SavedItems(store.habitat)
            let data = try JSONEncoder().encode(items)
            let merged = SavedItems.merged(SavedItems(), try JSONDecoder().decode(SavedItems.self, from: data))
            precondition(merged.consumables?.contains { $0.item == "custom-cat-chest" && $0.definition?.chest == custom } == true, "합쳐도 커스텀 상자 정의가 남음")
            precondition(PetStore(defaults: local, startTimer: false).consumableCount("custom-cat-chest") == 1, "커스텀 상자를 다시 읽음")
            for name in [suite, suite + ".grown"] { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }
        }
        print("Passed: treasure chest")
        // EOLLA-298: 이전 버전(1.1)이 넘친 펫 정리로 지운 상자 알은 상자를 돌려주고, 재설정으로 지운 상자 알은 돌려주지 않는다.
        do {
            let suite = "eolla.check.chest.removed"
            let local = UserDefaults(suiteName: suite)!; local.removePersistentDomain(forName: suite)
            let store = PetStore(defaults: local, startTimer: false)
            store.adopt(species: "gecko", name: "첫째"); store.hatch(); store.save()
            store.debugGrantConsumable("rare-chest", count: 2)
            guard case .success(let egg) = store.openChest("rare-chest") else { preconditionFailure("보물상자 열기") }
            precondition(store.consumableCount("rare-chest") == 1, "상자 하나를 씀")
            // 1.1이 합치며 지운 것처럼: 알을 빼고 지운 id에만 넣는다.
            store.habitat.resting = store.resting.filter { $0.id != egg.id }
            store.habitat.removedPetIDs = (store.habitat.removedPetIDs ?? []) + [egg.id]
            store.save()
            precondition(store.consumableCount("rare-chest") == 2 && !store.resting.contains { $0.id == egg.id }, "넘쳐 지운 상자 알은 상자를 돌려줌")
            // 재설정으로 지운 상자 알은 돌려주지 않는다.
            guard case .success(let second) = store.openChest("rare-chest") else { preconditionFailure("다시 열기") }
            store.abandon()
            precondition(store.habitat.releasedPets?.contains(second.id.uuidString) == true, "재설정으로 지운 상자 알을 남김")
            store.save()
            precondition(store.consumableCount("rare-chest") == 1, "재설정으로 지운 상자 알은 돌려주지 않음")
            precondition(PetOutfits.find("santa-hat")?.size == .small && PetOutfits.find("collar")?.size == .medium, "모자는 작게, 목줄은 중간")
            local.removePersistentDomain(forName: suite)
        }
        print("Passed: chest refund after removal")
        // EOLLA-300: 지운 펫은 상자 알이 아니어도 모두 남긴다. 아이템 기록이 잠긴 동안 재설정해도 풀린 뒤 상자를 돌려주지 않는다.
        do {
            let suite = "eolla.check.chest.locked"
            let local = UserDefaults(suiteName: suite)!; local.removePersistentDomain(forName: suite)
            let store = PetStore(defaults: local, startTimer: false)
            store.adopt(species: "gecko", name: "첫째"); store.hatch(); store.save()
            let first = store.current!.id
            store.debugGrantConsumable("rare-chest", count: 1)
            guard case .success(let egg) = store.openChest("rare-chest") else { preconditionFailure("보물상자 열기") }
            store.save()
            let readable = local.data(forKey: "eolla.items.v1")!
            var newer = SavedItems(store.habitat); newer.revision = SavedItems.currentRevision + 1
            local.set(try JSONEncoder().encode(newer), forKey: "eolla.items.v1")
            let locked = PetStore(defaults: local, startTimer: false)
            precondition(locked.itemsLocked, "아이템 잠김")
            locked.abandon()
            precondition(Set(local.stringArray(forKey: "eolla.items.pendingReleased") ?? []).isSuperset(of: [first.uuidString, egg.id.uuidString]), "잠긴 동안 지운 펫을 이 Mac에 적어 둠")
            // 업데이트해 아이템 기록을 다시 읽을 수 있게 된 것처럼 되돌린다.
            local.set(readable, forKey: "eolla.items.v1")
            let updated = PetStore(defaults: local, startTimer: false)
            updated.save()
            precondition(updated.consumableCount("rare-chest") == 0 && updated.habitat.releasedPets?.contains(egg.id.uuidString) == true, "잠긴 동안 재설정한 상자 알은 돌려주지 않음")
            precondition(local.stringArray(forKey: "eolla.items.pendingReleased") == nil, "옮긴 뒤 비움")
            local.removePersistentDomain(forName: suite)
        }
        print("Passed: chest refund while items locked")
        // 음식 아이템은 종족과 상관없이 카드 그림과 같은 모델을 먹는다(EOLLA-349). 모든 종족의 모든 종을 단계마다 본다.
        do {
            let suite = "eolla.check.item-food"
            let local = UserDefaults(suiteName: suite)!
            var checked = 0
            for item in PetOutfits.consumables where item.kind?.feeds == true {
                guard let model = item.model, FoodModel.all.contains(where: { $0.id == model }) else { preconditionFailure("\(item.id)의 음식 모델이 food-models.json에 없음") }
                for family in PetContent.allFamilies {
                    for species in family.species {
                        for stage in [PetStage.baby, .little, .grown] {
                            local.removePersistentDomain(forName: suite)
                            let store = PetStore(defaults: local, startTimer: false)
                            var pet = PetRecord(species: species.id, family: family.id)
                            pet.hatched = true
                            pet.activeSeconds = stage.start + 1
                            store.habitat.current = pet
                            store.debugGrantConsumable(item.id, count: 1)
                            precondition(store.useConsumable(item.id) && store.meal?.model == model && store.meal?.food == item.id, "\(species.id) \(stage): \(item.id) 대신 \(store.meal?.food ?? "없음")을 먹음")
                            checked += 1
                        }
                    }
                }
            }
            precondition(checked > 0, "음식 아이템이 하나는 있음")
            local.removePersistentDomain(forName: suite)
            print("Passed: item food model (\(checked))")
        }
        // 아이템 점검(2026-12-05): 저장 확인, 아이템 기록만 잠그기, 상자와 알 연결, 효과별 조건, 자리별 입기, 선물 번호 합치기.
        do {
            precondition(PetOutfits.invalidEntries.isEmpty, "items.json의 모든 항목을 읽음: \(PetOutfits.invalidEntries)")
            let huge = PetChest(pool: [PetChest.Entry(group: "paid", weight: .greatestFiniteMagnitude), PetChest.Entry(group: "free", weight: .greatestFiniteMagnitude)])
            precondition(huge.outcomes() == nil && huge.draw() == nil, "비중 합이 넘치면 열 수 없음")
            precondition(PetOddsView.percent(0.000001) != PetOddsView.percent(0), "아주 작은 확률은 0%로 적지 않음")
            let broken = PetConsumable(id: "empty-chest", category: "etc", effect: "open-chest", model: nil, name: ["ko": "빈 상자"], description: nil, minVersion: nil, chest: nil)
            let future = PetConsumable(id: "teleport", category: "etc", effect: "teleport", model: nil, name: ["ko": "순간 이동"], description: nil, minVersion: nil, chest: nil)
            precondition(!broken.supported && !future.supported && future.kind == nil, "내용 없는 상자와 모르는 효과는 쓰지 않음")

            let suite = "eolla.check.items-safety"
            let local = UserDefaults(suiteName: suite)!; local.removePersistentDomain(forName: suite)
            let store = PetStore(defaults: local, startTimer: false)
            store.adopt(species: "gecko", name: "첫째")
            precondition(store.useBlock("superfood") == .empty, "없으면 empty")
            store.debugGrantConsumable("superfood", count: 1)
            precondition(store.useBlock("superfood") == .egg && !store.useConsumable("superfood") && store.consumableCount("superfood") == 1, "알이면 쓰지 않고 빼지 않음")
            store.hatch(); store.save()
            for definition in [broken, future] {
                let grant = PetGrant(id: "grant-" + definition.id, item: definition.id, kind: .consumable, count: 1, receivedAt: Date(), expiresAt: nil, source: "event", definition: definition)
                precondition(store.receive(grant) && store.receive(grant), "받기는 저장되면 true, 이미 가진 기록도 true")
                precondition(!store.useConsumable(definition.id) && store.remaining(in: store.ownedConsumables.first { $0.id == grant.id }!) == 1, "모르는 효과와 빈 상자는 빼지 않음")
            }
            // 기한이 지난 묶음은 "없음"이 아니라 "기한이 지남"으로 알린다.
            let past = Date().addingTimeInterval(-60)
            store.receive(PetGrant(id: "old-chest", item: "rare-chest", kind: .consumable, count: 1, receivedAt: past.addingTimeInterval(-60), expiresAt: past, source: "gift"))
            store.receive(PetGrant(id: "old-food", item: "superfood", kind: .consumable, count: 1, receivedAt: past.addingTimeInterval(-60), expiresAt: past, source: "gift"))
            precondition(store.chestBlock("rare-chest", grantID: "old-chest") == .expired && store.useBlock("superfood", grantID: "old-food") == .expired, "기한 지남 안내")
            precondition(!store.useConsumable("superfood", grantID: "old-food"), "기한 지난 묶음은 쓰지 않음")
            // 상자를 쓴 기록과 알을 맞춘다. 알이 사라지면 같은 id로 되살리고, 자리가 없으면 상자를 돌려준다.
            store.debugGrantConsumable("rare-chest", count: 2)
            guard case .success(let egg) = store.openChest("rare-chest") else { preconditionFailure("상자 열기") }
            precondition(store.habitat.consumableUses?.last?.pet == egg.id && store.habitat.consumableUses?.last?.result?.species == egg.species, "쓴 기록에 알을 이음")
            store.habitat.resting = store.resting.filter { $0.id != egg.id }
            store.save()
            precondition(store.resting.contains { $0.id == egg.id && $0.species == egg.species && $0.color == egg.color }, "사라진 알을 같은 id로 되살림")
            store.habitat.resting = store.resting.filter { $0.id != egg.id }
            store.debugFillRaising()
            precondition(store.consumableCount("rare-chest") == 2 && store.habitat.refundedUses?.count == 1, "자리가 없으면 상자를 돌려줌")
            // 두 Mac 합치기에서 넘쳐 지운 펫이 상자 알이면 그 상자를 돌려준다.
            let other = PetStore(defaults: UserDefaults(suiteName: suite + ".other")!, startTimer: false)
            other.adopt(species: "gecko", name: "둘째"); other.hatch()
            other.debugGrantConsumable("rare-chest", count: 1)
            guard case .success(let otherEgg) = other.openChest("rare-chest") else { preconditionFailure("다른 Mac 상자") }
            var heavy = store.habitat
            for index in (heavy.resting ?? []).indices { heavy.resting![index].activeSeconds = 5000 }
            heavy.current?.activeSeconds = 5000
            let joined = PetStore.merged(local: other.habitat, remote: heavy, preferCloud: false)
            let refund = other.habitat.consumableUses!.first { $0.pet == otherEgg.id }!.id
            precondition(joined.removedPetIDs?.contains(otherEgg.id) == true && joined.refundedUses?.contains(refund) == true, "넘쳐 지운 상자 알의 상자를 돌려줌")
            // 아이템 기록이 더 새로운 앱의 것이어도 펫은 읽고, 아이템만 잠근다. 원본은 덮지 않는다.
            var newer = SavedItems(store.habitat); newer.revision = SavedItems.currentRevision + 1
            let newerData = try JSONEncoder().encode(newer)
            local.set(newerData, forKey: "eolla.items.v1")
            let locked = PetStore(defaults: local, startTimer: false)
            precondition(locked.current?.name == "첫째" && locked.itemsLocked && locked.itemsMessage != nil, "아이템이 잠겨도 펫은 읽음")
            precondition(!locked.receive(PetGrant(id: "late", item: "collar", kind: .outfit, count: 1, receivedAt: Date(), expiresAt: nil, source: "gift")), "잠기면 받지 않음")
            locked.setName("바꿈", finished: true)
            precondition(local.data(forKey: "eolla.items.v1") == newerData && PetStore(defaults: local, startTimer: false).current?.name == "바꿈", "잠겨도 펫은 저장하고 아이템 원본은 그대로")
            // 깨진 아이템 기록은 원본을 보관하고 이어 간다.
            local.set(Data("not json".utf8), forKey: "eolla.items.v1")
            let repaired = PetStore(defaults: local, startTimer: false)
            precondition(repaired.current != nil && repaired.canEditItems && local.data(forKey: "eolla.items.unreadable") == Data("not json".utf8), "깨진 아이템 기록은 보관하고 이어 감")
            // 입은 것은 자리마다 나중에 바꾼 쪽을 따른다.
            var base = PetRecord(species: "gecko", family: "lizard")
            base.setWorn("head", "hat-1", at: Date(timeIntervalSince1970: 100))
            var macA = base, macB = base
            macA.setWorn("neck", "collar-1", at: Date(timeIntervalSince1970: 200))
            macB.setWorn("head", nil, at: Date(timeIntervalSince1970: 300))
            let worn = PetStore.mergedRecord(macA, macB, preferTheirs: false).worn
            precondition(worn == ["neck": "collar-1"] && PetStore.mergedRecord(macB, macA, preferTheirs: true).worn == worn, "자리마다 나중에 바꾼 쪽")
            // 따로 만든 선물 번호는 하나로 모으되 둘 다 남긴다.
            var a = SavedItems(); a.giftID = "b-id"
            var b = SavedItems(); b.giftID = "a-id"
            let ids = SavedItems.merged(a, b)
            precondition(ids.giftID == "a-id" && ids.giftIDs == ["a-id", "b-id"] && SavedItems.merged(ids, SavedItems()).giftIDs == ["a-id", "b-id"], "선물 번호를 모두 남김")
            for name in [suite, suite + ".other"] { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }
        }
        print("Passed: items safety")
        // EOLLA-39: 종 카드에서 털색 넘기기. 털색 순서, 같은 색은 입양한 순서이고, 같은 색 동그라미를 다시 누르면 끝에서 처음으로 이어서 돈다. 예전 판타지 색도 실제 털색 자리에 든다.
        do {
            let old = Date(timeIntervalSince1970: 100), new = Date(timeIntervalSince1970: 200)
            let apricot = PetRecord(species: "cheese", color: "apricot", adoptedAt: old, family: "cat")
            let gingerNew = PetRecord(species: "cheese", color: "ginger", adoptedAt: new, family: "cat")
            let gingerOld = PetRecord(species: "cheese", color: "ginger", adoptedAt: old, family: "cat")
            let ordered = PetCoats.ordered([apricot, gingerNew, gingerOld])
            precondition(ordered.map(\.id) == [gingerOld.id, gingerNew.id, apricot.id], "털색 순서, 같은 색은 입양한 순서")
            precondition(PetCoats.step(ordered, from: apricot.id, by: 1) == gingerOld.id && PetCoats.step(ordered, from: gingerOld.id, by: -1) == apricot.id, "끝에서 처음으로 이어서 돈다")
            precondition(PetCoats.step(ordered, from: UUID(), by: 1) == gingerNew.id, "사라진 펫에서는 맨 앞 다음으로")
            let fantasy = PetRecord(species: "cheese", color: "blue", family: "cat")
            precondition(["ginger", "cream", "apricot"].contains(PetCoats.coat(fantasy)), "예전 판타지 색은 실제 털색으로 센다")
        }
        print("Passed: coat browsing")
        // EOLLA-275: 장면을 멈출 때 한 번 나온 효과(반짝임, 하트)는 지우고, 계속되는 상태(날씨, 알 둘레 깜빡임)는 남긴다.
        do {
            let effects = PetEffects()
            effects.weather(.rain, centerX: 0, floor: 0, top: 10, halfWidth: 4, z: 1)
            effects.twinkle(around: SCNVector3(0, 3, 0), radius: 3)
            effects.burst(at: SCNVector3(0, 3, 0), count: 6)
            effects.heart(at: SCNVector3(0, 5, 0))
            effects.clearBursts()
            precondition(Set(effects.root.childNodes.compactMap(\.name)) == ["weather", "twinkle"] && effects.root.childNodes.count == 2, "멈출 때 효과 정리")
        }
        print("Passed: paused effects")
        // EOLLA-342: 모델의 버릇 이름이 버릇 길이 목록에 없으면 시작하자마자 끝나 아무 동작도 하지 않았다(산호 정원 거북 fish).
        for id in PetSceneController.modelIDs {
            guard let quirk = PetSceneController.model(id)?.quirk else { continue }
            precondition(PetSceneController.quirkLength[quirk] != nil, "버릇 길이 없음: \(id) \(quirk)")
        }
        print("Passed: quirk lengths")
        // 새: 나는 길은 바닥에서 떠서 바닥으로 돌아오고, 뒤로 가지 않고 정한 거리만큼 간다. 바탕화면 창(180pt)을 벗어날 만큼 높이 날지 않는다.
        // 참새(hop), 독수리(strut), 갈매기(swagger), 올빼미(toddle)는 나는 모습이 다르고, 다른 종족은 날지 않는다.
        let birds: [(style: PetFlight.Style, species: String)] = [(.sparrow, "sparrow"), (.eagle, "eagle"), (.gull, "seagull"), (.owl, "owl")]
        for id in PetSceneController.modelIDs {
            let style = !id.hasPrefix("bird-") ? nil : birds.first { id.contains("-" + $0.species) }?.style
            precondition(PetSceneController.flight(id) == style && PetSceneController.flies(id) == (style != nil) && PetSceneController.hops(id) == (style == .sparrow), "나는 모습: \(id)")
        }
        for (style, age) in birds.flatMap({ bird in ["baby", "little", "grown"].map { (bird.style, $0) } }) {
            let reach = PetFlight.reach(age, style: style), stage = "\(style) \(age)"
            precondition(reach.upperBound <= PetFlight.roam(age, style: style) * 2, "한 번에 나는 거리는 돌아다니는 폭 안: \(stage)")
            // 아기 갈매기는 날지 못하고 바닥을 달리기만 한다.
            precondition((PetFlight.trip(age, distance: 60, style: style).height == 0) == (style == .gull && age == "baby"), "아기 갈매기만 뜨지 않음: \(stage)")
            // 독수리는 반가워도 제자리에서 퍼덕이지 않는다.
            let flutters = style == .eagle ? [] : [PetFlight.flutter(age, style: style), PetFlight.flutter(age, small: true, style: style)]
            precondition(flutters.allSatisfy { $0.height < style.bubbleLimit }, "인사하며 퍼덕일 때는 말풍선을 감추지 않음: \(stage)")
            let plans = [reach.lowerBound, (reach.lowerBound + reach.upperBound) / 2, reach.upperBound].flatMap { [PetFlight.trip(age, distance: $0, style: style), PetFlight.trip(age, distance: $0, turning: true, style: style)] } + flutters
            for plan in plans {
                var last: (x: CGFloat, y: CGFloat) = (0, 0), top: CGFloat = 0
                for step in 0...Int(plan.length * 120) {
                    let time = Double(step) / 120, x = plan.travelled(at: time), y = plan.altitude(at: time)
                    precondition(x >= last.x - 0.0001, "뒤로 가지 않음: \(stage)")
                    precondition(abs(y - last.y) < 1, "높이가 한 프레임에 튀지 않음: \(stage) \(time)")
                    last = (x, y)
                    top = max(top, y)
                    if style == .eagle, age == "grown" {
                        // 어른 독수리의 편 날개는 어깨(12.2칸)에서 17.5칸이다. 가장 높이 치켜든 날개 끝도 창 윗변(33.4칸) 아래에 있다.
                        let pose = plan.pose(at: time)
                        precondition(y + 12.2 + 17.5 * sin(min(.pi / 2, pose.flap + pose.reach)) <= 33.4, "날개 끝이 창 안: \(time)")
                    }
                }
                precondition(plan.altitude(at: 0) == 0 && last.y == 0, "바닥에서 떠서 바닥으로: \(stage)")
                precondition(abs(last.x - plan.distance) < 0.001, "정한 거리만큼: \(stage)")
                precondition(top >= plan.height * 0.95 && top <= plan.height + 0.001 && plan.height <= (style == .owl ? 8.5 : 13), "높이: \(stage) \(top)")
                precondition(plan.pose(at: 0).open == 0 && plan.pose(at: plan.length - 0.001).open == 0, "날개를 접고 시작해 접고 끝남: \(stage)")
                precondition(plan.pose(at: plan.lead + plan.run + plan.air * 0.5).open > 0, "날 때는 날개를 폄: \(stage)")
                // 아기 갈매기가 달리며 빨라지는 동안과 달리다 멈추는 동안은 발이 바닥에 있다. 나는 새는 둘 다 없이 그 자리에서 튀어 오른다.
                precondition(plan.altitude(at: plan.lead + plan.run) < 0.0001 && plan.altitude(at: plan.touch) < 0.0001, "달리고 미끄러질 때는 바닥: \(stage)")
                precondition(plan.height == 0 && plan.distance > 0 ? plan.run > 0 && plan.skid > 0 : plan.run == 0 && plan.skid == 0, "나는 새는 그 자리에서 튀어 오름: \(stage)")
            }
        }
        // 독수리가 맥북에 올라서서 자판을 밟는 박자(PetTread). 초당 그리는 장 수가 달라도 같고, 내려서면 아무것도 남지 않는다(Windows TreadTests와 같은 값).
        for rate in [60, 30, 20] as [CGFloat] {
            var tread = PetTread()
            tread.takeOut(PetTread.Build(leg: 5, x: 2.7, z: 0.4, neck: 16), far: 8, near: 2, top: 0.96)
            func strikes(_ seconds: CGFloat, _ pace: PetTread.Pace?) -> Int { (0..<Int(seconds * rate)).reduce(0) { count, _ in count + tread.advance(1 / rate, pace: pace) } }
            precondition(strikes(2, nil) == 3 && tread.standing && tread.height == 0.96 && tread.place == 2, "뛰어올라 맥북 위에 섬: \(rate)")
            let steady = Double(strikes(120, .steady)) / 120, fast = Double(strikes(120, .fast)) / 120
            precondition((1.4...1.75).contains(steady) && (3.9...4.4).contains(fast), "밟는 박자: \(rate) \(steady) \(fast)")
            // 발을 든 채 좌우를 바꿔도(mirror) 보이는 모습이 같다: 바꾸고 나아간 것과 나아가고 바꾼 것이 같다.
            while tread.step >= 0.5 { _ = strikes(0.05, .steady) }
            var turned = tread
            turned.mirror()
            for _ in 0..<4 {
                precondition(turned.roll == -tread.roll && turned.shift.x == -tread.shift.x && turned.feet.left.x == -tread.feet.right.x && turned.feet.left.y == tread.feet.right.y && turned.feet.right.z == tread.feet.left.z, "좌우를 바꾼 밟기: \(rate)")
                _ = strikes(1 / rate, nil)
                _ = turned.advance(1 / rate, pace: nil)
            }
            _ = strikes(1, nil)
            precondition(strikes(5, nil) == 0 && tread.pitch == 0 && tread.roll == 0 && tread.weight == 0, "치지 않으면 두 발을 딛고 섬: \(rate)")
            tread.putAway()
            precondition(strikes(2, nil) == 0 && !tread.active && tread.height == 0 && tread.shift == .zero && tread.feet.left == .zero, "맥북에서 내려섬: \(rate)")
        }
        // 새가 쉬는 동안 하는 짓은 모두 길이가 있다. 독수리는 참새처럼 퍼덕이거나 짹짹거리거나 바닥을 쪼지 않는다.
        for name in birds.flatMap({ PetSceneController.habits("bird-grown-" + $0.species) }) where !["flutter", "stretch"].contains(name) {
            precondition(PetSceneController.quirkLength[name] != nil, "버릇 길이 없음: \(name)")
        }
        precondition(Set(PetSceneController.habits("bird-grown-eagle")).isDisjoint(with: ["flutter", "chirp", "peck", "bathe"]), "독수리는 참새 짓을 하지 않음")
        // 올빼미는 바닥을 쪼거나 짹짹거리지 않고, 고개를 돌리고 눕히고 우는 짓은 올빼미만 한다.
        let calm: Set = ["swivel", "tilt", "bob", "hoot", "slim", "nod"]
        precondition(Set(PetSceneController.habits("bird-grown-owl")).isDisjoint(with: ["chirp", "peck", "flick", "bathe"]), "올빼미는 참새 짓을 하지 않음")
        for (style, species) in birds { precondition(calm.isSubset(of: PetSceneController.habits("bird-grown-" + species)) == (style == .owl) && (style == .owl || calm.isDisjoint(with: PetSceneController.habits("bird-grown-" + species))), "올빼미만 하는 짓: \(species)") }
        // 올빼미는 참새보다 천천히 걷고, 오래 멈춰 둘러본다. 독수리와 갈매기는 멈추지 않고 이어 걷는다.
        precondition(PetSceneController.pace("bird-grown-owl") < PetSceneController.pace("bird-grown-sparrow"), "올빼미는 느리게 걸음")
        if let slow = PetFlight.Style.owl.stroll, let quick = PetFlight.Style.sparrow.stroll { precondition(slow.pause.lowerBound > quick.pause.upperBound && slow.length.upperBound > quick.length.upperBound, "올빼미는 오래 멈춤") } else { preconditionFailure("멈춰 두리번거리는 새") }
        precondition(PetFlight.Style.eagle.stroll == nil && PetFlight.Style.gull.stroll == nil, "이어 걷는 새")
        // 새도 모자를 쓴다. 쓰고 날면 모자 끝이 창 위로 잘리지 않게 낮게 난다. 모자가 없으면 나는 높이를 막지 않는다.
        for (style, name) in birds { for size in ["baby", "little", "grown"] {
            let id = "bird-\(size)-\(name)", model = PetSceneController.model(id)!, free = PetFlight.trip(size, distance: PetFlight.reach(size, style: style).upperBound, style: style)
            precondition(PetSceneController.ceiling(id, outfits: []) == .infinity && PetSceneController.ceiling(id, outfits: [PetWornOutfit(item: "sunglasses", size: .medium)]) == .infinity, "모자가 없으면 높이를 막지 않음: \(id)")
            // 모자는 정수리에 닿는다. 아기 올빼미의 솜털 끝처럼 돌려 붙인 칸은 정수리로 보지 않는다.
            let skull = model.cells.filter { $0.part == "head" && $0.r == nil }.map { $0.p[1] + $0.s[1] / 2 }.max()!, pivot = model.pivots["head"]![1]
            for item in ["santa-hat", "knit-hat"] { for scale in PetOutfitSize.allCases {
                let hat = PetOutfits.node(PetOutfits.find(item)!, base: model, size: scale)!.node
                precondition(Float(hat.boundingBox.min.y) + pivot < skull, "모자가 정수리에 닿음: \(id) \(item)")
                let ceiling = PetSceneController.ceiling(id, outfits: [PetWornOutfit(item: item, size: scale)])
                let plan = PetFlight.trip(size, distance: free.distance, style: style, ceiling: ceiling)
                precondition(plan.height <= free.height && (size == "baby" || plan.height <= ceiling) && plan.length == free.length && plan.distance == free.distance, "모자를 쓰면 낮게 남: \(id) \(item)")
                let room = PetSceneController.headroom(modelID: id) * 2 * PetSceneController.viewScale(id)
                precondition(plan.height + PetOutfits.rise(PetOutfits.find(item)!, base: model, size: scale) < room, "모자 끝이 창 안: \(id) \(item) \(scale)")
            } }
        } }
        // 새는 인사할 때 제 소리(짹짹!)도 낸다. 알은 내지 않고, 네 언어가 다 있다.
        do {
            let suite = "eolla.checks.bird-voice"
            let box = UserDefaults(suiteName: suite)!; box.removePersistentDomain(forName: suite)
            // 참새, 갈매기, 올빼미는 저마다 다른 소리를 낸다.
            func calls(_ species: String) -> Set<String> {
                let family = PetContent.family("bird"), voice = PetContent.species(species)?.voice ?? family?.voice ?? []
                precondition(voice.count >= 3 && voice.allSatisfy { Set($0.keys) == ["ko", "en", "ja", "zh-Hans"] }, "새의 소리 번역: \(species)")
                return Set(family?.voice(species) ?? [])
            }
            let callers = ["sparrow", "seagull", "owl"]
            precondition(callers.reduce(0) { $0 + calls($1).count } == callers.reduce(into: Set<String>()) { $0.formUnion(calls($1)) }.count, "새마다 소리가 다름")
            // 4초 안에 다시 누르면 장난 말로 바뀌므로 볼 때마다 새로 연다. 소리와 말이 반반이라 60번이면 둘 다 나온다. again이면 연달아 세 번 누른 말이다.
            func lines(_ species: String, activeSeconds: Double, again: Bool = false) -> [String] {
                (0..<60).map { _ in
                    let store = PetStore(defaults: box, startTimer: false)
                    var bird = PetRecord(species: species, family: "bird")
                    bird.hatched = activeSeconds > 0
                    bird.activeSeconds = activeSeconds
                    store.habitat.current = bird
                    for _ in 0..<(again ? 3 : 1) { store.greet() }
                    return store.greetingLine
                }
            }
            for species in callers {
                let own = calls(species), others = Set(callers.filter { $0 != species }.flatMap(calls)), grown = lines(species, activeSeconds: PetStage.grown.start)
                precondition(grown.contains(where: own.contains) && !grown.allSatisfy(own.contains), "제 소리와 말을 섞음: \(Set(grown))")
                precondition(!grown.contains(where: others.contains), "다른 새의 소리를 내지 않음: \(species)")
                precondition(!lines(species, activeSeconds: 0).contains(where: own.contains), "알은 소리를 내지 않음: \(species)")
            }
            // 독수리는 연달아 눌러도 제 말만 한다. 아기는 아기 말을 하고, 알은 다른 알과 같다. 네 언어가 다 있고 짧다.
            let eagle = PetContent.species("eagle"), proud = eagle?.lines ?? [], small = eagle?.babyLines ?? []
            precondition(proud.count >= 8 && small.count >= 4 && (proud + small).allSatisfy { Set($0.keys) == ["ko", "en", "ja", "zh-Hans"] && $0.values.allSatisfy { !$0.isEmpty && $0.count <= 24 } }, "독수리의 말 번역")
            for again in [false, true] {
                for (seconds, own) in [(PetStage.baby.start, small), (PetStage.little.start, proud), (PetStage.grown.start, proud)] {
                    let said = Set(lines("eagle", activeSeconds: seconds, again: again)), own = Set(own.map(PetContent.localized))
                    precondition(said.count > 1 && said.isSubset(of: own), "독수리는 제 말만 함: \(said)")
                }
            }
            precondition(Set(lines("eagle", activeSeconds: 0)).isDisjoint(with: (proud + small).map(PetContent.localized)), "알은 도도하지 않음")
            // 독수리의 색은 가장 널리 알려진 흰머리수리 하나뿐이다. 새 알도, 모르는 색이 적힌 기록도 그 색이다.
            precondition(PetContent.colors(species: "eagle").map(\.id) == ["brown"] && PetContent.randomColor(species: "eagle") == "brown", "독수리 색은 하나")
            for other in ["golden", "gray", "orange", ""] {
                precondition(PetContent.resolveColor(species: "eagle", other) == "brown" && PetContent.color(species: "eagle", other)?.id == "brown", "모르는 색도 갈색 독수리: \(other)")
            }
            // 올빼미의 색은 누구나 떠올리는 갈색 하나다(사용자 결정, 2026-12-25). 알에서도 갈색만 나오고, 없는 색 기록도 갈색으로 읽는다.
            precondition(PetContent.colors(species: "owl").map(\.id) == ["brown"] && PetContent.randomColor(species: "owl") == "brown" && PetContent.resolveColor(species: "owl", "gray") == "brown", "올빼미 색은 하나")
            // 같은 종족이라도 독수리는 생선과 닭고기를, 갈매기는 새우 과자와 생선을, 참새와 올빼미는 벌레와 열매를 먹는다. 종을 주지 않으면 종족이 먹는 것이다.
            precondition(PetFood.menu(family: "bird", species: "eagle").map(\.id) == ["fish", "chicken", "water"], "독수리 음식")
            precondition(PetFood.menu(family: "bird", species: "seagull").map(\.id) == ["shrimpcracker", "fish", "water"], "갈매기 음식")
            precondition(PetFood.menu(family: "bird", species: "sparrow").map(\.id) == ["cricket", "fruit", "water"] && PetFood.menu(family: "bird").map(\.id) == ["cricket", "fruit", "water"], "참새 음식")
            // 올빼미가 가장 좋아하는 귀뚜라미는 접시에 담겨 있지 않아 통째로 물어 올려 삼킨다. 열매는 접시째 놓고 먹는다.
            precondition(PetFood.menu(family: "bird", species: "owl").map(\.id) == ["cricket", "fruit", "water"] && PetContent.family("bird")?.diet?.favorites?["owl"] == "cricket", "올빼미 음식")
            precondition(FoodModel.all.first { $0.id == "food-cricket" }.map { $0.dish == nil } == true && FoodModel.all.first { $0.id == "food-fruit" }?.dish != nil, "통째로 삼키는 먹이")
            for family in PetContent.allFamilies {
                for species in family.species {
                    let menu = PetFood.menu(family: family.id, species: species.id)
                    precondition(menu.count == family.eats(species.id).count && menu.contains { $0.kind == .drink }, "종마다 아는 음식과 물: \(species.id)")
                    if let favorite = family.diet?.favorites?[species.id] { precondition(menu.contains { $0.id == favorite }, "좋아하는 음식은 먹는 음식: \(species.id)") }
                }
            }
            // 음식마다 그릴 모델이 있고, 갈매기가 가장 좋아하는 것은 새우 과자다.
            precondition(PetContent.family("bird")?.diet?.favorites?["seagull"] == "shrimpcracker", "갈매기가 가장 좋아하는 간식")
            precondition(PetFood.all.allSatisfy { food in FoodModel.all.contains { $0.id == food.model } && Set(food.name.keys) == ["ko", "en", "ja", "zh-Hans"] }, "음식마다 모델과 이름")
            // 물이 아닌 음식에는 모두 부리에 문 조각의 두 색이 있다. 보관함의 슈퍼푸드(과일 퓌레)처럼 메뉴에 없는 음식도 먹기 때문이다. 접시에 담긴 음식의 접시 높이는 접시 가장자리 칸의 윗면이다.
            for food in PetFood.all {
                guard let model = FoodModel.all.first(where: { $0.id == food.model }) else { continue }
                precondition(model.piece?.count == (food.kind == .drink ? nil : 2), "부리에 문 조각의 색: \(model.id)")
                precondition(model.dish == model.cells.filter { $0.c == "D9D1C4" }.map { $0.p[1] + $0.s[1] / 2 }.max(), "접시의 높이: \(model.id)")
            }
            let store = PetStore(defaults: box, startTimer: false)
            var gull = PetRecord(species: "seagull", family: "bird")
            gull.hatched = true
            gull.activeSeconds = PetStage.grown.start
            store.habitat.current = gull
            precondition(store.foods(.snack).map(\.id) == ["shrimpcracker", "fish"] && store.foods(.drink).map(\.id) == ["water"], "갈매기의 먹이 주기 메뉴")
            // 갈매기의 색은 가장 널리 알려진 흰 몸에 회색 날개 하나다(사용자 결정, 2026-12-25). 알을 여러 번 받아도 그 색이다.
            precondition(PetContent.colors(species: "seagull").map(\.id) == ["white"] && (0..<20).allSatisfy { _ in PetContent.randomColor(species: "seagull") == "white" }, "갈매기 색은 하나")
            // 봉지에서 튀어 올라 공중에서 받아먹는 음식은 새우 과자뿐이다.
            precondition(FoodModel.all.filter { $0.toss != nil }.map(\.id) == ["food-shrimp-cracker"] && FoodModel.all.allSatisfy { ($0.toss?.count ?? 3) == 3 }, "튀어 오르는 음식")
            // 새 종족은 아직 숨겨 두었다. 알, 도감, 상점에 나오지 않는다.
            precondition(birds.allSatisfy { bird in !PetContent.families.contains { $0.contains(bird.species) } }, "새는 아직 공개하지 않음")
            box.removePersistentDomain(forName: suite)
        }
        print("Passed: bird flight, stomping, voice and food")
        // 갈매기의 몸가짐(PetGull). 어느 단계에서 무엇을 하든 발과 부리가 바닥을 뚫지 않고, 한 프레임에 튀지 않고, 다 하면 선 자세로 돌아온다.
        for age in ["baby", "little", "grown"] {
            let id = "bird-\(age)-seagull"
            guard let shape = GullShape(id) else { preconditionFailure("갈매기 뼈대: \(id)") }
            precondition([id + "-walk", id + "-sleep"].allSatisfy { PetSceneController.model($0).flatMap(PetGull.Rig.init) == shape.rig }, "자세마다 뼈대가 같음: \(id)")
            precondition(PetSceneController.flight(id) == .gull && !PetSceneController.hops(id), "갈매기의 움직임: \(id)")
            // 부리 끝이 바닥에 닿는다. 벌린 아랫부리가 뚫지 않을 만큼은 떠 있다.
            var eating = PetGull(shape.rig)
            precondition((0.2...1.3).contains(PetGull.bill(eating.pecking, on: shape.rig).y) && eating.biteReach > 3, "부리가 바닥에 닿음: \(id)")
            // 물은 같은 자리에서 그릇에 담긴 물까지만 숙인다. 물그릇(food-water)은 물 높이가 1.13칸, 바닥 두께가 0.6칸이고 키에 맞춰 0.84배에서 1.35배로 그린다.
            let tall = shape.points(PetGull.Pose()).values.joined().map(\.y).max() ?? 0, bowl = 1.35 * min(1, max(0.55, tall / 20))
            let drinking = shape.rig.bowed(to: shape.rig.water), tip = PetGull.bill(drinking, on: shape.rig), under = (shape.points(drinking)["jaw"]?.map(\.y).min() ?? 0) / bowl
            precondition((0.5...1.05).contains(under) && abs(tip.z - eating.biteReach) < 0.2, "부리가 물에 잠기고 물그릇을 뚫지 않음: \(id) \(under)")
            // 간식은 바닥이나 접시까지만 숙인다. 접시에 담긴 음식은 한 입 먹으면 접시째 0.6배로 줄어든다. 부리에 문 조각은 바닥과 접시 위로 들린 다음에만 보인다.
            for dish in [0, bowl] {
                var gull = PetGull(shape.rig), seen = 0
                let one = Float(PetGull.lengths["munch"]! / 2), grab = Float(PetGull.grab)
                for frame in 0..<Int(one * 120) {
                    var cue = PetGull.Cue()
                    let act = PetGull.Act(name: "munch", start: 1, clock: Float(frame) / 60, dish: dish), size = PetGull.morsel(act)
                    cue.act = act
                    let pose = gull.step(cue, dt: 1 / 60), plate = act.clock < grab ? dish : act.clock < one + grab ? dish * 0.6 : 0
                    let low = shape.points(pose)["jaw"]?.map(\.y).min() ?? -1
                    precondition(low > plate, "부리가 바닥과 접시를 뚫지 않음: \(id) \(dish) \(act.clock)초 \(low)칸")
                    guard size >= 0.02 else { continue }
                    seen += 1
                    precondition(shape.morsel(pose, size) > plate - 0.05, "문 조각이 바닥과 접시를 뚫지 않음: \(id) \(dish) \(act.clock)초 \(shape.morsel(pose, size))칸")
                }
                precondition(seen > 40, "두 입마다 문 조각이 보임: \(id) \(seen)")
            }
            // 새우 과자는 뛰어올라 공중에서 받아먹는다. 과자가 부리에 닿는 순간(snap)이 뛰어오른 꼭대기이고, 그때 두 발이 떠 있다. 넘기고 나면(gone) 조각이 없다. 두 번 되풀이한다.
            do {
                var gull = PetGull(shape.rig), leaps: [Float] = []
                let one = Float(PetGull.lengths["snatch"]! / 2)
                for frame in 0..<Int(one * 2 * 60) {
                    var cue = PetGull.Cue()
                    let clock = Float(frame) / 60, act = PetGull.Act(name: "snatch", start: 1, clock: clock), t = clock.truncatingRemainder(dividingBy: one)
                    cue.act = act
                    let pose = gull.step(cue, dt: 1 / 60), points = shape.points(pose), flown = PetGull.tossed(act)
                    precondition((PetGull.morsel(act) > 0.02) == (t > PetGull.pop + 0.01 && t < PetGull.gone - 0.02) || abs(t - PetGull.pop) < 0.05 || abs(t - PetGull.gone) < 0.05, "튀어 오른 과자가 보이는 때: \(id) \(clock)")
                    precondition((flown < 1) == (t < PetGull.snap - 0.0001) || abs(t - PetGull.snap) < 0.02, "부리에 닿는 때: \(id) \(clock) \(flown)")
                    guard abs(t - PetGull.snap) < 0.009 else { continue }
                    leaps.append(pose.leap)
                    precondition(["footL", "footR"].allSatisfy { (points[$0]?.map(\.y).min() ?? 0) > shape.rig.leap * 0.4 }, "공중에서 받아먹음: \(id) \(clock)")
                }
                precondition(leaps.count >= 2 && leaps.allSatisfy { $0 > shape.rig.leap * 0.95 } && shape.rig.leap > 0.8, "꼭대기에서 받아먹음: \(id) \(leaps)")
            }
            // 장면은 몸을 앞으로 기울인 다음 음식 쪽으로 돌린다. 그렇게 그린 부리도 음식을 놓은 자리에 닿고, 그 바닥 아래로 내려가지 않는다. 걸어가서 먹을 때와 무대에서 돌아앉아 먹을 때의 각도다.
            for yaw in [PetSceneController.model(id + "-walk")?.yaw ?? 0, (PetSceneController.model(id)?.yaw ?? 0) + 0.45] {
                let spot = PetSceneController.mealSpot(bite: CGFloat(eating.biteReach), angle: CGFloat(yaw)), stance = SCNNode()
                stance.eulerAngles = SCNVector3(0.22, CGFloat(yaw), 0)
                for name in ["munch", "sip"] {
                    var gull = PetGull(shape.rig), low = Float.infinity, miss = Float.infinity
                    for frame in 0..<Int(PetGull.lengths[name]! * 60) {
                        var cue = PetGull.Cue()
                        cue.act = PetGull.Act(name: name, start: 1, clock: Float(frame) / 60, floor: spot.floor)
                        let pose = gull.step(cue, dt: 1 / 60), tip = stance.simdConvertPosition(PetGull.bill(pose, on: shape.rig), to: nil)
                        low = min(low, (shape.points(pose)["jaw"]?.map { stance.simdConvertPosition($0, to: nil).y }.min() ?? -99) - Float(spot.point.y))
                        miss = min(miss, simd_distance(tip, SIMD3(spot.point)))
                    }
                    precondition((0...(name == "sip" ? 1.5 : 0.6)).contains(low) && miss < 1.7, "기울여 돌린 부리가 음식 자리에 닿음: \(id) \(name) 각도 \(yaw) 아래 \(low)칸 거리 \(miss)칸")
                }
            }
            // 고개를 젖혀 외칠 때 빨간 부리 끝이 눈을 가리지 않는다. 몸이 옆으로 돌아서 있으면 그만큼 고개를 이쪽으로 돌린다(aside). 쉴 때 돌아선 각도는 0에서 0.5다.
            let face = PetSceneController.model(id)!, joint = face.pivots["head"]!, front = face.cells.filter { $0.part == "head" }
            let eyes = front.filter { $0.slot == "eye" }, end = front.filter { ["nose", "snout", "rim"].contains($0.slot) }.max { $0.p[2] < $1.p[2] }!
            func seen(_ cell: VoxelModel.Cell, _ turn: simd_quatf) -> (lo: SIMD2<Float>, hi: SIMD2<Float>) {
                let corners = (0..<8).map { k in turn.act(SIMD3((0..<3).map { cell.p[$0] - joint[$0] + (k >> $0 & 1 == 0 ? -1 : 1) * cell.s[$0] / 2 })) }
                return (SIMD2(corners.map(\.x).min()!, corners.map(\.y).min()!), SIMD2(corners.map(\.x).max()!, corners.map(\.y).max()!))
            }
            precondition(eyes.count == 2, "눈 둘: \(id)")
            for name in ["longcall", "toss", "plead"] {
                for aside in [0, 0.125, 0.25, 0.375, 0.5] as [Float] {
                    var gull = PetGull(shape.rig), back = 0
                    for frame in 0..<Int(PetGull.lengths[name]! * 60) {
                        var cue = PetGull.Cue()
                        cue.act = PetGull.Act(name: name, start: 1, clock: Float(frame) / 60, aside: aside)
                        let head = gull.step(cue, dt: 1 / 60).head
                        guard head.x < -0.2 else { continue }
                        back += 1
                        let turn = PetGull.spin(0.22, PetGull.Axis.x) * PetGull.spin(aside, PetGull.Axis.y) * PetGull.turn(head), bill = seen(end, turn)
                        for eye in eyes.map({ seen($0, turn) }) {
                            let both = simd_max(min(bill.hi, eye.hi) - max(bill.lo, eye.lo), .zero), whole = eye.hi - eye.lo
                            precondition(both.x * both.y < 0.05 * whole.x * whole.y, "부리 끝이 눈을 가리지 않음: \(id) \(name) \(aside) \(frame)프레임")
                        }
                    }
                    precondition(back > 10, "고개를 젖힘: \(id) \(name)")
                }
            }
            let desk = SIMD2<Float>(1, shape.rig.desk(1))
            var scenes: [(name: String, long: Float, cue: (Float) -> PetGull.Cue)] = PetGull.lengths.map { name, long in
                (name, Float(long), { t in var cue = PetGull.Cue(); cue.act = PetGull.Act(name: name, start: 1, clock: t); return cue })
            }
            func add(_ name: String, _ long: Float = 3, _ set: @escaping (inout PetGull.Cue, Float) -> Void) { scenes.append((name, long, { t in var cue = PetGull.Cue(); set(&cue, t); return cue })) }
            add("walk") { cue, _ in cue.walking = true; cue.speed = 6 }
            add("turn", 0.6) { cue, _ in cue.turning = 4 }
            add("sulky") { cue, _ in cue.sulky = true }
            add("cold") { cue, _ in cue.cold = true }
            add("hot") { cue, _ in cue.hot = true }
            add("doze", 8) { cue, _ in cue.dozing = true }
            add("sleep") { cue, _ in cue.asleep = true }
            add("pet") { cue, _ in cue.petted = true }
            add("typing", 5) { cue, _ in cue.work = .typing; cue.desk = desk }
            add("fast") { cue, _ in cue.work = .fast; cue.desk = desk }
            add("thinking", 5) { cue, _ in cue.work = .thinking; cue.desk = desk }
            add("stretch", 1.3) { cue, t in cue.stretch = PetGull.window(t, 1.3, rise: 0.4, fall: 0.4) }
            add("plate", 2.8) { cue, t in cue.act = PetGull.Act(name: "munch", start: 1, clock: t, dish: bowl) }
            func gap(_ a: [SIMD3<Float>]?, _ b: [SIMD3<Float>]) -> Float { a.map { zip($0, b).map { simd_distance($0, $1) }.max() ?? 0 } ?? 0 }
            for scene in scenes {
                // 같은 일을 하다가 도중에 거울상을 바꾸는 갈매기(turned)도 나란히 본다. 몸이 정면을 지나 돌아서면 거울상이 바뀐다. 바꾼 뒤에는 좌우를 바꿔야 보이는 모습이다.
                var gull = PetGull(shape.rig), turned = gull, flipped = false
                var last: [String: [SIMD3<Float>]] = [:], lastTurned = last, t: Float = 0
                // 하기 전 0.2초와 다 한 뒤 2초는 가만히 선다.
                while t < scene.long + 2.2 {
                    let on = t >= 0.2 && t < scene.long + 0.2, cue = on ? scene.cue(t - 0.2) : PetGull.Cue(), flips = !flipped && t >= 0.2 + scene.long * 0.45
                    if flips {
                        turned.flip()
                        flipped = true
                    }
                    let now = shape.points(gull.step(cue, dt: 1 / 60)), pose = turned.step(cue, dt: 1 / 60), nowTurned = shape.points(flipped ? PetGull.mirrored(pose) : pose)
                    for (part, points) in now {
                        // 바꾼 프레임에 보이는 모습은 바꾸지 않은 것과 같다. 갸웃하거나 기댄 쪽이 그 순간 반대로 꺾이지 않는다.
                        if flips { precondition(gap(nowTurned[part], points) < 0.2, "거울상이 바뀌어도 튀지 않음: \(id) \(scene.name) \(part) \(gap(nowTurned[part], points))칸") }
                        for (points, before) in [(points, last[part]), (nowTurned[part] ?? [], lastTurned[part])] {
                            let low = points.map(\.y).min() ?? 0, far = gap(before, points)
                            precondition(low.isFinite && low > -0.25, "바닥을 뚫지 않음: \(id) \(scene.name) \(part) \(t)초 \(low)칸")
                            // 털기는 빨라서 꼬리 끝이 한 프레임에 2.3칸까지 간다. 긴 날개는 뛰어올라 받아먹으며 힘껏 내려칠 때 끝이 한 프레임에 5칸 넘게 간다. 부위가 순간 이동하면 이보다 훨씬 멀리 간다.
                            precondition(far < (part.hasPrefix("tip") || part.hasPrefix("wing") ? 6.5 : 3), "한 프레임에 튀지 않음: \(id) \(scene.name) \(part) \(t)초 \(far)칸")
                        }
                    }
                    (last, lastTurned) = (now, nowTurned)
                    t += 1 / 60
                }
                let rest = shape.points(PetGull.Pose())
                precondition(rest.allSatisfy { part, points in last[part] != nil && gap(last[part], points) < 0.05 && gap(lastTurned[part], points) < 0.05 }, "다 하면 선 자세로 돌아옴: \(id) \(scene.name)")
            }
            // 걷는 동안 디딘 발은 몸이 나아가는 빠르기 그대로 뒤로 간다. 다르면 발이 바닥에서 미끄러져 보인다. 막 떼는 발이 섞이므로 5%까지는 봐준다.
            var walker = PetGull(shape.rig), cue = PetGull.Cue(), slips: [Float] = []
            cue.walking = true
            cue.speed = 6
            for _ in 0..<60 { _ = walker.step(cue, dt: 1 / 60) }
            var before = walker.pose
            for _ in 0..<240 {
                let pose = walker.step(cue, dt: 1 / 60)
                for (a, b) in [(before.footL, pose.footL), (before.footR, pose.footR)] where a.y < 0.001 && b.y < 0.001 { slips.append((b.z - a.z) * 60 + cue.speed / 0.913) }
                before = pose
            }
            precondition(slips.count > 100 && slips.allSatisfy { abs($0) < cue.speed * 0.05 }, "디딘 발이 미끄러지지 않음: \(id) \(slips.map(abs).max() ?? 99)")
            // 거울상을 바꾸는 순간 보이는 모습은 그대로다.
            let seen = walker.pose
            walker.flip()
            precondition(PetGull.mirrored(walker.pose) == seen, "거울상이 바뀌어도 같은 모습: \(id)")
            // 맥북 앞에서는 부리가 자판에 닿는다.
            eating = PetGull(shape.rig)
            var typing = PetGull.Cue(), lowest: Float = 99
            typing.work = .typing
            typing.desk = desk
            for _ in 0..<300 { lowest = min(lowest, PetGull.bill(eating.step(typing, dt: 1 / 60), on: shape.rig).y) }
            precondition(lowest > desk.x + 0.5 && lowest < desk.x + 3, "부리로 자판을 쫌: \(id) \(lowest)")
            // 앱을 석 달 넘게 켜 둔 뒤에도 막 켰을 때와 똑같이 졸고 자판을 쫀다. 흐른 시간을 Float로 셌을 때는 사흘쯤 지나면 한 프레임을 더해도 값이 그대로라 그 자세로 굳었다.
            // 8,400,000초는 조는 박자(5.6초)와 자판을 쪼는 박자(2.1초)가 모두 처음으로 돌아오는 때다.
            for work in [nil, PetGull.Work.typing] {
                var young = PetGull(shape.rig), old = PetGull(shape.rig, clock: 8_400_000), cue = PetGull.Cue()
                cue.dozing = work == nil
                cue.work = work
                cue.desk = desk
                for frame in 0..<720 {
                    let gap = simd_distance(PetGull.bill(young.step(cue, dt: 1 / 120), on: shape.rig), PetGull.bill(old.step(cue, dt: 1 / 120), on: shape.rig))
                    precondition(gap < 0.01, "오래 켜 두어도 같은 박자로 움직임: \(id) \(frame) \(gap)칸")
                }
            }
        }
        print("Passed: gull body")
        // EOLLA-45: 자리가 꽉 차면 새 알은 오지 않고 나중에 다시 주지도 않는다. 꼬마가 되어도 오지 않고, 어른이 되면 자리가 비어 온다.
        do {
            let suite = "eolla.checks.full-slots"
            let slots = UserDefaults(suiteName: suite)!; slots.removePersistentDomain(forName: suite)
            let full = PetStore(defaults: slots, startTimer: false)
            full.adopt(species: "gecko", name: "가득")
            full.habitat.current?.hatched = true
            full.habitat.current?.activeSeconds = PetStage.little.start - 1
            func resting(_ seconds: Double) -> PetRecord { var pet = PetRecord(species: "frilled", family: "lizard"); pet.hatched = true; pet.activeSeconds = seconds; return pet }
            full.habitat.resting = [resting(100), resting(200)]
            precondition(full.raisingCount == 3, "자리 셋이 참")
            full.addGrowth(5); full.save()
            precondition(full.doorEgg == nil, "꽉 차면 꼬마가 되어도 알이 오지 않음")
            full.habitat.current?.activeSeconds = PetStage.grown.start - 1
            full.addGrowth(5); full.save()
            precondition(full.doorEgg != nil && full.raisingCount == 2, "어른이 되면 자리가 비어 알이 옴")
            // 문 앞 알이 기다리는 동안 다른 길로 자리가 차면 그 알은 지나가고, 그 알을 아직 가진 기록과 합쳐도 돌아오지 않는다.
            let passing = full.doorEgg!
            var filled = full.habitat; filled.resting = [resting(100), resting(200), resting(300)]
            let afterFill = PetStore.normalized(filled)
            precondition(afterFill.doorEgg == nil && afterFill.removedPetIDs?.contains(passing.id) == true, "꽉 차면 문 앞 알은 지나가고 ID를 남김")
            var roomy = afterFill; roomy.resting = [resting(100)]; roomy.updatedAt = Date().addingTimeInterval(60)
            var stale = full.habitat; stale.updatedAt = Date()
            for preferCloud in [false, true] {
                precondition(PetStore.merged(local: stale, remote: roomy, preferCloud: preferCloud).doorEgg?.id != passing.id, "지나간 문 앞 알은 자리가 나도 돌아오지 않음")
            }
            // 두 Mac이 서로 모른 채 받은 펫을 합쳐 셋을 넘으면 많이 자란 셋만 남고 나머지는 지워진다. 대기 칸은 늘 비고, 자리가 나도 되살아나지 않는다.
            var macA = SavedHabitat(); macA.current = resting(5000); macA.resting = [resting(4000), resting(10)]; macA.updatedAt = Date()
            var macB = SavedHabitat(); macB.current = resting(3000); macB.resting = [resting(20)]; macB.updatedAt = Date().addingTimeInterval(30)
            for preferCloud in [false, true] {
                let joined = PetStore.merged(local: macA, remote: macB, preferCloud: preferCloud)
                let kept = Set(([joined.current].compactMap { $0 } + (joined.resting ?? [])).map(\.activeSeconds))
                precondition(kept == [5000, 4000, 3000] && joined.waiting == nil, "넘치면 많이 자란 셋만 남고 대기 칸은 비움")
                precondition(Set(joined.removedPetIDs ?? []).isSuperset(of: [macA.resting![1].id, macB.resting![0].id]), "지운 넘친 펫의 ID를 남김")
                var grownUp = joined; grownUp.current?.activeSeconds = PetStage.grown.start + 1; grownUp.updatedAt = Date().addingTimeInterval(60)
                let again = PetStore.merged(local: grownUp, remote: macA, preferCloud: false)
                precondition(!again.ownedPets.contains { $0.id == macA.resting![1].id }, "자리가 나도 지운 넘친 펫은 되살아나지 않음")
            }
            // 새 Mac에서 받은 알이 나와 있어도 다른 Mac에서 오래 키운 셋을 밀어내지 않는다. 나온 펫이 남으면 계속 나와 있다.
            var newMac = SavedHabitat(); newMac.current = resting(0); newMac.updatedAt = Date().addingTimeInterval(60)
            for preferCloud in [false, true] {
                let joined = PetStore.merged(local: newMac, remote: macA, preferCloud: preferCloud)
                let kept = Set(([joined.current].compactMap { $0 } + (joined.resting ?? [])).map(\.id))
                precondition(kept == Set([macA.current!.id] + macA.resting!.map(\.id)) && joined.removedPetIDs?.contains(newMac.current!.id) == true, "새 Mac의 알이 오래 키운 펫을 밀어내지 않음")
            }
            let shownStays = PetStore.merged(local: macB, remote: macA, preferCloud: false)
            precondition(shownStays.current?.id == macB.current?.id, "남은 나온 펫은 그대로 나와 있음")
            // 예전 버전이 대기 칸에 펫을 남긴 기록은 불러올 때 자리가 꽉 찼으면 지운다.
            var legacy = SavedHabitat(); legacy.current = resting(5000); legacy.resting = [resting(4000), resting(3000)]; legacy.waiting = [resting(2000)]
            slots.set(try JSONEncoder().encode(legacy), forKey: "eolla.habitat.v1")
            let loaded = PetStore(defaults: slots, startTimer: false)
            precondition(loaded.raisingCount == 3 && loaded.habitat.waiting == nil && !loaded.habitat.ownedPets.contains { $0.id == legacy.waiting![0].id }, "옛 대기 칸 펫은 불러올 때 지움")
            slots.removePersistentDomain(forName: suite)
        }
        print("Passed: full slots")
        print("Passed: family data, deferred growth, feeding, weather, removed places data, growth boundaries, egg hatching, adoption guard, persistence, unique species, next egg, abandon, friends at home and door egg, friend swap state, cloud merge of friends, chosen adoption, cloud consent, corrupt data preservation, turtle release, pet switching")
    }
}
