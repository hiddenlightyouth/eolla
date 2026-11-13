import SwiftUI

// 메뉴 막대, 관리 창, 시트가 같이 쓰는 화면 부품.
// 원칙(사용자 결정): 담백하고 단순하게. 화면은 무채색이고 색은 펫에게만 있다. 잘 알려진 데스크톱 펫(RunCat, BongoCat 등)처럼 펫이 주인공이다.
// 글자는 Pretendard로 쓰고(PetFont), 버튼과 무대는 흰색의 옅은 농도 차이로만 구분한다.

// 화면 글꼴은 Pretendard다(사용자 결정, 2026-11-12). 자간 -2%, 줄 높이 150%를 함께 준다.
// 글꼴 파일(Resources/Fonts)은 앱에 담아 실행할 때 이 앱 안에서만 쓰도록 등록한다. SF Symbols 기호는 시스템 글꼴 크기를 그대로 쓴다.
enum PetFont {
    private static let registered: Bool = {
        for url in Bundle.main.urls(forResourcesWithExtension: "otf", subdirectory: nil) ?? [] {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return true
    }()

    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        _ = registered
        let name: String
        switch weight {
        case .medium: name = "Pretendard-Medium"
        case .semibold: name = "Pretendard-SemiBold"
        case .bold, .heavy, .black: name = "Pretendard-Bold"
        default: name = "Pretendard-Regular"
        }
        return .custom(name, fixedSize: size)
    }
}

extension View {
    // Pretendard의 기본 줄 높이는 글자 크기의 1.19배쯤이라, 0.31배를 더해 150%를 맞춘다.
    func petFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View {
        font(PetFont.font(size, weight)).tracking(-size * 0.02).lineSpacing(size * 0.31)
    }
}

extension PetStore {
    // 무대에서 펫이 차지하는 높이 비율. 단계마다 키워 숫자 없이 크기만으로 자란 게 보인다.
    static func stageFill(_ stage: PetStage?) -> CGFloat {
        switch stage {
        case .baby: 0.47
        case .child: 0.53
        case .teen: 0.6
        // 성체는 0.7이면 무대를 너무 채워서 조금 줄였다(사용자 의견).
        case .adult: 0.64
        default: 0.45
        }
    }
}

// 펫이 서 있는 무대의 바탕. 옅은 카드에 바닥 그림자 빛만 깐다.
// warm이면(부화를 기다리는 알, 자라는 순간) 바닥 빛이 아주 옅은 크림색이 된다. 화면에서 유일하게 색이 도는 순간이다.
struct PetStageBackground: View {
    var warm = false
    var cornerRadius: CGFloat = 20
    var glow = CGSize(width: 180, height: 30)
    // 관리 창은 카드 없이 창 전체를 무대로 쓰고 바닥 빛만 깐다.
    var card = true

    var body: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(.white.opacity(card ? 0.04 : 0))
            Ellipse()
                .fill(RadialGradient(colors: [(warm ? Color(red: 1, green: 0.92, blue: 0.75).opacity(0.22) : .white.opacity(0.09)), .clear],
                                     center: .center, startRadius: 0, endRadius: glow.width / 2))
                .frame(width: glow.width, height: glow.height).padding(.bottom, glow.height / 2)
                .animation(.easeInOut(duration: 0.6), value: warm)
        }
    }
}

// 주요 동작: 밝은 바탕에 진한 글자. 화면에서 가장 눈에 띄는 단 하나의 버튼이다.
struct PetPrimaryButton: View {
    let title: LocalizedStringKey
    // 비우면 글자만 둔다.
    var symbol = ""
    var height: CGFloat = 34
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if symbol.isEmpty { Text(title) } else { Label(title, systemImage: symbol) }
            }
            .petFont(13, .semibold)
                .foregroundStyle(Color.black.opacity(0.85))
                .frame(maxWidth: .infinity).frame(height: height).contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .background(HabitatStyle.ink, in: Capsule())
    }
}

