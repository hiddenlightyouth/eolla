import SwiftUI

struct HabitatStyle {
    static let ink = Color(red: 0.93, green: 0.93, blue: 0.92)
    static let secondary = Color(red: 0.70, green: 0.71, blue: 0.71)
    static let muted = Color(red: 0.63, green: 0.65, blue: 0.65)
    static let green = Color(red: 0.66, green: 0.76, blue: 0.65)
    static let paper = Color(red: 0.08, green: 0.09, blue: 0.10)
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
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: "eolla").font(.system(size: 24, weight: .medium, design: .serif))
                Spacer()
                HStack(spacing: 4) {
                    // 분양 전에는 도움말만 둔다.
                    if store.current != nil {
                        Button { showingCollection = true } label: {
                            Image(systemName: "square.grid.2x2").frame(width: 36, height: 36)
                        }.help("만난 친구들").accessibilityLabel("만난 친구들")
                        Button { showingSettings = true } label: {
                            Image(systemName: "slider.horizontal.3").frame(width: 36, height: 36)
                        }.help("설정").accessibilityLabel("설정")
                    }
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
            if store.current == nil {
                PetOnboardingView()
            } else {
                Rectangle().fill(HabitatStyle.ink.opacity(0.08)).frame(height: 1).padding(.horizontal, 32)
                HStack(spacing: 0) {
                    habitat.padding(.leading, 16)
                    introduction.frame(width: 256).padding(.leading, 24).padding(.trailing, 40)
                }
                .frame(maxHeight: .infinity)
            }
        }
        .foregroundStyle(HabitatStyle.ink)
        .background { HabitatSurface() }
        .containerBackground(.clear, for: .window)
        .preferredColorScheme(.dark)
        .frame(width: 850, height: 610)
        .sheet(isPresented: $showingSettings) { PetSettingsView().environmentObject(store) }
        .sheet(isPresented: $showingCollection) { PetCollectionView().environmentObject(store) }
        .sheet(isPresented: $showingHelp) { PetHelpView() }
        .confirmationDialog("새로운 알을 맞이할까요?", isPresented: $confirmingEgg, titleVisibility: .visible) {
            Button("새 알 맞이하기") { store.adopt() }
        } message: { Text("지금 친구는 만난 친구들에 남아요. 바탕화면에는 새로운 알이 놓여요.") }
    }

    private var habitat: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 40)
            PetSceneView(modelID: store.modelID, color: store.color, mood: store.mood, reducedMotion: store.reducedMotion, rare: store.current?.isRare ?? false, closeUp: true)
                .frame(maxWidth: .infinity).frame(height: 344)
                .onTapGesture { store.greet() }
                .accessibilityLabel(store.modelID == "egg" ? "작은 점무늬 알" : "함께 자라는 블록 도마뱀")
            Spacer(minLength: 0)
            Text(store.greeting ? (store.modelID == "egg" ? "안에서 작은 기척이 느껴져요" : "인사를 건넸어요") : "")
                .font(.system(size: 12)).foregroundStyle(HabitatStyle.muted)
                .frame(maxWidth: .infinity).frame(height: 16).padding(.bottom, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 0) {
            nameField
            Text("함께한 지").font(.system(size: 12)).foregroundStyle(HabitatStyle.muted).padding(.top, 24)
            Text("\(store.togetherMinutes / 60)시간 \(store.togetherMinutes % 60)분")
                .font(.system(size: 34, weight: .medium)).monospacedDigit().padding(.top, 4)
            Spacer().frame(height: 32)
            Button {
                store.updatePreferences { $0.visible.toggle() }
            } label: {
                HStack {
                    Text(store.isVisible ? "잠시 숨기기" : "바탕화면에 보이기")
                    Spacer()
                    Image(systemName: store.isVisible ? "moon" : "sun.max")
                }
                .font(.system(size: 13, weight: .medium)).padding(.horizontal, 16).frame(height: 44)
                .foregroundStyle(HabitatStyle.ink)
                .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain).disabled(store.storageMessage != nil)
            if store.current?.isAdult == true {
                Button("새로운 알 맞이하기") { confirmingEgg = true }.buttonStyle(.plain).font(.system(size: 12)).padding(.top, 16)
            }
            if let message = store.storageMessage {
                Text(message).font(.system(size: 12)).foregroundStyle(HabitatStyle.muted).lineSpacing(4).padding(.top, 12)
            }
        }
    }
}

