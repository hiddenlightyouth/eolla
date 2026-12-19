import SwiftUI

// 이벤트 화면(EOLLA-338, docs/feature-events.md). 2026-11-17에 처음 만들고 2026-11-18에 뺐다가, 관리자 페이지에서 만든 이벤트를 보여 주도록 되살렸다.
// 도감처럼 칸을 격자로 늘어놓고, 칸을 누르면 그 이벤트의 자세한 화면으로 들어간다. 칸은 상태별 묶음(진행 중, 예정, 종료됨)에 나뉘고, 칸마다 기간과 상태 표시를 둔다.
// 상태는 색과 글자로 함께 알린다. 이벤트 목록은 서버가 준다(PetEventBoard). 보상이 있으면 자세한 화면에서 받는다.
// 그림은 앱에 든 테마(PetEventTheme)다. 겨울(winter)은 Blender로 만든 트리(ChristmasTree, scripts/render/christmas-tree.py)를 붉은 바탕과 눈 언덕 위에 세운다.
// 동작 줄이기(시스템 또는 앱 설정)가 켜져 있거나 관리 창이 화면에 보이지 않으면 눈이 멈춘다. 다른 앱을 쓰는 동안에도 창이 보이면 계속 내린다(사용자 요청, 2026-12-17).
// 그림은 VoiceOver에서 숨기고 글만 읽는다.

extension PetServerEvent.Status {
    var title: LocalizedStringKey {
        switch self {
        case .live: "진행 중"
        case .upcoming: "예정"
        case .ended: "종료됨"
        }
    }

