import SwiftUI
import WeatherKit

struct HabitatStyle {
    static let ink = Color(red: 0.93, green: 0.93, blue: 0.92)
    static let secondary = Color(red: 0.70, green: 0.71, blue: 0.71)
    static let muted = Color(red: 0.63, green: 0.65, blue: 0.65)
    static let green = Color(red: 0.66, green: 0.76, blue: 0.65)
    static let paper = Color(red: 0.08, green: 0.09, blue: 0.10)
    static let gold = Color(red: 0.93, green: 0.76, blue: 0.39)
}

struct ContentView: View {
    @EnvironmentObject private var store: PetStore
    @State private var showingSettings = false
    @State private var showingCollection = false
    @State private var showingHelp = false
    @State private var confirmingEgg = false
    @State private var editingName = false
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            // 온보딩에는 로고와 조작 버튼을 두지 않는다.
            if store.current != nil {
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: "eolla").font(.system(size: 22, weight: .semibold, design: .rounded))
                    Spacer()
                    HStack(spacing: 4) {
                        Button { showingCollection = true } label: {
                            Image(systemName: "square.grid.2x2").frame(width: 36, height: 36)
                        }.help("만난 친구들").accessibilityLabel("만난 친구들")
                        Button { showingSettings = true } label: {
                            Image(systemName: "slider.horizontal.3").frame(width: 36, height: 36)
                        }.help("설정").accessibilityLabel("설정")
                        Button { showingHelp = true } label: {
                            Image(systemName: "questionmark.circle").frame(width: 36, height: 36)
                        }.help("도움말").accessibilityLabel("도움말")
                    }
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(HabitatStyle.secondary)
                    .buttonStyle(.plain)
                    .padding(4)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 12))
                }
                .padding(.horizontal, 32).padding(.top, 16).padding(.bottom, 16)
                .transition(.opacity)
            }
            if store.current == nil {
                PetOnboardingView().transition(.opacity)
            } else {
                VStack(spacing: 0) {
                    Rectangle().fill(HabitatStyle.ink.opacity(0.08)).frame(height: 1).padding(.horizontal, 32)
                    HStack(alignment: .center, spacing: 32) {
                        habitat
                        introduction.frame(width: 258)
                    }
                    .padding(.horizontal, 32).padding(.vertical, 24)
                    .frame(maxHeight: .infinity)
                }
                .transition(.opacity)
            }
        }
        // 분양하거나 처음부터 다시 시작해 화면이 바뀔 때 천천히 번갈아 나타난다.
        .animation(.easeInOut(duration: 0.9), value: store.current == nil)
        .foregroundStyle(HabitatStyle.ink)
        .background { HabitatSurface() }
        .containerBackground(.clear, for: .window)
        .preferredColorScheme(.dark)
        .frame(width: 850, height: 610)
        .sheet(isPresented: $showingSettings) { PetSettingsView().environmentObject(store) }
        .sheet(isPresented: $showingCollection) { PetCollectionView().environmentObject(store) }
        .sheet(isPresented: $showingHelp) { PetHelpView() }
        .confirmationDialog("새로운 알을 맞이할까요?", isPresented: $confirmingEgg, titleVisibility: .visible) {
            Button("새 알 받기") { store.adopt() }
        } message: { Text("지금 친구는 만난 친구들에 남아요. 바탕화면에는 새로운 알이 놓여요.") }
    }

    // 왼쪽 무대. 메뉴 막대와 같은 옅은 카드와 바닥 빛(PetStageBackground)이고, 단계마다 펫이 차지하는 높이를 키운다.
    private var habitat: some View {
        ZStack {
            PetStageBackground(warm: store.isEggWaiting || store.hatching || store.growthMoment != nil, cornerRadius: 28, glow: CGSize(width: 300, height: 56))
            PetSceneView(modelID: store.modelID, color: store.color, mood: store.mood, reducedMotion: store.reducedMotion, rare: store.current?.isRare ?? false,
                         egg: store.eggPhase, celebration: store.celebration, meal: store.meal, onMealEnd: store.finishMealOffDesktop,
                         fit: (Self.stageSize.width / Self.stageSize.height, PetStore.stageFill(store.current?.stage) * 0.92))
                .onTapGesture { store.greet() }
                .petCareMenu(store)
                .accessibilityLabel(Text("\(store.name), \(store.statusLine)"))
                .accessibilityAction(named: Text("인사")) { store.greet() }
        }
        .frame(width: Self.stageSize.width, height: Self.stageSize.height)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private static let stageSize = CGSize(width: 480, height: 452)

    // 오른쪽 열. 이름, 지금 모습 한 줄, 함께한 시간(작게), 상태에 맞는 동작, 숨기기.
    // 함께한 시간은 기록일 뿐이라 크게 두지 않는다. 주인공은 펫과 이름이다.
    private var introduction: some View {
        VStack(alignment: .leading, spacing: 0) {
            nameField
            Text(store.statusLine)
                .font(.system(size: 15, weight: store.growthMoment == nil ? .regular : .semibold, design: .rounded))
                .foregroundStyle(store.growthMoment == nil ? HabitatStyle.secondary : HabitatStyle.ink)
                .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
                .animation(.easeInOut(duration: 0.25), value: store.statusLine)
            Text(store.togetherDay == 1 ? "첫날" : "\(store.togetherDay)일째")
                .font(.system(size: 12.5, weight: .medium, design: .rounded)).monospacedDigit()
                .foregroundStyle(HabitatStyle.muted).padding(.top, 12)
            VStack(spacing: 8) {
                actions
                PetSoftButton(title: store.isVisible ? "잠시 숨기기" : "다시 보이기", symbol: store.isVisible ? "moon" : "sun.max", height: 36) {
                    store.updatePreferences { $0.visible.toggle() }
                }
                .disabled(store.storageMessage != nil)
            }
            .padding(.top, 28)
            // 다 자라면 새 친구로 이어지는 길. 버튼 줄을 늘리지 않도록 글자 버튼으로 둔다.
            if store.current?.isAdult == true {
                Button { confirmingEgg = true } label: {
                    Label("새 알 받기", systemImage: "sparkles").font(.system(size: 12.5, weight: .medium, design: .rounded)).foregroundStyle(HabitatStyle.secondary)
                }
                .buttonStyle(.plain).padding(.top, 14).frame(maxWidth: .infinity)
            }
            if let message = store.storageMessage {
                Text(message).font(.system(size: 12)).foregroundStyle(HabitatStyle.muted).lineSpacing(4).padding(.top, 12)
            }
        }
    }

    // 메뉴 막대와 같은 규칙: 상태마다 주요 동작은 하나다.
    @ViewBuilder private var actions: some View {
        if store.isEggWaiting || store.hatching {
            PetPrimaryButton(title: "깨우기", symbol: "hand.tap", height: 36) { store.greet() }.disabled(store.hatching)
        } else if store.modelID == "egg" {
            PetPrimaryButton(title: "쓰다듬기", symbol: "hand.raised", height: 36) { store.greet() }
        } else {
            PetCareRow(store: store, height: 36)
        }
    }
}