// 펫이 없을 때의 첫 화면. 분양, 알 도착, 다 자란 모습 미리 보기, 이름 짓기 순서로 진행한다.
struct PetOnboardingView: View {
    private enum Step { case intro, arrived, glimpse, naming }
    @EnvironmentObject private var store: PetStore
    @State private var step = Step.intro
    @State private var species = PetStore.species[0]
    @State private var name = ""
    @State private var sequence: Task<Void, Never>?
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            ZStack {
                if step == .glimpse {
                    // 다 자란 모습은 옅게, 잠깐만 보여 준다.
                    PetSceneView(modelID: species, reducedMotion: store.reducedMotion)
                        .opacity(0.55).transition(.opacity)
                        .accessibilityLabel("다 자란 모습")
                } else {
                    PetSceneView(modelID: "egg", mood: step == .arrived ? .happy : .idle, reducedMotion: store.reducedMotion, closeUp: true)
                        .transition(.opacity)
                        .accessibilityLabel("작은 점무늬 알")
                }
            }
            .frame(width: 320, height: 264)
            Text(title)
                .font(.system(size: 28, weight: .medium)).lineSpacing(4).multilineTextAlignment(.center)
                .frame(height: 80)
                .contentTransition(.opacity)
            VStack(spacing: 0) {
                switch step {
                case .intro:
                    Text("알을 놓아 두세요.\n함께하는 동안 천천히 깨어나요.")
                        .font(.system(size: 14)).lineSpacing(6).multilineTextAlignment(.center)
                        .foregroundStyle(HabitatStyle.secondary)
                    primaryButton("분양 받기") { begin() }.disabled(store.storageMessage != nil).padding(.top, 24)
                    if let message = store.storageMessage {
                        Text(message).font(.system(size: 12)).foregroundStyle(HabitatStyle.muted).padding(.top, 12)
                    }
                case .arrived, .glimpse:
                    EmptyView()
                case .naming:
                    HStack(spacing: 8) {
                        TextField("이름", text: $name)
                            .textFieldStyle(.plain).multilineTextAlignment(.center)
                            .font(.system(size: 20, weight: .medium)).frame(width: 160, height: 36)
                            .focused($nameFocused)
                            .onChange(of: name) { _, value in name = String(value.prefix(PetStore.nameLimit)) }
                            .onSubmit { finish() }
                            .overlay(alignment: .bottom) { Rectangle().fill(HabitatStyle.ink.opacity(0.2)).frame(height: 1) }
                            .accessibilityLabel("펫 이름")
                        Button { name = PetStore.randomNames.randomElement()! } label: {
                            Image(systemName: "dice").font(.system(size: 16)).foregroundStyle(HabitatStyle.secondary).frame(width: 36, height: 36)
                        }
                        .buttonStyle(.plain).help("다른 이름").accessibilityLabel("다른 이름")
                    }
                    .padding(.leading, 44)
                    primaryButton("함께 시작하기") { finish() }.padding(.top, 24)
                }
            }
            .frame(height: 132, alignment: .top)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.bottom, 24)
        .onDisappear { sequence?.cancel() }
    }

    private var title: LocalizedStringKey {
        switch step {
        case .intro: "바탕화면에\n작은 친구 하나"
        case .arrived: "알이 도착했어요"
        case .glimpse: "다 자라면 이런 모습이에요"
        case .naming: "이름을 지어 주세요"
        }
    }

    private func primaryButton(_ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 13, weight: .medium)).frame(width: 200, height: 44)
                .foregroundStyle(HabitatStyle.ink)
                .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    // 종은 여기서 미리 정해 미리 보기와 실제 분양이 같은 친구가 되게 한다.
    private func begin() {
        species = store.drawSpecies()
        name = PetStore.randomNames.randomElement()!
        let fade = Animation.easeInOut(duration: store.reducedMotion ? 0.01 : 0.5)
        sequence = Task {
            withAnimation(fade) { step = .arrived }
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            withAnimation(fade) { step = .glimpse }
            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled else { return }
            withAnimation(fade) { step = .naming }
            nameFocused = true
        }
    }

    private func finish() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        store.adopt(species: species, name: trimmed.isEmpty ? nil : trimmed)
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
        .font(.system(size: 28, weight: .medium)).frame(height: 36)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                Text("설정").font(.system(size: 24, weight: .medium))
                Spacer()
                Button("완료") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            Divider()
            VStack(alignment: .leading, spacing: 12) {
                Text("친구의 색").font(.system(size: 13, weight: .medium))
                HStack(spacing: 16) {
                    ForEach(PetPalette.colors, id: \.id) { palette in
                        Button { store.setColor(palette.id) } label: {
                            Circle().fill(Color(nsColor: palette.color)).frame(width: 32, height: 32)
                                .overlay { if store.color == palette.id { Image(systemName: "checkmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white) } }
                                .padding(4).overlay(Circle().stroke(store.color == palette.id ? HabitatStyle.green : .clear, lineWidth: 1))
                        }
                        .buttonStyle(.plain).help(Text(palette.name)).accessibilityLabel(Text(palette.name))
                        .accessibilityAddTraits(store.color == palette.id ? .isSelected : [])
                    }
                }.disabled(store.current == nil)
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack { Text("크기"); Spacer(); Text("\(Int(store.habitat.preferences.size * 100))%").monospacedDigit().foregroundStyle(HabitatStyle.muted) }
                Slider(value: Binding(get: { store.habitat.preferences.size }, set: { value in store.updatePreferences { $0.size = value } }), in: 0.7...1.5, step: 0.1)
                    .accessibilityLabel("펫 크기")
            }.font(.system(size: 13))
            Toggle("움직임 줄이기", isOn: Binding(get: { store.habitat.preferences.reducedMotion }, set: { value in store.updatePreferences { $0.reducedMotion = value } }))
                .toggleStyle(.switch).font(.system(size: 13))
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("펫을 잃어버렸어요").font(.system(size: 13))
                    Text("현재 화면의 오른쪽 아래로 이동").font(.system(size: 12)).foregroundStyle(HabitatStyle.muted)
                }
                Spacer()
                Button("찾아주세요") { store.desktop?.resetPosition() }.disabled(store.current == nil)
            }
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("다른 친구로 시작하기").font(.system(size: 13))
                    Text("지금 친구를 보내고 처음부터 다시 시작해요").font(.system(size: 12)).foregroundStyle(HabitatStyle.muted)
                }
                Spacer()
                Button("파양하기", role: .destructive) { confirmingAbandon = true }.disabled(store.current == nil)
            }
            Divider()
            VStack(alignment: .leading, spacing: 4) {
                Label("성장 기록 저장됨", systemImage: "icloud")
                Text("이 Mac에 저장하고, iCloud에 로그인되어 있으면 iCloud에도 보관해요").fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 12)).foregroundStyle(HabitatStyle.muted)
        }
        .padding(32).frame(width: 460).foregroundStyle(HabitatStyle.ink).background { HabitatSurface() }.preferredColorScheme(.dark).tint(HabitatStyle.green)
        .confirmationDialog("친구를 파양할까요?", isPresented: $confirmingAbandon, titleVisibility: .visible) {
            Button("파양하기", role: .destructive) { store.abandon(); dismiss() }
        } message: { Text("지금 친구와 성장 기록이 사라져요. 만난 친구들에도 남지 않고 되돌릴 수 없어요.") }
    }
}

