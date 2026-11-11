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
            // 온보딩에는 로고와 조작 버튼을 두지 않는다.
            if store.current != nil {
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: "eolla").font(.system(size: 24, weight: .medium, design: .serif))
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
                    HStack(spacing: 0) {
                        habitat.padding(.leading, 16)
                        introduction.frame(width: 256).padding(.leading, 24).padding(.trailing, 40)
                    }
                    .frame(maxHeight: .infinity)
                }
                .transition(.opacity)
            }
        }
        // 분양과 파양으로 화면이 바뀔 때 천천히 번갈아 나타난다.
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

// 펫이 없을 때의 첫 화면. 알 도착, 다 자란 모습 미리 보기, iCloud 보관 동의, 이름 짓기를 "다음"으로 넘긴다.
struct PetOnboardingView: View {
    @EnvironmentObject private var store: PetStore
    @State private var step = 0
    // 한 단계 안에서 펫, 제목, 본문, 다음 버튼 순서로 하나씩 나타난다.
    @State private var reveal = 0
    @State private var floating = false
    @State private var species = PetStore.species[0]
    @State private var name = ""
    @State private var keepInCloud = false
    @State private var sequence: Task<Void, Never>?
    @FocusState private var nameFocused: Bool

    private var calm: Bool { store.reducedMotion }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            PetSceneView(modelID: step == 1 ? species : "egg", mood: step == 0 && reveal >= 3 ? .happy : .idle, reducedMotion: calm, closeUp: true)
                .frame(width: 320, height: 264)
                .opacity(reveal >= 1 ? (step == 1 ? 0.55 : 1) : 0)
                .scaleEffect(reveal >= 1 || calm ? 1 : (step == 1 ? 0.9 : 0.96))
                // 알은 위에서 내려앉고, 나머지는 살짝 떠오른다.
                .offset(y: reveal >= 1 || calm ? 0 : (step == 0 ? -72 : 12))
                .offset(y: calm ? 0 : (floating ? -5 : 5))
                .accessibilityLabel(step == 1 ? "다 자란 모습" : "작은 점무늬 알")
            Text(title)
                .font(.system(size: 28, weight: .medium)).lineSpacing(4).multilineTextAlignment(.center)
                .frame(height: 80)
                .modifier(Reveal(shown: reveal >= 2, calm: calm))
            Group {
                if step == 3 {
                    HStack(spacing: 8) {
                        TextField("이름", text: $name)
                            .textFieldStyle(.plain).multilineTextAlignment(.center)
                            .font(.system(size: 20, weight: .medium)).frame(width: 160, height: 36)
                            .focused($nameFocused)
                            .onChange(of: name) { _, value in name = String(value.prefix(PetStore.nameLimit)) }
                            .overlay(alignment: .bottom) { Rectangle().fill(HabitatStyle.ink.opacity(0.2)).frame(height: 1) }
                            .accessibilityLabel("펫 이름")
                        Button { withAnimation(.easeInOut(duration: 0.25)) { name = PetStore.randomNames.randomElement()! } } label: {
                            Image(systemName: "dice").font(.system(size: 16)).foregroundStyle(HabitatStyle.secondary).frame(width: 36, height: 36)
                        }
                        .buttonStyle(.plain).help("다른 이름").accessibilityLabel("다른 이름")
                    }
                    .padding(.leading, 44)
                } else {
                    Text(detail)
                        .font(.system(size: 14)).lineSpacing(6).multilineTextAlignment(.center)
                        .foregroundStyle(HabitatStyle.secondary)
                }
            }
            .frame(height: 64, alignment: .top)
            .modifier(Reveal(shown: reveal >= 3, calm: calm))
            Group {
                if let message = store.storageMessage {
                    Text(message).font(.system(size: 12)).foregroundStyle(HabitatStyle.muted)
                } else if step == 2 {
                    HStack(spacing: 12) {
                        Button { keepInCloud = false; go(to: 3) } label: {
                            Text("이 Mac에만").font(.system(size: 13, weight: .medium)).foregroundStyle(HabitatStyle.secondary)
                                .frame(width: 140, height: 44).contentShape(Rectangle())
                        }
                        Button { keepInCloud = true; go(to: 3) } label: {
                            Text("iCloud에 보관").font(.system(size: 13, weight: .medium)).foregroundStyle(HabitatStyle.ink)
                                .frame(width: 140, height: 44)
                                .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    .buttonStyle(.plain).disabled(reveal < 4)
                } else {
                    Button { step == 3 ? finish() : go(to: step + 1) } label: {
                        HStack(spacing: 6) {
                            Text(step == 3 ? "완료" : "다음")
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                        }
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(HabitatStyle.ink)
                        .padding(.horizontal, 20).frame(height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).keyboardShortcut(.defaultAction)
                    .disabled(reveal < 4)
                }
            }
            .frame(height: 44)
            .modifier(Reveal(shown: reveal >= 4, calm: calm))
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.bottom, 24)
        .onAppear {
            species = store.drawSpecies()
            name = PetStore.randomNames.randomElement()!
            if !calm { withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { floating = true } }
            sequence = Task { await appear() }
        }
        .onDisappear { sequence?.cancel() }
    }

    private var title: LocalizedStringKey {
        switch step {
        case 0: "알이 도착했어요"
        case 1: "저는 다 자라면 이렇게 생겼어요"
        case 2: "제 성장 기록을 iCloud에 보관할까요?"
        default: "제 이름은 무엇인가요?"
        }
    }

    private var detail: LocalizedStringKey {
        switch step {
        case 0: "안에서 작은 기척이 느껴져요"
        case 1: "오랫동안 저를 책임져주세요."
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
        if step == 3 { nameFocused = true }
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
            store.adopt(species: species, name: trimmed.isEmpty ? nil : trimmed)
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
            Toggle("iCloud에 보관", isOn: Binding(get: { store.cloudSync }, set: { store.setCloudSync($0) }))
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
                Label("성장 기록 저장됨", systemImage: store.cloudSync ? "icloud" : "internaldrive")
                Text(store.cloudSync ? "이 Mac과 iCloud에 보관해요" : "이 Mac에만 저장해요")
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
        ("icloud", "저장", "성장 기록은 이 Mac에 저장돼요. 설정에서 iCloud에 보관을 켜면 다른 Mac에서 이어서 키울 수 있어요.")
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
