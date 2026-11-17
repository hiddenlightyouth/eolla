import Foundation
import MetricKit

// 오류 보고(사용자 결정, 2026-11-17). 설정의 "사용 통계 보내기"가 약속하는 "로그와 오류 전송"의 오류 쪽이다.
// 새 패키지 없이 Apple의 MetricKit이 모아 주는 진단(멈춤, 강제 종료, 오래 걸린 응답)을 받아 사용 통계(PetAnalytics)로 보낸다.
// 1. MetricKit은 문제가 난 다음 실행 때(대개 하루 안에) 진단을 한꺼번에 넘긴다. App Store와 TestFlight판에서만 온다.
// 2. 보내는 것은 종류, 신호, 예외 번호, 종료 이유 앞부분, 앱 빌드 번호뿐이다. 호출 기록(스택)은 보내지 않는다.
// 3. 사용 통계를 끄면 PetAnalytics.log가 거르므로 아무것도 나가지 않는다.
final class PetDiagnostics: NSObject, MXMetricManagerSubscriber {
    static let shared = PetDiagnostics()
    private var started = false

    // PetAnalytics.start에서 한 번 부른다.
    func start() {
        guard !started else { return }
        started = true
        MXMetricManager.shared.add(self)
    }

    // MetricKit이 아무 스레드에서나 부른다. 값만 꺼내 메인 스레드에서 보낸다.
    nonisolated func didReceive(_ payloads: [MXDiagnosticPayload]) {
        var events: [Event] = []
        for payload in payloads {
            for crash in payload.crashDiagnostics ?? [] {
                var event = Event(name: "app_crash", build: crash.metaData.applicationBuildVersion)
                event.numbers["exception_type"] = crash.exceptionType?.intValue
                event.numbers["exception_code"] = crash.exceptionCode?.intValue
                event.numbers["signal"] = crash.signal?.intValue
                event.text["termination_reason"] = crash.terminationReason
                events.append(event)
            }
            for hang in payload.hangDiagnostics ?? [] {
                var event = Event(name: "app_hang", build: hang.metaData.applicationBuildVersion)
                event.numbers["hang_ms"] = Int(hang.hangDuration.converted(to: .milliseconds).value)
                events.append(event)
            }
            for cpu in payload.cpuExceptionDiagnostics ?? [] {
                var event = Event(name: "app_cpu_exception", build: cpu.metaData.applicationBuildVersion)
                event.numbers["cpu_seconds"] = Int(cpu.totalCPUTime.converted(to: .seconds).value)
                events.append(event)
            }
        }
        guard !events.isEmpty else { return }
        // 넘기기 전에 let으로 고정해 다른 스레드와 같이 쓰지 않게 한다(Swift 6 대비).
        let ready = events
        Task { @MainActor in
            for event in ready { PetAnalytics.shared.log(event.name, event.parameters) }
        }
    }

    // MetricKit 스레드에서 만들므로 메인 액터에 묶지 않는다.
    nonisolated struct Event: Sendable {
        let name: String
        var text: [String: String] = [:]
        var numbers: [String: Int] = [:]

        init(name: String, build: String) {
            self.name = name
            text["build"] = build
        }

        var parameters: [String: Any] {
            var values: [String: Any] = [:]
            for (key, value) in text { values[key] = value }
            for (key, value) in numbers { values[key] = value }
            return values
        }
    }
}
