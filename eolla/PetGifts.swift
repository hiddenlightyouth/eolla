import AppKit
import Combine
import SwiftUI

// 아이템 선물과 프로모션 코드(EOLLA-292, docs/pet-development.md).
// 관리자가 선물 받는 번호(SavedHabitat.giftID)로 아이템을 보내거나 코드를 나눠 주면, 아이템 화면에서 받는다.
// 서버는 받는 순간에만 묻는다. 받으면 서버가 받은 때와 끝나는 때를 정해 주고, 그 뒤로는 앱이 이 기기의 시계로 남은 시간을 센다.
// 서버는 eolla-server의 /v1/gifts, /v1/codes/redeem이다(2026-12-06, EOLLA-297). 원본 계약은 그 저장소의 docs/api.md "선물과 프로모션 코드"이고 아래는 요약이다.
// 관리자는 eolla-admin 페이지로 보낸다. 개발 빌드도 실제 서버를 쓴다(가짜 응답은 2026-12-06 지움, 사용자 결정). EOLLA_API_BASE로 다른 서버를 고를 수 있다.
// 서버가 보내는 시각은 초까지만 쓴다(.iso8601이 밀리초를 읽지 못함). 커스텀 정의는 서버가 이 앱이 읽는 모양으로 다시 만들어 보낸다.
//
// 계약:
// 1. GET  /v1/gifts?user=<giftID>&platform=macos&version=1.2.0
//    200 {"gifts": [{"id", "item", "kind"("outfit" 또는 "consumable", 선택), "count"(소모 아이템 개수, 선택, 기본 1), "sentAt"(ISO 8601),
//    "days"(정수 또는 null), "message"(선택), "name"(언어별 이름, 선택), "minVersion"(선택)}],
//    "grants": [최근 30일 안에 이 번호로 받은 기록, 받기 응답의 grant와 같은 모양](선택)}
//    앱은 grants 가운데 아직 없는 기록을 보관함에 넣는다. 받기 응답을 받은 뒤 저장 전에 앱이 꺼져도 다음 확인 때 되찾는다.
// 2. POST /v1/gifts/<id>/claim  {"user", "platform", "version"}
//    200 {"grant": {"id", "item", "kind"(선택), "count"(선택, 기본 1), "receivedAt", "expiresAt"(ISO 8601 또는 null), "message"(관리자 메시지, 선택)}}
//    같은 번호(user)가 이미 받은 선물을 다시 받으면 409가 아니라 처음 준 grant를 그대로 다시 준다(같은 id). 앱이 저장에 실패하면 다시 받기로 이어 받는다.
//    kind가 이 앱이 모르는 값이면 앱은 받지 않고 "앱을 업데이트하면 받을 수 있어요"를 보인다. grants로 업데이트 뒤에 되찾는다.
//    치장(outfit)은 같은 아이템을 또 받아도 기록이 하나 더 생긴다. 소모 아이템(consumable, 예: 슈퍼푸드)은 count개가 남은 수에 더해진다.
//    관리자 화면은 소모 아이템을 보낼 때 개수를 정한다.
// 선물 목록과 두 받기 응답은 선택 필드 name, description에 언어 코드별 관리자 문구를 담는다.
// 3. POST /v1/codes/redeem      {"user", "code", "platform", "version"}  200 {"grant": {...}}
//    같은 번호가 같은 코드를 다시 넣으면 처음 준 grant를 다시 준다. 다른 번호가 이미 쓴 코드면 409다.
// 4. 오류: 404 {"error": "not_found"}(없는 선물, 코드), 409 {"error": "already_claimed"}(이미 받음, 이미 쓴 코드), 410 {"error": "expired"}(코드 기한 지남),
//    426 {"error": "update_required"}(아이템의 minVersion보다 옛 앱), 429.
// 6. 보물상자(EOLLA-295, docs/feature-chests.md): 번들 상자(rare-chest)는 kind "consumable"로 보낸다. 관리자가 만든 커스텀 상자는 선물과 받기 응답에
//    "definition"(items.json의 consumables 항목과 같은 모양, effect "open-chest"와 chest)을 같이 보낸다. 앱은 받은 기록에 그 정의를 저장하고 그대로 연다.
// 5. 아이템마다 쓸 수 있는 가장 낮은 앱 버전(minVersion)을 서버가 안다. 옛 앱은 모르는 아이템을 받아도 그릴 수 없으므로,
//    서버는 목록에서는 선물을 보여 주되 minVersion을 붙이고, 받기와 코드는 426으로 거절한다. 앱은 그 선물에 "업데이트하면 받을 수 있어요"를 보인다.
// 7. 선물 푸시(EOLLA-330, PetPush): POST /v1/devices {"users": [번호 1에서 10개], "token"(16진수), "environment"("production" 또는 "development"),
//    "platform": "macos", "version"} 200 {"ok": true}. 관리자가 선물을 보내면 서버가 등록된 기기에 APNs로 알리고, 받아 준 선물에는
//    목록의 선물 한 줄에 "pushedAt"(ISO 8601, 선택)을 붙인다. 푸시는 aps 옆에 "eolla": "gift", "gift": "<선물 id>"를 담는다.
// 받은 선물 목록은 이 Mac에 기억해 둔다(PetGiftInbox). 서버를 하루에 한 번만 묻기 때문이다.
nonisolated struct PetGift: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let item: String
    let sentAt: Date?
    // 받은 뒤 쓸 수 있는 날 수. nil이면 무기한이다.
    let days: Int?
    let message: String?
    // "outfit" 또는 "consumable". 없으면 이 버전의 데이터로 가린다.
    var kind: String? = nil
    // 소모 아이템 개수. 없으면 1이다.
    var count: Int? = nil
    // 서버가 주는 언어별 이름. 이 버전이 모르는 아이템(아직 업데이트하지 않은 앱)도 이름은 보인다.
    let name: [String: String]?
    var description: [String: String]? = nil
    // 이 아이템을 받을 수 있는 가장 낮은 앱 버전. 없으면 버전을 따지지 않는다.
    let minVersion: String?
    // 번들에 없는 소모 아이템(커스텀 보물상자)의 정의. 선물함에 이름과 그림을 보이는 데 쓴다.
    var definition: PetConsumable? = nil
    // 이 선물을 물어본 선물 받는 번호. 서버는 보내지 않고 앱이 채운다. 받을 때 이 번호로 받는다(번호가 여럿일 수 있다).
    var user: String? = nil
    // 서버가 이 선물을 푸시로 알린 때(EOLLA-330). 있으면 하루 한 번 확인에서 다시 알리지 않는다. 있는지만 보므로 글자 그대로 둔다
    // (날짜로 읽다 형식이 어긋나면 선물 한 줄을 통째로 읽지 못한다).
    var pushedAt: String? = nil
}

