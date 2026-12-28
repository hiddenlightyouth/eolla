import SwiftUI
import simd

// 마을 위의 버튼(docs/feature-village.md). 매끈한 흰 알약에 색이 있는 기호 하나와 짙은 글자를 담는다.
// 다른 화면과 같은 짙은 유리는 밝은 마을과 어울리지 않았고, 그다음에 만든 갈색 테두리의 도트 블록은 촌스러웠다(사용자 의견, 2026-12-28).
// 그림자와 그러데이션 없이 납작하게 두고, 글자는 가늘게, 색은 기호에만 둔다(사용자 의견, 2026-12-28). 눈밭 위에서도 끝이 보이게 아주 옅은 테두리만 있다. 어두운 창(PetGround.window)의 버튼은 예전 유리 그대로다.
// 집의 벽처럼 그 시각과 날씨의 빛을 조금 받아 밤에 혼자 눈부시지 않다(petSun, VillageLight.tint).

extension EnvironmentValues {
    // 마을의 빛이 흰 판을 물들이는 정도. 한낮이 1이다.
    @Entry var petSun = SIMD3<Double>(1, 1, 1)
    // 움직임 줄이기. 켜면 눌러도 버튼의 크기가 바뀌지 않는다.
    @Entry var petCalm = false
}

struct PetPill: View {
    // milk는 버튼, honey는 화면에 하나뿐인 주요 버튼, sunk는 누를 수 없는 자리(먹는 중)다.
    enum Tone { case milk, honey, sunk }

    var tone = Tone.milk
    var pressed = false
    var hovered = false
    // 누를 수 없거나(꺼짐) 눌러도 소용없을 때(배부름).
    var faded = false
    // 테두리에 금빛이 돈다(업데이트 버튼).
    var shine: Bool?
    // 모서리의 반지름. 비우면 알약이다.
    var radius: CGFloat?
    @Environment(\.petSun) private var sun
    @Environment(\.petGround) private var ground

    static let height: CGFloat = 40
    // 글자의 색. 흰 판 위에서 13:1이다. 대비 증가를 켜면 더 짙게 한다.
    static let ink: UInt32 = 0x332E2B
    static let deepInk: UInt32 = 0x14110F
    private static let shade = color(0x1B2A33)

