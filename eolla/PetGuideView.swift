import SwiftUI
import AppKit

// 펫 다루는 법 튜토리얼(EOLLA-46). 쓰다듬기처럼 해 보지 않으면 모르는 조작을 관리 창에서 한 번 알려 준다.
// 알이 깨거나, 이 기능이 생긴 버전으로 업데이트한 뒤 알이 아닌 펫으로 처음 켜면 뜬다(PetStore.guideDue, beginGuide).
// 관리 창 전체를 어둡게 덮고 가운데 카드에 펫을 크게 세운다. 그동안 바탕화면 펫은 숨는다(PetStore.desktopShown).
// 단계마다 펫이 직접 말하듯 말풍선을 띄우고, 가짜 커서가 할 일을 보여 준다. 실제로 해 보거나 "다음"을 누르면
// 폭죽(PetFireworks)이 터지고 단계 표시에 체크가 그려지며 펫이 "좋아요!" 하고 폴짝 기뻐한 뒤 다음 단계로 넘어간다.
// 건너뛰기(Esc)는 어느 단계에서든 튜토리얼 전체를 끝낸다. 끝까지 했든 건너뛰었든 본 것으로 남는다(PetStore.endGuide).
enum GuideStep: Int, CaseIterable, Identifiable {
    case intro, pet, drag, menu, work, outro

    var id: Int { rawValue }
    // 단계 표시에 체크가 그려지는 단계. 처음과 마지막 카드는 세지 않는다.
    static let tasks: [GuideStep] = [.pet, .drag, .menu, .work]
    var isTask: Bool { Self.tasks.contains(self) }
    // 실제 조작을 기다리는 단계. "다음"은 옅은 버튼으로 두어 먼저 해 보게 한다.
    var waitsForAction: Bool { self == .pet || self == .menu }
    var next: GuideStep { GuideStep(rawValue: rawValue + 1) ?? .outro }
    // 사용 통계 guide_step의 name.
    var name: String { "\(self)" }

    // 펫이 머리 위 말풍선으로 하는 말.
    var line: String {
        switch self {
        case .intro: String(localized: "안녕하세요!")
        case .pet: String(localized: "저를 쓰다듬어 주세요")
        case .drag: String(localized: "저를 옮길 수 있어요")
        case .menu: String(localized: "저를 우클릭해 보세요")
        case .work: String(localized: "아무 키나 눌러 보세요")
        case .outro: String(localized: "또 만나요!")
        }
    }

    var title: String {
        switch self {
        case .intro: String(localized: "튜토리얼")
        case .pet: String(localized: "쓰다듬기")
        case .drag: String(localized: "끌어서 옮기기")
        case .menu: String(localized: "간식과 물 주기")
        case .work: String(localized: "키보드에 반응하기")
        case .outro: String(localized: "이제 시작해 볼까요?")
        }
    }

