import SwiftUI
import AppKit
import SceneKit

// 아이템 화면(EOLLA-292, docs/pet-development.md). 관리 창 전체에 펼친다.
// 왼쪽은 종류 단추(전체, 머리, 목, 몸통, 다리, 음식, 기타)와 내 아이템 칸(게임 가방처럼 그림과 짧은 표시만), 오른쪽은 지금 펫의 큰 무대다. "전체"는 종류마다 제목을 붙여 나눠 보인다.
// 선물함과 프로모션 코드는 위쪽 버튼에서 연다.
// 치장 카드를 누르면 확인 없이 바로 입고 바탕화면 펫에도 보인다. 자리(머리, 목, 몸통, 다리)마다 하나씩 동시에 입고, 입은 카드를 다시 누르면 벗는다.
// 같은 아이템을 또 받으면 카드가 하나 더 생긴다. 소모 아이템(슈퍼푸드)은 카드 하나에 남은 수를 적고 카드를 누를 때마다 하나씩 쓴다.
// 칸에 포인터를 올리면 옆에 이름, 설명, 기한 같은 자세한 설명 창이 뜨고, 칸에는 숨기기와 지우기 버튼, 입은 칸은 크기 점이 나온다.
// 기한이 지난 아이템과 숨긴 아이템은 아래 토글을 켜야 보인다. 우클릭 메뉴와 VoiceOver 동작으로도 된다.
// 무대의 펫은 가만히 앉아 있고 누르기에는 반응하지 않는다. 끌어 돌린 각도는 그대로 두고, 오른쪽 위 되돌리기 버튼으로만 돌아온다(사용자 요청, 2026-12-05).
struct PetItemsView: View {
    @EnvironmentObject private var store: PetStore
    var onClose: () -> Void = {}
    @ObservedObject private var inbox = PetGiftInbox.shared
    @State private var giftsOpen = false
    @State private var codeOpen = false
    @State private var code = ""
    @FocusState private var codeFocused: Bool
    // 고른 종류. nil이면 전체다.
    @State private var category: String?
    // 기한이 지난 아이템과 숨긴 아이템 보기. 이 Mac에서 다음에도 기억한다.
    @AppStorage("items.showExpired") private var showExpired = false
    @AppStorage("items.showHidden") private var showHidden = false
    @State private var rotated = false
    @State private var spinResets = 0
    @State private var deleting: PetItemCard?
    @State private var copied = false
    // 여는 중인 보물상자(EOLLA-295). 있으면 화면 전체에 여는 연출을 띄운다.
    @State private var openingChest: PetItemCard?
    // 열 수 없어 띄운 안내(자라는 펫이 셋 등).
    @State private var chestBlock: PetChestBlock?
    // 확률 전체를 보는 보물상자 카드(오른쪽 클릭의 "확률 보기").
    @State private var oddsCard: PetItemCard?