// 펫을 우클릭했을 때의 메뉴. 바탕화면 펫의 메뉴(PetSCNView)와 같은 순서로 인사, 간식, 물을 준다.
private struct PetCareMenu: ViewModifier {
    @ObservedObject var store: PetStore

    func body(content: Content) -> some View {
        content.contextMenu {
            Button(store.isEggWaiting ? "깨우기" : "인사") { store.greet() }.disabled(store.meal != nil)
            let snacks = store.foods(.snack)
            if !snacks.isEmpty {
                Menu("간식") {
                    ForEach(snacks) { food in Button(food.localizedName) { store.feed(food.id) } }
                }
                .disabled(store.meal != nil)
            }
            if let water = store.foods(.drink).first {
                Button("물") { store.feed(water.id) }.disabled(store.meal != nil)
            }
        }
    }
}

extension View {
    func petCareMenu(_ store: PetStore) -> some View { modifier(PetCareMenu(store: store)) }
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
    @State private var sequence: Task<Void, Never>?
    @FocusState private var nameFocused: Bool

    private var calm: Bool { store.reducedMotion }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            // 다 자란 모습은 미리 보여 주지 않는다. 자라면서 알아가는 것이 가장 큰 놀라움이다.
            PetSceneView(modelID: "egg", color: color, mood: step == 0 && reveal >= 3 ? .happy : .idle, reducedMotion: calm, closeUp: true)
                .frame(width: 320, height: 264)
                // 메뉴 막대와 관리 창의 무대처럼 바닥에 옅은 빛을 깐다.
                .background(alignment: .bottom) {
                    Ellipse().fill(RadialGradient(colors: [.white.opacity(0.08), .clear], center: .center, startRadius: 0, endRadius: 110))
                        .frame(width: 220, height: 36).padding(.bottom, 14)
                }
                .opacity(reveal >= 1 ? 1 : 0)
                .scaleEffect(reveal >= 1 || calm ? 1 : 0.96)
                // 알은 처음에 위에서 내려앉고, 다음 단계부터는 살짝 떠오른다.
                .offset(y: reveal >= 1 || calm ? 0 : (step == 0 ? -72 : 12))
                .offset(y: calm ? 0 : (floating ? -5 : 5))
                .accessibilityLabel("작은 점무늬 알")
            Text(title)
                .font(.system(size: 26, weight: .bold, design: .rounded)).lineSpacing(4).multilineTextAlignment(.center)
                .frame(height: 80)
                .modifier(Reveal(shown: reveal >= 2, calm: calm))
            Group {
                if step == 2 {
                    // 이름 입력: 옅은 캡슐 안에 가운데 정렬 이름과, 오른쪽 안쪽에 다른 이름을 뽑는 주사위.
                    ZStack(alignment: .trailing) {
                        TextField("이름", text: $name)
                            .textFieldStyle(.plain).multilineTextAlignment(.center)
                            .font(.system(size: 18, weight: .semibold, design: .rounded))
                            .padding(.horizontal, 44).frame(width: 260, height: 46)
                            .focused($nameFocused)
                            .onChange(of: name) { _, value in name = String(value.prefix(PetStore.nameLimit)) }
                            .accessibilityLabel("펫 이름")
                        Button { withAnimation(.easeInOut(duration: 0.25)) { name = PetStore.randomNames.randomElement()! } } label: {
                            Image(systemName: "dice").font(.system(size: 15)).foregroundStyle(HabitatStyle.secondary).frame(width: 34, height: 34).contentShape(Circle())
                        }
                        .buttonStyle(.plain).padding(.trailing, 6).help("다른 이름").accessibilityLabel("다른 이름")
                    }
                    .background(.white.opacity(0.07), in: Capsule())
                } else {
                    Text(detail)
                        .font(.system(size: 14, design: .rounded)).lineSpacing(6).multilineTextAlignment(.center)
                        .foregroundStyle(HabitatStyle.secondary)
                }
            }
            .frame(height: 64, alignment: .top)
            .modifier(Reveal(shown: reveal >= 3, calm: calm))
            Group {
                if let message = store.storageMessage {
                    Text(message).font(.system(size: 12)).foregroundStyle(HabitatStyle.muted)
                } else if step == 1 {
                    HStack(spacing: 10) {
                        PetSoftButton(title: "이 Mac에만", symbol: "laptopcomputer", height: 40) { keepInCloud = false; go(to: 2) }
                        PetPrimaryButton(title: "iCloud에 보관", symbol: "icloud", height: 40) { keepInCloud = true; go(to: 2) }
                    }
                    .frame(width: 300).disabled(reveal < 4)
                } else {
                    PetPrimaryButton(title: step == 2 ? "시작하기" : "계속", height: 40) { step == 2 ? finish() : go(to: step + 1) }
                        .frame(width: 200).keyboardShortcut(.defaultAction)
                        .disabled(reveal < 4)
                }
            }
            .frame(height: 44)
            .modifier(Reveal(shown: reveal >= 4, calm: calm))
            // 지금 몇 번째 단계인지 알려 주는 점 셋.
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { index in
                    Capsule().fill(index == step ? HabitatStyle.ink : HabitatStyle.ink.opacity(0.2)).frame(width: index == step ? 16 : 6, height: 6)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: step)
            .padding(.top, 28)
            .accessibilityHidden(true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.bottom, 24)
        .onAppear {
            species = store.drawSpecies()
            color = PetPalette.random()
            name = PetStore.randomNames.randomElement()!
            if !calm { withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { floating = true } }
            sequence = Task { await appear() }
        }
        .onDisappear { sequence?.cancel() }
    }

    private var title: LocalizedStringKey {
        switch step {
        case 0: "알이 도착했어요"
        case 1: "iCloud에 보관할까요?"
        default: "이름을 지어 주세요"
        }
    }

    private var detail: LocalizedStringKey {
        switch step {
        case 0: "안에서 작은 기척이 느껴져요"
        default: "다른 Mac에서도 이어서 키울 수 있어요.\n설정에서 언제든 바꿀 수 있어요."
        }
    }

    // 펫, 제목, 본문, 다음 버튼을 차례로 드러낸다.
    private func appear() async {
        for stage in 1...4 {
            guard !Task.isCancelled else { return }
            let arriving = step == 0 && stage == 1 && !calm
            withAnimation(arriving ? .spring(response: 0.7, dampingFraction: 0.55) : .easeOut(duration: stage == 1 ? 1.1 : 0.8)) { reveal = stage }
            // 알 도착에서는 제목을 읽을 틈을 둔 뒤 기척 문구와 알의 움직임이 함께 나온다.
            let pause = stage == 1 ? 0.7 : step == 0 && stage == 2 ? 1.4 : step == 0 && stage == 3 ? 1.0 : 0.4
            try? await Task.sleep(for: .seconds(pause))
        }
        if step == 2 { nameFocused = true }
    }

    // 지금 단계를 모두 지운 뒤 다음 단계를 드러낸다. 모델은 보이지 않는 사이에 바뀐다.
    private func go(to next: Int) {
        sequence?.cancel()
        sequence = Task {
            withAnimation(.easeIn(duration: 0.45)) { reveal = 0 }
            try? await Task.sleep(for: .seconds(0.5))
            guard !Task.isCancelled else { return }
            step = next
            try? await Task.sleep(for: .seconds(0.1))
            await appear()
        }
    }

    private func finish() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        sequence?.cancel()
        sequence = Task {
            nameFocused = false
            withAnimation(.easeIn(duration: 0.6)) { reveal = 0 }
            try? await Task.sleep(for: .seconds(0.65))
            // iCloud에 이미 친구가 있으면 그 친구를 받고, 없으면 새로 분양한다.
            store.setCloudSync(keepInCloud)
            store.adopt(species: species, color: color, name: trimmed.isEmpty ? nil : trimmed)
        }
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
                    .onAppear { nameFocused = true }
                    .accessibilityLabel("펫 이름")
            } else {
                Text(store.name).lineLimit(1)
                Button { editingName = true } label: {
                    Image(systemName: "pencil").font(.system(size: 14)).foregroundStyle(HabitatStyle.muted).frame(width: 28, height: 28)
                }
                .buttonStyle(.plain).help("이름 바꾸기").accessibilityLabel("이름 바꾸기")
            }
        }
        .font(.system(size: 28, weight: .bold, design: .rounded)).frame(height: 36)
    }

    private func finishNaming() {
        let trimmed = store.name.trimmingCharacters(in: .whitespacesAndNewlines)
        // 비워 두면 새 이름을 다시 뽑는다.
        store.setName(trimmed.isEmpty ? PetStore.randomNames.randomElement()! : trimmed, finished: true)
        editingName = false
    }
}

