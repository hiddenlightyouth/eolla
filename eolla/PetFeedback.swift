import Foundation
import Combine

// 앱 안 피드백 보내기(EOLLA-213, 사용자 결정 2026-11-30). eolla-server의 POST /v1/feedback으로 보낸다.
// 요청 형식은 eolla-server 저장소의 docs/api.md가 원본이다. 키를 바꾸면 그 문서와 서버 검사(src/feedback.ts)를 같이 고친다.
// 1. 보내기 버튼을 누를 때만 보낸다. 사용 통계를 꺼 둔 사람도 보낼 수 있다. 누르는 것이 동의이고, 보낼 값은 화면에 먼저 다 보여 준다.
// 2. 펫 이름, 위치, 사용 통계 ID, 기기 고유 ID는 보내지 않는다.
// 3. 이메일은 "처리 결과를 이메일로 받기"를 고른 사람만 보낸다. 서버는 피드백과 따로 두고 90일 안에 지운다.
// 4. 낙관적으로 처리한다(사용자 결정, 2026-11-30). 전송을 누르면 바로 감사 화면을 보이고, 실제 전송은 PetFeedbackOutbox가 뒤에서 한다.
//    서버가 잠들어 있다가 깨는 데(콜드 스타트) 걸리는 시간을 사용자가 기다리지 않게 하려는 것이다.
enum PetFeedback {
    static let maxLength = 2000
    // 서버와 같은 느슨한 형식 검사. 실제로 받는 주소인지는 결과 메일이 알려 준다.
    static func isEmail(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count <= 254 && trimmed.range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#, options: .regularExpression) != nil
    }

    // 개발 빌드에서는 EOLLA_API_BASE(예: http://localhost:3000)로 로컬 서버에 보낼 수 있다.
    static var endpoint: URL {
        #if DEBUG
        if let base = ProcessInfo.processInfo.environment["EOLLA_API_BASE"], let url = URL(string: base) {
            return url.appending(path: "v1/feedback")
        }
        #endif
        return URL(string: "https://api.eolla.hidly.dev/v1/feedback")!
    }

