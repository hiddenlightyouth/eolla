import SwiftUI

// 작은 도트 그림 열 개가 차고 비는 돌봄 게이지(사용자 결정, 2026-12-27).
// 그림 하나가 10%, 반쪽이 5%다. 가득 찬 상태에서 시간이 지나면 오른쪽부터 비고, 간식이나 물을 주면 다시 찬다.
// 포만감은 간식 버튼의 기호와 같은 당근, 수분은 물방울이라 색을 몰라도 모양으로 구별된다. 이름과 퍼센트는 커서를 올리면 뜨고 VoiceOver가 읽는다.
struct PetNeedGauge: View {
    let title: String
    let icon: PetPixel
    let percent: Int
    var calm = false
    // 다른 화면이나 튜토리얼이 덮고 있으면 들썩이지 않는다.
    var covered = false
    @Environment(\.petGround) private var ground
    @Environment(\.petGlassVisible) private var visible
    // 지금 채워 보이는 반쪽의 수. 먹으면 하나씩 차오른다.
    @State private var shown: Int?

    // 점 하나의 크기(pt)와 그림 하나의 자리. 버튼과 같은 그림을 두 배로 키운 것이고, 열 개가 밑의 버튼과 폭이 같다(320pt).
    private static let dot = 2
    private static let seat: CGFloat = 32

    // 조금이라도 남았으면 반쪽은 보인다. 다 비어 보이는 것은 0%일 때뿐이다.
    private var halves: Int { (min(100, max(0, percent)) + 4) / 5 }
    private var low: Bool { percent <= PetStore.needPercent }

    var body: some View {
        // 배고프거나 목마르면 몇 초에 한 번 그림이 차례로 들썩인다.
        TimelineView(.animation(minimumInterval: 0.1, paused: !low || calm || covered || !visible)) { timeline in
            let beat = low && !calm && !covered ? Int(timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.2) * 10) : -1
            HStack(spacing: 0) {
                ForEach(0..<10, id: \.self) { index in
                    piece(min(2, max(0, (shown ?? halves) - index * 2))).offset(y: beat == index ? -CGFloat(Self.dot) : 0)
                }
            }
        }
        .task(id: halves) {
            guard var now = shown, !calm else { shown = halves; return }
            while now != halves, !Task.isCancelled {
                now += now < halves ? 1 : -1
                shown = now
                try? await Task.sleep(for: .milliseconds(45))
            }
        }
        .help(Text(verbatim: "\(title) \(percent)%"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title)).accessibilityValue(Text(verbatim: "\(percent)%"))
    }

    private func piece(_ level: Int) -> some View {
        // 외곽선은 글자의 외곽선(HabitatStyle.outline)과 같은 색이고, 짙은 판 위에서는 밝다.
        icon.image(Self.dot, ink: ground == .plate ? 0xC9D1D6 : 0x33241B, level: level).frame(width: Self.seat)
            // 그림은 서서히 섞이지 않고 바로 바뀐다.
            .contentTransition(.identity)
            // 차거나 비는 그림이 한 번 톡 튄다.
            .phaseAnimator(calm ? [false] : [false, true], trigger: level) { view, up in
                view.scaleEffect(up ? 1.2 : 1, anchor: .bottom)
            } animation: { up in up ? .easeOut(duration: 0.07) : .spring(duration: 0.28, bounce: 0.5) }
    }
}

#Preview("게이지") {
    VStack(alignment: .leading, spacing: 8) {
        PetNeedGauge(title: "포만감", icon: .carrot, percent: 63)
        PetNeedGauge(title: "수분", icon: .drop, percent: 15)
    }
    .padding(20).background(Color(red: 0.5, green: 0.75, blue: 0.4)).environment(\.petGround, .village)
}