struct PetSettingsView: View {
    @EnvironmentObject private var store: PetStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingAbandon = false
    @State private var weatherMark: URL?
    @State private var weatherLegal = URL(string: "https://weatherkit.apple.com/legal-attribution.html")!

    // 행: 왼쪽에 제목과 설명, 오른쪽 끝에 조작. 카드 안에서 같은 높이 리듬으로 쌓인다.
    private func row<Trailing: View>(_ title: LocalizedStringKey, detail: LocalizedStringKey? = nil, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13.5, weight: .medium, design: .rounded))
                if let detail { Text(detail).font(.system(size: 12, design: .rounded)).foregroundStyle(HabitatStyle.muted).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
    }

    private func toggle(_ isOn: Binding<Bool>) -> some View {
        Toggle("", isOn: isOn).labelsHidden().toggleStyle(.switch).controlSize(.small)
    }

    // 묶음 카드: 옅은 바탕에 행 사이를 가는 선으로 나눈다.
    private func card<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(HabitatStyle.muted).padding(.leading, 4)
            VStack(spacing: 0) { content() }
                .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private var line: some View { Rectangle().fill(.white.opacity(0.06)).frame(height: 1).padding(.leading, 16) }

    private var openLocationSettings: some View {
        Button("시스템 설정 열기") {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")!)
        }.buttonStyle(.link).font(.system(size: 12))
    }

    // 날씨 반응: 토글, 지금 상태, Apple 날씨 출처 표시(WeatherKit 필수).
    private var weather: some View {
        VStack(alignment: .leading, spacing: 0) {
            row("날씨에 반응하기", detail: store.habitat.preferences.weather == true ? nil : "비, 눈, 추위, 더위에 반응해요") {
                toggle(Binding(get: { store.habitat.preferences.weather == true }, set: { store.setWeather($0) }))
            }
            if store.habitat.preferences.weather == true {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        switch store.weatherAccess {
                        case .denied: Text("위치 권한이 꺼져 있어요"); openLocationSettings
                        case .failed: Text("지금은 날씨를 받지 못하고 있어요")
                        case .asking: Text("위치 권한을 기다리고 있어요")
                        case .ready, .off: Text(weatherLabel)
                        }
                    }
                    HStack(spacing: 6) {
                        if let weatherMark {
                            AsyncImage(url: weatherMark) { image in image.resizable().scaledToFit() } placeholder: { Text(verbatim: "\u{F8FF} Weather") }
                                .frame(height: 11)
                        } else {
                            Text(verbatim: "\u{F8FF} Weather").font(.system(size: 11, weight: .medium))
                        }
                        Link("데이터 출처", destination: weatherLegal).font(.system(size: 11))
                    }
                }
                .font(.system(size: 12, design: .rounded)).foregroundStyle(HabitatStyle.muted)
                .padding(.horizontal, 16).padding(.top, -6).padding(.bottom, 12)
                .task {
                    guard let attribution = try? await WeatherService.shared.attribution else { return }
                    weatherMark = attribution.combinedMarkDarkURL
                    weatherLegal = attribution.legalPageURL
                }
            }
        }
    }

    // 익숙한 곳 알아보기: 토글, 설명, 기억한 장소 지우기.
    private var places: some View {
        VStack(alignment: .leading, spacing: 0) {
            row("익숙한 곳 알아보기", detail: "낯선 곳에서는 잠시 낯을 가려요") {
                toggle(Binding(get: { store.habitat.preferences.places == true }, set: { store.setPlaces($0) }))
            }
            if store.habitat.preferences.places == true, store.placeAccess == .denied || !store.places.seconds.isEmpty {
                HStack(spacing: 10) {
                    if store.placeAccess == .denied { Text("위치 권한이 꺼져 있어요"); openLocationSettings }
                    if !store.places.seconds.isEmpty { Button("기억한 장소 지우기") { store.forgetPlaces() }.buttonStyle(.link) }
                }
                .font(.system(size: 12, design: .rounded)).foregroundStyle(HabitatStyle.muted)
                .padding(.horizontal, 16).padding(.top, -6).padding(.bottom, 12)
            }
        }
    }

    private var weatherLabel: String {
        switch store.weather {
        case .rain: String(localized: "지금 비가 와요")
        case .snow: String(localized: "지금 눈이 와요")
        case .cold: String(localized: "지금 바깥이 추워요")
        case .hot: String(localized: "지금 바깥이 더워요")
        case nil: String(localized: "비, 눈, 추위, 더위에 반응해요")
        }
    }

    // 설정은 무채색 카드 넷(모습, 바깥 세상, 보관, 도움)으로 묶고, 되돌릴 수 없는 다시 시작하기는 맨 아래 따로 둔다.
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("설정").font(.system(size: 22, weight: .bold, design: .rounded))
                Spacer()
                Button("완료") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            card("모습") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("크기").font(.system(size: 13.5, weight: .medium, design: .rounded))
                        Spacer()
                        Text("\(Int(store.habitat.preferences.size * 100))%").font(.system(size: 12.5, design: .rounded)).monospacedDigit().foregroundStyle(HabitatStyle.muted)
                    }
                    HStack(spacing: 10) {
                        Image(systemName: "square.fill").font(.system(size: 7)).foregroundStyle(HabitatStyle.muted)
                        Slider(value: Binding(get: { store.habitat.preferences.size }, set: { value in store.updatePreferences { $0.size = value } }), in: PetPreferences.sizeRange)
                            .controlSize(.small).accessibilityLabel("펫 크기")
                        Image(systemName: "square.fill").font(.system(size: 13)).foregroundStyle(HabitatStyle.muted)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                line
                row("움직임 줄이기", detail: "움직임을 최소로 해요") {
                    toggle(Binding(get: { store.habitat.preferences.reducedMotion }, set: { value in store.updatePreferences { $0.reducedMotion = value } }))
                }
            }
            card("바깥 세상") {
                weather
                line
                places
                if DiscordPresence.isAvailable {
                    line
                    row("디스코드에 함께 표시하기") { toggle(Binding(get: { store.habitat.preferences.discord == true }, set: { store.setDiscord($0) })) }
                }
            }
            card("보관") {
                row("iCloud에 보관", detail: store.cloudSync ? "이 Mac과 iCloud에 보관해요" : "이 Mac에만 저장해요") {
                    toggle(Binding(get: { store.cloudSync }, set: { store.setCloudSync($0) }))
                }
                line
                row("위치 초기화", detail: "화면 오른쪽 아래로 옮겨요") {
                    Button("초기화") { store.desktop?.resetPosition() }.controlSize(.small).disabled(store.current == nil)
                }
            }
            Button("처음부터 다시", role: .destructive) { confirmingAbandon = true }
                .buttonStyle(.plain).font(.system(size: 12.5, weight: .medium, design: .rounded)).foregroundStyle(HabitatStyle.muted)
                .frame(maxWidth: .infinity).disabled(store.current == nil)
        }
        .padding(28).frame(width: 440).foregroundStyle(HabitatStyle.ink).background { HabitatSurface() }.preferredColorScheme(.dark)
        .confirmationDialog("처음부터 다시 시작할까요?", isPresented: $confirmingAbandon, titleVisibility: .visible) {
            Button("다시 시작하기", role: .destructive) { store.abandon(); dismiss() }
        } message: { Text("지금 친구와 성장 기록이 사라져요. 만난 친구들에도 남지 않고 되돌릴 수 없어요.") }
    }
}

