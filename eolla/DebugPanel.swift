import SwiftUI
import AppKit
import Combine
import StoreKit

// 디버그 창을 열 수 있는지. Xcode 개발 빌드는 늘 열리고, TestFlight로 설치한 앱은 개발자만 아는 동작을 한 번 해야 열린다
// (설정의 버전 글자를 Option을 누른 채 7번 클릭). TestFlight는 다른 테스터와도 나누므로 설치 경로만으로는 열지 않는다(사용자 결정, 2026-11-14).
// App Store판은 이 동작을 해도 열리지 않는다. TestFlight와 App Store는 같은 Release 실행 파일이라,
// 앱 영수증의 종류(ProductionSandbox)와 App Store가 서명한 앱 거래 정보(AppTransaction)의 환경으로 가린다.
// 검증에 실패하거나 확인하지 못하면 닫힌 채로 둔다.
@MainActor
final class DebugAccess: ObservableObject {
    static let shared = DebugAccess()
    #if DEBUG
    @Published private(set) var allowed = true
    #else
    @Published private(set) var allowed = false
    #endif
    // TestFlight로 설치한 앱인지. 이때만 설정의 버전 글자로 디버그 창을 연다.
    @Published private(set) var testFlight = false
    private static let unlockedKey = "debug.unlocked"

    func check() async {
        #if !DEBUG
        var sandbox = Self.receiptIsTestFlight
        if !sandbox, case .verified(let transaction)? = try? await AppTransaction.shared {
            sandbox = transaction.environment == .sandbox
        }
        guard sandbox else { return }
        testFlight = true
        allowed = UserDefaults.standard.bool(forKey: Self.unlockedKey)
        #endif
    }

    var canUnlock: Bool { testFlight && !allowed }

    // Mac 앱의 App Store 영수증에는 받은 경로가 적혀 있다. TestFlight는 "ProductionSandbox", App Store는 "Production"이다.
    // macOS TestFlight에서 AppTransaction 환경이 sandbox로 오지 않아(빌드 17에서 확인) 영수증을 먼저 본다.
    private static var receiptIsTestFlight: Bool {
        guard let url = Bundle.main.appStoreReceiptURL, let data = try? Data(contentsOf: url) else { return false }
        return data.range(of: Data("ProductionSandbox".utf8)) != nil
    }

    // 이 Mac에서 디버그 창을 연다. 다음 실행에도 열린 채로 남는다.
    func unlock() {
        guard testFlight else { return }
        UserDefaults.standard.set(true, forKey: Self.unlockedKey)
        allowed = true
    }
}

// Cmd+D로 여닫는 디버그 패널. 개발 빌드와 TestFlight에서만 열리고(DebugAccess), 화면 문구는 번역하지 않는다(verbatim).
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
        case .shy: Color(red: 0.8, green: 0.7, blue: 1)
        }
    }
}

