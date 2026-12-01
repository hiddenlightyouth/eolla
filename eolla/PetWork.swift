import Foundation
import CoreGraphics

// 맥북 보기(피드백 차순위 2번). 사용자가 타이핑을 이어 가면 펫도 작은 맥북을 꺼내 같이 일한다.
// 모든 종족이 같이 쓴다. 장면은 부위 이름(몸, 머리, 팔, 눈꺼풀)만 쓰고, 팔이 없는 종족은 고개만 까딱인다.
enum PetWork: String, CaseIterable {
    // 따라 치기, 빨리 치기(분당 160타 넘게), 화면 보며 생각(20초 멈춤), 같이 기지개(25분 연속)
    case typing, fast, thinking, stretch
}

// 키보드를 누른 횟수만 센다. 어떤 키인지는 모르고, 권한도 필요 없다(CGEventSource의 누적 횟수).
// 1초마다 누적 횟수를 받아 3분치를 기억하고, 최근 몇 초 동안 몇 번 눌렀는지 돌려준다.
struct TypingMeter {
    private var samples: [(at: Double, count: UInt32)] = []
    private var lastKeyAt: Double?
    static let window: Double = 180

    static var keyCount: UInt32 { CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown) }
    // 마지막으로 키를 누른 뒤 지난 초. 누적 횟수가 늘어난 때로 잰다.
    // 시험용 앱에서 키 수는 넘었는데 맥북이 나오지 않았다. 원인 후보인 CGEventSource.secondsSinceLastEventType(.keyDown) 대신 이미 믿을 수 있는 누적 횟수 하나로 잰다.
    func quietSeconds(at now: Double) -> Double {
        lastKeyAt.map { now - $0 } ?? .infinity
    }

    // 모아 둔 기록을 버린다. 펫이 알이거나 숨어 있어 세지 않는 동안 부른다(EOLLA-249).
    mutating func reset() {
        samples.removeAll()
        lastKeyAt = nil
    }

    mutating func sample(_ count: UInt32, at now: Double) {
        if let previous = samples.last?.count, count != previous { lastKeyAt = now }
        samples.append((now, count))
        samples.removeAll { now - $0.at > Self.window + 1 }
    }

    // 최근 seconds초 동안 누른 횟수. 기록이 모자라면 있는 만큼만 센다.
    func keys(in seconds: Double) -> Int {
        guard let last = samples.last, let first = samples.first(where: { last.at - $0.at <= seconds }) else { return 0 }
        return Int(last.count &- first.count)
    }

    // 맥북 규칙(PetStore.updateWork). 숫자는 디버그 패널의 키 수를 보며 맞춘다.
    // 1. 꺼내기: 최근 3분 동안 키 90번(평균 분당 30타)
    // 2. 생각: 20초 멈춤
    // 3. 덮기: 3분 멈춤. 다시 꺼내기까지 1분 쉰다
    // 4. 빨리 치기: 최근 30초 동안 키 80번(분당 160타)
    // 5. 기지개: 25분 연속으로 일하면 5초 동안
    // 6. 잠깐 쉬기: 사용자가 계속 쳐도 5에서 8분마다 3에서 5초 동안 손을 멈추고 기지개나 화면 보며 갸웃을 한다.
    //    같은 동작을 끝없이 되풀이하면 화면 구석에서 기계처럼 보였다(2026-11-19 사용자 결정).
    static let startKeys = 90
    static let thinkAfter: Double = 20
    static let closeAfter: Double = 180
    static let restAfterClose: Double = 60
    static let fastKeys = 80
    static let stretchEvery: Double = 1500
    static let stretchFor: Double = 5
    static let breakEvery: ClosedRange<Double> = 300...480
    static let breakFor: ClosedRange<Double> = 3...5
}
