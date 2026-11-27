import SwiftUI

// 내 펫 화면(docs/feature-friends.md 5절). 내가 가진 펫을 모두 카드로 보여 주고, 누르면 확인 없이 바로 바탕화면에 데리고 나온다.
// 맨 위에 지금 바탕화면에 나와 있는 펫을 먼저 두고(사용자 요청, 2026-11-17), 그 아래를 자라는 펫(자리 셋)과 다 자란 펫으로 나눈다.
// 나와 있는 펫도 아래 원래 묶음에 "사용 중"으로 남는다(EOLLA-160). 전에는 아래에서 빠져 유일한 어른을 꺼내면 "성장 완료 1" 아래가 비었다.
// 아래 카드는 입양한 순서로 두어 펫을 바꿔도 자리가 그대로이고 "사용 중" 표시만 옮겨 간다.
// 문 앞 알("사용 가능")과 빈 자리("비어 있음")도 카드로 보여 자리 셋 규칙이 눈에 보이게 한다. 나와 있는 펫이 자라는 중이면 자리 하나를 차지한다.
// 다 자란 펫은 자리를 차지하지 않아 몇 마리든 모이므로 종마다 묶어 보인다(사용자 요청, 2026-11-17). 종 순서는 도감과 같다.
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
                        LazyVGrid(columns: columns, spacing: 16) { card(current, order: 0) }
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
                    heading("성장 완료", count: Text("\(grown.count)"))
                    if grown.isEmpty {
                        Text("어른이 된 펫은 여기에 종마다 모여요. 언제든 다시 데리고 나올 수 있어요.")
                            .petFont(13).foregroundStyle(HabitatStyle.muted)
                    } else {
                        VStack(alignment: .leading, spacing: 28) {
                            ForEach(Self.bySpecies(grown), id: \.species) { group in
                                VStack(alignment: .leading, spacing: 12) {
                                    speciesHeading(group.species, count: group.pets.count)
                                    LazyVGrid(columns: columns, spacing: 16) {
                                        ForEach(Array(group.pets.enumerated()), id: \.element.id) { index, pet in card(pet, order: 1 + raising.count + index) }
                                    }
                                }
                            }
                        }
                        .padding(.top, 8)
                    }
                }
            }
        }
    }

    // 성장 완료 안의 종 묶음 제목. 큰 묶음 제목보다 한 단계 작게 둔다.
    private func speciesHeading(_ species: String, count: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: PetContent.species(species).map { PetContent.localized($0.name) } ?? species).petFont(14, .semibold)
            Text(verbatim: "\(count)").petFont(12.5, .medium).monospacedDigit().foregroundStyle(HabitatStyle.muted)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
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
                Text("새로운 펫이 찾아왔어요!").petFont(15, .semibold).lineLimit(1)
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
        .accessibilityLabel(Text("새로운 펫이 찾아왔어요!, 사용 가능"))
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
    let bringOut: () -> Void
    @State private var hovering = false

    static let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

    private var speciesName: String { PetContent.species(pet.species).map { PetContent.localized($0.name) } ?? "" }

    // 둘째 줄은 모든 카드가 "종, 단계"다(EOLLA-31). 알은 종을 숨겨 단계만 적는다.
    // 전에는 다 자란 펫이 "성장 완료" 묶음에 있다고 보고 종 이름만 적어(2026-11-17), 맨 위 "현재 펫" 칸의 어른은 단계가 어디에도 보이지 않았다.
    private var kind: String {
        pet.stage.revealsSpecies ? speciesName + PetContent.listSeparator + pet.stage.title : pet.stage.title
    }

    // 셋째 줄. 성장까지 남은 시간은 보이지 않기로 해서(사용자 결정, 2026-11-17) 그 펫과 함께한 시간을 적는다. 알은 깬 뒤부터 세므로 알 문구를 적는다.
    private func detail(_ now: Date) -> String {
        pet.eggLabel ?? PetStore.togetherShortLabel(since: pet.togetherSince, now: now)
    }

    var body: some View {
        Button(action: { if !out { bringOut() } }) {
            VStack(spacing: 0) {
                PetPortrait(modelID: pet.modelID, color: pet.sceneColor, rare: pet.isRare, order: order)
                    .frame(height: 180)
                    .overlay(alignment: .topTrailing) {
                        if out { PetCardBadge(title: "사용 중") }
                        if waiting { PetCardBadge(title: "자리를 기다려요") }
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
            .background { Self.shape.fill(LinearGradient(colors: [.white.opacity(out ? 0.11 : 0.07), .white.opacity(0.02)], startPoint: .top, endPoint: .bottom)) }
            .overlay {
                let edge = pet.isRare ? HabitatStyle.gold : Color.white
                Self.shape.strokeBorder(LinearGradient(colors: [edge.opacity(out ? 0.5 : hovering ? 0.32 : 0.18), edge.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            }
            .contentShape(Self.shape)
        }
        .buttonStyle(.plain)
        .disabled(waiting)
        .opacity(waiting ? 0.45 : 1)
        // 누르면 데리고 나오는 카드라 손가락 커서를 보인다. 나와 있는 펫은 눌러도 아무 일이 없어 화살표로 둔다.
        .pointerStyle(out || waiting ? nil : .link)
        // 나와 있는 펫은 눌러도 아무 일이 없다. 막아 두면 카드가 흐려져서 대신 동작에서 거른다.
        .scaleEffect(hovering && !out && !waiting && !calm ? 1.025 : 1)
        .animation(.easeOut(duration: 0.2), value: hovering)
        .onHover { hovering = $0 }
        .help(waiting ? Text("자리가 나면 저절로 들어와요") : out ? Text("사용 중") : Text("사용하기"))
        // 카드 하나를 한 번에 읽고, 누르면 데리고 나온다.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [pet.name ?? speciesName, kind, detail(.now)].joined(separator: PetContent.listSeparator)))
        .accessibilityValue(waiting ? Text("자리를 기다려요") : out ? Text("사용 중") : Text(""))
        .accessibilityHint(out || waiting ? Text("") : Text("사용하기"))
        .accessibilityAddTraits(.isButton)
        .accessibilityInputLabels([Text(verbatim: pet.name ?? speciesName)])
    }
}

#Preview("내 펫") { PetMyPetsView().environmentObject(PetStore(startTimer: false)).frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() } }
