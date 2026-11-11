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
    @State private var confirmingEgg = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("eolla").font(.system(size: 24, weight: .medium, design: .serif))
                Text("바탕화면 친구").font(.system(size: 12)).foregroundStyle(HabitatStyle.muted).padding(.leading, 12)
                Spacer()
                HStack(spacing: 4) {
                    Button { showingCollection = true } label: {
                        Image(systemName: "square.grid.2x2").frame(width: 36, height: 36)
                    }.help("만난 친구들").accessibilityLabel("만난 친구들")
                    Button { showingSettings = true } label: {
                        Image(systemName: "slider.horizontal.3").frame(width: 36, height: 36)
                    }.help("설정").accessibilityLabel("설정")
                }
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(HabitatStyle.secondary)
                .buttonStyle(.plain)
                .padding(4)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 12))
            }
            .padding(.horizontal, 32).padding(.top, 16).padding(.bottom, 16)
            Rectangle().fill(HabitatStyle.ink.opacity(0.08)).frame(height: 1).padding(.horizontal, 32)
            HStack(spacing: 0) {
                habitat.padding(.leading, 16)
                introduction.frame(width: 256).padding(.leading, 24).padding(.trailing, 40)
            }
            .frame(maxHeight: .infinity)
            HStack {
                Text("앱을 켜 두면, 함께 자라요")
                Spacer()
                Image(systemName: "internaldrive").font(.system(size: 12))
                Text(store.current == nil ? "이 Mac에 자동 저장" : "이 Mac에 저장됨")
            }
            .font(.system(size: 12))
            .foregroundStyle(HabitatStyle.muted)
            .padding(.horizontal, 32).padding(.bottom, 24)
        }
        .foregroundStyle(HabitatStyle.ink)
        .background { HabitatSurface() }
        .containerBackground(.clear, for: .window)
        .preferredColorScheme(.dark)
        .frame(minWidth: 800, minHeight: 560)
        .sheet(isPresented: $showingSettings) { PetSettingsView().environmentObject(store) }
        .sheet(isPresented: $showingCollection) { PetCollectionView().environmentObject(store) }
        .confirmationDialog("새로운 알을 맞이할까요?", isPresented: $confirmingEgg, titleVisibility: .visible) {
            Button("새 알 맞이하기") { store.adopt() }
        } message: { Text("지금 친구는 만난 친구들에 남아요. 바탕화면에는 새로운 알이 놓여요.") }
    }

    private var habitat: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(store.current == nil ? "새로운 알" : store.isVisible ? "바탕화면에 표시 중" : "바탕화면에서 숨김")
                .font(.system(size: 12)).foregroundStyle(HabitatStyle.secondary)
                .padding(.leading, 24).padding(.top, 24)
            Spacer(minLength: 0)
            PetSceneView(modelID: store.modelID, color: store.color, mood: store.mood, reducedMotion: store.reducedMotion, rare: store.current?.isRare ?? false, closeUp: true)
                .frame(maxWidth: .infinity).frame(height: 344)
                .onTapGesture { store.greet() }
                .accessibilityLabel(store.modelID == "egg" ? "작은 점무늬 알" : "함께 자라는 블록 도마뱀")
            Spacer(minLength: 0)
            Text(store.greeting ? (store.modelID == "egg" ? "안에서 작은 기척이 느껴져요" : "인사를 건넸어요") : "클릭해서 인사하기")
                .font(.system(size: 12)).foregroundStyle(HabitatStyle.muted)
                .frame(maxWidth: .infinity).padding(.bottom, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(store.current == nil ? "바탕화면에\n작은 친구 하나" : "오늘의 친구")
                .font(.system(size: 28, weight: .medium)).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
            Text(store.current == nil ? "알을 놓아 두세요.\n함께하는 동안 천천히 깨어나요." : "따로 돌보지 않아도 괜찮아요.\nMac을 쓰는 동안 조금씩 자라요.")
                .font(.system(size: 14)).lineSpacing(6).foregroundStyle(HabitatStyle.secondary).padding(.top, 16)
            VStack(alignment: .leading, spacing: 16) {
                note("cursorarrow.motionlines", "드래그해서 자리 옮기기", "알이나 펫을 직접 잡아 주세요")
                note("menubar.rectangle", "메뉴 막대에서 숨기기", "필요할 때 다시 꺼낼 수 있어요")
            }.padding(.vertical, 32)
            Button {
                if store.current == nil { store.adopt() }
                else { store.updatePreferences { $0.visible.toggle() } }
            } label: {
                HStack {
                    Text(store.current == nil ? "알 놓아 두기" : store.isVisible ? "잠시 숨기기" : "바탕화면에 보이기")
                    Spacer()
                    Image(systemName: store.current == nil ? "plus" : store.isVisible ? "moon" : "sun.max")
                }
                .font(.system(size: 13, weight: .medium)).padding(.horizontal, 16).frame(height: 44)
                .foregroundStyle(HabitatStyle.ink)
                .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain).disabled(store.storageMessage != nil)
            if store.current?.isAdult == true {
                Button("새로운 알 맞이하기") { confirmingEgg = true }.buttonStyle(.plain).font(.system(size: 12)).padding(.top, 16)
            }
            Text(store.storageMessage ?? "로그인 없이 사용할 수 있어요")
                .font(.system(size: 12)).foregroundStyle(HabitatStyle.muted).lineSpacing(4).padding(.top, 12)
        }
    }

    private func note(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 16, weight: .regular)).foregroundStyle(HabitatStyle.secondary).frame(width: 24).padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13, weight: .medium))
                Text(detail).font(.system(size: 12)).foregroundStyle(HabitatStyle.muted)
            }
        }
    }
}