nonisolated enum PetGiftError: Error, Equatable {
    case notFound, alreadyClaimed, expired, updateRequired, busy, offline, failed
}

nonisolated enum PetGifts {
    // 개발 빌드에서는 EOLLA_API_BASE(예: http://localhost:3000)가 있으면 그 서버로 보낸다. 없으면 실제 서버다.
    static var base: URL {
        #if DEBUG
        if let base = ProcessInfo.processInfo.environment["EOLLA_API_BASE"], let url = URL(string: base) { return url }
        #endif
        return URL(string: "https://api.eolla.hidly.dev")!
    }

    private static let session = URLSession(configuration: .ephemeral)

    // 이 앱의 버전("1.2.0"). 요청마다 보내 서버가 아이템의 minVersion과 견준다.
    static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    static let platform = "macos"

    // 이 앱 버전이 required 이상인지. 점으로 나눈 숫자를 앞에서부터 견주고, 빠진 자리는 0으로 본다("1.2"는 "1.2.0"과 같다).
    static func appVersion(atLeast required: String, current: String = version) -> Bool {
        let a = current.split(separator: ".").map { Int($0) ?? 0 }, b = required.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(a.count, b.count) {
            let x = index < a.count ? a[index] : 0, y = index < b.count ? b[index] : 0
            if x != y { return x > y }
        }
        return true
    }

    struct GrantBody: Decodable {
        struct Grant: Decodable, Sendable {
            let id: String
            let item: String
            let kind: String?
            let count: Int?
            let name: [String: String]?
            let description: [String: String]?
            let receivedAt: Date
            let expiresAt: Date?
            let definition: PetConsumable?
            var message: String? = nil
            // "gift" 또는 "code". 최근 받은 기록(grants)에만 쓴다. 없으면 선물로 본다.
            var source: String? = nil
        }
        let grant: Grant
    }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    // 받지 않은 선물 목록과 최근에 받은 기록(grants). 선물마다 물어본 번호(user)를 채운다.
    struct Pending: Sendable {
        var gifts: [PetGift]
        var grants: [GrantBody.Grant]
        // 이 버전이 읽지 못해 뺀 선물과 받은 기록의 수(EOLLA-300). 서버 형식이 어긋난 것을 통계로 알아챈다.
        var unreadable = 0
    }

    static func pending(user: String) async throws(PetGiftError) -> Pending {
        var components = URLComponents(url: base.appending(path: "v1/gifts"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "user", value: user), URLQueryItem(name: "platform", value: platform), URLQueryItem(name: "version", value: version)]
        // 선물과 받은 기록을 하나씩 읽는다. 하나의 모양이 이 버전과 달라도(시각 형식, 커스텀 정의) 나머지 선물은 보인다(EOLLA-298).
        struct Lossy<T: Decodable>: Decodable {
            let value: T?
            init(from decoder: Decoder) throws { value = try? T(from: decoder) }
        }
        struct Body: Decodable { let gifts: [Lossy<PetGift>]; let grants: [Lossy<GrantBody.Grant>]? }
        let data = try await send(URLRequest(url: components.url!, timeoutInterval: 20))
        guard let body = try? decoder.decode(Body.self, from: data) else { throw .failed }
        var result = Pending(gifts: body.gifts.compactMap(\.value), grants: (body.grants ?? []).compactMap(\.value))
        result.unreadable = body.gifts.count - result.gifts.count + (body.grants?.count ?? 0) - result.grants.count
        result.gifts = result.gifts.map { var gift = $0; gift.user = user; return gift }
        return result
    }

    // 선물 하나를 받는다.
    static func claim(_ gift: PetGift, user: String) async throws(PetGiftError) -> PetGrant {
        return try await grant(base.appending(path: "v1/gifts/\(gift.id)/claim"), ["user": user, "platform": platform, "version": version], source: "gift")
    }

    // 푸시 기기 토큰을 선물 받는 번호들에 등록한다(EOLLA-330, PetPush).
    static func registerDevice(token: String, users: [String], environment: String) async throws(PetGiftError) {
        struct Body: Encodable { let users: [String]; let token: String; let environment: String; let platform: String; let version: String }
        var request = URLRequest(url: base.appending(path: "v1/devices"), timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(Body(users: users, token: token, environment: environment, platform: platform, version: version))
        _ = try await send(request)
    }

    // 프로모션 코드를 쓴다. 앞뒤 공백은 빼고 대문자로 보낸다.
    static func redeem(_ code: String, user: String) async throws(PetGiftError) -> PetGrant {
        let code = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return try await grant(base.appending(path: "v1/codes/redeem"), ["user": user, "code": code, "platform": platform, "version": version], source: "code")
    }

    // 이벤트 보상 받기(PetEvents.swift)도 같이 쓴다.
    static func grant(_ url: URL, _ body: [String: String], source: String) async throws(PetGiftError) -> PetGrant {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(body)
        let data = try await send(request)
        guard let grant = try? decoder.decode(GrantBody.self, from: data).grant else { throw .failed }
        guard let made = await make(grant, source: source) else { throw .updateRequired }
        return made
    }

    // 서버의 받은 기록을 앱의 기록으로 바꾼다. 이 버전이 모르는 kind면 nil이다(받지 않고 업데이트를 안내한다).
    @MainActor static func make(_ grant: GrantBody.Grant, source: String) -> PetGrant? {
        guard let kind = grant.definition != nil ? .consumable : kind(grant.kind, item: grant.item) else { return nil }
        return PetGrant(id: grant.id, item: grant.item, kind: kind, count: max(1, grant.count ?? 1),
                        receivedAt: grant.receivedAt, expiresAt: grant.expiresAt, source: source, name: grant.name, description: grant.description, definition: grant.definition,
                        message: grant.message.flatMap { $0.isEmpty ? nil : $0 })
    }

    // 서버가 준 kind를 따른다. 없으면 이 버전의 데이터에 소모 아이템으로 있는지 본다. 이 버전이 모르는 kind면 nil이다.
    // 전에는 모르는 kind를 치장으로 짐작해, 새 종류의 아이템이 보이지 않는 치장 기록으로 들어갔다.
    @MainActor static func kind(_ value: String?, item: String) -> PetGrant.Kind? {
        guard let value else { return PetOutfits.isConsumable(item) ? .consumable : .outfit }
        return PetGrant.Kind(rawValue: value)
    }

    // 선물의 kind를 이 버전이 아는지(선물함 줄이 "앱 업데이트 필요"를 보일지).
    static func knowsKind(_ value: String?) -> Bool { value.map { PetGrant.Kind(rawValue: $0) != nil } ?? true }

    static func send(_ request: URLRequest) async throws(PetGiftError) -> Data {
        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(for: request) } catch { throw .offline }
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200, 201: return data
        case 404: throw .notFound
        case 409: throw .alreadyClaimed
        case 410: throw .expired
        case 426: throw .updateRequired
        case 429: throw .busy
        default: throw .failed
        }
    }
}

