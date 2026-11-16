import SwiftUI

// 상점. 유료 품종을 종족별로 보여 주고, 사고(BreedShop), 산 품종의 알을 받는다.
// 유료 품종은 무작위 알에서 나오지 않으므로 여기가 만나는 유일한 길이다. 산 품종은 자리(우리 집 세 마리)만 있으면 언제든 다시 받는다(docs/feature-friends.md).
// 도감은 만난 기록을 보는 곳이고, 사는 일은 모두 여기서 한다(사용자 요청, 2026-11-14).
struct PetShopView: View {
    @EnvironmentObject private var store: PetStore
    @ObservedObject private var shop = BreedShop.shared
    @State private var offered: PetFamily.Species?
    @State private var restoring = false
    // 품종을 살 때마다 늘어난다. 폭죽(PetFireworks)이 이 값을 보고 터진다.
    @State private var cheers = 0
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
                            Text("구매 복원")
                        }
                        .petFont(12.5, .medium).foregroundStyle(HabitatStyle.ink)
                        .padding(.horizontal, 12).frame(height: 28).contentShape(Capsule())
                    }
                    .buttonStyle(.plain).background(.white.opacity(0.08), in: Capsule()).disabled(restoring)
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
                        .buttonStyle(.link).petFont(13)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(.top, 16)
                }
                VStack(alignment: .leading, spacing: 44) {
                    ForEach(sections, id: \.family.id) { section in
                        VStack(alignment: .leading, spacing: 14) {
                            PetFamilyHeading(family: section.family)
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
                                ForEach(section.items, id: \.species.id) { item in
                                    card(section.family, item.species, order: item.order)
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
        .confirmationDialog(offered.map { String(localized: "\(PetContent.localized($0.name)) 알을 받을까요?") } ?? "", isPresented: Binding(get: { offered != nil }, set: { if !$0 { offered = nil } }), titleVisibility: .visible) {
            Button("알 받기") {
                if let offered { store.adopt(species: offered.id) }
                onClose()
            }
        } message: { Text("지금 친구는 우리 집에서 쉬어요(어른이면 도감에 남아요). 바탕화면에 새로운 알이 놓여요.") }
    }

    private func card(_ family: PetFamily, _ species: PetFamily.Species, order: Int) -> some View {
        let owned = shop.owns(species.id)
        let price = shop.price(species.id)
        let action: ShopCard.Action
        if owned {
            action = .init(title: canAdopt ? String(localized: "알 받기") : String(localized: "키우는 친구가 꽉 찼어요"), enabled: canAdopt) { offered = species }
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
                        modelID: family.modelID(stage: .grown, species: species.id),
                        color: "\(species.id)/\(species.colors?.first?.id ?? "")",
                        owned: owned, busy: shop.state == .purchasing(species.id), calm: store.reducedMotion,
                        order: order, action: action)
    }
}

// 상점의 칸 하나. 다 자란 모습을 숨기지 않고 보여 준다(사고 싶게 만드는 게 목적이다).
// 움직이는 장면 대신 한 번 그린 그림(PetPortrait)을 쓴다. 큰 품종 아홉을 한꺼번에 움직이면 상점이 심하게 끊겼다(사용자 의견, 2026-11-14).
private struct ShopCard: View {
    struct Action {
        let title: String
        let enabled: Bool
        let run: () -> Void
    }

    let name: String
    let modelID: String
    let color: String
    let owned: Bool
    let busy: Bool
    let calm: Bool
    let order: Int
    let action: Action
    @State private var hovering = false

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 18, style: .continuous) }

    var body: some View {
        VStack(spacing: 0) {
            PetPortrait(modelID: modelID, color: color, order: order)
                .frame(height: 200)
                .accessibilityHidden(true)
            .overlay(alignment: .topTrailing) {
                if owned {
                    Label("데려온 품종", systemImage: "checkmark").petFont(10, .semibold).foregroundStyle(HabitatStyle.ink)
                        .padding(.horizontal, 7).padding(.vertical, 3).background(.black.opacity(0.35), in: Capsule())
                        .padding(8)
                }
            }
            // 이름만 적는다. 털색 수는 뺐다(사용자 결정, 2026-11-14).
            Text(name).petFont(15, .semibold).lineLimit(1)
                .padding(.top, 8)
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
            .buttonStyle(.plain).disabled(!action.enabled || busy)
            // 버튼 글자가 가격뿐이라 VoiceOver에서는 품종 이름을 앞에 붙인다. 음성 명령은 화면 글자(가격)나 이름으로 부를 수 있다.
            .accessibilityLabel(Text(verbatim: "\(name), \(action.title)"))
            .accessibilityInputLabels([Text(verbatim: action.title), Text(verbatim: name)])
            .accessibilityValue(busy ? Text("구매 중") : Text(verbatim: ""))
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