// 만난 친구들(도감). 분류와 종족 단위로 나누고, 종족마다 모든 종의 칸을 보여 준다.
// 만난 종은 가장 최근 친구의 모습, 이름, 만난 날, 몇 번 만났는지를, 아직 만나지 못한 종은 그림자와 물음표를 보여 준다.
// 지금 친구는 청소년이 되어 종이 드러난 뒤부터 "함께하는 중"으로 나온다. 새 종족은 종족 파일만 더하면 여기에 섹션이 생긴다.
struct PetCollectionView: View {
    @EnvironmentObject private var store: PetStore
    @Environment(\.dismiss) private var dismiss

    private struct Entry: Identifiable {
        let species: PetFamily.Species
        let pets: [PetRecord]
        let current: PetRecord?
        var id: String { species.id }
        var shown: PetRecord? { current ?? pets.last }
        var met: Bool { shown != nil }
    }

    private func entries(_ family: PetFamily) -> [Entry] {
        let current = store.current.flatMap { pet in
            (pet.family ?? PetContent.defaultFamily) == family.id && pet.stage >= .teen ? pet : nil
        }
        return family.species.map { species in
            Entry(species: species,
                  pets: store.habitat.collection.filter { ($0.family ?? PetContent.defaultFamily) == family.id && $0.species == species.id },
                  current: current?.species == species.id ? current : nil)
        }
    }

