import SwiftUI
import AppKit

// 메뉴 막대, 관리 창, 시트가 같이 쓰는 화면 부품.
// 원칙(사용자 결정): 담백하고 단순하게. 펫이 주인공이라 화면은 무채색이고 색은 펫에게만 있다. 예외는 마을과 그 위의 돌봄 게이지(PetGauge.swift), 버튼(PetPill.swift)이다(2.0.0).
// 글자는 Pretendard로 쓰고(PetFont), 버튼과 무대는 흰색의 옅은 농도 차이로만 구분한다.

// 화면 글꼴은 Pretendard다(사용자 결정, 2026-11-12). 자간 -2%, 줄 높이 150%를 함께 준다.
// 영어로 보일 때는 Apple 기본 글꼴(San Francisco)을 쓴다(사용자 결정, 2026-11-17). 자간은 글꼴에 맡기고 줄 높이만 맞춘다.
// 일본어와 중국어도 기본 글꼴을 쓴다. Pretendard에는 가나와 한자가 없어 글자마다 다른 글꼴로 바뀌기 때문이다.
// 글꼴 파일(Resources/Fonts)은 앱에 담아 실행할 때 이 앱 안에서만 쓰도록 등록한다. SF Symbols 기호는 시스템 글꼴 크기를 그대로 쓴다.
enum PetFont {
    // 언어를 바꾸면 앱을 다시 열므로 실행하는 동안 한 번만 정하면 된다.
    static let system = AppLanguage.running != .ko

