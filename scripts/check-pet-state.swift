import CoreLocation
import Foundation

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
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        // 이전 버전에서 분양받은 알이 30분 전이면 눌러서 깨우는 알이 된다.
        defaults.set(Data(#"{"version":1,"collection":[],"preferences":{"visible":true,"size":1,"reducedMotion":false},"current":{"id":"\#(UUID().uuidString)","species":"gecko","color":"sage","activeSeconds":600,"adoptedAt":0,"isRare":false,"name":"콩이"}}"#.utf8), forKey: "eolla.habitat.v1")
        let migrated = PetStore(defaults: defaults, startTimer: false).current
        precondition(migrated?.hatched == false, "이전 버전의 알도 부화 대기")
        precondition(migrated?.color == "grove", "저장된 예전 색을 새 팔레트로 이전")
        defaults.removeObject(forKey: "eolla.habitat.v1")
        let store = PetStore(defaults: defaults, startTimer: false)
        precondition(store.current == nil)
        store.adopt()
        let first = store.current!.id
        store.adopt()
        precondition(store.current?.id == first, "성장 중 교체 금지")
        precondition(PetPalette.colors.contains { $0.id == store.current?.color }, "분양 때 팔레트 안의 색이 정해짐")
        precondition(PetPreferences().size == 1 && PetPreferences.sizeRange.contains(1), "기본 크기 100%")
        store.setColor("blue")
        store.updatePreferences { $0.visible = false; $0.size = 1.3; $0.positionX = 42 }
        let restored = PetStore(defaults: defaults, startTimer: false)
        precondition(restored.current?.id == first && restored.color == "blue")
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
        try await Task.sleep(for: .seconds(2))
        precondition(!store.hatching && store.current?.hatched == true && store.modelID == "baby", "부화 후 아기")
        precondition(PetStore(defaults: defaults, startTimer: false).current?.hatched == true, "부화 상태 저장")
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
        // 처음부터 다시 시작(abandon): 보관함에 넣지 않고 지우며, 다시 분양받을 수 있고 재실행 후에도 유지된다.
        let kept = store.habitat.collection.count
        store.updatePreferences { $0.positionX = 42 }
        store.abandon()
        precondition(store.current == nil && store.habitat.collection.count == kept, "처음부터 다시 시작해 지운 친구는 보관하지 않음")
        precondition(store.habitat.preferences.positionX == nil, "다시 시작 시 위치 초기화")
        precondition(PetStore(defaults: defaults, startTimer: false).current == nil, "다시 시작 상태 저장")
        store.abandon()
        store.adopt()
        precondition(store.current?.modelID == "egg" && store.current?.name?.isEmpty == false, "다시 시작 후 새 분양")
        // 온보딩: 미리 뽑은 종과 지은 이름으로 분양한다.
        store.abandon()
        let drawn = store.drawSpecies()
        store.adopt(species: drawn, color: "rose", name: "아주아주아주아주아주 긴 이름입니다")
        precondition(store.current?.color == "rose", "온보딩에서 뽑은 색으로 분양")
        precondition(store.current?.species == drawn && store.current?.name?.count == PetStore.nameLimit, "지정한 종과 이름으로 분양")
        // 먹이: 알은 먹지 않고, 종족이 먹는 음식만 메뉴에 나오며, 10분 안 네 번째 간식은 거절한다.
        precondition(store.foods(.snack).isEmpty && store.foods(.drink).isEmpty, "알은 먹이 메뉴 없음")
        store.habitat.current?.activeSeconds = PetStage.grown.start
        store.habitat.current?.hatched = true
        store.habitat.current?.species = "gecko"
        precondition(store.foods(.snack).map(\.id) == ["cricket", "fruit", "greens"] && store.foods(.drink).map(\.id) == ["water"], "도마뱀 음식 메뉴")
        precondition(PetFood.menu(family: "test-turtle").map(\.id) == ["greens", "water"], "종족마다 다른 음식")
        var reactions: [PetMeal.Reaction] = []
        for food in ["fruit", "cricket", "water", "greens", "cricket"] {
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
        store.feed("bone", side: 1)
        precondition(store.meal == nil, "종족이 먹지 않는 음식은 주지 못함")
        precondition(store.current?.meals == ["fruit": 1, "cricket": 1, "greens": 1, "water": 2], "거절한 간식은 세지 않고 먹은 횟수 저장: \(store.current?.meals ?? [:])")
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
        // 익숙한 곳: 3시간 머문 칸과 그 둘레는 익숙하고, 익숙한 곳이 생긴 뒤에야 낯선 곳에서 낯을 가린다.
        var book = PlaceBook()
        let home = PlaceBook.cell(CLLocation(latitude: 37.5665, longitude: 126.978))
        let nearby = PlaceBook.cell(CLLocation(latitude: 37.5665 + PlaceBook.step, longitude: 126.978))
        let far = PlaceBook.cell(CLLocation(latitude: 35.18, longitude: 129.08))
        book.add(PlaceBook.familiarSeconds, at: home)
        precondition(book.isFamiliar(home) && book.isFamiliar(nearby) && !book.isFamiliar(far), "익숙한 칸과 둘레: \(home) \(nearby)")
        store.arrive(at: far)
        precondition(store.mood != .shy, "익숙한 곳이 없으면 낯가리지 않음")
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
        precondition(careStore.thirstPercent == 0 && careStore.hungerPercent == 100, "물은 목마름만 해소")
        careStore.finishMeal(careStore.meal!.id)
        careStore.feed(careStore.foods(.snack).first!.id)
        precondition(careStore.hungerPercent == 0, "간식은 배고픔 해소")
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
        print("Passed: family data, deferred growth, feeding, weather, places, growth boundaries, egg hatching, adoption guard, persistence, unique species, next egg, abandon, chosen adoption, cloud consent, corrupt data preservation")
    }
}