// 선물함과 코드 입력의 상태(EOLLA-292). 앱 전체에 하나다(관리 창 위쪽 버튼의 개수와 알림이 같은 목록을 본다).
// 서버(AWS Lambda) 요청을 아끼려고 받을 선물은 하루에 한 번만 묻는다(사용자 결정, 2026-12-05). 켤 때, 1시간마다, 깨어날 때 마지막 확인에서
// 24시간이 지났는지 보고, 지났을 때만 묻는다. 받은 목록은 이 Mac에 기억해 두고 아이템 화면을 열 때는 그 목록을 보인다.
// 선물함의 새로 고침 버튼과 선물 알림 누르기는 하루 규칙과 상관없이 바로 묻는다. 선물 받는 번호가 아직 없으면(아이템 화면을 연 적 없음) 묻지 않는다. 받을 선물이 있을 수 없다.
// 저절로 확인해서 처음 보는 선물이 있으면 "깜짝 선물이 도착했어요" 알림을 보낸다(돌봄 알림 권한을 같이 쓴다). 누르면 아이템 화면을 연다.
// 관리자가 보낸 선물은 서버가 푸시로 바로 알린다(EOLLA-330, PetPush). 푸시한 선물(pushedAt)은 여기서 다시 알리지 않는다.
// 앱이 켜져 있을 때 푸시가 오면 그 선물을 알린 것으로 기억하고 목록을 바로 새로 받는다(pushArrived).
@MainActor
final class PetGiftInbox: ObservableObject {
    static let shared = PetGiftInbox()

