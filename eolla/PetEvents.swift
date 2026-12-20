import AppKit
import Combine
import SwiftUI

// 이벤트(EOLLA-338, docs/feature-events.md). 관리자가 관리자 페이지(eolla-admin)에서 이벤트를 만들면 서버가 내려 주고, 이벤트 화면(PetEventsView)이 보여 준다.
// 날짜와 문구를 앱에 박지 않으므로 이벤트를 열고 고치는 데 앱 업데이트가 필요 없다. 그림만 앱에 든 테마(PetEventTheme) 중에서 고른다.
// 서버는 eolla-server의 /v1/events다. 원본 계약은 그 저장소의 docs/api.md "이벤트"이고 아래는 요약이다.
//
// 계약:
// 1. GET /v1/events?user=<giftID>&platform=macos&version=1.3.0
//    200 {"events": [{"id", "title"(언어별), "description"(언어별, 선택), "startsAt", "endsAt"(ISO 8601, 초까지), "theme"("winter", "plain"),
//    "reward"(선택, {"item", "kind", "count", "days", "name", "description", "minVersion", "definition"}), "updatedAt", "grant"(이 번호가 받은 기록, 선택)}]}
//    숨기지 않았고, 끝난 지 30일이 안 됐고, 시작이 60일 안인 이벤트만 온다. user는 선택이다(선물 받는 번호가 아직 없으면 보내지 않는다).
// 2. POST /v1/events/<id>/claim {"user", "platform", "version"}  200 {"grant": {...}}
//    받은 기록은 선물과 같은 모양이고 id는 "event-<이벤트 id>", source는 "event"다. 같은 번호가 다시 받으면 처음 기록을 다시 준다.
//    404(없음, 숨김, 보상 없음, 시작 전), 410(끝남), 426(보상의 minVersion보다 옛 앱), 429.
// 3. 받은 기록은 선물 목록(GET /v1/gifts)의 grants에도 30일 동안 나와 PetGiftInbox가 되찾는다. 이벤트 목록의 grant로도 되찾는다.
// 4. 모르는 테마는 plain으로 그린다. 이벤트 한 줄의 모양이 이 버전과 달라도 그 줄만 빼고 나머지 이벤트는 보인다.
// 5. "image"(선택, EOLLA-340)는 관리자가 올린 사진 경로("media/events/<해시>.<확장자>")다. 있으면 테마 대신 사진을 그리고(PetEventPhoto),
//    받지 못하면 테마 그림을 그린다. 모양이 다른 경로는 버린다.
// 6. 출석 이벤트(EOLLA-344): "attendance"({"count": "streak" 또는 "total", "repeat", "daily"(보상, 선택), "goals": [{"days", "reward"}]})가 있으면
//    reward 대신 하루 한 번 출석하고 매일 보상과 목표 보상을 받는다. "attended"는 이 번호의 출석 기록
//    ({"lastDate": "YYYY-MM-DD", "streak", "total", "progress", "cycle", "granted": [받은 목표 날 수]})이다.
//    POST /v1/events/<id>/attend {"user", "platform", "version", "offset"(UTC에서 몇 분)}
//    200 {"attended": {...}, "grants": [받은 기록...], "again"}. 같은 날 다시 부르면 처음 준 기록을 다시 준다. 404, 410, 426, 429, 503.
//    받은 기록 id는 "event-<id>:<날짜>"(매일), "event-<id>:goal<날 수>:<바퀴>"(목표)다.
nonisolated struct PetServerEvent: Codable, Identifiable, Equatable, Sendable {
    enum Status: String { case live, upcoming, ended }

    // 보상 아이템. 선물 한 줄(PetGift)과 같은 필드다.
    struct Reward: Codable, Equatable, Sendable {
        let item: String
        var kind: String? = nil
        var count: Int? = nil
        var days: Int? = nil
        var name: [String: String]? = nil
        var description: [String: String]? = nil
        var minVersion: String? = nil
        var definition: PetConsumable? = nil
    }

    // 출석 이벤트의 설정(EOLLA-344). count가 이 버전이 모르는 값이면 출석을 막고 업데이트를 안내한다(PetEventBoard.supports).
    struct Attendance: Codable, Equatable, Sendable {
        struct Goal: Codable, Equatable, Sendable {
            let days: Int
            let reward: Reward
        }
        let count: String
        var `repeat`: Bool? = nil
        var daily: Reward? = nil
        var goals: [Goal] = []

        var streak: Bool { count == "streak" }
        var known: Bool { count == "streak" || count == "total" }
        var longest: Int { goals.map(\.days).max() ?? 0 }
        var repeats: Bool { (`repeat` ?? false) && !goals.isEmpty }
        var rewards: [Reward] { (daily.map { [$0] } ?? []) + goals.map(\.reward) }
    }

    // 이 번호의 출석 기록. 서버가 출석할 때마다 바꾼다.
    struct Attended: Codable, Equatable, Sendable {
        let lastDate: String
        let streak: Int
        let total: Int
        let progress: Int
        let cycle: Int
        let granted: [Int]
    }

    let id: String
    let title: [String: String]
    var description: [String: String]? = nil
    let startsAt: Date
    let endsAt: Date
    let theme: String
    var image: String? = nil
    var reward: Reward? = nil
    var attendance: Attendance? = nil
    var attended: Attended? = nil
    var updatedAt: Date? = nil
    // 서버가 이 번호가 받았다고 알려 준 때. 이 Mac에서 받은 기록이 있는지는 PetStore.hasGrant로 따로 본다.
    var claimedAt: Date? = nil

    var grantID: String { "event-\(id)" }
    var titleText: String { PetContent.localized(title) }
    var descriptionText: String? { description.map(PetContent.localized).flatMap { $0.isEmpty ? nil : $0 } }
    var art: PetEventTheme { PetEventTheme(rawValue: theme) ?? .plain }

    func status(at now: Date) -> Status {
        if now < startsAt { return .upcoming }
        return now < endsAt ? .live : .ended
    }

    // 출석에 쓰는 날짜("2026-12-19")와 시간대. 이 Mac의 시간대로 센다. 서버도 앱이 보낸 시간대(offset)로 같은 날짜를 센다.
    static func day(_ date: Date, in zone: TimeZone = .autoupdatingCurrent) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func offset(_ date: Date, in zone: TimeZone = .autoupdatingCurrent) -> Int { zone.secondsFromGMT(for: date) / 60 }

    // 오늘 출석했는지. 시간대를 옮겨 마지막 출석 날짜가 오늘보다 뒤여도 출석한 것으로 본다(서버도 받지 않는다).
    func attendedToday(at now: Date) -> Bool {
        guard let attended else { return false }
        return attended.lastDate >= Self.day(now)
    }

    // 지금 보이는 목표 진행. 연속이 끊겼으면 0, 바퀴를 다 채웠고 다시 세면 새 바퀴의 0이다. 서버의 다음 출석 계산(events.ts의 attend)과 맞춘다.
    struct Progress: Equatable {
        var days: Int
        var cycle: Int
        var granted: [Int]
        // 오늘 출석하면 이어지는 연속 날(연속이 끊겼으면 0).
        var streak: Int
    }

    func progress(at now: Date) -> Progress {
        guard let attendance, let attended else { return Progress(days: 0, cycle: 1, granted: [], streak: 0) }
        let today = Self.day(now)
        let yesterday = Self.day(Calendar.autoupdatingCurrent.date(byAdding: .day, value: -1, to: now) ?? now)
        let alive = attended.lastDate >= yesterday
        var result = Progress(days: attended.progress, cycle: attended.cycle, granted: attended.granted, streak: alive ? attended.streak : 0)
        // 오늘 이미 출석했으면 서버 기록 그대로다.
        if attended.lastDate >= today { return result }
        if attendance.streak && !alive { result.days = 0 }
        if attendance.repeats, attended.progress >= attendance.longest, attendance.goals.allSatisfy({ attended.granted.contains($0.days) }) {
            result = Progress(days: 0, cycle: attended.cycle + 1, granted: [], streak: result.streak)
        }
        return result
    }

    // 끝나는 때는 그 시각 전까지라 마지막 날은 1초 앞이다.
    private var lastMoment: Date { endsAt.addingTimeInterval(-1) }

    // "2026년 12월 1일 ~ 12월 25일". 끝나는 해가 같으면 해를 한 번만 쓴다. 이 Mac의 시간대로 적는다.
    var period: String {
        let calendar = Calendar.autoupdatingCurrent
        let sameYear = calendar.component(.year, from: startsAt) == calendar.component(.year, from: lastMoment)
        let from = startsAt.formatted(.dateTime.year().month().day())
        let to = sameYear ? lastMoment.formatted(.dateTime.month().day()) : lastMoment.formatted(.dateTime.year().month().day())
        return "\(from) ~ \(to)"
    }

    // 상태 옆의 짧은 한 줄: 며칠 뒤 시작, 며칠 남음, 종료됨.
    func countdown(at now: Date) -> String {
        let calendar = Calendar.autoupdatingCurrent
        let today = calendar.startOfDay(for: now)
        switch status(at: now) {
        case .upcoming:
            let days = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: startsAt)).day ?? 0
            return days <= 1 ? String(localized: "내일 시작") : String(localized: "\(days)일 뒤 시작")
        case .live:
            let days = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: lastMoment)).day ?? 0
            return days <= 0 ? String(localized: "오늘 종료") : String(localized: "\(days + 1)일 남음")
        case .ended:
            return String(localized: "종료됨")
        }
    }
}