    private static let registered: Bool = {
        for url in Bundle.main.urls(forResourcesWithExtension: "otf", subdirectory: nil) ?? [] {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return true
    }()

    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        if system { return .system(size: size, weight: weight) }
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

    // 마을의 이름표처럼 SwiftUI 밖에서 그림으로 그리는 글씨. 없는 글자(이모지, 한자)는 시스템 글꼴이 대신한다.
    static func drawn(_ size: CGFloat) -> CTFont {
        if !system {
            _ = registered
            if let font = NSFont(name: "Pretendard-Medium", size: size) { return font as CTFont }
        }
        return NSFont.systemFont(ofSize: size, weight: .medium) as CTFont
    }
}

extension View {
    // Pretendard와 San Francisco 모두 기본 줄 높이가 글자 크기의 1.19배쯤이라, 0.31배를 더해 150%를 맞춘다.
    func petFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View {
        font(PetFont.font(size, weight)).tracking(PetFont.system ? 0 : -size * 0.02).lineSpacing(size * 0.31)
    }
}

extension PetStore {
    // 무대에서 펫이 차지하는 높이 비율. 단계마다 키워 숫자 없이 크기만으로 자란 게 보인다.
    static func stageFill(_ stage: PetStage?) -> CGFloat {
        switch stage {
        case .baby: 0.47
        case .little: 0.53
        case .grown: 0.6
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

// 위쪽 버튼 줄의 버튼. 어두운 창에서는 유리 알약, 마을 위에서는 도트 그림이 붙은 블록이다.
struct PetHeaderButton: View {
    let symbol: String
    let title: LocalizedStringKey
    let action: () -> Void
    @Environment(\.petGround) private var ground

    init(_ symbol: String, _ title: LocalizedStringKey, action: @escaping () -> Void) {
        self.symbol = symbol
        self.title = title
        self.action = action
    }

    var body: some View {
        Group {
            if ground == .window {
                Button(action: action) {
                    Label(title, systemImage: symbol).petFont(13, .medium)
                        .padding(.horizontal, 16).frame(height: 40).contentShape(Capsule())
                }
                .buttonStyle(.plain).petPointer().petGlass(in: Capsule())
            } else {
                Button(action: action) { PetPillLabel(title: title, symbol: symbol) }
                    .buttonStyle(PetPillStyle()).petPointer()
            }
        }
        .help(title).accessibilityLabel(title)
    }
}

// 주요 동작: 밝은 바탕에 진한 글자. 화면에서 가장 눈에 띄는 단 하나의 버튼이다.
struct PetPrimaryButton: View {
    let title: LocalizedStringKey
    // 비우면 글자만 둔다.
    var symbol = ""
    var height: CGFloat = 34
    // 글자 길이에 맞춰 버튼 폭을 정할 때(fixedSize) 글자 양옆에 남길 여백.
    var padding: CGFloat = 0
    let action: () -> Void
    @Environment(\.petGround) private var ground

    var body: some View {
        if ground == .window {
            Button(action: action) {
                Group {
                    if symbol.isEmpty { Text(title) } else { Label(title, systemImage: symbol) }
                }
                .petFont(13, .semibold)
                    .foregroundStyle(Color.black.opacity(0.85))
                    .lineLimit(1)
                    .padding(.horizontal, padding)
                    .frame(maxWidth: .infinity).frame(height: height).contentShape(Capsule())
            }
            .buttonStyle(.plain).petPointer()
            .background(HabitatStyle.ink, in: Capsule())
        } else {
            // 마을 위에서는 노란 알약이다.
            Button(action: action) { PetPillLabel(title: title, symbol: symbol, height: height, wide: true, padding: padding) }
                .buttonStyle(PetPillStyle(tone: .honey)).petPointer().accessibilityLabel(title)
        }
    }
}

// 누를 수 있는 곳에는 손가락 커서를 보인다(웹의 cursor: pointer, 사용자 요청 2026-11-17). 꺼진 버튼에서는 보통 화살표로 둔다.
// 꺼짐 상태(isEnabled)를 읽으므로 .disabled보다 안쪽(앞)에 붙인다.
private struct PetPointer: ViewModifier {
    @Environment(\.isEnabled) private var enabled

    func body(content: Content) -> some View {
        content.pointerStyle(enabled ? .link : nil)
    }
}

extension View {
    func petPointer() -> some View { modifier(PetPointer()) }
}

// 보조 동작: 유리 위에 회색 기호와 밝은 글자.
// 둥근 버튼 바탕. macOS 26 이상은 유리 효과, 15는 유리 효과가 없어서 반투명 재질과 옅은 테두리로 대신한다.
// 유리 버튼은 하나씩 따로 둔다. GlassEffectContainer로 묶었던 간식과 물 버튼만 글자가 좌우로 뒤집혀 보인 일이 있어(다른 Mac 화면, 2026-11-17)
// 묶음을 없앴다. 같은 버튼이라도 묶음 밖의 "잠시 숨기기"는 멀쩡했다. 다시 묶지 않는다.
// 창이 화면에 보이지 않는 동안(관리 창을 닫았거나 완전히 가려짐)에는 유리 효과를 만들지 않고 반투명 재질로 둔다(EOLLA-268).
// 관리 창은 닫혀도 화면이 살아 있어 상태가 바뀌면 보이지 않는 채로 버튼이 새로 생긴다. Tahoe 26(26.6.2에서 확인)에서는
// 그때 만든 유리 버튼의 글자가 위아래로 뒤집혀 그려지고, 창을 다시 열어도 그대로 남았다. 새 알 알약, 바탕화면에서 알을 깨운 뒤의
// 간식과 물 버튼, 업데이트 버튼에서 확인했다(EOLLA-156의 같은 문제). 창이 다시 보이면 유리 효과를 그때 새로 만들어 바르게 그려진다.
// 값은 관리 창 맨 바깥(ContentView)이 PetWindowVisibility로 읽어 넣는다. 그 밖의 창과 미리보기는 늘 보이는 것으로 둔다.
private struct PetGlassVisibleKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var petGlassVisible: Bool {
        get { self[PetGlassVisibleKey.self] }
        set { self[PetGlassVisibleKey.self] = newValue }
    }
}

private struct PetGlass<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.petGlassVisible) private var visible

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *), visible {
            content.glassEffect(.regular.interactive(), in: shape)
        } else {
            content.background(.ultraThinMaterial, in: shape).overlay(shape.stroke(.white.opacity(0.12), lineWidth: 1))
        }
    }
}

