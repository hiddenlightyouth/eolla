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
}

struct SavedHabitat: Codable {
    var version = 1
    var current: PetRecord?
    var collection: [PetRecord] = []
    var preferences = PetPreferences()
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
    var desktop: DesktopPetController?

    init(defaults: UserDefaults = .standard, startTimer: Bool = true) {
        self.defaults = defaults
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
    var isVisible: Bool { habitat.preferences.visible }
    var reducedMotion: Bool { habitat.preferences.reducedMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    func adopt() {
        guard canPersist, current == nil || current?.isAdult == true else { return }
        if let pet = current { habitat.collection.append(pet) }
        let discovered = Set(habitat.collection.map(\.species))
        let available = Self.species.filter { !discovered.contains($0) }
        habitat.current = PetRecord(species: (available.isEmpty ? Self.species : available).randomElement()!, name: Self.randomNames.randomElement())
        habitat.preferences.visible = true
        save()
        desktop?.sync()
    }

    // 현재 친구를 보관하지 않고 지운다. 첫 화면으로 돌아가 다시 분양받는다.
    func abandon() {
        guard canPersist, current != nil else { return }
        habitat.current = nil
        habitat.preferences.positionX = nil
        habitat.preferences.positionY = nil
        save()
        desktop?.sync()
    }

    func updatePreferences(_ change: (inout PetPreferences) -> Void) {
        change(&habitat.preferences)
        save()
        desktop?.sync()
    }

    func setColor(_ color: String) {
        guard PetPalette.colors.contains(where: { $0.id == color }) else { return }
        habitat.current?.color = color
        save()
    }

    func setName(_ name: String) {
        guard current != nil else { return }
        habitat.current?.name = String(name.prefix(Self.nameLimit))
        save()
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

    func save() {
        guard canPersist else { return }
        do {
            defaults.set(try JSONEncoder().encode(habitat), forKey: "eolla.habitat.v1")
        } catch { storageMessage = String(localized: "변경 사항을 저장하지 못했어요. 앱을 종료하기 전에 다시 확인해 주세요.") }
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
        if now - lastSave >= 15 { save(); lastSave = now }
    }

    func stop() {
        desktop?.stop()
        timer?.invalidate()
        timer = nil
        for observer in observers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        observers.removeAll()
        save()
    }
}