    // 진행 중은 글자만 둔다. 왼쪽 점을 뺐다(사용자 요청, 2026-12-19).
    var symbol: String? {
        switch self {
        case .live: nil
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
    let status: PetServerEvent.Status
    var large = false

    var body: some View {
        HStack(spacing: 5) {
            if let symbol = status.symbol {
                Image(systemName: symbol).font(.system(size: large ? 11 : 10, weight: .bold))
            }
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
    @ObservedObject private var board = PetEventBoard.shared
    // 관리 창이 화면에 보이는지(ContentView의 PetWindowVisibility). 다른 앱을 쓰는 동안에도 창이 보이면 눈이 내린다.
    @Environment(\.petGlassVisible) private var windowVisible
    var onClose: () -> Void = {}
    @State private var selected: String?

    var body: some View {
        // 상태는 날짜가 바뀌면 달라지므로 1분마다 다시 본다.
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            if let id = selected, let event = board.events.first(where: { $0.id == id }) {
                PetEventDetail(event: event, now: timeline.date, moving: !store.reducedMotion && windowVisible,
                               close: { selected = nil; board.clearMessage() }) { store.homePage = .items }
                    .transition(.opacity)
            } else {
                PetPage(title: "이벤트", width: 920, onClose: onClose) {
                    list(now: timeline.date)
                } trailing: {
                    refreshButton
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: selected)
        .task { await board.opened() }
    }

    // 새로 고침 중에도 크기가 바뀌지 않게 자리를 고정하고 안에서 화살표와 도는 표시만 바꾼다(선물함과 같은 모양).
    private var refreshButton: some View {
        ZStack {
            if board.loading {
                ProgressView().controlSize(.small).accessibilityLabel(Text("이벤트를 확인하는 중"))
            } else {
                Button { Task { await board.refresh() } } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 14, weight: .semibold))
                        .frame(width: 40, height: 40).contentShape(Circle())
                }
                .buttonStyle(.plain).petPointer().petGlass(in: Circle())
                .help("이벤트 다시 확인하기").accessibilityLabel("이벤트 다시 확인하기")
                .accessibilityInputLabels([Text("이벤트 다시 확인하기"), Text("새로 고침")])
            }
        }
        .frame(width: 40, height: 40)
    }

    @ViewBuilder private func list(now: Date) -> some View {
        if board.events.isEmpty {
            // 이벤트가 없으면 선 아이콘과 한 줄을 창 가운데에 둔다(EOLLA-341, PetBoardEmpty).
            PetBoardEmpty(text: board.loading && board.checkedAt == nil ? "이벤트를 확인하는 중" : "이벤트가 없어요", message: board.listMessage)
                .petPageCentered()
        } else {
            groups(now: now)
        }
    }

    private func groups(now: Date) -> some View {
        let groups: [(PetServerEvent.Status, [PetServerEvent])] = [PetServerEvent.Status.live, .upcoming, .ended].map { status in
            (status, board.events.filter { $0.status(at: now) == status }.sorted { $0.startsAt < $1.startsAt })
        }
        return VStack(alignment: .leading, spacing: 44) {
            ForEach(groups.filter { !$0.1.isEmpty }, id: \.0) { status, events in
                VStack(alignment: .leading, spacing: 14) {
                    heading(status, count: events.count)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 16) {
                        ForEach(events) { event in
                            PetEventCard(event: event, status: status, countdown: event.countdown(at: now), calm: store.reducedMotion,
                                         reward: (event.reward != nil && status == .live && !board.claimed(event, store: store)) || board.canAttend(event, now: now)) {
                                PetAnalytics.shared.log("event_opened", ["event": event.id, "status": status.rawValue])
                                board.clearMessage()
                                selected = event.id
                            }
                        }
                    }
                }
            }
            if let message = board.listMessage {
                Text(message).petFont(12, .semibold).foregroundStyle(HabitatStyle.secondary)
            }
        }
    }

    private func heading(_ status: PetServerEvent.Status, count: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(status.title).petFont(17, .semibold)
            Text(verbatim: "\(count)").petFont(14, .medium).monospacedDigit().foregroundStyle(HabitatStyle.secondary)
            Rectangle().fill(LinearGradient(colors: [.white.opacity(0.14), .clear], startPoint: .leading, endPoint: .trailing)).frame(height: 1)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

// 이벤트 칸 하나. 도감 칸과 같은 크기와 모양이고, 누르면 자세한 화면으로 들어간다. 끝난 이벤트는 그림이 흐려진다.
// 진행 중이고 아직 받지 않은 보상이 있으면 왼쪽 위에 "보상" 표시를 둔다.
private struct PetEventCard: View {
    let event: PetServerEvent
    let status: PetServerEvent.Status
    let countdown: String
    let calm: Bool
    let reward: Bool
    let open: () -> Void
    @State private var hovering = false

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 18, style: .continuous) }

    var body: some View {
        Button(action: open) {
            VStack(spacing: 0) {
                PetEventArt(event: event, compact: true, moving: false)
                    .frame(height: 200)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 18, topTrailingRadius: 18, style: .continuous))
                    .saturation(status == .ended ? 0 : 1)
                    .opacity(status == .ended ? 0.55 : 1)
                    .overlay(alignment: .topTrailing) { PetEventStatusBadge(status: status).padding(10) }
                    .overlay(alignment: .topLeading) {
                        if reward {
                            Label("보상", systemImage: "gift.fill").petFont(12, .bold)
                                .foregroundStyle(HabitatStyle.paper)
                                .padding(.horizontal, 11).frame(height: 26)
                                .background(HabitatStyle.ink, in: Capsule())
                                .padding(10)
                        }
                    }
                VStack(spacing: 6) {
                    Text(verbatim: event.titleText).petFont(15, .semibold).lineLimit(1)
                    Text(verbatim: event.period).petFont(12.5).monospacedDigit().foregroundStyle(HabitatStyle.secondary).lineLimit(1)
                    Text(verbatim: countdown).petFont(12.5, .medium).monospacedDigit()
                        .foregroundStyle(status == .ended ? HabitatStyle.muted : status.fill).lineLimit(1)
                }
                .frame(height: 70, alignment: .top)
                .padding(.top, 14).padding(.bottom, 10).padding(.horizontal, 12)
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
        .help(Text(verbatim: event.titleText))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: event.titleText))
        .accessibilityValue(Text(status.title) + Text(verbatim: ", \(event.period), \(countdown)") + (reward ? Text(verbatim: ", ") + Text("받을 보상 있음") : Text(verbatim: "")))
        .accessibilityHint("자세히 보기")
        .accessibilityAddTraits(.isButton)
        .accessibilityInputLabels([Text(verbatim: event.titleText)])
    }
}

// 이벤트의 자세한 화면. 그림을 창의 왼쪽 끝부터 오른쪽 끝까지, 위로는 제목 막대 밑까지 펼치고(사용자 요청, 2026-12-17)
// 그 위 왼쪽에 "이벤트" 표시, 제목, 상태와 기간을 둔다. 아래로 소개 글과 보상이 이어진다. 왼쪽 위 X나 Esc로 목록으로 돌아간다.
private struct PetEventDetail: View {
    @EnvironmentObject private var store: PetStore
    @ObservedObject private var board = PetEventBoard.shared
    let event: PetServerEvent
    let now: Date
    let moving: Bool
    let close: () -> Void
    let openItems: () -> Void