extension View {
    func petGlass<S: Shape>(in shape: S) -> some View { modifier(PetGlass(shape: shape)) }
}

// 글이 놓인 바탕(docs/feature-village.md). window는 어두운 창이다.
// village는 3D 마을 바로 위다. 글 묶음을 상자로 받치지 않고 흰 글자에 짙은 외곽선(petOutline)만 두른다(사용자 결정, 2026-12-27). 버튼은 짙은 유리 대신 흰 알약이다(PetPill, 2026-12-28).
// plate는 투명도 줄이기나 대비 증가를 켠 사람의 마을 위다. 외곽선 대신 글 묶음 뒤에 비치지 않는 짙은 판을 깔고, 버튼은 흰 판에 더 짙은 글자로 둔다.
nonisolated enum PetGround { case window, village, plate }

private struct PetGroundKey: EnvironmentKey {
    static let defaultValue = PetGround.window
}

extension EnvironmentValues {
    var petGround: PetGround {
        get { self[PetGroundKey.self] }
        set { self[PetGroundKey.self] = newValue }
    }
}

// 마을 위의 글자와 기호에 두르는 짙은 외곽선. 번지는 그림자는 깔지 않는다(사용자 의견, 2026-12-28). 눈밭이나 흰 구름 위에서도 글자 바로 둘레가 짙어 4.5:1을 넘는다.
// 같은 내용을 둘레로 조금씩 옮겨 찍어 만든다. 그림자 효과(shadow)로 만들면 마을이 바뀔 때마다 다시 계산되지만, 이렇게 그려 둔 그림은 글이 바뀔 때만 다시 그린다.
// 그림뿐인 층이라 VoiceOver에서는 저절로 빠진다. accessibilityHidden(true)를 붙이면 바깥의 접근성 수정자가 이름 없는 항목으로 되살린다(macOS 27.3에서 확인).
private struct PetOutline: ViewModifier {
    let width: CGFloat
    @Environment(\.petGround) private var ground
    private static let reach: CGFloat = 16

    func body(content: Content) -> some View {
        content.background {
            if ground == .village {
                Canvas { context, size in
                    guard let mark = context.resolveSymbol(id: 0) else { return }
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    var ring = context
                    ring.opacity = 0.86
                    ring.addFilter(.colorMultiply(HabitatStyle.outline))
                    ring.drawLayer { layer in
                        for step in 0..<16 {
                            let angle = Double(step) / 8 * .pi
                            layer.draw(mark, at: CGPoint(x: center.x + cos(angle) * width, y: center.y + sin(angle) * width))
                        }
                    }
                } symbols: {
                    // 캔버스와 같은 크기로 채워야 여러 줄 글이 원래 글과 같은 곳에서 꺾인다.
                    content.padding(Self.reach).tag(0)
                }
                .padding(-Self.reach).allowsHitTesting(false)
            }
        }
    }
}

// 입력란은 그림으로 찍어 둘 수 없어 그림자를 겹쳐 외곽선을 만든다. 이름을 고치는 동안에만 보인다.
private struct PetFieldOutline: ViewModifier {
    @Environment(\.petGround) private var ground

    func body(content: Content) -> some View {
        let color = HabitatStyle.outline.opacity(ground == .village ? 0.9 : 0)
        content.shadow(color: color, radius: 1).shadow(color: color, radius: 1).shadow(color: color, radius: 1)
    }
}

// 비치지 않는 짙은 판. 투명도 줄이기나 대비 증가를 켰을 때만 보인다.
private struct PetPlate<S: InsettableShape>: ViewModifier {
    let shape: S
    let reach: CGSize
    @Environment(\.petGround) private var ground

    func body(content: Content) -> some View {
        content.background {
            if ground == .plate {
                shape.fill(HabitatStyle.plate).overlay { shape.strokeBorder(.white.opacity(0.36), lineWidth: 1) }
                    .padding(.horizontal, -reach.width).padding(.vertical, -reach.height)
            }
        }
    }
}

