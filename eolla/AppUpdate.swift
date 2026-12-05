import AppKit
import Combine

// App Store에 이 앱의 새 버전이 올라왔는지 확인한다(사용자 요청, 2026-11-17).
// App Store판은 스스로 업데이트하지 않고, 새 버전이 있으면 관리 창 위쪽, 메뉴 막대, 설정에 알린 뒤 App Store를 열어 준다.
// 확인은 Apple의 공개 조회 API(iTunes Search lookup)에 번들 ID만 보낸다. 사용자 정보는 보내지 않는다.
// 켤 때 한 번, 그 뒤 1시간마다 확인한다. 잠자기에서 깨어날 때와 앱을 앞으로 가져올 때(관리 창 열기 등)도 확인하되,
// 마지막으로 확인한 지 15분이 안 지났으면 건너뛴다. 전에는 6시간마다만 봐서 켜 둔 앱이 새 버전을 늦게 알았다(FB-28, EOLLA-289).
// 반복 타이머는 Mac이 잠자는 동안 시간이 흐르지 않아 깨어날 때 따로 확인한다.
// 관리 창을 열지 않는 사람도 알 수 있게 알림을 허용한 사람에게 시스템 알림을 보낸다(EOLLA-234).
// 같은 버전은 7일에 한 번만 다시 알리고, 더 새 버전이 나오면 바로 알린다. 로그인할 때 저절로 켜지는 앱이라 켤 때마다 알리면 매일 아침 보게 된다.
// 따로 떠 있는 창이나 관리 창 안의 안내 시트도 만들어 봤지만 뺐다. 위쪽 "업데이트 준비됨" 버튼 테두리가 반짝여 눈에 잘 띄기 때문이다(사용자 결정, 2026-12-01).
@MainActor
final class AppUpdate: ObservableObject {
    static let shared = AppUpdate()

    // App Store의 새 버전 번호. 지금 버전이 최신이거나 아직 확인하지 못했으면 nil이다.
    @Published private(set) var available: String?
    private var storeURL: URL?
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var checking = false
    // 마지막으로 App Store 응답을 받은 때. 깨어날 때와 앞으로 가져올 때 너무 자주 묻지 않게 한다.
    private var lastChecked: Date?
    private static let checkInterval: TimeInterval = 3600
    private static let triggerGap: TimeInterval = 15 * 60
    // 설정의 "업데이트 알림". 끄면 시스템 알림을 보내지 않고 관리 창 위쪽, 메뉴 막대, 설정의 표시만 남는다. 이 Mac에만 저장한다.
    @Published var alertsEnabled = UserDefaults.standard.object(forKey: AppUpdate.alertsKey) as? Bool ?? true {
        didSet { UserDefaults.standard.set(alertsEnabled, forKey: Self.alertsKey) }
    }
    private static let alertsKey = "update.alerts"
    private static let alertedVersionKey = "update.alertedVersion"
    private static let alertedAtKey = "update.alertedAt"
    private static let alertInterval: TimeInterval = 7 * 24 * 3600

    static let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"

    func start() {
        guard timer == nil else { return }
        Task { await check() }
        let timer = Timer(timeInterval: Self.checkInterval, repeats: true) { _ in
            Task { @MainActor in await AppUpdate.shared.check() }
        }
        timer.tolerance = 300
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        // 깨어난 직후에는 네트워크가 아직 붙지 않았을 수 있어 조금 기다린 뒤 확인한다.
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(20))
                await AppUpdate.shared.checkIfStale()
            }
        })
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in await AppUpdate.shared.checkIfStale() }
        })
    }

    // 마지막 확인에서 15분이 지났을 때만 확인한다.
    func checkIfStale() async {
        if let lastChecked, Date().timeIntervalSince(lastChecked) < Self.triggerGap { return }
        await check()
    }

    func check() async {
        guard !checking, let bundle = Bundle.main.bundleIdentifier else { return }
        checking = true
        defer { checking = false }
        // 지금 지역의 App Store를 먼저 보고, 그 지역에 없으면 기본(미국) App Store를 본다.
        let region = Locale.current.region?.identifier.lowercased()
        var found = await Self.lookup(bundle: bundle, country: region)
        if found == nil, region != nil { found = await Self.lookup(bundle: bundle, country: nil) }
        guard let found else { return }
        lastChecked = Date()
        // 이 Mac의 macOS에서 설치할 수 없는 버전이면 알리지 않는다.
        if let minimum = found.minimumOsVersion, Self.isNewer(minimum, than: Self.systemVersion) {
            available = nil
            return
        }
        if Self.isNewer(found.version, than: Self.current) {
            available = found.version
            storeURL = URL(string: "macappstore://apps.apple.com/app/id\(found.trackId)")
            await announce(found.version)
        } else {
            available = nil
        }
    }

    // 알릴 때면 시스템 알림을 보낸다. 보내지 못했으면(알림 거절 등) 기록하지 않아 다음 확인 때 다시 해 본다.
    private func announce(_ version: String) async {
        guard alertsEnabled, Self.due(version),
              await PetCareNotifications.shared.sendUpdate(version: version) else { return }
        UserDefaults.standard.set(version, forKey: Self.alertedVersionKey)
        UserDefaults.standard.set(Date(), forKey: Self.alertedAtKey)
        PetAnalytics.shared.log("update_notified", ["from": Self.current, "to": version])
    }

    // 이 버전을 알린 적이 없거나, 마지막으로 알린 지 7일이 지났으면 알릴 때다.
    private static func due(_ version: String) -> Bool {
        let defaults = UserDefaults.standard
        guard defaults.string(forKey: alertedVersionKey) == version,
              let at = defaults.object(forKey: alertedAtKey) as? Date else { return true }
        return Date().timeIntervalSince(at) >= alertInterval
    }

    // App Store 앱의 이 앱 페이지를 연다. 주소를 아직 모르면 업데이트 목록을 연다.
    // source는 누른 곳이다: home, menu_bar, settings, notification.
    func openStore(from source: String) {
        PetAnalytics.shared.log("update_opened", ["from": Self.current, "to": available ?? "", "source": source])
        guard let url = storeURL ?? URL(string: "macappstore://showUpdatesPage") else { return }
        NSWorkspace.shared.open(url)
    }

    private struct Lookup: Decodable {
        struct Item: Decodable {
            let version: String
            let trackId: Int
            let minimumOsVersion: String?
        }
        let results: [Item]
    }

    private static func lookup(bundle: String, country: String?) async -> Lookup.Item? {
        var components = URLComponents(string: "https://itunes.apple.com/lookup")
        var items = [URLQueryItem(name: "bundleId", value: bundle)]
        if let country { items.append(URLQueryItem(name: "country", value: country)) }
        components?.queryItems = items
        guard let url = components?.url else { return nil }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return (try? JSONDecoder().decode(Lookup.self, from: data))?.results.first
    }

    private static var systemVersion: String {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        return "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
    }

    // "1.10"이 "1.9"보다 새것이다. 자리마다 숫자로 견주고 모자란 자리는 0으로 본다.
    static func isNewer(_ version: String, than other: String) -> Bool {
        let a = version.split(separator: ".").map { Int($0) ?? 0 }
        let b = other.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(a.count, b.count) {
            let x = index < a.count ? a[index] : 0, y = index < b.count ? b[index] : 0
            if x != y { return x > y }
        }
        return false
    }
}