struct PetCollectionView: View {
    @EnvironmentObject private var store: PetStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack { Text("만난 친구들").font(.system(size: 24, weight: .medium)); Spacer(); Button("완료") { dismiss() } }
            Text("다 자란 친구들을 여기에 보관해요").font(.system(size: 12)).foregroundStyle(HabitatStyle.muted)
            if store.habitat.collection.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "leaf").font(.system(size: 30, weight: .ultraLight))
                    Text("아직 보관한 친구가 없어요").font(.system(size: 16, weight: .medium))
                    Text("친구가 다 자란 뒤 새 알을 맞이하면\n이곳에서 다시 볼 수 있어요").multilineTextAlignment(.center).font(.system(size: 12)).lineSpacing(6).foregroundStyle(HabitatStyle.muted)
                }.frame(maxWidth: .infinity).frame(height: 248)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                        ForEach(store.habitat.collection) { pet in
                            VStack(spacing: 8) {
                                PetSceneView(modelID: pet.species, color: pet.color, reducedMotion: true, rare: pet.isRare).frame(height: 140)
                                Text(pet.name ?? String(localized: PetStore.names[pet.species] ?? "작은 친구")).font(.system(size: 12, weight: .medium))
                                Text(pet.adoptedAt, format: .dateTime.year().month().day()).font(.system(size: 12)).foregroundStyle(HabitatStyle.muted)
                            }.padding(12).background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 16))
                        }
                    }
                }.frame(height: 328)
            }
        }.padding(32).frame(width: 500).foregroundStyle(HabitatStyle.ink).background { HabitatSurface() }.preferredColorScheme(.dark)
    }
}