extension View {
    // 글자가 클수록 굵게 준다. 마을 위가 아니면 아무것도 하지 않는다.
    func petOutline(_ width: CGFloat = 0.8) -> some View { modifier(PetOutline(width: width)) }
    func petFieldOutline() -> some View { modifier(PetFieldOutline()) }
    // 글 묶음 뒤의 판. 투명도 줄이기나 대비 증가를 켰을 때만 보인다. 글자리는 그대로 두고 reach만큼 넓혀 그린다.
    func petPlate<S: InsettableShape>(in shape: S, reach: CGSize) -> some View { modifier(PetPlate(shape: shape, reach: reach)) }
}

// 옅은 글자와 기호의 색. 마을 위에서는 뒤가 밝고 계속 바뀌므로 옅게 두지 않고 흰색으로 쓴다.
struct PetTone: ShapeStyle {
    let plain: Color
    func resolve(in environment: EnvironmentValues) -> Color { environment.petGround == .window ? plain : .white }
}

extension ShapeStyle where Self == PetTone {
    static var petInk: PetTone { PetTone(plain: HabitatStyle.ink) }
    static var petSecondary: PetTone { PetTone(plain: HabitatStyle.secondary) }
    static var petMuted: PetTone { PetTone(plain: HabitatStyle.muted) }
}

// 관리 창 위쪽 두 묶음의 자리. 이름표(첫째)는 왼쪽 위에, 버튼 줄(둘째)은 오른쪽 위에 둔다.
// 이름표는 글 길이만큼만 차지하되 limit을 넘지 않는다. 이름이 길거나 업데이트 버튼이 떠서 버튼 줄과 닿으면 버튼 줄 아래로 내려간다.
struct PetTopCorners: Layout {
    let limit: CGFloat
    let gap: CGFloat

    // 딱 맞는 폭을 권하면 소수점 아래가 모자라 글자가 두 줄로 꺾인다. 제 폭이 들어가는 것에는 폭을 권하지 않는다.
    private func measure(_ width: CGFloat?, _ subviews: Subviews) -> (offer: ProposedViewSize, tag: CGSize, bar: CGSize, width: CGFloat, drop: CGFloat) {
        let offer = subviews[0].sizeThatFits(.unspecified).width <= limit ? ProposedViewSize.unspecified : ProposedViewSize(width: limit, height: nil)
        let tag = subviews[0].sizeThatFits(offer), bar = subviews[1].sizeThatFits(.unspecified)
        let least = tag.width + gap + bar.width, room = width.map { $0.isFinite ? $0 : least } ?? least
        return (offer, tag, bar, room, least > room ? bar.height + gap : 0)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let part = measure(proposal.width, subviews)
        return CGSize(width: part.width, height: max(part.bar.height, part.drop + part.tag.height))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let part = measure(bounds.width, subviews)
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY + part.drop), proposal: part.offer)
        subviews[1].place(at: CGPoint(x: bounds.maxX, y: bounds.minY), anchor: .topTrailing, proposal: .unspecified)
    }
}

// 이 뷰가 놓인 창이 화면에 보이는지(occlusionState) 알려 준다. 관리 창이 유리 효과를 만들어도 되는지 정하는 데 쓴다(EOLLA-268).
struct PetWindowVisibility: NSViewRepresentable {
    @Binding var visible: Bool

    func makeNSView(context: Context) -> VisibilityView {
        let view = VisibilityView()
        view.onChange = { visible = $0 }
        return view
    }

    func updateNSView(_ view: VisibilityView, context: Context) {
        view.onChange = { visible = $0 }
    }

    final class VisibilityView: NSView {
        var onChange: ((Bool) -> Void)?
        private var observer: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
            if let window {
                observer = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.report() }
                }
            }
            report()
        }

        // 화면을 그리는 도중에 상태를 바꾸지 않도록 다음 차례에 알린다.
        private func report() {
            let shown = window?.occlusionState.contains(.visible) ?? false
            DispatchQueue.main.async { [weak self] in self?.onChange?(shown) }
        }

        isolated deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }
    }
}

