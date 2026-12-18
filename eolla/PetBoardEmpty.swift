import SwiftUI

// 공지사항과 이벤트 화면에 글이 없을 때 창 가운데에 두는 표시(EOLLA-341).
// 선으로만 그린 문서 아이콘(가운데 X) 하나와 그 아래 작은 글 한 줄이다. 받지 못한 이유가 있으면 그 아래에 한 줄 더 적는다.
// 아이콘은 꾸밈이라 VoiceOver는 글만 읽는다.
struct PetBoardEmpty: View {
    let text: LocalizedStringKey
    var message: String?

    var body: some View {
        VStack(spacing: 14) {
            PetEmptyDocument()
                .stroke(HabitatStyle.muted, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                .frame(width: 40, height: 50)
                .accessibilityHidden(true)
            Text(text).petFont(13).foregroundStyle(HabitatStyle.muted)
            if let message {
                Text(verbatim: message).petFont(12, .semibold).foregroundStyle(HabitatStyle.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// 오른쪽 위 모서리가 접힌 종이와 가운데 X. 채우지 않고 선으로만 그린다.
struct PetEmptyDocument: Shape {
    func path(in rect: CGRect) -> Path {
        let fold = rect.width * 0.3
        let radius = rect.width * 0.1
        var path = Path()
        // 종이 테두리: 왼쪽 위에서 시계 방향, 오른쪽 위는 접힌 모서리.
        path.move(to: CGPoint(x: rect.minX + radius, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - fold, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + fold))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radius))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - radius, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + radius, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - radius), control: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addQuadCurve(to: CGPoint(x: rect.minX + radius, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        path.closeSubpath()
        // 접힌 귀퉁이.
        path.move(to: CGPoint(x: rect.maxX - fold, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - fold, y: rect.minY + fold))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + fold))
        // 가운데 X. 접힌 귀퉁이 아래 남은 자리의 가운데에 둔다.
        let side = rect.width * 0.32
        let center = CGPoint(x: rect.midX, y: rect.minY + fold + (rect.height - fold) / 2)
        path.move(to: CGPoint(x: center.x - side / 2, y: center.y - side / 2))
        path.addLine(to: CGPoint(x: center.x + side / 2, y: center.y + side / 2))
        path.move(to: CGPoint(x: center.x + side / 2, y: center.y - side / 2))
        path.addLine(to: CGPoint(x: center.x - side / 2, y: center.y + side / 2))
        return path
    }
}

#Preview("빈 게시판") {
    VStack(spacing: 60) {
        PetBoardEmpty(text: "공지사항이 없어요")
        PetBoardEmpty(text: "이벤트가 없어요", message: "인터넷에 연결되어 있지 않아요")
    }
    .padding(40).frame(width: 480, height: 480).background(HabitatStyle.paper).foregroundStyle(HabitatStyle.ink)
}