    // accessibilityHidden(true)는 붙이지 않는다. 그림뿐이라 저절로 빠지고, 붙이면 메뉴 버튼이 VoiceOver에서 둘로 잡힌다(PetOutline과 같다).
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius ?? 100, style: radius == nil ? .circular : .continuous)
        let plain = ground == .plate
        shape.fill(lit(paint))
            .overlay { shape.strokeBorder(plain ? Self.color(Self.deepInk) : Self.shade.opacity(0.1), lineWidth: 1) }
            .overlay { if let shine { UpdateShineBorder(animated: shine) } }
            .allowsHitTesting(false)
    }

    var paint: UInt32 {
        switch tone {
        case .sunk: 0xF1EFEB
        case .milk: faded ? 0xEFEDE9 : pressed ? 0xEDE8DD : hovered ? 0xFFF6E0 : 0xFFFFFF
        case .honey: faded ? 0xF3E2B2 : pressed ? 0xF5C445 : hovered ? 0xFFE07E : 0xFFD55C
        }
    }

    private func lit(_ color: UInt32) -> Color {
        let part = { (shift: UInt32) in Double(color >> shift & 0xFF) / 255 }
        return Color(.sRGB, red: part(16) * sun.x, green: part(8) * sun.y, blue: part(0) * sun.z)
    }

    static func color(_ hex: UInt32) -> Color {
        Color(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    // 버튼의 기호를 채운 모양과 그 색. 흰 판 위에서 3:1을 넘는 색만 쓴다. 여기에 없는 기호는 글자색 그대로다.
    static func mark(_ symbol: String) -> (name: String, color: UInt32?) {
        switch symbol {
        case "pawprint": ("pawprint.fill", 0xDB664B)
        case "tshirt": ("tshirt.fill", 0x3F86D0)
        case "square.grid.2x2": ("book.closed.fill", 0x4E9A48)
        case "gift": ("gift.fill", 0xDB5F86)
        case "slider.horizontal.3": ("gearshape.fill", 0x73808C)
        case "square.and.arrow.up": (symbol, 0x5F6B76)
        case "arrow.down.circle.fill": (symbol, 0xC48200)
        case "bag": ("bag.fill", 0xDB664B)
        case "carrot": ("carrot.fill", 0xE06A18)
        case "fork.knife": (symbol, 0xE06A18)
        case "drop": ("drop.fill", 0x2F86E6)
        case "moon": ("moon.fill", 0x6A74D8)
        case "sun.max": ("sun.max.fill", 0xC87C00)
        case "hand.tap": ("hand.tap.fill", nil)
        case "hand.raised": ("hand.raised.fill", nil)
        default: (symbol, nil)
        }
    }
}

// 마을 위의 버튼. 커서를 올리면 판이 노르스름해지고 누르면 살짝 움츠러든다.
struct PetPillStyle: ButtonStyle {
    var tone = PetPill.Tone.milk
    var faded = false
    var shine: Bool?

    func makeBody(configuration: Configuration) -> some View {
        Key(configuration: configuration, tone: tone, faded: faded, shine: shine)
    }

    private struct Key: View {
        let configuration: Configuration
        let tone: PetPill.Tone
        let faded: Bool
        let shine: Bool?
        @State private var hovering = false
        @Environment(\.isEnabled) private var enabled
        @Environment(\.petGround) private var ground
        @Environment(\.petCalm) private var calm

        var body: some View {
            let pressed = configuration.isPressed && enabled, hovered = hovering && enabled && !pressed, dull = faded || !enabled
            configuration.label
                .foregroundStyle(PetPill.color(ground == .plate ? PetPill.deepInk : PetPill.ink))
                .opacity(dull ? 0.7 : 1).saturation(dull ? 0.35 : 1)
                .background { PetPill(tone: tone, pressed: pressed, hovered: hovered, faded: dull, shine: shine) }
                .scaleEffect(pressed && !calm ? 0.97 : 1)
                .animation(calm ? nil : .spring(duration: 0.22, bounce: 0.25), value: pressed)
                .animation(calm ? nil : .easeOut(duration: 0.14), value: hovered)
                .contentShape(Capsule())
                .onHover { hovering = $0 }
        }
    }
}

// 버튼의 안쪽: 기호와 글자. 메뉴가 열리는 버튼에는 작은 아래 화살표를 붙인다.
// 기호(14pt)는 글자(13pt)보다 조금만 크고, 둘을 한 묶음으로 판의 한가운데에 놓는다.
struct PetPillLabel: View {
    var title: LocalizedStringKey?
    var symbol = ""
    var height = PetPill.height
    // 자리를 다 채워 옆 버튼과 폭을 나눈다.
    var wide = false
    var opensMenu = false
    var padding: CGFloat = 15

    var body: some View {
        let mark = PetPill.mark(symbol)
        HStack(spacing: 6) {
            if !symbol.isEmpty {
                // 색을 비운 기호는 글자색을 따른다. .foreground로 되돌리면 버튼 바깥의 흰 글자색이 온다.
                let picture = Image(systemName: mark.name).font(.system(size: 14, weight: .medium))
                if let color = mark.color { picture.foregroundStyle(PetPill.color(color)) } else { picture }
            }
            if let title { Text(title).petFont(13, .medium).lineLimit(1).fixedSize() }
            if opensMenu { Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).opacity(0.6) }
        }
        .padding(.horizontal, title == nil ? 0 : padding)
        .frame(width: title == nil ? height : nil).frame(maxWidth: wide ? .infinity : nil).frame(height: height)
    }
}

// 누를 수 없는 자리(먹는 중, 마시는 중).
struct PetPillSlot: View {
    let title: LocalizedStringKey
    let symbol: String
    @Environment(\.petGround) private var ground

    var body: some View {
        PetPillLabel(title: title, symbol: symbol, wide: true)
            .foregroundStyle(PetPill.color(ground == .plate ? PetPill.deepInk : PetPill.ink))
            .background { PetPill(tone: .sunk) }
            .accessibilityElement(children: .ignore).accessibilityLabel(title)
    }
}

// 새 소식이 있다는 금빛 점.
struct PetNewsDot: View {
    var ring = Color.white

    var body: some View {
        Circle().fill(PetPill.color(0xF5B32E)).padding(1.5).background(ring, in: Circle()).frame(width: 10, height: 10)
    }
}

#Preview("마을 버튼") {
    VStack(spacing: 14) {
        HStack(spacing: 8) {
            Button {} label: { PetPillLabel(title: "내 펫", symbol: "pawprint") }.buttonStyle(PetPillStyle())
            Button {} label: { PetPillLabel(title: "설정", symbol: "slider.horizontal.3") }.buttonStyle(PetPillStyle()).disabled(true)
            Button {} label: { PetPillLabel(symbol: "square.and.arrow.up") }.buttonStyle(PetPillStyle())
        }
        Button {} label: { PetPillLabel(title: "깨우기", symbol: "hand.tap", wide: true) }.buttonStyle(PetPillStyle(tone: .honey))
        PetPillSlot(title: "마시는 중", symbol: "drop")
    }
    .frame(width: 320).padding(30).background(Color(red: 0.62, green: 0.82, blue: 0.42)).environment(\.petGround, .village)
}