    // 제목 아래 한 줄. 펫 이름이 들어가는 문장은 언어마다 직접 짓는다(한국어는 받침에 맞춘 조사). 마무리 카드에는 없다.
    func detail(name: String) -> String {
        let name = name.isEmpty ? String(localized: "현재 펫") : name
        let language = AppLanguage.running
        func ko(_ batchim: String, _ plain: String) -> String { name + (PetStore.hasBatchim(name) ? batchim : plain) }
        switch self {
        case .intro:
            switch language {
            case .ko: return "\(ko("을", "를")) 다루는 방법을 직접 따라 하며 배워 볼까요?"
            case .ja: return "\(name)とのふれあい方を、実際にやりながら覚えましょうか？"
            case .zhHans: return "一起边做边学怎么和\(name)玩吧？"
            default: return "Let's learn how to play with \(name), step by step!"
            }
        case .pet:
            switch language {
            case .ko: return "마우스 커서를 이용해 \(ko("을", "를")) 쓰다듬어 주세요"
            case .ja: return "マウスポインタで\(name)をなでてあげてください"
            case .zhHans: return "用鼠标指针摸摸\(name)吧"
            default: return "Use the pointer to pat \(name)."
            }
        case .drag:
            switch language {
            case .ko: return "\(ko("이", "가")) 집사님의 작업을 방해하나요? \(ko("을", "를")) 끌어서 옮길 수 있어요"
            case .ja: return "\(name)が作業のじゃまをしていますか？ドラッグして動かせます"
            case .zhHans: return "\(name)妨碍你工作了吗？可以把它拖到别处"
            default: return "Is \(name) getting in your way? Drag \(name) somewhere else."
            }
        case .menu:
            switch language {
            case .ko: return "\(ko("이", "가")) 배고프거나 목마르면 우클릭해서 간식과 물을 주세요"
            case .ja: return "\(name)がおなかをすかせたり、のどが渇いたりしたら、右クリックでおやつや水をあげてください"
            case .zhHans: return "\(name)饿了或渴了，就点右键喂零食和水吧"
            default: return "When \(name) is hungry or thirsty, right-click to give a snack or water."
            }
        case .work:
            switch language {
            case .ko: return "\(ko("을", "를")) 우클릭하면 언제든 켜고 끌 수 있어요"
            case .ja: return "\(name)を右クリックすると、いつでもオンとオフを切り替えられます"
            case .zhHans: return "右键点击\(name)，随时可以开启或关闭"
            default: return "Right-click \(name) to turn this on or off anytime."
            }
        case .outro:
            return ""
        }
    }

    // VoiceOver와 음성 명령에서 무대의 펫을 누르면 어떻게 되는지.
    var hint: String {
        switch self {
        case .pet: String(localized: "마우스로 펫 위를 좌우로 문지르면 쓰다듬어요. 다음 버튼으로 넘어갈 수도 있어요.")
        case .menu: String(localized: "마우스로 펫을 우클릭하면 메뉴가 열려요. 다음 버튼으로 넘어갈 수도 있어요.")
        case .work: String(localized: "아무 키나 누르면 펫이 함께 타이핑해요. 켜 두기나 나중에 버튼으로 넘어가요.")
        default: String(localized: "클릭하면 반겨 줘요")
        }
    }
}

struct PetGuideView: View {
    @EnvironmentObject private var store: PetStore
    @State private var step: GuideStep = .intro
    @State private var done: Set<GuideStep> = []
    // 단계를 마쳤을 때 펫이 하는 칭찬. 떠 있는 동안 다음 단계로 넘어가기를 기다린다.
    @State private var praise: String?
    @State private var fireworks = 0
    @State private var advancing: Task<Void, Never>?
    // 끌어서 옮기기 연출: 펫과 커서가 함께 좌우로 옮겨진다.
    @State private var dragX: CGFloat = 0
    @State private var lifted = false
    // 키보드에 반응하기 단계에서 누른 키. 무대의 펫이 이 횟수를 보고 같이 친다.
    @State private var keys = GuideKeys()
    // 우클릭 메뉴가 열려 있는 동안. 간식을 고르는 사이에 다음 단계로 넘어가지 않게 기다린다.
    @State private var menuOpen = false

    private static let stageSize = CGSize(width: 556, height: 250)
    private static let praises = [String(localized: "좋아요!"), String(localized: "잘했어요!"), String(localized: "헤헤, 좋아요")]

