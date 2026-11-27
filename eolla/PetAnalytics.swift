import AppKit
import Combine
import StoreKit
#if canImport(FirebaseCore) && canImport(FirebaseAnalytics)
import FirebaseCore
import FirebaseAnalytics
#endif

// 사용 통계(Firebase Analytics, GA4). 사용자 결정(2026-11-17): 펫을 얼마나 켜 두고 무엇을 하는지 최대한 모은다.
// 1. Firebase 패키지(FirebaseAnalytics)와 eolla/GoogleService-Info.plist가 둘 다 있을 때만 켜진다. 없으면 아무것도 보내지 않고 빌드도 된다.
// 2. 개발 빌드는 스킴 인자 -FIRDebugEnabled가 있을 때만 보낸다(Firebase DebugView로 바로 보인다). TestFlight와 App Store판은 늘 보낸다.
// 3. 펫 이름처럼 사용자가 쓴 글, 위치 칸, 다른 앱 이름, 키 입력 내용은 보내지 않는다. 광고 신호는 모두 거절한다(setConsent).
// 4. 사용자가 고르기 전에는 꺼짐이다. 온보딩의 "사용 통계를 보낼까요?"나 설정의 "사용 통계 보내기"에서 켠 사람만 보낸다.
//    켜기 전에는 Firebase를 설정하지도 않으므로 아무것도 나가지 않는다(App Store 심사 지침 5.1.1(ii), EOLLA-38).
//    끄면 그 자리에서 수집을 멈춘다. 이 선택은 이 Mac에만 저장한다.
// 5. 메뉴 막대 앱은 거의 앞에 나오지 않아 Firebase의 기본 참여 시간이 실제보다 훨씬 짧다. 그래서 켜 둔 시간을 직접 재서 30분마다 app_uptime으로 보낸다.
// 6. 오류도 같은 길로 보낸다. 앱이 잡은 오류는 app_error(error), 멈춤과 강제 종료는 MetricKit 진단(PetDiagnostics)이다.
@MainActor
final class PetAnalytics: ObservableObject {
    static let shared = PetAnalytics()

    private static let enabledKey = "eolla.analytics.enabled"
    private static let uptimeKey = "eolla.analytics.uptime"
    // 켜 둔 시간을 이만큼 모을 때마다 한 번 보낸다.
    private static let uptimeChunk: Double = 1800
    private static let sampleEvery: Double = 60

    @Published private(set) var enabled: Bool
    // Firebase 설정까지 끝나 실제로 보내는 중인지.
    private(set) var running = false
    private weak var store: PetStore?
    private var queue: [(name: String, parameters: [String: Any])] = []
    private var timer: Timer?
    private var lastSample = ProcessInfo.processInfo.systemUptime
    private var uptime: Uptime
    private var properties: [String: String] = [:]
    private var propertyCheck: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    private var channel = "app_store"
    // 같은 곳의 오류는 한 시간에 한 번만 보낸다(날씨처럼 되풀이해 실패하는 곳).
    private var lastErrors: [String: Double] = [:]

    // 켜 둔 시간을 상태별로 나눠 모은 것. 앱이 갑자기 꺼져도 다음 실행에 보낼 수 있게 UserDefaults에 둔다.
    struct Uptime: Codable, Equatable {
        var seconds = 0.0
        var visible = 0.0
        var userActive = 0.0
        var asleep = 0.0
        var working = 0.0
        var eating = 0.0
        var weather = 0.0
        var warm = 0.0
        var hungry = 0.0
        var thirsty = 0.0
        var egg = 0.0
    }

    private init() {
        // 저장된 선택이 없으면 꺼짐이다(EOLLA-38).
        enabled = UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? false
        if let data = UserDefaults.standard.data(forKey: Self.uptimeKey), let saved = try? JSONDecoder().decode(Uptime.self, from: data) {
            uptime = saved
        } else {
            uptime = Uptime()
        }
    }

    // 이 빌드에 Firebase가 들어 있는지. 설정 화면의 설명에 쓴다.
    static var isAvailable: Bool {
        #if canImport(FirebaseCore) && canImport(FirebaseAnalytics)
        return Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil
        #else
        return false
        #endif
    }