// 이벤트 그림. 앱에 든 테마만 고를 수 있다. 새 테마는 여기와 PetEventArt에 그림을 더하고, 서버(src/events.ts의 eventThemes)와
// 관리자 페이지(src/types.ts의 eventThemes)에도 더한다. 모르는 테마는 plain으로 그린다.
nonisolated enum PetEventTheme: String, Sendable {
    case winter, plain
}

extension PetGifts {
    // 이벤트 목록. 한 줄씩 읽어 모양이 어긋난 이벤트만 뺀다. 받은 기록(grant)은 되찾기에 쓰도록 같이 돌려준다.
    struct EventList: Sendable {
        var events: [PetServerEvent]
        var grants: [GrantBody.Grant]
        var unreadable = 0
    }

    static func events(user: String?) async throws(PetGiftError) -> EventList {
        var components = URLComponents(url: base.appending(path: "v1/events"), resolvingAgainstBaseURL: false)!
        components.queryItems = (user.map { [URLQueryItem(name: "user", value: $0)] } ?? [])
            + [URLQueryItem(name: "platform", value: platform), URLQueryItem(name: "version", value: version)]
        struct Line: Decodable {
            let id: String
            let title: [String: String]
            let description: [String: String]?
            let startsAt: Date
            let endsAt: Date
            let theme: String?
            let image: String?
            let reward: PetServerEvent.Reward?
            // 출석 설정과 기록은 따로 읽는다. 모양이 어긋나도 이벤트는 보이고, 출석 설정을 못 읽으면 업데이트를 안내한다.
            let attendance: Lossy<PetServerEvent.Attendance>?
            let attended: Lossy<PetServerEvent.Attended>?
            let updatedAt: Date?
            let grant: GrantBody.Grant?
        }
        struct Body: Decodable { let events: [Lossy<Line>] }
        let data = try await send(URLRequest(url: components.url!, timeoutInterval: 20))
        guard let body = try? decoder.decode(Body.self, from: data) else { throw .failed }
        let lines = body.events.compactMap(\.value)
        return EventList(
            events: lines.map {
                PetServerEvent(id: $0.id, title: $0.title, description: $0.description, startsAt: $0.startsAt, endsAt: $0.endsAt,
                               theme: $0.theme ?? PetEventTheme.plain.rawValue, image: $0.image.flatMap { PetEventPhotos.valid($0) ? $0 : nil }, reward: $0.reward,
                               attendance: $0.attendance.map { $0.value ?? PetServerEvent.Attendance(count: "unreadable") },
                               attended: $0.attended?.value, updatedAt: $0.updatedAt, claimedAt: $0.grant?.receivedAt)
            },
            grants: lines.compactMap(\.grant),
            unreadable: body.events.count - lines.count)
    }