    var body: some View {
        ZStack {
            // 관리 창이 어두워진다. 뒤의 화면은 누를 수 없다.
            Color.black.opacity(0.62)
                .contentShape(Rectangle())
                .onTapGesture {}
                .accessibilityHidden(true)
            card
        }
        .onChange(of: store.guideEvent) { _, event in
            guard let event else { return }
            if event.action == .pet, step == .pet { complete(by: "action") }
        }
        .onChange(of: step) { _, next in
            let words = [next.title, next.detail(name: store.name)].filter { !$0.isEmpty }
            AccessibilityNotification.Announcement(words.joined(separator: " ")).post()
        }
        .onChange(of: step, initial: true) { _, now in
            if now == .work { keys.start() } else { keys.stop() }
        }
        .task(id: step) { await playDrag() }
        // 창을 닫으면 건너뛴 것으로 친다. 끝내기나 건너뛰기로 이미 끝났으면 아무것도 하지 않는다.
        .onDisappear {
            advancing?.cancel()
            keys.stop()
            store.endGuide(finished: false, step: step.rawValue, reason: "closed")
        }
    }

    private var card: some View {
        VStack(spacing: 0) {
            progress.frame(height: 12)
            Text(verbatim: step.title)
                .petFont(21, .semibold)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 22)
            let detail = step.detail(name: store.name)
            if !detail.isEmpty {
                Text(verbatim: detail)
                    .petFont(13.5).foregroundStyle(HabitatStyle.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
            stage.padding(.top, 28)
            buttons.padding(.top, 28)
        }
        .padding(.horizontal, 48).padding(.top, 40).padding(.bottom, 36)
        .frame(width: Self.stageSize.width + 96)
        .background(HabitatStyle.paper, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).stroke(.white.opacity(0.1), lineWidth: 1))
        .shadow(color: .black.opacity(0.4), radius: 30, y: 10)
        .animation(store.reducedMotion ? nil : .easeInOut(duration: 0.25), value: step)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityLabel("튜토리얼")
    }

    // 위쪽 단계 표시. 마친 단계에는 체크가 그려진다. 처음과 마지막 카드에는 두지 않는다.
    @ViewBuilder private var progress: some View {
        if step.isTask {
            HStack(spacing: 8) {
                ForEach(GuideStep.tasks) { item in
                    GuideMark(done: done.contains(item), current: item == step, reduced: store.reducedMotion)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("진행")
            .accessibilityValue(Text(String(localized: "\(GuideStep.tasks.count)단계 중 \(done.count)단계를 마쳤어요")))
        } else {
            Color.clear
        }
    }

    // 펫이 서는 무대. 누르면 인사, 좌우로 문지르면 쓰다듬기, 우클릭하면 바탕화면과 같은 메뉴다.
    private var stage: some View {
        ZStack {
            PetStageBackground(warm: false, cornerRadius: 22, glow: CGSize(width: 320, height: 54), card: true)
            ZStack {
                // 책상은 펫 발보다 앞으로 나와 말풍선과 겹치므로 그만큼 올린다.
                scene.offset(y: step == .work ? -20 : 0)
                GuideDemo(step: demoStep, reduced: store.reducedMotion, dragging: lifted)
                    .allowsHitTesting(false)
            }
            // 말풍선은 펫 발아래에 꼬리를 위로 두고 뜬다. 끌기 연출에서는 펫과 함께 옮겨진다.
            .overlay(alignment: .bottom) { bubble.padding(.bottom, 24) }
            .offset(x: dragX, y: lifted ? -10 : 0)
            // 폭죽은 펫 둘레에서 작게 한 번만 터진다.
            if !store.reducedMotion {
                PetFireworks(trigger: fireworks, light: true).frame(width: 280, height: 200)
            }
        }
        .frame(width: Self.stageSize.width, height: Self.stageSize.height)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onContinuousHover { phase in
            if case .active(let point) = phase { store.rub(x: point.x) }
        }
    }

    private var scene: some View {
        PetSceneView(modelID: store.modelID, color: store.sceneColor,
                     // 튜토리얼 동안은 졸거나 자지 않고 깨어 있는 모습으로 반응한다.
                     // 끌기 연출에서 들린 동안은 바탕화면과 같은 들림 자세로 목덜미를 잡힌 채 버둥거린다.
                     mood: lifted ? .held : store.mood == .happy ? .happy : .idle,
                     reducedMotion: store.reducedMotion, rare: store.current?.isRare ?? false,
                     petKey: store.current?.sceneKey, meal: store.meal,
                     onMealEnd: { store.finishMealOffDesktop($0) },
                     // 키보드에 반응하기 단계에서는 켜지 않았어도 책상을 펴 보여 준다. 시스템 전체의 키가 아니라 이 앱에 누른 키만 센다.
                     work: step == .work ? .desk : nil, keyCounter: { [keys] in keys.count },
                     petting: store.petting,
                     fit: (Self.stageSize.width / Self.stageSize.height, PetStore.stageFill(store.current?.shownStage) * 0.62),
                     // 간식과 물 주기 단계에서는 생각 풍선(고기, 물방울)을 직접 보여 준다. 단계를 마치면 그친다.
                     craving: step == .menu && !done.contains(.menu) ? demoCraving : [],
                     greets: store.greets, greetLevel: store.greetLevel,
                     displayOnly: true, crisp: true,
                     onRightClick: { event, view in openMenu(event, for: view) },
                     briskThoughts: true, outfits: store.sceneOutfits)
            .onTapGesture { store.greet() }
            .pointerStyle(.link)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: store.name))
            .accessibilityHint(Text(verbatim: step.hint))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { store.greet() }
    }

