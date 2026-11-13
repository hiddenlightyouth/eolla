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

    mutating func satisfy(at date: Date = Date()) {
        elapsed = 0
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
