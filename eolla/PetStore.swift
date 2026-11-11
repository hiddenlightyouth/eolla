import AppKit
import SwiftUI
import Combine

struct PetRecord: Codable, Identifiable {
    var id = UUID()
    var species: String
    var color: String = "grove"
    var activeSeconds: Double = 0
    var adoptedAt = Date()
    var isRare = Int.random(in: 0..<20) == 0
    // 이름이 없던 이전 저장 데이터도 읽을 수 있게 옵셔널로 둔다.
    var name: String?

    var modelID: String {
        switch activeSeconds {
        case ..<1800: return "egg"
        case ..<32400: return "baby"
        case ..<97200: return "child"
        case ..<259200: return "teen-" + species
        default: return species
        }
    }
    var isAdult: Bool { activeSeconds >= 259200 }
}

struct PetPreferences: Codable {
    var visible = true
    var size = 1.0
    var reducedMotion = false
    var positionX: Double?
    var positionY: Double?
    // iCloud 보관 동의. 이전 저장 데이터에는 없으므로 옵셔널이며 nil은 꺼짐이다.
    var cloudSync: Bool?
}

struct SavedHabitat: Codable {
    var version = 1
    var current: PetRecord?
    var collection: [PetRecord] = []
    var preferences = PetPreferences()
    // 친구가 바뀌거나 이름, 색을 고친 시각. iCloud와 맞출 때 어느 쪽이 최신인지 가린다.
    var updatedAt: Date?
}

enum PetMood: String, CaseIterable {
    case idle, happy, sleepy, warm, held
}

@MainActor
final class PetStore: ObservableObject {
    static let species = ["gecko", "iguana", "bearded", "komodo", "frilled"]
    static let names: [String: LocalizedStringResource] = ["gecko": "볏도마뱀붙이", "iguana": "그린 이구아나", "bearded": "턱수염도마뱀", "komodo": "코모도왕도마뱀", "frilled": "목도리도마뱀"]
    // 언어마다 다른 이름 목록을 쓴다. 쉼표로 구분한 한 문자열로 번역한다.
    static var randomNames: [String] { String(localized: "모찌,콩이,보리,두부,호두,밤이,초코,구름,감자,토리,라임,쑥이,단추,몽이,후추,자두").split(separator: ",").map(String.init) }
    static let nameLimit = 12
    @Published var habitat: SavedHabitat
    @Published var mood: PetMood = .idle
    @Published var greeting = false
    @Published var storageMessage: String?
    private let defaults: UserDefaults
    private var timer: Timer?
    private var lastTick = ProcessInfo.processInfo.systemUptime
    private var lastSave = ProcessInfo.processInfo.systemUptime
    private var reactionUntil = Date.distantPast
    private var sleeping = false
    private var observers: [NSObjectProtocol] = []
    private var canPersist = true
    private static let key = "eolla.habitat.v1"
    private let cloud: NSUbiquitousKeyValueStore?
    private var cloudObserver: NSObjectProtocol?
    private var lastCloudSave = ProcessInfo.processInfo.systemUptime
    var desktop: DesktopPetController?

