import Combine
import SwiftUI

// 공지사항(EOLLA-339, docs/feature-notices.md). 관리자가 관리자 페이지(eolla-admin)에서 마크다운으로 쓰면 서버가 내려 주고,
// 공지사항 화면(PetNoticesView)이 보여 준다. 본문은 PetMarkdownView가 그린다.
// 서버는 eolla-server의 /v1/notices다. 원본 계약은 그 저장소의 docs/api.md "공지사항"이고 아래는 요약이다.
//
// 계약:
// 1. GET /v1/notices?platform=macos&version=1.3.0
//    200 {"notices": [{"id", "title"(언어별), "body"(언어별 마크다운), "publishedAt", "endsAt"(선택), "pinned", "updatedAt"}]}
//    게시 중인 공지만 고정 먼저, 그다음 게시가 늦은 순서로 30개까지 온다.
// 2. 공지 한 줄의 모양이 이 버전과 달라도 그 줄만 빼고 나머지 공지는 보인다.
//
// 서버가 멈추거나 느려도 앱은 그대로 쓸 수 있어야 한다(사용자 결정, 2026-12-17). 켤 때 기다리지 않고, 받은 목록은 이 Mac에 기억해
// 인터넷이 없거나 서버가 답하지 않아도 지난 목록을 보인다. 실패하면 목록 아래에 한 줄 안내만 둔다.
nonisolated struct PetNotice: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let title: [String: String]
    let body: [String: String]
    let publishedAt: Date
    var endsAt: Date? = nil
    var pinned = false
    var updatedAt: Date? = nil

    var titleText: String { PetContent.localized(title) }
    // 고른 언어의 본문이 없으면 한국어 본문을 보인다(제목과 같은 순서).
    var bodyText: String { PetContent.localized(body) }

    // 내리는 시각이 지났으면 기억한 목록에서도 감춘다.
    func shown(at now: Date) -> Bool { publishedAt <= now && (endsAt.map { now < $0 } ?? true) }

    var dateText: String { publishedAt.formatted(.dateTime.year().month().day()) }
}

extension PetGifts {
    struct NoticeList: Sendable {
        var notices: [PetNotice]
        var unreadable = 0
    }

    static func notices() async throws(PetGiftError) -> NoticeList {
        var components = URLComponents(url: base.appending(path: "v1/notices"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "platform", value: platform), URLQueryItem(name: "version", value: version)]
        struct Lossy: Decodable {
            let value: PetNotice?
            init(from decoder: Decoder) throws { value = try? PetNotice(from: decoder) }
        }
        struct Body: Decodable { let notices: [Lossy] }
        let data = try await send(URLRequest(url: components.url!, timeoutInterval: 20))
        guard let body = try? decoder.decode(Body.self, from: data) else { throw .failed }
        let list = body.notices.compactMap(\.value)
        return NoticeList(notices: list, unreadable: body.notices.count - list.count)
    }
}

// 공지 목록과 읽음 표시. 앱 전체에 하나다(첫 화면 링크의 점과 공지사항 화면이 같은 목록을 본다).
// 서버 요청을 아끼려고 저절로는 하루에 한 번만 묻는다(이벤트와 같은 규칙). 공지사항 화면을 열면 마지막 확인에서 10분이 지났을 때 다시 묻는다.
@MainActor
final class PetNoticeBoard: ObservableObject {
    static let shared = PetNoticeBoard()

    @Published private(set) var notices: [PetNotice] = []
    @Published private(set) var loading = false
    @Published private(set) var message: String?
    @Published private(set) var checkedAt: Date?
    // 읽은 공지 id. 이 Mac에만 둔다. 고쳐도 다시 새 공지로 띄우지 않는다.
    @Published private(set) var read: Set<String> = []

    private var timer: Timer?
    static let interval: TimeInterval = 24 * 3600
    static let openInterval: TimeInterval = 10 * 60
    // 이보다 오래된 공지는 읽지 않았어도 점을 찍지 않는다. 처음 설치한 사람에게 지난 공지가 모두 새것으로 뜨지 않게 한다.
    static let freshDays: TimeInterval = 30 * 86400
    private static let checkedKey = "notices.checkedAt"
    private static let cacheKey = "notices.list"
    private static let readKey = "notices.read"

    init() {
        let defaults = UserDefaults.standard
        checkedAt = defaults.object(forKey: Self.checkedKey) as? Date
        if let data = defaults.data(forKey: Self.cacheKey), let list = try? PetGifts.decoder.decode([PetNotice].self, from: data) { notices = list }
        read = Set(defaults.stringArray(forKey: Self.readKey) ?? [])
    }

    func start() {
        guard timer == nil else { return }
        Task { await checkIfDue(Self.interval) }
        let timer = Timer(timeInterval: 3600, repeats: true) { _ in
            Task { @MainActor in await PetNoticeBoard.shared.checkIfDue(PetNoticeBoard.interval) }
        }
        timer.tolerance = 600
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func opened() async { await checkIfDue(Self.openInterval) }

    private func checkIfDue(_ interval: TimeInterval) async {
        if let checkedAt, checkedAt <= Date(), Date().timeIntervalSince(checkedAt) < interval { return }
        await refresh()
    }

    func refresh() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do throws(PetGiftError) {
            let list = try await PetGifts.notices()
            notices = list.notices
            message = nil
            if list.unreadable > 0 { PetAnalytics.shared.log("notice_unreadable", ["count": list.unreadable]) }
            let now = Date()
            checkedAt = now
            UserDefaults.standard.set(now, forKey: Self.checkedKey)
            if let data = try? PetGifts.encoder.encode(notices) { UserDefaults.standard.set(data, forKey: Self.cacheKey) }
            // 목록에서 사라진 공지의 읽음 표시는 지워 기록이 쌓이지 않게 한다.
            let kept = read.intersection(notices.map(\.id))
            if kept != read { read = kept; save() }
        } catch {
            message = error == .offline ? String(localized: "인터넷에 연결되어 있지 않아요") : String(localized: "공지사항을 불러오지 못했어요")
        }
    }

    // 지금 보일 공지. 고정 먼저, 그다음 게시가 늦은 순서다(서버 순서와 같다).
    func visible(at now: Date = Date()) -> [PetNotice] {
        notices.filter { $0.shown(at: now) }.sorted { ($0.pinned ? 1 : 0, $0.publishedAt) > ($1.pinned ? 1 : 0, $1.publishedAt) }
    }

    func isNew(_ notice: PetNotice, now: Date = Date()) -> Bool {
        !read.contains(notice.id) && now.timeIntervalSince(notice.publishedAt) < Self.freshDays
    }

    func hasNew(now: Date = Date()) -> Bool { visible(at: now).contains { isNew($0, now: now) } }

    func markRead(_ notice: PetNotice) {
        guard !read.contains(notice.id) else { return }
        read.insert(notice.id)
        save()
    }

    private func save() { UserDefaults.standard.set(Array(read).sorted(), forKey: Self.readKey) }

    // 디버그 패널: 확인 기록, 기억한 목록, 읽음 표시를 지운다.
    func debugForget() {
        for key in [Self.checkedKey, Self.cacheKey, Self.readKey] { UserDefaults.standard.removeObject(forKey: key) }
        checkedAt = nil
        notices = []
        read = []
        message = nil
    }
}
