import Foundation

struct PetNeedState: Codable, Equatable {
    var elapsed: TimeInterval = 0
    var lastCareAt: Date = .distantPast
    var remindedAt: TimeInterval = 0

    func percent(interval: TimeInterval) -> Int {
        guard elapsed.isFinite, interval > 0 else { return 0 }
        return Int(min(100, max(0, elapsed / interval * 100)))
    }

    func isDue(interval: TimeInterval) -> Bool {
        elapsed.isFinite && elapsed >= interval && elapsed - remindedAt >= interval
    }

    mutating func advance(_ seconds: TimeInterval) {
        guard seconds.isFinite, seconds > 0 else { return }
        elapsed = max(0, elapsed.isFinite ? elapsed : 0) + seconds
    }

    // 한 번 돌보면 게이지가 fraction만큼만 찬다(간격 interval의 그 비율만큼 경과 시간을 되돌린다).
    // 오래 굶어 간격을 넘긴 시간은 먼저 버린다. 그래야 0%에서도 한 번 주면 바로 fraction만큼 찬다.
    mutating func satisfy(_ fraction: Double = 1, interval: TimeInterval = 1, at date: Date = Date()) {
        let spent = min(max(0, elapsed.isFinite ? elapsed : 0), interval)
        elapsed = max(0, spent - fraction * interval)
        remindedAt = 0
        lastCareAt = date
    }

    func merged(with other: Self) -> Self {
        if lastCareAt != other.lastCareAt { return lastCareAt > other.lastCareAt ? self : other }
        var result = self
        result.elapsed = max(elapsed, other.elapsed)
        result.remindedAt = max(remindedAt, other.remindedAt)
        return result
    }
}

struct PetCareState: Codable, Equatable {
    var hunger = PetNeedState()
    var thirst = PetNeedState()

    mutating func advance(_ seconds: TimeInterval) {
        hunger.advance(seconds)
        thirst.advance(seconds)
    }

    func merged(with other: Self) -> Self {
        Self(hunger: hunger.merged(with: other.hunger), thirst: thirst.merged(with: other.thirst))
    }
}
