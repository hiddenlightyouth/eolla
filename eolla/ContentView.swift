import SwiftUI
import WeatherKit
import IOKit.hid

struct HabitatStyle {
    static let ink = Color(red: 0.93, green: 0.93, blue: 0.92)
    static let secondary = Color(red: 0.70, green: 0.71, blue: 0.71)
    static let muted = Color(red: 0.63, green: 0.65, blue: 0.65)
    static let green = Color(red: 0.66, green: 0.76, blue: 0.65)
    static let paper = Color(red: 0.08, green: 0.09, blue: 0.10)
    static let gold = Color(red: 0.93, green: 0.76, blue: 0.39)
    // 되돌리기 같은 초기화 동작에만 쓰는 붉은색.
    static let danger = Color(red: 0.95, green: 0.42, blue: 0.40)
    // 관리 창의 처음 크기이자 가장 작은 크기. 메뉴 막대와 Dock을 뺀 자리가 이보다 낮은 화면에서는 높이만 그만큼 낮춘다(PetWindowFit, EOLLA-371). 종족이 늘어 도감이 비좁아져 850x610에서 키웠다(사용자 결정, 2026-11-14).
    // 창은 이보다 크게 늘릴 수 있고, 늘리면 무대의 펫이 함께 커진다.
    static let window = CGSize(width: 1000, height: 700)
    // 낮은 화면에서 줄이는 한계. 튜토리얼 카드(약 530)가 잘리지 않는 높이다.
    static let lowestHeight: CGFloat = 560
    static func minHeight(in room: CGFloat) -> CGFloat { min(window.height, max(lowestHeight, room.rounded(.down))) }
    // 창을 만들기 전에 어림하는 높이. 창이 생기면 PetWindowFit이 그 창의 제목 막대와 화면으로 다시 정한다.
    static var startHeight: CGFloat {
        guard let room = NSScreen.main?.visibleFrame.height else { return window.height }
        return minHeight(in: room - NSWindow.frameRect(forContentRect: .zero, styleMask: .titled).height)
    }
}

// feedback은 피드백 보내기(EOLLA-213). 설정이나 메뉴 막대에서 연다.
// items는 아이템(치장, EOLLA-292). events는 관리자 페이지에서 만든 이벤트(EOLLA-338).
enum PetHomePage { case settings, collection, shop, pets, feedback, items, events, notices }

struct ContentView: View {
    @EnvironmentObject private var store: PetStore
    // 설정, 도감, 상점, 내 펫, 아이템, 이벤트는 따로 작은 창을 띄우지 않고 이 창 전체에 펼친다(사용자 결정, 2026-11-12).
    private var page: PetHomePage? {
        get { store.homePage }
        nonmutating set { store.homePage = newValue }
    }
    @ObservedObject private var update = AppUpdate.shared
    @State private var editingName = false
    @FocusState private var nameFocused: Bool
    // 이름을 고치는 동안 입력란 바깥을 누르는지 지켜본다(EOLLA-232).
    @State private var outsideClickMonitor: Any?
    // 피드백 화면을 닫으면 연 곳으로 돌아간다(설정에서 열었으면 설정, 메뉴 막대에서 열었으면 첫 화면).
    @State private var feedbackReturn: PetHomePage?
    // 관리 창이 화면에 보이는지. 보이지 않는 동안은 유리 효과를 만들지 않는다(petGlass, EOLLA-268).
    @State private var windowVisible = true
    // 창의 가장 작은 높이. 보통 700이고 낮은 화면에서만 줄어든다(PetWindowFit).
    @State private var minHeight = HabitatStyle.startHeight