    private var metCount: Int { PetContent.families.reduce(0) { $0 + entries($1).filter(\.met).count } }
    private var speciesCount: Int { PetContent.families.reduce(0) { $0 + $1.species.count } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("만난 친구들").font(.system(size: 22, weight: .bold, design: .rounded))
                Spacer()
                Button("완료") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            HStack(spacing: 10) {
                Text("다 자란 친구들은 여기에 남아요").font(.system(size: 12)).foregroundStyle(HabitatStyle.muted)
                Spacer()
                Text("\(metCount) / \(speciesCount)종").font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(HabitatStyle.secondary)
                ProgressView(value: Double(metCount), total: Double(max(speciesCount, 1))).frame(width: 96).tint(HabitatStyle.ink)
            }
            .padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    ForEach(PetContent.families, id: \.id) { family in section(family) }
                }
                .padding(.top, 24).padding(.bottom, 8)
            }
            .scrollIndicators(.never)
            .frame(height: 452)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.94), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
        }
        .padding(32).frame(width: 640).foregroundStyle(HabitatStyle.ink).background { HabitatSurface() }.preferredColorScheme(.dark)
    }

    private func section(_ family: PetFamily) -> some View {
        let list = entries(family)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(PetContent.localized(family.name)).font(.system(size: 15, weight: .semibold, design: .rounded))
                Text(PetContent.className(family.class)).font(.system(size: 11, weight: .medium)).foregroundStyle(HabitatStyle.muted)
                    .padding(.horizontal, 7).padding(.vertical, 2).background(.white.opacity(0.06), in: Capsule())
                Spacer()
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                ForEach(list) { entry in card(entry, family: family) }
            }
        }
    }

    private func card(_ entry: Entry, family: PetFamily) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                if let pet = entry.shown {
                    PetSceneView(modelID: pet.modelID, color: pet.color, reducedMotion: true, rare: pet.isRare)
                } else {
                    PetSceneView(modelID: family.modelID(stage: .adult, species: entry.species.id), reducedMotion: true, silhouette: true)
                        .overlay { Text(verbatim: "?").font(.system(size: 26, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.35)).offset(y: -6) }
                }
                if entry.current != nil {
                    badge("함께하는 중", color: HabitatStyle.ink)
                } else if entry.pets.count > 1 {
                    badge("\(entry.pets.count)번 만남", color: HabitatStyle.secondary)
                }
            }
            .frame(height: 128)
            VStack(spacing: 3) {
                if let pet = entry.shown {
                    HStack(spacing: 4) {
                        Text(pet.name ?? PetContent.localized(entry.species.name)).font(.system(size: 13.5, weight: .semibold, design: .rounded)).lineLimit(1)
                        if pet.isRare { Image(systemName: "sparkle").font(.system(size: 10, weight: .semibold)).foregroundStyle(HabitatStyle.gold).help("특별 무늬") }
                    }
                    Text(PetContent.localized(entry.species.name)).font(.system(size: 11)).foregroundStyle(HabitatStyle.secondary).lineLimit(1)
                    Text(pet.adoptedAt, format: .dateTime.year().month().day()).font(.system(size: 11)).monospacedDigit().foregroundStyle(HabitatStyle.muted)
                } else {
                    Text("어떤 친구일까요?").font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(HabitatStyle.muted)
                    Text(verbatim: " ").font(.system(size: 11))
                    Text(verbatim: " ").font(.system(size: 11))
                }
            }
            .padding(.top, 6).padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity)
        .background(.white.opacity(entry.met ? 0.05 : 0.025), in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(entry.current != nil ? 0.16 : 0.06)) }
        .accessibilityElement(children: .combine)
    }

    private func badge(_ title: LocalizedStringKey, color: Color) -> some View {
        Text(title).font(.system(size: 10, weight: .semibold)).foregroundStyle(color)
            .padding(.horizontal, 7).padding(.vertical, 3).background(.black.opacity(0.35), in: Capsule())
            .padding(8)
    }
}

