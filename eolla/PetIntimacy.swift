import AppKit
import SwiftUI

// 친밀감(EOLLA-412, docs/eolla-rules.md 2-1절). 한 칸이 10%이고 열 칸이면 다 찬다.
// 그날 하나라도 챙기면(쓰다듬기, 간식, 물) 한 칸, 놀아 주면 한 칸 더 오른다. 깎이지 않는다.
// 퍼센트가 아니라 챙긴 날을 적어 둔다. 두 Mac의 기록을 합칠 때 같은 날을 두 번 세지 않고, 서로 다른 날은 둘 다 남는다.
// 필드는 모두 옵셔널이다. 나중 버전이 빼거나 더해도 기록 전체를 손상으로 읽지 않는다.
struct PetIntimacy: Codable, Equatable {
    static let fullSteps = 10
    // 이 기능이 생기기 전부터 키우던 펫에게 미리 채운 칸.
    var start: Int?
    // 챙긴 날과 놀아 준 날("2027-01-02"). 다 차면 더 적지 않으므로 열 개를 크게 넘지 않는다.
    var careDays: [String]?
    var playDays: [String]?

    var percent: Int {
        let steps = min(max(start ?? 0, 0), Self.fullSteps) + (careDays?.count ?? 0) + (playDays?.count ?? 0)
        return min(steps, Self.fullSteps) * 100 / Self.fullSteps
    }

    mutating func noteCare(at date: Date) { note(\.careDays, at: date) }
    mutating func notePlay(at date: Date) { note(\.playDays, at: date) }

    private mutating func note(_ days: WritableKeyPath<PetIntimacy, [String]?>, at date: Date) {
        let day = Self.day(date), noted = self[keyPath: days] ?? []
        guard percent < 100, !noted.contains(day) else { return }
        self[keyPath: days] = (noted + [day]).sorted()
    }

    // 달력의 하루. 이 Mac의 시간대로 자정에 바뀐다.
    static func day(_ date: Date) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    // 두 Mac의 기록을 합친다. 어느 쪽이 먼저여도 같고, 어느 쪽보다도 줄지 않는다.
    func merged(with other: PetIntimacy) -> PetIntimacy {
        func union(_ a: [String]?, _ b: [String]?) -> [String]? {
            a == nil && b == nil ? nil : Set((a ?? []) + (b ?? [])).sorted()
        }
        return PetIntimacy(start: [start, other.start].compactMap { $0 }.max(), careDays: union(careDays, other.careDays), playDays: union(playDays, other.playDays))
    }

    // 친밀감이 없던 기록을 채운다. 함께한 날 하루에 한 칸이고, 날짜는 관리 창의 "함께한 지 N일"(PetStore.togetherLabel)과 같게 센다. 알은 0이다.
    // 새로 받는 알은 처음부터 빈 기록을 가지고 태어나므로 여기 걸리지 않는다. 그래서 펫마다 한 번만 채워진다.
    // 합친 뒤에 부른다(PetStore.merged). 이전 버전 앱을 거쳐 친밀감이 빠진 기록을 먼저 채우면, 다른 Mac에 남은 진짜 기록보다 커진다.
    static func fillMissing(_ habitat: inout SavedHabitat, now: Date = Date()) {
        func fill(_ pet: inout PetRecord) {
            guard pet.intimacy == nil else { return }
            let days = pet.stage == .egg ? 0 : max(0, Int(now.timeIntervalSince(pet.togetherSince) / 86400))
            pet.intimacy = PetIntimacy(start: min(days, fullSteps))
        }
        if habitat.current != nil { fill(&habitat.current!) }
        if habitat.doorEgg != nil { fill(&habitat.doorEgg!) }
        for index in (habitat.resting ?? []).indices { fill(&habitat.resting![index]) }
        for index in habitat.collection.indices { fill(&habitat.collection[index]) }
    }
}

extension PetRecord {
    // 화면에 보일 친밀감. 알이면 nil이라 줄을 두지 않는다.
    var intimacyPercent: Int? { stage == .egg ? nil : intimacy?.percent ?? 0 }
}

extension PetStore {
    // 나온 펫을 챙겼을 때(쓰다듬기, 간식, 물) 부른다. 하루에 몇 번 불러도 한 칸이다. 저장은 부르는 쪽이나 1분마다 도는 저장이 한다.
    func noteIntimacyCare(at date: Date = Date()) {
        guard var pet = current, pet.stage != .egg else { return }
        pet.intimacy = pet.intimacy ?? PetIntimacy()
        pet.intimacy?.noteCare(at: date)
        if pet != current { habitat.current = pet }
    }

    // 나온 펫과 놀아 줬을 때 부른다. 꼬마부터 오른다. 놀아주기(EOLLA-377)가 들어오면 그쪽에서 부른다. 지금은 부르는 곳이 없다.
    func noteIntimacyPlay(at date: Date = Date()) {
        guard var pet = current, pet.stage >= .little else { return }
        pet.intimacy = pet.intimacy ?? PetIntimacy()
        pet.intimacy?.notePlay(at: date)
        if pet != current { habitat.current = pet }
    }
}

// 관리 창 이름 아래의 친밀감 한 줄. 줄었다 차는 돌봄 게이지(PetNeedGauge)와 달리 칸을 나누지 않은 가는 선이다.
struct PetIntimacyLine: View {
    let percent: Int
    private static let width: CGFloat = 150

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Text("친밀감").foregroundStyle(HabitatStyle.secondary)
                Text(verbatim: "\(percent)%").monospacedDigit().foregroundStyle(HabitatStyle.ink)
            }
            .petFont(13.5, .semibold).lineLimit(1).fixedSize()
            Capsule().fill(.white.opacity(0.12)).frame(width: Self.width, height: 4)
                .overlay(alignment: .leading) { Capsule().fill(HabitatStyle.ink).frame(width: Self.width * CGFloat(percent) / 100, height: 4) }
        }
        .animation(.easeOut(duration: 0.35), value: percent)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("친밀감").accessibilityValue(Text(verbatim: "\(percent)%"))
    }
}

// 바탕화면 펫 우클릭 메뉴 맨 위의 친밀감 한 줄. 누를 수 없는 머리글이다.
enum PetIntimacyMenu {
    // 메뉴(PetContextMenu)는 PetScene에서 만들어져 바로 뜬다. 뜨기 시작할 때 맨 위에 줄을 넣는다.
    // 하위 메뉴도 같은 알림을 보내므로 처음 뜨는 메뉴에만 넣는다.
    static func track(percent: Int?, _ action: () -> Void) {
        guard let percent else { action(); return }
        var added = false
        let observer = NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) { note in
            MainActor.assumeIsolated {
                guard !added, let menu = note.object as? NSMenu else { return }
                added = true
                insert(percent, into: menu)
            }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        action()
    }

    static func insert(_ percent: Int, into menu: NSMenu) {
        menu.insertItem(.sectionHeader(title: "\(String(localized: "친밀감")) \(percent)%"), at: 0)
        menu.insertItem(.separator(), at: 1)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 16) {
        PetIntimacyLine(percent: 0)
        PetIntimacyLine(percent: 40)
        PetIntimacyLine(percent: 100)
    }
    .padding(20).background(HabitatStyle.paper)
}
