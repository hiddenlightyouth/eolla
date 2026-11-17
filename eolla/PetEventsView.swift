import SwiftUI

// 이벤트 화면(사용자 요청, 2026-11-17). 도감처럼 칸을 격자로 늘어놓고, 칸을 누르면 그 이벤트의 자세한 화면으로 들어간다.
// 칸은 상태별 묶음(진행 중, 예정, 종료됨)에 나뉘고, 칸마다 기간과 상태 표시를 둔다. 상태는 색과 글자로 함께 알린다.
// 이벤트 목록은 PetEvent.all에 있다. 새 이벤트는 거기에 한 줄 더하고 그림(PetEventArt)을 만든다.
// 크리스마스 그림은 Blender로 만든 트리(ChristmasTree, scripts/render/christmas-tree.py)를 붉은 바탕과 눈 언덕 위에 세운다.
// 동작 줄이기(시스템 또는 앱 설정)가 켜져 있으면 눈이 멈춘다. 그림은 VoiceOver에서 숨기고 글만 읽는다.

struct PetEvent: Identifiable, Hashable {
    enum Status { case live, upcoming, ended }
    enum Art { case christmas }

    let id: String
    let title: LocalizedStringResource
    let tagline: LocalizedStringResource
    let summary: LocalizedStringResource
    let art: Art
    // 시작하는 날 0시부터 끝나는 날 24시까지(이 Mac의 시간대).
    let start: DateComponents
    let end: DateComponents

    static let all: [PetEvent] = [
        PetEvent(id: "christmas_2026", title: "크리스마스 이벤트", tagline: "메리 크리스마스",
                 summary: "펫과 함께 보낼 겨울 이벤트를 준비하고 있어요.", art: .christmas,
                 start: DateComponents(year: 2026, month: 12, day: 1), end: DateComponents(year: 2026, month: 12, day: 25)),
    ]

    static func == (lhs: PetEvent, rhs: PetEvent) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    var startDate: Date { Calendar.current.date(from: start) ?? .distantFuture }
    var endDate: Date {
        let last = Calendar.current.date(from: end) ?? .distantFuture
        return Calendar.current.date(byAdding: .day, value: 1, to: last) ?? last
    }

    func status(at now: Date) -> Status {
        if now < startDate { return .upcoming }
        return now < endDate ? .live : .ended
    }

    // "2026년 12월 1일 ~ 12월 25일". 끝나는 해가 같으면 해를 한 번만 쓴다.
    var period: String {
        let last = Calendar.current.date(from: end) ?? endDate
        let sameYear = start.year == end.year
        let from = startDate.formatted(.dateTime.year().month().day())
        let to = sameYear ? last.formatted(.dateTime.month().day()) : last.formatted(.dateTime.year().month().day())
        return "\(from) ~ \(to)"
    }

    // 상태 옆의 짧은 한 줄: 며칠 뒤 시작, 며칠 남음, 끝난 날.
    func countdown(at now: Date) -> String {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        switch status(at: now) {
        case .upcoming:
            let days = calendar.dateComponents([.day], from: today, to: startDate).day ?? 0
            return days <= 1 ? String(localized: "내일 시작") : String(localized: "\(days)일 뒤 시작")
        case .live:
            let days = calendar.dateComponents([.day], from: today, to: endDate).day ?? 0
            return days <= 1 ? String(localized: "오늘 종료") : String(localized: "\(days)일 남음")
        case .ended:
            return String(localized: "종료됨")
        }
    }
}

extension PetEvent.Status {
    var title: LocalizedStringKey {
        switch self {
        case .live: "진행 중"
        case .upcoming: "예정"
        case .ended: "종료됨"
        }
    }

    var symbol: String {
        switch self {
        case .live: "circle.fill"
        case .upcoming: "calendar"
        case .ended: "checkmark"
        }
    }

    // 상태 표시의 바탕과 글자. 진행 중은 초록, 예정은 금빛, 종료됨은 회색이다. 글자도 함께 두어 색만으로 알리지 않는다.
    var fill: Color {
        switch self {
        case .live: HabitatStyle.green
        case .upcoming: HabitatStyle.gold
        case .ended: Color(red: 0.32, green: 0.33, blue: 0.34)
        }
    }

    var ink: Color { self == .ended ? HabitatStyle.ink : Color.black.opacity(0.85) }
}