    // 왼쪽 목록 폭. 칸 네 열(PetItemSlot)이 들어간다. 나머지는 무대가 채운다.
    private static let listWidth: CGFloat = 440
    private static let gutter: CGFloat = 40

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            // 종류 단추 줄과 무대의 윗변, 제목 줄 버튼과 무대의 오른쪽 변을 맞춘다.
            HStack(alignment: .top, spacing: 28) {
                TimelineView(.periodic(from: .now, by: 60)) { timeline in
                    ownedSection(at: timeline.date)
                }
                .frame(width: Self.listWidth)
                .frame(maxHeight: .infinity, alignment: .top)
                preview
            }
            .padding(.horizontal, Self.gutter).padding(.bottom, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(HabitatStyle.ink)
        // 포인터를 올린 칸의 설명 창. 목록에 잘리지 않게 화면 맨 위에 칸 오른쪽으로 띄우고, 창 아래로 넘치면 올린다.
        .overlayPreferenceValue(PetItemHoverKey.self) { hovers in
            GeometryReader { proxy in
                if let hover = hovers.last {
                    let rect = proxy[hover.anchor]
                    let right = rect.maxX + 10 + PetItemTooltip.width <= proxy.size.width - 16
                    PetItemTooltip(state: hover.state)
                        .alignmentGuide(.leading) { _ in -(right ? rect.maxX + 10 : rect.minX - 10 - PetItemTooltip.width) }
                        .alignmentGuide(.top) { size in -max(16, min(rect.minY, proxy.size.height - size.height - 16)) }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
        }
        // 서버는 하루에 한 번만 묻는다. 열 때는 기억해 둔 목록을 보이고, 하루가 지났을 때만 새로 묻는다.
        .task { await inbox.checkIfDue() }
        .confirmationDialog(Text("아이템을 지울까요?"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { card in
            Button("지우기", role: .destructive) {
                switch card {
                case .outfit(let record, _): store.removeOutfit(record: record.id)
                case .consumable(let item, _, _): store.removeConsumable(item.id, grantID: card.hideKey)
                }
                AccessibilityNotification.Announcement(String(localized: "아이템을 지웠어요")).post()
            }
            Button("취소", role: .cancel) {}
        } message: { card in
            switch card {
            case .outfit: Text("‘\(card.name)’ 아이템을 지우면 되돌릴 수 없어요.")
            case .consumable(_, let count, _): Text("‘\(card.name)’ \(count)개를 모두 지우면 되돌릴 수 없어요.")
            }
        }
        // 보물상자를 열 수 없을 때. 자라는 펫이 셋이면 하나라도 다 키우라고 알린다(사용자 문구, 2026-12-05).
        .alert(Text("보물상자를 열 수 없어요"), isPresented: Binding(get: { chestBlock != nil }, set: { if !$0 { chestBlock = nil } }), presenting: chestBlock) { block in
            if block == .updateRequired {
                Button("업데이트") { AppUpdate.shared.openStore(from: "chest") }
            }
            Button("확인", role: .cancel) {}
        } message: { block in
            Text(verbatim: block.message)
        }
        .sheet(item: $oddsCard) { card in
            if let chest = card.chest { PetChestOddsSheet(name: card.name, chest: chest) { oddsCard = nil } }
        }
        // 보물상자 여는 연출. 아이템 화면 전체를 덮는다.
        .overlay {
            if case let .consumable(chest, _, grant)? = openingChest {
                PetChestOpeningView(item: chest, grantID: grant.id, grantedName: openingChest?.name) { openingChest = nil }
                    .transition(.opacity)
            }
        }
        .animation(store.reducedMotion ? nil : .easeOut(duration: 0.25), value: openingChest?.id)
    }

    // 다른 화면(PetPage)과 같은 제목 줄. 닫기는 Esc로도 된다.
    private var header: some View {
        HStack(spacing: 14) {
            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).foregroundStyle(HabitatStyle.ink)
                    .frame(width: 40, height: 40).contentShape(Circle())
            }
            .buttonStyle(.plain).petPointer().petGlass(in: Circle())
            .keyboardShortcut(.cancelAction).help("닫기").accessibilityLabel("닫기")
            Text("아이템").petFont(22, .bold).accessibilityAddTraits(.isHeader)
            Spacer()
            PetHeaderButton("gift", "선물함") { giftsOpen = true }
                .overlay(alignment: .topTrailing) {
                    if !inbox.gifts.isEmpty {
                        Text(verbatim: "\(inbox.gifts.count)").petFont(11, .bold).monospacedDigit()
                            .padding(.horizontal, 5).frame(minWidth: 19, minHeight: 19)
                            .foregroundStyle(HabitatStyle.paper).background(HabitatStyle.ink, in: Capsule())
                            .offset(x: 4, y: -4).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .accessibilityValue(Text("\(inbox.gifts.count)개"))
                .popover(isPresented: $giftsOpen, arrowEdge: .bottom) {
                    giftSection.frame(width: 365, height: 330)
                }
            PetHeaderButton("ticket", "프로모션 코드") { codeOpen = true }
                .popover(isPresented: $codeOpen, arrowEdge: .bottom) {
                    codeSection.padding(20).frame(width: 350)
                }
        }
        .padding(.horizontal, Self.gutter).padding(.top, 20).padding(.bottom, 20)
    }

    private var pet: PetRecord? { store.current }

    private func sectionTitle(_ title: LocalizedStringKey) -> some View {
        Text(title).petFont(15, .semibold).accessibilityAddTraits(.isHeader)
    }

    // 선물함. 관리자가 선물 받는 번호로 보낸 아이템을 받는다. 목록은 하루에 한 번 저절로 새로 받고, 새로 고침을 누르면 바로 묻는다.
    // 새로 고침 중에도 크기가 바뀌지 않게 한다. 단추 자리는 28pt로 고정하고 안에서 화살표와 도는 표시만 바꾼다.
    // 받을 선물이 없으면 창 가운데에 "받을 선물이 없어요"를 둔다. 확인하는 동안에도 문구를 바꾸지 않는다(단추 자리의 표시로 알린다).
    private var giftSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                sectionTitle("선물함")
                Spacer()
                ZStack {
                    if inbox.loading {
                        ProgressView().controlSize(.small).accessibilityLabel(Text("선물을 확인하는 중"))
                    } else {
                        Button { Task { await inbox.refresh(store) } } label: {
                            Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .semibold))
                                .frame(width: 28, height: 28).contentShape(Circle())
                        }
                        .buttonStyle(.plain).petPointer()
                        .help("선물 다시 확인하기").accessibilityLabel("선물 다시 확인하기")
                        .accessibilityInputLabels([Text("선물 다시 확인하기"), Text("새로 고침")])
                    }
                }
                .frame(width: 28, height: 28)
            }
            .padding(.horizontal, 20).padding(.top, 20)
            if inbox.gifts.isEmpty {
                VStack(spacing: 8) {
                    Text("받을 선물이 없어요").petFont(13).foregroundStyle(HabitatStyle.muted)
                    if let message = inbox.giftMessage {
                        Text(message).petFont(12, .semibold).foregroundStyle(HabitatStyle.secondary)
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.horizontal, 20).padding(.bottom, 20)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(inbox.gifts) { gift in
                            PetGiftRow(gift: gift, busy: inbox.claiming == gift.id) {
                                Task { await inbox.claim(gift, store) }
                            }
                        }
                        if let message = inbox.giftMessage {
                            Text(message).petFont(12, .semibold).foregroundStyle(HabitatStyle.secondary)
                        }
                    }
                    .padding(.horizontal, 20).padding(.bottom, 20)
                }
            }
        }
    }

    // 프로모션 코드 입력. 등록하면 서버가 확인하고 아이템을 바로 내 아이템에 넣는다.
    // 아래에 선물 받는 번호를 작게 보인다. 관리자에게 알려 줄 때 누르면 복사된다.
    private var codeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("프로모션 코드")
            HStack(spacing: 8) {
                TextField("코드", text: $code, prompt: Text("코드 입력"))
                    .textFieldStyle(.plain).petFont(14)
                    .focused($codeFocused)
                    .padding(.horizontal, 16).frame(height: 40)
                    .background(Capsule().fill(.black.opacity(0.25)))
                    .overlay { Capsule().strokeBorder(.white.opacity(codeFocused ? 0.3 : 0.1), lineWidth: 1) }
                    .onSubmit(redeem)
                    .accessibilityLabel(Text("코드"))
                Button(action: redeem) {
                    Group {
                        if inbox.redeeming { ProgressView().controlSize(.small) } else { Text("등록").petFont(13, .semibold) }
                    }
                    .padding(.horizontal, 18).frame(height: 40).contentShape(Capsule())
                }
                .buttonStyle(.plain).petPointer().petGlass(in: Capsule())
                .disabled(code.trimmingCharacters(in: .whitespaces).isEmpty || inbox.redeeming)
                .accessibilityLabel(Text("코드 등록"))
                .accessibilityInputLabels([Text("등록"), Text("코드 등록")])
            }
            if let message = inbox.codeMessage {
                Text(message).petFont(12, .semibold).foregroundStyle(HabitatStyle.secondary)
            }
            if let id = store.habitat.giftID {
                giftIDLine(id)
            }
        }
        .onAppear { _ = store.ensureGiftID() }
    }

    private func giftIDLine(_ id: String) -> some View {
        HStack(spacing: 4) {
            Text("고유 정보:").petFont(10.5)
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(id, forType: .string)
                copied = true
                AccessibilityNotification.Announcement(String(localized: "클립보드에 복사됨")).post()
                Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    copied = false
                }
            } label: {
                Group {
                    if copied { Text("클립보드에 복사됨").petFont(10.5, .semibold) } else { Text(verbatim: id).font(.system(size: 10.5, design: .monospaced)) }
                }
                .lineLimit(1).truncationMode(.middle)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).petPointer()
            .help("눌러서 복사하기")
            .accessibilityLabel(Text("고유 정보 복사하기"))
            .accessibilityValue(Text(verbatim: id))
            .accessibilityInputLabels([Text("고유 정보 복사하기"), Text("복사")])
        }
        .foregroundStyle(HabitatStyle.muted)
    }

    private func redeem() {
        let typed = code
        guard !typed.trimmingCharacters(in: .whitespaces).isEmpty, !inbox.redeeming else { return }
        Task {
            if await inbox.redeem(typed, store) { code = "" }
        }
    }

    // 받은 아이템 카드. 치장은 받은 기록마다 하나(데이터 순서, 먼저 받은 순서), 소모 아이템은 남은 수가 있는 지급 기록마다 하나다.
    private func cards(at date: Date) -> [PetItemCard] {
        let order = PetOutfits.all.map(\.id)
        let outfits = store.ownedOutfits.compactMap { record in PetOutfits.find(record.item).map { PetItemCard.outfit(record, $0) } }
            .sorted { lhs, rhs in
                guard case .outfit(let a, _) = lhs, case .outfit(let b, _) = rhs else { return false }
                return (order.firstIndex(of: a.item) ?? .max, a.receivedAt, a.id) < (order.firstIndex(of: b.item) ?? .max, b.receivedAt, b.id)
            }
        // 번들 소모 아이템과, 받은 기록에 정의가 실려 온 커스텀 아이템(보물상자)을 함께 보인다.
        // 기한이 지난 묶음도 남은 수가 있으면 카드로 둔다. "기한이 지난 아이템 보기"를 켜면 보인다.
        let consumables = store.ownedConsumables.compactMap { grant -> PetItemCard? in
            guard let item = store.definition(for: grant) else { return nil }
            let count = store.remaining(in: grant)
            return count > 0 ? .consumable(item, count, grant) : nil
        }
        return outfits + consumables
    }

    private func usable(_ card: PetItemCard, at date: Date) -> Bool {
        switch card {
        case .outfit(let record, _): record.isValid(at: date)
        case .consumable(_, _, let grant): grant.isValid(at: date)
        }
    }

    // 종류 단추. 전체와 모든 종류를 늘어놓는다. 수는 글자로 적지 않고(단추가 목록 폭을 넘었다) 읽어 주기만 하며, 빈 종류는 흐린 글자다.
    // 다른 언어에서 폭을 넘으면 옆으로 넘긴다.
    private func categoryBar(_ cards: [PetItemCard]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                PetCategoryChip(title: String(localized: "전체"), count: cards.count, selected: category == nil) { category = nil }
                ForEach(PetOutfits.categories) { item in
                    PetCategoryChip(title: PetContent.localized(item.name), count: cards.filter { $0.displayCategory == item.id }.count,
                                    selected: category == item.id) { category = item.id }
                }
            }
        }
        .scrollIndicators(.never)
        .scrollClipDisabled()
    }

    // 내 아이템. 남은 기간을 1분마다 다시 센다(body의 TimelineView). 종류 단추 줄은 고정하고 카드만 넘긴다.
    // 기한이 지난 아이템과 숨긴 아이템은 토글을 켜야 아래에 보인다.
    private func ownedSection(at now: Date) -> some View {
        let all = cards(at: now)
        let visible = all.filter { !store.isHidden($0.hideKey) }
        let active = visible.filter { usable($0, at: now) }
        let inCategory = { (card: PetItemCard) in category == nil || card.displayCategory == category }
        let shown = active.filter(inCategory)
        let expired = visible.filter { !usable($0, at: now) }.filter(inCategory)
        let hidden = all.filter { store.isHidden($0.hideKey) }.filter(inCategory)
        return VStack(alignment: .leading, spacing: 18) {
            categoryBar(active)
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    // 아이템 기록이 더 새로운 버전의 것이거나 받은 아이템을 저장하지 못했을 때.
                    if let message = store.itemsMessage {
                        Label { Text(verbatim: message) } icon: { Image(systemName: "exclamationmark.circle") }
                            .labelStyle(PetItemInfoStyle())
                    }
                    if pet?.stage == .egg {
                        Label { Text("알에서 깨어나면 아이템을 입을 수 있어요.") } icon: { Image(systemName: "info.circle") }
                            .labelStyle(PetItemInfoStyle())
                    }
                    if all.isEmpty {
                        PetItemsEmpty(text: "아이템이 없어요", symbol: "gift")
                    } else {
                        if shown.isEmpty {
                            PetItemsEmpty(text: "아이템 없음", symbol: "tray")
                        } else if category == nil {
                            // 전체: 종류마다 제목을 붙여 나눠 보인다(머리, 목, 음식 순서). 카드가 없는 종류는 뺀다.
                            ForEach(PetOutfits.categories) { group in
                                let cards = shown.filter { $0.displayCategory == group.id }
                                if !cards.isEmpty {
                                    VStack(alignment: .leading, spacing: 12) {
                                        PetSectionHeading(title: LocalizedStringKey(PetContent.localized(group.name)), count: Text(verbatim: "\(cards.count)"))
                                        grid(cards, now: now)
                                    }
                                }
                            }
                        } else {
                            grid(shown, now: now)
                        }
                        if !expired.isEmpty || !hidden.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                if !expired.isEmpty {
                                    toggle($showExpired, "기한이 지난 아이템 보기 (\(expired.count))")
                                    if showExpired { grid(expired, now: now) }
                                }
                                if !hidden.isEmpty {
                                    toggle($showHidden, "숨긴 아이템 보기 (\(hidden.count))")
                                    if showHidden { grid(hidden, now: now) }
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, 8)
            }
            .scrollIndicators(.never)
        }
    }

    private func toggle(_ value: Binding<Bool>, _ title: LocalizedStringKey) -> some View {
        Toggle(isOn: value.animation(store.reducedMotion ? nil : .easeOut(duration: 0.2))) {
            Text(title).petFont(13, .medium).foregroundStyle(HabitatStyle.secondary)
        }
        .toggleStyle(.switch).controlSize(.small)
    }

    private func grid(_ cards: [PetItemCard], now: Date) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), alignment: .leading, spacing: 10) {
            ForEach(cards) { card in
                PetItemSlot(state: PetItemState(card: card, pet: pet, now: now, worn: card.recordID.map { pet?.wears($0) ?? false } ?? false,
                                                hidden: store.isHidden(card.hideKey), size: wornSize(card),
                                                useBlock: card.useBlock(in: store), chestBlock: card.block(in: store)),
                           reducedMotion: store.reducedMotion,
                           setSize: { size in if case .outfit(_, let item) = card { store.setOutfitSize(size, for: item.id) } },
                           action: {
                               switch card {
                               case .outfit(let record, _): store.toggleWear(record: record.id)
                               case .consumable(let item, _, _) where item.isChest:
                                   // 열 수 있으면 여는 연출을 띄우고, 아니면 까닭을 알린다. 상자를 실제로 여는 것은 연출 안에서 누를 때다.
                                   if let block = card.block(in: store) {
                                       store.trackChestBlocked(item.id, block)
                                       chestBlock = block
                                   } else { openingChest = card }
                               case .consumable(let item, _, _):
                                   if store.useConsumable(item.id, grantID: card.hideKey) {
                                       // 먹이가 아닌 효과는 "먹였어요"라고 알리지 않는다.
                                       let line = item.kind?.feeds == true ? String(localized: "\(card.name) 하나를 먹였어요") : String(localized: "\(card.name) 하나를 썼어요")
                                       AccessibilityNotification.Announcement(line).post()
                                   }
                               }
                           },
                           toggleHidden: { store.setHidden(card.hideKey, !store.isHidden(card.hideKey)) },
                           showOdds: { oddsCard = card },
                           delete: { deleting = card })
            }
        }
    }

    // 입은 치장 카드의 크기. 입지 않았거나 소모 아이템이면 nil이라 크기 점이 나오지 않는다. 크기는 아이템마다 하나라 같은 아이템 카드끼리 같다.
    private func wornSize(_ card: PetItemCard) -> PetOutfitSize? {
        guard let pet, case .outfit(let record, let item) = card, pet.wears(record.id) else { return nil }
        return pet.size(for: item.id)
    }

    // 머리 위 빈자리. 머리에 쓰는 아이템이 하나라도 있으면 늘 비워 둬 입고 벗을 때 펫 크기가 바뀌지 않게 하고, 없으면 펫을 무대 가운데에 둔다.
    private var headRoom: CGFloat? {
        store.ownedOutfits.contains { PetOutfits.find($0.item)?.slot == "head" } ? 0.42 : nil
    }

    // 지금 입고 무대에 보이는 아이템들(자리 순서). 무대의 VoiceOver 값으로 읽는다.
    private var wornItems: [PetOutfit] { store.sceneOutfits.compactMap { PetOutfits.find($0.item) } }

    // 오른쪽 무대. 펫만 크게 세운다. 크기는 입은 카드에서 고른다.
    // 모자 끝이 잘리지 않게 머리 위를 펫 키의 일부만큼 늘 비워 둔다(outfitRoom).
    private var preview: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                // 바닥 빛(PetStageBackground)은 깔지 않는다. 카메라가 펫을 세로 가운데에 두어 빛이 발 아래로 떨어져 떠 보였다.
                ZStack {
                    if let pet, proxy.size.height > 0 {
                        LivingPetView(modelID: pet.modelID, color: pet.sceneColor, rare: pet.isRare, calm: store.reducedMotion,
                                      egg: store.eggPhase, crisp: true,
                                      // 옆도 조금 비운다. 폭에 맞춰지면 목줄 끝이 무대 가장자리에 닿았다.
                                      fit: (proxy.size.width * 0.86 / proxy.size.height, PetStore.stageFill(pet.shownStage) * 1.25),
                                      outfits: store.sceneOutfits, outfitRoom: headRoom,
                                      tappable: false, still: true, spinResets: spinResets, onRotated: { rotated = $0 })
                            .accessibilityLabel(Text(verbatim: store.name))
                            .accessibilityValue(Text(verbatim: wornItems.map { PetContent.localized($0.name) }.joined(separator: PetContent.listSeparator)))
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                if rotated {
                    Button { spinResets += 1 } label: {
                        Image(systemName: "arrow.counterclockwise").font(.system(size: 13, weight: .semibold))
                            .frame(width: 34, height: 34).contentShape(Circle())
                    }
                    .buttonStyle(.plain).petPointer().petGlass(in: Circle())
                    .help("원래 방향으로 되돌리기")
                    .accessibilityLabel(Text("원래 방향으로 되돌리기"))
                    .accessibilityInputLabels([Text("되돌리기"), Text("원래 방향으로 되돌리기")])
                    .padding(14)
                    .transition(.opacity)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.06), lineWidth: 1) }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .animation(store.reducedMotion ? nil : .easeOut(duration: 0.2), value: rotated)
    }

}