    var body: some View {
        ZStack {
            if store.current == nil {
                PetOnboardingView().transition(.opacity)
            } else {
                // 창 전체가 무대다(Wallspace의 첫 화면 구도). 펫은 오른쪽에 크게 서고, 이름과 동작은 왼쪽 아래에 모은다.
                ZStack(alignment: .bottomLeading) {
                    // 창을 늘리면 무대도 같은 비율로 커진다. 왼쪽 글 묶음(444까지)은 그대로 두고 남은 자리의 가운데에 선다.
                    GeometryReader { proxy in
                        // 1000x700에서 1배다. 낮은 화면에서 창이 700보다 낮으면 무대도 줄여 위아래가 잘리지 않게 한다(EOLLA-371).
                        let scale = max(0.7, min((proxy.size.width - 460) / Self.stageSize.width, (proxy.size.height - 140) / Self.stageSize.height))
                        habitat(scale: scale).frame(maxWidth: .infinity, maxHeight: .infinity)
                            .padding(.leading, 444).padding(.trailing, 16).padding(.top, 36)
                    }
                    introduction.frame(width: 320).padding(.leading, 40).padding(.bottom, 48)
                }
                // 함께한 시간, 이름, 상태는 왼쪽 위에 둔다. 이름이 화면에서 가장 큰 글자다(사용자 결정, 2026-11-14).
                .overlay(alignment: .topLeading) { identity.frame(width: 420, alignment: .leading).padding(.leading, 40).padding(.top, 52) }
                .overlay(alignment: .top) { header }
                .overlay(alignment: .bottomTrailing) { links }
                .overlay(alignment: .topTrailing) {
                    if store.doorEgg != nil, store.hasRoom { newEggNotice.padding(.trailing, 40).padding(.top, 72).transition(.opacity) }
                }
                // 다른 화면을 펼친 동안에도 펫 장면은 그대로 두고 가리기만 한다(다시 만들면 동작이 처음부터 시작된다).
                .opacity(page == nil ? 1 : 0).allowsHitTesting(page == nil).accessibilityHidden(page != nil || store.guide != nil)
                .transition(.opacity)
            }
            if let page {
                Group {
                    switch page {
                    case .settings: PetSettingsView { self.page = nil }
                    case .collection: PetCollectionView(onShop: { self.page = .shop }) { self.page = nil }
                    case .shop: PetShopView { self.page = nil }
                    case .pets: PetMyPetsView { self.page = nil }
                    case .items: PetItemsView { self.page = nil }
                    case .events: PetEventsView { self.page = nil }
                    case .notices: PetNoticesView { self.page = nil }
                    case .feedback: PetFeedbackView { self.page = feedbackReturn }
                    }
                }
                .transition(.opacity)
            }
            // 펫 다루는 법 튜토리얼(EOLLA-46). 창 전체를 어둡게 덮는다.
            if store.guide != nil, store.current != nil {
                PetGuideView().transition(.opacity).zIndex(1)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: page)
        .onChange(of: store.homePage) { previous, next in
            if next == .feedback, previous != .feedback { feedbackReturn = previous }
        }
        .animation(store.reducedMotion ? nil : .easeInOut(duration: 0.35), value: store.guide != nil)
        // 분양하거나 재설정해 화면이 바뀔 때 천천히 번갈아 나타난다.
        .animation(.easeInOut(duration: 0.9), value: store.current == nil)
        .foregroundStyle(HabitatStyle.ink)
        // 창이 닫혀 있는 동안 새로 생긴 유리 버튼은 Tahoe 26에서 글자가 뒤집혀 그려졌다(EOLLA-268). 창이 보일 때만 유리 효과를 만든다.
        .environment(\.petGlassVisible, windowVisible)
        .background { PetWindowVisibility(visible: $windowVisible) }
        .background { HabitatSurface() }
        .containerBackground(.clear, for: .window)
        .preferredColorScheme(.dark)
        .frame(minWidth: HabitatStyle.window.width, maxWidth: .infinity, minHeight: minHeight, maxHeight: .infinity)
        .background { PetWindowFit(minHeight: $minHeight) }
    }

    // 위쪽 줄: 오른쪽에 둥근 유리 버튼(내 펫, 아이템, 도감, 이벤트, 상점, 설정, 공유). 도움말은 뺐다(사용자 결정, 2026-11-17).
    // 이벤트 화면은 2026-11-18에 뺐다가 관리자 페이지에서 만든 이벤트를 보여 주도록 되살렸다(EOLLA-338). 로고와 앱 이름은 두지 않는다(사용자 결정, 2026-11-12). 온보딩에는 이 줄이 없다.
    private var header: some View {
        HStack(spacing: 10) {
            Spacer()
            // App Store에 새 버전이 있으면 버튼 줄 왼쪽에 업데이트 버튼이 나온다(AppUpdate). 금빛 기호로 눈에 띄게 한다.
            if let version = update.available {
                Button { update.openStore(from: "home") } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "arrow.down.circle.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(HabitatStyle.gold)
                        Text("업데이트 준비됨").petFont(13, .semibold)
                    }
                    .padding(.horizontal, 16).frame(height: 40).contentShape(Capsule())
                }
                .buttonStyle(.plain).petPointer().petGlass(in: Capsule())
                // 테두리에 금빛이 한 바퀴씩 돈다(사용자 요청, 2026-12-01). 움직임 줄이기면 멈춘 금빛 테두리다. 다른 화면을 펼친 동안은 멈춘다.
                .overlay { UpdateShineBorder(animated: !store.reducedMotion && page == nil) }
                .help(Text("새 버전 \(version) 업데이트"))
                .accessibilityLabel(Text("새 버전 \(version) 업데이트"))
                .accessibilityInputLabels([Text("업데이트 준비됨"), Text("업데이트")])
                .transition(.opacity)
            }
            HStack(spacing: 8) {
                PetHeaderButton("pawprint", "내 펫") { page = .pets }
                // 아이템(치장, EOLLA-292). 펫에게 입힐 아이템을 고르고 크게 미리 본다.
                PetHeaderButton("tshirt", "아이템") { page = .items }
                PetHeaderButton("square.grid.2x2", "도감") { page = .collection }
                // 이벤트(EOLLA-338). 열린 이벤트가 없어도 늘 두어 날짜에 따라 숨는 기능으로 보이지 않게 한다(심사, docs/app-review.md).
                EventsHeaderButton { page = .events }
                // 1.0은 앱 내 구입 없이 내므로 상점 버튼을 숨긴다(BreedShop.enabled, 사용자 결정 2026-11-18).
                // 상점 상태는 이 작은 뷰만 지켜본다. 관리 창 전체가 결제 상태가 바뀔 때마다 다시 그려지지 않게 한다.
                ShopHeaderButton { PetHeaderButton("bag", "상점") { page = .shop } }
                PetHeaderButton("slider.horizontal.3", "설정") { page = .settings }
                shareButton
            }
        }
        .padding(.horizontal, 40).padding(.top, 20)
    }

    // 버튼 줄 맨 오른쪽의 둥근 공유 버튼(사용자 요청, 2026-11-17). Eolla 홈페이지 주소를 macOS 공유 메뉴로 보낸다.
    // 할 일: App Store에 출시하면 공유 주소를 App Store의 이 앱 페이지(https://apps.apple.com/app/id<앱 번호>)로 바꾼다(사용자 결정, 2026-11-17).
    private var shareButton: some View {
        ShareLink(item: Self.homepage,
                  subject: Text("Eolla"),
                  message: Text("바탕화면에서 함께 자라는 펫, Eolla")) {
            Image(systemName: "square.and.arrow.up").font(.system(size: 14, weight: .semibold))
                .frame(width: 40, height: 40).contentShape(Circle())
        }
        .buttonStyle(.plain).petPointer().petGlass(in: Circle())
        .help("공유하기").accessibilityLabel("공유하기")
        .accessibilityInputLabels([Text("공유하기"), Text("공유")])
    }

    // 앱 언어와 같은 언어의 소개 페이지(PetContent.site).
    static var homepage: URL { PetContent.site() }
    static let developerPage = URL(string: "https://hidly.dev/")!

    // 오른쪽 아래 구석의 작은 글자 링크(사용자 요청, 2026-11-17). 펫보다 눈에 띄지 않게 옅은 글자로 둔다.
    // 공식 홈페이지와 튜토리얼이다(EOLLA-46, 2026-11-27에 "튜토리얼 다시 보기"를 "튜토리얼"로 줄임). 개발자 소개는 설정 맨 아래로 옮겼다. 튜토리얼은 알이면 숨긴다.
    private var links: some View {
        HStack(spacing: 18) {
            // 공지사항(EOLLA-339). 안 읽은 새 공지가 있으면 앞에 금빛 점을 찍는다.
            NoticesLink { page = .notices }
            Link("공식 홈페이지", destination: Self.homepage).petPointer()
            // 피드백 보내기(EOLLA-213). 위쪽 버튼 줄에 두었다가 너무 커서 이 작은 글자 링크로 옮겼다(사용자 요청, 2026-11-30).
            // 설정의 피드백 카드도 그대로 둔다.
            Button("피드백") { page = .feedback }
                .buttonStyle(.plain).petPointer()
                .accessibilityInputLabels([Text("피드백"), Text("피드백 보내기")])
            if store.current?.stage != .egg {
                Button("튜토리얼") { store.beginGuide(.replay) }
                    .buttonStyle(.plain).petPointer()
                    .accessibilityInputLabels([Text("튜토리얼"), Text("튜토리얼 다시 보기")])
            }
        }
        .petFont(12, .medium).foregroundStyle(HabitatStyle.muted)
        .padding(.trailing, 40).padding(.bottom, 24)
    }


    // 오른쪽 무대. 메뉴 막대와 같은 옅은 카드와 바닥 빛(PetStageBackground)이고, 단계마다 펫이 차지하는 높이를 키운다.
    private func habitat(scale: CGFloat) -> some View {
        ZStack {
            PetStageBackground(warm: store.isEggWaiting || store.hatching || store.growthMoment != nil, cornerRadius: 28, glow: CGSize(width: 340 * scale, height: 60 * scale), card: false)
            LivingPetView(modelID: store.modelID, color: store.sceneColor,
                          rare: store.current?.isRare ?? false, calm: store.reducedMotion,
                          egg: store.eggPhase, paused: page != nil || store.guide != nil,
                          crisp: true,
                          fit: (Self.stageSize.width / Self.stageSize.height, PetStore.stageFill(store.current?.shownStage) * 0.92),
                          outfits: store.sceneOutfits,
                          onEggTap: { store.greet() })
                // VoiceOver와 음성 명령에서는 무대의 펫이 누를 수 있는 버튼 하나다. 누르면 화면을 누른 것과 같다.
                .accessibilityLabel(Text(store.name))
                .accessibilityHint(store.isEggWaiting ? Text("클릭하면 알이 깨어나요") : Text("클릭하면 반겨 줘요"))
        }
        .frame(width: Self.stageSize.width * scale, height: Self.stageSize.height * scale)
    }

    // 1000x700 창에서의 무대 크기. 왼쪽 글 묶음(40에서 360)의 유리 버튼과 겹치지 않는 폭이다. 겹치면 유리가 장면이 그려질 때마다 다시 합성된다.
    private static let stageSize = CGSize(width: 540, height: 560)

    // 왼쪽 위 글 묶음. 함께한 시간(작게), 이름(크게), 지금 상태(기호와 짧은 낱말) 순서다.
    // 함께한 시간은 기록일 뿐이라 크게 두지 않는다. 주인공은 펫과 이름이다.
    private var identity: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 알일 때는 함께한 시간이 흐르지 않는다. 알 상태는 이름 밑 표시가 알려 주므로 이 줄을 숨긴다.
            if let pet = store.current, pet.stage != .egg {
                TimelineView(.periodic(from: .now, by: 60)) { timeline in
                    Text(PetStore.togetherLabel(since: store.current?.togetherSince ?? timeline.date, now: timeline.date))
                        .petFont(13.5, .semibold).monospacedDigit()
                        .foregroundStyle(HabitatStyle.muted)
                }
                .padding(.bottom, 8)
            }
            nameField
            if let percent = store.current?.intimacyPercent { PetIntimacyLine(percent: percent).padding(.top, 14) }
            PetStatusTags(tags: store.statusTags).padding(.top, store.current?.stage == .egg ? 12 : 16)
        }
        // 부화나 자람처럼 화면을 보지 않으면 놓치는 순간은 VoiceOver가 소리 내어 알린다.
        .onChange(of: store.growthMoment) { _, moment in
            guard moment != nil else { return }
            AccessibilityNotification.Announcement(store.statusLine).post()
        }
    }

    // 왼쪽 아래 묶음. 돌봄 게이지, 상태에 맞는 동작, 숨기기 순서다.
    private var introduction: some View {
        VStack(alignment: .leading, spacing: 0) {
            if store.current?.stage != .egg {
                // 수치는 매초 발행하지 않으므로 1분마다 다시 읽는다. 먹이를 주면 저장소가 바뀌어 바로 갱신된다.
                TimelineView(.periodic(from: .now, by: 60)) { _ in
                    VStack(spacing: 10) {
                        PetNeedGauge(title: "포만감", symbol: "fork.knife", percent: store.fullnessPercent)
                        PetNeedGauge(title: "수분", symbol: "drop.fill", percent: store.hydrationPercent)
                    }
                }
            }
            VStack(spacing: 12) {
                actions
                PetSoftButton(title: store.isVisible ? "잠시 숨기기" : "다시 보이기", symbol: store.isVisible ? "moon" : "sun.max", height: 40) {
                    store.updatePreferences { $0.visible.toggle() }
                }
                .disabled(store.storageMessage != nil)
            }
            .padding(.top, 24)
            if let message = store.storageMessage {
                Text(message).petFont(12).foregroundStyle(HabitatStyle.muted).padding(.top, 12)
            }
        }
    }

    // 새 알이 찾아왔을 때(문 앞 알)만 오른쪽 위 버튼 줄 아래에 뜨는 알약. 그 알의 색으로 그리고 takeDoorEgg로 데려온다(EOLLA-251).
    // 전에는 왼쪽 아래 동작 밑에 제목과 두세 줄 설명이 있는 칸이었는데, 말이 많고 눈에 덜 띈다는 의견으로 제목과 버튼만 남겼다(사용자 결정, 2026-12-01).
    // 지금 펫이 어디로 가는지는 받은 뒤 내 펫 화면에 보인다. 누르면 확인 없이 바로 데려온다(2026-11-17).
    // 무대 위로 내려오지 않게 한 줄 높이로 둔다. 세로 카드는 가장 작은 창에서 키 큰 어른(코기, 메인쿤)의 귀와 닿았다.
    // 자라는 펫이 셋이면 알이 오지 않고(EOLLA-45), 남아 있어도 받을 수 없으니 숨긴다.
    // 좌우 여백은 알약 높이에서 버튼 높이를 뺀 절반(15)으로 맞춰, 알과 버튼이 알약 끝에서 위아래와 같은 거리에 놓인다(EOLLA-278).
    // 알 그림은 46pt 칸 가운데 약 25pt만 차지해서, 칸 폭으로 자리를 잡으면 왼쪽 여백이 오른쪽의 두 배 넘게 보였다.
    // 그래서 그림은 46pt로 그리되 자리는 알 폭(26pt)만큼만 잡는다. 칸 양옆의 빈 곳은 투명해 알약 밖으로 넘쳐도 보이지 않는다.
    private var newEggNotice: some View {
        HStack(spacing: 12) {
            PetPortrait(modelID: "egg", color: store.doorEgg?.sceneColor ?? PetPalette.defaultID)
                .frame(width: 46, height: 44)
                .frame(width: 26)
                .accessibilityHidden(true)
            Text("새 알이 도착했어요").petFont(14, .semibold).lineLimit(1)
            // 꼬마일 때 찾아온 알도 받을 수 있게 문 앞 알을 데려오는 길(takeDoorEgg)로 받는다. adopt는 어른일 때만 받는다.
            PetPrimaryButton(title: "알 받기", height: 30, padding: 16) { store.takeDoorEgg() }.fixedSize()
        }
        .padding(.horizontal, 15).padding(.vertical, 8)
        .petGlass(in: Capsule())
        // 무대의 어두운 바탕에서 알약 끝이 묻히지 않게 옅은 테두리를 한 번 더 두른다(사용자 요청, 2026-12-01).
        .overlay { Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 1) }
        .accessibilityElement(children: .contain)
    }

    // 메뉴 막대와 같은 규칙: 상태마다 주요 동작은 하나다.
    @ViewBuilder private var actions: some View {
        if store.isEggWaiting || store.hatching {
            PetPrimaryButton(title: "깨우기", symbol: "hand.tap", height: 40) { store.greet() }.disabled(store.hatching)
        } else if store.modelID == "egg" {
            PetPrimaryButton(title: "쓰다듬기", symbol: "hand.raised", height: 40) { store.greet() }
        } else {
            PetCareRow(store: store, height: 40)
        }
    }
}

// 이름 밑의 상태 표시. 기호와 캡슐 없이 펫이 하는 짧은 말 한 줄이다(사용자 문구와 결정, 2026-11-27, EOLLA-155).
// 상태가 여럿이면 PetStore.statusTags가 맨 앞 하나만 준다. 여러 줄로 쌓던 것은 너무 많이 떠서 뺐다.
// 부화와 자람처럼 놓치면 아쉬운 순간(bright)만 밝은 글자로 두고 나머지는 옅게 둔다.
struct PetStatusTags: View {
    let tags: [PetStatusTag]

    var body: some View {
        Text(verbatim: tags.first?.title ?? "")
            .foregroundStyle(tags.first?.bright == true ? HabitatStyle.ink : HabitatStyle.secondary)
            .petFont(15, .semibold)
            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            .contentTransition(.opacity)
            .animation(.easeInOut(duration: 0.25), value: tags)
            .accessibilityLabel("상태")
            .accessibilityValue(Text(verbatim: tags.first?.title ?? ""))
    }
}