    // 보낼 값 하나. 서버는 문자열(64자 이하), 수, 참거짓만 받는다.
    enum Value: Encodable, Equatable {
        case text(String)
        case number(Double)
        case flag(Bool)

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .text(let value): try container.encode(String(value.prefix(64)))
            case .number(let value): try container.encode(value)
            case .flag(let value): try container.encode(value)
            }
        }

        // "함께 전송되는 정보" 목록에 보이는 글자. 보내는 값을 그대로 보여 준다.
        var shown: String {
            switch self {
            case .text(let value): value
            case .number(let value): value.rounded() == value ? String(Int(value)) : String(format: "%.1f", value)
            case .flag(let value): value ? "true" : "false"
            }
        }
    }

    // 묶음 하나(앱, 시스템, 펫, 펫 수, 설정). 순서를 지켜 화면에도 같은 순서로 보인다.
    struct Section: Identifiable, Equatable {
        let id: String
        let title: LocalizedStringResource
        var fields: [(key: String, label: LocalizedStringResource, value: Value)]

        static func == (lhs: Section, rhs: Section) -> Bool {
            lhs.id == rhs.id && lhs.fields.map(\.key) == rhs.fields.map(\.key) && lhs.fields.map(\.value) == rhs.fields.map(\.value)
        }
    }

    // 보내기 전에 화면에 보여 주고 그대로 보내는 진단 정보.
    struct Context: Equatable {
        var locale: String
        var sections: [Section]

        func values(_ id: String) -> [String: Value]? {
            guard let section = sections.first(where: { $0.id == id }) else { return nil }
            return Dictionary(uniqueKeysWithValues: section.fields.map { ($0.key, $0.value) })
        }
    }

    @MainActor
    static func context(store: PetStore) -> Context {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        #if DEBUG
        let channel = "debug"
        #else
        // 영수증만 본다. App Store 거래 정보(AppTransaction)는 묻지 않는다(EOLLA-38 재점검의 고친 것 14번).
        let channel = DebugAccess.receiptIsTestFlight ? "testflight" : "app_store"
        #endif
        let os = ProcessInfo.processInfo.operatingSystemVersion
        #if arch(arm64)
        let arch = "arm64"
        #else
        let arch = "x86_64"
        #endif

        var sections: [Section] = [
            Section(id: "app", title: "앱", fields: [
                ("platform", "플랫폼", .text("macos")),
                ("version", "버전", .text(version)),
                ("build", "빌드", .text(build)),
                ("channel", "받은 곳", .text(channel)),
            ]),
            Section(id: "system", title: "시스템", fields: [
                ("os", "macOS 버전", .text("\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)")),
                ("model", "기기 모델", .text(hardwareModel)),
                ("arch", "칩", .text(arch)),
                ("language", "시스템 언어", .text(Locale.preferredLanguages.first ?? "")),
            ]),
        ]
        if let pet = store.current {
            sections.append(Section(id: "pet", title: "지금 펫", fields: [
                ("species", "종", .text(pet.species)),
                ("family", "종족", .text(pet.family ?? PetContent.defaultFamily)),
                ("color", "털색", .text(pet.color)),
                ("stage", "단계", .text(pet.stage.rawValue)),
                // 함께 자란 시간은 0.1시간 단위로 묶는다.
                ("activeHours", "자란 시간(시간)", .number((pet.activeSeconds / 360).rounded() / 10)),
                ("hunger", "포만감", .number(Double(store.hungerPercent))),
                ("thirst", "수분", .number(Double(store.thirstPercent))),
                ("mood", "기분", .text(store.mood.rawValue)),
                ("rare", "특별 무늬", .flag(pet.isRare)),
                ("lucky", "특별 품종", .flag(pet.lucky == true)),
                ("hatched", "부화", .flag(pet.hatched != false)),
            ]))
        }
        let grown = store.grownPets.count + (store.current?.isGrown == true ? 1 : 0)
        sections.append(Section(id: "pets", title: "펫 수", fields: [
            ("raising", "키우는 펫", .number(Double(store.raisingCount))),
            ("grown", "다 자란 펫", .number(Double(grown))),
        ]))
        let preferences = store.habitat.preferences
        sections.append(Section(id: "settings", title: "설정", fields: [
            ("visible", "바탕화면에 보이기", .flag(preferences.visible)),
            ("size", "크기", .number((preferences.size * 100).rounded())),
            ("reducedMotion", "움직임 줄이기", .flag(preferences.reducedMotion)),
            ("weather", "날씨에 반응하기", .flag(preferences.weather != false)),
            ("workAlong", "키보드에 반응하기", .flag(preferences.workDesk == true)),
            ("cloudSync", "iCloud와 동기화하기", .flag(preferences.cloudSync == true)),
            ("careReminders", "돌봄 알림", .flag(preferences.careReminders != false)),
            ("launchAtLogin", "로그인 시 자동 실행", .flag(LaunchAtLogin.shared.isOn)),
        ]))
        let language = AppLanguage.running
        return Context(locale: language == .system ? AppLanguage.en.rawValue : language.rawValue, sections: sections)
    }

    // Mac 모델 식별자(예: Mac15,3). 권한 없이 읽는 공개 값이다.
    private static var hardwareModel: String {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var bytes = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &bytes, &size, nil, 0) == 0 else { return "" }
        return String(cString: bytes)
    }

    private struct Payload: Encodable {
        let requestId: String
        let message: String
        let email: String?
        let locale: String
        let app: [String: Value]
        let system: [String: Value]
        let pet: [String: Value]?
        let pets: [String: Value]
        let settings: [String: Value]

        // pet은 펫이 없을 때 null로 보낸다(api.md). email은 없으면 키를 뺀다.
        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(requestId, forKey: .requestId)
            try container.encode(message, forKey: .message)
            try container.encodeIfPresent(email, forKey: .email)
            try container.encode(locale, forKey: .locale)
            try container.encode(app, forKey: .app)
            try container.encode(system, forKey: .system)
            try container.encode(pet, forKey: .pet)
            try container.encode(pets, forKey: .pets)
            try container.encode(settings, forKey: .settings)
        }

        enum CodingKeys: String, CodingKey { case requestId, message, email, locale, app, system, pet, pets, settings }
    }

    enum Outcome: Equatable {
        case sent
        // 시간당 횟수를 넘었다(429).
        case busy
        // 서버가 형식을 받지 않았다(400). 앱과 서버 계약이 어긋난 경우라 다시 보내도 같다.
        case rejected
        // 연결 실패, 서버 오류. 잠시 뒤 다시 보내면 된다.
        case failed
    }

    // requestId는 피드백마다 하나다. 다시 보낼 때도 같은 값을 써서 서버가 한 번만 저장한다(eolla-server/docs/api.md).
    static func body(requestId: UUID, message: String, email: String?, context: Context) throws -> Data {
        let payload = Payload(
            requestId: requestId.uuidString.lowercased(),
            message: message.trimmingCharacters(in: .whitespacesAndNewlines),
            email: email?.trimmingCharacters(in: .whitespacesAndNewlines),
            locale: context.locale,
            app: context.values("app") ?? [:],
            system: context.values("system") ?? [:],
            pet: context.values("pet"),
            pets: context.values("pets") ?? [:],
            settings: context.values("settings") ?? [:])
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(payload)
    }

    // 쿠키와 캐시를 남기지 않는 세션으로 보낸다.
    private static let session = URLSession(configuration: .ephemeral)

    // 만들어 둔 본문을 한 번 보낸다. 다시 보내기는 PetFeedbackOutbox가 정한다.
    static func post(_ body: Data) async -> Outcome {
        var request = URLRequest(url: endpoint, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        do {
            let (_, response) = try await session.data(for: request)
            switch (response as? HTTPURLResponse)?.statusCode {
            case 201: return .sent
            case 429: return .busy
            case 400: return .rejected
            default: return .failed
            }
        } catch {
            return .failed
        }
    }
}