    // 글과 보상이 놓이는 폭. 그림 속 나무와 선물 상자도 이 폭 안의 오른쪽에 선다(PetEventArt.column).
    static let column: CGFloat = 760
    static let heroHeight: CGFloat = 470

    var body: some View {
        let status = event.status(at: now)
        ZStack(alignment: .topLeading) {
            ScrollView {
                VStack(spacing: 0) {
                    hero(status)
                    VStack(alignment: .leading, spacing: 36) {
                        if let description = event.descriptionText {
                            Text(verbatim: description).petFont(16).lineSpacing(7).foregroundStyle(HabitatStyle.ink.opacity(0.88))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if let attendance = event.attendance {
                            PetEventAttendancePanel(event: event, attendance: attendance, status: status, now: now, busy: board.attending == event.id,
                                                    message: board.claimMessage?.event == event.id ? board.claimMessage?.text : nil,
                                                    attend: { Task { await board.attend(event, store: store) } }, openItems: openItems)
                        } else if let reward = event.reward {
                            PetEventRewardRow(reward: reward, status: status, claimed: board.claimed(event, store: store), busy: board.claiming == event.id,
                                              message: board.claimMessage?.event == event.id ? board.claimMessage?.text : nil,
                                              claim: { Task { await board.claim(event, store: store) } }, openItems: openItems)
                        }
                    }
                    .frame(maxWidth: Self.column, alignment: .leading)
                    .padding(.horizontal, 40).padding(.top, 40).padding(.bottom, 64)
                }
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.never)
            // 그림을 제목 막대(신호등 단추) 밑까지 올린다. 닫기 단추는 이 밖에 두어 제목 막대 아래 제자리에 선다.
            .ignoresSafeArea(edges: .top)
            closeButton.padding(.leading, 40).padding(.top, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(HabitatStyle.ink)
    }

    private func hero(_ status: PetServerEvent.Status) -> some View {
        PetEventArt(event: event, compact: false, moving: moving)
            .frame(height: Self.heroHeight)
            .saturation(status == .ended ? 0 : 1)
            // 위쪽을 조금 어둡게 해 신호등 단추와 닫기 단추가 그림 위에서도 잘 보이게 한다.
            .overlay(alignment: .top) {
                LinearGradient(colors: [.black.opacity(0.4), .clear], startPoint: .top, endPoint: .bottom).frame(height: 130)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
            .overlay(alignment: .bottomLeading) {
                heading(status)
                    .frame(maxWidth: Self.column, alignment: .leading)
                    .padding(.horizontal, 40).padding(.bottom, 104)
                    .frame(maxWidth: .infinity)
            }
    }

    // 그림 위의 글. 금빛 "이벤트" 글자, 큰 제목, 상태와 기간 순서다. 글자와 제목 사이, 제목과 기간 사이를 넉넉히 둔다(사용자 요청, 2026-12-17).
    // "이벤트"는 글자로만 둔다. 캡슐 테두리를 두른 태그 모양은 사용자가 별로라고 했다(2026-12-17).
    private func heading(_ status: PetServerEvent.Status) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("이벤트").petFont(14, .semibold).foregroundStyle(HabitatStyle.gold)
                .accessibilityHidden(true)
            Text(verbatim: event.titleText).petFont(40, .bold).lineSpacing(6)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                .shadow(color: .black.opacity(0.25), radius: 12, y: 2)
                .padding(.top, 14)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 12) {
                PetEventStatusBadge(status: status, large: true)
                Text(verbatim: event.period).petFont(15, .semibold).monospacedDigit()
                Text(verbatim: event.countdown(at: now)).petFont(14, .medium).monospacedDigit().foregroundStyle(HabitatStyle.ink.opacity(0.75))
            }
            .padding(.top, 20)
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: 420, alignment: .leading)
    }

    private var closeButton: some View {
        Button(action: close) {
            Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).foregroundStyle(HabitatStyle.ink)
                .frame(width: 40, height: 40).contentShape(Circle())
        }
        .buttonStyle(.plain).petPointer().petGlass(in: Circle())
        .keyboardShortcut(.cancelAction).help("닫기").accessibilityLabel("닫기")
    }
}