// 게임의 체력 막대처럼 열 칸으로 나눈 돌봄 게이지. 가득 찬 상태에서 시간이 지나면 줄고, 간식이나 물을 주면 다시 찬다.
// 기호에 배경을 두지 않고 색도 넣지 않는다(사용자 결정, 2026-11-14). 화면의 다른 곳처럼 무채색이고 기호와 이름으로 구분한다.
struct PetNeedGauge: View {
    let title: LocalizedStringKey
    let symbol: String
    let percent: Int

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(HabitatStyle.secondary)
                .frame(width: 18)
            // 영어 이름(Fullness)이 한국어보다 길어 이름 칸을 넓힌다. 두 줄로 꺾이지 않게 한 줄로 둔다.
            Text(title).petFont(12.5, .semibold).foregroundStyle(HabitatStyle.ink).lineLimit(1)
                .frame(width: PetFont.system ? 60 : 46, alignment: .leading)
            HStack(spacing: 3) {
                ForEach(0..<10, id: \.self) { index in
                    // 마지막 칸은 남은 만큼만 채운다.
                    let fill = min(1, max(0, Double(percent) / 10 - Double(index)))
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous).fill(.white.opacity(0.08))
                        .overlay(alignment: .leading) {
                            GeometryReader { proxy in
                                RoundedRectangle(cornerRadius: 2.5, style: .continuous).fill(HabitatStyle.ink).frame(width: proxy.size.width * fill)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 2.5, style: .continuous))
                }
            }
            .frame(height: 9)
            Text(verbatim: "\(percent)%").petFont(12.5, .semibold).monospacedDigit()
                .foregroundStyle(HabitatStyle.secondary)
                .frame(width: 40, alignment: .trailing)
        }
        .animation(.easeOut(duration: 0.35), value: percent)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title).accessibilityValue(Text(verbatim: "\(percent)%"))
    }
}

// 펫이 없을 때의 첫 화면. 알 도착, 다 자란 모습 미리 보기, iCloud 보관 동의, 이름 짓기를 "다음"으로 넘긴다.
struct PetOnboardingView: View {
    @EnvironmentObject private var store: PetStore
    @State private var step = 0
    // 한 단계 안에서 펫, 제목, 본문, 다음 버튼 순서로 하나씩 나타난다.
    @State private var reveal = 0
    @State private var floating = false
    @State private var species = ""
    // 색도 종처럼 분양 순간에 정해지고 바꿀 수 없다. 온보딩의 알부터 그 색으로 보인다.
    @State private var color = PetPalette.defaultID
    @State private var name = ""
    @State private var keepInCloud = false
    // 첫 알을 받기 전에 iCloud의 기존 기록을 기다리는 중(EOLLA-282). 빈 계정은 알림이 오지 않으므로 잠시 뒤 "알 받기"를 보인다.
    @State private var waitingForCloud = false
    @State private var canSkipCloudWait = false
    // 로그인 시 자동 실행은 온보딩에서 물어 고른 사람만 등록한다(App Store 심사 2.4.5, 사용자 결정 2026-11-17).
    @State private var launchAtLogin = false
    @State private var sequence: Task<Void, Never>?
    @FocusState private var nameFocused: Bool
    // 첫 만남은 보여 주기보다 만지게 한다(연출 1번, 2026-11-17 사용자 결정). 알은 단계가 바뀌어도 사라지지 않고,
    // 포인터 쪽으로 몸을 기울이며, 누르거나 이름을 칠 때 콩닥 뛴다.
    @State private var eggShown = false
    @State private var eggRect = CGRect.zero
    @State private var lean = CGPoint.zero
    @State private var heartbeats = 0