// 쓰던 피드백. 화면을 닫았다 다시 열어도 남는다(앱을 끄면 사라진다). 보내면 비운다.
@MainActor
final class PetFeedbackDraft: ObservableObject {
    static let shared = PetFeedbackDraft()
    @Published var message = ""
    @Published var wantsReply = false
    @Published var email = ""

    func clear() {
        message = ""
        wantsReply = false
        email = ""
    }
}

// 보낼 피드백 줄(낙관적 처리, 2026-11-30). 화면은 전송을 누르면 바로 감사 화면으로 넘어가고, 여기서 뒤에서 보낸다.
// 1. 줄은 앱 컨테이너의 Application Support/Feedback/outbox.json에 둔다. 앱을 껐다 켜도 이어서 보낸다.
// 2. 실패하면 30초, 2분, 8분, 32분, 그다음은 1시간마다 다시 보낸다. 429(시간당 횟수 초과)는 1시간 뒤에 보낸다.
// 3. 400(서버가 형식을 받지 않음)은 다시 보내도 같으므로 버린다. 14일이 지나도 못 보낸 것도 버린다(이메일을 오래 두지 않으려는 것).
// 4. 같은 피드백은 같은 requestId로 다시 보내므로, 서버가 이미 받았는데 답만 못 받은 경우에도 두 번 저장되지 않는다.
@MainActor
final class PetFeedbackOutbox {
    static let shared = PetFeedbackOutbox()

    struct Item: Codable, Identifiable {
        let id: UUID
        let body: Data
        let createdAt: Date
        var attempts = 0
        var nextAttemptAt: Date
    }