// 상태 표시 하나. 칸의 오른쪽 위와 자세한 화면에 쓴다.
struct PetEventStatusBadge: View {
    let status: PetEvent.Status
    var large = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: status.symbol).font(.system(size: status == .live ? 7 : (large ? 11 : 10), weight: .bold))
            Text(status.title).petFont(large ? 13 : 12, .bold)
        }
        .foregroundStyle(status.ink)
        .padding(.horizontal, large ? 13 : 11).frame(height: large ? 30 : 26)
        .background(status.fill, in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

struct PetEventsView: View {
    @EnvironmentObject private var store: PetStore
    // 다른 앱을 쓰는 동안에는 눈을 멈춘다(무대와 같은 규칙, 출시 전 점검 2026-11-18).
    @Environment(\.appearsActive) private var appearsActive
    var onClose: () -> Void = {}
    @State private var selected: PetEvent?

    var body: some View {
        // 상태는 날짜가 바뀌면 달라지므로 1분마다 다시 본다.
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            if let event = selected {
                PetPage(title: LocalizedStringKey(String(localized: event.title)), width: 760, onClose: { selected = nil }) {
                    PetEventDetail(event: event, now: timeline.date, moving: !store.reducedMotion && appearsActive)
                }
                .transition(.opacity)
            } else {
                PetPage(title: "이벤트", width: 920, onClose: onClose) {
                    list(now: timeline.date)
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: selected)
    }

    private func list(now: Date) -> some View {
        let groups: [(PetEvent.Status, [PetEvent])] = [PetEvent.Status.live, .upcoming, .ended].map { status in
            (status, PetEvent.all.filter { $0.status(at: now) == status }.sorted { $0.startDate < $1.startDate })
        }
        return VStack(alignment: .leading, spacing: 44) {
            ForEach(groups.filter { !$0.1.isEmpty }, id: \.0) { status, events in
                VStack(alignment: .leading, spacing: 14) {
                    heading(status, count: events.count)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
                        ForEach(events) { event in
                            PetEventCard(event: event, status: status, countdown: event.countdown(at: now), calm: store.reducedMotion) {
                                PetAnalytics.shared.log("event_opened", ["event": event.id, "status": "\(status)"])
                                selected = event
                            }
                        }
                    }
                }
            }
            if PetEvent.all.isEmpty {
                Text("아직 열린 이벤트가 없어요.").petFont(14).foregroundStyle(HabitatStyle.muted)
            }
        }
    }

    private func heading(_ status: PetEvent.Status, count: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(status.title).petFont(17, .semibold)
            Text(verbatim: "\(count)").petFont(14, .medium).monospacedDigit().foregroundStyle(HabitatStyle.secondary)
            Rectangle().fill(LinearGradient(colors: [.white.opacity(0.14), .clear], startPoint: .leading, endPoint: .trailing)).frame(height: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

// 이벤트 칸 하나. 도감 칸과 같은 크기와 모양이고, 누르면 자세한 화면으로 들어간다. 끝난 이벤트는 그림이 흐려진다.
private struct PetEventCard: View {
    let event: PetEvent
    let status: PetEvent.Status
    let countdown: String
    let calm: Bool
    let open: () -> Void
    @State private var hovering = false

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 18, style: .continuous) }

    var body: some View {
        Button(action: open) {
            VStack(spacing: 0) {
                PetEventArt(art: event.art, compact: true, moving: false)
                    .frame(height: 200)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 18, topTrailingRadius: 18, style: .continuous))
                    .saturation(status == .ended ? 0 : 1)
                    .opacity(status == .ended ? 0.55 : 1)
                    .overlay(alignment: .topTrailing) { PetEventStatusBadge(status: status).padding(10) }
                VStack(spacing: 6) {
                    Text(event.title).petFont(15, .semibold).lineLimit(1)
                    Text(verbatim: event.period).petFont(12.5).monospacedDigit().foregroundStyle(HabitatStyle.secondary).lineLimit(1)
                    Text(verbatim: countdown).petFont(12.5, .medium).monospacedDigit()
                        .foregroundStyle(status == .ended ? HabitatStyle.muted : status.fill).lineLimit(1)
                }
                .frame(height: 70, alignment: .top)
                .padding(.top, 14).padding(.bottom, 10)
            }
            .frame(maxWidth: .infinity)
            .background { shape.fill(LinearGradient(colors: [.white.opacity(0.08), .white.opacity(0.02)], startPoint: .top, endPoint: .bottom)) }
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [(status == .live ? HabitatStyle.green : .white).opacity(hovering ? 0.5 : 0.28), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain).petPointer()
        .scaleEffect(hovering && !calm ? 1.025 : 1)
        .animation(.easeOut(duration: 0.2), value: hovering)
        .onHover { hovering = $0 }
        .help(Text(event.title))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(event.title))
        .accessibilityValue(Text(status.title) + Text(verbatim: ", \(event.period), \(countdown)"))
        .accessibilityHint("자세히 보기")
        .accessibilityAddTraits(.isButton)
        .accessibilityInputLabels([Text(event.title)])
    }
}

// 이벤트의 자세한 화면. 큰 그림, 상태와 기간, 소개 글 순서다. 왼쪽 위 X나 Esc로 목록으로 돌아간다.
private struct PetEventDetail: View {
    let event: PetEvent
    let now: Date
    let moving: Bool