// 빈 목록 안내. 가운데 기호 하나와 짧은 글이다.
private struct PetItemsEmpty: View {
    let text: LocalizedStringKey
    let symbol: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 26, weight: .regular)).foregroundStyle(HabitatStyle.muted)
                .accessibilityHidden(true)
            Text(text).petFont(13).foregroundStyle(HabitatStyle.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 44).padding(.horizontal, 24)
        .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// 관리자 메시지 말풍선. 선물함 줄과 아이템 설명 창이 같은 모양을 쓴다. 아이템 종류와 상관없이 메시지가 있으면 보인다.
struct PetGiftMessage: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "text.bubble").font(.system(size: 11, weight: .semibold)).frame(width: 14).accessibilityHidden(true)
            Text(verbatim: text).petFont(12).lineLimit(4).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(HabitatStyle.secondary)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("메시지: \(text)"))
    }
}

// 카드 하나. 치장은 받은 기록 하나, 소모 아이템은 받은 묶음 하나와 그 남은 수다.
enum PetItemCard: Identifiable {
    case outfit(PetOwnedOutfit, PetOutfit)
    case consumable(PetConsumable, Int, PetOwnedConsumable)

    var id: String {
        switch self {
        case .outfit(let record, _): record.id
        case .consumable(_, _, let grant): "consumable:" + grant.id
        }
    }
    // 숨기기 열쇠(PetItemFlag). 치장과 소모 아이템 모두 받은 기록 id다.
    var hideKey: String {
        switch self {
        case .outfit(let record, _): record.id
        case .consumable(_, _, let grant): grant.id
        }
    }
    func block(in store: PetStore) -> PetChestBlock? {
        guard case let .consumable(item, _, grant) = self, item.isChest else { return nil }
        return store.chestBlock(item.id, grantID: grant.id)
    }
    // 보물상자가 아닌 소모 아이템을 지금 쓸 수 없는 까닭(PetStore.useBlock).
    func useBlock(in store: PetStore) -> PetUseBlock? {
        guard case let .consumable(item, _, grant) = self, !item.isChest else { return nil }
        return store.useBlock(item.id, grantID: grant.id)
    }
    var sourceLabel: LocalizedStringKey {
        let source: String? = switch self {
        case .outfit(let grant, _): grant.source
        case .consumable(_, _, let grant): grant.source
        }
        switch source {
        case "gift": return "관리자"
        case "code": return "프로모션 코드"
        case "debug": return "개발 도구"
        case nil: return "기록 없음"
        // 이 버전이 모르는 경로(나중에 더할 이벤트, 상점 등)는 기타로 적는다.
        default: return "기타"
        }
    }
    var recordID: String? { if case .outfit(let record, _) = self { record.id } else { nil } }
    // 보물상자 카드면 그 내용.
    var chest: PetChest? { if case .consumable(let item, _, _) = self, item.isChest { item.chest } else { nil } }
    var category: String? {
        switch self {
        case .outfit(_, let item): item.category
        case .consumable(let item, _, _): item.category
        }
    }
    // 화면에서 묶는 종류. 종류가 없거나 모르는 종류면 기타다.
    var displayCategory: String { PetOutfits.displayCategory(category) }
    var name: String {
        switch self {
        case .outfit(let grant, let item): PetContent.localized(grant.name ?? item.name)
        case .consumable(let item, _, let grant): PetContent.localized(grant.name ?? item.name)
        }
    }
}