    private static let maxAge: TimeInterval = 14 * 24 * 3600
    // 과다 전송 방지(EOLLA-223). 전송 뒤 1분 동안은 다시 보낼 수 없고, 앱에 쌓아 두는 보낼 피드백은 10개까지다.
    static let cooldown: TimeInterval = 60
    private static let maxItems = 10
    private static let lastQueuedKey = "eolla.feedback.lastQueuedAt"
    private var items: [Item] = []
    private var loaded = false
    private var sending = false
    private var wake: Task<Void, Never>?

    private let fileURL: URL?

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL
    }

    private static var defaultFileURL: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        return base.appending(path: "Feedback", directoryHint: .isDirectory).appending(path: "outbox.json")
    }

    // 앱을 켤 때 부른다. 남은 피드백이 있으면 바로 보낸다.
    func start() {
        flush()
    }

    // 마지막으로 전송을 누른 뒤 남은 기다림(초). 0이면 보낼 수 있다. 앱을 다시 켜도 이어진다.
    func cooldownRemaining(now: Date = Date()) -> TimeInterval {
        let last = UserDefaults.standard.double(forKey: Self.lastQueuedKey)
        guard last > 0 else { return 0 }
        return max(0, Self.cooldown - now.timeIntervalSince(Date(timeIntervalSince1970: last)))
    }

    func enqueue(id: UUID, body: Data) throws {
        try load()
        let now = Date()
        var next = items
        if next.count >= Self.maxItems {
            next.sort { $0.createdAt < $1.createdAt }
            next.removeFirst(next.count - Self.maxItems + 1)
        }
        next.append(Item(id: id, body: body, createdAt: now, nextAttemptAt: now))
        try persist(next)
        items = next
        UserDefaults.standard.set(now.timeIntervalSince1970, forKey: Self.lastQueuedKey)
        flush()
    }

    // 지금 보낼 차례인 것을 차례대로 보낸다. 한 번에 하나의 흐름만 돈다.
    func flush() {
        guard !sending else { return }
        guard (try? load()) != nil else { return }
        let now = Date()
        items.removeAll { now.timeIntervalSince($0.createdAt) > Self.maxAge }
        guard let index = items.firstIndex(where: { $0.nextAttemptAt <= now }) else {
            try? persist(items)
            scheduleWake()
            return
        }
        sending = true
        let item = items[index]
        Task {
            let outcome = await PetFeedback.post(item.body)
            self.finish(item.id, outcome)
        }
    }

    private func finish(_ id: UUID, _ outcome: PetFeedback.Outcome) {
        sending = false
        if let index = items.firstIndex(where: { $0.id == id }) {
            switch outcome {
            case .sent, .rejected:
                items.remove(at: index)
            case .busy:
                items[index].attempts += 1
                items[index].nextAttemptAt = Date().addingTimeInterval(3600)
            case .failed:
                items[index].attempts += 1
                let delay = min(3600, 30 * pow(4, Double(items[index].attempts - 1)))
                items[index].nextAttemptAt = Date().addingTimeInterval(delay)
            }
        }
        try? persist(items)
        flush()
    }

    // 가장 이른 다시 보낼 때에 맞춰 깨운다. 앱이 켜져 있는 동안만 돈다(꺼져 있으면 다음 실행 때 start가 보낸다).
    private func scheduleWake() {
        wake?.cancel()
        guard let next = items.map(\.nextAttemptAt).min() else { wake = nil; return }
        let delay = max(1, next.timeIntervalSinceNow)
        wake = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    private func load() throws {
        guard !loaded else { return }
        guard let url = fileURL else { throw CocoaError(.fileNoSuchFile) }
        do {
            items = try JSONDecoder().decode([Item].self, from: Data(contentsOf: url))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            items = []
        } catch is DecodingError {
            // 깨진 파일은 비운 것으로 보고 다음 저장 때 덮는다. 읽기 실패로 두면 피드백을 영영 보낼 수 없다.
            items = []
        }
        loaded = true
    }

    private func persist(_ next: [Item]) throws {
        guard let url = fileURL else { throw CocoaError(.fileNoSuchFile) }
        if next.isEmpty {
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
            return
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(next).write(to: url, options: .atomic)
    }
}
