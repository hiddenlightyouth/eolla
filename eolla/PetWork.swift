import Foundation
import CoreGraphics
import IOKit.hid

// 키보드에 반응하기(EOLLA-355). 사용자가 켜면 펫이 자기 책상을 펴고, 키를 누를 때마다 같이 친다. 끌 때까지 책상을 둔다.
// 전에는 3분 동안 90타를 넘으면 맥북이 저절로 나오고 정해진 박자로 쳤다. 짧게 치고 오래 기다리는 사람에게는
// 나왔다 들어갔다 해서 어수선했고, 내 키와 박자가 달라 같이 치는 느낌이 약했다.
enum PetWork: String, CaseIterable {
    // 책상에 앉아 있음(치기와 멈춤은 장면이 키를 보고 정한다), 책상 앞에서 졺(3분 동안 입력 없음)
    case desk, dozing
}

// 키보드를 누른 횟수만 센다. 어떤 키인지는 읽지 않고, 저장하거나 보내지 않는다.
// 입력 모니터링을 허용했으면 누르는 순간을 받고(CGEventTap), 아니면 시스템의 누적 횟수(CGEventSource, 권한 없음)를 읽는다.
// 누적 횟수는 macOS 27.2.1에서 0.5초마다 묶여 올라 펫이 늦게 몰아 쳤다(2027-01-01 측정, 가운데 221ms, 최대 510ms. EOLLA-416).
// 책상이 나와 있는 동안에만 세고, 키보드에 반응하기가 꺼져 있으면 한 번도 읽지 않는다(App Store 심사 지침 2.5.14).
enum TypingCounter {
    private static var tap: CFMachPort?
    private static var source: CFRunLoopSource?
    private static var tapped: UInt32 = 0
    // 세는 길이 바뀌어도 횟수가 이어지게 누적 횟수에 더하는 값. 건너뛰면 펫이 치지 않은 키를 친다.
    private static var offset: UInt32 = 0
    private static var total: UInt32 { CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown) }

    static var keyCount: UInt32 { tap == nil ? total &+ offset : tapped }

    static var access: IOHIDAccessType { IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) }

    // 아직 답하지 않았고 이번 실행에서 묻지 않았으면 시스템 창을 띄운다. 물을 수 없으면 false.
    // macOS 27.3 시험판에서 창이 뜨지 않는다는 제보가 있어, 한 번 물은 뒤에는 설정의 버튼이 시스템 설정을 연다.
    private static var asked = false
    static var canAsk: Bool { access == kIOHIDAccessTypeUnknown && !asked }
    @discardableResult static func requestAccess() -> Bool {
        guard canAsk else { return false }
        asked = true
        _ = CGRequestListenEventAccess()
        return true
    }

    // 책상이 나와 있는지(on)에 맞춰 키를 받기 시작하고 멈춘다. PetStore.updateWork가 1초마다 불러 도중에 허용하거나 꺼도 따라간다.
    static func listen(_ on: Bool) {
        let allowed = on && access == kIOHIDAccessTypeGranted
        if let tap, !allowed || !CGEvent.tapIsEnabled(tap: tap) {
            offset = tapped &- total
            if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
            CFMachPortInvalidate(tap)
            (self.tap, source) = (nil, nil)
        }
        guard allowed, tap == nil else { return }
        // 보기만 한다(listenOnly). 키를 막거나 바꾸지 못하고, 키 번호는 꺼내지 않는다.
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
                                           eventsOfInterest: 1 << CGEventType.keyDown.rawValue, callback: { _, type, event, _ in
            if type == .keyDown { MainActor.assumeIsolated { TypingCounter.tapped &+= 1 } }
            return Unmanaged.passUnretained(event)
        }, userInfo: nil) else { return }
        tapped = total &+ offset
        tap = port
        source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }
}