#Preview { ContentView().environmentObject(PetStore(startTimer: false)) }
#Preview("온보딩") { PetOnboardingView().environmentObject(PetStore(startTimer: false)).frame(width: 850, height: 540).background { HabitatSurface() } }
#Preview("설정") { PetSettingsView().environmentObject(PetStore(startTimer: false)) }
#Preview("만난 친구들") { PetCollectionView().environmentObject(PetStore(startTimer: false)) }
struct PetHelpView: View {
    @Environment(\.dismiss) private var dismiss
    private let items: [(icon: String, title: LocalizedStringKey, detail: LocalizedStringKey)] = [
        ("clock", "자라는 방법", "앱이 켜져 있는 동안 자라요."),
        ("hand.tap", "인사와 간식", "클릭하면 인사, 우클릭하면 간식과 물."),
        ("cursorarrow.motionlines", "자리 옮기기", "끌어다 놓은 자리 둘레를 거닐어요."),
        ("moon", "숨기기와 보이기", "메뉴 막대의 알 아이콘에서 숨기고 다시 보여요."),
        ("scope", "위치 초기화", "설정의 위치 초기화로 오른쪽 아래에 돌아와요.")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("도움말").font(.system(size: 22, weight: .bold, design: .rounded))
                Spacer()
                Button("완료") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            VStack(alignment: .leading, spacing: 14) {
                ForEach(items, id: \.icon) { item in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: item.icon).font(.system(size: 14, weight: .medium)).foregroundStyle(HabitatStyle.secondary)
                            .frame(width: 32, height: 32)
                            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title).font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            Text(item.detail).font(.system(size: 12, design: .rounded)).foregroundStyle(HabitatStyle.muted).fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.top, 1)
                    }
                }
            }
        }
        .padding(28).frame(width: 440).foregroundStyle(HabitatStyle.ink).background { HabitatSurface() }.preferredColorScheme(.dark)
    }
}

#Preview("도움말") { PetHelpView() }
#Preview("만난 친구들") { PetCollectionView().environmentObject(PetStore(startTimer: false)) }
