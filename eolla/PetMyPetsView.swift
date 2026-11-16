import SwiftUI

// 내 펫 화면(docs/feature-friends.md 5절). 내가 가진 펫을 모두 카드로 보여 주고, 누르면 확인 없이 바로 바탕화면에 데리고 나온다.
// 자라는 펫(나온 펫과 쉬는 펫, 자리 셋)과 다 자란 펫으로 나눈다. 문 앞 알과 빈 자리도 카드로 보여 자리 셋 규칙이 눈에 보이게 한다.
// 도감은 만난 종의 기록이고, 이 화면은 내 펫 목록이다.
struct PetMyPetsView: View {
    @EnvironmentObject private var store: PetStore
    var onClose: () -> Void = {}

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 16), count: 3)

    var body: some View {
        let raising = store.allPets.filter { !$0.isGrown }
        let grown = store.allPets.filter(\.isGrown)
        let empty = max(0, PetStore.raisingLimit - store.raisingCount - (store.doorEgg != nil && store.hasRoom ? 1 : 0))
        PetPage(title: "내 펫", width: 920, onClose: onClose) {
            VStack(alignment: .leading, spacing: 40) {
                Text("바탕화면에는 한 번에 한 펫만 나와요. 나와 있는 펫만 자라요.")
                    .petFont(14).foregroundStyle(HabitatStyle.secondary)
                VStack(alignment: .leading, spacing: 14) {
                    heading("자라는 펫", count: Text("\(store.raisingCount)/\(PetStore.raisingLimit)"))
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(Array(raising.enumerated()), id: \.element.id) { index, pet in card(pet, order: index) }
                        if let egg = store.doorEgg { eggCard(egg) }
                        ForEach(0..<empty, id: \.self) { _ in emptyCard }
                    }
                }
                VStack(alignment: .leading, spacing: 14) {
                    heading("다 자란 펫", count: Text("\(grown.count)"))
                    if grown.isEmpty {
                        Text("어른이 된 펫은 여기에 모여요. 언제든 다시 데리고 나올 수 있어요.")
                            .petFont(13).foregroundStyle(HabitatStyle.muted)
                    } else {
                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(Array(grown.enumerated()), id: \.element.id) { index, pet in card(pet, order: raising.count + index) }
                        }
                    }
                }
            }
        }
    }

    private func heading(_ title: LocalizedStringKey, count: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title).petFont(17, .semibold)
            count.petFont(14, .medium).monospacedDigit().foregroundStyle(HabitatStyle.secondary)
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
                .overlay(alignment: .topTrailing) { PetCardBadge(title: "문 앞에 도착", symbol: "sparkles", color: HabitatStyle.gold) }
            VStack(spacing: 8) {
                Text("새로운 알").petFont(15, .semibold)
                Button { store.takeDoorEgg() } label: {
                    Text(store.hasRoom ? "알 줍기" : "자리가 없어요").petFont(12.5, .medium)
                        .padding(.horizontal, 14).frame(height: 30).contentShape(Capsule())
                }
                .buttonStyle(.plain).petGlass(in: Capsule())
                .disabled(!store.hasRoom).opacity(store.hasRoom ? 1 : 0.5)
            }
            .frame(height: 96, alignment: .top).padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
        .background { PetSwitchCard.shape.fill(.white.opacity(0.05)) }
        .overlay { PetSwitchCard.shape.strokeBorder(HabitatStyle.gold.opacity(0.35), lineWidth: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("새로운 알, 문 앞에 도착"))
    }

    private var emptyCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "plus").font(.system(size: 20, weight: .medium)).foregroundStyle(HabitatStyle.muted)
            Text("빈 자리").petFont(13).foregroundStyle(HabitatStyle.muted)
        }
        .frame(maxWidth: .infinity).frame(height: 286)
        .overlay { PetSwitchCard.shape.strokeBorder(.white.opacity(0.13), style: StrokeStyle(lineWidth: 1, dash: [3, 4])) }
        .accessibilityElement(children: .combine)
    }
}