    private var demoCraving: [String] {
        [store.foods(.snack).first?.id, store.foods(.drink).first?.id].compactMap { $0 }
    }

    // 커서 연출은 칭찬하는 동안과 펫이 먹거나 쓰다듬어지는 동안에는 숨긴다.
    private var demoStep: GuideStep? {
        praise == nil && store.meal == nil && !store.petting ? step : nil
    }

    // 펫 아래 말풍선. 칭찬, 인사의 한마디, 단계의 말 순서로 보인다. 쓰다듬어지는 동안은 하트만 뜬다.
    @ViewBuilder private var bubble: some View {
        let text = praise ?? (store.greeting ? store.greetingLine : step.line)
        // 움직임 줄이기에서는 펫이 같이 치지 않으므로 키를 눌러 보라고 하지 않는다.
        let silent = step == .work && store.reducedMotion && praise == nil && !store.greeting
        if !store.petting, store.meal == nil, !lifted, !silent {
            SpeechBubble(text: text, tailUp: true)
                .id(text)
                .transition(store.reducedMotion ? .opacity : .scale(scale: 0.7, anchor: .top).combined(with: .opacity))
                .animation(store.reducedMotion ? nil : .spring(duration: 0.3, bounce: 0.45), value: text)
        }
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            if step != .outro {
                // 튜토리얼 전체를 끝낸다. Esc도 같다.
                Button("건너뛰기") { store.endGuide(finished: false, step: step.rawValue, reason: "skip") }
                    .buttonStyle(.plain).petPointer()
                    .petFont(13.5, .medium).foregroundStyle(HabitatStyle.secondary)
                    .padding(.horizontal, 6).frame(height: 36).contentShape(Rectangle())
                    .keyboardShortcut(.cancelAction)
                    .accessibilityHint("튜토리얼을 끝내요. Eolla 창 오른쪽 아래에서 다시 볼 수 있어요.")
            }
            Spacer(minLength: 0)
            switch step {
            case .intro:
                PetPrimaryButton(title: "시작하기", height: 36, padding: 22) { withAnimation { step = .pet } }
                    .fixedSize().keyboardShortcut(.defaultAction)
            case .outro:
                PetPrimaryButton(title: "끝내기", height: 36, padding: 22) { store.endGuide(finished: true, step: step.rawValue) }
                    .fixedSize().keyboardShortcut(.defaultAction)
            case .work where store.habitat.preferences.workDesk != true:
                // 켜 둘지 고른다. "아무 키"로 Return을 눌러도 넘어가지 않게 기본 단축키를 두지 않는다.
                softButton("나중에") { complete(by: keys.count > 0 ? "action" : "button") }
                PetPrimaryButton(title: "켜 두기", height: 36, padding: 22) { keepDesk(true) }
                    .fixedSize().disabled(advancing != nil)
            case .work:
                PetPrimaryButton(title: "다음", height: 36, padding: 22) { complete(by: keys.count > 0 ? "action" : "button") }
                    .fixedSize().disabled(advancing != nil)
            case _ where step.waitsForAction:
                // 먼저 해 보게 옅은 버튼으로 둔다. VoiceOver와 음성 명령으로는 이 버튼으로 넘어간다.
                softButton("다음") { complete(by: "button") }
                    .keyboardShortcut(.defaultAction)
            default:
                PetPrimaryButton(title: "다음", height: 36, padding: 22) { complete(by: "button") }
                    .fixedSize().disabled(advancing != nil).keyboardShortcut(.defaultAction)
            }
        }
    }

    private func softButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).petFont(13, .semibold).padding(.horizontal, 22).frame(height: 36).contentShape(Capsule())
        }
        .buttonStyle(.plain).petPointer().petGlass(in: Capsule())
        .disabled(advancing != nil)
    }

    // 키보드에 반응하기 단계에서 켜고 끈다. 켜면 단계를 마친다. 바탕화면의 책상은 튜토리얼이 끝난 뒤에 나온다.
    private func keepDesk(_ on: Bool) {
        store.setWorkDesk(on, from: "guide")
        if on { complete(by: keys.count > 0 ? "action" : "button") }
    }

    // 단계를 마쳤다: 폭죽, 체크, 칭찬, 폴짝. 1.3초 뒤에 다음 단계로 넘어간다.
    private func complete(by: String) {
        guard step.isTask, advancing == nil else { return }
        let finished = step
        withAnimation(store.reducedMotion ? nil : .easeOut(duration: 0.3)) { _ = done.insert(finished) }
        store.trackGuideStep(finished.rawValue, name: finished.name, by: by)
        fireworks += 1
        praise = Self.praises.filter { $0 != praise }.randomElement()
        store.guideHop()
        AccessibilityNotification.Announcement(String(localized: "좋아요, 다음 단계")).post()
        advancing = Task {
            try? await Task.sleep(for: .seconds(1.3))
            // 간식과 물 주기에서 메뉴를 고르는 동안과 먹이를 줬으면 다 먹을 때까지 이 단계에 머문다. 먹는 채로 넘어가면
            // 다음 단계의 책상과 말풍선이 먹기가 끝날 때까지 나오지 않아 한참 비어 보인다.
            while finished == .menu, menuOpen || store.meal != nil, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(0.2))
            }
            guard !Task.isCancelled else { return }
            praise = nil
            advancing = nil
            withAnimation { step = finished.next }
        }
    }

    // 바탕화면 펫과 같은 우클릭 메뉴(PetContextMenu). 간식을 주면 실제로 먹는다. 우클릭 단계에서는 메뉴를 연 것으로 마친다.
    private func openMenu(_ event: NSEvent, for view: NSView) {
        if step == .menu { complete(by: "action") }
        // 메뉴 항목의 target은 약한 참조라 메뉴가 닫힐 때까지 이 객체를 붙잡아 둔다(EOLLA-249).
        // 키보드에 반응하기 줄은 그 단계에서만 보인다.
        let menu = PetContextMenu(feed: { store.feed($0) }, useItem: { store.useMenuFood($0) }, hide: { store.updatePreferences { $0.visible = false } },
                                  work: step == .work ? { keepDesk($0) } : nil)
        menuOpen = true
        defer { menuOpen = false }
        withExtendedLifetime(menu) {
            menu.pop(snacks: store.foods(.snack), drink: store.foods(.drink).first, items: store.menuFoods, canFeed: store.canFeed,
                     working: step == .work ? store.habitat.preferences.workDesk == true : nil, with: event, for: view)
        }
    }

    // 끌어서 옮기기 연출. 커서가 펫을 집어 들고 옆으로 옮겨 내려놓기를 좌우로 되풀이한다. 움직임 줄이기에서는 하지 않는다.
    private func playDrag() async {
        guard step == .drag, !store.reducedMotion else {
            if dragX != 0 || lifted { withAnimation(.easeOut(duration: 0.25)) { dragX = 0; lifted = false } }
            return
        }
        var side: CGFloat = 1
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(0.9))
            guard !Task.isCancelled else { break }
            // 집어 들면 들림 자세로 바뀌어 버둥거린다. 잠깐 매달려 버둥댄 뒤 옮기고, 옮긴 자리에서 조금 더 매달렸다 내려놓는다.
            withAnimation(.easeOut(duration: 0.18)) { lifted = true }
            try? await Task.sleep(for: .seconds(0.6))
            guard !Task.isCancelled else { break }
            withAnimation(.easeInOut(duration: 1.1)) { dragX = side * 70 }
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { break }
            withAnimation(.spring(duration: 0.3, bounce: 0.4)) { lifted = false }
            side = -side
        }
        withAnimation(.easeOut(duration: 0.25)) { dragX = 0; lifted = false }
    }
}