    private var calm: Bool { store.reducedMotion }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            // 다 자란 모습은 미리 보여 주지 않는다. 자라면서 알아가는 것이 가장 큰 놀라움이다.
            PetSceneView(modelID: "egg", color: PetRecord.paintName(species: species, color: color), mood: step == 0 && reveal >= 3 ? .happy : .idle, reducedMotion: calm, closeUp: true, lean: lean, heartbeats: heartbeats)
                .frame(width: 320, height: 264)
                .contentShape(Rectangle())
                .onTapGesture { heartbeats += 1 }
                .petPointer()
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("onboarding")) } action: { eggRect = $0 }
                // 메뉴 막대와 관리 창의 무대처럼 바닥에 옅은 빛을 깐다.
                .background(alignment: .bottom) {
                    Ellipse().fill(RadialGradient(colors: [.white.opacity(0.08), .clear], center: .center, startRadius: 0, endRadius: 110))
                        .frame(width: 220, height: 36).padding(.bottom, 14)
                }
                .opacity(eggShown ? 1 : 0)
                .scaleEffect(eggShown || calm ? 1 : 0.96)
                // 알은 처음에 한 번 내려앉고, 단계가 바뀌어도 그 자리에 남는다.
                .offset(y: eggShown || calm ? 0 : -72)
                .offset(y: calm ? 0 : (floating ? -5 : 5))
                .accessibilityLabel("작은 점무늬 알")
            Text(waitingForCloud ? "iCloud에서 펫을 불러오는 중이에요" : title)
                .petFont(26, .bold).lineSpacing(4).multilineTextAlignment(.center)
                .frame(height: 80)
                .accessibilityAddTraits(.isHeader)
                .modifier(Reveal(shown: reveal >= 2, calm: calm))
            Group {
                if waitingForCloud {
                    Text(store.cloudStatus).petFont(14).foregroundStyle(HabitatStyle.secondary)
                } else if step == Self.nameStep {
                    // 이름 입력: 옅은 캡슐 안에 가운데 정렬 이름과, 오른쪽 안쪽에 다른 이름을 뽑는 주사위.
                    ZStack(alignment: .trailing) {
                        TextField("이름", text: $name)
                            .textFieldStyle(.plain).multilineTextAlignment(.center)
                            .petFont(18, .semibold)
                            .padding(.horizontal, 44).frame(width: 260, height: 46)
                            .focused($nameFocused)
                            .onChange(of: name) { old, value in
                                name = String(value.prefix(PetStore.nameLimit))
                                // 이름을 칠 때마다 알이 콩닥 반응한다.
                                if value != old { heartbeats += 1 }
                            }
                            .accessibilityLabel("펫 이름")
                        Button { withAnimation(.easeInOut(duration: 0.25)) { name = PetStore.randomNames.randomElement()! } } label: {
                            Image(systemName: "dice").font(.system(size: 15)).foregroundStyle(HabitatStyle.secondary).frame(width: 34, height: 34).contentShape(Circle())
                        }
                        .buttonStyle(.plain).petPointer().padding(.trailing, 6).help("다른 이름").accessibilityLabel("다른 이름")
                    }
                    .background(.white.opacity(0.07), in: Capsule())
                } else {
                    Text(detail)
                        .petFont(14).lineSpacing(6).multilineTextAlignment(.center)
                        .foregroundStyle(HabitatStyle.secondary)
                }
            }
            .frame(height: 64, alignment: .top)
            .modifier(Reveal(shown: reveal >= 3, calm: calm))
            Group {
                if let message = store.storageMessage {
                    Text(message).petFont(12).foregroundStyle(HabitatStyle.muted)
                } else if waitingForCloud {
                    HStack(spacing: 10) {
                        PetSoftButton(title: "이 Mac에만", symbol: "laptopcomputer", height: 40) {
                            keepInCloud = false
                            finish()
                        }
                        if canSkipCloudWait && !store.cloudBlocked {
                            PetPrimaryButton(title: "알 받기", height: 40) {
                                store.skipFirstCloudWait()
                                receiveFirstEgg()
                            }
                            .keyboardShortcut(.defaultAction)
                        } else {
                            PetPrimaryButton(title: "다시 시도", height: 40) { store.syncCloudNow() }
                        }
                    }
                    .frame(width: 340)
                } else if step == 1 {
                    HStack(spacing: 10) {
                        PetSoftButton(title: "이 Mac에만", symbol: "laptopcomputer", height: 40) { keepInCloud = false; go(to: 2) }
                        PetPrimaryButton(title: "iCloud와 동기화", symbol: "icloud", height: 40) { keepInCloud = true; go(to: 2) }.keyboardShortcut(.defaultAction)
                    }
                    // 영어 "Back Up to iCloud"가 버튼 끝에 닿아서 넓혔다(2026-11-18).
                    .frame(width: 340).disabled(reveal < 4)
                } else if step == 2 {
                    HStack(spacing: 10) {
                        PetSoftButton(title: "직접 열게요", symbol: "hand.point.up.left", height: 40) { launchAtLogin = false; go(to: 3) }
                        PetPrimaryButton(title: "자동으로 시작", symbol: "power", height: 40) { launchAtLogin = true; go(to: 3) }.keyboardShortcut(.defaultAction)
                    }
                    .frame(width: 320).disabled(reveal < 4)
                } else if step == Self.statisticsStep {
                    // 두 답을 같은 모양으로 두고 어느 쪽도 기본 단축키로 고르지 않는다. 한쪽을 권하지 않기 위해서다(EOLLA-38).
                    HStack(spacing: 10) {
                        PetSoftButton(title: "보내지 않기", symbol: "xmark", height: 40) { chooseStatistics(false) }
                        PetSoftButton(title: "보내기", symbol: "paperplane", height: 40) { chooseStatistics(true) }
                    }
                    .frame(width: 320).disabled(reveal < 4)
                } else {
                    PetPrimaryButton(title: step == Self.nameStep ? "시작하기" : "계속", height: 40) { step == Self.nameStep ? finish() : go(to: step + 1) }
                        .frame(width: 200).keyboardShortcut(.defaultAction)
                        .disabled(reveal < 4)
                }
            }
            .frame(height: 44)
            .modifier(Reveal(shown: reveal >= 4, calm: calm))
            // 지금 몇 번째 단계인지 알려 주는 점. 버튼 바로 밑에 붙어 버튼에 가려 보였다(사용자 지적, 2026-11-18). 떼어 둔다.
            HStack(spacing: 6) {
                ForEach(Self.steps, id: \.self) { index in
                    Capsule().fill(index == step ? HabitatStyle.ink : HabitatStyle.ink.opacity(0.2)).frame(width: index == step ? 16 : 6, height: 6)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: step)
            .padding(.top, 20)
            .accessibilityHidden(true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.bottom, 24)
        // 창 어디에 포인터가 있든 알이 그쪽으로 몸을 기울인다. 포인터가 창을 떠나면 바로 선다.
        .coordinateSpace(.named("onboarding"))
        .onContinuousHover(coordinateSpace: .named("onboarding")) { phase in
            guard !calm, eggRect.width > 0 else { return }
            switch phase {
            case .active(let point):
                let clamp: (CGFloat) -> CGFloat = { max(-1, min(1, $0)) }
                let next = CGPoint(x: clamp((point.x - eggRect.midX) / 320), y: clamp((point.y - eggRect.midY) / 260))
                // 조금 움직일 때마다 바꾸면 이름 입력 중에도 화면 전체가 다시 계산된다. 눈에 띄는 만큼 움직였을 때만 바꾼다(알은 그 사이를 부드럽게 따라간다).
                if abs(next.x - lean.x) + abs(next.y - lean.y) > 0.06 { lean = next }
            case .ended:
                lean = .zero
            }
        }
        .onAppear {
            // 첫 알은 무료 품종이다. 사지 않은 유료 품종은 adopt가 받지 않아 미리 보인 알 색과 어긋난다.
            species = store.drawSpecies(allowPaid: false)
            color = PetContent.randomColor(species: species)
            name = PetStore.randomNames.randomElement()!
            if !calm { withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { floating = true } }
            sequence = Task { await appear() }
            PetAnalytics.shared.log("tutorial_begin")
        }
        .onChange(of: store.awaitingFirstCloudRecord) {
            if waitingForCloud && !store.awaitingFirstCloudRecord && store.current == nil { receiveFirstEgg() }
        }
        .onDisappear {
            sequence?.cancel()
            if waitingForCloud && store.current != nil { completeRestored() }
        }
    }

    // 알 도착, iCloud, 로그인 시 자동 실행, 사용 통계, 이름 순서다. 이름이 마지막 단계다.
    // 사용 통계 단계는 Firebase가 들어 있는 빌드에서만 보인다(PetAnalytics.isAvailable).
    private static let statisticsStep = 3
    private static let nameStep = 4
    private static var steps: [Int] { (0...nameStep).filter { $0 != statisticsStep || PetAnalytics.isAvailable } }

    private var title: LocalizedStringKey {
        switch step {
        case 0: "알이 도착했어요"
        case 1: "iCloud와 동기화할까요?"
        case 2: "로그인할 때 함께 시작할까요?"
        case Self.statisticsStep: "사용 통계를 보낼까요?"
        default: "이름을 지어 주세요"
        }
    }

    private var detail: LocalizedStringKey {
        switch step {
        case 0: "안에서 작은 기척이 느껴져요\nEolla를 켜 두는 동안 자라요."
        case 2: "로그인하면 Eolla가 저절로 열려 펫이 바로 바탕화면에 나와요.\n설정에서 언제든 바꿀 수 있어요."
        case Self.statisticsStep: "켜 둔 시간, 쓰는 기능, 오류를 익명으로 개발팀에 보내요.\n설정에서 언제든 바꿀 수 있어요."
        default: "다른 Mac에서도 이어서 키울 수 있어요.\n설정에서 언제든 바꿀 수 있어요."
        }
    }

    // 펫, 제목, 본문, 다음 버튼을 차례로 드러낸다.
    private func appear() async {
        for stage in 1...4 {
            guard !Task.isCancelled else { return }
            let arriving = step == 0 && stage == 1 && !calm
            withAnimation(arriving ? .spring(response: 0.7, dampingFraction: 0.55) : .easeOut(duration: stage == 1 ? 1.1 : 0.8)) {
                reveal = stage
                if stage == 1 { eggShown = true }
            }
            // 알 도착에서는 제목을 읽을 틈을 둔 뒤 기척 문구와 알의 움직임이 함께 나온다.
            let pause = stage == 1 ? 0.7 : step == 0 && stage == 2 ? 1.4 : step == 0 && stage == 3 ? 1.0 : 0.4
            try? await Task.sleep(for: .seconds(pause))
        }
        if step == Self.nameStep { nameFocused = true }
    }

    // 사용 통계는 이 단계에서 "보내기"를 고른 사람만 켠다(App Store 심사 지침 5.1.1(ii), EOLLA-38).
    // 고른 즉시 저장한다. "보내기"를 고르면 이때 처음으로 Firebase를 설정하고, 그 전의 온보딩 이벤트는 버려진다.
    private func chooseStatistics(_ send: Bool) {
        PetAnalytics.shared.setEnabled(send)
        go(to: Self.nameStep)
    }

    // 지금 단계를 모두 지운 뒤 다음 단계를 드러낸다. 모델은 보이지 않는 사이에 바뀐다.
    // Firebase가 없는 빌드에서는 사용 통계 단계를 건너뛴다.
    private func go(to requested: Int) {
        let next = requested == Self.statisticsStep && !PetAnalytics.isAvailable ? Self.nameStep : requested
        sequence?.cancel()
        sequence = Task {
            withAnimation(.easeIn(duration: 0.45)) { reveal = 0 }
            try? await Task.sleep(for: .seconds(0.5))
            guard !Task.isCancelled else { return }
            PetAnalytics.shared.log("onboarding_step", ["step": next, "cloud_choice": next == 2 ? (keepInCloud ? "icloud" : "this_mac") : "none",
                                                        "login_choice": next == 3 ? (launchAtLogin ? "on" : "off") : "none"])
            step = next
            try? await Task.sleep(for: .seconds(0.1))
            await appear()
        }
    }

    // iCloud를 고르면 기존 기록이 내려오기 전에는 알을 받지 않는다(EOLLA-282). 기존 친구가 내려오면 그 친구로 온보딩을 마친다.
    private func finish() {
        nameFocused = false
        if launchAtLogin { LaunchAtLogin.shared.setEnabled(true) }
        store.setCloudSync(keepInCloud)
        guard store.awaitingFirstCloudRecord else { receiveFirstEgg(); return }
        waitingForCloud = true
        canSkipCloudWait = false
        store.syncCloudNow()
        sequence?.cancel()
        sequence = Task {
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.3)) { canSkipCloudWait = true }
        }
    }

    private func receiveFirstEgg() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        sequence?.cancel()
        sequence = Task {
            withAnimation(.easeIn(duration: 0.6)) { reveal = 0; eggShown = false }
            try? await Task.sleep(for: .seconds(0.65))
            waitingForCloud = false
            store.adopt(species: species, color: color, name: trimmed.isEmpty ? nil : trimmed, firstOnly: true)
            // 받지 못했으면(저장할 수 없거나 아직 기다려야 하면) 화면을 되돌린다.
            guard store.current != nil else {
                waitingForCloud = store.awaitingFirstCloudRecord
                withAnimation(.easeOut(duration: 0.4)) { reveal = 4; eggShown = true }
                return
            }
            logComplete()
            // 바탕화면 구석에 나타난 알이 한 번 콩닥해 어디에 왔는지 알린다.
            try? await Task.sleep(for: .seconds(0.8))
            store.welcome()
        }
    }

    // iCloud에서 기존 친구가 내려와 온보딩 화면이 닫힐 때 부른다. 새 알을 받지 않았으므로 콩닥 연출은 하지 않는다.
    private func completeRestored() {
        waitingForCloud = false
        logComplete()
    }

    private func logComplete() {
        PetAnalytics.shared.log("tutorial_complete", ["cloud_sync": keepInCloud, "launch_at_login": launchAtLogin, "name_empty": name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty])
    }
}

// 아래에서 떠오르며 또렷해지는 등장 효과. 움직임 줄이기에서는 투명도만 바꾼다.
private struct Reveal: ViewModifier {
    let shown: Bool
    let calm: Bool
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .blur(radius: shown || calm ? 0 : 6)
            .offset(y: shown || calm ? 0 : 10)
    }
}

extension ContentView {
    // 평소에는 글자로 보이고 연필을 누를 때만 입력란이 된다. 창을 열자마자 커서가 잡히지 않게 한다.
    private var nameField: some View {
        HStack(spacing: 8) {
            if editingName {
                TextField("이름", text: Binding(get: { store.name }, set: { store.setName($0) }))
                    .textFieldStyle(.plain).focused($nameFocused)
                    .onSubmit { finishNaming() }
                    .onChange(of: nameFocused) { _, focused in if !focused { finishNaming() } }
                    // 입력란이 막 생긴 순간에는 아직 창의 입력 대상이 될 수 없어 바로 잡으면 커서가 오지 않았다(다시 눌러야 했다).
                    // 한 박자 뒤에 잡아서 연필을 한 번만 눌러도 바로 쓸 수 있게 한다.
                    .task {
                        try? await Task.sleep(for: .milliseconds(60))
                        nameFocused = true
                    }
                    // macOS에서는 빈 곳을 눌러도 입력란이 커서를 놓지 않는다. 바깥을 누르면 Enter처럼 저장하고 끝낸다(EOLLA-232).
                    .onAppear { watchOutsideClicks() }
                    .onDisappear { stopWatchingOutsideClicks() }
                    .accessibilityLabel("펫 이름")
            } else {
                Text(store.name).lineLimit(1).accessibilityAddTraits(.isHeader)
                Button { editingName = true } label: {
                    Image(systemName: "pencil").font(.system(size: 16)).foregroundStyle(HabitatStyle.muted).frame(width: 28, height: 28)
                }
                .buttonStyle(.plain).petPointer().help("이름 바꾸기").accessibilityLabel("이름 바꾸기")
            }
        }
        .petFont(48, .bold).frame(height: 60)
    }

    private func finishNaming() {
        guard editingName else { return }
        let trimmed = store.name.trimmingCharacters(in: .whitespacesAndNewlines)
        // 비워 두면 새 이름을 다시 뽑는다.
        store.setName(trimmed.isEmpty ? PetStore.randomNames.randomElement()! : trimmed, finished: true)
        editingName = false
    }

    // 창 안의 마우스 누름을 먼저 본다. 글 입력란이 아닌 곳이면 이름을 저장하고, 누른 동작(버튼, 펫 쓰다듬기)은 그대로 이어진다.
    private func watchOutsideClicks() {
        stopWatchingOutsideClicks()
        outsideClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            guard let content = event.window?.contentView else { return event }
            let point = content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow
            let hit = content.hitTest(point)
            if !(hit is NSTextField || hit is NSTextView) {
                Task { @MainActor in finishNaming() }
            }
            return event
        }
    }

    private func stopWatchingOutsideClicks() {
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
    }
}

