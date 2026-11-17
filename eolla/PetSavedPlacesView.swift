import SwiftUI

// 설정의 "저장된 위치 확인하기"(사용자 요청, 2026-11-17). 위치 기억하기가 모은 칸과 그곳에서 앱을 켜 둔 시간을 오래 머문 곳부터 보여 준다.
// 칸의 동네 이름은 목록을 열었을 때 Apple에 물어 찾는다(PlaceNames). 이름은 저장하지 않는다. docs/feature-places.md
struct PetSavedPlacesView: View {
    @EnvironmentObject private var store: PetStore
    @ObservedObject private var names = PlaceNames.shared
    var onClose: () -> Void = {}

    var body: some View {
        let saved = store.savedPlaces
        PetPage(title: "저장된 위치", width: 640, onClose: onClose) {
            VStack(alignment: .leading, spacing: 20) {
                Text("약 3km 크기로 뭉갠 대략적인 위치와 그곳에서 Eolla를 켜 둔 시간만 이 Mac에 저장해요. iCloud에는 올리지 않아요. 3시간 넘게 머문 곳은 익숙한 곳이 돼요.")
                    .petFont(13).foregroundStyle(HabitatStyle.muted).fixedSize(horizontal: false, vertical: true)
                if saved.isEmpty {
                    empty
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(saved.enumerated()), id: \.element.id) { index, place in
                            if index > 0 { Rectangle().fill(.white.opacity(0.06)).frame(height: 1).padding(.leading, 70).accessibilityHidden(true) }
                            row(place)
                        }
                    }
                    .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    Text("동네 이름은 이 목록을 열 때 대략적인 위치로 Apple에 물어 찾고, 저장하지 않아요.").petFont(12).foregroundStyle(HabitatStyle.muted).fixedSize(horizontal: false, vertical: true).padding(.leading, 6)
                }
            }
        }
        .task(id: saved.map(\.id)) { names.lookUp(saved.map(\.id)) }
        .onDisappear { names.cancel() }
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Image(systemName: "mappin.slash").font(.system(size: 22, weight: .medium)).foregroundStyle(HabitatStyle.secondary)
                .padding(.bottom, 4).accessibilityHidden(true)
            Text("아직 기억한 위치가 없어요").petFont(15, .medium)
            Text("Eolla를 켜 두면 10분마다 대략적인 위치를 확인해 기억해요.").petFont(13).foregroundStyle(HabitatStyle.muted)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 40).padding(.horizontal, 22)
        .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func title(_ place: SavedPlace) -> Text {
        // 칸 가운데 점의 동네라 정확한 곳처럼 보이지 않게 "부근"을 붙인다.
        if let name = names.names[place.id] { return Text("\(name) 부근") }
        if names.looking, !names.nameless.contains(place.id) { return Text("이름을 찾는 중") }
        return Text("이름을 알 수 없는 곳")
    }

    private func row(_ place: SavedPlace) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: place.here ? "location.fill" : "mappin").font(.system(size: 14, weight: .medium))
                .foregroundStyle(place.here ? HabitatStyle.ink : HabitatStyle.secondary)
                .frame(width: 36, height: 36)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    title(place).petFont(15, .medium).lineLimit(1)
                    if place.here { tag("지금 여기", HabitatStyle.ink) }
                    if place.familiar { tag("익숙한 곳", HabitatStyle.secondary) }
                }
                Text(verbatim: place.id.replacingOccurrences(of: ",", with: ", ")).petFont(12).foregroundStyle(HabitatStyle.muted)
                    .accessibilityLabel(Text("좌표 \(place.id.replacingOccurrences(of: ",", with: ", "))"))
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                Text(verbatim: PlaceBook.stayLabel(place.seconds)).petFont(15, .semibold).monospacedDigit()
                Text("머문 시간").petFont(12).foregroundStyle(HabitatStyle.muted)
            }
        }
        .padding(.horizontal, 22).padding(.vertical, 16)
        // VoiceOver에서는 이름, 표시, 좌표, 머문 시간을 한 줄로 읽는다.
        .accessibilityElement(children: .combine)
    }

    private func tag(_ title: LocalizedStringKey, _ color: Color) -> some View {
        Text(title).petFont(11, .semibold).foregroundStyle(color)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(.white.opacity(0.08), in: Capsule())
            .fixedSize()
    }
}

#Preview("저장된 위치") {
    PetSavedPlacesView().environmentObject(PetStore(startTimer: false))
        .frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() }
}