    init(defaults: UserDefaults = .standard, cloud: NSUbiquitousKeyValueStore? = nil, startTimer: Bool = true) {
        self.defaults = defaults
        self.cloud = cloud
        if let data = defaults.data(forKey: "eolla.habitat.v1") {
            do {
                let saved = try JSONDecoder().decode(SavedHabitat.self, from: data)
                guard saved.version == 1,
                      saved.current.map({ Self.species.contains($0.species) && $0.activeSeconds.isFinite && $0.activeSeconds >= 0 }) ?? true
                else { throw CocoaError(.coderReadCorrupt) }
                habitat = saved
                habitat.preferences.size = min(1.5, max(0.7, habitat.preferences.size))
            } catch {
                habitat = SavedHabitat()
                storageMessage = String(localized: "저장된 친구를 읽지 못했어요. 원본 데이터는 그대로 보관하고 있어요.")
                canPersist = false
            }
        } else { habitat = SavedHabitat() }
        if habitat.current != nil, (habitat.current?.name ?? "").isEmpty { habitat.current?.name = Self.randomNames.randomElement() }
        if let cloud, canPersist {
            cloudObserver = NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud, queue: .main) { [weak self] note in
                let reason = note.userInfo?[NSUbiquitousKeyValueStoreChangeReasonKey] as? Int
                Task { @MainActor [weak self] in
                    // 처음 내려받거나 계정이 바뀌면 iCloud의 기록을 따른다.
                    self?.mergeCloud(preferCloud: reason == NSUbiquitousKeyValueStoreInitialSyncChange || reason == NSUbiquitousKeyValueStoreAccountChange)
                }
            }
            cloud.synchronize()
            mergeCloud(preferCloud: false)
        }
        guard startTimer else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.tick() }
        }
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.sleeping = true; self?.save() }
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
    var color: String { current?.color ?? "grove" }
    var name: String { current?.name ?? "" }
    // 앱을 켜 둔 누적 시간(분). 성장 기준과 같은 값이다.
    var togetherMinutes: Int { Int((current?.activeSeconds ?? 0) / 60) }
    var cloudSync: Bool { habitat.preferences.cloudSync == true }
    var isVisible: Bool { habitat.preferences.visible }
    var reducedMotion: Bool { habitat.preferences.reducedMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    // 아직 만나지 못한 종을 먼저 뽑는다. 지금 친구가 성체라면 곧 보관될 것이므로 만난 종으로 센다.
    func drawSpecies() -> String {
        var discovered = Set(habitat.collection.map(\.species))
        if let pet = current { discovered.insert(pet.species) }
        let available = Self.species.filter { !discovered.contains($0) }
        return (available.isEmpty ? Self.species : available).randomElement()!
    }

    // 온보딩은 미리 뽑은 종과 사용자가 지은 이름을 넘긴다. 비우면 무작위로 정한다.
    func adopt(species: String? = nil, name: String? = nil) {
        guard canPersist, current == nil || current?.isAdult == true else { return }
        let chosen = species.flatMap { Self.species.contains($0) ? $0 : nil } ?? drawSpecies()
        if let pet = current { habitat.collection.append(pet) }
        habitat.current = PetRecord(species: chosen, name: name.map { String($0.prefix(Self.nameLimit)) } ?? Self.randomNames.randomElement())
        habitat.preferences.visible = true
        habitat.updatedAt = Date()
        save()
        desktop?.sync()
    }

    // 현재 친구를 보관하지 않고 지운다. 첫 화면으로 돌아가 다시 분양받는다.
    func abandon() {
        guard canPersist, current != nil else { return }
        habitat.current = nil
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
        if on {
            cloud?.synchronize()
            mergeCloud(preferCloud: false)
        }
        save()
    }

    func updatePreferences(_ change: (inout PetPreferences) -> Void) {
        change(&habitat.preferences)
        save(toCloud: false)
        desktop?.sync()
    }

    func setColor(_ color: String) {
        guard PetPalette.colors.contains(where: { $0.id == color }) else { return }
        habitat.current?.color = color
        habitat.updatedAt = Date()
        save()
    }

    // 입력 중에는 이 Mac에만 저장하고, 입력을 마치면 iCloud에도 올린다.
    func setName(_ name: String, finished: Bool = false) {
        guard current != nil else { return }
        habitat.current?.name = String(name.prefix(Self.nameLimit))
        habitat.updatedAt = Date()
        save(toCloud: finished)
    }

    func greet() {
        reactionUntil = Date().addingTimeInterval(2)
        mood = .happy
        greeting = true
    }

    func hold(_ held: Bool) {
        reactionUntil = held ? .distantFuture : Date().addingTimeInterval(1)
        mood = held ? .held : .happy
    }

    func save(toCloud: Bool = true) {
        guard canPersist else { return }
        do {
            let data = try JSONEncoder().encode(habitat)
            defaults.set(data, forKey: Self.key)
            if toCloud, cloudSync, let cloud {
                cloud.set(data, forKey: Self.key)
                lastCloudSave = ProcessInfo.processInfo.systemUptime
            }
        } catch { storageMessage = String(localized: "변경 사항을 저장하지 못했어요. 앱을 종료하기 전에 다시 확인해 주세요.") }
    }

    // iCloud의 기록을 이 Mac의 기록과 합친다. 크기와 위치 같은 설정은 기기마다 따로 둔다.
    func mergeCloud(preferCloud: Bool) {
        guard canPersist, cloudSync, let cloud, let data = cloud.data(forKey: Self.key),
              let remote = try? JSONDecoder().decode(SavedHabitat.self, from: data), remote.version == 1,
              remote.current.map({ Self.species.contains($0.species) && $0.activeSeconds.isFinite && $0.activeSeconds >= 0 }) ?? true
        else { return }
        let known = Set(habitat.collection.map(\.id))
        habitat.collection.append(contentsOf: remote.collection.filter { !known.contains($0.id) && Self.species.contains($0.species) })
        habitat.collection.sort { $0.adoptedAt < $1.adoptedAt }
        let untouched = habitat.current == nil && habitat.updatedAt == nil
        let remoteNewer = preferCloud || untouched || (remote.updatedAt ?? .distantPast) > (habitat.updatedAt ?? .distantPast)
        if let theirs = remote.current, let mine = habitat.current, theirs.id == mine.id {
            // 같은 친구라면 더 많이 자란 쪽의 시간을 남긴다.
            var merged = remoteNewer ? theirs : mine
            merged.activeSeconds = max(theirs.activeSeconds, mine.activeSeconds)
            habitat.current = merged
        } else if remoteNewer {
            habitat.current = remote.current
        }
        if remoteNewer { habitat.updatedAt = remote.updatedAt }
        save(toCloud: false)
        desktop?.sync()
    }

    func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = max(0, min(now - lastTick, 5))
        lastTick = now
        if !sleeping, current != nil { habitat.current?.activeSeconds += elapsed }
        if Date() > reactionUntil {
            greeting = false
            let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .null)
            let hour = Calendar.current.component(.hour, from: Date())
            let thermal = ProcessInfo.processInfo.thermalState
            let next: PetMood = (thermal == .serious || thermal == .critical) ? .warm : (idle > 180 || hour >= 23 || hour < 6) ? .sleepy : .idle
            if mood != next { mood = next }
        }
        // iCloud는 잦은 쓰기를 제한하므로 5분 간격으로만 올린다.
        if now - lastSave >= 15 { save(toCloud: now - lastCloudSave >= 300); lastSave = now }
    }

    func stop() {
        desktop?.stop()
        timer?.invalidate()
        timer = nil
        for observer in observers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        observers.removeAll()
        if let cloudObserver { NotificationCenter.default.removeObserver(cloudObserver) }
        cloudObserver = nil
        save()
    }
}
