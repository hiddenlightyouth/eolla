import SwiftUI

// 내 펫 화면(docs/feature-friends.md 5절). 내가 가진 펫을 모두 카드로 보여 주고, 누르면 확인 창(PetBringOutSheet)을 거쳐 바탕화면에 표시한다.
// 전에는 확인 없이 바로 바꿨다. 어른은 확인 창에서 보일 모습(아기, 꼬마, 어른)도 고른다(EOLLA-204, 사용자 결정 2026-11-30).
// 맨 위에 지금 바탕화면에 나와 있는 펫을 먼저 두고(사용자 요청, 2026-11-17), 그 아래를 자라는 펫(자리 셋)과 다 자란 펫으로 나눈다.
// 나와 있는 펫도 아래 원래 묶음에 "사용 중"으로 남는다(EOLLA-160). 전에는 아래에서 빠져 유일한 어른을 꺼내면 "성장 완료 1" 아래가 비었다.
// 아래 카드는 입양한 순서로 두어 펫을 바꿔도 자리가 그대로이고 "사용 중" 표시만 옮겨 간다.
// 문 앞 알("사용 가능")과 빈 자리("비어 있음")도 카드로 보여 자리 셋 규칙이 눈에 보이게 한다. 나와 있는 펫이 자라는 중이면 자리 하나를 차지한다.
// 다 자란 펫은 자리를 차지하지 않아 몇 마리든 모이므로 종마다 묶어 보인다(사용자 요청, 2026-11-17). 종 순서는 도감과 같다.
// 도감은 만난 종의 기록이고, 이 화면은 내 펫 목록이다.
struct PetMyPetsView: View {
    @EnvironmentObject private var store: PetStore
    var onClose: () -> Void = {}
    // 클릭해서 확인 창을 띄운 펫.
    @State private var asking: PetRecord?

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
                    heading("어른", count: Text("\(grown.count)"))
                    if grown.isEmpty {
                        Text("어른이 된 펫은 여기에 품종마다 모여요. 언제든 다시 바탕화면에 표시할 수 있어요.")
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
        .sheet(item: $asking) { pet in
            let out = store.current?.id == pet.id
            PetBringOutSheet(pet: pet, out: out, currentName: store.current?.name, calm: store.reducedMotion) { look in
                if pet.isGrown { store.setLook(look, id: pet.id) }
                if !out { store.bringOut(id: pet.id, source: "my_pets") }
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
            asking = pet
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

// 펫 카드 하나. 누르면 확인 창을 띄운다. 나와 있는 펫은 "사용 중" 표시를 하고, 어른이면 눌러서 모습만 바꾼다(EOLLA-204).
struct PetSwitchCard: View {
    let pet: PetRecord
    let out: Bool
    let order: Int
    let calm: Bool
    // 자리를 기다리는 펫(PetStore.waitingPets). 흐리게 보이고 누를 수 없다.
    var waiting = false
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

    // 누를 수 있는지. 나와 있는 자라는 펫은 바꿀 것이 없어 눌러도 아무 일이 없다.
    private var tappable: Bool { !waiting && (!out || pet.isGrown) }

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
        Button(action: { if tappable { bringOut() } }) {
            VStack(spacing: 0) {
                PetPortrait(modelID: pet.modelID, color: pet.sceneColor, rare: pet.isRare, order: order)
                    .frame(height: 180)
                    .overlay(alignment: .topTrailing) {
                        if out { PetCardBadge(title: "사용 중") }
                        if waiting { PetCardBadge(title: "대기 중") }
                    }
                    // 어른이 아기나 꼬마 모습을 고르면 그림이 그 모습이라, 글("종, 어른")과 어긋나 보이지 않게 고른 모습을 적는다(EOLLA-204).
                    .overlay(alignment: .bottomLeading) {
                        if let look { PetCardBadge(title: look, color: HabitatStyle.secondary) }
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
        // 누르면 확인 창이 뜨는 카드라 손가락 커서를 보인다. 나와 있는 자라는 펫은 눌러도 아무 일이 없어 화살표로 둔다.
        .pointerStyle(tappable ? .link : nil)
        // 나와 있는 자라는 펫은 눌러도 아무 일이 없다. 막아 두면 카드가 흐려져서 대신 동작에서 거른다.
        .scaleEffect(hovering && tappable && !calm ? 1.025 : 1)
        .animation(.easeOut(duration: 0.2), value: hovering)
        .onHover { hovering = $0 }
        .help(waiting ? Text("자리가 나면 저절로 들어와요") : out ? (pet.isGrown ? Text("모습 바꾸기") : Text("사용 중")) : Text("사용하기"))
        // 카드 하나를 한 번에 읽고, 누르면 확인 창을 띄운다.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: ([pet.name ?? speciesName, kind] + lookLabel + [detail(.now)]).joined(separator: PetContent.listSeparator)))
        .accessibilityValue(waiting ? Text("대기 중") : out ? Text("사용 중") : Text(""))
        .accessibilityHint(!tappable ? Text("") : out ? Text("모습 바꾸기") : Text("사용하기"))
        .accessibilityAddTraits(.isButton)
        .accessibilityInputLabels([Text(verbatim: pet.name ?? speciesName)])
    }
}

// 내 펫 카드를 클릭하면 뜨는 확인 창(EOLLA-204, 사용자 결정 2026-11-30). 전에는 클릭하면 바로 바꿨다.
// 왼쪽 위 닫기(내 펫 화면과 같은 자리, Esc), "종, 단계"와 이름, 펫이 서는 작은 무대, 어른이면 모습 고르기(PetLookPicker), 버튼 하나다.
// 처음 만든 금빛 테두리 카드 셋과 회색 기본 버튼은 밋밋하다는 의견으로 2026-12-01에 다시 그렸다(윤환 참고 화면, 별도 디자인 검토 반영).
// 나와 있는 어른은 모습만 바꾼다(버튼 "이 모습으로 바꾸기"). 고른 모습은 다시 고르기 전까지 그대로다.
struct PetBringOutSheet: View {
    let pet: PetRecord
    // 지금 바탕화면에 나와 있는 펫인지.
    let out: Bool
    // 바탕화면에 나와 있는 다른 펫의 이름. 있으면 그 펫이 쉬러 간다고 알린다.
    var currentName: String?
    // 움직임 줄이기. 무대 그림과 고른 칸 표시가 바로 바뀐다.
    var calm = false
    let onConfirm: (PetStage) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: PetStage

    init(pet: PetRecord, out: Bool, currentName: String? = nil, calm: Bool = false, onConfirm: @escaping (PetStage) -> Void) {
        self.pet = pet
        self.out = out
        self.currentName = currentName
        self.calm = calm
        self.onConfirm = onConfirm
        _chosen = State(initialValue: pet.shownStage)
    }

    private var speciesName: String { PetContent.species(pet.species).map { PetContent.localized($0.name) } ?? "" }
    private var name: String {
        let name = (pet.name ?? "").trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? speciesName : name
    }

    // 쉬러 가는 펫을 이름으로 알린다. 이름이 들어가 언어마다 직접 짓는다(한국어는 받침에 맞춘 조사, PetGuideView.detail과 같은 방식).
    private var restLine: String? {
        guard !out, let rest = currentName?.trimmingCharacters(in: .whitespaces), !rest.isEmpty else { return nil }
        switch AppLanguage.running {
        case .ja: return "今デスクトップにいる\(rest)はひと休みします"
        case .zhHans: return "现在桌面上的\(rest)会去休息"
        case .ko: return "지금 바탕화면의 \(rest)\(PetStore.hasBatchim(rest) ? "은" : "는") 쉬러 가요"
        default: return "\(rest) will take a rest"
        }
    }

    private var unchanged: Bool { out && chosen == pet.shownStage }

    // 무대 그림 비율. 어른 구도 하나로 그리고 단계마다 같은 비율로 줄여 자란 만큼 보인다.
    static func scale(_ stage: PetStage) -> CGFloat { stage == .baby ? 0.66 : stage == .little ? 0.83 : 1 }

    var body: some View {
        VStack(spacing: 0) {
            header
            stage.padding(.top, 4)
            if pet.isGrown {
                VStack(alignment: .leading, spacing: 10) {
                    Text("모습").petFont(17, .semibold).foregroundStyle(.white.opacity(0.55)).accessibilityAddTraits(.isHeader)
                    PetLookPicker(pet: pet, chosen: $chosen, current: out ? pet.shownStage : nil, calm: calm)
                }
                .padding(.top, 16)
            }
            if let restLine {
                Text(verbatim: restLine).petFont(12.5).foregroundStyle(HabitatStyle.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 16)
            }
            PetPrimaryButton(title: out ? "이 모습으로 바꾸기" : "바탕화면에 표시", height: 44) { dismiss(); onConfirm(chosen) }
                .keyboardShortcut(.defaultAction)
                .disabled(unchanged).opacity(unchanged ? 0.3 : 1)
                .padding(.top, 24)
        }
        .padding(24).frame(width: 420)
        .background {
            ZStack {
                HabitatStyle.paper
                // 펫 털색 빛을 아주 옅게 깐다. 창 전체 바탕이라 사각형으로 끊기지 않는다.
                RadialGradient(colors: [Self.coat(pet).opacity(0.12), .clear], center: UnitPoint(x: 0.5, y: 0.3), startRadius: 0, endRadius: 280)
            }
        }
    }

    // 왼쪽 위 닫기와 "종, 단계", 이름. 닫기는 내 펫 화면의 닫기와 같은 자리와 모양이다.
    private var header: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(HabitatStyle.ink)
                    .frame(width: 30, height: 30).background(.white.opacity(0.12), in: Circle()).contentShape(Circle())
            }
            .buttonStyle(.plain).petPointer()
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel(Text("닫기"))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: speciesName + PetContent.listSeparator + pet.stage.title).petFont(12, .semibold).foregroundStyle(HabitatStyle.muted)
                Text(verbatim: name).petFont(22, .bold).foregroundStyle(HabitatStyle.ink).lineLimit(1).accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 0)
        }
    }

    // 펫이 서는 무대. 바닥 원판과 그림자는 두지 않는다(원판은 흔한 소재처럼 보였고, 그림자는 모델마다 바닥 높이가 달라 거북이가 떠 보였다).
    // 세 모습을 미리 그려 겹쳐 두고 고른 것만 보여,
    // 바꿀 때 빈 무대가 비치지 않고 톡 커지며 바뀐다(움직임 줄이기에서는 바로). 장식이라 VoiceOver는 읽지 않는다.
    private var stage: some View {
        let looks = pet.isGrown ? PetRecord.looks : [pet.stage]
        let shownStage = pet.isGrown ? chosen : pet.stage
        return ZStack(alignment: .bottom) {
            ForEach(looks, id: \.self) { look in
                let shown = look == shownStage
                PetPortrait(modelID: pet.modelID(for: look), color: pet.sceneColor, rare: pet.isRare, fill: 0.86)
                    .scaleEffect(Self.scale(look) * (shown || calm ? 1 : 0.9), anchor: .bottom)
                    .opacity(shown ? 1 : 0)
                    .animation(calm ? nil : .spring(response: 0.4, dampingFraction: 0.72), value: chosen)
            }
        }
        .frame(height: 170)
        .accessibilityHidden(true)
    }

    // 털색의 몸색(body). 상점의 색 동그라미와 같은 값이다.
    static func coat(_ pet: PetRecord) -> Color {
        let hex = PetContent.colors(species: pet.species).first { $0.id == pet.color }?.coat["body"] ?? "C9A27A"
        let value = UInt32(hex, radix: 16) ?? 0xC9A27A
        return Color(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }
}

// 어른의 모습 고르기(EOLLA-204). Apple 에어팟 설정의 듣기 모드처럼 긴 알약 트랙(높이 60) 안에 세 모습을 두고,
// 고른 칸에 검은 알약이 미끄러져 옮겨 간다. 단계 이름은 트랙 아래에 둔다(윤환 참고 화면, 2026-12-01).
// 그림은 단계마다 높이를 달리하고(26, 32, 40) 바닥을 맞춰 자람이 보인다. 고르지 않은 그림은 색을 두고 흐리게만 한다(흑백은 고장 난 것처럼 보였다).
struct PetLookPicker: View {
    let pet: PetRecord
    @Binding var chosen: PetStage
    // 지금 바탕화면에 보이는 모습. 이름 아래 "지금"을 붙인다. 나와 있지 않은 펫이면 nil.
    var current: PetStage?
    var calm = false
    @Namespace private var thumb

    private static func height(_ look: PetStage) -> CGFloat { look == .baby ? 26 : look == .little ? 32 : 40 }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(PetRecord.looks, id: \.self) { look in
                    let selected = chosen == look
                    Button {
                        withAnimation(calm ? nil : .spring(response: 0.36, dampingFraction: 0.84)) { chosen = look }
                    } label: {
                        PetPortrait(modelID: pet.modelID(for: look), color: pet.sceneColor, rare: pet.isRare, fill: 0.95)
                            .frame(width: Self.height(look) * 2, height: Self.height(look))
                            .frame(maxWidth: .infinity).frame(height: 44, alignment: .bottom)
                            .opacity(selected ? 1 : 0.75)
                            .frame(height: 52)
                            .background {
                                // 테두리나 그림자 없이 채우기만 한다. 테두리(strokeBorder)는 칸 경계에 세로 줄이 비쳤다(2026-12-01 캡처로 확인).
                                if selected { Capsule().fill(.black).matchedGeometryEffect(id: "thumb", in: thumb) }
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain).petPointer()
                    .accessibilityLabel(Text(verbatim: look.title))
                    .accessibilityValue(look == current ? Text("지금") : Text(""))
                    .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                }
            }
            .padding(4)
            .background(Capsule().fill(Color(white: 0.17)))
            // 이름은 트랙 아래에 칸마다 둔다. VoiceOver는 위 버튼이 같은 이름을 읽으므로 숨긴다.
            HStack(alignment: .top, spacing: 0) {
                ForEach(PetRecord.looks, id: \.self) { look in
                    VStack(spacing: 2) {
                        Text(verbatim: look.title).petFont(14, chosen == look ? .semibold : .medium)
                            .foregroundStyle(chosen == look ? HabitatStyle.ink : HabitatStyle.muted)
                        if look == current { Text("지금").petFont(11).foregroundStyle(.white.opacity(0.5)) }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 4)
            .accessibilityHidden(true)
        }
    }
}

#Preview("표시 확인") {
    var pet = PetRecord(species: "gecko", family: "lizard")
    pet.hatched = true
    pet.activeSeconds = PetStage.grown.start
    return PetBringOutSheet(pet: pet, out: false) { _ in }
}

#Preview("내 펫") { PetMyPetsView().environmentObject(PetStore(startTimer: false)).frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() } }