struct PetSettingsView: View {
    @EnvironmentObject private var store: PetStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("설정").font(.system(size: 24, weight: .medium))
                    Text("모습과 움직임").font(.system(size: 12)).foregroundStyle(HabitatStyle.muted)
                }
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
                        .buttonStyle(.plain).help(palette.name).accessibilityLabel(palette.name)
                        .accessibilityAddTraits(store.color == palette.id ? .isSelected : [])
                    }
                }.disabled(store.current == nil)
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack { Text("바탕화면에서의 크기"); Spacer(); Text("\(Int(store.habitat.preferences.size * 100))%").monospacedDigit().foregroundStyle(HabitatStyle.muted) }
                Slider(value: Binding(get: { store.habitat.preferences.size }, set: { value in store.updatePreferences { $0.size = value } }), in: 0.7...1.5, step: 0.1)
                    .accessibilityLabel("펫 크기")
            }.font(.system(size: 13))
            Toggle("움직임 줄이기", isOn: Binding(get: { store.habitat.preferences.reducedMotion }, set: { value in store.updatePreferences { $0.reducedMotion = value } }))
                .toggleStyle(.switch).font(.system(size: 13))
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("바탕화면 위치").font(.system(size: 13))
                    Text("현재 화면의 오른쪽 아래로 이동").font(.system(size: 12)).foregroundStyle(HabitatStyle.muted)
                }
                Spacer()
                Button("자리 되돌리기") { store.desktop?.resetPosition() }.disabled(store.current == nil)
            }
            Divider()
            Label("이 Mac에 자동 저장", systemImage: "internaldrive")
                .font(.system(size: 12)).foregroundStyle(HabitatStyle.muted)
        }
        .padding(32).frame(width: 460).foregroundStyle(HabitatStyle.ink).background { HabitatSurface() }.preferredColorScheme(.dark).tint(HabitatStyle.green)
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
                                Text(PetStore.names[pet.species] ?? "작은 친구").font(.system(size: 12, weight: .medium))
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
#Preview("설정") { PetSettingsView().environmentObject(PetStore(startTimer: false)) }
#Preview("만난 친구들") { PetCollectionView().environmentObject(PetStore(startTimer: false)) }