struct PetSettingsView: View {
    static let version: String = {
        let info = Bundle.main.infoDictionary
        return "Eolla \(info?["CFBundleShortVersionString"] as? String ?? "") (\(info?["CFBundleVersion"] as? String ?? ""))"
    }()
    @EnvironmentObject private var store: PetStore
    @ObservedObject private var launchAtLogin = LaunchAtLogin.shared
    @ObservedObject private var careNotifications = PetCareNotifications.shared
    @ObservedObject private var push = PetPush.shared
    @ObservedObject private var update = AppUpdate.shared
    @ObservedObject private var shop = BreedShop.shared
    @ObservedObject private var analytics = PetAnalytics.shared
    var onClose: () -> Void = {}
    @State private var confirmingAbandon = false
    @State private var restoring = false
    @State private var restoreResult: LocalizedStringKey?
    @State private var language = AppLanguage.chosen
    @State private var confirmingRelaunch = false
    // 입력 모니터링을 허용했는지, 시스템 창으로 물을 수 있는지. 시스템 설정에서 바꾸고 돌아오면 다시 본다.
    @State private var typingAllowed = true
    @State private var typingAskable = false
    @State private var weatherMark: URL?
    @State private var weatherLegal = URL(string: "https://weatherkit.apple.com/legal-attribution.html")!
    // 처리방침과 약관도 앱 언어의 페이지를 연다. 번역본에는 영어 원문이 우선한다는 머리말이 있다(eolla-intro).
    static var privacyPolicy: URL { PetContent.site("privacy/") }
    static var terms: URL { PetContent.site("terms/") }