    var body: some View {
        let status = event.status(at: now)
        VStack(alignment: .leading, spacing: 24) {
            PetEventArt(art: event.art, compact: false, moving: moving, tagline: event.tagline)
                .frame(height: 400)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(HabitatStyle.gold.opacity(0.4), lineWidth: 1) }
                .saturation(status == .ended ? 0 : 1)
            HStack(spacing: 12) {
                PetEventStatusBadge(status: status, large: true)
                Text(verbatim: event.period).petFont(15, .semibold).monospacedDigit()
                Text(verbatim: event.countdown(at: now)).petFont(14).monospacedDigit().foregroundStyle(HabitatStyle.secondary)
            }
            .accessibilityElement(children: .combine)
            Text(event.summary).petFont(15).foregroundStyle(HabitatStyle.ink.opacity(0.88))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// 이벤트마다의 그림. compact는 목록 칸의 작은 그림이다.
private struct PetEventArt: View {
    let art: PetEvent.Art
    let compact: Bool
    let moving: Bool
    var tagline: LocalizedStringResource? = nil

    var body: some View {
        switch art {
        case .christmas: ChristmasScene(compact: compact, moving: moving, tagline: tagline)
        }
    }
}

private enum Christmas {
    static let night = [Color(red: 0.58, green: 0.07, blue: 0.10), Color(red: 0.30, green: 0.03, blue: 0.06)]
    static let warm = Color(red: 0.95, green: 0.30, blue: 0.25)
    static let snow = Color(red: 0.95, green: 0.96, blue: 0.97)
}

// 붉은 밤, 내리는 눈, 눈 언덕 위의 트리. 큰 그림은 왼쪽에 이벤트 한마디를 둔다.
private struct ChristmasScene: View {
    let compact: Bool
    let moving: Bool
    var tagline: LocalizedStringResource?

    var body: some View {
        ZStack(alignment: .bottom) {
            // 트리 뒤를 조금 밝혀 붉은 배경에서 트리가 떠 보이게 한다.
            RadialGradient(colors: [Christmas.warm.opacity(0.35), .clear], center: UnitPoint(x: compact ? 0.5 : 0.74, y: 0.55), startRadius: 10, endRadius: compact ? 140 : 260)
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !moving)) { timeline in
                ChristmasSnowfall(time: moving ? timeline.date.timeIntervalSinceReferenceDate : 0, count: compact ? 30 : 70)
            }
            ChristmasGround()
            if compact {
                tree.frame(height: 160).padding(.bottom, 6)
            } else {
                HStack(alignment: .bottom, spacing: 0) {
                    if let tagline {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("겨울 이벤트").petFont(13.5, .semibold).foregroundStyle(HabitatStyle.gold)
                            Text(tagline).petFont(30, .bold).foregroundStyle(HabitatStyle.ink).padding(.top, 6)
                        }
                        .padding(.bottom, 150)
                    }
                    Spacer(minLength: 8)
                    tree.frame(height: 360).padding(.trailing, 28).padding(.bottom, 14)
                }
                .padding(.leading, 40)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: Christmas.night, startPoint: .top, endPoint: .bottom))
        .accessibilityHidden(true)
    }

    private var tree: some View {
        Image("ChristmasTree").resizable().interpolation(.high).scaledToFit()
            // 트리와 선물 발밑의 옅은 그림자. 그림에는 바닥이 없다.
            .background(alignment: .bottom) {
                Ellipse().fill(Color(red: 0.52, green: 0.05, blue: 0.08).opacity(0.35)).frame(height: 20).scaleEffect(x: 0.75).blur(radius: 8).offset(y: -4)
            }
    }
}

// 화면 전체에 천천히 내리는 눈. 자리와 크기는 번호로 정해져 있어 다시 그려도 같은 눈송이다.
private struct ChristmasSnowfall: View {
    let time: Double
    var count = 70

    var body: some View {
        Canvas { context, size in
            let height = size.height + 20
            for index in 0..<count {
                let seed = Double(index)
                let radius = 1 + 2.2 * Self.random(seed + 0.1)
                let speed = 10 + radius * 8
                let x = Self.random(seed) * size.width + sin(time * 0.5 + seed) * 6 * radius
                let y = (Self.random(seed + 0.5) * height + time * speed).truncatingRemainder(dividingBy: height) - 10
                let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: rect), with: .color(Christmas.snow.opacity(0.3 + 0.5 * Self.random(seed + 0.3))))
            }
        }
        .accessibilityHidden(true)
    }

    private static func random(_ value: Double) -> Double {
        let x = sin(value * 12.9898) * 43758.5453
        return x - x.rounded(.down)
    }
}

// 아래쪽에 쌓인 눈 언덕 두 겹. 카드 크기를 넘지 않도록 Canvas 안에서 카드에 맞춰 그린다.
private struct ChristmasGround: View {
    var body: some View {
        Canvas { context, size in
            let back = CGRect(x: -size.width * 0.35, y: size.height - 64, width: size.width * 1.3, height: 160)
            let front = CGRect(x: size.width * 0.3, y: size.height - 48, width: size.width * 1.1, height: 140)
            context.fill(Path(ellipseIn: back), with: .color(Christmas.snow.opacity(0.14)))
            context.fill(Path(ellipseIn: front), with: .color(Christmas.snow.opacity(0.88)))
        }
        .accessibilityHidden(true)
    }
}

#Preview("이벤트 자세히") { PetEventDetail(event: PetEvent.all[0], now: .now, moving: true).padding(40).frame(width: 840, height: 700).background { HabitatSurface() } }
#Preview("이벤트") { PetEventsView().environmentObject(PetStore(startTimer: false)).frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() } }