// 키보드에 반응하기 단계에서 누른 키의 횟수. 어떤 키인지는 남기지 않고, 이 앱의 창에 누른 키만 센다.
// 시스템 전체의 횟수(TypingCounter)는 사용자가 켠 뒤에만 읽는다(App Store 심사 지침 2.5.14).
private final class GuideKeys {
    private(set) var count: UInt32 = 0
    private var monitor: Any?
    // Tab으로 버튼을 고르기 시작하면 그 뒤로는 키를 삼키지 않는다. Space로 버튼을 누를 수 있어야 한다.
    private var navigating = false

    func start() {
        guard monitor == nil else { return }
        count = 0
        navigating = false
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.modifierFlags.isDisjoint(with: [.command, .control, .option]),
                  // 디버그 창의 입력란처럼 글자를 쓰는 곳은 건드리지 않는다.
                  !(event.window?.firstResponder is NSTextView) else { return event }
            // Esc는 건너뛰기다.
            if event.keyCode == 53 { return event }
            if event.keyCode == 48 { self.navigating = true; return event }
            self.count &+= 1
            // 받을 곳이 없는 키를 그대로 넘기면 누를 때마다 경고음이 난다.
            return self.navigating ? event : nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

// 단계 표시의 작은 점 하나. 지금 단계는 옅은 테두리, 남은 단계는 작은 점이다.
// 마치면 안이 차고 체크가 샤라락 그려진다(움직임 줄이기에서는 바로 나타난다).
private struct GuideMark: View {
    let done: Bool
    let current: Bool
    let reduced: Bool
    @State private var drawn: CGFloat = 0

    var body: some View {
        ZStack {
            if done {
                Circle().fill(HabitatStyle.ink.opacity(0.85))
                CheckShape().trim(from: 0, to: drawn)
                    .stroke(Color.black.opacity(0.8), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            } else if current {
                Circle().stroke(HabitatStyle.ink.opacity(0.6), lineWidth: 1.2)
            } else {
                Circle().fill(.white.opacity(0.18)).frame(width: 5, height: 5)
            }
        }
        .frame(width: 12, height: 12)
        .onAppear { if done { drawn = 1 } }
        .onChange(of: done) { _, isDone in
            guard isDone else { drawn = 0; return }
            if reduced { drawn = 1 } else { withAnimation(.easeOut(duration: 0.45).delay(0.05)) { drawn = 1 } }
        }
    }
}

private struct CheckShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.29, y: rect.minY + rect.height * 0.53))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.44, y: rect.minY + rect.height * 0.68))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.72, y: rect.minY + rect.height * 0.36))
        return path
    }
}