    // 하나를 읽지 못해도 나머지는 읽는다.
    struct Lossy<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) throws { value = try? T(from: decoder) }
    }

    // 출석 결과(EOLLA-344). grants는 이 버전이 읽은 받은 기록이고, unreadable은 읽지 못한 수다.
    struct Attendance: Sendable {
        var attended: PetServerEvent.Attended
        var grants: [GrantBody.Grant]
        var again: Bool
        var unreadable = 0
    }

    // 출석 이벤트에 오늘 출석한다. 하루는 이 Mac의 시간대로 센다.
    static func attendEvent(_ id: String, user: String, now: Date = Date()) async throws(PetGiftError) -> Attendance {
        struct Request: Encodable { let user: String; let platform: String; let version: String; let offset: Int }
        struct Body: Decodable { let attended: PetServerEvent.Attended; let grants: [Lossy<GrantBody.Grant>]?; let again: Bool? }
        var request = URLRequest(url: base.appending(path: "v1/events/\(id)/attend"), timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(Request(user: user, platform: platform, version: version, offset: PetServerEvent.offset(now)))
        let data = try await send(request)
        guard let body = try? decoder.decode(Body.self, from: data) else { throw .failed }
        let grants = (body.grants ?? []).compactMap(\.value)
        return Attendance(attended: body.attended, grants: grants, again: body.again ?? false, unreadable: (body.grants?.count ?? 0) - grants.count)
    }

    // 이벤트 보상을 받는다.
    static func claimEvent(_ id: String, user: String) async throws(PetGiftError) -> PetGrant {
        try await grant(base.appending(path: "v1/events/\(id)/claim"), ["user": user, "platform": platform, "version": version], source: "event")
    }
}