    // 행: 왼쪽에 제목과 설명, 오른쪽 끝에 조작. 카드 안에서 같은 높이 리듬으로 쌓인다.
    // privacy를 주면 설명 밑에 "개인 정보 보호에 관하여" 버튼을 두고, 누르면 그 글을 작은 창으로 보여 준다.
    private func row<Trailing: View>(_ title: LocalizedStringKey, detail: LocalizedStringKey? = nil, privacy: LocalizedStringKey? = nil, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).petFont(15, .medium)
                if let detail { Text(detail).petFont(13).foregroundStyle(HabitatStyle.muted).fixedSize(horizontal: false, vertical: true) }
                if let privacy { PrivacyNoteButton(message: privacy) }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 22).padding(.vertical, 20)
    }

    // 제목은 화면에서 숨기고(행 왼쪽에 이미 있다) VoiceOver와 음성 명령에서 부르는 이름으로만 쓴다.
    private func toggle(_ title: LocalizedStringKey, _ isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn).labelsHidden().toggleStyle(.switch).petPointer()
    }

    // 묶음 카드: 옅은 바탕에 행 사이를 가는 선으로 나눈다.
    // 안쪽은 왼쪽 정렬이다. 가운데 정렬이던 때는 폭을 채우지 않는 안내 글(알림 거절 안내)이 카드 가운데로 밀려 보였다(EOLLA-267).
    private func card<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).petFont(13, .semibold).foregroundStyle(HabitatStyle.muted).padding(.leading, 6)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) { content() }
                .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private var line: some View { Rectangle().fill(.white.opacity(0.06)).frame(height: 1).padding(.leading, 22) }

    private func refreshTyping() {
        typingAllowed = TypingCounter.access == kIOHIDAccessTypeGranted
        typingAskable = TypingCounter.canAsk
    }

    // 입력 모니터링 안내(EOLLA-416). 키보드에 반응하기를 켰는데 허용하지 않았을 때만 보인다. 허용하지 않아도 펫은 함께 친다.
    // 위치 안내와 같이 허용을 권하지 않는 말로 둔다(App Store 심사 5.1.1(iv)).
    private var typingNotice: some View {
        HStack(spacing: 12) {
            Image(systemName: "keyboard").font(.system(size: 14, weight: .medium)).foregroundStyle(HabitatStyle.secondary)
                .frame(width: 36, height: 36)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text("입력 모니터링이 꺼져 있습니다").petFont(13.5, .medium).foregroundStyle(HabitatStyle.ink)
                Text("키를 누르는 순간에 맞춰 함께 치는 데 사용합니다. 꺼져 있어도 펫이 조금 늦게 함께 칩니다. 시스템 설정의 개인정보 보호 및 보안, 입력 모니터링에서 바꿀 수 있습니다.")
                    .petFont(12).foregroundStyle(HabitatStyle.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            PetPrimaryButton(title: typingAskable ? "계속" : "입력 모니터링 열기", height: 32, padding: 16) { store.requestTyping(); refreshTyping() }
                .frame(minWidth: 128).fixedSize()
        }
        .padding(12)
        .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 22).padding(.top, -6).padding(.bottom, 20)
    }

    // 위치 권한 안내. 왜 위치를 쓰는지 알려 주고, 버튼 하나로 시스템 창이나 시스템 설정으로 데려다준다.
    // 거절한 상태면 시스템 설정의 위치 서비스를 열고, 아직 답하지 않았으면 시스템 창을 다시 띄운다(PetStore.requestLocation).
    // 버튼과 문구는 허용을 권하지 않는 중립적인 말로 둔다. "권한 허용하기"(Allow Access)가 App Store 심사 5.1.1(iv)로 반려됐다(EOLLA-38).
    private func locationNotice(denied: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: denied ? "location.slash" : "location").font(.system(size: 14, weight: .medium)).foregroundStyle(HabitatStyle.secondary)
                .frame(width: 36, height: 36)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(denied ? "위치 권한이 꺼져 있습니다" : "위치 권한을 기다리고 있습니다").petFont(13.5, .medium).foregroundStyle(HabitatStyle.ink)
                Text(denied ? "날씨에 반응하려면 시스템 설정의 개인정보 보호 및 보안, 위치 서비스에서 켤 수 있습니다." : "날씨에 반응하는 데 대략적인 위치를 사용합니다. 시스템 창이 보이지 않으면 계속을 클릭해 다시 띄울 수 있습니다.")
                    .petFont(12).foregroundStyle(HabitatStyle.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            // 폭을 128로 묶었더니 영어 "Open Location Settings"가 두 줄로 꺾여 잘렸다. 글자에 맞춰 넓어지고 128보다 좁아지지 않는다(2026-11-18).
            PetPrimaryButton(title: denied ? "위치 설정 열기" : "계속", height: 32, padding: 16) { store.requestLocation() }
                .frame(minWidth: 128).fixedSize()
        }
        .padding(12)
        .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 22).padding(.top, -6).padding(.bottom, 20)
    }

    // 날씨 반응: 토글, 지금 상태, Apple 날씨 출처 표시(WeatherKit 필수).
    private var weather: some View {
        VStack(alignment: .leading, spacing: 0) {
            row("날씨에 반응하기") {
                toggle("날씨에 반응하기", Binding(get: { store.habitat.preferences.weather != false }, set: { store.setWeather($0) }))
            }
            if store.habitat.preferences.weather != false {
                if store.weatherAccess == .denied || store.weatherAccess == .asking {
                    locationNotice(denied: store.weatherAccess == .denied)
                }
                VStack(alignment: .leading, spacing: 6) {
                    if store.weatherAccess == .failed {
                        HStack(spacing: 8) {
                            Text("지금은 날씨를 받지 못하고 있습니다")
                            Button("다시 시도") { store.requestLocation() }.buttonStyle(.link).petPointer()
                        }
                    }
                    HStack(spacing: 6) {
                        if let weatherMark {
                            AsyncImage(url: weatherMark) { image in image.resizable().scaledToFit() } placeholder: { Text(verbatim: "\u{F8FF} Weather") }
                                .frame(height: 11)
                                .accessibilityLabel(Text(verbatim: "Apple Weather"))
                        } else {
                            Text(verbatim: "\u{F8FF} Weather").petFont(11, .medium)
                        }
                        Link("데이터 출처", destination: weatherLegal).petPointer().petFont(11)
                    }
                }
                .petFont(13).foregroundStyle(HabitatStyle.muted)
                .padding(.horizontal, 22).padding(.top, -8).padding(.bottom, 20)
                .task {
                    guard let attribution = try? await WeatherService.shared.attribution else { return }
                    weatherMark = attribution.combinedMarkDarkURL
                    weatherLegal = attribution.legalPageURL
                }
            }
        }
    }

    // 언어: 고르면 저장하고, 지금 화면 언어와 다르면 다시 열지 묻는다(나중에 열어도 그때 적용된다).
    private var languageRow: some View {
        let pending = language.resolved != AppLanguage.running
        return row("언어", detail: pending ? "다시 열면 바뀝니다" : nil) {
            Picker("언어", selection: Binding(get: { language }, set: { next in
                language = next
                next.save()
                if next.resolved != AppLanguage.running { confirmingRelaunch = true }
            })) {
                ForEach(AppLanguage.allCases) { option in Text(verbatim: option.title).tag(option) }
            }
            .labelsHidden().pickerStyle(.menu).fixedSize().petPointer()
        }
        .confirmationDialog("언어를 바꾸려면 Eolla를 다시 열어야 합니다", isPresented: $confirmingRelaunch, titleVisibility: .visible) {
            Button("지금 다시 열기") { AppLanguage.relaunch(saving: store) }
            Button("나중에", role: .cancel) {}
        } message: { Text("펫과 성장 기록은 그대로입니다.") }
    }

    private var launchAtLoginRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            row("로그인 시 자동 실행", detail: "로그인하면 Eolla가 자동으로 실행됩니다.") {
                toggle("로그인 시 자동 실행", Binding(get: { launchAtLogin.isOn }, set: { launchAtLogin.setEnabled($0) }))
            }
            if launchAtLogin.needsApproval || launchAtLogin.failed {
                VStack(alignment: .leading, spacing: 8) {
                    if launchAtLogin.needsApproval {
                        Text("자동 실행을 쓰려면 시스템 설정의 로그인 항목에서 Eolla를 켤 수 있습니다.")
                    } else {
                        Text("자동 실행 설정을 바꾸지 못했습니다. 다시 시도하거나 로그인 항목을 확인해 주세요.")
                    }
                    Button("로그인 항목 열기") { launchAtLogin.openSettings() }.buttonStyle(.link).petPointer()
                }
                .petFont(13).foregroundStyle(HabitatStyle.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 22).padding(.bottom, 20)
            }
        }
    }

    var body: some View {
        settings
    }

    // 설정은 무채색 카드 넷으로 묶고, 되돌릴 수 없는 다시 시작하기는 맨 아래 따로 둔다.
    private var settings: some View {
        PetPage(title: "설정", width: 640, onClose: onClose) {
        VStack(alignment: .leading, spacing: 36) {
            card("로그인") {
                launchAtLoginRow
            }
            card("모습") {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("크기").petFont(15, .medium)
                        // 버튼을 넣었다 뺐다 하지 않고 늘 자리에 두고 숨기기만 한다. 슬라이더(AppKit 뷰)를 끄는 도중에
                        // 같은 줄의 뷰 구성이 바뀌면 TestFlight 빌드에서 창의 제약 갱신 예외로 앱이 꺼졌다(2026-11-14 충돌 기록).
                        let resized = abs(store.habitat.preferences.size - 1) > 0.001
                        Button("초기화") { store.updatePreferences { $0.size = 1 } }
                            .buttonStyle(.plain).petPointer().petFont(12, .medium).foregroundStyle(HabitatStyle.danger)
                            .opacity(resized ? 1 : 0).disabled(!resized).accessibilityHidden(!resized)
                        Spacer()
                        Text("\(Int(store.habitat.preferences.size * 100))%").petFont(14).monospacedDigit().foregroundStyle(HabitatStyle.muted)
                    }
                    // 슬라이더 양 끝의 작은 발자국과 큰 발자국(사용자 요청, 2026-11-17). 꾸밈이라 VoiceOver에서는 숨긴다.
                    HStack(spacing: 10) {
                        Image(systemName: "pawprint.fill").font(.system(size: 9)).foregroundStyle(HabitatStyle.muted).accessibilityHidden(true)
                        Slider(value: Binding(get: { store.habitat.preferences.size }, set: { value in store.updatePreferences { $0.size = value } }), in: PetPreferences.sizeRange).tint(HabitatStyle.ink)
                            .accessibilityLabel("펫 크기")
                            .accessibilityValue(Text(verbatim: "\(Int(store.habitat.preferences.size * 100))%"))
                        Image(systemName: "pawprint.fill").font(.system(size: 15)).foregroundStyle(HabitatStyle.muted).accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, 22).padding(.vertical, 20)
                line
                row("움직임 줄이기") {
                    toggle("움직임 줄이기", Binding(get: { store.habitat.preferences.reducedMotion }, set: { value in store.updatePreferences { $0.reducedMotion = value } }))
                }
                line
                row("화면 캡처 시 펫 숨기기") {
                    toggle("화면 캡처 시 펫 숨기기", Binding(get: { store.habitat.preferences.hideInShares == true }, set: { value in store.updatePreferences { $0.hideInShares = value } }))
                }
                line
                // 키 입력 횟수를 센다는 것을 켜기 전에 알 수 있게 설명과 "개인 정보 보호에 관하여"를 둔다(App Store 심사 지침 2.5.14, EOLLA-38).
                row("키보드에 반응하기", detail: "켜면 펫이 책상을 펴고, 키를 누를 때마다 함께 타이핑합니다.", privacy: "키를 누른 횟수만 세며, 어떤 키를 눌렀는지는 읽지도 보내지도 않습니다.") {
                    toggle("키보드에 반응하기", Binding(get: { store.habitat.preferences.workDesk == true }, set: { store.setWorkDesk($0, from: "settings"); refreshTyping() }))
                }
                if store.habitat.preferences.workDesk == true, !typingAllowed { typingNotice }
                line
                languageRow
            }
            card("바깥 세상") {
                weather
            }
            card("알림") {
                row("돌봄 알림") {
                    toggle("돌봄 알림", Binding(get: { store.habitat.preferences.careReminders != false }, set: { enabled in
                        if enabled {
                            Task {
                                let granted = await careNotifications.authorize()
                                store.setCareReminders(granted)
                            }
                        } else { store.setCareReminders(false) }
                    })).disabled(careNotifications.requesting)
                }
                line
                row("간식 알림 간격") {
                    Picker("간식 알림 간격", selection: Binding(get: { store.snackReminderHours }, set: { value in
                        store.updatePreferences { $0.snackReminderHours = value }
                    })) {
                        ForEach([2, 4, 6, 8], id: \.self) { hours in Text("\(hours)시간").tag(hours) }
                    }.labelsHidden().fixedSize().petPointer()
                }
                line
                row("물 알림 간격") {
                    Picker("물 알림 간격", selection: Binding(get: { store.waterReminderHours }, set: { value in
                        store.updatePreferences { $0.waterReminderHours = value }
                    })) {
                        ForEach([1, 2, 4, 6], id: \.self) { hours in Text("\(hours)시간").tag(hours) }
                    }.labelsHidden().fixedSize().petPointer()
                }
                if careNotifications.denied {
                    // 거절한 사람에게는 시스템 설정으로 가는 길만 둔다. 허용을 권하는 말은 쓰지 않는다(EOLLA-38).
                    VStack(alignment: .leading, spacing: 8) {
                        Text("돌봄 알림을 받으려면 시스템 설정의 알림에서 켤 수 있습니다")
                        Button("알림 설정 열기") { careNotifications.openSettings() }.buttonStyle(.link).petPointer()
                    }
                    .petFont(13).foregroundStyle(HabitatStyle.secondary)
                    .padding(.horizontal, 22).padding(.bottom, 20)
                } else if careNotifications.failed {
                    Text("알림을 설정하지 못했습니다. 다시 시도해 주세요")
                        .petFont(13).foregroundStyle(HabitatStyle.secondary)
                        .padding(.horizontal, 22).padding(.bottom, 20)
                }
                line
                // 선물 푸시(PetPush)를 앱 안에서 끌 수 있게 둔다(App Store 심사 지침 4.5.4, EOLLA-346). 무엇이 오는지 설명을 같이 적는다.
                row("선물 알림", detail: "선물이 도착하면 알려 줍니다.") {
                    toggle("선물 알림", Binding(get: { push.alertsEnabled }, set: { enabled in
                        push.alertsEnabled = enabled
                        // 알림 권한을 아직 답하지 않았으면 켤 때 묻는다.
                        if enabled { Task { await careNotifications.authorizeIfNeeded(); await push.sync() } }
                    }))
                }
                line
                // App Store 새 버전을 시스템 알림으로 알린다(AppUpdate, EOLLA-234). 끄면 관리 창 위쪽, 메뉴 막대, 이 화면 맨 아래 표시만 남는다.
                // 설명 문구는 뺐다(사용자 결정, 2026-12-03, EOLLA-266).
                row("업데이트 알림") {
                    toggle("업데이트 알림", $update.alertsEnabled)
                }
            }
            // 피드백 보내기(EOLLA-213). 누르면 관리 창 전체에 피드백 화면을 펼치고, 닫으면 설정으로 돌아온다.
            card("피드백") {
                row("피드백 보내기", detail: "불편한 점이나 바라는 점을 Eolla 개발팀에 보냅니다.") {
                    Button("보내기") { store.homePage = .feedback }.petPointer()
                        .accessibilityLabel(Text("피드백 보내기"))
                        .accessibilityInputLabels([Text("보내기"), Text("피드백 보내기")])
                }
            }
            // 개인정보: 사용 통계(PetAnalytics, Firebase가 들어 있는 빌드에서만)와 개인정보 처리방침, 이용약관 링크.
            // 처리방침은 앱 안에서 쉽게 찾을 수 있어야 한다(App Store 심사 지침 5.1.1(i), 사용자 결정 2026-11-17).
            card("개인정보") {
                if PetAnalytics.isAvailable {
                    row("사용 통계 보내기", detail: "앱을 켜 둔 시간, 쓰는 기능, 오류를 익명으로 Eolla 개발팀에 보냅니다.") {
                        toggle("사용 통계 보내기", Binding(get: { analytics.enabled }, set: { analytics.setEnabled($0) }))
                    }
                    line
                }
                HStack(spacing: 16) {
                    Link("개인정보 처리방침", destination: Self.privacyPolicy).petPointer()
                    Link("이용약관", destination: Self.terms).petPointer()
                    Spacer(minLength: 0)
                }
                .petFont(13)
                .padding(.horizontal, 22).padding(.vertical, 16)
            }
            card("동기화") {
                row("iCloud와 동기화하기", detail: "지금까지 키운 펫과 정보를 이 Mac과 iCloud에 저장합니다") {
                    toggle("iCloud와 동기화하기", Binding(get: { store.cloudSync }, set: { store.setCloudSync($0) }))
                }
                line
                if store.cloudSync {
                    row("동기화 상태", detail: store.cloudStatus) {
                        Button(store.cloudSyncFailed ? "다시 시도" : "지금 동기화") { store.syncCloudNow() }.petPointer()
                    }
                    line
                }
                row("펫을 잃어버렸어요", detail: "펫을 현재 화면의 오른쪽 아래로 불러옵니다") {
                    Button("불러오기") { store.desktop?.resetPosition() }.petPointer().disabled(store.current == nil)
                }
                // 앱 심사에 필요한 구매 복원(상점에도 있다). 다른 Mac에서 산 유료 품종을 불러온다.
                // 상점이 꺼진 1.0에서는 살 것이 없으므로 숨긴다(BreedShop.enabled).
                if shop.isOpen {
                    line
                    row("구입 복원", detail: restoreResult ?? "구입 내역을 복원합니다") {
                        Button {
                            restoring = true
                            Task {
                                let done = await BreedShop.shared.restore()
                                restoreResult = done ? "구입 내역을 복원했습니다" : "구입 내역을 불러오지 못했습니다. 잠시 뒤에 다시 시도해 주세요."
                                restoring = false
                            }
                        } label: {
                            HStack(spacing: 5) {
                                if restoring { ProgressView().controlSize(.mini) }
                                Text("복원")
                            }
                        }
                        .petPointer().disabled(restoring)
                    }
                }
            }
            // 이 Mac과 백업의 펫 기록을 모두 지우는 버튼이라 붉은 글자로 둔다(EOLLA-181). 옅은 회색이던 때는 무엇이 사라지는지 보이지 않았다.
            Button("재설정", role: .destructive) { confirmingAbandon = true }
                .buttonStyle(.plain).petPointer().petFont(14, .medium).foregroundStyle(HabitatStyle.danger)
                .frame(maxWidth: .infinity).disabled(store.current == nil)
            // 앱 버전. 숨은 동작은 두지 않는다(App Store 심사 지침 2.3.1, DebugAccess).
            Text(verbatim: Self.version)
                .petFont(11).foregroundStyle(HabitatStyle.muted)
                .frame(maxWidth: .infinity)
            // 개발자 소개. 관리 창 오른쪽 아래에 있던 것을 옮겼다(EOLLA-46).
            Link("개발자 소개", destination: ContentView.developerPage).petPointer()
                .petFont(12, .medium).foregroundStyle(HabitatStyle.muted)
                .frame(maxWidth: .infinity).padding(.top, -24)
            if let version = update.available {
                HStack(spacing: 8) {
                    Text("새 버전이 나왔습니다 (\(version))").foregroundStyle(HabitatStyle.secondary)
                    Button("업데이트") { update.openStore(from: "settings") }.buttonStyle(.link).petPointer()
                }
                .petFont(12.5).frame(maxWidth: .infinity).padding(.top, -24)
            }
        }
        }
        .onAppear { launchAtLogin.refresh(); refreshTyping() }
        .task { await careNotifications.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            launchAtLogin.refresh()
            refreshTyping()
            Task { await careNotifications.refresh() }
        }
        .sheet(isPresented: $confirmingAbandon) {
            PetResetSheet { store.abandon(); onClose() }
        }
    }
}