// 종류 단추 하나. 고르면 밝은 바탕에 진한 글자다(주요 버튼과 같은 색).
private struct PetCategoryChip: View {
    let title: String
    let count: Int
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(verbatim: title).petFont(13, .semibold)
            .foregroundStyle(selected ? Color.black.opacity(0.85) : count == 0 ? HabitatStyle.secondary : HabitatStyle.ink)
            .padding(.horizontal, 13).frame(height: 30)
            .background(selected ? AnyShapeStyle(HabitatStyle.ink) : AnyShapeStyle(.white.opacity(0.08)), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).petPointer()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text("\(count)개"))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityInputLabels([Text(verbatim: title)])
    }
}

// 선물함의 선물 한 줄. 아이템 이름, 개수(소모 아이템), 받은 뒤 쓸 수 있는 기간, 보낸 사람의 말, 받기 버튼이다.
// 이 버전이 모르는 아이템이거나 아이템의 최소 버전(minVersion)보다 옛 앱이면 내용을 흐리게 하고 받기 대신 "앱 업데이트 필요"를 적는다.
// 버튼처럼 보이면 투박해서(사용자 의견, 2026-12-05) 기호 하나와 글자만 둔다. 누르면 App Store를 연다.
// 받아도 그릴 수 없고, 서버도 426으로 거절한다. 선물은 서버에 남아 업데이트한 뒤 받으면 된다.
struct PetGiftRow: View {
    let gift: PetGift
    let busy: Bool
    let claim: () -> Void

    private var outfit: PetOutfit? { PetOutfits.find(gift.item) }
    // 번들에 없는 커스텀 보물상자는 선물에 실려 온 정의로 보인다.
    private var consumable: PetConsumable? { PetOutfits.consumable(gift.item) ?? gift.definition.flatMap { $0.id == gift.item && $0.supported ? $0 : nil } }

    private var needsUpdate: Bool {
        (outfit == nil && consumable == nil) || !(gift.minVersion.map { PetGifts.appVersion(atLeast: $0) } ?? true) || !PetGifts.knowsKind(gift.kind)
    }