// 할 일을 보여 주는 가짜 커서(작은 동그라미). 펫 몸 위에 둔다. 누르기는 동그라미가 작아지며 물결이 퍼지고,
// 쓰다듬기는 좌우로 샥샥샥 오가고, 우클릭은 같은 누르기를 금빛 물결로 보여 준다.
// 움직임 줄이기에서는 멈춘 그림으로 둔다. 자기 상태만 바꾸므로 펫 장면을 다시 그리지 않는다.
private struct GuideDemo: View {
    let step: GuideStep?
    let reduced: Bool
    var dragging = false
    @State private var pressed = false
    // 누를 때마다 하나씩 늘어 커서 끝에서 물결이 퍼진다(ClickRipple).
    @State private var clicks = 0
    @State private var sweep: CGFloat = 0

    var body: some View {
        ZStack {
            switch step {
            case .pet:
                GuideCursor().offset(x: sweep * 34)
            case .drag:
                // 바탕화면에서 집어 들 때처럼 목덜미(머리 위쪽)를 잡는다. 들리면 펫이 그 아래에 매달려 버둥거린다.
                GuideCursor(pressed: dragging).offset(x: -16, y: -52)
            case .menu:
                // 우클릭은 금빛 물결로 왼쪽 클릭과 구별한다.
                GuideCursor(pressed: pressed, clicks: clicks, tint: HabitatStyle.gold)
            default:
                EmptyView()
            }
        }
        // 커서 끝이 펫 몸 가운데쯤 오게 한다.
        .offset(x: 12, y: 30)
        .transition(.opacity)
        .animation(.easeOut(duration: 0.2), value: step)
        .accessibilityHidden(true)
        .task(id: step) { await play() }
    }

