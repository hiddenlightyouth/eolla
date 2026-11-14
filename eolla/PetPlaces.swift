import Foundation
import CoreLocation

// 익숙한 곳과 낯선 곳(피드백 4번). 위치를 약 3km 칸으로 뭉개서, 칸마다 함께 머문 시간만 이 Mac에 저장한다.
// 정확한 좌표나 이동 기록은 남기지 않고 iCloud에도 올리지 않는다. docs/feature-places.md
struct PlaceBook: Codable {
    // 칸 이름("37.57,126.98")과 그 칸에서 앱을 켜 둔 초.
    var seconds: [String: Double] = [:]

    // 3시간 넘게 머문 칸은 익숙한 곳이다.
    static let familiarSeconds: Double = 10800
    static let limit = 50

    // 칸 한 변(위도, 경도 0.03도, 약 3km). 대략적인 위치는 수 km씩 흔들리므로 이보다 잘게 나누면 같은 곳이 다른 칸으로 잡힌다.
    static let step = 0.03

    static func cell(_ location: CLLocation) -> String {
        name(location.coordinate.latitude, location.coordinate.longitude)
    }

    private static func name(_ latitude: Double, _ longitude: Double) -> String {
        String(format: "%.2f,%.2f", (latitude / step).rounded() * step, (longitude / step).rounded() * step)
    }

    // 위치가 흔들려 옆 칸으로 잡혀도 낯설어하지 않도록 둘레 여덟 칸까지 본다.
    func isFamiliar(_ cell: String) -> Bool {
        let parts = cell.split(separator: ",").compactMap { Double($0) }
        guard parts.count == 2 else { return false }
        for dy in -1...1 {
            for dx in -1...1 where (seconds[Self.name(parts[0] + Double(dy) * Self.step, parts[1] + Double(dx) * Self.step)] ?? 0) >= Self.familiarSeconds {
                return true
            }
        }
        return false
    }
    // 익숙한 곳이 하나라도 있어야 낯선 곳을 가린다. 처음 쓰는 날은 어디든 낯가리지 않는다.
    var hasHome: Bool { seconds.values.contains { $0 >= Self.familiarSeconds } }

    mutating func add(_ elapsed: Double, at cell: String) {
        seconds[cell, default: 0] += elapsed
        // 칸이 너무 많아지면 가장 짧게 머문 곳부터 잊는다.
        if seconds.count > Self.limit, let least = seconds.min(by: { $0.value < $1.value })?.key { seconds[least] = nil }
    }
}

// 10분마다 대략적인 위치(약 3km 정확도)를 받아 지금 칸을 알린다. 위치 권한은 날씨와 같은 앱 권한을 쓴다.
@MainActor
final class PlaceWatcher: NSObject, CLLocationManagerDelegate {
    static let interval: TimeInterval = 600

    private let manager = CLLocationManager()
    private var timer: Timer?
    private let report: (String?, LocationAccess) -> Void

    init(report: @escaping (String?, LocationAccess) -> Void) {
        self.report = report
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyReduced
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
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer.tolerance = 30
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        manager.stopUpdatingLocation()
        report(nil, .off)
    }

    private func refresh() {
        let status = manager.authorizationStatus
        guard status == .authorized || status == .authorizedAlways else { return }
        manager.requestLocation()
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor [weak self] in
            guard let self, self.timer != nil else { return }
            let status = self.manager.authorizationStatus
            guard status == .authorized || status == .authorizedAlways else { return }
            self.report(PlaceBook.cell(location), .ready)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {}

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard let self, self.timer != nil else { return }
            switch status {
            case .denied, .restricted: self.report(nil, .denied)
            case .authorized, .authorizedAlways: self.refresh()
            default: break
            }
        }
    }
}