    private var title: String {
        if let name = gift.name, !name.isEmpty { return PetContent.localized(name) }
        if let outfit { return PetContent.localized(outfit.name) }
        if let consumable { return PetContent.localized(consumable.name) }
        return String(localized: "새 아이템")
    }

    var body: some View {
        HStack(spacing: 14) {
            if let outfit { PetItemArtwork(outfit: outfit).frame(width: 52, height: 52) }
            if let consumable { PetItemArtwork(consumable: consumable).frame(width: 52, height: 52) }
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    PetItemTitle(title: title)
                    if let count = gift.count, count > 1 {
                        Text("\(count)개").petFont(13, .semibold).monospacedDigit().foregroundStyle(HabitatStyle.secondary)
                    }
                }
                Text("관리자").petFont(12).foregroundStyle(HabitatStyle.secondary)
                if let description = gift.description ?? outfit?.description ?? consumable?.description {
                    Text(verbatim: PetContent.localized(description)).petFont(13)
                }
                if let sentAt = gift.sentAt {
                    TimelineView(.everyMinute) { timeline in
                        let calendar = Calendar.autoupdatingCurrent
                        let received = calendar.startOfDay(for: sentAt)
                        let today = calendar.startOfDay(for: timeline.date)
                        let days = max(0, calendar.dateComponents([.day], from: received, to: today).day ?? 0)
                        Text("\(days)일 전 받음").petFont(12).foregroundStyle(HabitatStyle.muted)
                    }
                }
                Label { Text(PetOutfit.durationText(days: gift.days)) } icon: { Image(systemName: "clock") }
                    .labelStyle(PetItemInfoStyle())
                if let message = gift.message, !message.isEmpty {
                    PetGiftMessage(text: message)
                }
            }
            Spacer(minLength: 0)
            if !needsUpdate {
                PetPrimaryButton(title: busy ? "받는 중" : "받기", height: 30, padding: 16, action: claim)
                    .fixedSize()
                    .disabled(busy)
            }
        }
        .blur(radius: needsUpdate ? 5 : 0)
        .accessibilityHidden(needsUpdate)
        .padding(14)
        .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            if needsUpdate {
                Button { AppUpdate.shared.openStore(from: "gift") } label: {
                    Label("앱 업데이트 필요", systemImage: "arrow.down.circle")
                        .petFont(13, .semibold)
                        .foregroundStyle(HabitatStyle.ink)
                        .padding(8).contentShape(Rectangle())
                }
                .buttonStyle(.plain).petPointer()
                .help("App Store에서 업데이트하기")
                .accessibilityHint(Text("App Store를 열어요"))
            }
        }
        .accessibilityElement(children: .contain)
    }
}

// 칸 하나의 상태. 칸(PetItemSlot)과 포인터를 올렸을 때 뜨는 자세한 설명(PetItemTooltip)이 같은 값을 쓴다.
struct PetItemState {
    let card: PetItemCard
    let pet: PetRecord?
    let now: Date
    let worn: Bool
    let hidden: Bool
    // 입은 치장이면 지금 크기.
    let size: PetOutfitSize?
    // 보물상자가 아닌 소모 아이템을 지금 쓸 수 없는 까닭(PetStore.useBlock). 효과마다 조건이 다르다. 쓸 수 있으면 nil이다.
    var useBlock: PetUseBlock? = nil
    // 보물상자를 지금 열 수 없는 까닭(PetStore.chestBlock). 보물상자가 아니거나 열 수 있으면 nil이다.
    var chestBlock: PetChestBlock? = nil

    var record: PetOwnedOutfit? { if case .outfit(let record, _) = card { record } else { nil } }
    var grant: PetOwnedConsumable? { if case .consumable(_, _, let grant) = card { grant } else { nil } }
    var expiresAt: Date? { record?.expiresAt ?? grant?.expiresAt }
    var expired: Bool { expiresAt.map { $0 <= now } ?? false }
    var egg: Bool { pet == nil || pet?.stage == .egg }

    var fits: Bool {
        guard let pet, case .outfit(_, let item) = card else { return false }
        return item.fits(family: pet.family, species: pet.species, stage: pet.shownStage)
    }
    // 입은 아이템은 언제든 벗을 수 있게 늘 누를 수 있다.
    var usable: Bool {
        switch card {
        case .outfit: worn || (fits && !expired)
        // 보물상자는 지금 펫이 알이어도 연다. 자리가 꽉 찼을 때도 눌러서 까닭을 알 수 있게 늘 누를 수 있다.
        // 기한이 지난 상자는 눌러도 까닭(남은 상자 없음)만 알린다.
        case .consumable(let item, _, _) where item.isChest: true
        case .consumable: useBlock == nil
        }
    }

    // 누를 수 없는 까닭. 색과 흐림만으로 알리지 않고 설명 창과 VoiceOver에 글로 적는다. 기한이 지난 것은 기한 줄이 알린다.
    // 소모 아이템과 보물상자는 효과마다 다른 까닭을 그대로 적는다(예: 알에서 깨어나면 쓸 수 있어요).
    var reason: String? {
        if expired { return nil }
        if let chestBlock { return chestBlock.message }
        if let useBlock { return useBlock.message }
        return usable ? nil : String(localized: "사용할 수 없음")
    }

    // 칸 오른쪽 아래의 짧은 표시. 소모 아이템은 수, 기한이 있는 치장은 남은 기간의 가장 큰 단위 하나, 지났으면 "만료"다. 무기한은 적지 않는다.
    var badge: LocalizedStringKey? {
        switch card {
        case .consumable(_, let count, _): return expired ? "만료" : "\(count)개"
        case .outfit(let record, _):
            guard let end = record.expiresAt else { return nil }
            guard end > now else { return "만료" }
            let seconds = Int(end.timeIntervalSince(now))
            if seconds >= 86400 { return "\(seconds / 86400)일" }
            if seconds >= 3600 { return "\(seconds / 3600)시간" }
            return "\(max(1, seconds / 60))분"
        }
    }

    // 남은 기간 전체. "2일 5시간 남음", 무기한, 기한이 지났으면 그렇다고 적는다.
    var remaining: LocalizedStringKey {
        guard let end = expiresAt else { return "무기한" }
        guard end > now else { return "기한이 지났어요" }
        let seconds = max(0, Int(end.timeIntervalSince(now)))
        return "\(seconds / 86400)일 \(seconds % 86400 / 3600)시간 남음"
    }

    var description: String? {
        let text = switch card {
        case .outfit(let grant, let item): (grant.description ?? item.description).map { PetContent.localized($0) }
        case .consumable(let item, _, let grant): (grant.description ?? item.description).map { PetContent.localized($0) }
        }
        return text?.isEmpty == false ? text : nil
    }

    // 관리자 메시지. 치장, 소모 아이템, 보물상자 모두 같은 자리에 보인다.
    var message: String? {
        let text = switch card {
        case .outfit(let grant, _): grant.message
        case .consumable(_, _, let grant): grant.message
        }
        return text?.isEmpty == false ? text : nil
    }

    var categoryName: String? {
        PetOutfits.categories.first { $0.id == card.displayCategory }.map { PetContent.localized($0.name) }
    }
}

