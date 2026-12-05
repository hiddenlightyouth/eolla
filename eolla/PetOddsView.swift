import SwiftUI

// 새 알 확률 화면(사용자 요청, 2026-11-18). 도감 제목 줄 오른쪽 위 "확률에 관하여"(EOLLA-233, 전에는 맨 아래)를 누르면 도감 안에서 바뀌어 보이고, 닫으면 도감으로 돌아온다.
// 설정 화면과 같은 무채색 묶음 목록이다. 색 막대, 색 점, 칩, 큰 숫자는 시끄러워 보여 뺐다(사용자 의견, 2026-11-18: 고급스럽게).
// 항목(품종, 무늬, 털색)마다 묶음 하나, 줄마다 이름과 설명, 오른쪽 끝에 확률이다. 세부 목록은 글자만 둔다.
// 숫자는 모두 코드 값에서 계산한다: 유료 품종 PetFamily.paidChance, 특별 무늬 PetRecord.rareOdds.
// 털색은 그 종의 실제 털색만 나온다. 실제에 없는 판타지 색과 그 줄은 없앴다(EOLLA-159).
// 확률이나 유료 품종 수를 바꾸면 이 화면은 저절로 맞는다. 규칙은 docs/eolla-rules.md 7절.
struct PetOddsView: View {
    var onClose: () -> Void = {}
    // 이미 만난 품종(PetStore.metSpecies). 못 만난 품종이 먼저 나오므로 종족별 확률이 사람마다 다르다. 나오지 않는 종족은 0%다.
    var met: Set<String> = []
    // 이미 도착한 새 알(문 앞 알)이 있는지. 그 알은 찾아온 순간 품종이 정해졌고 만난 품종에도 들어가므로, 위 확률은 그다음 알부터다(EOLLA-274).
    var eggArrived = false
    // 품종마다의 세부 확률은 접어 두고 필요할 때만 펼친다(사용자 요청, 2026-11-18).
    @State private var showingBreeds = false
    @State private var showingFree = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var paidBreeds: [PetFamily.Species] { PetContent.families.flatMap { $0.species.filter(\.paid) } }
    private var paid: Double { paidBreeds.isEmpty ? 0 : PetFamily.paidChance }
    private var rare: Double { 1 / Double(PetRecord.rareOdds) }

    var body: some View {
        PetPage(title: "확률에 관하여", width: 560, onClose: onClose) {
            VStack(alignment: .leading, spacing: 28) {
                group("품종") {
                    // 예전 설명("아직 만나지 못한 종족을 먼저")은 실제 뽑기와 달랐고, 97% 하나만 보여 품종마다 똑같이 나누는 줄 알기 쉬웠다(사용자 피드백, 2026-11-20).
                    row("일반 품종", detail: "아직 집사님의 품으로 오지 못한 품종이 먼저 찾아옵니다.", value: 1 - paid)
                    line
                    // 일반 품종 안의 종족별 확률이다(합이 일반 품종 확률). 특별 품종은 아래에서 따로 굴리므로 0%인 종족도 특별 품종으로는 나온다(EOLLA-274).
                    disclosure("일반 품종의 종족별 확률 살펴보기", open: $showingFree)
                    if showingFree {
                        list(PetContent.familyOdds(excluding: met).map { (PetContent.localized($0.family.name), $0.chance) })
                            .padding(.top, -6)
                    }
                    if !paidBreeds.isEmpty {
                        line
                        row("특별 품종", detail: "\(paidBreeds.count)가지 품종이 동등한 확률로 찾아옵니다.", value: paid)
                        line
                        disclosure("품종별 확률 살펴보기", open: $showingBreeds)
                        if showingBreeds {
                            list(paidBreeds.map { (PetContent.localized($0.name), paid / Double(paidBreeds.count)) })
                                .padding(.top, -6)
                        }
                    }
                    if eggArrived {
                        line
                        Text("이미 도착한 새 알은 품종이 정해져 있습니다. 위 확률은 그다음 알부터 적용됩니다.")
                            .petFont(13).foregroundStyle(HabitatStyle.muted).fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 22).padding(.vertical, 18)
                    }
                }
                group("색상") {
                    row("품종별 색상", detail: "품종의 색상은 동등한 확률로 결정됩니다.", value: 1)
                }
                group("무늬") {
                    row("금빛 특별 무늬", detail: "품종과 상관없이 모든 알에서 동등한 확률로 나타납니다.", value: rare)
                }
            }
        }
    }

    // 설정의 카드와 같은 모양: 작은 회색 제목 아래 옅은 묶음.
    private func group<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).petFont(13, .semibold).foregroundStyle(HabitatStyle.muted).padding(.leading, 6)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) { content() }
                .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    // 항목 한 줄. VoiceOver는 "이름, 설명, 확률"을 한 번에 읽는다.
    private func row(_ title: LocalizedStringKey, detail: LocalizedStringKey, value: Double) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).petFont(15, .medium)
                Text(detail).petFont(13).foregroundStyle(HabitatStyle.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Text(verbatim: Self.percent(value)).petFont(15).monospacedDigit().foregroundStyle(HabitatStyle.secondary)
        }
        .padding(.horizontal, 22).padding(.vertical, 20)
        .accessibilityElement(children: .combine)
    }

    // 세부 목록: 이름과 확률만 두 열로.
    private func list(_ items: [(name: String, chance: Double)]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 28), GridItem(.flexible(), spacing: 28)], alignment: .leading, spacing: 12) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(spacing: 8) {
                    Text(verbatim: item.name).petFont(13).foregroundStyle(HabitatStyle.secondary).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(verbatim: Self.percent(item.chance)).petFont(13).monospacedDigit().foregroundStyle(HabitatStyle.muted)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 22).padding(.vertical, 18)
    }

    // 세부 목록을 여닫는 줄. 옅은 글자와 꺾쇠이고, 열리면 꺾쇠가 아래를 본다.
    private func disclosure(_ title: LocalizedStringKey, open: Binding<Bool>) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { open.wrappedValue.toggle() }
        } label: {
            HStack(spacing: 6) {
                Text(title).petFont(13, .medium)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    .rotationEffect(.degrees(open.wrappedValue ? 90 : 0))
            }
            .foregroundStyle(HabitatStyle.muted)
            .padding(.horizontal, 22).frame(height: 46).contentShape(Rectangle())
        }
        .buttonStyle(.plain).petPointer()
        .accessibilityValue(open.wrappedValue ? Text("펼침") : Text("접힘"))
    }

    private var line: some View { Rectangle().fill(.white.opacity(0.06)).frame(height: 1).padding(.leading, 22) }

    // 3%, 0.33%처럼 필요한 만큼만 소수점을 쓴다. 나라마다 소수점과 퍼센트 기호 자리가 다르다.
    static func percent(_ value: Double) -> String {
        // 0보다 크지만 둘째 자리에서 0%로 반올림되는 확률은 "0.01% 미만"처럼 적는다. 0%로 보이면 나오지 않는 것처럼 읽힌다.
        if value > 0, value < 0.00005 { return String(localized: "\(0.0001.formatted(.percent.precision(.fractionLength(2)))) 미만") }
        return value.formatted(.percent.precision(.fractionLength(0...2)))
    }
}

#Preview("확률에 관하여") { PetOddsView(eggArrived: true).frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() } }