// 이벤트 목록과 보상 받기의 상태. 앱 전체에 하나다(관리 창 위쪽 버튼의 점과 이벤트 화면이 같은 목록을 본다).
// 서버 요청을 아끼려고 저절로는 하루에 한 번만 묻는다(선물과 같은 규칙). 이벤트 화면을 열면 마지막 확인에서 10분이 지났을 때 다시 묻는다.
// 받은 목록은 이 Mac에 기억해 두어 인터넷이 없어도 지난 목록을 보인다.
@MainActor
final class PetEventBoard: ObservableObject {
    static let shared = PetEventBoard()

    @Published private(set) var events: [PetServerEvent] = []
    @Published private(set) var loading = false
    @Published private(set) var claiming: String?
    // 출석 중인 이벤트 id(EOLLA-344).
    @Published private(set) var attending: String?
    // 목록을 받지 못했을 때의 안내(목록 아래).
    @Published private(set) var listMessage: String?
    // 보상을 받지 못했을 때의 안내. 어느 이벤트의 것인지 같이 둔다. 받은 뒤에는 비운다(사용자 요청, 2026-12-20).
    @Published private(set) var claimMessage: (event: String, text: String)?
    @Published private(set) var checkedAt: Date?

    private weak var store: PetStore?
    private var timer: Timer?
    static let interval: TimeInterval = 24 * 3600
    static let openInterval: TimeInterval = 10 * 60
    private static let checkedKey = "events.checkedAt"
    private static let cacheKey = "events.list"

    init() {
        checkedAt = UserDefaults.standard.object(forKey: Self.checkedKey) as? Date
        if let data = UserDefaults.standard.data(forKey: Self.cacheKey), let list = try? PetGifts.decoder.decode([PetServerEvent].self, from: data) {
            events = list
        }
    }