// 재설정 확인 창(EOLLA-181). 버튼 하나로 모든 펫이 사라지지 않게 "재설정"을 직접 입력해야 누를 수 있다(GitHub의 저장소 삭제와 같은 방식).
// 입력할 단어는 버튼 이름과 같은 번역 키라 앱 언어마다 그 언어의 단어다(Reset, リセット, 重置). 앞뒤 공백과 영문 대소문자는 가리지 않는다.
// 안내 문장 "계속하려면 재설정을 입력하세요."의 번역에도 같은 단어를 적어 둔다. 단어를 바꾸면 두 키를 같이 고친다.
// 한글, 일본어, 중국어 입력기는 조합 중인 글자를 입력란 값에 넣지 않는다. 마지막 글자는 Return이나 다음 글자로 조합이 끝나야 맞는다.
struct PetResetSheet: View {
    let onReset: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var typed = ""
    @FocusState private var focused: Bool

    private var keyword: String { String(localized: "재설정") }
    private var matches: Bool {
        typed.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
            .compare(keyword.precomposedStringWithCanonicalMapping, options: .caseInsensitive) == .orderedSame
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("모든 펫을 재설정할까요?").petFont(17, .semibold).accessibilityAddTraits(.isHeader)
                Text("모든 펫과 도감 기록이 지워지고 처음 화면으로 돌아갑니다. iCloud에 동기화한 기록도 함께 지워지며 되돌릴 수 없습니다.")
                    .petFont(13).foregroundStyle(HabitatStyle.secondary).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("계속하려면 재설정을 입력하세요.").petFont(13).foregroundStyle(HabitatStyle.secondary)
                TextField(text: $typed, prompt: Text(verbatim: keyword)) { Text("재설정 확인") }
                    .textFieldStyle(.roundedBorder).petFont(14).focused($focused)
                    .onSubmit { if matches { reset() } }
            }
            HStack(spacing: 12) {
                Spacer()
                Button("취소") { dismiss() }.keyboardShortcut(.cancelAction).petPointer()
                Button(role: .destructive) { reset() } label: { Text("재설정").foregroundStyle(matches ? HabitatStyle.danger : HabitatStyle.muted) }
                    .petPointer().disabled(!matches)
            }
        }
        .padding(28).frame(width: 420)
        .background(HabitatStyle.paper)
        .onAppear { focused = true }
    }

    private func reset() {
        guard matches else { return }
        dismiss()
        onReset()
    }
}

// 설정 줄의 "개인 정보 보호에 관하여"(사용자 요청, 2026-11-24). 작은 i 표시와 글이고, 누르면 그 기능이 무엇을 읽고 무엇을 읽지 않는지 작은 창으로 알려 준다.
// VoiceOver와 음성 명령에서는 "개인 정보 보호에 관하여" 버튼이고, 창의 글도 그대로 읽힌다.
private struct PrivacyNoteButton: View {
    let message: LocalizedStringKey
    @State private var shown = false

    var body: some View {
        Button { shown.toggle() } label: {
            Label("개인 정보 보호에 관하여", systemImage: "info.circle")
                .labelStyle(.titleAndIcon).petFont(12, .medium).foregroundStyle(HabitatStyle.muted)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).petPointer()
        .popover(isPresented: $shown, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                Text("개인 정보 보호에 관하여").petFont(14, .semibold).accessibilityAddTraits(.isHeader)
                // 작은 창은 시스템 바탕이라 시스템 글자색을 써서 밝은 모드와 어두운 모드 모두 대비를 지킨다.
                Text(message).petFont(13).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(16).frame(width: 300, alignment: .leading)
        }
    }
}

#Preview { PrivacyNoteButton(message: "키를 누른 횟수만 세며, 어떤 키를 눌렀는지는 읽지도 보내지도 않습니다.").padding() }

// 위쪽 버튼 줄의 상점 버튼. 상점이 열려 있을 때만(BreedShop.isOpen) 보인다.
// 이벤트 버튼. 진행 중이고 아직 받지 않은 보상이 있으면 오른쪽 위에 금빛 점을 찍는다(색만으로 알리지 않게 VoiceOver 값에도 적는다).
// 이벤트 목록은 이 작은 뷰만 지켜본다. 관리 창 전체가 목록이 바뀔 때마다 다시 그려지지 않게 한다.
private struct EventsHeaderButton: View {
    @EnvironmentObject private var store: PetStore
    @ObservedObject private var board = PetEventBoard.shared
    let action: () -> Void

    var body: some View {
        let fresh = board.hasNewReward(store: store)
        PetHeaderButton("gift", "이벤트", action: action)
            .overlay(alignment: .topTrailing) {
                if fresh {
                    Circle().fill(HabitatStyle.gold).frame(width: 9, height: 9)
                        .overlay { Circle().strokeBorder(HabitatStyle.paper, lineWidth: 1.5) }
                        .offset(x: -2, y: 2).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .accessibilityValue(fresh ? Text("받을 보상 있음") : Text(verbatim: ""))
            .accessibilityInputLabels([Text("이벤트")])
    }
}

// 첫 화면 오른쪽 아래의 "공지사항" 글자 링크. 안 읽은 새 공지가 있으면 앞에 금빛 점을 찍고 VoiceOver 값에 "새 공지 있음"을 적는다.
// 공지 목록은 이 작은 뷰만 지켜본다. 관리 창 전체가 목록이 바뀔 때마다 다시 그려지지 않게 한다.
private struct NoticesLink: View {
    @ObservedObject private var board = PetNoticeBoard.shared
    let action: () -> Void

    var body: some View {
        let fresh = board.hasNew()
        Button(action: action) {
            HStack(spacing: 5) {
                if fresh { Circle().fill(HabitatStyle.gold).frame(width: 6, height: 6).accessibilityHidden(true) }
                Text("공지사항").foregroundStyle(fresh ? HabitatStyle.ink : HabitatStyle.muted)
            }
        }
        .buttonStyle(.plain).petPointer()
        .accessibilityValue(fresh ? Text("새 공지 있음") : Text(verbatim: ""))
        .accessibilityInputLabels([Text("공지사항"), Text("공지")])
    }
}

private struct ShopHeaderButton<Content: View>: View {
    @ObservedObject private var shop = BreedShop.shared
    @ViewBuilder var content: Content

    var body: some View {
        if shop.isOpen { content }
    }
}

// 도감. 분류와 종족 단위로 나누고, 종족마다 모든 종의 칸을 보여 준다.
// 만난 종은 나온 펫이나 가장 최근에 나온 펫의 지금 단계 모습, 이름, 만난 날, 모은 털색을, 아직 만나지 못한 종은 그림자와 물음표를 보여 준다.
// 아기부터 칸에 오르고(PetStore.dexPets), 지금 친구는 "사용 중"으로 나온다. 새 종족은 종족 파일만 더하면 여기에 섹션이 생긴다.
// 세 열의 캐릭터 칸이고 친구는 움직이지 않는 그림(PetPortrait)이다. 유료 품종을 사고 알을 받는 일은 상점(PetShopView)이 맡고, 여기서는 상점으로 가는 길만 둔다.
struct PetCollectionView: View {
    @EnvironmentObject private var store: PetStore
    @ObservedObject private var shop = BreedShop.shared
    var onShop: () -> Void = {}
    var onClose: () -> Void = {}
    // 새 알 확률 화면. 내 펫 화면처럼 같은 창 안에서 바꿔 보여 주고, 닫으면 도감으로 돌아온다.
    @State private var showingOdds = false

    private struct Entry: Identifiable {
        let species: PetFamily.Species
        // 이 종의 도감 펫. 나온 펫이 먼저, 그다음 최근에 나온 순서다(PetStore.dexPets).
        let pets: [PetRecord]
        // 도감 전체에서 몇 번째 칸인지. 그림을 그리는 순서다.
        var order = 0
        var id: String { species.id }
    }

    // 도감 펫을 종족과 종으로 묶은 것. dexPets는 읽을 때마다 모든 펫을 합쳐 정렬하므로 화면 갱신마다 한 번만 읽는다(EOLLA-186).
    // 전에는 종족마다 다시 읽고 종마다 그 목록을 다시 훑었다. 묶어도 각 종 안의 순서(나온 펫 먼저, 그다음 최근에 나온 순서)는 그대로다.
    private struct DexKey: Hashable {
        let family: String
        let species: String
    }

    private func entries(_ family: PetFamily, _ dex: [DexKey: [PetRecord]]) -> [Entry] {
        family.species.map { species in
            Entry(species: species, pets: dex[DexKey(family: family.id, species: species.id)] ?? [])
        }
    }

    var body: some View {
        ZStack {
            if showingOdds {
                PetOddsView(onClose: { showingOdds = false }, met: store.metSpecies, eggArrived: store.doorEgg != nil).transition(.opacity)
            } else {
                collection.transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showingOdds)
    }

    private var collection: some View {
        // 종마다 만났는지를 한 번만 모아 칸에 쓴다.
        var count = 0
        let dex = Dictionary(grouping: store.dexPets) { DexKey(family: $0.family ?? PetContent.defaultFamily, species: $0.species) }
        let sections = PetContent.families.map { family in
            (family: family, list: entries(family, dex).map { entry -> Entry in
                var entry = entry
                entry.order = count
                count += 1
                return entry
            })
        }
        return PetPage(title: "도감", width: 920, onClose: onClose) {
            VStack(alignment: .leading, spacing: 44) {
                ForEach(sections, id: \.family.id) { section in self.section(section.family, section.list) }
            }
        } trailing: {
            // 새 알 확률은 제목 줄 오른쪽 끝의 옅은 글자 링크로 둔다. 전에는 도감 맨 아래에 있어 끝까지 내려야 보였다(EOLLA-233).
            // 도감 칸의 "상점" 링크와 같은 글자와 꺾쇠 모양이다(사용자 의견, 2026-11-18: 고급스럽게, 진행 별과 종 수는 뺐다).
            Button { showingOdds = true } label: {
                HStack(spacing: 4) {
                    Text("확률에 관하여").petFont(12.5, .medium)
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                }
                .foregroundStyle(HabitatStyle.muted).contentShape(Rectangle())
            }
            .buttonStyle(.plain).petPointer()
        }
    }

    private func section(_ family: PetFamily, _ list: [Entry]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            PetFamilyHeading(family: family)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
                ForEach(Array(list.enumerated()), id: \.element.id) { index, entry in
                    SpeciesCard(number: index + 1, speciesName: PetContent.localized(entry.species.name), pets: entry.pets,
                                hiddenModel: family.modelID(stage: .grown, species: entry.species.id),
                                currentID: store.current?.id, colors: entry.species.colors ?? [], calm: store.reducedMotion,
                                order: entry.order,
                                // 상점이 꺼져 있으면(1.0) 유료 칸도 아직 만나지 않은 무료 종처럼 그림자와 "???"만 보인다.
                                shop: entry.species.paid && shop.isOpen ? onShop : nil)
                }
            }
        }
    }
}

// 도감과 상점의 종족 제목 줄: 종족 이름, 분류, 오른쪽으로 사라지는 가는 선.
struct PetFamilyHeading: View {
    let family: PetFamily