// 관리 창이 Dock 뒤로 들어가지 않게 창의 가장 작은 높이와 자리를 화면에 맞춘다(EOLLA-371).
// 1280x800 화면에 Dock을 늘 보이면 메뉴 막대와 Dock을 뺀 자리가 700보다 낮아 오른쪽 아래 링크가 Dock에 가렸고, 창을 줄일 수도 없었다.
// 자리는 창을 처음 열 때와 화면 구성(해상도, Dock 크기와 위치)이 바뀔 때만 옮긴다. 사용자가 끌어다 둔 자리는 그 밖의 때에 건드리지 않는다.
struct PetWindowFit: NSViewRepresentable {
    @Binding var minHeight: CGFloat

    func makeNSView(context: Context) -> FitView {
        let view = FitView()
        view.onChange = { minHeight = $0 }
        return view
    }

    func updateNSView(_ view: FitView, context: Context) {
        view.onChange = { minHeight = $0 }
    }

    final class FitView: NSView {
        var onChange: ((CGFloat) -> Void)?
        private var observers: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            forget()
            guard let window else { return }
            // 다른 화면으로 끌고 가는 도중에는 가장 작은 높이만 바꾸고 자리는 옮기지 않는다.
            observers.append(NotificationCenter.default.addObserver(forName: NSWindow.didChangeScreenNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.fit(moving: false) }
            })
            observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.fit(moving: true) }
            })
            // 화면을 그리는 도중에 상태를 바꾸지 않도록 다음 차례에 한다.
            DispatchQueue.main.async { [weak self] in self?.fit(moving: true) }
        }

        private func fit(moving: Bool) {
            // 테두리 없는 창(그림 도구 screens.swift)과 전체 화면은 건드리지 않는다.
            guard let window, let screen = window.screen ?? NSScreen.main, window.styleMask.contains(.titled), !window.styleMask.contains(.fullScreen) else { return }
            // 창 높이에서 내용이 쓰지 못하는 몫(제목 막대, macOS 26에서 32).
            let extra = max(0, window.frame.height - window.contentLayoutRect.height)
            let lowest = HabitatStyle.minHeight(in: screen.visibleFrame.height - extra)
            onChange?(lowest)
            // SwiftUI가 창의 가장 작은 크기를 바꾼 다음에 옮긴다. 먼저 줄이면 창이 다시 커진다.
            if moving { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.place(lowest: lowest + extra) } }
        }

        // 아래가 Dock 뒤로 들어간 창만 줄이고 올린다.
        private func place(lowest: CGFloat) {
            guard let window, let room = (window.screen ?? NSScreen.main)?.visibleFrame, !window.styleMask.contains(.fullScreen),
                  window.frame.minY < room.minY else { return }
            var frame = window.frame
            frame.size.height = max(lowest, min(frame.height, room.height))
            // 그래도 자리보다 높으면 위를 맞춘다. 제목 막대가 메뉴 막대 뒤로 들어가면 창을 옮길 수 없다.
            frame.origin.y = min(room.minY, room.maxY - frame.height)
            window.setFrame(frame, display: true)
        }

        private func forget() {
            observers.forEach { NotificationCenter.default.removeObserver($0) }
            observers = []
        }

        isolated deinit { forget() }
    }
}

// 도감과 상점 칸의 오른쪽 위 표시("사용 중", "구입함"). 10pt로는 답답해 12pt로 키웠다(사용자 의견, 2026-11-17).
struct PetCardBadge: View {
    let title: LocalizedStringKey
    var symbol = ""
    var color: Color = HabitatStyle.ink

    var body: some View {
        HStack(spacing: 5) {
            if !symbol.isEmpty { Image(systemName: symbol).font(.system(size: 11, weight: .bold)) }
            Text(title).petFont(12, .semibold)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 11).frame(height: 26)
        .background(.black.opacity(0.4), in: Capsule())
        .padding(10)
        .accessibilityElement(children: .combine)
    }
}