    func start(store: PetStore) {
        guard timer == nil else { return }
        self.store = store
        Task { await checkIfDue(Self.interval) }
        let timer = Timer(timeInterval: 3600, repeats: true) { _ in
            Task { @MainActor in await PetEventBoard.shared.checkIfDue(PetEventBoard.interval) }
        }
        timer.tolerance = 600
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    // 이벤트 화면을 열 때. 마지막 확인에서 10분이 지났으면 묻는다.
    func opened() async { await checkIfDue(Self.openInterval) }

    // 시계를 되돌려 마지막 확인이 미래가 되었으면 지난 것으로 본다.
    private func checkIfDue(_ interval: TimeInterval) async {
        if let checkedAt, checkedAt <= Date(), Date().timeIntervalSince(checkedAt) < interval { return }
        await refresh()
    }

    // 새로 고침. 선물 받는 번호가 없으면 번호 없이 묻는다(받은 기록이 있을 수 없다).
    func refresh() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do throws(PetGiftError) {
            let list = try await PetGifts.events(user: store?.habitat.giftID)
            events = list.events
            listMessage = nil
            if list.unreadable > 0 { PetAnalytics.shared.log("event_unreadable", ["count": list.unreadable]) }
            // 받기 응답을 받고 저장하기 전에 꺼졌으면 여기서도 되찾는다. 이미 가진 기록은 그대로 둔다(PetStore.receive).
            if let store {
                for grant in list.grants {
                    if !store.hasGrant(grant.id), let made = PetGifts.make(grant, source: grant.source ?? "event") { _ = store.receive(made) }
                }
                // 오늘 출석했는데 그날 받은 기록이 이 Mac에 없으면(저장 전에 꺼짐) 다시 출석해 같은 기록을 받는다. 서버는 새로 세지 않는다.
                let now = Date()
                for event in events where event.status(at: now) == .live && event.attendedToday(at: now) && event.attendance?.daily != nil
                    && !store.hasGrant("\(event.grantID):\(PetServerEvent.day(now))") {
                    await attend(event, store: store, quiet: true)
                }
            }
            let now = Date()
            checkedAt = now
            UserDefaults.standard.set(now, forKey: Self.checkedKey)
            if let data = try? PetGifts.encoder.encode(events) { UserDefaults.standard.set(data, forKey: Self.cacheKey) }
            PetEventPhotos.shared.keep(Set(events.compactMap(\.image)))
        } catch {
            listMessage = error == .offline ? String(localized: "인터넷에 연결되어 있지 않아요") : String(localized: "이벤트를 불러오지 못했어요")
        }
    }

    // 이 이벤트 보상을 받았는지. 서버가 받았다고 했거나 이 Mac(또는 iCloud로 이어진 다른 Mac)에 그 기록이 있다.
    // 출석 이벤트는 오늘 출석했는지다.
    func claimed(_ event: PetServerEvent, store: PetStore, now: Date = Date()) -> Bool {
        if event.attendance != nil { return event.attendedToday(at: now) }
        return event.claimedAt != nil || store.hasGrant(event.grantID)
    }

    // 이 버전이 출석 이벤트에 참여할 수 있는지. 세는 법과 모든 보상을 알아야 한다. 하나라도 모르면 출석하지 않고 업데이트를 안내한다.
    static func supports(_ attendance: PetServerEvent.Attendance) -> Bool {
        attendance.known && !attendance.rewards.isEmpty && attendance.rewards.allSatisfy(supports)
    }

    // 출석할 수 있는 이벤트인지(진행 중, 오늘 출석 전, 이 버전이 앎).
    func canAttend(_ event: PetServerEvent, now: Date = Date()) -> Bool {
        guard let attendance = event.attendance else { return false }
        return event.status(at: now) == .live && !event.attendedToday(at: now) && Self.supports(attendance)
    }

    // 이 버전이 보상을 받을 수 있는지. 모르는 아이템, 모르는 kind, 더 높은 minVersion이면 업데이트를 안내한다.
    static func supports(_ reward: PetServerEvent.Reward) -> Bool {
        let known = PetOutfits.find(reward.item) != nil || PetOutfits.consumable(reward.item) != nil
            || (reward.definition.map { $0.id == reward.item && $0.supported } ?? false)
        return known && (reward.minVersion.map { PetGifts.appVersion(atLeast: $0) } ?? true) && PetGifts.knowsKind(reward.kind)
    }

    // 진행 중이고 아직 받지 않은 보상이 있는지. 위쪽 이벤트 버튼에 점을 찍는다.
    func hasNewReward(store: PetStore, now: Date = Date()) -> Bool {
        events.contains { ($0.reward != nil && $0.status(at: now) == .live && !claimed($0, store: store)) || canAttend($0, now: now) }
    }