    private static var allowedInThisBuild: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-FIRDebugEnabled")
        #else
        return true
        #endif
    }

    // applicationDidFinishLaunching에서 한 번 부른다. 사용 통계를 켠 사람만 실제로 시작한다(begin).
    func start(store: PetStore) {
        guard self.store == nil else { return }
        self.store = store
        begin()
    }

    // Firebase를 설정하고 수집을 시작한다. 켜기 전에는 Firebase를 설정하지 않는다(EOLLA-38).
    // 앱 시작 때 켜져 있으면 start가, 온보딩이나 설정에서 처음 켜면 setEnabled가 부른다.
    private func begin() {
        guard !running, store != nil else { return }
        guard enabled, Self.isAvailable, Self.allowedInThisBuild else { queue.removeAll(); return }
        #if canImport(FirebaseCore) && canImport(FirebaseAnalytics)
        if FirebaseApp.app() == nil { FirebaseApp.configure() }
        Analytics.setConsent([.analyticsStorage: .granted, .adStorage: .denied, .adUserData: .denied, .adPersonalization: .denied])
        Analytics.setUserProperty("false", forName: AnalyticsUserPropertyAllowAdPersonalizationSignals)
        Analytics.setAnalyticsCollectionEnabled(true)
        #endif
        running = true
        PetDiagnostics.shared.start()
        #if DEBUG
        channel = "debug"
        #endif
        refreshProperties(logChanges: false)
        let waiting = queue
        queue.removeAll()
        for event in waiting { send(event.name, event.parameters) }
        // 지난번에 다 못 보낸 켜 둔 시간(갑자기 꺼진 경우).
        if uptime.seconds >= Self.sampleEvery { sendUptime() }
        lastSample = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: Self.sampleEvery, repeats: true) { _ in
            MainActor.assumeIsolated { PetAnalytics.shared.sample() }
        }
        timer.tolerance = 10
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        // 잠자기 전에는 모은 시간을 보낸다. 잠든 동안은 켜 둔 시간으로 치지 않는다.
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { PetAnalytics.shared.sample(); PetAnalytics.shared.sendUptime() }
        })
        observers.append(center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { PetAnalytics.shared.lastSample = ProcessInfo.processInfo.systemUptime }
        })
        Task {
            await DebugAccess.shared.check()
            if DebugAccess.shared.testFlight { channel = "testflight" }
            refreshProperties(logChanges: false)
        }
    }

    // applicationWillTerminate에서 부른다. 남은 시간을 보낸다(Firebase는 다음 실행에 마저 올린다).
    func stop() {
        guard running else { return }
        sample()
        sendUptime()
        log("app_quit")
        timer?.invalidate()
        timer = nil
        for observer in observers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        observers.removeAll()
    }

    // 온보딩과 설정에서 고른 값. 고른 것 자체를 저장해 다음 실행에도 그대로 둔다.
    func setEnabled(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: Self.enabledKey)
        guard on != enabled else { return }
        enabled = on
        if !on {
            uptime = Uptime()
            UserDefaults.standard.removeObject(forKey: Self.uptimeKey)
            queue.removeAll()
        }
        #if canImport(FirebaseCore) && canImport(FirebaseAnalytics)
        if running { Analytics.setAnalyticsCollectionEnabled(on) }
        #endif
        if on {
            guard running else { begin(); return }
            lastSample = ProcessInfo.processInfo.systemUptime
            refreshProperties(logChanges: false)
        }
    }

    // 이벤트 하나. 이름과 값 이름은 영어 snake_case(40자 이하), 글자 값은 100자 이하로 쓴다.
    // Firebase 설정 전(앱 시작 직후)에 온 이벤트는 모아 두었다가 설정이 끝나면 보낸다.
    func log(_ name: String, _ parameters: [String: Any] = [:]) {
        guard enabled else { return }
        guard running else {
            if store == nil, queue.count < 100 { queue.append((name, parameters)) }
            return
        }
        send(name, parameters)
    }

    // 앱이 잡은 오류 하나. area는 어디서 났는지(영어 snake_case), 값은 오류의 도메인과 번호만 보낸다.
    // 오류 설명 글(localizedDescription)은 파일 경로나 계정 이름이 섞일 수 있어 보내지 않는다.
    func error(_ area: String, _ error: (any Error)? = nil) {
        let now = ProcessInfo.processInfo.systemUptime
        if let last = lastErrors[area], now - last < 3600 { return }
        lastErrors[area] = now
        var parameters: [String: Any] = ["area": area]
        if let error {
            let ns = error as NSError
            parameters["error_domain"] = ns.domain
            parameters["error_code"] = ns.code
        }
        log("app_error", parameters)
    }

    func screen(_ name: String) {
        #if canImport(FirebaseCore) && canImport(FirebaseAnalytics)
        log(AnalyticsEventScreenView, [AnalyticsParameterScreenName: name, AnalyticsParameterScreenClass: "eolla"])
        #endif
    }

    // App Store 결제 기록을 Firebase 매출로 남긴다(purchase 이벤트, 금액과 통화 포함).
    func transaction(_ transaction: Transaction) {
        guard enabled, running else { return }
        #if canImport(FirebaseCore) && canImport(FirebaseAnalytics)
        Analytics.logTransaction(transaction)
        #endif
    }

    // 설정이 바뀌었을 수 있을 때(저장할 때마다) 부른다. 슬라이더를 끄는 동안 여러 번 와도 멈춘 뒤 한 번만 센다.
    func preferencesMayHaveChanged() {
        guard running, enabled else { return }
        propertyCheck?.cancel()
        propertyCheck = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PetAnalytics.shared.refreshProperties(logChanges: true)
        }
    }

    private func send(_ name: String, _ parameters: [String: Any]) {
        #if canImport(FirebaseCore) && canImport(FirebaseAnalytics)
        var clean: [String: Any] = [:]
        for (key, value) in parameters {
            switch value {
            case let text as String: clean[key] = String(text.prefix(100))
            case let flag as Bool: clean[key] = flag ? 1 : 0
            case let number as Int: clean[key] = number
            case let number as Double: clean[key] = number
            default: clean[key] = String(String(describing: value).prefix(100))
            }
        }
        Analytics.logEvent(name, parameters: clean.isEmpty ? nil : clean)
        #endif
    }

    // 1분마다 지금 상태를 보고 그 1분을 상태별로 나눠 담는다.
    private func sample() {
        let now = ProcessInfo.processInfo.systemUptime
        // 타이머가 늦게 오거나 잠에서 깬 직후에는 1분 반까지만 센다.
        let elapsed = max(0, min(now - lastSample, Self.sampleEvery * 1.5))
        lastSample = now
        guard running, enabled, elapsed > 0 else { return }
        uptime.seconds += elapsed
        if PetStore.idleSeconds < 180 { uptime.userActive += elapsed }
        if let store, let pet = store.current {
            if store.isVisible { uptime.visible += elapsed }
            if pet.stage == .egg { uptime.egg += elapsed }
            switch store.mood {
            case .asleep, .sleepy: uptime.asleep += elapsed
            case .rainy, .snowy, .cold: uptime.weather += elapsed
            case .warm: uptime.warm += elapsed
            default: break
            }
            if store.work != nil { uptime.working += elapsed }
            if store.meal != nil { uptime.eating += elapsed }
            if pet.stage != .egg, store.fullnessPercent <= PetStore.needPercent { uptime.hungry += elapsed }
            if pet.stage != .egg, store.hydrationPercent <= PetStore.needPercent { uptime.thirsty += elapsed }
        }
        if let data = try? JSONEncoder().encode(uptime) { UserDefaults.standard.set(data, forKey: Self.uptimeKey) }
        if uptime.seconds >= Self.uptimeChunk { sendUptime() }
        refreshProperties(logChanges: true)
    }

    // 모은 켜 둔 시간을 보낸다. GA4에서 seconds를 맞춤 측정항목으로 등록하면 사람별, 날짜별 합계를 볼 수 있다.
    private func sendUptime() {
        guard uptime.seconds >= 1 else { return }
        let seconds = { (value: Double) in Int(value.rounded()) }
        log("app_uptime", [
            "seconds": seconds(uptime.seconds),
            "visible_seconds": seconds(uptime.visible),
            "active_seconds": seconds(uptime.userActive),
            "asleep_seconds": seconds(uptime.asleep),
            "working_seconds": seconds(uptime.working),
            "eating_seconds": seconds(uptime.eating),
            "weather_seconds": seconds(uptime.weather),
            "warm_seconds": seconds(uptime.warm),
            "hungry_seconds": seconds(uptime.hungry),
            "thirsty_seconds": seconds(uptime.thirsty),
            "egg_seconds": seconds(uptime.egg),
        ])
        uptime = Uptime()
        UserDefaults.standard.removeObject(forKey: Self.uptimeKey)
    }

    // 사용자 속성(25개까지). 펫 단계, 종족, 설정 상태로 사용자를 나눠 볼 수 있다.
    // 설정 값이 바뀌면 setting_changed도 남긴다. 단계와 수는 따로 이벤트가 있으므로 속성만 바꾼다.
    private static let settingKeys: Set<String> = [
        "weather_on", "work_along", "reduced_motion", "hide_in_shares", "cloud_sync",
        "care_reminders", "snack_hours", "water_hours", "pet_size", "launch_at_login", "app_language", "pet_visible",
    ]

    // 장소 기억하기를 지우며 없앤 속성(EOLLA-185, 2026-11-27).
    private static let removedProperties = ["places_on"]

    private func currentProperties() -> [String: String] {
        var values: [String: String] = [
            "build_channel": channel,
            "app_language": AppLanguage.chosen.rawValue,
            "launch_at_login": LaunchAtLogin.shared.isOn ? "on" : "off",
            "paid_breeds": "\(BreedShop.shared.owned.count)",
            "system_reduce_motion": PetStore.systemReducesMotion ? "on" : "off",
        ]
        guard let store else { return values }
        let preferences = store.habitat.preferences
        let flag = { (on: Bool) in on ? "on" : "off" }
        values["weather_on"] = flag(preferences.weather != false)
        values["work_along"] = flag(preferences.workAlong != false)
        values["reduced_motion"] = flag(preferences.reducedMotion)
        values["hide_in_shares"] = flag(preferences.hideInShares == true)
        values["cloud_sync"] = flag(preferences.cloudSync == true)
        values["care_reminders"] = flag(preferences.careReminders != false)
        values["snack_hours"] = "\(store.snackReminderHours)"
        values["water_hours"] = "\(store.waterReminderHours)"
        // 슬라이더 값은 10% 단위로 묶는다.
        values["pet_size"] = "\(Int((preferences.size * 10).rounded()) * 10)"
        values["pet_visible"] = flag(preferences.visible)
        values["pet_stage"] = store.current?.stage.rawValue ?? "none"
        values["pet_family"] = store.current.map { $0.family ?? PetContent.defaultFamily } ?? "none"
        values["pet_species"] = store.current?.species ?? "none"
        values["pets_grown"] = "\(store.grownPets.count + (store.current?.isGrown == true ? 1 : 0))"
        values["pets_raising"] = "\(store.raisingCount)"
        values["door_egg_waiting"] = flag(store.doorEgg != nil)
        if let adopted = store.current?.adoptedAt {
            values["days_with_pet"] = "\(max(0, Calendar.current.dateComponents([.day], from: adopted, to: Date()).day ?? 0))"
        }
        return values
    }

    private func refreshProperties(logChanges: Bool) {
        guard running, enabled else { return }
        let next = currentProperties()
        #if canImport(FirebaseCore) && canImport(FirebaseAnalytics)
        // 지운 기능의 속성. Firebase는 한 번 정한 속성을 이 Mac에 남겨 뒤의 이벤트에 계속 붙이므로 실행마다 처음 한 번 비운다.
        if properties.isEmpty { for key in Self.removedProperties { Analytics.setUserProperty(nil, forName: key) } }
        #endif
        for (key, value) in next where properties[key] != value {
            if logChanges, properties[key] != nil, Self.settingKeys.contains(key) {
                log("setting_changed", ["setting": key, "setting_value": value])
            }
            #if canImport(FirebaseCore) && canImport(FirebaseAnalytics)
            Analytics.setUserProperty(value, forName: key)
            #endif
        }
        if next["pet_stage"] != properties["pet_stage"] || next["pet_family"] != properties["pet_family"] {
            #if canImport(FirebaseCore) && canImport(FirebaseAnalytics)
            // 모든 이벤트에 지금 펫 단계와 종족이 같이 붙는다.
            Analytics.setDefaultEventParameters(["pet_stage": next["pet_stage"] ?? "none", "pet_family": next["pet_family"] ?? "none"])
            #endif
        }
        properties = next
    }
}