// 보조 버튼. 자리를 다 채워 옆 버튼과 폭을 나눈다. 어두운 창에서는 유리 알약, 마을 위에서는 블록이다.
struct PetSoftButton: View {
    let title: LocalizedStringKey
    let symbol: String
    var height = PetPill.height
    let action: () -> Void
    @Environment(\.petGround) private var ground

    var body: some View {
        if ground == .window {
            Button(action: action) { Label(title, systemImage: symbol).labelStyle(CareLabelStyle()).frame(height: height) }
                .buttonStyle(.plain).petPointer()
                .petGlass(in: Capsule())
        } else {
            Button(action: action) { PetPillLabel(title: title, symbol: symbol, height: height, wide: true) }
                .buttonStyle(PetPillStyle()).petPointer().accessibilityLabel(title)
        }
    }
}

// 유리 버튼 안쪽. 회색 기호와 글자를 가운데에 두고 버튼이 같은 폭으로 나뉜다.
private struct CareLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.font(.system(size: 12, weight: .medium)).foregroundStyle(HabitatStyle.secondary)
            configuration.title.petFont(13, .medium)
        }
        .frame(maxWidth: .infinity).contentShape(Capsule())
    }
}

// 자란 펫을 돌보는 버튼 줄: 간식 메뉴와 물. 먹는 동안은 먹는 중 또는 마시는 중을 보여 준다.
struct PetCareRow: View {
    @ObservedObject var store: PetStore

    var body: some View {
        // 먹다가 들려 쉬는 동안(mealResting)도 먹는 중으로 보인다. 버튼을 눌러도 받지 않아서다.
        let eating = store.meal != nil || store.mealResting
        // 먹는 동안에도 버튼을 빼지 않고 투명하게 둔다. 커서를 올려 둔 채 다 먹으면 누르던 버튼이 그대로 이어진다.
        ZStack {
            HStack(spacing: 8) {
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
                    PetPillLabel(title: "간식", symbol: "carrot", wide: true, opensMenu: true)
                        // 이름 하나로 묶는다. 두면 macOS 27에서 VoiceOver가 안쪽의 그림과 글자를 버튼 여럿으로 나누어 읽는다(27.3에서 확인).
                        .accessibilityElement(children: .ignore).accessibilityLabel("간식")
                }
                // 배부르면 옅게 보인다. 눌러도 펫이 고개를 젓는다.
                .menuStyle(.button).menuIndicator(.hidden).buttonStyle(PetPillStyle(faded: store.isFull)).petPointer()
                // 숨어 있는 동안은 먹는 모습이 보이지 않아 먹이를 줄 수 없다.
                .disabled(store.foods(.snack).isEmpty || !store.isVisible)
                .help(store.isFull ? "배불러요" : "간식")
                // 흐려진 모습만으로는 알 수 없으니 배부른 상태를 말로도 알린다.
                .accessibilityValue(store.isFull ? Text("배불러요") : Text(verbatim: ""))
                if let water = store.foods(.drink).first {
                    PetSoftButton(title: "물", symbol: "drop") { store.feed(water.id) }
                        .disabled(!store.isVisible)
                }
            }
            // 먹는 동안은 보이지도 눌리지도 않고 VoiceOver와 키보드 이동에서도 빠진다.
            .disabled(eating)
            .opacity(eating ? 0 : 1)
            .accessibilityHidden(eating)
            if eating {
                PetPillSlot(title: store.isDrinking ? "마시는 중" : "먹는 중", symbol: store.isDrinking ? "drop" : "fork.knife")
            }
        }
    }
}

#Preview("부품") {
    VStack(spacing: 12) {
        PetStageBackground().frame(height: 160)
        PetPrimaryButton(title: "깨우기", symbol: "hand.tap") {}
    }
    .padding(20).frame(width: 300).background(HabitatStyle.paper)
}