// 내 아이템 칸. 게임 가방처럼 그림과 짧은 표시(남은 기간이나 수)만 두고, 이름과 설명은 포인터를 올리면 옆에 뜨는 설명 창(PetItemTooltip)에 둔다(사용자 요청, 2026-12-05).
// 칸 전체가 버튼이다. 치장은 누르면 입고 벗고, 소모 아이템(슈퍼푸드)은 누르면 하나 먹인다. 입은 칸은 밝은 테두리와 "사용 중" 표시가 있다.
// 포인터를 올리면 오른쪽 위에 숨기기와 지우기, 입은 칸은 아래에 크기 점이 나온다. 우클릭 메뉴와 VoiceOver 동작으로도 된다.
struct PetItemSlot: View {
    let state: PetItemState
    let reducedMotion: Bool
    let setSize: (PetOutfitSize) -> Void
    let action: () -> Void
    let toggleHidden: () -> Void
    var showOdds: () -> Void = {}
    let delete: () -> Void
    @State private var hovering = false

    private static let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
    private var card: PetItemCard { state.card }
    private var dimmed: Bool { state.hidden || state.reason != nil || state.expired }

    var body: some View {
        Button(action: action) {
            ZStack {
                Self.shape.fill(.white.opacity(state.worn ? 0.1 : 0.05))
                Group {
                    switch card {
                    case .outfit(_, let item): PetItemArtwork(outfit: item)
                    case .consumable(let item, _, _): PetItemArtwork(consumable: item)
                    }
                }
                .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 28)
                .opacity(dimmed && !state.worn ? 0.45 : 1)
            }
            .aspectRatio(1, contentMode: .fit)
            .contentShape(Self.shape)
        }
        .buttonStyle(.plain).petPointer()
        .disabled(!state.usable)
        .overlay {
            Self.shape.strokeBorder(state.worn ? HabitatStyle.ink.opacity(0.85) : .white.opacity(hovering ? 0.22 : 0.08), lineWidth: state.worn ? 1.5 : 1)
                .allowsHitTesting(false)
        }
        // 아래 줄: 왼쪽 "사용 중", 오른쪽 남은 기간이나 수. 그림을 가리지 않는다. 입은 칸에 포인터를 올리면 이 줄 대신 크기 점이 나온다.
        .overlay(alignment: .bottomLeading) {
            if state.worn, !(hovering && state.size != nil) {
                Text("사용 중").petFont(10, .semibold)
                    .foregroundStyle(Color.black.opacity(0.85))
                    .padding(.horizontal, 6).frame(height: 18)
                    .background(HabitatStyle.ink, in: Capsule())
                    .padding(6)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if let badge = state.badge, !(hovering && state.size != nil) {
                Text(badge).petFont(11, .semibold).monospacedDigit()
                    .foregroundStyle(state.expired ? HabitatStyle.secondary : HabitatStyle.ink)
                    .padding(.horizontal, 6).frame(height: 18)
                    .background(.black.opacity(0.5), in: Capsule())
                    .padding(6)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: card.name))
        .accessibilityValue(accessibilityValue)
        .accessibilityCustomContent(Text("설명"), Text(verbatim: state.description ?? ""))
        .accessibilityCustomContent(Text("메시지"), Text(verbatim: state.message ?? ""))
        .accessibilityCustomContent(Text("확률"), Text(verbatim: card.chest?.oddsText ?? ""))
        .modifier(PetItemRowTraits(card: card, worn: state.worn, usable: state.usable))
        .accessibilityAction(named: state.hidden ? Text("숨김 해제") : Text("숨기기"), toggleHidden)
        .accessibilityAction(named: Text("지우기"), delete)
        .modifier(PetOddsAction(chest: card.chest != nil, show: showOdds))
        .overlay(alignment: .topTrailing) {
            if hovering {
                HStack(spacing: 4) {
                    cornerButton(state.hidden ? "eye" : "eye.slash", state.hidden ? "숨김 해제" : "숨기기", action: toggleHidden)
                    cornerButton("trash", "지우기", action: delete)
                }
                .padding(5)
            }
        }
        .overlay(alignment: .bottom) {
            if hovering, let size = state.size {
                PetSizeDots(selection: size, name: card.name, reducedMotion: reducedMotion, choose: setSize)
                    .padding(.bottom, 5)
            }
        }
        // 설명 창은 아이템 화면 맨 위에 그린다(PetItemsView). 칸 자리만 알린다.
        .anchorPreference(key: PetItemHoverKey.self, value: .bounds) { hovering ? [PetItemHover(state: state, anchor: $0)] : [] }
        .onHover { hovering = $0 }
        .contextMenu {
            switch card {
            case .outfit:
                if state.usable { Button(state.worn ? "벗기" : "입기", action: action) }
                if let size = state.size {
                    Picker("크기", selection: Binding(get: { size }, set: setSize)) {
                        ForEach(PetOutfitSize.allCases) { Text($0.title).tag($0) }
                    }
                }
            case .consumable(let item, _, _) where item.isChest:
                Button("열기", action: action)
                Button("확률 보기", action: showOdds)
            case .consumable: if state.usable { Button("사용하기", action: action) }
            }
            Button(state.hidden ? "숨김 해제" : "숨기기", action: toggleHidden)
            Button("지우기", role: .destructive, action: delete)
        }
    }

    // VoiceOver 값. 설명 창에 보이는 것(사용 중, 못 쓰는 까닭, 남은 기간이나 수)을 읽는다.
    private var accessibilityValue: Text {
        var parts: [Text] = [Text(card.sourceLabel)]
        if state.worn { parts.append(Text("사용 중")) }
        if let reason = state.reason { parts.append(Text(verbatim: reason)) }
        switch card {
        case .outfit: parts.append(Text(state.remaining))
        case .consumable(_, let count, _):
            parts.append(Text("\(count)개 남음"))
            if state.expiresAt != nil { parts.append(Text(state.remaining)) }
        }
        return parts.dropFirst().reduce(parts[0]) { $0 + Text(verbatim: ", ") + $1 }
    }

    private func cornerButton(_ symbol: String, _ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 10, weight: .semibold))
                .foregroundStyle(HabitatStyle.ink)
                .frame(width: 22, height: 22)
                .background(.black.opacity(0.6), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain).petPointer()
        .help(title)
        .accessibilityLabel(Text(title))
        .accessibilityInputLabels([Text(title)])
    }
}

// 포인터를 올린 칸과 그 자리. 설명 창을 칸 옆에 띄운다.
struct PetItemHover {
    let state: PetItemState
    let anchor: Anchor<CGRect>
}

struct PetItemHoverKey: PreferenceKey {
    static let defaultValue: [PetItemHover] = []
    static func reduce(value: inout [PetItemHover], nextValue: () -> [PetItemHover]) { value += nextValue() }
}

// 칸에 포인터를 올리면 옆에 뜨는 자세한 설명. 그림과 이름, 종류, 상태, 설명, 기한, 사용 가능(입을 수 있는 종), 획득일, 남은 개수를 적는다. 누를 수 없다.
// 줄 이름은 사용자가 정했다(2026-12-05). 크기는 칸의 크기 점이 보여 주므로 적지 않는다.
private struct PetItemTitle: View {
    let title: String
    @EnvironmentObject private var store: PetStore
    @State private var started = Date()

