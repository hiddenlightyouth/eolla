import SwiftUI

// 관리 창 위쪽 "업데이트 준비됨" 버튼의 반짝이는 테두리. 옅은 금빛 테두리 위로 밝은 빛줄기가 2.4초에 한 바퀴 돈다.
// 하루 종일 열어 둘 수 있는 창이라 초당 30번만 그린다. 멈추면(움직임 줄이기, 다른 화면) 빛줄기 없이 금빛 테두리만 남는다.
struct UpdateShineBorder: View {
    var animated: Bool
    private static let period = 2.4

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animated)) { context in
            let turn = animated ? context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.period) / Self.period : 0
            ZStack {
                Capsule().strokeBorder(HabitatStyle.gold.opacity(animated ? 0.45 : 0.9), lineWidth: 1.6)
                if animated {
                    Capsule().strokeBorder(AngularGradient(stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .clear, location: 0.62),
                        .init(color: HabitatStyle.gold, location: 0.8),
                        .init(color: .white, location: 0.86),
                        .init(color: HabitatStyle.gold, location: 0.92),
                        .init(color: .clear, location: 1),
                    ], center: .center, angle: .degrees(turn * 360)), lineWidth: 1.6)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#Preview {
    Button {} label: { PetPillLabel(title: "업데이트 준비됨", symbol: "arrow.down.circle.fill") }
        .buttonStyle(PetPillStyle(shine: true))
        .padding(40).background(Color(red: 0.5, green: 0.75, blue: 0.9)).environment(\.petGround, .village)
}