// 펫 카드 하나. 누르면 바로 데리고 나온다. 나와 있는 펫은 "나와 있어요" 표시만 한다.
struct PetSwitchCard: View {
    let pet: PetRecord
    let out: Bool
    let order: Int
    let calm: Bool
    let bringOut: () -> Void
    @State private var hovering = false

    static let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

    private var speciesName: String { PetContent.species(pet.species).map { PetContent.localized($0.name) } ?? "" }

    // 자라는 펫은 다음 단계까지 남은 시간, 알은 깨기까지, 다 자란 펫은 단계만 말한다.
    private var detail: String {
        if pet.isEggWaiting { return String(localized: "깨워 주길 기다려요") }
        let stages = PetStage.allCases
        guard let index = stages.firstIndex(of: pet.stage), index + 1 < stages.count else { return pet.stage.title }
        let next = stages[index + 1]
        let left = Int(max(0, next.start - pet.activeSeconds))
        let time = left >= 3600 ? String(localized: "\(left / 3600)시간 \(left / 60 % 60)분") : String(localized: "\(max(1, left / 60))분")
        return String(localized: "\(next.title)까지 \(time)")
    }

    var body: some View {
        Button(action: { if !out { bringOut() } }) {
            VStack(spacing: 0) {
                PetPortrait(modelID: pet.modelID, color: pet.sceneColor, rare: pet.isRare, order: order)
                    .frame(height: 180)
                    .overlay(alignment: .topTrailing) { if out { PetCardBadge(title: "나와 있어요") } }
                VStack(spacing: 5) {
                    HStack(spacing: 4) {
                        Text(verbatim: pet.name ?? speciesName).petFont(15, .semibold).lineLimit(1)
                        if pet.isRare { Image(systemName: "sparkle").font(.system(size: 10, weight: .semibold)).foregroundStyle(HabitatStyle.gold).accessibilityLabel("특별 무늬") }
                    }
                    Text(verbatim: pet.stage.revealsSpecies ? "\(speciesName), \(pet.stage.title)" : pet.stage.title)
                        .petFont(12.5).foregroundStyle(HabitatStyle.secondary).lineLimit(1)
                    Text(verbatim: pet.isGrown ? " " : detail).petFont(12.5).monospacedDigit().foregroundStyle(HabitatStyle.muted).lineLimit(1)
                    Text(out ? "바탕화면에 있어요" : "데리고 나오기").petFont(12.5, .medium)
                        .foregroundStyle(out ? HabitatStyle.muted : HabitatStyle.ink)
                        .padding(.top, 4)
                }
                .frame(height: 96, alignment: .top).padding(.top, 10)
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
        // 나와 있는 펫은 눌러도 아무 일이 없다. 막아 두면 카드가 흐려져서 대신 동작에서 거른다.
        .scaleEffect(hovering && !out && !calm ? 1.025 : 1)
        .animation(.easeOut(duration: 0.2), value: hovering)
        .onHover { hovering = $0 }
        .help(out ? Text("바탕화면에 있어요") : Text("데리고 나오기"))
        // 카드 하나를 한 번에 읽고, 누르면 데리고 나온다.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [pet.name ?? speciesName, pet.stage.revealsSpecies ? speciesName : nil, pet.stage.title, pet.isGrown ? nil : detail].compactMap { $0 }.joined(separator: ", ")))
        .accessibilityValue(out ? Text("나와 있음") : Text(""))
        .accessibilityHint(out ? Text("") : Text("데리고 나오기"))
        .accessibilityAddTraits(.isButton)
        .accessibilityInputLabels([Text(verbatim: pet.name ?? speciesName)])
    }
}

#Preview("내 펫") { PetMyPetsView().environmentObject(PetStore(startTimer: false)).frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() } }
