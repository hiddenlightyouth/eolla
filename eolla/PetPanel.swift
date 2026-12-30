import SwiftUI

// 마을 위에 뜨는 판(docs/feature-village.md). 내 펫, 아이템, 도감, 이벤트, 상점, 설정, 공지사항, 피드백이 이 안에 열린다.
// 전에는 창 전체를 검게 덮었다. 마을이 통째로 사라져 어색하다는 의견으로 둘레에 마을이 보이게 바꿨다(사용자 요청, 2026-12-30).
// 왼쪽 위의 X나 Esc로 닫고, 판 바깥을 눌러도 닫힌다. 마을은 뒤에서 계속 살아 있고 그동안 키와 마우스만 받지 않는다(VillageView.behind).
struct PetPanel<Content: View>: View {
    // 가장 큰 크기. 창이 작으면 둘레에 마을이 보일 만큼 남기고 줄인다.
    let limit: CGSize
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        content
            .frame(maxWidth: limit.width, maxHeight: limit.height)
            .clipShape(shape)
            .overlay { shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.18), .white.opacity(0.07)], startPoint: .top, endPoint: .bottom), lineWidth: 1).allowsHitTesting(false) }
            // 그림자는 판의 모양에만 준다. 내용에 주면 내용이 바뀔 때마다 다시 그린다.
            .background { shape.fill(LinearGradient(colors: [Self.top, HabitatStyle.paper], startPoint: .top, endPoint: .bottom)).shadow(color: .black.opacity(0.34), radius: 28, y: 10) }
            // 위는 제목 막대 아래부터 센다. 창의 끝에서 네 쪽 모두 44쯤 떨어진다.
            .padding(.horizontal, 44).padding(.top, 12).padding(.bottom, 44)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
    }

    // 판의 위쪽 색. 옅은 글자(HabitatStyle.muted)와 6.6:1이다.
    private static var top: Color { Color(red: 0.115, green: 0.125, blue: 0.14) }
}

// 판 뒤의 마을을 가라앉히는 막. 판 바깥을 누르면 닫는다. 화면 읽기와 키보드에는 X와 Esc가 있으므로 이 막은 잡히지 않게 한다.
struct PetPanelShade: View {
    let close: () -> Void

    var body: some View {
        Button(action: close) { Color.black.opacity(0.42).ignoresSafeArea().contentShape(Rectangle()) }
            .buttonStyle(Still()).focusable(false)
            .accessibilityHidden(true)
    }

    // 누르고 있어도 밝기가 바뀌지 않는다.
    private struct Still: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View { configuration.label }
    }
}

extension PetHomePage {
    // 판의 가장 큰 크기. 글 위주의 화면은 좁고, 카드를 늘어놓는 화면은 넓다.
    var limit: CGSize {
        switch self {
        case .settings, .feedback: CGSize(width: 720, height: 780)
        case .notices: CGSize(width: 800, height: 780)
        case .items: CGSize(width: 1080, height: 780)
        case .collection, .shop, .pets, .events: CGSize(width: 1000, height: 820)
        }
    }
}

extension EnvironmentValues {
    // 마을 위에 판이 떠 있는지. 네 모서리를 비운다(villageCorner).
    @Entry var petCovered = false
}

#Preview("판") {
    ZStack {
        Color(red: 0.62, green: 0.82, blue: 0.42)
        PetPanelShade {}
        PetPanel(limit: PetHomePage.settings.limit) { PetSettingsView().environmentObject(PetStore(startTimer: false)) }
    }
    .foregroundStyle(HabitatStyle.ink).frame(width: 1280, height: 720).preferredColorScheme(.dark)
}