// 폭죽. trigger가 바뀌면 화면 세 곳에서 색 블록이 차례로 터져 퍼졌다가 떨어지며 사라진다(상점에서 품종을 샀을 때, 사용자 요청 2026-11-14).
// 무채색 화면에서 여기만 색을 쓴다. 터지는 2.6초 동안만 그리고 끝나면 그리기를 멈춘다. 움직임 줄이기에서는 부르는 쪽이 건너뛴다.
struct PetFireworks: View {
    let trigger: Int
    // 가볍게: 가운데 한 번만 작게 터진다(튜토리얼). 기본은 세 군데에서 크게 터진다(상점).
    var light = false

    private struct Spark {
        let origin: CGPoint
        let angle: Double
        let reach: Double
        let size: Double
        let spin: Double
        let delay: Double
        let color: Color
    }

    @State private var started: Date?
    @State private var sparks: [Spark] = []
    @State private var ending: Task<Void, Never>?

    private static let colors: [Color] = [
        HabitatStyle.gold, Color(red: 1, green: 0.55, blue: 0.68), Color(red: 0.47, green: 0.78, blue: 1),
        Color(red: 0.55, green: 0.9, blue: 0.7), Color(red: 0.76, green: 0.62, blue: 1), .white
    ]
    private var life: Double { light ? 1.0 : 1.5 }

    var body: some View {
        ZStack {
            if let started {
                TimelineView(.animation) { timeline in
                    Canvas { context, size in
                        let now = timeline.date.timeIntervalSince(started)
                        for spark in sparks {
                            let age = now - spark.delay
                            guard age > 0, age < life else { continue }
                            // 빠르게 퍼졌다가 느려지고, 그 뒤로는 아래로 떨어진다.
                            let travel = spark.reach * (1 - pow(1 - min(1, age / 0.8), 3))
                            var piece = context
                            piece.opacity = age < life * 0.6 ? 1 : 1 - (age - life * 0.6) / (life * 0.4)
                            piece.translateBy(x: spark.origin.x * size.width + cos(spark.angle) * travel,
                                              y: spark.origin.y * size.height + sin(spark.angle) * travel + 110 * age * age)
                            piece.rotate(by: .radians(spark.spin * age))
                            piece.fill(Path(CGRect(x: -spark.size / 2, y: -spark.size / 2, width: spark.size, height: spark.size)), with: .color(spark.color))
                        }
                    }
                    // Canvas는 기본으로 매 프레임 CPU에서 비트맵을 다시 그려 펫 장면 위에서 프레임이 떨어졌다. Metal로 그린다.
                    .drawingGroup()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false).accessibilityHidden(true)
        .onChange(of: trigger) { play() }
        .onDisappear { ending?.cancel() }
    }

    private func play() {
        let origins = light ? [CGPoint(x: 0.5, y: 0.45)] : [CGPoint(x: 0.5, y: 0.36), CGPoint(x: 0.24, y: 0.46), CGPoint(x: 0.76, y: 0.42)]
        let reach = light ? 40.0...110.0 : 60.0...210.0
        sparks = origins.enumerated().flatMap { index, origin in
            (0..<(light ? 14 : 44)).map { _ in
                Spark(origin: origin, angle: .random(in: 0..<(2 * .pi)), reach: .random(in: reach), size: .random(in: light ? 4...7 : 5...10),
                      spin: .random(in: -7...7), delay: Double(index) * 0.28 + .random(in: 0...0.06), color: Self.colors.randomElement()!)
            }
        }
        started = .now
        ending?.cancel()
        ending = Task {
            try? await Task.sleep(for: .seconds(life + 0.75))
            guard !Task.isCancelled else { return }
            started = nil
        }
    }
}

#Preview("폭죽") {
    @Previewable @State var count = 0
    ZStack {
        HabitatStyle.paper
        PetFireworks(trigger: count)
        Button("터뜨리기") { count += 1 }
    }
    .frame(width: 600, height: 420)
}