extension PetServerEvent.Reward {
    var outfit: PetOutfit? { PetOutfits.find(item) }
    var consumable: PetConsumable? { PetOutfits.consumable(item) ?? definition.flatMap { $0.id == item && $0.supported ? $0 : nil } }

    var title: String {
        if let name, !name.isEmpty { return PetContent.localized(name) }
        if let outfit { return PetContent.localized(outfit.name) }
        if let consumable { return PetContent.localized(consumable.name) }
        return String(localized: "새 아이템")
    }
}

// 보상 아이템의 작은 그림. 출석 보상 줄에 쓴다.
private struct PetEventRewardArt: View {
    let reward: PetServerEvent.Reward
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.2, style: .continuous).fill(.white.opacity(0.06))
            if let outfit = reward.outfit { PetItemArtwork(outfit: outfit).frame(width: size * 0.72, height: size * 0.72) }
            if let consumable = reward.consumable { PetItemArtwork(consumable: consumable).frame(width: size * 0.72, height: size * 0.72) }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// 출석 이벤트(EOLLA-344). 오늘 출석 버튼, 지금까지 센 날(도장), 매일 보상, 목표 보상을 둔다.
// 출석 버튼은 진행 중이고 오늘 출석 전일 때만 누를 수 있다. 출석하면 "오늘 출석했어요"와 "아이템 보기"로 바뀐다.
// 연속 출석이면 하루 빠진 뒤 진행이 0으로 보인다. 받은 아이템은 그대로라 잃는 것은 없다.
// 세는 법이나 보상 중 하나라도 이 버전이 모르면 흐리게 하고 "앱 업데이트 필요"를 둔다(PetEventBoard.supports).
private struct PetEventAttendancePanel: View {
    let event: PetServerEvent
    let attendance: PetServerEvent.Attendance
    let status: PetServerEvent.Status
    let now: Date
    let busy: Bool
    let message: String?
    let attend: () -> Void
    let openItems: () -> Void

