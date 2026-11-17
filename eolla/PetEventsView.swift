import SwiftUI

// 이벤트 화면. 아직 이벤트 내용이 없어 크리스마스 분위기의 준비 중 안내만 보여 준다(사용자 요청, 2026-11-17).
// 붉은 밤에 눈이 내리고, 오른쪽에 Blender로 만든 트리 그림(ChristmasTree, scripts/render/christmas-tree.py)이 눈 언덕 위에 선다.
// 동작 줄이기(시스템 또는 앱 설정)가 켜져 있으면 눈이 멈춘 그림으로 보인다. 그림은 VoiceOver에서 숨기고 글만 읽는다.
struct PetEventsView: View {
    @EnvironmentObject private var store: PetStore
    var onClose: () -> Void = {}

    var body: some View {
        PetPage(title: "이벤트", width: 640, onClose: onClose) {
            ChristmasHero(moving: !store.reducedMotion)
        }
    }
}

private enum Christmas {
    static let night = [Color(red: 0.58, green: 0.07, blue: 0.10), Color(red: 0.30, green: 0.03, blue: 0.06)]
    static let warm = Color(red: 0.95, green: 0.30, blue: 0.25)
    static let deepRed = Color(red: 0.52, green: 0.05, blue: 0.08)
    static let snow = Color(red: 0.95, green: 0.96, blue: 0.97)
}

private struct ChristmasHero: View {
    let moving: Bool

    var body: some View {
        ZStack(alignment: .bottom) {
            // 트리 뒤를 조금 밝혀 붉은 배경에서 트리가 떠 보이게 한다.
            RadialGradient(colors: [Christmas.warm.opacity(0.35), .clear], center: UnitPoint(x: 0.74, y: 0.55), startRadius: 10, endRadius: 260)
                .accessibilityHidden(true)
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !moving)) { timeline in
                ChristmasSnowfall(time: moving ? timeline.date.timeIntervalSinceReferenceDate : 0)
            }
            ChristmasGround()
            HStack(alignment: .bottom, spacing: 0) {
                message.padding(.bottom, 100)
                Spacer(minLength: 8)
                Image("ChristmasTree").resizable().interpolation(.high).scaledToFit()
                    .frame(height: 360)
                    // 트리와 선물 발밑의 옅은 그림자. 그림에는 바닥이 없다.
                    .background(alignment: .bottom) {
                        Ellipse().fill(Christmas.deepRed.opacity(0.35)).frame(width: 260, height: 26).blur(radius: 10).offset(y: -4)
                    }
                    .padding(.trailing, 20).padding(.bottom, 14)
                    .accessibilityHidden(true)
            }
            .padding(.leading, 36)
        }
        .frame(height: 420)
        .frame(maxWidth: .infinity)
        .background(LinearGradient(colors: Christmas.night, startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(HabitatStyle.gold.opacity(0.4), lineWidth: 1) }
    }

    private var message: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("겨울 이벤트").petFont(13.5, .semibold).foregroundStyle(HabitatStyle.gold)
            Text("메리 크리스마스").petFont(30, .bold).foregroundStyle(HabitatStyle.ink).padding(.top, 6)
            Text("펫과 함께 보낼 겨울 이벤트를 준비하고 있어요.")
                .petFont(14).foregroundStyle(HabitatStyle.ink.opacity(0.88))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
            Text("준비 중인 기능입니다").petFont(12.5, .semibold).foregroundStyle(Christmas.deepRed)
                .padding(.horizontal, 12).frame(height: 28)
                .background(HabitatStyle.ink, in: Capsule())
                .padding(.top, 18)
        }
        .frame(maxWidth: 250, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// 화면 전체에 천천히 내리는 눈. 자리와 크기는 번호로 정해져 있어 다시 그려도 같은 눈송이다.
private struct ChristmasSnowfall: View {
    let time: Double

    var body: some View {
        Canvas { context, size in
            let height = size.height + 20
            for index in 0..<70 {
                let seed = Double(index)
                let radius = 1 + 2.2 * Self.random(seed + 0.1)
                let speed = 10 + radius * 8
                let x = Self.random(seed) * size.width + sin(time * 0.5 + seed) * 6 * radius
                let y = (Self.random(seed + 0.5) * height + time * speed).truncatingRemainder(dividingBy: height) - 10
                let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: rect), with: .color(Christmas.snow.opacity(0.3 + 0.5 * Self.random(seed + 0.3))))
            }
        }
        .accessibilityHidden(true)
    }

    private static func random(_ value: Double) -> Double {
        let x = sin(value * 12.9898) * 43758.5453
        return x - x.rounded(.down)
    }
}

// 아래쪽에 쌓인 눈 언덕 두 겹. 카드 크기를 넘지 않도록 Canvas 안에서 카드에 맞춰 그린다.
private struct ChristmasGround: View {
    var body: some View {
        Canvas { context, size in
            let back = CGRect(x: -size.width * 0.35, y: size.height - 64, width: size.width * 1.3, height: 160)
            let front = CGRect(x: size.width * 0.3, y: size.height - 48, width: size.width * 1.1, height: 140)
            context.fill(Path(ellipseIn: back), with: .color(Christmas.snow.opacity(0.14)))
            context.fill(Path(ellipseIn: front), with: .color(Christmas.snow.opacity(0.88)))
        }
        .accessibilityHidden(true)
    }
}

#Preview("이벤트") { PetEventsView().environmentObject(PetStore(startTimer: false)).frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() } }
