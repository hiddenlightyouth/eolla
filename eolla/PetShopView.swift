import SwiftUI

// 상점. 유료 품종을 종족별로 보여 주고, 사고(BreedShop), 산 품종의 알을 받는다.
// 유료 품종은 무료 알에서 3% 확률로만 나오므로 여기가 골라서 만나는 길이다. 산 품종은 자리(우리 집 세 마리)만 있으면 언제든 다시 받는다(docs/feature-friends.md).
// 도감은 만난 기록을 보는 곳이고, 사는 일은 모두 여기서 한다(사용자 요청, 2026-11-14).
struct PetShopView: View {
    @EnvironmentObject private var store: PetStore
    @ObservedObject private var shop = BreedShop.shared
    @State private var offered: PetFamily.Species?
    // 품종마다 고른 털색(종 id: 색 id). 고르지 않은 품종은 알을 받을 때 무작위 색이다(사용자 요청, 2026-11-18).
    @State private var picked: [String: String] = [:]
    @State private var restoring = false
    // 품종을 살 때마다 늘어난다. 폭죽(PetFireworks)이 이 값을 보고 터진다.
    @State private var cheers = 0
    @Environment(\.scenePhase) private var scenePhase
    var onClose: () -> Void = {}

    // 유료 품종이 있는 종족과 그 품종들. order는 상점 전체에서 몇 번째 칸인지다.
    private var sections: [(family: PetFamily, items: [(species: PetFamily.Species, order: Int)])] {
        var count = 0
        return PetContent.families.compactMap { family in
            let paid = family.species.filter(\.paid)
            guard !paid.isEmpty else { return nil }
            let items = paid.map { species -> (PetFamily.Species, Int) in
                count += 1
                return (species, count - 1)
            }
            return (family, items)
        }
    }

    // 산 품종은 키우는 친구 자리만 있으면 받는다.
    private var canAdopt: Bool { store.current == nil || store.hasRoom }