    private var label: some View { Text(verbatim: title).petFont(16, .semibold) }

    var body: some View {
        if store.reducedMotion {
            label.fixedSize(horizontal: false, vertical: true)
        } else {
            ViewThatFits(in: .horizontal) {
                label.fixedSize()
                label.hidden().lineLimit(1).frame(maxWidth: .infinity).overlay {
                    GeometryReader { viewport in
                        label.fixedSize().hidden().overlay {
                            GeometryReader { measured in
                                let travel = max(0, measured.size.width - viewport.size.width)
                                TimelineView(.animation(minimumInterval: 1 / 30)) { tick in
                                    let cycle = travel / 42 + 2.8
                                    let time = max(0, tick.date.timeIntervalSince(started)).truncatingRemainder(dividingBy: cycle)
                                    label.fixedSize().offset(x: -min(travel, max(0, time - 1.4) * 42))
                                }
                            }
                        }
                    }
                }.clipped()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: title))
            .onAppear { started = Date() }
            .onChange(of: title) { started = Date() }
        }
    }
}

struct PetItemTooltip: View {
    let state: PetItemState
    static let width: CGFloat = 256

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Group {
                    switch state.card {
                    case .outfit(_, let item): PetItemArtwork(outfit: item)
                    case .consumable(let item, _, _): PetItemArtwork(consumable: item)
                    }
                }
                .padding(8)
                .frame(width: 52, height: 52)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    PetItemTitle(title: state.card.name)
                    if let category = state.categoryName {
                        Text(verbatim: category).petFont(12).foregroundStyle(HabitatStyle.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            if state.worn || state.reason != nil || state.expired {
                HStack(spacing: 6) {
                    if state.worn {
                        Text("사용 중").petFont(11, .semibold).foregroundStyle(Color.black.opacity(0.85))
                            .padding(.horizontal, 8).frame(height: 20).background(HabitatStyle.ink, in: Capsule())
                    }
                    if let reason = state.reason {
                        Text(verbatim: reason).petFont(12, .semibold).foregroundStyle(HabitatStyle.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if let description = state.description {
                // 긴 설명이 창을 화면 밖으로 밀지 않게 다섯 줄까지만 보인다. 전체는 VoiceOver의 설명이 읽는다.
                Text(verbatim: description).petFont(13).foregroundStyle(HabitatStyle.ink.opacity(0.92))
                    .lineLimit(5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let message = state.message {
                PetGiftMessage(text: message)
            }
            Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
            VStack(alignment: .leading, spacing: 7) {
                row(Text("획득 경로")) { Text(state.card.sourceLabel) }
                switch state.card {
                case .outfit(let record, let item):
                    row(Text("기한")) { Text(state.remaining) }
                    // 내 펫 화면의 "사용 가능"(알을 받을 수 있음)과 번역이 달라 따로 둔 키다.
                    row(Text(LocalizedStringResource("items.tooltip.usable", defaultValue: "사용 가능"))) { Text(verbatim: item.speciesLine) }
                    row(Text("획득일")) { Text(record.receivedAt, format: .dateTime.year().month().day()) }
                case .consumable(let item, let count, let grant):
                    row(Text("남은 개수")) { Text("\(count)개") }
                    if grant.expiresAt != nil { row(Text("기한")) { Text(state.remaining) } }
                    row(Text("획득일")) { Text(grant.receivedAt, format: .dateTime.year().month().day()) }
                    // 보물상자는 품종마다의 확률과 금빛 특별 무늬 확률을 적는다(투명한 공개, 사용자 결정 2026-12-05).
                    // 품종이 많으면 창이 화면을 넘으므로 앞의 몇 줄만 보이고, 전체는 오른쪽 클릭의 "확률 보기" 창에 둔다.
                    if let chest = item.chest, item.isChest {
                        Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
                        Text("확률").petFont(12, .semibold).foregroundStyle(HabitatStyle.secondary)
                        PetChestOddsList(chest: chest, limit: PetChestOddsList.tooltipRows)
                    }
                }
            }
        }
        .padding(16)
        .frame(width: Self.width, alignment: .leading)
        .background(Color(red: 0.13, green: 0.135, blue: 0.145), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        // 그림자는 두지 않는다(사용자 의견, 2026-12-05). 옅은 테두리만으로 뒤와 나눈다.
        .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1) }
        .foregroundStyle(HabitatStyle.ink)
        .allowsHitTesting(false)
        // 칸이 VoiceOver에 같은 내용을 읽어 준다(값과 설명).
        .accessibilityHidden(true)
    }

    private func row<Value: View>(_ title: Text, @ViewBuilder value: () -> Value) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            title.petFont(12).foregroundStyle(HabitatStyle.secondary)
            Spacer(minLength: 8)
            value().petFont(12, .semibold).multilineTextAlignment(.trailing)
        }
    }
}

// 입은 카드의 크기 점. 작게, 중간, 크게를 크기가 다른 점 세 개로 보인다. 글자 칸은 투박해서(사용자 의견, 2026-12-05) 무대 아래 판을 없애고 카드 안으로 옮겼다.
// 점마다 이름(도움말, VoiceOver, 음성 명령)이 있고 VoiceOver에서는 위아래로 쓸어 바꾼다.
private struct PetSizeDots: View {
    let selection: PetOutfitSize
    let name: String
    let reducedMotion: Bool
    let choose: (PetOutfitSize) -> Void

    private func diameter(_ size: PetOutfitSize) -> CGFloat {
        switch size {
        case .small: 6
        case .medium: 9
        case .large: 12
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(PetOutfitSize.allCases) { size in
                let selected = size == selection
                Button {
                    withAnimation(reducedMotion ? nil : .easeOut(duration: 0.15)) { choose(size) }
                } label: {
                    Circle().fill(selected ? HabitatStyle.ink : .white.opacity(0.38))
                        .frame(width: diameter(size), height: diameter(size))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).petPointer()
                .help(size.title)
                .accessibilityLabel(Text(size.title))
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                .accessibilityInputLabels([Text(size.title)])
            }
        }
        .padding(.horizontal, 5)
        .background(.black.opacity(0.5), in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("\(name) 크기"))
        .accessibilityValue(Text(selection.title))
        .accessibilityAdjustableAction { direction in
            let all = PetOutfitSize.allCases
            guard let index = all.firstIndex(of: selection) else { return }
            switch direction {
            case .increment: if index + 1 < all.count { choose(all[index + 1]) }
            case .decrement: if index > 0 { choose(all[index - 1]) }
            @unknown default: break
            }
        }
    }
}

// 보물상자 칸에만 "확률 보기" VoiceOver 동작을 단다.
private struct PetOddsAction: ViewModifier {
    let chest: Bool
    let show: () -> Void

    func body(content: Content) -> some View {
        if chest { content.accessibilityAction(named: Text("확률 보기"), show) } else { content }
    }
}

// 보물상자 하나의 확률 전체(아이템 칸의 오른쪽 클릭, VoiceOver 동작 "확률 보기"). 품종이 많아도 넘겨 본다.
struct PetChestOddsSheet: View {
    let name: String
    let chest: PetChest
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("\(name) 확률").petFont(17, .semibold)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 12)
                Button("닫기", action: close).keyboardShortcut(.cancelAction)
            }
            ScrollView {
                PetChestOddsList(chest: chest).padding(.trailing, 6)
            }
            .frame(maxHeight: 420)
        }
        .padding(20)
        .frame(width: 340)
        .foregroundStyle(HabitatStyle.ink)
        .background(Color(red: 0.13, green: 0.135, blue: 0.145))
    }
}

