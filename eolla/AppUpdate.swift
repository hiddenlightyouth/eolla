import AppKit
import Combine

// App Store에 이 앱의 새 버전이 올라왔는지 확인한다(사용자 요청, 2026-11-17).
// App Store판은 스스로 업데이트하지 않고, 새 버전이 있으면 관리 창 위쪽, 메뉴 막대, 설정에 알린 뒤 App Store를 열어 준다.
// 확인은 Apple의 공개 조회 API(iTunes Search lookup)에 번들 ID만 보낸다. 사용자 정보는 보내지 않는다.
// 켤 때 한 번, 그 뒤 6시간마다 확인한다. 하루 종일 켜 두는 앱이라 이 박자면 충분하다.
@MainActor
final class AppUpdate: ObservableObject {
    static let shared = AppUpdate()

    // App Store의 새 버전 번호. 지금 버전이 최신이거나 아직 확인하지 못했으면 nil이다.
    @Published private(set) var available: String?
    private var storeURL: URL?
    private var timer: Timer?
    private var checking = false

    static let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"

    func start() {
        guard timer == nil else { return }
        Task { await check() }
        let timer = Timer(timeInterval: 6 * 3600, repeats: true) { _ in
            Task { @MainActor in await AppUpdate.shared.check() }
        }
        timer.tolerance = 600
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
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
        // 이 Mac의 macOS에서 설치할 수 없는 버전이면 알리지 않는다.
        if let minimum = found.minimumOsVersion, Self.isNewer(minimum, than: Self.systemVersion) {
            available = nil
            return
        }
        if Self.isNewer(found.version, than: Self.current) {
            available = found.version
            storeURL = URL(string: "macappstore://apps.apple.com/app/id\(found.trackId)")
        } else {
            available = nil
        }
    }

    // App Store 앱의 이 앱 페이지를 연다. 주소를 아직 모르면 업데이트 목록을 연다.
    func openStore() {
        PetAnalytics.shared.log("update_opened", ["from": Self.current, "to": available ?? ""])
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