struct DebugPanelView: View {
    @EnvironmentObject private var store: PetStore
    @AppStorage("debug.open.time") private var timeOpen = true
    @AppStorage("debug.open.play") private var playOpen = true
    @AppStorage("debug.open.view") private var viewOpen = false
    @AppStorage("debug.open.admin") private var adminOpen = true
    @ObservedObject private var shop = BreedShop.shared
    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(DebugStyle.line).frame(height: 1)
            if store.current == nil {
                Text(verbatim: "분양받은 친구가 없어요").foregroundStyle(HabitatStyle.muted).padding(24)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            VStack(alignment: .leading, spacing: 14) {
                                growth
                                gauges
                            }
                        }
                        fold("관리자", isOpen: $adminOpen, note: "개발 빌드와 TestFlight에서만 열려요") { adminControls }
                        fold("시간", isOpen: $timeOpen, note: "실제 기록이 바뀌어요") { timeControls }
                        fold("바로 재생", isOpen: $playOpen) { playControls }
                        fold("보기", isOpen: $viewOpen) { viewControls }
                    }
                    .padding(14)
                }
            }
            Rectangle().fill(DebugStyle.line).frame(height: 1)
            footer
        }
        .frame(width: 380, height: 560)
        .font(.system(size: 12))
        .foregroundStyle(HabitatStyle.ink)
        .background { HabitatSurface() }
        .preferredColorScheme(.dark)
        .onAppear { DebugPanelState.shared.isOpen = true; store.debugLive = true }
        .onDisappear { DebugPanelState.shared.isOpen = false; store.debugBounds = false; store.debugLive = false }
    }

    // 머리: 작은 실시간 미리보기, 이름, 종과 특별 무늬, 실행 중 표시.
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
        .padding(14)
    }

    // 성장 막대: 다섯 단계를 같은 폭으로 나누고 단계 안의 진행을 채운다. 단계를 누르면 그 시작으로 옮긴다.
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
                tile("입력 없음") {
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
                tile("맥북") { value(store.work.map { ["typing": "치는 중", "fast": "빨리", "thinking": "생각", "stretch": "기지개"][$0.rawValue] ?? $0.rawValue } ?? (typing.three >= TypingMeter.startKeys ? "곧" : "없음")) }
            }
            GridRow {
                tile("색") { HStack(spacing: 6) { Circle().fill(Color(nsColor: PetTint(store.sceneColor).body)).frame(width: 10, height: 10); value(store.color) } }
                tile("시간대") { value(String(format: "%02d시", hour) + (hour >= 23 || hour < 6 ? " (밤)" : "")) }
            }
        }
    }

    private var timeControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ForEach([("+1분", 60.0), ("+10분", 600), ("+1시간", 3600), ("+6시간", 21600)], id: \.0) { item in
                    pill(item.0) { store.debugAdvance(item.1) }
                }
            }
            HStack(spacing: 6) {
                pill("알 30분 (부화 대기)", tint: DebugStyle.warn) { store.debugSetAge(PetRecord.hatchSeconds, hatched: false) }
                Spacer()
                pill("원래대로", disabled: store.debugBackup == nil) { store.debugRestore() }
            }
        }
    }

    private var playControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                pill(store.isEggWaiting ? "부화" : "인사") { store.greet() }
                pill("반짝임") { store.debugCelebrate() }
                pill(store.isNapping ? "낮잠 깨우기" : "낮잠 재우기") { store.debugNap() }
            }
            // 꼬리: 세게 흔들지 않아도 떨어뜨리고, 1분을 기다리지 않고 바로 다시 자라게 한다. 도마뱀만 꼬리가 떨어진다.
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                HStack(spacing: 6) {
                    pill("꼬리 떨어뜨리기", disabled: PetSceneController.tailIsGone || !PetSceneController.shedsTail(store.modelID)) { PetSceneController.debugDropTail(); refreshSoon() }
                    pill("꼬리 다시 자라기", disabled: !PetSceneController.tailIsGone) { PetSceneController.debugRegrowTail(); refreshSoon() }
                    Text(verbatim: PetSceneController.tailIsGone ? "꼬리 없음" : "꼬리 있음").font(.system(size: 10, design: .monospaced)).foregroundStyle(PetSceneController.tailIsGone ? DebugStyle.warn : HabitatStyle.muted)
                }
            }
            // 기분이 아홉 가지라 한 줄에 다 들어가지 않아 다섯 칸씩 나눈다.
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), alignment: .leading, spacing: 6) {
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
            HStack(spacing: 6) {
                ForEach(PetWork.allCases, id: \.self) { work in
                    pill(["typing": "맥북 치기", "fast": "빨리", "thinking": "생각", "stretch": "기지개"][work.rawValue] ?? work.rawValue,
                         tint: store.debugWork == work ? DebugStyle.accent : HabitatStyle.ink) { store.debugWork = work }
                }
                pill("규칙대로", disabled: store.debugWork == nil) { store.debugWork = nil }
            }
            HStack(spacing: 6) {
                pill("메뉴 막대 폴짝") { store.debugHop() }
                pill("쓰다듬기") { store.debugPet() }
                pill("잠금 해제") { store.welcomeBack() }
                Spacer()
            }
            // 배터리: 실제 값 대신 흉내 낸다. 25초 뒤 실제 배터리 읽기로 돌아간다.
            HStack(spacing: 6) {
                pill("배터리 10%") { store.debugBattery(level: 10, onPower: false) }
                pill("충전 연결") { store.debugBattery(level: 10, onPower: true) }
                pill("배터리 80%") { store.debugBattery(level: 80, onPower: false) }
                Spacer()
            }
            // 바깥 날씨: 실제 날씨 대신 골라 본다. 다음 날씨 받기(30분마다)가 오면 실제 날씨로 돌아간다.
            HStack(spacing: 6) {
                pill("낯선 곳") { store.debugShy() }
                pill("맑음") { store.debugWeather(nil) }
                ForEach(PetWeather.allCases, id: \.self) { weather in
                    pill(["rain": "비", "snow": "눈", "cold": "추움", "hot": "더움"][weather.rawValue] ?? weather.rawValue,
                         tint: store.weather == weather ? DebugStyle.accent : HabitatStyle.ink) { store.debugWeather(weather) }
                }
            }
            // 위치 권한: 설정 화면의 권한 안내(대기, 거절, 받기 실패)를 실제 권한을 바꾸지 않고 본다. 날씨와 익숙한 곳을 켠 뒤에 쓴다.
            HStack(spacing: 6) {
                pill("권한 대기") { store.debugLocation(.asking) }
                pill("권한 거절") { store.debugLocation(.denied) }
                pill("받기 실패") { store.debugLocation(.failed) }
                pill("권한 허용") { store.debugLocation(.ready) }
            }
            // 먹이: 이 펫의 종족이 먹는 음식을 바로 준다. 배부름은 10분 안 간식 횟수이고 비우면 바로 다시 먹는다.
            HStack(spacing: 6) {
                ForEach(store.foods(.snack) + store.foods(.drink)) { food in
                    pill(food.localizedName) { store.feed(food.id) }
                }
            }
            // 돌봄 게이지: 값을 바로 맞춰 게이지, 상태 한 줄(20% 이하), 알림 조건을 본다.
            HStack(spacing: 6) {
                Text(verbatim: "포만감").font(.system(size: 11, design: .monospaced)).foregroundStyle(HabitatStyle.muted)
                ForEach([100, 50, 15, 0], id: \.self) { level in
                    pill("\(level)", tint: store.fullnessPercent == level ? DebugStyle.accent : HabitatStyle.ink) { store.debugCare(fullness: level) }
                }
                Text(verbatim: "수분").font(.system(size: 11, design: .monospaced)).foregroundStyle(HabitatStyle.muted)
                ForEach([100, 50, 15, 0], id: \.self) { level in
                    pill("\(level)", tint: store.hydrationPercent == level ? DebugStyle.accent : HabitatStyle.ink) { store.debugCare(hydration: level) }
                }
            }
            // 돌봄 알림: 바로 보내기는 조건을 건너뛰고, 규칙대로는 실제 확인 경로(설정, 잠, 간격)를 그대로 탄다.
            HStack(spacing: 6) {
                pill("알림: 간식") { store.debugNotify(hunger: true, thirst: false) }
                pill("알림: 물") { store.debugNotify(hunger: false, thirst: true) }
                pill("알림: 둘 다") { store.debugNotify(hunger: true, thirst: true) }
                pill("규칙대로", tint: DebugStyle.warn) { store.debugCareDue() }
                Text(verbatim: store.debugNotice).font(.system(size: 10, design: .monospaced)).foregroundStyle(HabitatStyle.muted)
            }
            // 함께한 시간 문구와 기본 설정.
            HStack(spacing: 6) {
                pill("만남 +1시간") { store.debugMeetEarlier(3600) }
                pill("만남 +1일") { store.debugMeetEarlier(86400) }
                pill("설정 기본값으로") { store.debugResetDefaults() }
                Spacer()
            }
            // 관리 화면에 보이는 상태 한 줄.
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                Text(verbatim: "상태: \(store.statusLine)").font(.system(size: 11, design: .monospaced)).foregroundStyle(HabitatStyle.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 6) {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(verbatim: "간식 \(store.debugSnackCount)/\(PetStore.fullLimit)").font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(store.debugSnackCount >= PetStore.fullLimit ? DebugStyle.warn : HabitatStyle.muted)
                }
                pill("배부름 비우기") { store.debugResetFull() }
                Spacer()
            }
        }
    }

    // 관리자: 원하는 종(유료 포함)을 바로 고르고, 문 앞 알을 부르고, 특별 무늬와 유료 품종 잠금, 성장 멈춤을 바꾼다.
    // 색과 단계는 "보기"의 색 단추와 위 성장 막대로 바꾼다. 일반 사용자 빌드(Release)에는 이 창이 없다.
    private var adminControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 숨긴 개발자 전용 종족(바다거북)도 여기서는 고를 수 있다.
            ForEach(PetContent.allFamilies, id: \.id) { family in
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: PetContent.localized(family.name)).font(.system(size: 11, weight: .semibold)).foregroundStyle(HabitatStyle.muted)
                    FlowRow(spacing: 6) {
                        ForEach(family.species, id: \.id) { item in
                            let selected = store.current?.species == item.id
                            Button { store.debugSetSpecies(item.id) } label: {
                                Text(verbatim: PetContent.localized(item.name) + (item.paid ? " $" : ""))
                                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .background(selected ? DebugStyle.accent.opacity(0.35) : DebugStyle.card, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            HStack(spacing: 6) {
                pill("문 앞 알 부르기") { store.debugDoorEgg() }
                pill(store.current?.isRare == true ? "특별 무늬 끄기" : "특별 무늬 켜기") { store.debugToggleRare() }
            }
            Toggle(isOn: $shop.debugUnlockAll) { Text(verbatim: "유료 품종 전부 산 것으로 보기") }
                .toggleStyle(.switch).controlSize(.mini)
            Toggle(isOn: $store.debugHoldGrowth) { Text(verbatim: "성장 멈춤 (지금 단계에 머물기)") }
                .toggleStyle(.switch).controlSize(.mini)
        }
    }

    private var viewControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 사용자는 색을 바꿀 수 없다(분양 때 정해짐). 개발 중 색별 모습을 보려고 여기에만 둔다.
            HStack(spacing: 6) {
                // 지금 종의 색들(털색과 판타지 색).
                let species = store.current?.species ?? ""
                ForEach(PetContent.colors(species: species), id: \.id) { item in
                    Button { store.setColor(item.id) } label: {
                        Circle().fill(Color(nsColor: PetTint("\(species)/\(item.id)").body)).frame(width: 18, height: 18)
                            .overlay(Circle().strokeBorder(store.color == item.id ? HabitatStyle.ink : .clear, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain).help(Text(verbatim: PetContent.localized(item.name)))
                }
            }
            boundsToggle
        }
    }

    private var boundsToggle: some View {
        Toggle(isOn: $store.debugBounds) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "경계 보기")
                Text(verbatim: "바탕화면 창 테두리(빨간 점선)와 부위별 상자").font(.system(size: 11)).foregroundStyle(HabitatStyle.muted)
            }
        }
        .toggleStyle(.switch).controlSize(.small)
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

    // 접는 구역. 열고 닫은 상태는 다음에도 기억한다.
    private func fold(_ title: String, isOpen: Binding<Bool>, note: String? = nil, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.easeOut(duration: 0.15)) { isOpen.wrappedValue.toggle() } } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).rotationEffect(.degrees(isOpen.wrappedValue ? 90 : 0))
                    Text(verbatim: title).font(.system(size: 11, weight: .semibold))
                    if let note { Text(verbatim: note).font(.system(size: 10)).foregroundStyle(DebugStyle.warn) }
                    Spacer()
                }
                .foregroundStyle(HabitatStyle.secondary).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if isOpen.wrappedValue { content() }
        }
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
// 칩을 가로로 늘어놓다가 폭이 차면 다음 줄로 넘긴다(관리자 칸의 종 목록).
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