    private var progress: PetServerEvent.Progress { event.progress(at: now) }
    private var attendedToday: Bool { event.attendedToday(at: now) }
    private var needsUpdate: Bool { !PetEventBoard.supports(attendance) }
    private var countWord: String { attendance.streak ? String(localized: "연속") : String(localized: "누적") }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("출석").petFont(18, .semibold).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 20) {
                summary
                if attendance.longest > 0 { stamps }
                if let daily = attendance.daily {
                    rewardLine(daily, label: String(localized: "매일 보상"), state: dailyState)
                }
                ForEach(attendance.goals, id: \.days) { goal in
                    rewardLine(goal.reward, label: String(localized: "\(countWord) \(goal.days)일"), state: goalState(goal))
                }
                if attendance.repeats {
                    Label("가장 긴 목표를 받으면 처음부터 다시 세요", systemImage: "arrow.clockwise")
                        .labelStyle(PetItemInfoStyle())
                }
            }
            .blur(radius: needsUpdate ? 5 : 0)
            .accessibilityHidden(needsUpdate)
            .padding(20)
            .background {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: [.white.opacity(0.075), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(status == .live && !attendedToday && !needsUpdate ? HabitatStyle.gold.opacity(0.5) : .white.opacity(0.08), lineWidth: 1)
            }
            .overlay {
                if needsUpdate {
                    Button { AppUpdate.shared.openStore(from: "event") } label: {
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
            if let message {
                Text(verbatim: message).petFont(12.5, .semibold).foregroundStyle(HabitatStyle.secondary)
            }
        }
    }

    // 위쪽 줄: 지금까지 센 날과 출석 버튼.
    private var summary: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(headline).petFont(22, .bold).monospacedDigit()
                Text(subline).petFont(13).monospacedDigit().foregroundStyle(HabitatStyle.secondary)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            action.fixedSize()
        }
    }

    private var total: Int { event.attended?.total ?? 0 }

    private var headline: String {
        if status == .upcoming { return String(localized: "곧 출석이 시작돼요") }
        if total == 0 { return String(localized: "첫 출석을 기다려요") }
        if attendance.streak {
            return progress.streak > 0 ? String(localized: "\(progress.streak)일 연속 출석") : String(localized: "오늘부터 다시 연속 출석")
        }
        return String(localized: "\(total)일 출석")
    }

    // 지금까지 출석한 날과 다음 목표까지 남은 날. 남은 날은 오늘 출석도 하루로 센다.
    private var subline: String {
        var parts: [String] = []
        if total > 0 { parts.append(String(localized: "지금까지 \(total)일 출석")) }
        if let next = attendance.goals.first(where: { !progress.granted.contains($0.days) }) {
            parts.append(String(localized: "다음 목표까지 \(max(0, next.days - progress.days))일"))
        } else if !attendance.goals.isEmpty {
            parts.append(String(localized: "목표 보상을 모두 받았어요"))
        } else if total == 0 {
            parts.append(String(localized: "출석한 날마다 보상을 받아요"))
        }
        return parts.joined(separator: ", ")
    }

    // 가장 긴 목표까지의 도장. 14일까지는 칸으로, 더 길면 막대로 그린다.
    @ViewBuilder private var stamps: some View {
        let longest = attendance.longest
        let filled = min(progress.days, longest)
        Group {
            if longest <= 14 {
                HStack(spacing: 8) {
                    ForEach(1...longest, id: \.self) { day in
                        let goal = attendance.goals.contains { $0.days == day }
                        ZStack {
                            Circle().fill(day <= filled ? HabitatStyle.gold : .white.opacity(0.07))
                            Circle().strokeBorder(goal ? HabitatStyle.gold.opacity(0.9) : .white.opacity(0.12), lineWidth: goal ? 2 : 1)
                            if day <= filled {
                                Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.black.opacity(0.8))
                            } else if goal {
                                Image(systemName: "gift.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(HabitatStyle.gold)
                            } else {
                                Text(verbatim: "\(day)").petFont(11, .semibold).monospacedDigit().foregroundStyle(HabitatStyle.muted)
                            }
                        }
                        .frame(width: 30, height: 30)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.08))
                            Capsule().fill(HabitatStyle.gold).frame(width: proxy.size.width * CGFloat(filled) / CGFloat(longest))
                        }
                    }
                    .frame(height: 10)
                    Text(verbatim: "\(filled) / \(longest)").petFont(12, .semibold).monospacedDigit().foregroundStyle(HabitatStyle.secondary)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("목표 진행"))
        .accessibilityValue(Text("\(longest)일 중 \(filled)일"))
    }

    private enum LineState { case today, done, left(Int), waiting }

    private var dailyState: LineState {
        attendedToday ? .done : (status == .live ? .today : .waiting)
    }

    private func goalState(_ goal: PetServerEvent.Attendance.Goal) -> LineState {
        if progress.granted.contains(goal.days) { return .done }
        let left = goal.days - progress.days
        return left <= 1 && status == .live && !attendedToday ? .today : .left(max(1, left))
    }

    private func rewardLine(_ reward: PetServerEvent.Reward, label: String, state: LineState) -> some View {
        HStack(spacing: 14) {
            PetEventRewardArt(reward: reward, size: 56)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: label).petFont(12, .semibold).foregroundStyle(HabitatStyle.gold)
                HStack(alignment: .center, spacing: 8) {
                    Text(verbatim: reward.title).petFont(15, .semibold)
                    if let count = reward.count, count > 1 {
                        Text("\(count)개").petFont(12, .bold).monospacedDigit().foregroundStyle(HabitatStyle.gold)
                            .padding(.horizontal, 8).frame(height: 20)
                            .background(HabitatStyle.gold.opacity(0.14), in: Capsule())
                    }
                }
                Label { Text(PetOutfit.durationText(days: reward.days)) } icon: { Image(systemName: "clock") }
                    .labelStyle(PetItemInfoStyle())
            }
            Spacer(minLength: 0)
            Group {
                switch state {
                case .done: Label("받았어요", systemImage: "checkmark").foregroundStyle(HabitatStyle.green)
                case .today: Text("오늘 받을 수 있어요").foregroundStyle(HabitatStyle.gold)
                case .left(let days): Text("\(days)일 남음").monospacedDigit().foregroundStyle(HabitatStyle.secondary)
                case .waiting: Text(verbatim: "")
                }
            }
            .petFont(12.5, .semibold)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var action: some View {
        if needsUpdate {
            EmptyView()
        } else if attendedToday {
            HStack(spacing: 10) {
                Label("오늘 출석했어요", systemImage: "checkmark.circle.fill").petFont(13, .semibold).foregroundStyle(HabitatStyle.green)
                Button(action: openItems) {
                    Text("아이템 보기").petFont(13, .semibold).padding(.horizontal, 18).frame(height: 36).contentShape(Capsule())
                }
                .buttonStyle(.plain).petPointer().petGlass(in: Capsule())
                .accessibilityInputLabels([Text("아이템 보기"), Text("아이템")])
            }
        } else {
            switch status {
            case .live:
                PetPrimaryButton(title: busy ? "출석하는 중" : "오늘 출석하기", symbol: busy ? "" : "checkmark", height: 40, padding: 22, action: attend)
                    .disabled(busy)
                    .accessibilityInputLabels([Text("오늘 출석하기"), Text("출석하기"), Text("출석")])
            case .upcoming:
                Label("아직 출석할 수 없음", systemImage: "lock").petFont(13, .medium).foregroundStyle(HabitatStyle.secondary)
            case .ended:
                Text("기간이 끝났어요").petFont(13, .medium).foregroundStyle(HabitatStyle.muted)
            }
        }
    }
}

