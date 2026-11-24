import Foundation
import CoreLocation
import Combine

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
        // 0 바로 아래 좌표가 "-0.00"이 되면 둘레 칸을 찾을 때의 "0.00"과 달라진다. 더하기 0으로 -0을 없앤다.
        String(format: "%.2f,%.2f", (latitude / step).rounded() * step + 0, (longitude / step).rounded() * step + 0)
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

    // 칸 이름의 가운데 좌표. 설정의 "저장된 위치"에서 이름을 찾을 때 쓴다.
    static func location(_ cell: String) -> CLLocation? {
        let parts = cell.split(separator: ",").compactMap { Double($0) }
        guard parts.count == 2 else { return nil }
        return CLLocation(latitude: parts[0], longitude: parts[1])
    }

    // 머문 시간을 가장 큰 단위 둘까지 적는다("3시간 20분", "2 days, 4 hours"). 1분 미만은 따로 적는다.
    static func stayLabel(_ seconds: Double) -> String {
        guard seconds >= 60 else { return String(localized: "1분 미만") }
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = seconds >= 86400 ? [.day, .hour] : [.hour, .minute]
        formatter.unitsStyle = .full
        formatter.maximumUnitCount = 2
        var calendar = Calendar.current
        calendar.locale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "ko")
        formatter.calendar = calendar
        return formatter.string(from: seconds) ?? ""
    }

    mutating func add(_ elapsed: Double, at cell: String) {
        seconds[cell, default: 0] += elapsed
        // 칸이 너무 많아지면 가장 짧게 머문 곳부터 잊는다.
        if seconds.count > Self.limit, let least = seconds.min(by: { $0.value < $1.value })?.key { seconds[least] = nil }
    }
}

// 설정의 "저장된 위치" 목록 한 줄. id는 칸 이름이다.
struct SavedPlace: Identifiable, Equatable {
    let id: String
    let seconds: Double
    let here: Bool
    let familiar: Bool
}

// 저장된 위치의 동네 이름(설정의 "저장된 위치 확인하기", 사용자 요청 2026-11-17).
// 칸의 가운데 좌표(약 3km로 뭉갠 값)로 Apple의 주소 찾기에 묻는다. 목록을 열었을 때만 묻고, 이름은 앱이 켜져 있는 동안만 기억하며 저장하지 않는다.
// 한 번에 하나씩 차례로 묻는다(Apple은 잦은 요청을 막는다). 실패하면 멈추고 다음에 목록을 열 때 다시 묻는다.
@MainActor
final class PlaceNames: ObservableObject {
    static let shared = PlaceNames()
    @Published private(set) var names: [String: String] = [:]
    // 이름이 없는 곳(바다 위 등). 다시 묻지 않는다.
    @Published private(set) var nameless: Set<String> = []
    @Published private(set) var looking = false
    private let geocoder = CLGeocoder()
    private var task: Task<Void, Never>?

    func lookUp(_ cells: [String]) {
        guard task == nil else { return }
        let todo = cells.filter { names[$0] == nil && !nameless.contains($0) }
        guard !todo.isEmpty else { return }
        looking = true
        task = Task { [weak self] in
            for cell in todo {
                guard let self, !Task.isCancelled else { break }
                guard let location = PlaceBook.location(cell) else { self.nameless.insert(cell); continue }
                guard let name = await self.name(of: location) else { break }
                if name.isEmpty { self.nameless.insert(cell) } else { self.names[cell] = name }
            }
            self?.looking = false
            self?.task = nil
        }
    }

    func cancel() {
        task?.cancel()
        geocoder.cancelGeocode()
        task = nil
        looking = false
    }

    // 동네 이름. 찾았지만 이름이 없으면 빈 문자열, 요청이 실패하면 nil이다.
    private func name(of location: CLLocation) async -> String? {
        let locale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "ko")
        // 한국어, 일본어, 중국어는 주소처럼 큰 지역부터 띄어서 적고(東京都 千代田区), 그 밖의 언어는 작은 지역부터 쉼표로 적는다.
        let bigFirst = [.ko, .ja, .zhHans].contains(AppLanguage.running)
        return await withCheckedContinuation { continuation in
            geocoder.reverseGeocodeLocation(location, preferredLocale: locale) { placemarks, error in
                guard error == nil || (error as? CLError)?.code == .geocodeFoundNoResult else { continuation.resume(returning: nil); return }
                guard let mark = placemarks?.first else { continuation.resume(returning: ""); return }
                // 큰 지역부터 작은 지역 순서로, 같은 이름은 한 번만 적는다(서울특별시 중구, Cupertino, California).
                var parts: [String] = []
                for part in [mark.administrativeArea, mark.locality, mark.subLocality] {
                    if let part, !part.isEmpty, !parts.contains(part) { parts.append(part) }
                }
                if parts.isEmpty, let country = mark.country { parts.append(country) }
                continuation.resume(returning: (bigFirst ? parts : parts.reversed()).joined(separator: bigFirst ? " " : ", "))
            }
        }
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
        // 10분 넘게 입력이 없으면(자리를 비웠거나 화면이 잠김) 건너뛴다. 자리를 비운 동안 같은 자리를 계속 물을 필요가 없다.
        guard PetStore.idleSeconds < 600 else { return }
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