    // 오늘 출석한다(EOLLA-344). 받은 기록을 모두 저장해야 출석한 것으로 보인다. 저장에 실패하면 다시 누르면 서버가 같은 기록을 다시 준다.
    // quiet는 목록을 새로 받을 때의 되찾기다. 안내를 띄우지 않는다.
    func attend(_ event: PetServerEvent, store: PetStore, quiet: Bool = false) async {
        guard attending == nil, let user = store.ensureGiftID() else { return }
        attending = event.id
        defer { attending = nil }
        do throws(PetGiftError) {
            let result = try await PetGifts.attendEvent(event.id, user: user)
            if result.unreadable > 0 { PetAnalytics.shared.log("event_unreadable", ["count": result.unreadable]) }
            var received = 0
            for grant in result.grants {
                if store.hasGrant(grant.id) { received += 1; continue }
                guard var made = PetGifts.make(grant, source: "event") else {
                    if !quiet { claimMessage = (event.id, Self.text(.updateRequired)) }
                    return
                }
                let reward = event.attendance?.rewards.first { $0.item == made.item }
                made.name = made.name ?? reward?.name
                made.description = made.description ?? reward?.description
                guard store.receive(made) else {
                    if !quiet { claimMessage = (event.id, String(localized: "받은 아이템을 저장하지 못했어요. 다시 받기를 누르면 이어서 받아요.")) }
                    return
                }
                received += 1
            }
            if let index = events.firstIndex(where: { $0.id == event.id }) { events[index].attended = result.attended }
            if let data = try? PetGifts.encoder.encode(events) { UserDefaults.standard.set(data, forKey: Self.cacheKey) }
            if quiet { return }
            // 받은 뒤의 안내는 화면에 두지 않고 VoiceOver로만 알린다(사용자 요청, 2026-12-20). 화면의 한 줄 안내는 받지 못했을 때만 쓴다.
            let text = received > 0 ? String(localized: "출석했어요. 아이템 \(received)개를 받았어요") : String(localized: "출석했어요")
            claimMessage = nil
            if !result.again {
                PetAnalytics.shared.log("event_attended", ["event": event.id, "streak": result.attended.streak, "total": result.attended.total, "items": received])
            }
            AccessibilityNotification.Announcement(text).post()
        } catch {
            if !quiet { claimMessage = (event.id, Self.text(error)) }
            if error == .expired || error == .notFound { Task { await refresh() } }
        }
    }

    // 저장까지 끝나야 받은 것으로 본다. 저장에 실패하면 다시 받기로 이어 받는다(서버는 같은 기록을 다시 준다).
    func claim(_ event: PetServerEvent, store: PetStore) async {
        guard claiming == nil, let user = store.ensureGiftID() else { return }
        claiming = event.id
        defer { claiming = nil }
        do throws(PetGiftError) {
            var grant = try await PetGifts.claimEvent(event.id, user: user)
            grant.name = grant.name ?? event.reward?.name
            grant.description = grant.description ?? event.reward?.description
            guard store.receive(grant) else {
                claimMessage = (event.id, String(localized: "받은 아이템을 저장하지 못했어요. 다시 받기를 누르면 이어서 받아요."))
                return
            }
            if let index = events.firstIndex(where: { $0.id == event.id }) { events[index].claimedAt = grant.receivedAt }
            if let data = try? PetGifts.encoder.encode(events) { UserDefaults.standard.set(data, forKey: Self.cacheKey) }
            claimMessage = nil
            PetAnalytics.shared.log("event_claimed", ["event": event.id, "item": grant.item])
            AccessibilityNotification.Announcement(String(localized: "아이템을 받았어요")).post()
        } catch {
            claimMessage = (event.id, Self.text(error))
            // 끝났거나 사라진 이벤트면 목록을 새로 받는다.
            if error == .expired || error == .notFound { Task { await refresh() } }
        }
    }

    func clearMessage() { claimMessage = nil }

    // 디버그 패널: 확인 기록과 기억한 목록을 지운다.
    func debugForget() {
        for key in [Self.checkedKey, Self.cacheKey] { UserDefaults.standard.removeObject(forKey: key) }
        checkedAt = nil
        events = []
        listMessage = nil
        claimMessage = nil
    }

    private static func text(_ error: PetGiftError) -> String {
        switch error {
        case .notFound: String(localized: "이벤트를 찾지 못했어요")
        case .alreadyClaimed: String(localized: "이미 받은 보상이에요")
        case .expired: String(localized: "기간이 끝나 받을 수 없어요")
        case .updateRequired: String(localized: "앱을 업데이트하면 받을 수 있어요")
        case .busy: String(localized: "잠시 뒤에 다시 해 주세요")
        case .offline: String(localized: "인터넷에 연결되어 있지 않아요")
        case .failed: String(localized: "받지 못했어요. 잠시 뒤에 다시 해 주세요")
        }
    }
}