    @Published var gifts: [PetGift] = []
    @Published var loading = false
    @Published var claiming: String?
    @Published var redeeming = false
    @Published var giftMessage: String?
    @Published var codeMessage: String?
    // 마지막으로 서버에서 목록을 받은 때(디버그 패널이 보인다).
    @Published private(set) var checkedAt: Date?

    private weak var store: PetStore?
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    // 같은 푸시를 AppDelegate와 알림 대리자가 둘 다 알려도 목록은 한 번만 받는다.
    private var pushRefreshedAt: Date?
    static let interval: TimeInterval = 24 * 3600
    private static let checkedKey = "gifts.checkedAt"
    private static let cacheKey = "gifts.pending"
    private static let notifiedKey = "gifts.notified"
    // 마지막으로 물어본 선물 받는 번호들. iCloud 합치기로 번호가 늘거나 바뀌면 하루를 기다리지 않고 바로 묻는다.
    private static let checkedUsersKey = "gifts.checkedUsers"

    // 기억해 둔 목록. 지금 번호들(PetStore.giftIDs)에 없는 번호로 받은 목록이면 쓰지 않는다.
    private struct Cache: Codable {
        let user: String
        let gifts: [PetGift]
    }

    init() {
        checkedAt = UserDefaults.standard.object(forKey: Self.checkedKey) as? Date
    }

