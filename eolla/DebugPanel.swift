import SwiftUI
import AppKit
import Combine
import StoreKit

// 디버그 창을 열 수 있는지. Xcode 개발 빌드(DEBUG)에서만 열린다.
// 예전에는 TestFlight판에서 설정의 버전 글자를 Option을 누른 채 7번 눌러 열었지만, App 심사도 sandbox 환경이라
// 심사 빌드에서 숨은 기능(유료 품종 모두 열기 포함)이 열릴 수 있어 뺐다(App Store 심사 지침 2.3.1, 사용자 결정 2026-11-17).
// TestFlight로 설치했는지는 사용 통계의 빌드 경로(build_channel)를 나누는 데만 쓴다.
@MainActor
final class DebugAccess: ObservableObject {
    static let shared = DebugAccess()
    #if DEBUG
    let allowed = true
    #else
    let allowed = false
    #endif
    // TestFlight로 설치한 앱인지.
    @Published private(set) var testFlight = false

    func check() async {
        #if !DEBUG
        var sandbox = Self.receiptIsTestFlight
        if !sandbox, case .verified(let transaction)? = try? await AppTransaction.shared {
            sandbox = transaction.environment == .sandbox
        }
        testFlight = sandbox
        #endif
    }

    // Mac 앱의 App Store 영수증에는 받은 경로가 적혀 있다. TestFlight는 "ProductionSandbox", App Store는 "Production"이다.
    // macOS TestFlight에서 AppTransaction 환경이 sandbox로 오지 않아(빌드 17에서 확인) 영수증을 먼저 본다.
    static var receiptIsTestFlight: Bool {
        guard let url = Bundle.main.appStoreReceiptURL, let data = try? Data(contentsOf: url) else { return false }
        return data.range(of: Data("ProductionSandbox".utf8)) != nil
    }
}

// Cmd+D로 여닫는 디버그 패널. 개발 빌드에서만 열리고(DebugAccess), 화면 문구는 번역하지 않는다(verbatim).
// 구성은 많이 쓰는 개발 도구를 따른다: 접는 구역(Unity 인스펙터), 색과 막대로 보는 상태(Xcode 디버그 게이지),
// 고정폭 숫자, 위험한 조작의 되돌리기, 상태 복사(버그 제보용).
@MainActor
final class DebugPanelState: ObservableObject {
    static let shared = DebugPanelState()
    @Published var isOpen = false
}

struct DebugCommand: View {
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @ObservedObject private var state = DebugPanelState.shared
    @ObservedObject private var access = DebugAccess.shared

    var body: some View {
        if access.allowed {
            Button {
                if state.isOpen { dismissWindow(id: "debug") } else { openWindow(id: "debug") }
            } label: {
                Text(verbatim: state.isOpen ? "디버그 모드 끄기" : "디버그 모드")
            }
            .keyboardShortcut("d")
        }
    }
}

private enum DebugStyle {
    static let card = Color.white.opacity(0.05)
    static let line = Color.white.opacity(0.08)
    static let accent = Color(red: 0.55, green: 0.78, blue: 1)
    static let warn = Color(red: 1, green: 0.66, blue: 0.3)
    static func mood(_ mood: PetMood) -> Color {
        switch mood {
        case .idle: Color(white: 0.6)
        case .happy: Color(red: 1, green: 0.82, blue: 0.35)
        case .sleepy: Color(red: 0.6, green: 0.62, blue: 1)
        case .asleep: Color(red: 0.45, green: 0.45, blue: 0.85)
        case .warm: Color(red: 1, green: 0.5, blue: 0.35)
        case .held: Color(red: 1, green: 0.55, blue: 0.75)
        case .rainy: Color(red: 0.45, green: 0.7, blue: 1)
        case .snowy: Color(red: 0.85, green: 0.92, blue: 1)
        case .cold: Color(red: 0.5, green: 0.85, blue: 0.9)
        }
    }
}

struct DebugPanelView: View {
    @EnvironmentObject private var store: PetStore
    // 탭 다섯: 상태(성장, 게이지, 시간), 동작(바로 재생), 환경(날씨, 배터리, 먹이와 돌봄), 아이템(받기, 기한, 선물함), 관리자(종, 색, 잠금). 고른 탭은 다음에도 기억한다.
    // 예전에는 접는 칸 하나에 이름표 없는 버튼 줄이 열네 줄 쌓여 넘치고 잘렸다(2026-11-14 사용자 의견으로 탭으로 나눔).
    @AppStorage("debug.tab") private var tab = 0
    @ObservedObject private var shop = BreedShop.shared
    @State private var copied = false
    @ObservedObject private var inbox = PetGiftInbox.shared
    @State private var giftName = ""
    @State private var itemDescription = ""
    @State private var issuingCode = false
    @State private var giftNotice: String?
    private static let tabs = ["상태", "동작", "환경", "아이템", "관리자"]

