import Foundation
import CoreLocation
import WeatherKit

// 바깥 날씨 중 펫이 반응하는 것. 맑음과 흐림은 반응하지 않는다(nil). docs/feature-weather.md
enum PetWeather: String, CaseIterable {
    case rain, snow, cold, hot

    // 비와 눈이 기온보다 먼저다. 추움은 5도 이하, 더움은 30도 이상.
    static func classify(condition: String, celsius: Double) -> PetWeather? {
        let name = condition.lowercased()
        if ["snow", "flurr", "blizzard", "sleet", "wintry", "hail"].contains(where: name.contains) { return .snow }
        if ["rain", "drizzle", "thunder", "storm", "shower", "hurricane"].contains(where: name.contains) { return .rain }
        if celsius <= 5 { return .cold }
        if celsius >= 30 { return .hot }
        return nil
    }
}

// 위치 권한과 받기 상태. 날씨와 익숙한 곳이 같이 쓰고, 설정 화면에 그대로 보여 준다.
enum LocationAccess: Equatable {
    case off, asking, denied, ready, failed
}

// 대략적인 위치(약 3km)로 30분마다 현재 날씨를 받는다. 위치는 저장하지 않는다.
// 받기에 실패하면 마지막 날씨를 2시간까지만 쓰고 그 뒤에는 반응을 끈다.
// WeatherKit은 Apple Developer 계정의 App ID에 WeatherKit을 켜고 서명한 빌드에서만 동작한다. 그 전에는 failed로 남는다.
@MainActor
final class WeatherWatcher: NSObject, CLLocationManagerDelegate {
    static let interval: TimeInterval = 1800
    static let staleAfter: TimeInterval = 7200

    private let manager = CLLocationManager()
    private var timer: Timer?
    private var fetchTask: Task<Void, Never>?
    private var lastSuccess: Date?
    // 화면이 잠겼거나 꺼졌거나 시스템이 잠든 동안(PetStore.updateOutsideRest). 이때 온 차례는 미뤘다가 풀리면 바로 받는다.
    private var missed = false
    var resting = false {
        didSet {
            guard !resting, oldValue, missed else { return }
            missed = false
            refresh()
        }
    }
    private let report: (PetWeather?, LocationAccess) -> Void

    init(report: @escaping (PetWeather?, LocationAccess) -> Void) {
        self.report = report
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyReduced
    }

    // 설정의 "다시 시도"와 위치 안내의 "계속". start는 타이머가 있으면 그냥 지나가므로 따로 둔다.
    func retry() {
        switch manager.authorizationStatus {
        case .notDetermined:
            report(nil, .asking)
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            report(nil, .denied)
        default:
            refresh()
        }
    }

    func start() {
        guard timer == nil else { return }
        switch manager.authorizationStatus {
        case .notDetermined:
            report(nil, .asking)
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            report(nil, .denied)
        default:
            refresh()
        }
        guard timer == nil else { return }
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.resting { self.missed = true } else { self.refresh() }
            }
        }
        timer.tolerance = 60
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        missed = false
        fetchTask?.cancel()
        fetchTask = nil
        manager.stopUpdatingLocation()
        report(nil, .off)
    }

    private func refresh() {
        let status = manager.authorizationStatus
        guard status == .authorized || status == .authorizedAlways else { return }
        manager.requestLocation()
    }

    private var canFetch: Bool {
        let status = manager.authorizationStatus
        return timer != nil && (status == .authorized || status == .authorizedAlways)
    }

    private func beginFetch(_ location: CLLocation) {
        guard canFetch, fetchTask == nil else { return }
        fetchTask = Task { [weak self] in await self?.fetch(location) }
    }

    private func fetch(_ location: CLLocation) async {
        defer { if !Task.isCancelled { fetchTask = nil } }
        guard !Task.isCancelled, canFetch else { return }
        do {
            let current = try await WeatherService.shared.weather(for: location, including: .current)
            guard !Task.isCancelled, canFetch else { return }
            lastSuccess = Date()
            let celsius = current.temperature.converted(to: .celsius).value
            report(PetWeather.classify(condition: current.condition.rawValue, celsius: celsius), .ready)
        } catch {
            guard !Task.isCancelled, canFetch else { return }
            PetAnalytics.shared.error("weather_fetch", error)
            failed()
        }
    }

    private func failed() {
        guard canFetch else { return }
        let stale = lastSuccess.map { Date().timeIntervalSince($0) > Self.staleAfter } ?? true
        if stale { report(nil, .failed) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor [weak self] in self?.beginFetch(location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        let code = (error as NSError).code
        Task { @MainActor [weak self] in
            PetAnalytics.shared.error("location", NSError(domain: kCLErrorDomain, code: code))
            self?.failed()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard let self, self.timer != nil else { return }
            switch status {
            case .denied, .restricted:
                self.fetchTask?.cancel()
                self.fetchTask = nil
                self.report(nil, .denied)
            case .authorized, .authorizedAlways: self.refresh()
            default: break
            }
        }
    }
}