    var body: some View {
        HStack(spacing: 8) {
            Text(PetContent.localized(family.name)).petFont(15, .semibold)
            Text(PetContent.className(family.class)).petFont(11, .medium).foregroundStyle(HabitatStyle.muted)
                .padding(.horizontal, 7).padding(.vertical, 2).background(.white.opacity(0.06), in: Capsule())
            Rectangle().fill(LinearGradient(colors: [.white.opacity(0.14), .clear], startPoint: .leading, endPoint: .trailing)).frame(height: 1)
        }
    }
}

// 도감의 칸 하나. 만난 친구는 그림으로, 미발견 종은 그림자와 물음표로 남긴다.
// 포인터를 올리면 살짝 커진다. 움직임 줄이기(calm)에서는 멈춰 있다.
// 이 종의 다른 색 펫은 이름 아래 털색 동그라미로 넘겨 본다(EOLLA-39). 만난 색만 보이고 그림은 그 펫의 진짜 단계다.
private struct SpeciesCard: View {
    let number: Int
    let speciesName: String
    // 이 종의 도감 펫. 나온 펫이 먼저, 그다음 최근에 나온 순서다(PetStore.dexPets). 처음에는 맨 앞 펫이 보인다.
    let pets: [PetRecord]
    let hiddenModel: String
    let currentID: UUID?
    let colors: [PetFamily.Species.Color]
    let calm: Bool
    let order: Int
    // 유료 품종 칸에서 상점으로 가는 동작. 무료 종은 nil이다.
    var shop: (() -> Void)? = nil
    @State private var hovering = false
    @State private var pulse = false
    // 털색 동그라미로 고른 펫. 그 펫이 사라지면(합치기, 재설정) 맨 앞 펫으로 돌아간다.
    @State private var chosen: UUID?

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 18, style: .continuous) }
    private var ordered: [PetRecord] { PetCoats.ordered(pets) }
    private var pet: PetRecord? { pets.first { $0.id == chosen } ?? pets.first }
    private var together: Bool { pet.map { $0.id == currentID } ?? false }

    var body: some View {
        let pet = self.pet
        let together = self.together
        VStack(spacing: 0) {
            ZStack {
                if let pet {
                    // 도감은 고른 모습이 아니라 진짜 단계 모습이다(EOLLA-204).
                    // 기본 0.82로는 옆 칸의 실루엣보다 너무 커 보여 0.7로 줄인다. 실루엣만큼 작게는 하지 않는다(사용자 요청, 2026-12-01, EOLLA-254).
                    PetPortrait(modelID: pet.modelID(for: pet.stage), color: pet.sceneColor, rare: pet.isRare, fill: 0.7, order: order, blend: true)
                } else {
                    Circle().fill(RadialGradient(colors: [.white.opacity(0.16), .clear], center: .center, startRadius: 0, endRadius: 62))
                        .frame(width: 124, height: 124).offset(y: 6)
                        .opacity(pulse || hovering ? 1 : 0.35)
                    PetPortrait(modelID: hiddenModel, silhouette: true, fill: nil, order: order)
                    Text(verbatim: "?").petFont(28, .semibold).foregroundStyle(.white.opacity(pulse ? 0.7 : 0.32)).offset(y: -6)
                        .accessibilityHidden(true)
                }
            }
            .frame(height: 200)
            .overlay(alignment: .topLeading) {
                Text(verbatim: String(format: "No. %02d", number)).petFont(12, .medium).monospacedDigit()
                    .foregroundStyle(HabitatStyle.muted).padding(.horizontal, 14).padding(.vertical, 13)
            }
            .overlay(alignment: .topTrailing) {
                if shop != nil, pet == nil {
                    // 유료 품종은 글자 대신 돈 기호 하나로 알린다(사용자 결정, 2026-11-14). 원화를 쓰는 곳은 원, 그 밖은 달러 기호다.
                    Image(systemName: Locale.current.currency?.identifier == "KRW" ? "wonsign.circle.fill" : "dollarsign.circle.fill")
                        .font(.system(size: 22, weight: .medium)).foregroundStyle(HabitatStyle.gold)
                        .padding(12).help("유료 품종").accessibilityLabel("유료 품종")
                } else if together {
                    PetCardBadge(title: "사용 중")
                }
            }
            VStack(spacing: 6) {
                if let pet {
                    HStack(spacing: 4) {
                        Text(pet.name ?? speciesName).petFont(15, .semibold).lineLimit(1)
                        if pet.isRare { Image(systemName: "sparkle").font(.system(size: 10, weight: .semibold)).foregroundStyle(HabitatStyle.gold).help("특별 무늬").accessibilityLabel("특별 무늬") }
                    }
                    Text(speciesName).petFont(12.5).foregroundStyle(HabitatStyle.secondary).lineLimit(1)
                    Text(pet.adoptedAt, format: .dateTime.year().month().day()).petFont(12.5).monospacedDigit().foregroundStyle(HabitatStyle.muted)
                    if !colors.isEmpty {
                        PetCoatPicker(colors: colors, pets: ordered, shown: pet.id, calm: calm) { chosen = $0 }
                    }
                } else if let shop {
                    // 유료 품종은 이름을 숨기지 않는다. 상점에서 모습을 볼 수 있다.
                    Text(speciesName).petFont(15, .semibold).foregroundStyle(HabitatStyle.secondary).lineLimit(1)
                    // 버튼 모양 없이 글자와 꺾쇠만 둔다.
                    Button(action: shop) {
                        HStack(spacing: 3) {
                            Text("상점").petFont(12.5, .medium)
                            Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(HabitatStyle.muted).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).petPointer()
                } else {
                    Text(verbatim: "???").petFont(15, .semibold).foregroundStyle(HabitatStyle.muted).accessibilityHidden(true)
                    Text("어떤 펫일까요?").petFont(12.5).foregroundStyle(HabitatStyle.muted)
                    Text(verbatim: " ").petFont(12.5).accessibilityHidden(true)
                }
            }
            .frame(height: 90, alignment: .top)
            .padding(.top, 10).padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity)
        .background { shape.fill(LinearGradient(colors: [.white.opacity(pet == nil ? 0.035 : 0.08), .white.opacity(pet == nil ? 0.01 : 0.02)], startPoint: .top, endPoint: .bottom)) }
        .overlay {
            if let pet {
                // 테두리는 위에서 빛을 받은 것처럼 위쪽만 밝다. 특별 무늬 친구는 금빛이다.
                let edge = pet.isRare ? HabitatStyle.gold : Color.white
                shape.strokeBorder(LinearGradient(colors: [edge.opacity(pet.isRare ? 0.7 : together ? 0.36 : 0.22), edge.opacity(pet.isRare ? 0.14 : 0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            } else {
                shape.strokeBorder(.white.opacity(0.13), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
            }
        }
        .scaleEffect(hovering && !calm ? 1.025 : 1)
        .animation(.easeOut(duration: 0.2), value: hovering)
        .onHover { hovering = $0 }
        .onAppear {
            guard pet == nil, !calm else { return }
            // 칸마다 박자를 조금씩 어긋나게 해서 한꺼번에 깜빡이지 않는다.
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true).delay(Double(number % 4) * 0.4)) { pulse = true }
        }
        // 그림자 칸은 하나로 읽는다. 상점 버튼이나 털색 동그라미가 있는 칸은 버튼을 따로 누를 수 있게 묶지 않고 담기만 한다.
        .accessibilityElement(children: pet != nil || shop != nil ? .contain : .combine)
    }
}

#Preview { ContentView().environmentObject(PetStore(startTimer: false)) }
#Preview("온보딩") { PetOnboardingView().environmentObject(PetStore(startTimer: false)).frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() } }
#Preview("재설정 확인") { PetResetSheet {} }
#Preview("설정") { PetSettingsView().environmentObject(PetStore(startTimer: false)).frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() } }
#Preview("도감") { PetCollectionView().environmentObject(PetStore(startTimer: false)).frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() } }
// 창 전체를 쓰는 화면의 틀(설정, 도감, 상점, 내 펫). 왼쪽 위의 둥근 X나 Esc로 닫고, 내용은 가운데 폭 안에서 위아래로 스크롤한다.
struct PetPage<Content: View, Trailing: View>: View {
    let title: LocalizedStringKey
    var width: CGFloat = 520
    let onClose: () -> Void
    @ViewBuilder var content: Content
    // 제목 줄 오른쪽 끝에 두는 것. 도감의 "확률에 관하여" 링크가 쓴다(EOLLA-233).
    @ViewBuilder var trailing: Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).foregroundStyle(HabitatStyle.ink)
                        .frame(width: 40, height: 40).contentShape(Circle())
                }
                .buttonStyle(.plain).petPointer().petGlass(in: Circle())
                .keyboardShortcut(.cancelAction).help("닫기").accessibilityLabel("닫기")
                Text(title).petFont(22, .bold)
                Spacer()
                trailing
            }
            .padding(.horizontal, 40).padding(.top, 20).padding(.bottom, 16)
            ScrollView {
                content.frame(maxWidth: width, alignment: .leading).frame(maxWidth: .infinity)
                    .padding(.horizontal, 40).padding(.top, 20).padding(.bottom, 48)
            }
            .scrollIndicators(.never)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(HabitatStyle.ink)
    }
}

extension View {
    // PetPage 안의 내용을 스크롤 영역 가운데에 둔다. 빈 화면 표시가 쓴다(EOLLA-341).
    // PetPage가 내용 위아래에 두는 여백(위 20, 아래 48)을 빼서 스크롤이 생기지 않게 한다.
    func petPageCentered() -> some View {
        containerRelativeFrame(.vertical) { height, _ in max(height - 68, 0) }
    }
}

extension PetPage where Trailing == EmptyView {
    init(title: LocalizedStringKey, width: CGFloat = 520, onClose: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.init(title: title, width: width, onClose: onClose, content: content, trailing: { EmptyView() })
    }
}

#Preview("게이지") {
    VStack(spacing: 10) {
        PetNeedGauge(title: "포만감", symbol: "fork.knife", percent: 63)
        PetNeedGauge(title: "수분", symbol: "drop.fill", percent: 15)
    }
    .padding(20).frame(width: 360).background(HabitatStyle.paper)
}