    var body: some View {
        VStack(spacing: 0) {
            header
            tabBar
            Rectangle().fill(DebugStyle.line).frame(height: 1)
            if store.current == nil {
                Text(verbatim: "분양받은 펫이 없어요").foregroundStyle(HabitatStyle.muted).padding(24)
                Spacer()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        switch tab {
                        case 1: playTab
                        case 2: worldTab
                        case 3: itemsTab
                        case 4: adminTab
                        default: statusTab
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                }
            }
            Rectangle().fill(DebugStyle.line).frame(height: 1)
            footer
        }
        .frame(width: 440, height: 600)
        .font(.system(size: 12))
        .foregroundStyle(HabitatStyle.ink)
        .background { HabitatSurface() }
        .preferredColorScheme(.dark)
        .onAppear { DebugPanelState.shared.isOpen = true; store.debugLive = true }
        .onDisappear { DebugPanelState.shared.isOpen = false; store.debugBounds = false; store.debugLive = false }
    }

    // 머리: 작은 미리보기, 이름, 종과 특별 무늬, 실행 중 표시.
    private var header: some View {
        HStack(spacing: 12) {
            PetSceneView(modelID: store.modelID, color: store.sceneColor, mood: store.mood, reducedMotion: true, rare: store.current?.isRare ?? false, egg: store.eggPhase)
                .frame(width: 56, height: 48)
                .background(DebugStyle.card, in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: store.current?.name ?? "Eolla").font(.system(size: 15, weight: .semibold))
                HStack(spacing: 6) {
                    chip(store.current?.species ?? "-", color: DebugStyle.accent)
                    if store.current?.isRare == true { chip("특별 무늬", color: Color(red: 0.93, green: 0.76, blue: 0.39)) }
                    chip(store.modelID, color: HabitatStyle.muted)
                }
            }
            Spacer()
            HStack(spacing: 5) {
                Circle().fill(.green).frame(width: 6, height: 6)
                Text(verbatim: "LIVE").font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(HabitatStyle.muted)
            }
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 10)
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(Self.tabs.indices, id: \.self) { i in
                Button { tab = i } label: {
                    Text(verbatim: Self.tabs[i]).font(.system(size: 12, weight: tab == i ? .semibold : .regular))
                        .foregroundStyle(tab == i ? HabitatStyle.ink : HabitatStyle.muted)
                        .frame(maxWidth: .infinity).frame(height: 26)
                        .background(tab == i ? DebugStyle.accent.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 7))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(DebugStyle.card, in: RoundedRectangle(cornerRadius: 9))
        .padding(.horizontal, 14).padding(.bottom, 10)
    }

    // 상태 탭. 1초마다 바뀌는 값은 이 탭에만 있고, 다시 그리는 타이머도 이 하나뿐이다(예전에는 다섯 군데에서 따로 돌았다).
    private var statusTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                VStack(alignment: .leading, spacing: 14) {
                    growth
                    gauges
                    Text(verbatim: "상태: \(store.statusLine)").font(.system(size: 11, design: .monospaced)).foregroundStyle(HabitatStyle.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            // 성장 막대에서 단계를 고른 뒤 그 단계에 머물게 한다. 관리자 탭 맨 아래에 있어서 찾기 어려웠다(2026-11-19 사용자 의견).
            Toggle(isOn: $store.debugHoldGrowth) { Text(verbatim: "지금 단계 유지하기 (성장 멈춤)") }
                .toggleStyle(.switch).controlSize(.mini)
            group("시간", note: "실제 기록이 바뀌어요") {
                ForEach([("+1분", 60.0), ("+10분", 600), ("+1시간", 3600), ("+6시간", 21600)], id: \.0) { item in
                    pill(item.0) { store.debugAdvance(item.1) }
                }
                pill("알 30분 (부화 대기)", tint: DebugStyle.warn) { store.debugSetAge(PetRecord.hatchSeconds, hatched: false) }
                pill("원래대로", disabled: store.debugBackup == nil) { store.debugRestore() }
            }
            group("만난 날") {
                pill("만남 +1시간") { store.debugMeetEarlier(3600) }
                pill("만남 +1일") { store.debugMeetEarlier(86400) }
            }
        }
    }