    private func play() async {
        pressed = false
        sweep = 0
        guard !reduced, let step else { return }
        switch step {
        case .menu:
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(0.9))
                guard !Task.isCancelled else { return }
                withAnimation(.easeIn(duration: 0.1)) { pressed = true }
                clicks += 1
                try? await Task.sleep(for: .seconds(0.24))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.2)) { pressed = false }
            }
        case .pet:
            while !Task.isCancelled {
                for _ in 0..<6 {
                    withAnimation(.easeInOut(duration: 0.2)) { sweep = sweep > 0 ? -1 : 1 }
                    try? await Task.sleep(for: .seconds(0.2))
                    guard !Task.isCancelled else { return }
                }
                withAnimation(.easeOut(duration: 0.2)) { sweep = 0 }
                try? await Task.sleep(for: .seconds(0.8))
            }
        default:
            break
        }
    }
}

// 가짜 커서. 화살표나 마우스 그림 대신 동그라미 하나다(사용자 결정, 2026-11-25).
// 유리 렌즈처럼: 옅은 빛이 도는 안쪽, 왼쪽 위에서 빛을 받는 테두리와 반사광, 가운데 작은 점, 은은한 바깥 빛.
// 누르면 통통 튀듯 줄어들고 가운데 점이 빛나며 물결이 퍼진다. 가운데가 예전 화살표 끝 자리에 오도록 옮겨 둔다.
private struct GuideCursor: View {
    var pressed = false
    var clicks = 0
    var tint: Color = .white

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [tint.opacity(0.3), .clear], center: .center, startRadius: 8, endRadius: 24))
                .frame(width: 48, height: 48)
                .opacity(pressed ? 1 : 0.55)
            Circle()
                .fill(RadialGradient(colors: [.white.opacity(0.4), .white.opacity(0.1)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 17))
                .overlay(Circle().strokeBorder(LinearGradient(colors: [.white, .white.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.4))
                .overlay(alignment: .topLeading) {
                    Ellipse().fill(.white.opacity(0.8))
                        .frame(width: 8, height: 3.5)
                        .rotationEffect(.degrees(-38))
                        .blur(radius: 0.5)
                        .offset(x: 5, y: 6)
                }
                .frame(width: 28, height: 28)
                .shadow(color: .black.opacity(0.32), radius: 6, y: 2)
            Circle().fill(.white)
                .frame(width: 5, height: 5)
                .shadow(color: tint, radius: pressed ? 4 : 0)
                .scaleEffect(pressed ? 1.5 : 1)
        }
        .scaleEffect(pressed ? 0.82 : 1)
        .animation(.spring(duration: 0.28, bounce: 0.5), value: pressed)
        .background { ClickRipple(trigger: clicks, tint: tint).frame(width: 0, height: 0) }
        .offset(x: -6, y: -9)
    }
}

