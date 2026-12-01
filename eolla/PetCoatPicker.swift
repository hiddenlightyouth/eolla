import SwiftUI

// 종 카드 하나에서 같은 종의 다른 색 펫을 넘겨 보는 부품(EOLLA-39). 도감 칸과 내 펫의 어른 카드가 함께 쓴다.
// 새 창을 열지 않고 카드 안에서 바꾼다(사용자 결정, 2026-12-01). 색마다 카드를 두면 어른이 많아질 때 내 펫이 끝없이 길어졌다(어른 58마리면 창 열두 개 높이).
// 이름 아래 털색 동그라미를 누르면 그 색 펫이 보이고, 그림 양옆 꺾쇠는 끝에서 처음으로 이어서 돈다(사용자 요청: 원처럼 계속 돌기).
// 가진 적 없는 색은 빈 테두리이고 누를 수 없다. 미리 보여 주지 않는다(사용자 결정).
enum PetCoats {
    // 펫의 실제 털색. 예전 판타지 색은 그 종의 털색으로 옮겨 센다.
    static func coat(_ pet: PetRecord) -> String { PetContent.resolveColor(species: pet.species, pet.color) }

    // 넘겨 보는 순서: 종의 털색 순서, 같은 색이면 입양한 순서다. 순서가 정해져 있어야 꺾쇠로 돌 때 자리가 뛰지 않는다.
    static func ordered(_ pets: [PetRecord]) -> [PetRecord] {
        guard let first = pets.first else { return [] }
        let order = Dictionary((PetContent.species(first.species)?.colors ?? []).enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        return pets.sorted {
            let a = (order[coat($0)] ?? .max, $0.adoptedAt, $0.id.uuidString)
            let b = (order[coat($1)] ?? .max, $1.adoptedAt, $1.id.uuidString)
            return a < b
        }
    }

    // 지금 펫에서 delta만큼 옮긴 펫. 끝에서 처음으로 이어진다.
    static func step(_ pets: [PetRecord], from id: UUID, by delta: Int) -> UUID? {
        guard !pets.isEmpty else { return nil }
        let index = pets.firstIndex { $0.id == id } ?? 0
        return pets[((index + delta) % pets.count + pets.count) % pets.count].id
    }
}

// 털색 동그라미 줄. 가진 색은 그 색으로 채우고, 지금 보이는 펫의 색에 테두리를 두른다.
// 같은 색이 둘 이상이면 옆에 수를 적고, 누를 때마다 그 색 펫을 차례로 보인다.
// 그 색에 금빛 특별 무늬 펫이 있으면 바깥 고리를 늘 금빛으로 두르고, 보이는 색이면 더 진하게 한다(사용자 요청, 2026-12-01).
// 넘겨 보지 않아도 어느 색이 특별한지 보인다. 동그라미 자체의 테두리를 금빛으로 하면 크림, 살구 같은 밝은 털색과 섞여 보이지 않았다.
struct PetCoatPicker: View {
    let colors: [PetFamily.Species.Color]
    // PetCoats.ordered 순서.
    let pets: [PetRecord]
    let shown: UUID
    var calm = false
    let choose: (UUID) -> Void

    private static func fill(_ color: PetFamily.Species.Color) -> Color {
        let value = Int(color.coat["body"] ?? "", radix: 16) ?? 0x808080
        return Color(red: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
    }

    var body: some View {
        let current = pets.first { $0.id == shown }.map(PetCoats.coat)
        let owners = Dictionary(grouping: pets, by: PetCoats.coat)
        let met = colors.filter { owners[$0.id] != nil }
        HStack(spacing: 4) {
            ForEach(colors, id: \.id) { color in
                let mine = owners[color.id] ?? []
                let selected = current == color.id
                let rare = mine.contains(where: \.isRare)
                // VoiceOver 값과 포인터 설명에 붙이는 것: 같은 색 수, 특별 무늬.
                let notes = [mine.count > 1 ? String(localized: "\(mine.count)마리") : nil, rare ? String(localized: "특별 무늬") : nil].compactMap { $0 }
                let name = PetContent.localized(color.name)
                Button {
                    // 이미 보이는 색을 다시 누르면 그 색의 다음 펫이다.
                    if selected, let next = PetCoats.step(mine, from: shown, by: 1) { choose(next) } else if let first = mine.first { choose(first.id) }
                } label: {
                    HStack(spacing: 2) {
                        Circle().fill(mine.isEmpty ? .clear : Self.fill(color))
                            .overlay { Circle().strokeBorder(mine.isEmpty ? HabitatStyle.muted : .white.opacity(0.35), lineWidth: 1) }
                            .frame(width: 12, height: 12)
                            .padding(3)
                            .overlay { Circle().strokeBorder(rare ? HabitatStyle.gold.opacity(selected ? 1 : 0.6) : HabitatStyle.ink.opacity(selected ? 0.9 : 0), lineWidth: 1.5) }
                        if mine.count > 1 {
                            Text(verbatim: "\(mine.count)").petFont(10.5, .medium).monospacedDigit().foregroundStyle(HabitatStyle.muted)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain).petPointer()
                .disabled(mine.isEmpty)
                .help(mine.isEmpty ? Text("아직 못 만난 색상") : Text(verbatim: ([name] + notes).joined(separator: PetContent.listSeparator)))
                .accessibilityLabel(mine.isEmpty ? Text("아직 못 만난 색상") : Text(verbatim: name))
                .accessibilityValue(Text(verbatim: notes.joined(separator: PetContent.listSeparator)))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .animation(calm ? nil : .easeOut(duration: 0.2), value: current)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("색상 \(met.count)/\(colors.count)"))
    }
}

// 그림 양옆의 꺾쇠. 포인터가 카드 위에 있을 때만 보인다. 보이지 않을 때는 눌리지 않아 카드 클릭을 막지 않는다.
// VoiceOver와 음성 명령은 털색 동그라미로 고르므로 꺾쇠는 숨긴다.
struct PetCoatArrows: View {
    let visible: Bool
    let step: (Int) -> Void

    var body: some View {
        HStack {
            arrow("chevron.left", "이전 색상") { step(-1) }
            Spacer(minLength: 0)
            arrow("chevron.right", "다음 색상") { step(1) }
        }
        .padding(.horizontal, 10)
        .opacity(visible ? 1 : 0)
        .allowsHitTesting(visible)
        .animation(.easeOut(duration: 0.15), value: visible)
        .accessibilityHidden(true)
    }

    private func arrow(_ symbol: String, _ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(HabitatStyle.ink)
                .frame(width: 26, height: 26).contentShape(Circle())
        }
        .buttonStyle(.plain).petPointer().petGlass(in: Circle())
        .help(Text(title))
    }
}

#Preview("털색 동그라미") {
    let pets = ["cream", "cream", "brown"].map { PetRecord(species: "cheese", color: $0, family: "cat") }
    return PetCoatPicker(colors: PetContent.species("cheese")?.colors ?? [], pets: PetCoats.ordered(pets), shown: pets[0].id) { _ in }.padding()
}