    // 동작 탭: 바로 재생해 보는 동작, 기분, 맥북.
    private var playTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            group("동작") {
                pill(store.isEggWaiting ? "부화" : "인사") { store.greet() }
                pill("반짝임") { store.debugCelebrate() }
                pill(store.isNapping ? "낮잠 깨우기" : "낮잠 재우기") { store.debugNap() }
                pill("쓰다듬기") { store.debugPet() }
                pill("메뉴 막대 폴짝") { store.debugHop() }
                pill("잠금 해제") { store.welcomeBack() }
                pill("튜토리얼") { store.debugGuide() }
                pill("튜토리얼 기록 지우기") { store.debugForgetGuide() }
            }
            group("기분") {
                ForEach(PetMood.allCases, id: \.self) { mood in
                    Button { store.debugMood(mood) } label: {
                        HStack(spacing: 5) { Circle().fill(DebugStyle.mood(mood)).frame(width: 6, height: 6); Text(verbatim: mood.rawValue) }
                            .padding(.horizontal, 9).frame(height: 24)
                            .background(Capsule().fill(store.mood == mood ? DebugStyle.mood(mood).opacity(0.22) : DebugStyle.card)
                                .strokeBorder(store.mood == mood ? DebugStyle.mood(mood).opacity(0.6) : DebugStyle.line))
                    }
                    .buttonStyle(.plain)
                }
            }
            // 맥북: 타이핑 없이 바로 꺼내 모습마다 본다. "규칙대로"를 누르면 실제 타이핑 규칙으로 돌아간다.
            group("맥북") {
                ForEach(PetWork.allCases, id: \.self) { work in
                    pill(["typing": "맥북 치기", "fast": "빨리", "thinking": "생각"][work.rawValue] ?? work.rawValue,
                         tint: store.debugWork == work ? DebugStyle.accent : HabitatStyle.ink) { store.debugWork = work }
                }
                pill("규칙대로", disabled: store.debugWork == nil) { store.debugWork = nil }
            }
            // 꼬리: 세게 흔들지 않아도 떨어뜨리고, 1분을 기다리지 않고 바로 다시 자라게 한다. 도마뱀만 꼬리가 떨어진다.
            group("꼬리", note: PetSceneController.tailIsGone ? "꼬리 없음" : nil) {
                pill("떨어뜨리기", disabled: PetSceneController.tailIsGone || !PetSceneController.shedsTail(store.modelID)) { PetSceneController.debugDropTail(); refreshSoon() }
                pill("다시 자라기", disabled: !PetSceneController.tailIsGone) { PetSceneController.debugRegrowTail(); refreshSoon() }
            }
        }
    }

    // 환경 탭: 실제 값 대신 흉내 내는 바깥 상황과 먹이, 돌봄.
    private var worldTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            sleepControls
            // 다음 날씨 받기(30분마다)가 오면 실제 날씨로 돌아간다.
            group("날씨") {
                pill("맑음", tint: store.weather == nil ? DebugStyle.accent : HabitatStyle.ink) { store.debugWeather(nil) }
                ForEach(PetWeather.allCases, id: \.self) { weather in
                    pill(["rain": "비", "snow": "눈", "cold": "추움", "hot": "더움"][weather.rawValue] ?? weather.rawValue,
                         tint: store.weather == weather ? DebugStyle.accent : HabitatStyle.ink) { store.debugWeather(weather) }
                }
            }
            // 위치 권한: 설정 화면의 권한 안내를 실제 권한을 바꾸지 않고 본다. 날씨를 켠 뒤에 쓴다.
            group("위치 권한") {
                pill("권한 대기") { store.debugLocation(.asking) }
                pill("권한 거절") { store.debugLocation(.denied) }
                pill("받기 실패") { store.debugLocation(.failed) }
                pill("권한 허용") { store.debugLocation(.ready) }
            }
            // 25초 뒤 실제 배터리 읽기로 돌아간다.
            group("배터리") {
                pill("10%") { store.debugBattery(level: 10, onPower: false) }
                pill("10% 충전 중") { store.debugBattery(level: 10, onPower: true) }
                pill("80%") { store.debugBattery(level: 80, onPower: false) }
            }
            // 이 펫의 종족이 먹는 음식을 바로 준다. 배부름은 10분 안 간식 횟수이고 비우면 바로 다시 먹는다.
            group("먹이", note: "간식 \(store.debugSnackCount)/\(PetStore.fullLimit)") {
                ForEach(store.foods(.snack) + store.foods(.drink)) { food in
                    pill(food.localizedName) { store.feed(food.id) }
                }
                pill("배부름 비우기", tint: DebugStyle.warn) { store.debugResetFull() }
            }
            // 돌봄 게이지: 값을 바로 맞춰 게이지, 상태 한 줄(20% 이하), 알림 조건을 본다.
            group("포만감") {
                ForEach([100, 50, 15, 0], id: \.self) { level in
                    pill("\(level)", tint: store.fullnessPercent == level ? DebugStyle.accent : HabitatStyle.ink) { store.debugCare(fullness: level) }
                }
            }
            group("수분") {
                ForEach([100, 50, 15, 0], id: \.self) { level in
                    pill("\(level)", tint: store.hydrationPercent == level ? DebugStyle.accent : HabitatStyle.ink) { store.debugCare(hydration: level) }
                }
            }
            // 바로 보내기는 조건을 건너뛰고, 규칙대로는 실제 확인 경로(설정, 잠, 간격)를 그대로 탄다.
            group("돌봄 알림", note: store.debugNotice.isEmpty ? nil : store.debugNotice) {
                pill("간식") { store.debugNotify(hunger: true, thirst: false) }
                pill("물") { store.debugNotify(hunger: false, thirst: true) }
                pill("둘 다") { store.debugNotify(hunger: true, thirst: true) }
                pill("규칙대로", tint: DebugStyle.warn) { store.debugCareDue() }
            }
        }
    }

    // 아이템 탭(EOLLA-292): 받기, 받은 기록마다 기한 조정과 지우기, 입기와 크기, 소모 아이템, 선물함의 하루 한 번 확인과 알림, 가짜 서버.
    // 개발 빌드의 아이템 화면은 서버 대신 가짜 선물과 코드(SANTA7, COLLAR, FOOD5, OLD, NEW)로 받는다. EOLLA_API_BASE가 있으면 그 서버를 쓴다.
    private var itemsTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            group("치장 받기") {
                ForEach(PetOutfits.all) { item in
                    Menu {
                        ForEach([("1분", 60.0), ("1시간", 3600), ("1일", 86400), ("7일", 7 * 86400)], id: \.0) { entry in
                            Button(entry.0) { store.debugGrantOutfit(item.id, seconds: entry.1) }
                        }
                        Button("무기한") { store.debugGrantOutfit(item.id, seconds: nil) }
                    } label: {
                        Text(verbatim: PetContent.localized(item.name))
                    }
                    .menuStyle(.borderlessButton).fixedSize()
                    .padding(.horizontal, 10).frame(height: 24)
                    .background(Capsule().fill(DebugStyle.card).strokeBorder(DebugStyle.line))
                }
            }
            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: "받은 치장 \(store.ownedOutfits.count)개").font(.system(size: 11, weight: .semibold)).foregroundStyle(HabitatStyle.secondary)
                    ForEach(store.ownedOutfits) { record in
                        outfitRecordRow(record, now: timeline.date)
                    }
                    tile("지운 기록") { value("\(store.habitat.removedItems?.count ?? 0)개") }
                    tile("숨긴 카드") { value("\(store.habitat.itemFlags?.values.filter(\.hidden).count ?? 0)개") }
                }
            }
            group("입기", note: "입은 자리: \(store.current?.worn?.keys.sorted().joined(separator: ", ") ?? "없음")") {
                pill("모두 벗기", disabled: store.current?.worn == nil) { store.undressAll() }
                ForEach(store.sceneOutfits, id: \.item) { worn in
                    ForEach(PetOutfitSize.allCases) { size in
                        pill("\(worn.item) \(size.rawValue)", tint: worn.size == size ? DebugStyle.accent : HabitatStyle.ink) { store.setOutfitSize(size, for: worn.item) }
                    }
                }
            }
            // 보물상자(EOLLA-295): 번들 상자 받기, 커스텀 상자(가짜 서버의 예) 받기, 자리를 채워 열 수 없는 경우 보기.
            group("보물상자", note: "자라는 펫 \(store.raisingCount)/\(PetStore.raisingLimit)" + (store.knownChests.isEmpty ? "" : ", " + store.knownChests.map { "\($0.id) \(store.consumableCount($0.id))개" }.joined(separator: ", "))) {
                ForEach(PetOutfits.consumables.filter(\.isChest)) { item in
                    pill("\(item.id) +1") { store.debugGrantConsumable(item.id, count: 1) }
                    pill("\(item.id) +3") { store.debugGrantConsumable(item.id, count: 3) }
                }
                pill("커스텀 상자 +1") { store.debugGrantCustomChest(PetGifts.Mock.customChest, count: 1) }
                pill("자리 채우기(알 넣기)", disabled: store.raisingCount >= PetStore.raisingLimit) { store.debugFillRaising() }
                ForEach(store.knownChests) { item in
                    pill("\(item.id) 모두 지우기", tint: DebugStyle.warn, disabled: store.consumableCount(item.id) == 0) { store.removeConsumable(item.id) }
                }
            }
            ForEach(PetOutfits.consumables.filter { !$0.isChest }) { item in
                group("\(PetContent.localized(item.name)) (남은 \(store.consumableCount(item.id))개)", note: store.canFeed ? nil : "지금은 먹일 수 없음") {
                    pill("+1") { store.debugGrantConsumable(item.id, count: 1) }
                    pill("+5") { store.debugGrantConsumable(item.id, count: 5) }
                    pill("먹이기", disabled: store.consumableCount(item.id) == 0) { store.useConsumable(item.id) }
                    pill("배고픔, 목마름 0") { store.debugCare(fullness: 0, hydration: 0) }
                    pill(store.isHidden(item.id) ? "숨김 해제" : "숨기기") { store.setHidden(item.id, !store.isHidden(item.id)) }
                    pill("모두 지우기", tint: DebugStyle.warn, disabled: store.consumableCount(item.id) == 0) { store.removeConsumable(item.id) }
                }
            }
            pill("아이템 모두 비우기", tint: DebugStyle.warn) { store.debugClearOutfits() }
            VStack(alignment: .leading, spacing: 6) {
                tile("선물 받는 번호") { value(store.habitat.giftID ?? "없음") }
                tile("마지막 확인") { value(inbox.checkedAt.map { Self.stamp($0) } ?? "없음") }
                tile("받을 선물") { value("\(inbox.gifts.count)개") }
                tile("서버") { value(PetGifts.base?.absoluteString ?? "가짜 응답") }
            }
            group("선물함", note: giftNotice) {
                pill("하루 규칙대로 확인") { Task { await inbox.debugCheckIfDue(); giftNotice = "확인함" } }
                pill("하루 지난 것으로") { Task { await inbox.debugMakeDue(); giftNotice = "하루 지난 것으로 확인함" } }
                pill("지금 확인 (알림 포함)") { Task { await inbox.debugCheckNow(); giftNotice = "확인함" } }
                pill("선물 알림 보내기") {
                    Task {
                        await PetCareNotifications.shared.authorizeIfNeeded()
                        let sent = await PetCareNotifications.shared.sendGift()
                        giftNotice = sent ? "보냄" : PetCareNotifications.shared.denied ? "권한 거절됨" : "보내지 못함"
                    }
                }
                pill("확인 기록 지우기", tint: DebugStyle.warn) { inbox.debugForget(); giftNotice = "지움" }
                pill("번호 새로 만들기", tint: DebugStyle.warn) { store.debugResetGiftID(); inbox.debugForget(); _ = store.ensureGiftID() }
            }
            group("가짜 서버", note: PetGifts.base == nil ? "코드: SANTA7, COLLAR, FOOD5, OLD, NEW" : "실제 서버를 쓰는 중") {
                TextField("아이템 이름", text: $giftName)
                TextField("설명", text: $itemDescription, axis: .vertical)
                Toggle("프로모션 코드", isOn: $issuingCode)
                ForEach(PetOutfits.all) { item in
                    pill("\(PetContent.localized(item.name)) 3일") {
                        issueMockItem(item.id, days: 3, kind: "outfit", count: 1, version: item.minVersion)
                    }
                }
                ForEach(PetOutfits.consumables) { item in
                    pill("\(PetContent.localized(item.name)) 3개") {
                        issueMockItem(item.id, days: nil, kind: "consumable", count: 3, version: item.minVersion)
                    }
                }
                pill("업데이트 필요 선물") {
                    Task {
                        await PetGifts.Mock.shared.add(item: "future-item", days: 7, minVersion: "9.0.0", message: nil, name: ["ko": "새 아이템", "en": "New Item"])
                        giftNotice = "보냄, 확인하면 나와요"
                    }
                }
                pill("처음 상태로", tint: DebugStyle.warn) { Task { await PetGifts.Mock.shared.reset(); giftNotice = "처음 상태로" } }
            }
        }
    }

    // 받은 치장 기록 한 줄: 아이템, 남은 기간, 입음과 숨김 표시, 기한 조정과 지우기.
    private func outfitRecordRow(_ record: PetOwnedOutfit, now: Date) -> some View {
        let state = record.expiresAt.map { $0 > now ? "\(Self.clock($0.timeIntervalSince(now))) 남음" : "만료" } ?? "무기한"
        let marks = (store.current?.wears(record.id) == true ? " 입음" : "") + (store.isHidden(record.id) ? " 숨김" : "")
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(verbatim: "\(record.item) (\(record.source ?? "-"))\(marks)").font(.system(size: 11, weight: .medium))
                Spacer()
                value(state)
            }
            FlowRow(spacing: 5) {
                pill(store.current?.wears(record.id) == true ? "벗기" : "입기") { store.toggleWear(record: record.id) }
                pill("-1시간") { store.debugShiftOutfit(record: record.id, by: -3600) }
                pill("+1시간") { store.debugShiftOutfit(record: record.id, by: 3600) }
                pill("+1일") { store.debugShiftOutfit(record: record.id, by: 86400) }
                pill("무기한") { store.debugMakeOutfitPermanent(record: record.id) }
                pill("만료", tint: DebugStyle.warn) { store.debugExpireOutfit(record: record.id) }
                pill(store.isHidden(record.id) ? "숨김 해제" : "숨기기") { store.setHidden(record.id, !store.isHidden(record.id)) }
                pill("지우기", tint: DebugStyle.warn) { store.removeOutfit(record: record.id) }
            }
        }
        .padding(8)
        .background(DebugStyle.card, in: RoundedRectangle(cornerRadius: 8))
    }

    private static func stamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm:ss"
        return formatter.string(from: date)
    }

    // 관리자 탭: 원하는 종(유료와 숨긴 종족 포함)과 색을 바로 고르고, 문 앞 알, 특별 무늬, 유료 품종 잠금, 성장 멈춤, 경계 보기를 바꾼다.
    private var adminTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 숨긴 개발자 전용 종족(바다거북)도 여기서는 고를 수 있다.
            ForEach(PetContent.allFamilies, id: \.id) { family in
                group(PetContent.localized(family.name)) {
                    ForEach(family.species, id: \.id) { item in
                        let selected = store.current?.species == item.id
                        Button { store.debugSetSpecies(item.id) } label: {
                            Text(verbatim: PetContent.localized(item.name) + (item.paid ? " $" : ""))
                                .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                .padding(.horizontal, 8).frame(height: 24)
                                .background(selected ? DebugStyle.accent.opacity(0.35) : DebugStyle.card, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            // 사용자는 색을 바꿀 수 없다(분양 때 정해짐). 개발 중 색별 모습을 보려고 여기에만 둔다.
            group("색") {
                let species = store.current?.species ?? ""
                ForEach(PetContent.colors(species: species), id: \.id) { item in
                    Button { store.setColor(item.id) } label: {
                        Circle().fill(Color(nsColor: PetTint("\(species)/\(item.id)").body)).frame(width: 20, height: 20)
                            .overlay(Circle().strokeBorder(store.color == item.id ? HabitatStyle.ink : .clear, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain).help(Text(verbatim: PetContent.localized(item.name)))
                }
            }
            // 개발하며 생긴 펫 지우기. 나와 있는 펫은 다른 펫으로 바꾼 뒤에 지운다.
            group("펫 지우기", note: store.allPets.count > 1 ? nil : "지울 펫이 없어요") {
                ForEach(store.allPets.filter { $0.id != store.current?.id }) { pet in
                    pill("\(pet.name ?? "") (\(pet.stage.revealsSpecies ? PetContent.species(pet.species).map { PetContent.localized($0.name) } ?? pet.species : pet.stage.title)) 지우기", tint: DebugStyle.warn) { store.debugRemovePet(pet.id) }
                }
            }
            group("기타") {
                pill("새 알 부르기") { store.debugDoorEgg() }
                pill(store.current?.isRare == true ? "특별 무늬 끄기" : "특별 무늬 켜기") { store.debugToggleRare() }
                pill("설정 기본값으로", tint: DebugStyle.warn) { store.debugResetDefaults() }
            }
            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: $shop.debugUnlockAll) { Text(verbatim: "유료 품종 전부 산 것으로 보기") }
                Toggle(isOn: $shop.debugShowShop) { Text(verbatim: "상점 보이기 (1.0은 꺼 둠, BreedShop.enabled)") }
                Toggle(isOn: $store.debugBounds) { Text(verbatim: "경계 보기 (창 테두리와 부위별 상자)") }
            }
            .toggleStyle(.switch).controlSize(.mini)
        }
    }

    // 성장 막대: 네 단계(PetStage)를 같은 폭으로 나누고 단계 안의 진행을 채운다. 단계를 누르면 그 시작으로 옮긴다.
    private var growth: some View {
        let age = store.current?.activeSeconds ?? 0
        let stages = PetStore.stageStarts
        let index = stages.lastIndex { age >= $0.seconds } ?? 0
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: Self.clock(age)).font(.system(size: 22, weight: .semibold, design: .monospaced))
                Spacer()
                Text(verbatim: nextLabel(age: age, index: index)).foregroundStyle(store.isEggWaiting ? DebugStyle.warn : HabitatStyle.muted)
            }
            HStack(spacing: 3) {
                ForEach(stages.indices, id: \.self) { i in
                    let end = i + 1 < stages.count ? stages[i + 1].seconds : stages[i].seconds * 2
                    let fill = i < index ? 1 : i > index ? 0 : min(1, (age - stages[i].seconds) / (end - stages[i].seconds))
                    Button { store.debugSetAge(stages[i].seconds) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            GeometryReader { box in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(DebugStyle.line)
                                    Capsule().fill(i == index ? DebugStyle.accent : DebugStyle.accent.opacity(0.45)).frame(width: box.size.width * fill)
                                }
                            }
                            .frame(height: 6)
                            Text(verbatim: stages[i].name).font(.system(size: 10, weight: i == index ? .semibold : .regular))
                                .foregroundStyle(i == index ? HabitatStyle.ink : HabitatStyle.muted)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(Text(verbatim: "\(stages[i].name) 시작으로 옮기기"))
                }
            }
        }
        .padding(12)
        .background(DebugStyle.card, in: RoundedRectangle(cornerRadius: 12))
    }

    private var sleepControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: "졸음과 잠").font(.headline)
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let idle = store.sleepSimulation?.idleSeconds ?? Int(store.lastMoodIdle)
                let night = store.sleepIsNight
                let limits = store.sleepSimulation?.limits ?? (night ? PetStore.SleepLimits.night : .day)
                let power = store.sleepBattery.map { "\($0.level)% " + ($0.onPower ? "전원 연결" : "전원 미연결") } ?? "배터리 없음"
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: "최근 판정: \(store.sleepReason)")
                    Text(verbatim: "\(night ? "밤" : "낮"), 무입력 \(idle)초, \(power)")
                    Text(verbatim: "졸기 \(limits.doze)초 초과, 잠 \(limits.sleep)초 초과")
                }
            }
            if let simulation = Binding($store.sleepSimulation) {
                Toggle(isOn: simulation.night) { Text(verbatim: "밤 시간대") }
                sleepNumber("무입력 시간", unit: "초", value: simulation.idleSeconds, range: 0...1200)
                sleepNumber("배터리 잔량", unit: "%", value: simulation.batteryLevel, range: 0...100)
                Toggle(isOn: simulation.onPower) { Text(verbatim: "전원 연결") }
                Toggle(isOn: simulation.allowNaps) { Text(verbatim: "낮잠 허용") }
                DisclosureGroup {
                    let limits = simulation.wrappedValue.limits
                    sleepNumber("졸기 시작 기준", unit: "초", value: simulation.limits.doze, range: 0...(limits.sleep - 1))
                    sleepNumber("깊은 잠 기준", unit: "초", value: simulation.limits.sleep, range: (limits.doze + 1)...1199)
                    sleepNumber("낮은 배터리 기준", unit: "%", value: simulation.lowBattery, range: 0...100)
                } label: { Text(verbatim: "현재 시간대의 판정 기준 조정") }
                pill("실제 환경으로 복귀") { store.sleepSimulation = nil }
            } else {
                pill("수면 조건 조정") { store.startSleepSimulation() }
            }
        }
    }

    private func sleepNumber(_ label: String, unit: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        let bounded = Binding(get: { value.wrappedValue }, set: { value.wrappedValue = min(range.upperBound, max(range.lowerBound, $0)) })
        return HStack {
            Text(verbatim: label)
            TextField(value: bounded, format: .number) { Text(verbatim: label) }
                .labelsHidden().frame(width: 54)
            Text(verbatim: unit)
            Stepper(value: bounded, in: range) { Text(verbatim: label) }.labelsHidden()
        }
    }

    // 상태 게이지: 기분, 알, 발열, 입력 없음(졸기 기준까지 차는 링), 색, 시간대.
    private var gauges: some View {
        let idle = PetStore.idleSeconds
        let thermal = ProcessInfo.processInfo.thermalState.rawValue
        let hour = Calendar.current.component(.hour, from: Date())
        return Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow {
                tile("기분") { HStack(spacing: 6) { Circle().fill(DebugStyle.mood(store.mood)).frame(width: 8, height: 8); value(store.mood.rawValue) } }
                tile("알") { value(store.eggPhase?.rawValue ?? (store.current?.hatched == nil ? "이전 데이터" : "깸")) }
            }
            GridRow {
                tile("발열") {
                    HStack(spacing: 3) {
                        ForEach(0..<4, id: \.self) { step in
                            RoundedRectangle(cornerRadius: 1.5).fill(step <= thermal ? (thermal >= 2 ? DebugStyle.warn : DebugStyle.accent) : DebugStyle.line).frame(width: 8, height: 8)
                        }
                        value(["보통", "조금", "높음", "매우"][thermal])
                    }
                }
                // 졸기 기준(낮 180초, 밤 60초)이 지나면 링이 다 찬다.
                tile("실제 무입력") {
                    let doze: Double = hour >= 23 || hour < 6 ? 60 : 180
                    HStack(spacing: 6) {
                        ZStack {
                            Circle().stroke(DebugStyle.line, lineWidth: 2)
                            Circle().trim(from: 0, to: min(1, idle / doze)).stroke(idle > doze ? DebugStyle.mood(.sleepy) : HabitatStyle.muted, lineWidth: 2).rotationEffect(.degrees(-90))
                        }.frame(width: 11, height: 11)
                        value(Self.clock(idle, short: true))
                    }
                }
            }
            // 타이핑: 최근 1분 키 수(맥북 규칙을 맞출 때 본다)와 지금 맥북 모습. 3분 키 수가 90을 넘으면 꺼낸다.
            GridRow {
                let typing = store.debugTyping
                tile("키 1분") { value("\(typing.minute)타 (3분 \(typing.three))") }
                tile("맥북") { value(store.work.map { ["typing": "치는 중", "fast": "빨리", "thinking": "생각"][$0.rawValue] ?? $0.rawValue } ?? (typing.three >= TypingMeter.startKeys ? "곧" : "없음")) }
            }
            GridRow {
                tile("색") { HStack(spacing: 6) { Circle().fill(Color(nsColor: PetTint(store.sceneColor).body)).frame(width: 10, height: 10); value(store.color) } }
                tile("실제 시간대") { value(String(format: "%02d시", hour) + (hour >= 23 || hour < 6 ? " (밤)" : "")) }
            }
        }
    }

    private var footer: some View {
        HStack {
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(store.debugSnapshot, forType: .string)
                copied = true
                Task { try? await Task.sleep(for: .seconds(1.5)); copied = false }
            } label: {
                Label { Text(verbatim: copied ? "복사했어요" : "상태 복사") } icon: { Image(systemName: copied ? "checkmark" : "doc.on.doc") }
            }
            .buttonStyle(.plain).foregroundStyle(copied ? .green : HabitatStyle.secondary)
            Spacer()
            Text(verbatim: "⌘D 닫기, 개발 빌드와 TestFlight 전용").font(.system(size: 11)).foregroundStyle(HabitatStyle.muted)
        }
        .padding(.horizontal, 14).frame(height: 36)
    }

    // 이름표 붙은 묶음. 버튼이 폭을 넘으면 다음 줄로 넘긴다(FlowRow).
    private func issueMockItem(_ item: String, days: Int?, kind: String, count: Int, version: String?) {
        let name = giftName.isEmpty ? nil : [AppLanguage.running.rawValue: giftName]
        let description = itemDescription.isEmpty ? nil : [AppLanguage.running.rawValue: itemDescription]
        Task {
            if issuingCode {
                let gift = PetGift(id: UUID().uuidString, item: item, sentAt: Date(), days: days, message: nil,
                                   kind: kind, count: count, name: name, description: description, minVersion: version)
                let code = await PetGifts.Mock.shared.issueCode(gift)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(code, forType: .string)
                giftNotice = "프로모션 코드를 복사했어요"
            } else {
                await PetGifts.Mock.shared.add(item: item, days: days, minVersion: version, message: nil, kind: kind, count: count,
                                               name: name, description: description)
                giftNotice = "보냄, 확인하면 나와요"
            }
        }
    }

    private func group(_ title: String, note: String? = nil, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(verbatim: title).font(.system(size: 11, weight: .semibold)).foregroundStyle(HabitatStyle.secondary)
                if let note { Text(verbatim: note).font(.system(size: 10, design: .monospaced)).foregroundStyle(DebugStyle.warn) }
            }
            FlowRow(spacing: 6) { content() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // 한 줄짜리 상태 칸: 왼쪽에 이름, 오른쪽에 값.
    private func tile(_ label: String, @ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 8) {
            Text(verbatim: label).font(.system(size: 11)).foregroundStyle(HabitatStyle.muted)
            Spacer(minLength: 4)
            content()
        }
        .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 32)
        .background(DebugStyle.card, in: RoundedRectangle(cornerRadius: 8))
    }

    private func value(_ text: String) -> some View {
        Text(verbatim: text).font(.system(size: 12, weight: .medium, design: .monospaced)).lineLimit(1)
    }

    private func chip(_ text: String, color: Color) -> some View {
        Text(verbatim: text).font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(color)
            .padding(.horizontal, 6).frame(height: 18).background(color.opacity(0.14), in: Capsule())
    }

    // 꼬리 상태는 저장소 밖(장면)에 있어서, 바꾼 뒤 화면들이 다시 그리도록 알린다.
    private func refreshSoon() {
        for delay in [0.05, 0.5, 2.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { store.objectWillChange.send() }
        }
    }

    private func pill(_ title: String, tint: Color = HabitatStyle.ink, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title).foregroundStyle(tint).padding(.horizontal, 10).frame(height: 24)
                .background(Capsule().fill(DebugStyle.card).strokeBorder(DebugStyle.line))
        }
        .buttonStyle(.plain).disabled(disabled).opacity(disabled ? 0.4 : 1)
    }

    private func nextLabel(age: Double, index: Int) -> String {
        if store.isEggWaiting { return "누르면 부화" }
        guard index + 1 < PetStore.stageStarts.count else { return "다 자람" }
        let next = PetStore.stageStarts[index + 1]
        return "\(next.name)까지 \(Self.clock(next.seconds - age, short: true))"
    }

    static func clock(_ seconds: Double, short: Bool = false) -> String {
        let s = Int(max(0, seconds))
        if short { return s >= 3600 ? "\(s / 3600)시간 \(s / 60 % 60)분" : "\(s / 60)분 \(s % 60)초" }
        return String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
    }
}

#Preview("디버그 패널") { DebugPanelView().environmentObject(PetStore(startTimer: false)) }
// 칩을 가로로 늘어놓다가 폭이 차면 다음 줄로 넘긴다(디버그 창의 이름표 묶음).
struct FlowRow: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 340
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += row + spacing; row = 0 }
            x += size.width + spacing; row = max(row, size.height)
        }
        return CGSize(width: width, height: y + row)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += row + spacing; row = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing; row = max(row, size.height)
        }
    }
}