// 보상 한 줄. 선물함의 줄(PetGiftRow)과 같은 모양이고, 오른쪽 버튼이 상태에 따라 바뀐다.
// 진행 중이고 받지 않았으면 "보상 받기", 받았으면 "아이템 보기"만 둔다("받았어요" 표시는 뺐다, 사용자 요청 2026-12-19). 시작 전이면 "아직 수령할 수 없음", 끝났으면 "기간이 끝났어요"다.
// 이 버전이 모르는 아이템이면 흐리게 하고 "앱 업데이트 필요"를 둔다.
private struct PetEventRewardRow: View {
    let reward: PetServerEvent.Reward
    let status: PetServerEvent.Status
    let claimed: Bool
    let busy: Bool
    let message: String?
    let claim: () -> Void
    let openItems: () -> Void

    private var outfit: PetOutfit? { PetOutfits.find(reward.item) }
    private var consumable: PetConsumable? { PetOutfits.consumable(reward.item) ?? reward.definition.flatMap { $0.id == reward.item && $0.supported ? $0 : nil } }
    private var needsUpdate: Bool { !claimed && !PetEventBoard.supports(reward) }

    private var title: String {
        if let name = reward.name, !name.isEmpty { return PetContent.localized(name) }
        if let outfit { return PetContent.localized(outfit.name) }
        if let consumable { return PetContent.localized(consumable.name) }
        return String(localized: "새 아이템")
    }