// 보조 동작: 유리 위에 회색 기호와 밝은 글자.
// 둥근 버튼 바탕. macOS 26 이상은 유리 효과, 15는 유리 효과가 없어서 반투명 재질과 옅은 테두리로 대신한다.
extension View {
    @ViewBuilder func petGlass<S: Shape>(in shape: S) -> some View {
        if #available(macOS 26.0, *) {
            glassEffect(.regular.interactive(), in: shape)
        } else {
            background(.ultraThinMaterial, in: shape).overlay(shape.stroke(.white.opacity(0.12), lineWidth: 1))
        }
    }
}

// 유리 버튼 묶음. macOS 26 이상에서만 유리끼리 이어지게 묶고, 15에서는 내용만 그대로 둔다.
struct PetGlassGroup<Content: View>: View {
    var spacing: CGFloat
    @ViewBuilder var content: Content

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

struct PetSoftButton: View {
    let title: LocalizedStringKey
    let symbol: String
    var height: CGFloat = 34
    let action: () -> Void

    var body: some View {
        Button(action: action) { Label(title, systemImage: symbol).labelStyle(CareLabelStyle()).frame(height: height) }
            .buttonStyle(.plain)
            .petGlass(in: Capsule())
    }
}

// 자란 펫을 돌보는 버튼 줄: 인사, 간식(종족이 먹는 음식 메뉴), 물. 먹는 동안은 셋 대신 먹는 중(물은 마시는 중)임을 보여 준다.
struct PetCareRow: View {
    @ObservedObject var store: PetStore
    var height: CGFloat = 34

    var body: some View {
        if store.meal != nil {
            Label(store.isDrinking ? LocalizedStringKey("마시는 중") : LocalizedStringKey("먹는 중"), systemImage: store.isDrinking ? "drop" : "fork.knife").labelStyle(CareLabelStyle()).foregroundStyle(HabitatStyle.secondary)
                .frame(height: height)
                .background(.white.opacity(0.05), in: Capsule())
        } else {
            PetGlassGroup(spacing: 6) {
                HStack(spacing: 6) {
                    PetSoftButton(title: "인사", symbol: "hand.wave", height: height) { store.greet() }
                    Menu {
                        ForEach(store.foods(.snack)) { food in
                            // 좋아하는 음식을 알아낸 뒤로는 그 음식에 하트가 붙는다.
                            if store.isKnownFavorite(food.id) {
                                Button { store.feed(food.id) } label: { Label(food.localizedName, systemImage: "heart.fill") }
                            } else {
                                Button(food.localizedName) { store.feed(food.id) }
                            }
                        }
                    } label: {
                        Label("간식", systemImage: "carrot").labelStyle(CareLabelStyle(opensMenu: true)).frame(height: height)
                    }
                    .menuStyle(.button).menuIndicator(.hidden).buttonStyle(.plain)
                    .petGlass(in: Capsule())
                    .disabled(store.foods(.snack).isEmpty)
                    .opacity(store.isFull ? 0.55 : 1)
                    .help(store.isFull ? "배불러요" : "간식")
                    if let water = store.foods(.drink).first {
                        PetSoftButton(title: "물", symbol: "drop", height: height) { store.feed(water.id) }
                    }
                }
            }
        }
    }
}

// 버튼 안쪽. 회색 기호와 둥근 글자를 가운데에 두고 버튼이 같은 폭으로 나뉜다. 메뉴가 열리는 버튼에는 작은 아래 화살표를 붙인다.
struct CareLabelStyle: LabelStyle {
    var opensMenu = false

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.font(.system(size: 12, weight: .medium)).foregroundStyle(HabitatStyle.secondary)
            configuration.title.petFont(13, .medium)
            if opensMenu { Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(HabitatStyle.muted) }
        }
        .frame(maxWidth: .infinity).contentShape(Capsule())
    }
}

#Preview("부품") {
    let store = PetStore(startTimer: false)
    VStack(spacing: 12) {
        PetStageBackground().frame(height: 160)
        PetPrimaryButton(title: "깨우기", symbol: "hand.tap") {}
        PetCareRow(store: store)
    }
    .padding(20).frame(width: 300).background(HabitatStyle.paper)
}
