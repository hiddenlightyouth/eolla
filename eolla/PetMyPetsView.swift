import SwiftUI

// 내 펫 화면(docs/feature-friends.md 5절). 내가 가진 펫을 모두 카드로 보여 주고, 누르면 확인 없이 바로 바탕화면에 데리고 나온다.
// 지금 나와 있는 펫이 어른이면 "현재 펫" 카드 안 아래쪽에 모습 고르기(PetLookPicker)를 달아 고른 모습이 바로 바탕화면에 보인다(EOLLA-204, 윤환 의견 2026-12-01).
// 처음에는 카드를 누르면 확인 창이 떴지만, 바로 보여 주고 고르기는 밑에 다는 쪽으로 바꿨다.
// 맨 위에 지금 바탕화면에 나와 있는 펫을 먼저 두고(사용자 요청, 2026-11-17), 그 아래를 자라는 펫(자리 셋)과 다 자란 펫으로 나눈다.
// 나와 있는 펫도 아래 원래 묶음에 "사용 중"으로 남는다(EOLLA-160). 전에는 아래에서 빠져 유일한 어른을 꺼내면 "성장 완료 1" 아래가 비었다.
// 아래 카드는 입양한 순서로 두어 펫을 바꿔도 자리가 그대로이고 "사용 중" 표시만 옮겨 간다.
// 문 앞 알("사용 가능")과 빈 자리("비어 있음")도 카드로 보여 자리 셋 규칙이 눈에 보이게 한다. 나와 있는 펫이 자라는 중이면 자리 하나를 차지한다.
// 다 자란 펫은 자리를 차지하지 않아 몇 마리든 모이므로 종마다 묶어 보인다(사용자 요청, 2026-11-17). 종 순서는 도감과 같다.
// 종마다 카드 하나에 모으고 다른 색 펫은 카드 안에서 넘겨 본다(PetSpeciesCard, EOLLA-39).
// 도감은 만난 종의 기록이고, 이 화면은 내 펫 목록이다.
struct PetMyPetsView: View {
    @EnvironmentObject private var store: PetStore
    var onClose: () -> Void = {}
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 16), count: 3)

    // 아래 묶음의 카드 순서. 입양한 때, 같으면 ID 순서다. PetStore.allPets는 나온 펫이 맨 앞이고 최근에 나온 순서라,
    // 그대로 쓰면 누를 때마다 카드가 첫 칸으로 뛴다(EOLLA-160).
    private static func adopted(_ a: PetRecord, _ b: PetRecord) -> Bool {
        a.adoptedAt != b.adoptedAt ? a.adoptedAt < b.adoptedAt : a.id.uuidString < b.id.uuidString
    }

    // 다 자란 펫을 종마다 묶는다. 종 순서는 종족 파일 순서(도감 순서)이고, 묶음 안은 입양한 순서다.
    private static func bySpecies(_ pets: [PetRecord]) -> [(species: String, pets: [PetRecord])] {
        let order = Dictionary(PetContent.allFamilies.flatMap(\.species).enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        return Dictionary(grouping: pets, by: \.species)
            .map { (species: $0.key, pets: $0.value) }
            .sorted { (order[$0.species] ?? .max, $0.species) < (order[$1.species] ?? .max, $1.species) }
    }

    var body: some View {
        let current = store.current
        let pets = store.allPets.sorted(by: Self.adopted)
        let raising = pets.filter { !$0.isGrown }
        let grown = pets.filter(\.isGrown)
        let empty = max(0, PetStore.raisingLimit - store.raisingCount - (store.doorEgg != nil && store.hasRoom ? 1 : 0))
        PetPage(title: "내 펫", width: 920, onClose: onClose) {
            VStack(alignment: .leading, spacing: 40) {
                if let current {
                    VStack(alignment: .leading, spacing: 14) {
                        heading("현재 펫", count: nil)
                        LazyVGrid(columns: columns, spacing: 16) {
                            // 어른이면 카드 안 아래쪽에 모습 고르기. 고르면 바로 바탕화면에 그 모습으로 보이고 펫마다 저장된다.
                            PetSwitchCard(pet: current, out: true, order: 0, calm: store.reducedMotion,
                                          footer: current.isGrown ? AnyView(PetLookPicker(pet: current, calm: store.reducedMotion) { store.setLook($0, id: current.id) }) : nil, showsLook: false) {}
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 14) {
                    heading("성장 중", count: Text("\(store.raisingCount)/\(PetStore.raisingLimit)"))
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(Array(raising.enumerated()), id: \.element.id) { index, pet in card(pet, order: 1 + index) }
                        if let egg = store.doorEgg { eggCard(egg) }
                        ForEach(0..<empty, id: \.self) { _ in emptyCard }
                        // 두 Mac 기록을 합쳐 자리가 넘친 펫. 흐리게 보이고 누를 수 없다. 자리가 나면 저절로 들어온다.
                        ForEach(Array(store.waitingPets.enumerated()), id: \.element.id) { index, pet in waitingCard(pet, order: 1 + raising.count + index) }
                    }
                }
                VStack(alignment: .leading, spacing: 14) {
                    heading("어른", count: Text("\(grown.count)"))
                    if grown.isEmpty {
                        Text("어른이 된 펫은 여기에 품종마다 모여요. 언제든 다시 바탕화면에 표시할 수 있어요.")
                            .petFont(13).foregroundStyle(HabitatStyle.muted)
                    } else {
                        // 종마다 카드 하나. 같은 종의 다른 색 펫은 카드 안 털색 동그라미와 꺾쇠로 넘겨 본다(EOLLA-39).
                        // 전에는 펫마다 카드를 두고 종마다 제목을 달아, 어른이 많으면 끝없이 길었다.
                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(Array(Self.bySpecies(grown).enumerated()), id: \.element.species) { index, group in
                                // 처음 보이는 펫은 그 종에서 가장 최근에 나온 펫이다(PetStore.allPets 순서).
                                let recent = store.allPets.first { $0.species == group.species }?.id ?? group.pets[0].id
                                PetSpeciesCard(pets: PetCoats.ordered(group.pets), recent: recent, currentID: current?.id,
                                               order: 1 + raising.count + index, calm: store.reducedMotion) { id in
                                    store.bringOut(id: id, source: "my_pets")
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func heading(_ title: LocalizedStringKey, count: Text?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title).petFont(17, .semibold)
            count?.petFont(14, .medium).monospacedDigit().foregroundStyle(HabitatStyle.secondary)
            Rectangle().fill(LinearGradient(colors: [.white.opacity(0.14), .clear], startPoint: .leading, endPoint: .trailing)).frame(height: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func card(_ pet: PetRecord, order: Int) -> some View {
        PetSwitchCard(pet: pet, out: store.current?.id == pet.id, order: order, calm: store.reducedMotion) {
            store.bringOut(id: pet.id, source: "my_pets")
        }
    }

    private func eggCard(_ egg: PetRecord) -> some View {
        VStack(spacing: 0) {
            PetPortrait(modelID: "egg", color: egg.sceneColor, fill: 0.5)
                .frame(height: 180)
                .overlay(alignment: .topTrailing) { PetCardBadge(title: "사용 가능", color: HabitatStyle.gold) }
            VStack(spacing: 8) {
                Text("새 알이 도착했어요").petFont(15, .semibold).lineLimit(1)
                Button { store.takeDoorEgg() } label: {
                    Text(store.hasRoom ? "알 받기" : "자리가 없어요").petFont(12.5, .medium)
                        .padding(.horizontal, 14).frame(height: 30).contentShape(Capsule())
                }
                .buttonStyle(.plain).petPointer().petGlass(in: Capsule())
                .disabled(!store.hasRoom).opacity(store.hasRoom ? 1 : 0.5)
            }
            .frame(height: 78, alignment: .top).padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
        .background { PetSwitchCard.shape.fill(.white.opacity(0.05)) }
        .overlay { PetSwitchCard.shape.strokeBorder(HabitatStyle.gold.opacity(0.35), lineWidth: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("새 알이 도착했어요, 사용 가능"))
    }

    private func waitingCard(_ pet: PetRecord, order: Int) -> some View {
        PetSwitchCard(pet: pet, out: false, order: order, calm: store.reducedMotion, waiting: true) {}
    }

    private var emptyCard: some View {
        VStack(spacing: 8) {
            Text("비어 있음").petFont(13).foregroundStyle(HabitatStyle.muted)
        }
        .frame(maxWidth: .infinity).frame(height: 268)
        .overlay { PetSwitchCard.shape.strokeBorder(.white.opacity(0.13), style: StrokeStyle(lineWidth: 1, dash: [3, 4])) }
        .accessibilityElement(children: .combine)
    }
}

// 펫 카드 하나. 누르면 바로 데리고 나온다. 나와 있는 펫은 "사용 중" 표시만 한다.
struct PetSwitchCard: View {
    let pet: PetRecord
    let out: Bool
    let order: Int
    let calm: Bool
    // 자리를 기다리는 펫(PetStore.waitingPets). 흐리게 보이고 누를 수 없다.
    var waiting = false
    // 카드 안 아래쪽에 붙이는 것. 현재 펫이 어른이면 모습 고르기다(EOLLA-204). 카드를 누르는 버튼 밖에 두어 그 안의 버튼이 따로 눌린다.
    var footer: AnyView? = nil
    // 그림 왼쪽 아래 "아기 모습", "꼬마 모습" 표시. 모습 고르기가 붙은 현재 펫 카드는 고르기가 같은 것을 보여 끈다.
    var showsLook = true
    let bringOut: () -> Void
    @State private var hovering = false

    // 어른이 고른 모습의 표시("아기 모습", "꼬마 모습"). 어른 모습이면 없다.
    private var look: LocalizedStringKey? {
        guard pet.isGrown else { return nil }
        switch pet.shownStage {
        case .baby: return "아기 모습"
        case .little: return "꼬마 모습"
        default: return nil
        }
    }

    // VoiceOver 이름에 넣는 고른 모습.
    private var lookLabel: [String] {
        guard pet.isGrown, pet.shownStage != .grown else { return [] }
        return [pet.shownStage == .baby ? String(localized: "아기 모습") : String(localized: "꼬마 모습")]
    }

    // 누를 수 있는지. 나와 있는 펫은 눌러도 아무 일이 없다(모습은 현재 펫 카드 밑에서 고른다).
    private var tappable: Bool { !waiting && !out }

    static let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

    private var speciesName: String { PetContent.species(pet.species).map { PetContent.localized($0.name) } ?? "" }

    // 둘째 줄은 모든 카드가 "종, 단계"다(EOLLA-31). 알은 종을 숨겨 단계만 적는다.
    // 전에는 다 자란 펫이 "어른" 묶음에 있다고 보고 종 이름만 적어(2026-11-17), 맨 위 "현재 펫" 칸의 어른은 단계가 어디에도 보이지 않았다.
    private var kind: String {
        pet.stage.revealsSpecies ? speciesName + PetContent.listSeparator + pet.stage.title : pet.stage.title
    }

    // 셋째 줄. 성장까지 남은 시간은 보이지 않기로 해서(사용자 결정, 2026-11-17) 그 펫과 함께한 시간을 적는다. 알은 깬 뒤부터 세므로 알 문구를 적는다.
    private func detail(_ now: Date) -> String {
        pet.eggLabel ?? PetStore.togetherShortLabel(since: pet.togetherSince, now: now)
    }

    var body: some View {
        VStack(spacing: 0) {
            Button(action: { if tappable { bringOut() } }) {
                VStack(spacing: 0) {
                    PetPortrait(modelID: pet.modelID, color: pet.sceneColor, rare: pet.isRare, order: order, blend: true)
                        .frame(height: 180)
                        .overlay(alignment: .topTrailing) {
                            if out { PetCardBadge(title: "사용 중") }
                            if waiting { PetCardBadge(title: "대기 중") }
                        }
                        // 어른이 아기나 꼬마 모습을 고르면 그림이 그 모습이라, 글("종, 어른")과 어긋나 보이지 않게 고른 모습을 적는다(EOLLA-204).
                        .overlay(alignment: .bottomLeading) {
                            if let look, showsLook { PetCardBadge(title: look, color: HabitatStyle.secondary) }
                        }
                    VStack(spacing: 5) {
                        HStack(spacing: 4) {
                            Text(verbatim: pet.name ?? speciesName).petFont(15, .semibold).lineLimit(1)
                            if pet.isRare { Image(systemName: "sparkle").font(.system(size: 10, weight: .semibold)).foregroundStyle(HabitatStyle.gold).accessibilityLabel("특별 무늬") }
                        }
                        Text(verbatim: kind).petFont(12.5).foregroundStyle(HabitatStyle.secondary).lineLimit(1)
                        TimelineView(.periodic(from: .now, by: 60)) { timeline in
                            Text(verbatim: detail(timeline.date)).petFont(12.5).monospacedDigit().foregroundStyle(HabitatStyle.muted).lineLimit(1)
                        }
                        // 나와 있는 펫은 오른쪽 위 "사용 중" 표시로 충분해 글을 두지 않는다. 다른 펫의 "사용하기"는 눈에 띄지 않게 옅게 두고 포인터를 올리면 밝힌다.
                    }
                    .frame(height: 78, alignment: .top).padding(.top, 10)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(waiting)
            // 누르면 데리고 나오는 카드라 손가락 커서를 보인다. 나와 있는 펫은 눌러도 아무 일이 없어 화살표로 둔다.
            .pointerStyle(tappable ? .link : nil)
            .help(waiting ? Text("자리가 나면 저절로 들어와요") : out ? Text("사용 중") : Text("사용하기"))
            // 카드 하나를 한 번에 읽고, 누르면 데리고 나온다. 아래 모습 고르기는 따로 읽는다.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: ([pet.name ?? speciesName, kind] + lookLabel + [detail(.now)]).joined(separator: PetContent.listSeparator)))
            .accessibilityValue(waiting ? Text("대기 중") : out ? Text("사용 중") : Text(""))
            .accessibilityHint(tappable ? Text("사용하기") : Text(""))
            .accessibilityAddTraits(.isButton)
            .accessibilityInputLabels([Text(verbatim: pet.name ?? speciesName)])
            if let footer {
                footer.padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 16)
            }
        }
        .frame(maxWidth: .infinity)
        .background { Self.shape.fill(LinearGradient(colors: [.white.opacity(out ? 0.11 : 0.07), .white.opacity(0.02)], startPoint: .top, endPoint: .bottom)) }
        .overlay {
            let edge = pet.isRare ? HabitatStyle.gold : Color.white
            Self.shape.strokeBorder(LinearGradient(colors: [edge.opacity(out ? 0.5 : hovering ? 0.32 : 0.18), edge.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
        }
        .contentShape(Self.shape)
        .opacity(waiting ? 0.45 : 1)
        // 나와 있는 펫은 눌러도 아무 일이 없다. 막아 두면 카드가 흐려져서 대신 동작에서 거른다.
        .scaleEffect(hovering && tappable && !calm ? 1.025 : 1)
        .animation(.easeOut(duration: 0.2), value: hovering)
        .onHover { hovering = $0 }
    }
}

// 어른 종 카드(EOLLA-39). 같은 종의 어른을 한 카드에 모으고, 털색 동그라미와 그림 양옆 꺾쇠로 다른 색 펫을 넘겨 본다.
// 카드를 누르면 지금 보이는 펫이 바로 나온다(EOLLA-204의 바로 나오기 그대로). 보던 펫이 사라지면(합치기, 재설정) 가장 최근에 나온 펫으로 돌아간다.
struct PetSpeciesCard: View {
    // PetCoats.ordered 순서. 비어 있지 않다.
    let pets: [PetRecord]
    let recent: UUID
    let currentID: UUID?
    let order: Int
    let calm: Bool
    let bringOut: (UUID) -> Void
    @State private var chosen: UUID?
    @State private var hovering = false

    var body: some View {
        let shown = pets.first { $0.id == chosen } ?? pets.first { $0.id == recent } ?? pets[0]
        let colors = PetContent.species(shown.species)?.colors ?? []
        PetSwitchCard(pet: shown, out: currentID == shown.id, order: order, calm: calm,
                      footer: !colors.isEmpty ? AnyView(PetCoatPicker(colors: colors, pets: pets, shown: shown.id, calm: calm) { chosen = $0 }) : nil) {
            bringOut(shown.id)
        }
        .overlay(alignment: .top) {
            if pets.count > 1 {
                PetCoatArrows(visible: hovering) { delta in chosen = PetCoats.step(pets, from: shown.id, by: delta) }
                    .frame(height: 180)
            }
        }
        .onHover { hovering = $0 }
    }
}

// 어른의 모습 고르기(EOLLA-204). Apple 에어팟 설정의 듣기 모드처럼 긴 알약 트랙 안에 아기, 꼬마, 어른 그림을 두고,
// 고른 칸에 알약이 미끄러져 옮겨 간다. 단계 이름은 트랙 아래에 둔다(윤환 참고 화면, 2026-12-01). 현재 펫 카드 안 아래쪽에 단다.
// 그림은 단계마다 높이를 달리하고(32, 39, 46) 바닥을 맞춰 자람이 보인다. 고르지 않은 그림은 색을 두고 조금 작고 흐리게만 한다(흑백은 고장 난 것처럼 보였다).
// 트랙과 알약은 카드와 같은 반투명 흰색으로 칠해 카드 위에 떠 보이지 않게 한다. 처음의 짙은 회색 트랙과 검은 알약은 카드 위에 따로 붙인 것처럼 보였다(윤환 의견, 2026-12-01).
// 알약은 칸마다 따로 두지 않고 트랙 뒤에 하나만 두어 고른 칸 위치로 옮긴다. 칸마다 matchedGeometryEffect로 두었을 때는 옮겨 가는 동안 앞뒤 알약이 겹쳐 흐려 보였다.
// 고르면 바로 저장하고 바탕화면에 그 모습이 보인다(PetStore.setLook). 다시 고르기 전까지 그대로다.
struct PetLookPicker: View {
    let pet: PetRecord
    var calm = false
    let choose: (PetStage) -> Void

    private static func height(_ look: PetStage) -> CGFloat { look == .baby ? 32 : look == .little ? 39 : 46 }
    private static let inset: CGFloat = 4
    private static let motion = Animation.spring(response: 0.42, dampingFraction: 0.86)

    var body: some View {
        let chosen = pet.shownStage
        let looks = PetRecord.looks
        let index = CGFloat(looks.firstIndex(of: chosen) ?? looks.count - 1)
        VStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(looks, id: \.self) { look in
                    let selected = chosen == look
                    Button { choose(look) } label: {
                        PetPortrait(modelID: pet.modelID(for: look), color: pet.sceneColor, rare: pet.isRare, fill: 0.95)
                            .frame(width: Self.height(look) * 2, height: Self.height(look))
                            .scaleEffect(selected || calm ? 1 : 0.92, anchor: .bottom)
                            .opacity(selected ? 1 : 0.7)
                            .frame(maxWidth: .infinity).frame(height: 50, alignment: .bottom)
                            .frame(height: 60)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain).petPointer()
                    .accessibilityLabel(Text(verbatim: look.title))
                    .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                }
            }
            .background(alignment: .leading) {
                // 고른 칸 알약. 칸 너비는 트랙을 셋으로 나눈 값이다.
                GeometryReader { proxy in
                    let width = proxy.size.width / CGFloat(looks.count)
                    Capsule()
                        .fill(LinearGradient(colors: [.white.opacity(0.2), .white.opacity(0.11)], startPoint: .top, endPoint: .bottom))
                        .overlay { Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom), lineWidth: 1) }
                        .shadow(color: .black.opacity(0.22), radius: 6, y: 2)
                        .frame(width: width, height: proxy.size.height)
                        .offset(x: width * index)
                }
            }
            .padding(Self.inset)
            // 트랙은 카드보다 살짝 어둡게 파인 홈처럼 채우기만 한다. 트랙 테두리는 양끝에 세로 줄이 비쳤다(2026-12-01 캡처).
            .background(Capsule().fill(.black.opacity(0.2)))
            // 이름은 트랙 아래에 칸마다 둔다. VoiceOver는 위 버튼이 같은 이름을 읽으므로 숨긴다.
            HStack(spacing: 0) {
                ForEach(looks, id: \.self) { look in
                    Text(verbatim: look.title).petFont(14, .semibold)
                        .foregroundStyle(chosen == look ? HabitatStyle.ink : HabitatStyle.muted)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, Self.inset)
            .accessibilityHidden(true)
        }
        // 고른 칸이 바뀌면 알약, 그림 크기, 글자 색이 같은 용수철로 함께 움직인다. 움직임 줄이기에서는 바로 바뀐다.
        .animation(calm ? nil : Self.motion, value: chosen)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("모습"))
    }
}

#Preview("모습 고르기") {
    var pet = PetRecord(species: "gecko", family: "lizard")
    pet.hatched = true
    pet.activeSeconds = PetStage.grown.start
    return PetLookPicker(pet: pet) { _ in }.frame(width: 280).padding()
}

#Preview("내 펫") { PetMyPetsView().environmentObject(PetStore(startTimer: false)).frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() } }