#Preview { ContentView().environmentObject(PetStore(startTimer: false)) }
#Preview("온보딩") { PetOnboardingView().environmentObject(PetStore(startTimer: false)).frame(width: 850, height: 540).background { HabitatSurface() } }
#Preview("설정") { PetSettingsView().environmentObject(PetStore(startTimer: false)) }
struct PetHelpView: View {
    @Environment(\.dismiss) private var dismiss
    private let items: [(icon: String, title: LocalizedStringKey, detail: LocalizedStringKey)] = [
        ("clock", "자라는 방법", "앱을 켜 둔 시간만큼 자라요. 숨겨 두어도 자라고, Mac이 잠자는 동안은 멈춰요."),
        ("hand.tap", "인사하기", "알이나 펫을 클릭하면 반응해요."),
        ("cursorarrow.motionlines", "자리 옮기기", "바탕화면의 알이나 펫을 잡고 드래그하세요."),
        ("menubar.rectangle", "숨기기와 다시 보기", "메뉴 막대의 잎 아이콘에서 켜고 끌 수 있어요."),
        ("pencil", "이름 바꾸기", "이름 옆의 연필을 눌러 새 이름을 적어요."),
        ("scope", "펫이 안 보일 때", "설정의 찾아주세요를 누르면 화면 오른쪽 아래로 돌아와요."),
        ("icloud", "저장", "성장 기록은 이 Mac에 저장돼요. iCloud에 로그인되어 있으면 iCloud에도 보관해서 다른 Mac에서 이어서 키울 수 있어요.")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                Text("도움말").font(.system(size: 24, weight: .medium))
                Spacer()
                Button("완료") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            Divider()
            VStack(alignment: .leading, spacing: 16) {
                ForEach(items, id: \.icon) { item in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: item.icon).font(.system(size: 16)).foregroundStyle(HabitatStyle.secondary).frame(width: 24).padding(.top, 2)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title).font(.system(size: 13, weight: .medium))
                            Text(item.detail).font(.system(size: 12)).foregroundStyle(HabitatStyle.muted).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .padding(32).frame(width: 460).foregroundStyle(HabitatStyle.ink).background { HabitatSurface() }.preferredColorScheme(.dark)
    }
}

#Preview("도움말") { PetHelpView() }
#Preview("만난 친구들") { PetCollectionView().environmentObject(PetStore(startTimer: false)) }