    // 받을 수 있는 보상이면 테두리를 금빛으로 둔다.
    private var claimable: Bool { status == .live && !claimed && !needsUpdate }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("보상").petFont(18, .semibold).accessibilityAddTraits(.isHeader)
            HStack(spacing: 18) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.06))
                    if let outfit { PetItemArtwork(outfit: outfit).frame(width: 60, height: 60) }
                    if let consumable { PetItemArtwork(consumable: consumable).frame(width: 60, height: 60) }
                }
                .frame(width: 84, height: 84)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    // 개수 캡슐은 글자 기준선이 아닌 가운데로 맞춘다. 기준선으로 맞추면 캡슐이 아래로 처져 보인다(사용자 의견, 2026-12-17).
                    HStack(alignment: .center, spacing: 8) {
                        Text(verbatim: title).petFont(17, .semibold)
                        if let count = reward.count, count > 1 {
                            Text("\(count)개").petFont(12, .bold).monospacedDigit().foregroundStyle(HabitatStyle.gold)
                                .padding(.horizontal, 8).frame(height: 20)
                                .background(HabitatStyle.gold.opacity(0.14), in: Capsule())
                        }
                    }
                    if let description = reward.description ?? outfit?.description ?? consumable?.description {
                        Text(verbatim: PetContent.localized(description)).petFont(13.5).foregroundStyle(HabitatStyle.secondary)
                            .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    }
                    Label { Text(PetOutfit.durationText(days: reward.days)) } icon: { Image(systemName: "clock") }
                        .labelStyle(PetItemInfoStyle())
                        .padding(.top, 2)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                if !needsUpdate { action.fixedSize() }
            }
            .blur(radius: needsUpdate ? 5 : 0)
            .accessibilityHidden(needsUpdate)
            .padding(18)
            .background {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: [.white.opacity(0.075), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(claimable ? HabitatStyle.gold.opacity(0.5) : .white.opacity(0.08), lineWidth: 1)
            }
            .overlay {
                if needsUpdate {
                    Button { AppUpdate.shared.openStore(from: "event") } label: {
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
            if let message {
                Text(verbatim: message).petFont(12.5, .semibold).foregroundStyle(HabitatStyle.secondary)
            }
        }
    }

    @ViewBuilder private var action: some View {
        if claimed {
            Button(action: openItems) {
                Text("아이템 보기").petFont(13, .semibold).padding(.horizontal, 18).frame(height: 36).contentShape(Capsule())
            }
            .buttonStyle(.plain).petPointer().petGlass(in: Capsule())
            .accessibilityValue(Text("받았어요"))
            .accessibilityInputLabels([Text("아이템 보기"), Text("아이템")])
        } else {
            switch status {
            case .live:
                PetPrimaryButton(title: busy ? "받는 중" : "보상 받기", height: 36, padding: 22, action: claim)
                    .disabled(busy)
                    .accessibilityInputLabels([Text("보상 받기"), Text("받기")])
            case .upcoming:
                Label("아직 수령할 수 없음", systemImage: "lock").petFont(13, .medium).foregroundStyle(HabitatStyle.secondary)
            case .ended:
                Text("기간이 끝났어요").petFont(13, .medium).foregroundStyle(HabitatStyle.muted)
            }
        }
    }
}

// 이벤트마다의 그림. compact는 목록 칸의 작은 그림이다. 큰 그림은 바탕(색, 눈, 언덕)을 창 폭 끝까지 펼치고
// 나무와 선물 상자는 글 폭(PetEventDetail.column) 안의 오른쪽에 세운다. 제목은 그림 위에 PetEventDetail이 얹는다.
private struct PetEventArt: View {
    let event: PetServerEvent
    let compact: Bool
    let moving: Bool

    // 큰 그림에서 나무와 선물 상자가 서는 폭. 글 폭에 양옆 여백을 더한 것이다.
    static let column: CGFloat = PetEventDetail.column + 80

    var body: some View {
        // 관리자가 올린 사진이 있으면 사진을 채워 그리고(EOLLA-340), 받는 동안과 받지 못하면 테마 그림을 그린다.
        // 큰 그림은 위에 제목을 얹으므로 아래쪽을 어둡게 한다. 작은 카드는 제목이 그림 밖에 있다.
        if let image = event.image {
            PetEventPhoto(path: image, shade: !compact) { theme }
        } else {
            theme
        }
    }

    @ViewBuilder private var theme: some View {
        switch event.art {
        case .winter: ChristmasScene(compact: compact, moving: moving)
        case .plain: PlainEventScene(compact: compact)
        }
    }
}

private enum Christmas {
    static let night = [Color(red: 0.58, green: 0.07, blue: 0.10), Color(red: 0.30, green: 0.03, blue: 0.06)]
    static let warm = Color(red: 0.95, green: 0.30, blue: 0.25)
    static let snow = Color(red: 0.95, green: 0.96, blue: 0.97)
}

// 붉은 밤, 내리는 눈, 눈 언덕 위의 트리. 큰 그림은 창 폭 끝까지 펼치고 트리는 글 폭 안의 오른쪽에 둔다.
private struct ChristmasScene: View {
    let compact: Bool
    let moving: Bool

    var body: some View {
        ZStack(alignment: .bottom) {
            if compact {
                RadialGradient(colors: [Christmas.warm.opacity(0.35), .clear], center: UnitPoint(x: 0.5, y: 0.55), startRadius: 10, endRadius: 140)
            }
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !moving)) { timeline in
                ChristmasSnowfall(time: moving ? timeline.date.timeIntervalSinceReferenceDate : 0, count: compact ? 30 : 120)
            }
            ChristmasGround()
            if compact {
                tree.frame(height: 160).padding(.bottom, 6)
            } else {
                HStack(alignment: .bottom, spacing: 0) {
                    Spacer(minLength: 0)
                    tree.frame(height: 360).padding(.bottom, 14)
                        // 트리 뒤를 조금 밝혀 붉은 배경에서 트리가 떠 보이게 한다.
                        .background {
                            RadialGradient(colors: [Christmas.warm.opacity(0.38), .clear], center: .center, startRadius: 10, endRadius: 280)
                                .frame(width: 600, height: 600)
                        }
                }
                .frame(maxWidth: PetEventArt.column)
                .padding(.trailing, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: Christmas.night, startPoint: .top, endPoint: .bottom))
        .clipped()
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

    fileprivate static func random(_ value: Double) -> Double {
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

// 기본 그림(plain). 앱 바탕색 위에 금빛 빛과 선물 상자 기호, 흩어진 작은 점이다. 계절과 상관없는 이벤트와 이 버전이 모르는 테마에 쓴다.
private struct PlainEventScene: View {
    let compact: Bool

    var body: some View {
        ZStack {
            if compact {
                RadialGradient(colors: [HabitatStyle.gold.opacity(0.32), .clear], center: .center, startRadius: 8, endRadius: 130)
            }
            Canvas { context, size in
                for index in 0..<(compact ? 18 : 70) {
                    let seed = Double(index)
                    let radius = 1.2 + 2 * ChristmasSnowfall.random(seed + 0.7)
                    let point = CGPoint(x: ChristmasSnowfall.random(seed + 0.2) * size.width, y: ChristmasSnowfall.random(seed + 0.9) * size.height)
                    let color = index % 3 == 0 ? HabitatStyle.green : HabitatStyle.gold
                    context.fill(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)),
                                 with: .color(color.opacity(0.25 + 0.35 * ChristmasSnowfall.random(seed + 0.4))))
                }
            }
            if compact {
                gift(size: 84)
            } else {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    gift(size: 160).padding(.trailing, 60).padding(.top, 40)
                        .background {
                            RadialGradient(colors: [HabitatStyle.gold.opacity(0.3), .clear], center: .center, startRadius: 8, endRadius: 260)
                                .frame(width: 560, height: 560).padding(.trailing, 60)
                        }
                }
                .frame(maxWidth: PetEventArt.column)
                .padding(.trailing, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: [Color(red: 0.16, green: 0.17, blue: 0.16), HabitatStyle.paper], startPoint: .top, endPoint: .bottom))
        .clipped()
        .accessibilityHidden(true)
    }

    private func gift(size: CGFloat) -> some View {
        Image(systemName: "gift.fill").font(.system(size: size, weight: .regular))
            .foregroundStyle(LinearGradient(colors: [HabitatStyle.gold, Color(red: 0.80, green: 0.55, blue: 0.24)], startPoint: .top, endPoint: .bottom))
            .shadow(color: HabitatStyle.gold.opacity(0.35), radius: size * 0.2)
    }
}

private extension PetServerEvent {
    static let preview = PetServerEvent(id: "winter-2026", title: ["ko": "겨울 이벤트", "en": "Winter Event"],
                                        description: ["ko": "기간 안에 들르면 슈퍼푸드를 받을 수 있어요."],
                                        startsAt: Date().addingTimeInterval(-86400), endsAt: Date().addingTimeInterval(86400 * 8),
                                        theme: "winter", reward: .init(item: "superfood", kind: "consumable", count: 2, days: 7))

    // 출석 이벤트(EOLLA-344). 어제까지 연속 2일 출석해 오늘 출석하면 3일 목표를 받는다.
    static let attendancePreview = PetServerEvent(
        id: "daily-check", title: ["ko": "매일 출석"], description: ["ko": "매일 들러 출석하면 슈퍼푸드를 받아요."],
        startsAt: Date().addingTimeInterval(-86400 * 3), endsAt: Date().addingTimeInterval(86400 * 20), theme: "plain",
        attendance: .init(count: "streak", repeat: true, daily: .init(item: "superfood", kind: "consumable", count: 1, days: 7),
                          goals: [.init(days: 3, reward: .init(item: "superfood", kind: "consumable", count: 3)),
                                  .init(days: 7, reward: .init(item: "rare-chest", kind: "consumable", count: 1, minVersion: "1.2.0"))]),
        attended: .init(lastDate: PetServerEvent.day(Date().addingTimeInterval(-86400)), streak: 2, total: 4, progress: 2, cycle: 1, granted: []))
}

#Preview("이벤트 자세히") {
    PetEventDetail(event: .preview, now: .now, moving: true, close: {}) {}
        .environmentObject(PetStore(startTimer: false))
        .frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() }
}
#Preview("출석 이벤트") {
    PetEventDetail(event: .attendancePreview, now: .now, moving: false, close: {}) {}
        .environmentObject(PetStore(startTimer: false))
        .frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() }
}
#Preview("기본 그림") { PlainEventScene(compact: false).frame(width: 1000, height: 470) }
#Preview("이벤트") { PetEventsView().environmentObject(PetStore(startTimer: false)).frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() } }