// 클릭 물결. 누르는 순간 끝에 빛이 번쩍하고, 고리 둘이 조금씩 어긋나 바깥으로 퍼지며 사라진다.
// 예전에는 얇은 고리가 커졌다가 손을 떼면 도로 작아져 눌렀다는 느낌이 없었다(사용자 의견, 2026-11-25).
private struct ClickRipple: View {
    let trigger: Int
    var tint: Color

    private struct Wave {
        var scale: CGFloat = 0.2
        var opacity: Double = 0
    }

    var body: some View {
        ZStack {
            // 누른 자리의 짧은 빛.
            Circle().fill(tint)
                .frame(width: 22, height: 22)
                .blur(radius: 3)
                .keyframeAnimator(initialValue: Wave(), trigger: trigger) { content, wave in
                    content.scaleEffect(wave.scale).opacity(wave.opacity)
                } keyframes: { _ in
                    KeyframeTrack(\.scale) {
                        LinearKeyframe(0.3, duration: 0.01)
                        CubicKeyframe(1, duration: 0.22)
                    }
                    KeyframeTrack(\.opacity) {
                        LinearKeyframe(0.55, duration: 0.01)
                        LinearKeyframe(0, duration: 0.26)
                    }
                }
            ring(delay: 0, reach: 1, width: 1.6, strength: 0.95)
            ring(delay: 0.1, reach: 0.72, width: 1.1, strength: 0.6)
        }
        .shadow(color: .black.opacity(0.35), radius: 1.5)
        .allowsHitTesting(false)
    }

    private func ring(delay: Double, reach: CGFloat, width: CGFloat, strength: Double) -> some View {
        Circle().stroke(tint, lineWidth: width)
            .frame(width: 56, height: 56)
            .keyframeAnimator(initialValue: Wave(), trigger: trigger) { content, wave in
                content.scaleEffect(wave.scale).opacity(wave.opacity)
            } keyframes: { _ in
                // 늦게 시작하는 고리의 기다림(delay)은 첫 키프레임 길이에 합친다. 그동안 투명도가 0이라 모습은 같다.
                // 기다림을 따로 두면 첫 고리(delay 0)가 길이 0인 키프레임이 되어 macOS 15에서 크기가 NaN이 되고 AppKit이 앱을 멈췄다
                // (setFrameTransform의 유한값 검사, EOLLA-211). 아주 짧은 길이(0.001초)로 피하는 것보다 키프레임을 하나 줄이는 편이 안전하다.
                KeyframeTrack(\.scale) {
                    LinearKeyframe(0.15, duration: 0.01 + delay)
                    CubicKeyframe(reach * 0.75, duration: 0.18)
                    CubicKeyframe(reach, duration: 0.34)
                }
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(0, duration: 0.01 + delay)
                    LinearKeyframe(strength, duration: 0.06)
                    LinearKeyframe(strength * 0.8, duration: 0.14)
                    LinearKeyframe(0, duration: 0.32)
                }
            }
    }
}

#Preview {
    PetGuideView()
        .environmentObject(PetStore(defaults: UserDefaults(suiteName: "preview.guide")!, startTimer: false))
        .frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height)
        .background(HabitatStyle.paper)
}
