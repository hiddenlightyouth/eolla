import Foundation
import IOKit.ps

// 배터리 읽기. 권한 없이 IOKit 전원 정보에서 내장 배터리만 본다. 데스크톱 Mac(배터리 없음)은 nil이다.
// PetStore가 5초마다 읽는다. 배터리가 낮으면(15% 이하, 전원 연결 안 됨) 펫이 졸고, 전원을 꽂는 순간 반긴다.
enum PetBattery {
    struct Reading: Equatable {
        let level: Int
        let onPower: Bool
    }

    static let low = 15

    static func read() -> Reading? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            let current = description[kIOPSCurrentCapacityKey] as? Int ?? 0
            let maximum = description[kIOPSMaxCapacityKey] as? Int ?? 100
            let onPower = description[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            return Reading(level: maximum > 0 ? current * 100 / maximum : current, onPower: onPower)
        }
        return nil
    }
}

extension PetBattery.Reading {
    var isLow: Bool { !onPower && level <= PetBattery.low }
}