    var body: some View {
        PetPage(title: "상점", width: 920, onClose: onClose) {
            VStack(alignment: .leading, spacing: 0) {
                // 안내 글과 자리 수는 두지 않는다(사용자 의견: 무슨 말인지 모르겠다, 2026-11-14). 자리가 없으면 알 받기 버튼이 알려 준다.
                HStack(spacing: 12) {
                    Spacer(minLength: 12)
                    Button {
                        restoring = true
                        Task {
                            await shop.restore()
                            restoring = false
                        }
                    } label: {
                        HStack(spacing: 5) {
                            if restoring { ProgressView().controlSize(.mini) }
                            Text("구입 복원")
                        }
                        .petFont(12.5, .medium).foregroundStyle(HabitatStyle.ink)
                        .padding(.horizontal, 12).frame(height: 28).contentShape(Capsule())
                    }
                    .buttonStyle(.plain).petPointer().background(.white.opacity(0.08), in: Capsule()).disabled(restoring)
                }
                if case .failed(let message) = shop.state {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.circle").font(.system(size: 14, weight: .medium)).foregroundStyle(HabitatStyle.secondary)
                        Text(message).petFont(13).foregroundStyle(HabitatStyle.ink).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Button("다시 시도") {
                            Task {
                                await shop.loadProducts()
                                await shop.refreshOwned()
                            }
                        }
                        .buttonStyle(.link).petPointer().petFont(13)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(.top, 16)
                }
                if !shop.ownsBundle, let price = shop.bundlePrice { bundle(price).padding(.top, 16) }
                // 성장 연출 시계. 모든 칸이 같은 순간에 바뀌므로 상점에 하나만 두고 지금 박자를 칸에 넘긴다(EOLLA-187).
                // 전에는 칸마다 그림과 털색 줄이 시계를 하나씩 두어 칸 수의 두 배가 돌았다.
                // 앱이 앞에 있으면 창이 키 창이 아니어도(디버그 창을 눌러도) 돈다. 동작 줄이기를 켰거나 앱이 뒤에 있으면 시계를 멈추고 어른 그림에 둔다.
                let moving = !store.reducedMotion && scenePhase == .active
                TimelineView(ShopBeat(paused: !moving)) { timeline in
                    let tick = moving ? ShopBeat.tick(at: timeline.date) : nil
                    VStack(alignment: .leading, spacing: 44) {
                        ForEach(sections, id: \.family.id) { section in
                            VStack(alignment: .leading, spacing: 14) {
                                PetFamilyHeading(family: section.family)
                                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
                                    ForEach(section.items, id: \.species.id) { item in
                                        card(section.family, item.species, order: item.order, tick: tick)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.top, 32)
            }
        }
        .overlay { PetFireworks(trigger: cheers) }
        .task {
            // 켤 때 가격을 받지 못했으면(네트워크 없음 등) 상점을 열 때 다시 받는다.
            if shop.products.isEmpty, shop.state != .loading { await shop.loadProducts() }
            await shop.refreshOwned()
        }
        .confirmationDialog(offered.map(offerTitle) ?? "", isPresented: Binding(get: { offered != nil }, set: { if !$0 { offered = nil } }), titleVisibility: .visible) {
            Button("알 받기") {
                if let offered { store.adopt(species: offered.id, color: picked[offered.id]) }
                onClose()
            }
        } message: {
            Text("현재 펫은 쉬러 가요(어른이면 도감에 남아요). 내 펫에서 언제든 다시 바탕화면에 표시할 수 있어요.")
        }
    }

    // 전체 해금 묶음 칸. 가격을 받았고 아직 다 갖지 않았을 때만 보인다(상품이 없으면 눌러도 살 수 없는 칸이 되므로 숨긴다).
    // 값은 나라마다 달라 "얼마 싸다"는 숫자는 적지 않는다. 이미 산 품종이 있어도 값이 같다는 점은 적는다.
    private func bundle(_ price: String) -> some View {
        let busy = shop.state == .purchasing(BreedShop.bundleTag)
        return HStack(spacing: 16) {
            Image(systemName: "sparkles").font(.system(size: 20, weight: .semibold)).foregroundStyle(HabitatStyle.gold)
                .frame(width: 44, height: 44).background(HabitatStyle.gold.opacity(0.14), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("모든 품종 한 번에").petFont(15, .semibold)
                Text("지금 있는 품종 \(BreedShop.bundleSpecies.count)가지를 모두 열어요. 따로 구입하는 것보다 싸요. 이미 구입한 품종이 있어도 값은 같아요.")
                    .petFont(12.5).foregroundStyle(HabitatStyle.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Button {
                Task {
                    guard await shop.purchase(BreedShop.bundleTag) else { return }
                    if !store.reducedMotion { cheers += 1 }
                }
            } label: {
                HStack(spacing: 6) {
                    if busy { ProgressView().controlSize(.mini) }
                    Text(verbatim: price)
                }
                .petFont(13, .semibold).foregroundStyle(Color.black.opacity(0.85))
                .padding(.horizontal, 22).frame(height: 36).contentShape(Capsule())
                .background(HabitatStyle.ink, in: Capsule())
            }
            .buttonStyle(.plain).petPointer().disabled(busy)
            .accessibilityLabel(Text("모든 품종 한 번에, \(price)"))
            .accessibilityValue(busy ? Text("구입 중") : Text(verbatim: ""))
        }
        .padding(.horizontal, 20).padding(.vertical, 16)
        .background { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.06)) }
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(HabitatStyle.gold.opacity(0.35), lineWidth: 1) }
        .accessibilityElement(children: .contain)
    }

    // 고른 털색이 있으면 제목에 함께 적는다. 고르지 않았으면 무작위 색이라고 알린다.
    private func offerTitle(_ species: PetFamily.Species) -> String {
        let name = PetContent.localized(species.name)
        if let id = picked[species.id], let color = species.colors?.first(where: { $0.id == id }) {
            return String(localized: "\(name) (\(PetContent.localized(color.name))) 알을 받을까요?")
        }
        return String(localized: "\(name) 알을 받을까요? 색상은 무작위예요.")
    }

    private func card(_ family: PetFamily, _ species: PetFamily.Species, order: Int, tick: Int?) -> some View {
        let owned = shop.owns(species.id)
        let price = shop.price(species.id)
        let action: ShopCard.Action
        if owned {
            action = .init(title: canAdopt ? String(localized: "알 받기") : store.noRoomMessage, enabled: canAdopt) { offered = species }
        } else if let price {
            action = .init(title: price, enabled: true) {
                Task {
                    guard await shop.purchase(species.id) else { return }
                    // 사면 폭죽을 터뜨리고, 구경할 틈을 둔 뒤 알을 받을지 묻는다. 자리가 없으면 사 두기만 한다.
                    if !store.reducedMotion {
                        cheers += 1
                        try? await Task.sleep(for: .seconds(1.3))
                    }
                    if canAdopt { offered = species }
                }
            }
        } else {
            action = .init(title: shop.state == .loading ? String(localized: "불러오는 중") : String(localized: "구입할 수 없음"), enabled: false) {}
        }
        return ShopCard(name: PetContent.localized(species.name),
                        models: [.baby, .little, .grown].map { family.modelID(stage: $0, species: species.id) },
                        species: species.id, colors: species.colors ?? [],
                        picked: Binding(get: { picked[species.id] }, set: { picked[species.id] = $0 }),
                        owned: owned, busy: shop.state == .purchasing(species.id), calm: store.reducedMotion,
                        order: order, tick: tick, action: action)
    }
}

// 상점 성장 연출의 박자. 아기, 꼬마, 어른이 각각 2초씩 머물고 모든 칸이 같은 순간에 함께 바뀐다.
// 칸마다 어긋나게 바뀌면 화면 여기저기가 깜빡거려 보였다(사용자 의견, 2026-11-18).
// 멈춘 동안(paused)은 처음 한 번만 그리고 다시 깨우지 않는다.
private struct ShopBeat: TimelineSchedule {
    static let beat: TimeInterval = 2
    let paused: Bool

    // 지금 몇 번째 박자인지. 모든 칸이 같은 값을 쓴다.
    static func tick(at date: Date) -> Int { Int((date.timeIntervalSinceReferenceDate / beat).rounded()) }

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        if paused {
            var sent = false
            return AnyIterator {
                guard !sent else { return nil }
                sent = true
                return startDate
            }
        }
        var entries = PeriodicTimelineSchedule(from: Date(timeIntervalSinceReferenceDate: 0), by: Self.beat)
            .entries(from: startDate, mode: mode).makeIterator()
        return AnyIterator { entries.next() }
    }
}

// 상점의 칸 하나. 다 자란 모습을 숨기지 않고 보여 준다(사고 싶게 만드는 게 목적이다).
// 움직이는 장면 대신 한 번 그린 그림(PetPortrait)을 쓴다. 큰 품종 아홉을 한꺼번에 움직이면 상점이 심하게 끊겼다(사용자 의견, 2026-11-14).
// 아기, 꼬마, 어른 그림을 겹쳐 두고 차례로 바꿔 보여 자라는 모습을 알린다(사용자 요청, 2026-11-18). 그림은 단계마다 한 번만 그리고
// 바꿀 때는 투명도와 크기만 바꾸므로 가볍다. 단계가 클수록 크게 그린다.
// 첫 판(투명도만, 모든 칸이 한꺼번에)은 "애매하다"는 의견이라 진화 연출처럼 다듬었다(2026-11-18): 다음 단계가 작게 웅크렸다가
// 통 튀어 오르며 커지고(스프링), 앞 단계는 살짝 커지며 사라진다. 칸마다 박자를 조금씩 늦춰 물결처럼 바뀌고,
// 왼쪽 위 작은 알약에 지금 단계(아기, 꼬마, 어른)를 적고 아래 점 셋으로 어디쯤인지 보인다. 어른에서 두 박자 머문다.
// 박자(tick)는 상점의 시계 하나(ShopBeat)에서 받는다. 동작 줄이기를 켰거나 앱이 뒤에 있으면 nil이고 어른 그림에 멈춘다.
private struct ShopCard: View {
    struct Action {
        let title: String
        let enabled: Bool
        let run: () -> Void
    }

    let name: String
    // 아기, 꼬마, 어른 순서.
    let models: [String]
    let species: String
    // 이 품종의 털색들. 성장 연출이 한 바퀴 돌 때마다 다음 색으로 바뀌고, 아래 동그라미를 누르면 그 색에 멈춘다.
    let colors: [PetFamily.Species.Color]
    @Binding var picked: String?
    let owned: Bool
    let busy: Bool
    let calm: Bool
    let order: Int
    // 지금 박자. nil이면 성장 연출을 멈추고 어른 그림을 보인다.
    let tick: Int?
    let action: Action
    @State private var hovering = false

    private static let fills: [CGFloat] = [0.56, 0.7, 0.82]
    private static let stages: [PetStage] = [.baby, .little, .grown]
    // 아기, 꼬마, 어른 순서로 한 박자(ShopBeat.beat)씩 머문다.
    private static let sequence = [0, 1, 2]

    // 지금 보일 털색 순서. 고른 색이 있으면 그 색, 아니면 성장 연출 한 바퀴(아기부터 어른까지)마다 다음 색이다.
    private func colorIndex(tick: Int, moving: Bool) -> Int {
        if let picked, let index = colors.firstIndex(where: { $0.id == picked }) { return index }
        guard moving, !colors.isEmpty else { return 0 }
        let lap = Int((Double(tick) / Double(Self.sequence.count)).rounded(.down))
        return ((lap % colors.count) + colors.count) % colors.count
    }

    private func coat(_ index: Int) -> String {
        guard !colors.isEmpty else { return species }
        return "\(species)/\(colors[((index % colors.count) + colors.count) % colors.count].id)"
    }

    // 동그라미 색은 몸색(body)이다.
    private static func swatch(_ color: PetFamily.Species.Color) -> Color {
        let hex = color.coat["body"] ?? "999999"
        let value = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x999999
        return Color(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 18, style: .continuous) }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                let moving = self.tick != nil
                let tick = self.tick ?? 0
                let shown = moving ? Self.sequence[((tick % Self.sequence.count) + Self.sequence.count) % Self.sequence.count] : models.count - 1
                let tone = colorIndex(tick: tick, moving: moving)
                let color = coat(tone)
                ZStack {
                    // 다음 색 그림을 미리 그려 둔다(보이지 않음). 색이 바뀌는 순간 빈 칸이 생기지 않게 한다.
                    if moving, picked == nil, colors.count > 1 {
                        ForEach(models.indices, id: \.self) { index in
                            PetPortrait(modelID: models[index], color: coat(tone + 1), fill: Self.fills[index], order: order + 27).opacity(0)
                        }
                    }
                    ForEach(models.indices, id: \.self) { index in
                        // 어른은 처음 열 때 바로 그리고, 아기와 꼬마는 그 뒤에 그린다.
                        PetPortrait(modelID: models[index], color: color, fill: Self.fills[index], order: order + (models.count - 1 - index) * 9)
                            // 두 그림이 겹쳐 흐리게 보이면 잔상처럼 번져 눈이 아팠고(사용자 의견, 녹화로 확인, 2026-11-18),
                            // 사라진 뒤 나타나게 하니 그 사이가 비어 깜빡거렸다. 흐림 없이 짧게(0.2초) 바로 넘겨 겹침과 빈틈을 함께 줄인다.
                            .opacity(index == shown ? 1 : 0)
                            .animation(index == shown ? .easeOut(duration: 0.2).delay(0.05) : .easeIn(duration: 0.15), value: shown)
                    }
                }
                .overlay(alignment: .topLeading) {
                    if moving {
                        Text(verbatim: Self.stages[shown].title)
                            .petFont(11.5, .semibold).foregroundStyle(HabitatStyle.ink)
                            .contentTransition(.interpolate)
                            .id(shown)
                            .transition(.opacity)
                            .padding(.horizontal, 9).frame(height: 22)
                            .background(.black.opacity(0.35), in: Capsule())
                            .padding(10)
                            .animation(.easeOut(duration: 0.2), value: shown)
                    }
                }
                .overlay(alignment: .bottom) {
                    if moving {
                        HStack(spacing: 5) {
                            ForEach(models.indices, id: \.self) { index in
                                Capsule().fill(HabitatStyle.ink.opacity(index == shown ? 0.9 : 0.22))
                                    .frame(width: index == shown ? 14 : 5, height: 5)
                            }
                        }
                        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: shown)
                    }
                }
            }
            .frame(height: 200)
            .accessibilityHidden(true)
            .overlay(alignment: .topTrailing) {
                if owned { PetCardBadge(title: "구입함", symbol: "checkmark") }
            }
            // 이름 아래에 털색 동그라미. 지금 보이는 색에 테두리를 두르고, 누르면 그 색에 멈춰 그 색으로 알을 받는다. 다시 누르면 풀린다.
            Text(name).petFont(15, .semibold).lineLimit(1)
                .padding(.top, 8)
            if colors.count > 1 {
                Group {
                    let tone = colorIndex(tick: tick ?? 0, moving: tick != nil)
                    HStack(spacing: 8) {
                        ForEach(colors.indices, id: \.self) { index in
                            let item = colors[index]
                            Button { picked = picked == item.id ? nil : item.id } label: {
                                Circle().fill(Self.swatch(item))
                                    .frame(width: 14, height: 14)
                                    .padding(3)
                                    .overlay { Circle().strokeBorder(HabitatStyle.ink.opacity(index == tone ? (picked == item.id ? 0.95 : 0.55) : 0), lineWidth: 1.5) }
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain).petPointer()
                            .help(Text(verbatim: PetContent.localized(item.name)))
                            .accessibilityLabel(Text(verbatim: name + PetContent.listSeparator + PetContent.localized(item.name)))
                            .accessibilityAddTraits(picked == item.id ? .isSelected : [])
                        }
                    }
                    .animation(.easeOut(duration: 0.2), value: tone)
                }
                .frame(height: 22).padding(.top, 6)
            }
            Button(action: action.run) {
                HStack(spacing: 6) {
                    if busy { ProgressView().controlSize(.mini) }
                    Text(action.title).lineLimit(1).minimumScaleFactor(0.85)
                }
                .petFont(13, .semibold)
                // 사는 버튼만 밝은 주요 버튼이고, 산 뒤의 알 받기는 금빛으로 구분한다.
                // 누를 수 없을 때는 옅은 바탕에 회색 글자다. 밝은 버튼을 흐리게만 하면 글자가 읽히지 않았다.
                .foregroundStyle(!action.enabled ? HabitatStyle.secondary : owned ? HabitatStyle.ink : Color.black.opacity(0.85))
                .frame(maxWidth: .infinity).frame(height: 36).contentShape(Capsule())
                .background(!action.enabled ? AnyShapeStyle(.white.opacity(0.07)) : owned ? AnyShapeStyle(HabitatStyle.gold.opacity(0.28)) : AnyShapeStyle(HabitatStyle.ink), in: Capsule())
            }
            .buttonStyle(.plain).petPointer().disabled(!action.enabled || busy)
            // 버튼 글자가 가격뿐이라 VoiceOver에서는 품종 이름을 앞에 붙인다. 음성 명령은 화면 글자(가격)나 이름으로 부를 수 있다.
            .accessibilityLabel(Text(verbatim: name + PetContent.listSeparator + action.title))
            .accessibilityInputLabels([Text(verbatim: action.title), Text(verbatim: name)])
            .accessibilityValue(busy ? Text("구입 중") : Text(verbatim: ""))
            .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity)
        .background { shape.fill(LinearGradient(colors: [.white.opacity(0.08), .white.opacity(0.02)], startPoint: .top, endPoint: .bottom)) }
        .overlay {
            let edge = owned ? HabitatStyle.gold : Color.white
            shape.strokeBorder(LinearGradient(colors: [edge.opacity(owned ? 0.5 : 0.22), edge.opacity(owned ? 0.1 : 0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
        }
        .scaleEffect(hovering && !calm ? 1.02 : 1)
        .animation(.easeOut(duration: 0.2), value: hovering)
        .onHover { hovering = $0 }
    }
}

#Preview("상점") {
    PetShopView().environmentObject(PetStore(startTimer: false))
        .frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() }
}