// 카드의 VoiceOver 성격. 치장은 누르면 입고 벗고, 소모 아이템은 누르면 하나 먹인다.
private struct PetItemRowTraits: ViewModifier {
    let card: PetItemCard
    let worn: Bool
    let usable: Bool

    func body(content: Content) -> some View {
        switch card {
        case .outfit:
            content
                .accessibilityAddTraits(worn ? [.isButton, .isSelected] : .isButton)
                .accessibilityHint(worn ? Text("누르면 벗어요") : usable ? Text("누르면 입어요") : Text(verbatim: ""))
                .accessibilityInputLabels([Text(verbatim: card.name)])
        case .consumable(let item, _, _) where item.isChest:
            content
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(Text("누르면 보물상자를 열어요"))
                .accessibilityInputLabels([Text(verbatim: card.name), Text("열기")])
        case .consumable(let item, _, _):
            content
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(!usable ? Text(verbatim: "") : item.kind?.feeds == true ? Text("누르면 하나 먹여요") : Text("누르면 하나 써요"))
                .accessibilityInputLabels([Text(verbatim: card.name), Text("사용하기")])
        }
    }
}

// 아이템 그림. 치장은 착용에 쓰는 블록만, 소모 아이템은 음식 블록 모델을 별도 장면에서 찍는다. 선물함, 카드, 크기 판이 같은 그림을 쓴다.
// 하나로 합친(flattenedClone) 음식 노드는 boundingSphere가 0이라 카메라가 비었다(2026-12-05). 그래서 크기는 블록 칸에서 직접 잰다.
private struct PetItemArtwork: View {
    private let key: String
    private let make: () -> (node: SCNNode, center: SCNVector3, radius: CGFloat)?
    private static let cache = NSCache<NSString, NSImage>()

    init(outfit: PetOutfit) {
        key = "outfit:" + outfit.id
        make = {
            guard let base = PetSceneController.model("dog-grown-nureong"), let node = PetOutfits.blocksNode(outfit, base: base, scale: 1) else { return nil }
            let (center, radius) = node.boundingSphere
            return (node, center, CGFloat(radius))
        }
    }

    init(consumable: PetConsumable) {
        if consumable.isChest, let chest = consumable.chest {
            // 보물상자는 정의의 색으로 상자 블록을 찍는다. 색이 같으면 그림을 같이 쓴다.
            key = "chest:" + ["wood", "trim", "gem"].map { chest.color($0) }.joined(separator: ",")
            make = { (PetChestModel.closed(chest), PetChestModel.center, PetChestModel.radius) }
            return
        }
        key = "consumable:" + consumable.id
        make = {
            guard let model = FoodModel.all.first(where: { $0.id == consumable.model }), !model.cells.isEmpty else { return nil }
            var low = SIMD3<Float>(repeating: .infinity), high = SIMD3<Float>(repeating: -.infinity)
            for cell in model.cells {
                let p = SIMD3<Float>(cell.p[0], cell.p[1], cell.p[2]), half = SIMD3<Float>(cell.s[0], cell.s[1], cell.s[2]) / 2
                low = simd_min(low, p - half)
                high = simd_max(high, p + half)
            }
            let middle = (low + high) / 2
            return (model.node(), SCNVector3(middle.x, middle.y, middle.z), CGFloat(simd_length(high - low) / 2))
        }
    }

    var body: some View {
        Group {
            if let image = picture() {
                Image(nsImage: image).resizable().scaledToFit()
            }
        }
        .accessibilityHidden(true)
    }

    private func picture() -> NSImage? {
        if let image = Self.cache.object(forKey: key as NSString) { return image }
        guard let (model, center, radius) = make(), radius > 0 else { return nil }
        let scene = SCNScene()
        scene.rootNode.addChildNode(model)
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = Double(radius) * 1.05
        camera.position = SCNVector3(center.x + radius * 2, center.y + radius * 1.8, center.z + radius * 4)
        scene.rootNode.addChildNode(camera)
        camera.look(at: center)
        let renderer = SCNRenderer(device: nil, options: nil)
        renderer.autoenablesDefaultLighting = true
        renderer.scene = scene
        renderer.pointOfView = camera
        let shot = renderer.snapshot(atTime: 0, with: CGSize(width: 320, height: 320), antialiasingMode: .multisampling4X)
        let image = Self.trimmed(shot) ?? shot
        Self.cache.setObject(image, forKey: key as NSString)
        return image
    }

    // 투명한 가장자리를 잘라 낸다. 각도에 따라 그림이 한쪽으로 쏠리거나(모자) 납작한 아이템이 작게 보이던(목줄) 것을 막아,
    // 어느 아이템이든 칸 가운데에 칸을 채우는 크기로 놓인다(2026-12-05).
    private static func trimmed(_ image: NSImage) -> NSImage? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let width = cg.width, height = cg.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        var minX = width, minY = height, maxX = -1, maxY = -1
        for y in 0..<height {
            for x in 0..<width where pixels[(y * width + x) * 4 + 3] > 8 {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        // 그린 메모리는 위에서부터 줄이 놓인다. CGImage 자르기도 위가 0이다.
        guard let cropped = cg.cropping(to: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)) else { return nil }
        return NSImage(cgImage: cropped, size: NSSize(width: cropped.width, height: cropped.height))
    }
}


struct PetItemInfoStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 11, weight: .semibold)).frame(width: 14)
            configuration.title.petFont(12)
        }
        .foregroundStyle(HabitatStyle.secondary)
    }
}

extension PetOutfitSize {
    var title: LocalizedStringKey {
        switch self {
        case .small: "작게"
        case .medium: "중간"
        case .large: "크게"
        }
    }
}

extension PetOutfit {
    // 받은 뒤 쓸 수 있는 기간(선물함). nil이면 무기한이다.
    static func durationText(days: Int?) -> LocalizedStringKey {
        guard let days else { return "무기한" }
        return "수령 후 \(days)일 사용 가능"
    }

    // 입을 수 있는 종 한 줄. 종이 정해져 있으면 종 이름, 아니면 종족 이름, 둘 다 없으면 "모든 종"이다. 단계가 정해져 있으면 뒤에 붙인다.
    var speciesLine: String {
        var names: [String] = []
        if let species, !species.isEmpty {
            names = species.compactMap { PetContent.species($0).map { PetContent.localized($0.name) } }
        } else if let families, !families.isEmpty {
            names = families.compactMap { PetContent.family($0).map { PetContent.localized($0.name) } }
        }
        var line = names.isEmpty ? String(localized: "모든 종") : names.joined(separator: PetContent.listSeparator)
        if let stages, !stages.isEmpty {
            let titles = stages.compactMap { PetStage(rawValue: $0)?.title }
            if !titles.isEmpty { line += " (" + titles.joined(separator: PetContent.listSeparator) + ")" }
        }
        return line
    }
}

#Preview("아이템") { PetItemsView().environmentObject(PetStore(startTimer: false)).frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() } }