    func start(store: PetStore) {
        guard timer == nil else { return }
        self.store = store
        loadCache()
        Task { await checkIfDue() }
        let timer = Timer(timeInterval: 3600, repeats: true) { _ in
            Task { @MainActor in await PetGiftInbox.shared.checkIfDue() }
        }
        timer.tolerance = 600
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        // 반복 타이머는 잠자는 동안 흐르지 않는다. 깨어나면 네트워크가 붙을 때까지 조금 기다렸다가 본다.
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(30))
                await PetGiftInbox.shared.checkIfDue()
            }
        })
    }

    private func loadCache() {
        guard let store, let data = UserDefaults.standard.data(forKey: Self.cacheKey),
              let cache = try? PetGifts.decoder.decode(Cache.self, from: data), store.giftIDs.contains(cache.user) else { return }
        gifts = cache.gifts
    }

    private func saveCache(user: String) {
        guard let data = try? PetGifts.encoder.encode(Cache(user: user, gifts: gifts)) else { return }
        UserDefaults.standard.set(data, forKey: Self.cacheKey)
    }

    // 마지막 확인에서 하루가 지났을 때만 묻는다. 시계를 되돌려 마지막 확인이 미래가 되었으면 지난 것으로 본다.
    func checkIfDue() async {
        guard let store, store.habitat.giftID != nil else { return }
        // 푸시 등록도 여기서 챙긴다(켤 때, 1시간마다, 깨어날 때). 등록할 것이 없으면 서버에 묻지 않는다.
        await PetPush.shared.sync()
        let sameUsers = UserDefaults.standard.stringArray(forKey: Self.checkedUsersKey) == store.giftIDs
        if sameUsers, let checkedAt, checkedAt <= Date(), Date().timeIntervalSince(checkedAt) < Self.interval { return }
        await refresh(store, announce: true)
    }

    // announce가 true면(저절로 확인) 처음 보는 선물을 알림으로 알린다. 사용자가 새로 고침을 누른 때는 이미 보고 있으니 알리지 않는다.
    func refresh(_ store: PetStore, announce: Bool = false) async {
        guard !loading, let user = announce ? store.habitat.giftID : store.ensureGiftID() else { return }
        loading = true
        defer { loading = false }
        do throws(PetGiftError) {
            // 이 버전이 모르는 아이템의 선물도 숨기지 않는다. 줄에 "앱 업데이트 필요"를 보이고 받기는 막는다(PetGiftRow).
            // 두 Mac이 따로 만든 번호가 합쳐졌으면 번호마다 묻는다(SavedHabitat.giftIDs). 첫 번호가 실패하면 실패로 본다.
            var found: [PetGift] = []
            for (index, id) in store.giftIDs.enumerated() {
                let pending: PetGifts.Pending
                do throws(PetGiftError) { pending = try await PetGifts.pending(user: id) } catch {
                    if index == 0 { throw error }
                    // 이 번호만 묻지 못했으면 지난번에 받아 둔 이 번호의 선물을 그대로 둔다. 전에는 다음 확인 때까지 목록에서 빠졌다(EOLLA-298).
                    found += gifts.filter { $0.user == id }
                    continue
                }
                found += pending.gifts
                if pending.unreadable > 0 { PetAnalytics.shared.log("gift_unreadable", ["count": pending.unreadable]) }
                // 받기 응답을 받고 저장하기 전에 꺼졌거나 저장에 실패한 기록을 되찾는다. 이미 가진 기록은 그대로 둔다(receive).
                for grant in pending.grants {
                    if let made = PetGifts.make(grant, source: grant.source ?? "gift") { store.receive(made) }
                }
            }
            gifts = found
            giftMessage = nil
            let now = Date()
            checkedAt = now
            UserDefaults.standard.set(now, forKey: Self.checkedKey)
            UserDefaults.standard.set(store.giftIDs, forKey: Self.checkedUsersKey)
            saveCache(user: user)
            let notified = Set(UserDefaults.standard.stringArray(forKey: Self.notifiedKey) ?? [])
            // 서버가 푸시로 이미 알린 선물(pushedAt)은 다시 알리지 않는다(EOLLA-330).
            let fresh = gifts.filter { !notified.contains($0.id) && $0.pushedAt == nil }
            // 지금 목록에 없는 선물은 기억에서 지워 목록이 끝없이 늘지 않게 한다.
            UserDefaults.standard.set(gifts.map(\.id), forKey: Self.notifiedKey)
            if announce, !fresh.isEmpty, await PetCareNotifications.shared.sendGift() {
                PetAnalytics.shared.log("gift_notified", ["count": fresh.count])
            }
        } catch {
            // 저절로 확인하다 실패하면 선물함에 오류를 띄우지 않는다. 1시간 뒤 타이머가 다시 해 본다.
            if !announce { giftMessage = Self.text(error, code: false) }
        }
    }

    // 선물 푸시가 왔다(EOLLA-330). 앱이 켜져 있으면 AppDelegate(didReceiveRemoteNotification)와 알림 대리자(willPresent)가 부른다.
    // 그 선물을 알린 것으로 기억해 하루 한 번 확인이 다시 알리지 않게 하고, 선물함 개수가 맞도록 목록을 바로 새로 받는다.
    func pushArrived(gift id: String?) {
        if let id {
            var notified = UserDefaults.standard.stringArray(forKey: Self.notifiedKey) ?? []
            if !notified.contains(id) {
                notified.append(id)
                UserDefaults.standard.set(notified, forKey: Self.notifiedKey)
            }
        }
        let now = Date()
        if let pushRefreshedAt, abs(now.timeIntervalSince(pushRefreshedAt)) < 10 { return }
        pushRefreshedAt = now
        PetAnalytics.shared.log("gift_push_received")
        guard let store, store.habitat.giftID != nil else { return }
        Task { await refresh(store) }
    }

    // 이 Mac에 저장까지 끝나야 목록에서 뺀다. 저장에 실패하면 선물을 남겨 다시 받기로 이어 받는다(서버의 받기는 같은 기록을 다시 준다).
    func claim(_ gift: PetGift, _ store: PetStore) async {
        guard claiming == nil, let primary = store.ensureGiftID() else { return }
        let user = gift.user ?? primary
        claiming = gift.id
        defer { claiming = nil }
        do {
            var grant = try await PetGifts.claim(gift, user: user)
            grant.name = grant.name ?? gift.name
            grant.description = grant.description ?? gift.description
            guard store.receive(grant) else {
                giftMessage = String(localized: "받은 아이템을 저장하지 못했어요. 다시 받기를 누르면 이어서 받아요.")
                return
            }
            gifts.removeAll { $0.id == gift.id }
            let user = primary
            saveCache(user: user)
            giftMessage = nil
            AccessibilityNotification.Announcement(String(localized: "아이템을 받았어요")).post()
        } catch {
            if error == .alreadyClaimed || error == .notFound {
                gifts.removeAll { $0.id == gift.id }
                saveCache(user: primary)
            }
            giftMessage = Self.text(error, code: false)
        }
    }

    // 받으면 true. 입력란을 비운다.
    func redeem(_ code: String, _ store: PetStore) async -> Bool {
        guard !redeeming, let user = store.ensureGiftID() else { return false }
        redeeming = true
        defer { redeeming = false }
        do {
            let grant = try await PetGifts.redeem(code, user: user)
            // 저장에 실패하면 입력란을 비우지 않는다. 같은 코드를 다시 넣으면 서버가 같은 기록을 다시 준다.
            guard store.receive(grant) else {
                codeMessage = String(localized: "받은 아이템을 저장하지 못했어요. 같은 코드를 다시 넣으면 이어서 받아요.")
                return false
            }
            codeMessage = String(localized: "아이템을 받았어요")
            AccessibilityNotification.Announcement(String(localized: "아이템을 받았어요")).post()
            return true
        } catch {
            codeMessage = Self.text(error, code: true)
            return false
        }
    }

    // 디버그 패널: 하루 기다림 없이 저절로 확인한 것처럼 묻는다(새 선물이면 알림도 보낸다).
    func debugCheckNow() async {
        guard let store else { return }
        _ = store.ensureGiftID()
        await refresh(store, announce: true)
    }

    // 디버그 패널: 확인 기록, 기억한 목록, 알린 선물을 모두 지운다. 다음 확인 때 바로 묻는다.
    func debugForget() {
        for key in [Self.checkedKey, Self.cacheKey, Self.notifiedKey, Self.checkedUsersKey] { UserDefaults.standard.removeObject(forKey: key) }
        checkedAt = nil
        gifts = []
        giftMessage = nil
        codeMessage = nil
    }

    // 디버그 패널: 마지막 확인을 하루 전으로 옮기고 하루 규칙(checkIfDue)대로 확인한다. 하루가 안 지났으면 묻지 않는 것도 여기서 본다.
    func debugMakeDue() async {
        let at = Date().addingTimeInterval(-Self.interval - 1)
        checkedAt = at
        UserDefaults.standard.set(at, forKey: Self.checkedKey)
        await checkIfDue()
    }

    func debugCheckIfDue() async { await checkIfDue() }

    private static func text(_ error: PetGiftError, code: Bool) -> String {
        switch error {
        case .notFound: code ? String(localized: "올바른 코드가 아닙니다") : String(localized: "선물을 찾지 못했어요")
        case .alreadyClaimed: code ? String(localized: "이미 쓴 코드예요") : String(localized: "이미 받은 선물이에요")
        case .expired: String(localized: "기한이 지난 코드예요")
        case .updateRequired: String(localized: "앱을 업데이트하면 받을 수 있어요")
        case .busy: String(localized: "잠시 뒤에 다시 해 주세요")
        case .offline: String(localized: "인터넷에 연결되어 있지 않아요")
        case .failed: String(localized: "받지 못했어요. 잠시 뒤에 다시 해 주세요")
        }
    }
}
