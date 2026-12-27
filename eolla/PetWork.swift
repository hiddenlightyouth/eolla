import Foundation
import CoreGraphics

// 키보드에 반응하기(EOLLA-355). 사용자가 켜면 펫이 자기 책상을 펴고, 키를 누를 때마다 같이 친다. 끌 때까지 책상을 둔다.
// 전에는 3분 동안 90타를 넘으면 맥북이 저절로 나오고 정해진 박자로 쳤다. 짧게 치고 오래 기다리는 사람에게는
// 나왔다 들어갔다 해서 어수선했고, 내 키와 박자가 달라 같이 치는 느낌이 약했다.
enum PetWork: String, CaseIterable {
    // 책상에 앉아 있음(치기와 멈춤은 장면이 키를 보고 정한다), 책상 앞에서 졺(3분 동안 입력 없음)
    case desk, dozing
}

// 키보드를 누른 횟수만 읽는다. 어떤 키인지는 모르고, 권한도 필요 없다(CGEventSource의 누적 횟수).
// 책상이 나와 있는 동안에만 장면이 프레임마다 읽는다. 키보드에 반응하기가 꺼져 있으면 한 번도 읽지 않는다(App Store 심사 지침 2.5.14).
enum TypingCounter {
    static var keyCount: UInt32 { CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown) }
}
