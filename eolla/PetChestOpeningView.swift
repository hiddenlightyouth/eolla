import AppKit
import SceneKit
import SwiftUI

// 보물상자 여는 연출(EOLLA-295, docs/feature-chests.md). 관리 창 전체를 덮는다(VillageChestLayer).
// 축구 게임의 카드 팩처럼 두근거리게 연다(사용자 요청, 2026-12-05):
// 화면에는 상자, 펫, 품종 이름, 버튼만 둔다. 설명 글과 태그는 두지 않는다(사용자 의견, 2026-12-05). 확률은 아이템 칸의 설명 창(PetItemTooltip)에 있다.
// 1. 준비: 상자만 떠 있다. 상자를 누르거나 Return으로 연다. 왼쪽 위 닫기와 Esc로 닫는다.
// 2. 모으기(약 0.7초): 상자가 두 번 점점 세게 흔들리고 빛 알갱이가 상자로 모인다. 금빛 특별 무늬가 나오면 두 번째 흔들림에서 빛이 금색으로 바뀐다.
// 3. 터짐: 뚜껑이 열리며 화면이 번쩍이고, 상자 입구에서 부드러운 빛이 위로 퍼지며 알갱이가 터진다.
// 4. 등장(축구 게임의 선수 입장처럼, 사용자 요청 2026-12-05): 다 자란 펫이 상자 속 빛에서 나와 화면 가운데로 곧게 달려오며 커진다.
//    폴짝 뛰거나(체스 말 같다), 비스듬히 달리거나, 반원을 그리면(너무 길다) 어색하다는 의견으로 곧게 달린다. 발밑에 그림자와 먼지가 따라온다.
//    앞에 와서 멈춰 앉으면 화면이 살짝 흔들리고 품종 이름이 나온다. 금빛이면 이름이 금색이고 둘레에 금빛 별이 반짝인다.
// 5. 공개: 버튼이 붙는다. 받은 것은 알이고 성장 중 자리에서 기다린다.
// 누를 때 상자를 실제로 연다(PetStore.openChest). 결과는 먼저 정해지고 연출은 그 결과를 차례로 보여 준다. 도중에 앱을 꺼도 알은 남는다.
// 전체가 2.6초쯤이라 건너뛰기는 두지 않는다(사용자 결정, 2026-12-05). 움직임 줄이기에서는 흔들림, 빛, 알갱이, 달리기 없이 짧게 차례로 보인다.
struct PetChestOpeningView: View {
    @EnvironmentObject private var store: PetStore
    let item: PetConsumable
    var grantID: String? = nil
    var grantedName: String? = nil
    let onClose: () -> Void

    private enum Phase { case ready, opening, revealed }
    @State private var phase: Phase = .ready
    @State private var start = Date()
    @State private var pet: PetRecord?
    @State private var failure: PetChestBlock?
    // 공개 뒤 알갱이가 다 떨어지면 매 프레임 그리기를 멈춘다.
    @State private var settled = false
    @State private var sequence: Task<Void, Never>?
    #if DEBUG
    // 화면 밖 캡처(scripts/render)용: 이 결과를 누른 뒤 time초 시점으로 멈춰 그린다.
    var demo: (pet: PetRecord, time: Double)? = nil
    #endif

    private var chest: PetChest { item.chest ?? PetChest(pool: []) }
    private var calm: Bool { store.reducedMotion }
    private var golden: Bool { pet?.isRare == true }
    // 시간표(누른 뒤 초). 움직임 줄이기에서는 짧게 줄인다.
    private var burstAt: Double { calm ? 0.5 : 0.72 }
    // 펫이 달려 나오기 시작하는 때, 멈춰 서는 때, 버튼이 붙는 때.
    private var walkAt: Double { burstAt + (calm ? 0.3 : 0.25) }
    private var runTime: Double { calm ? 0.3 : 1.05 }
    private var landAt: Double { walkAt + runTime }
    private var revealAt: Double { landAt + (calm ? 0.2 : 0.6) }
    // 달려오는 동안의 크기. 상자 입구에서 작게 나와 화면 앞까지 오면 조금 크게 섰다가 1로 자리 잡는다.
    private static let farScale = 0.24
    private static let nearScale = 1.08
    // 발이 땅을 차는 간격(먼지와 진동).
    private static let stepTime = 0.13
    // 펫 장면의 크기와 그 안에서 발이 오는 높이(위에서부터 비율). 카메라가 모델마다 정해진 크기라 펫은 장면 높이의 절반쯤이다.
    // 발 높이는 종마다 0.8에서 0.9 사이라 가운데 값을 쓴다(장면의 그림자는 정확한 발밑에 그려진다).
    private static let petFrame = CGSize(width: 680, height: 572)
    private static let feetAt = 0.85

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let center = CGPoint(x: size.width / 2, y: size.height * 0.42)
            TimelineView(.animation(minimumInterval: 1 / 60, paused: phase == .ready ? calm : (phase == .revealed && settled && !golden))) { timeline in
                let t = phase == .ready ? 0 : timeline.date.timeIntervalSince(start)
                let idle = timeline.date.timeIntervalSinceReferenceDate
                ZStack {
                    backdrop(t)
                    if !calm { effects(t, center: center, size: size) }
                    if phase == .ready || t < burstAt + 0.6 {
                        chestStage(t, idle: idle).position(center)
                    }
                    if phase != .ready, let pet, t >= walkAt {
                        walkout(pet, t: t, center: center)
                    }
                    flash(t)
                }
                .offset(x: quake(t), y: quake(t + 0.37) * 0.6)
            }
            ZStack {
                VStack(spacing: 0) {
                    Spacer()
                    controls.padding(.bottom, 34)
                }
                .frame(width: size.width)
                if phase == .ready {
                    // 다른 화면(PetPage)의 닫기와 같은 자리와 모양이다.
                    Button(action: close) {
                        Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).foregroundStyle(HabitatStyle.ink)
                            .frame(width: 40, height: 40).contentShape(Circle())
                    }
                    .buttonStyle(.plain).petPointer().petGlass(in: Circle())
                    .help("닫기").accessibilityLabel("닫기")
                    .position(x: 60, y: 40)
                }
            }
        }
        .foregroundStyle(HabitatStyle.ink)
        .contentShape(Rectangle())
        // 뒤의 화면이 눌리지 않게 막는다.
        .onTapGesture {}
        .background {
            // Esc: 준비와 공개에서는 닫는다. 여는 중(2.6초쯤)에는 받지 않는다.
            Button { if phase != .opening { close() } } label: { EmptyView() }
                .buttonStyle(.plain).keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true)
        }
        .onDisappear { sequence?.cancel() }
        #if DEBUG
        .onAppear {
            guard let demo else { return }
            pet = demo.pet
            start = Date().addingTimeInterval(-demo.time)
            phase = demo.time >= revealAt ? .revealed : .opening
        }
        #endif
        .accessibilityAddTraits(.isModal)
    }

    // MARK: - 머리와 아래 버튼

    @ViewBuilder private var controls: some View {
        switch phase {
        case .ready: readyControls
        case .opening: EmptyView()
        case .revealed: revealedControls
        }
    }

    // 준비 화면은 상자만 둔다. 드물게 연 순간 열 수 없게 되면(다른 Mac에서 알을 받음 등) 까닭만 적는다.
    @ViewBuilder private var readyControls: some View {
        if let failure {
            Text(verbatim: failure.message).petFont(13, .semibold).foregroundStyle(HabitatStyle.gold)
                .multilineTextAlignment(.center).frame(maxWidth: 420)
                .padding(.horizontal, 24)
        }
    }

    private var revealedControls: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                if let pet, store.canBringOut(pet.id) {
                    Button {
                        store.bringOut(id: pet.id, source: "chest")
                        close()
                    } label: {
                        Text("바로 사용하기").petFont(13, .semibold).padding(.horizontal, 18).frame(height: 38).contentShape(Capsule())
                    }
                    .buttonStyle(.plain).petPointer().petGlass(in: Capsule())
                    .accessibilityHint(Text("지금 펫은 쉬러 가고 이 알이 바탕화면에 나와요"))
                }
                PetPrimaryButton(title: "확인", height: 38, action: close)
                    .frame(width: 120)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 24)
        .transition(.opacity)
    }

    // MARK: - 진행

    private func open() {
        switch store.openChest(item.id, grantID: grantID) {
        case .failure(let block):
            failure = block
            AccessibilityNotification.Announcement(block.message).post()
        case .success(let record):
            failure = nil
            pet = record
            settled = false
            start = Date()
            phase = .opening
            AccessibilityNotification.Announcement(String(localized: "보물상자를 여는 중이에요")).post()
            run()
        }
    }

    // 흔들림과 단서마다 손에 닿는 진동(포스 터치 트랙패드)을 주고, 끝나면 공개한다.
    private func run() {
        sequence?.cancel()
        var beats: [(Double, NSHapticFeedbackManager.FeedbackPattern)] = []
        if !calm {
            beats += [(0, .alignment), (0.48, .generic)]
        }
        beats.append((burstAt, .levelChange))
        // 가까워진 발소리 몇 번, 멈춰 앉을 때 한 번.
        if !calm { for time in stride(from: walkAt + 0.5, to: landAt - 0.05, by: Self.stepTime * 2) { beats.append((time, .generic)) } }
        beats.append((landAt, .levelChange))
        let reveal = revealAt
        let origin = start
        sequence = Task { @MainActor in
            for (time, pattern) in beats {
                let wait = time - Date().timeIntervalSince(origin)
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                if Task.isCancelled { return }
                NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
            }
            let wait = reveal - Date().timeIntervalSince(origin)
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            if Task.isCancelled { return }
            showResult()
        }
    }

    private func showResult() {
        withAnimation(calm ? nil : .easeOut(duration: 0.25)) { phase = .revealed }
        if let pet {
            let name = PetContent.species(pet.species).map { PetContent.localized($0.name) } ?? pet.species
            var line = String(localized: "\(name) 알을 얻었어요")
            if pet.isRare { line += ". " + String(localized: "금빛 특별 무늬") }
            AccessibilityNotification.Announcement(line).post()
        }
        sequence = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { settled = true }
        }
    }

    private func close() {
        sequence?.cancel()
        onClose()
    }

    // MARK: - 그림

    private static let goldNS = NSColor(srgbRed: 1, green: 0.84, blue: 0.36, alpha: 1)

    // 지금 빛 색. 금빛 특별 무늬가 나오면 두 번째 흔들림부터 금색으로 바뀐다.
    private func glowColor(_ t: Double) -> Color {
        let base = PetOutfits.color(chest.color("glow"))
        guard golden, phase != .ready else { return Color(nsColor: base) }
        let mix = min(1, max(0, (t - burstAt * 0.45) / (burstAt * 0.4)))
        return Color(nsColor: base.blended(withFraction: mix, of: Self.goldNS) ?? base)
    }

    // 빛 세기(0에서 1). 모으는 동안 커지고 터질 때 가장 밝았다가 조금 가라앉는다.
    private func glow(_ t: Double) -> Double {
        switch phase {
        case .ready: return 0.18
        case .revealed: return 0.55
        case .opening:
            if t < burstAt { return 0.18 + 0.82 * pow(t / burstAt, 1.6) }
            return max(0.55, 1 - (t - burstAt) * 0.3)
        }
    }

    private func backdrop(_ t: Double) -> some View {
        ZStack {
            Color.black.opacity(0.9)
            RadialGradient(colors: [glowColor(t).opacity(0.42 * glow(t)), .clear], center: UnitPoint(x: 0.5, y: 0.42), startRadius: 10, endRadius: 520)
        }
        .ignoresSafeArea()
    }

    // 흔들림 크기(점). 두 번 점점 세고 빠르게 흔들고 사이에 잠깐 멈춘다.
    private func shake(_ t: Double) -> Double {
        guard phase == .opening, !calm, t < burstAt else { return 0 }
        let bursts: [(Double, Double, Double, Double)] = [(0, 0.22, 3, 40), (0.29, burstAt - 0.08, golden ? 8 : 6, 62)]
        for (from, to, amp, speed) in bursts where t >= from && t < to {
            let local = (t - from) / (to - from)
            // 점점 세지다가 터지기 직전에 가장 크다.
            return amp * sin(local * .pi) * sin(t * speed)
        }
        return 0
    }

    private func chestStage(_ t: Double, idle: Double) -> some View {
        let wobble = shake(t)
        let bob = phase == .ready && !calm ? sin(idle * 2.2) * 6 : 0
        let lift = phase == .opening && t < burstAt ? -min(1, t / burstAt) * 10 : 0
        let opened = phase == .opening && t >= burstAt
        // 열리면 반동으로 살짝 눌렸다가, 펫이 나오는 동안 빛 속으로 사라진다.
        let since = t - burstAt
        let recoil = opened ? 1 - 0.06 * sin(min(1, since / 0.25) * .pi) : 1 + (phase == .opening ? min(1, t / burstAt) * 0.04 : 0)
        let crack = !calm && phase == .opening ? min(1, max(0, (t - 0.12) / 0.36)) : 0
        let fade = opened ? max(0, 1 - max(0, since - 0.15) / 0.45) : 1
        return Button(action: { if phase == .ready { open() } }) {
            PetChestSceneView(chest: chest, opened: opened, crack: crack, glow: glow(t), glowColor: NSColor(glowColor(t)), calm: calm)
                .frame(width: 380, height: 340)
                .contentShape(Rectangle())
        }
        .buttonStyle(ChestPressStyle(calm: calm))
        .pointerStyle(phase == .ready ? .link : nil)
        .keyboardShortcut(.defaultAction)
        .offset(x: wobble, y: bob + lift)
        .rotationEffect(.degrees(wobble * 0.35))
        .scaleEffect(recoil)
        .opacity(fade)
        .accessibilityLabel(Text("\(grantedName ?? PetContent.localized(item.name)) 열기"))
        .accessibilityHint(Text("누르면 보물상자를 열어요"))
        .accessibilityHidden(phase != .ready)
    }

    // 빛과 알갱이. 움직임 줄이기에서는 그리지 않는다. 더하기 섞기(plusLighter)라 겹치면 밝아진다.
    // 빛은 모두 흐리게(blur) 그려 경계선이 보이지 않게 한다. 둥근 빛 기둥과 빠르게 도는 빛줄기는 가짜 같아 뺐다(사용자 의견, 2026-12-05).
    private func effects(_ t: Double, center: CGPoint, size: CGSize) -> some View {
        let color = glowColor(t)
        let level = glow(t)
        let opened = phase != .ready && t >= burstAt
        let since = t - burstAt
        let mouth = CGPoint(x: center.x, y: center.y - 10)
        let floor = petFeet(center, scale: Self.nearScale)
        return ZStack {
            // 부드러운 빛: 상자 입구에서 위로 퍼지는 빛, 입구의 빛 덩이, 펫이 설 바닥의 둥근 조명.
            Canvas { context, _ in
                context.blendMode = .plusLighter
                context.addFilter(.blur(radius: 28))
                // 모으는 동안 상자 둘레가 차오르듯 밝아진다.
                if phase == .opening, t < burstAt {
                    let r = 70 + 50 * level
                    context.fill(Path(ellipseIn: CGRect(x: mouth.x - r, y: mouth.y - r * 0.8, width: r * 2, height: r * 1.6)), with: .color(color.opacity(0.35 * level)))
                }
                if opened {
                    let rise = min(1, since / 0.35)
                    let settle = phase == .revealed ? 0.45 : max(0.45, 1 - max(0, since - 0.4) * 0.5)
                    // 위로 넓어지는 빛. 위쪽은 화면 끝에서 옅어진다.
                    var cone = Path()
                    cone.move(to: CGPoint(x: mouth.x - 60, y: mouth.y))
                    cone.addLine(to: CGPoint(x: mouth.x + 60, y: mouth.y))
                    cone.addLine(to: CGPoint(x: mouth.x + 60 + 220 * rise, y: mouth.y - size.height * rise))
                    cone.addLine(to: CGPoint(x: mouth.x - 60 - 220 * rise, y: mouth.y - size.height * rise))
                    cone.closeSubpath()
                    context.fill(cone, with: .linearGradient(Gradient(colors: [color.opacity(0.55 * settle), .clear]),
                                                             startPoint: mouth, endPoint: CGPoint(x: mouth.x, y: mouth.y - size.height * 0.8)))
                    let r = 110 * (0.6 + 0.4 * rise)
                    context.fill(Path(ellipseIn: CGRect(x: mouth.x - r, y: mouth.y - r * 0.55, width: r * 2, height: r * 1.1)), with: .color(color.opacity(0.6 * settle)))
                }
                // 펫이 달려와 설 바닥의 둥근 조명. 펫이 다가올수록 밝아진다.
                if t >= walkAt {
                    let on = min(1, (t - walkAt) / max(0.01, runTime))
                    let w = 300.0, h = 70.0
                    context.fill(Path(ellipseIn: CGRect(x: center.x - w / 2, y: floor - h / 2, width: w, height: h)), with: .color(color.opacity(0.32 * on)))
                }
            }
            // 발밑 먼지. 흐리게 그려 동그라미가 보이지 않게 한다.
            Canvas { context, _ in
                context.addFilter(.blur(radius: 5))
                // 달려오는 동안 발이 땅을 찰 때마다 왼발 오른발 자리에 먼지가 피고, 멈춰 앉을 때 조금 더 크게 핀다.
                if t >= walkAt {
                    var step = 1
                    while walkAt + Double(step) * Self.stepTime < min(t, landAt) {
                        let at = walkAt + Double(step) * Self.stepTime
                        let ago = t - at
                        if ago < 0.5 {
                            let scale = self.runScale(at)
                            let side: Double = step % 2 == 0 ? -1 : 1
                            Self.dust(&context, at: CGPoint(x: center.x + side * 34 * scale, y: self.petFeet(center, scale: scale)), since: ago, scale: scale * 0.55)
                        }
                        step += 1
                    }
                    let land = t - landAt
                    if land > 0, land < 0.6 {
                        Self.dust(&context, at: CGPoint(x: center.x, y: floor), since: land, scale: 1.2)
                    }
                }
            }
            Canvas { context, _ in
                context.blendMode = .plusLighter
                // 천천히 도는 옅은 빛살. 터질 때 잠깐 밝고, 펫이 서면 거의 사라진다.
                if phase != .ready, t > 0.5 {
                    let rays = 12
                    let reach = max(size.width, size.height)
                    let strength = opened ? max(0.25, 1 - since * 0.6) : min(1, (t - 0.5) / 0.8) * 0.6
                    let alpha = 0.09 * level * (phase == .revealed ? 0.25 : strength)
                    for index in 0..<rays {
                        let angle = t * 0.12 + Double(index) / Double(rays) * 2 * .pi
                        var path = Path()
                        path.move(to: mouth)
                        path.addLine(to: CGPoint(x: mouth.x + cos(angle - 0.05) * reach, y: mouth.y + sin(angle - 0.05) * reach))
                        path.addLine(to: CGPoint(x: mouth.x + cos(angle + 0.05) * reach, y: mouth.y + sin(angle + 0.05) * reach))
                        path.closeSubpath()
                        context.fill(path, with: .radialGradient(Gradient(colors: [color.opacity(alpha), .clear]), center: mouth, startRadius: 40, endRadius: reach * 0.6))
                    }
                }
                // 모으기: 빛 알갱이가 상자 쪽으로 빨려 든다.
                if phase == .opening, t < burstAt {
                    for index in 0..<40 {
                        let seed = Double(index)
                        let angle = seed * 2.399963
                        let cycle = (t * (0.9 + 0.7 * t / burstAt) + seed * 0.137).truncatingRemainder(dividingBy: 1)
                        let radius = 40 + (1 - cycle) * 300
                        let point = CGPoint(x: mouth.x + cos(angle) * radius, y: mouth.y + sin(angle) * radius * 0.8)
                        let dot = 1.5 + (seed.truncatingRemainder(dividingBy: 3)) * 0.8
                        context.fill(Path(ellipseIn: CGRect(x: point.x - dot, y: point.y - dot, width: dot * 2, height: dot * 2)),
                                     with: .color(color.opacity(cycle * level)))
                    }
                }
                if opened {
                    Self.burst(&context, at: mouth, since: since, count: golden ? 110 : 70, colors: [color, .white, Color(nsColor: Self.goldNS)])
                }
                if t >= walkAt {
                    let land = t - landAt
                    // 금빛 특별 무늬면 앉은 펫 둘레에서 금빛 별이 계속 반짝인다.
                    if golden, land > 0 {
                        for index in 0..<22 {
                            let n = Double(index)
                            let twinkle = max(0, sin(t * (2.2 + n.truncatingRemainder(dividingBy: 5) * 0.4) + n * 1.7))
                            let x = center.x + cos(n * 2.399963) * (120 + (n * 37).truncatingRemainder(dividingBy: 90))
                            let y = floor - 150 + sin(n * 2.399963) * (110 + (n * 23).truncatingRemainder(dividingBy: 60))
                            let r = (3 + (n * 7).truncatingRemainder(dividingBy: 5)) * twinkle
                            var star = Path()
                            star.move(to: CGPoint(x: x, y: y - r * 2.4)); star.addLine(to: CGPoint(x: x + r * 0.5, y: y - r * 0.5))
                            star.addLine(to: CGPoint(x: x + r * 2.4, y: y)); star.addLine(to: CGPoint(x: x + r * 0.5, y: y + r * 0.5))
                            star.addLine(to: CGPoint(x: x, y: y + r * 2.4)); star.addLine(to: CGPoint(x: x - r * 0.5, y: y + r * 0.5))
                            star.addLine(to: CGPoint(x: x - r * 2.4, y: y)); star.addLine(to: CGPoint(x: x - r * 0.5, y: y - r * 0.5))
                            star.closeSubpath()
                            context.fill(star, with: .color(Color(nsColor: Self.goldNS).opacity(min(1, land * 2) * twinkle)))
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // 알갱이와 꽃가루가 사방으로 튀었다가 떨어진다. 같은 seed는 같은 모양이라 프레임마다 흔들리지 않는다.
    private static func burst(_ context: inout GraphicsContext, at origin: CGPoint, since: Double, count: Int, colors: [Color], seed: Double = 0) {
        guard since > 0, since < 2.4 else { return }
        for index in 0..<count {
            let n = Double(index) + seed * 1000
            let angle = n * 2.399963 + seed
            let speed = 260 + (sin(n * 12.9898) * 0.5 + 0.5) * 520
            let x = origin.x + cos(angle) * speed * since
            let y = origin.y + sin(angle) * speed * since * 0.85 + 420 * since * since
            let life = max(0, 1 - since / 2.2)
            let color = colors[index % colors.count].opacity(life)
            if index % 3 == 0 {
                // 꽃가루: 도는 작은 네모.
                var piece = context
                piece.translateBy(x: x, y: y)
                piece.rotate(by: .radians(since * (4 + Double(index % 5)) + n))
                piece.fill(Path(CGRect(x: -4, y: -2, width: 8, height: 4)), with: .color(color))
            } else {
                let dot = 1.5 + Double(index % 4)
                context.fill(Path(ellipseIn: CGRect(x: x - dot, y: y - dot, width: dot * 2, height: dot * 2)), with: .color(color))
            }
        }
    }

    private func flash(_ t: Double) -> some View {
        let since = t - burstAt
        // 빠르게 번쩍였다가 부드럽게 가라앉는다.
        let value = phase == .opening && since >= 0 ? pow(max(0, 1 - since / (calm ? 0.25 : 0.5)), 2) * (calm ? 0 : 0.27) : 0
        return Color.white.opacity(value).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }

    // 달린 정도(0에서 1).
    private func runProgress(_ t: Double) -> Double { max(0, min(1, (t - walkAt) / runTime)) }

    // 달려오는 펫의 크기. 같은 빠르기로 다가오므로 남은 거리에 반비례해, 멀 때는 천천히, 가까워질수록 빠르게 커진다.
    // 끝에서는 발을 늦추며 멈추도록 조금 느리게 다가온다.
    private func runScale(_ t: Double) -> Double {
        let p = runProgress(t)
        let toward = p < 0.85 ? p / 0.85 * 0.93 : 0.93 + 0.07 * sin((p - 0.85) / 0.15 * .pi / 2)
        let far = Self.nearScale / Self.farScale
        return Self.nearScale / (far + (1 - far) * toward)
    }

    // 달려오는 펫의 발 자리(세로). 열린 상자 입구에서 시작해 크기에 비례해 화면 아래쪽으로 다가온다.
    private func petFeet(_ center: CGPoint, scale: Double) -> CGFloat {
        center.y + 20 + 200 * (scale - Self.farScale) / (Self.nearScale - Self.farScale)
    }

    // 등장. 다 자란 펫이 상자 속 빛에서 나와 화면 가운데로 곧게 달려오며 커지고, 앞에서 멈춰 앉는다. 앉은 자리 아래에 품종 이름이 나온다.
    // 펫은 다 자란 모습(PetRecord.modelID(for: .grown))이고, 금빛이면 금빛 무늬다.
    // 달리는 동안은 장면의 달리기 자세(walking 2, 다리를 번갈아 차고 몸이 통통 튐)를 화면 쪽(heading 0)으로 돌려 쓴다.
    // 새는 달리는 대신 퍼덕이며 날아온다. 멈추는 순간(landAt)에 발이 닿도록 0.5초 먼저 내려앉기 시작한다. 천천히 내려앉는 독수리와 갈매기는 그만큼 더 먼저 시작한다(PetFlight.Style.fall).
    // 카메라는 바탕화면처럼 모델마다 정해진 크기(viewScale)를 쓴다. 무대 맞춤(fit)은 달리기와 앉기 모델을 따로 재어 멈춰 앉을 때 크기가 툭 바뀌었다.
    private func walkout(_ pet: PetRecord, t: Double, center: CGPoint) -> some View {
        var scale = 1.0
        var squash = 1.0
        var appear = 1.0
        let running = !calm && t < landAt
        let model = pet.modelID(for: .grown)
        let moving = running && t < landAt - (PetSceneController.flight(model).map { Double($0.fall(from: 5)) } ?? 0)
        if calm {
            appear = min(1, (t - walkAt) / 0.3)
        } else if running {
            scale = runScale(t)
            appear = min(1, (t - walkAt) / 0.2)
        } else {
            // 멈춰 앉음: 살짝 눌렸다 펴지며 조금 줄어 자리 잡는다.
            let since = t - landAt
            let settle = min(1, since / 0.35)
            scale = Self.nearScale - (Self.nearScale - 1) * (1 - pow(1 - settle, 3))
            if since < 0.18 { squash = 1 - 0.07 * sin(since / 0.18 * .pi) }
        }
        let feet = petFeet(center, scale: running ? scale : Self.nearScale)
        let name = PetContent.species(pet.species).map { PetContent.localized($0.name) } ?? pet.species
        let since = t - landAt
        let reveal = calm ? min(1, max(0, since) / 0.2) : min(1, max(0, since - 0.05) / 0.35)
        return ZStack {
            LivingPetView(modelID: model, color: PetRecord.paintName(species: pet.species, color: pet.color), rare: pet.isRare,
                          calm: calm, interactive: false, crisp: true,
                          walking: moving ? 2 : 0, heading: 0)
                .frame(width: Self.petFrame.width, height: Self.petFrame.height)
                .scaleEffect(x: scale * (2 - squash), y: scale * squash, anchor: UnitPoint(x: 0.5, y: Self.feetAt))
                // 빛 속에서 나올 때는 빛에 물들어 밝다가 다가오며 제 색이 된다.
                .brightness(calm ? 0 : max(0, 0.45 * (1 - runProgress(t) * 1.6)))
                .opacity(appear)
                // 발이 feet에 오도록 놓는다(크기는 발을 기준으로 바뀐다).
                .position(x: center.x, y: feet - Self.petFrame.height * (Self.feetAt - 0.5))
                .accessibilityHidden(true)
            if since >= 0 {
                Text(verbatim: name).petFont(42, .bold).lineLimit(1).minimumScaleFactor(0.5)
                    .foregroundStyle(golden ? HabitatStyle.gold : HabitatStyle.ink)
                    .shadow(color: .black.opacity(0.6), radius: 12)
                    .frame(maxWidth: 640)
                    .scaleEffect(calm ? 1 : 1.25 - 0.25 * (1 - pow(1 - reveal, 3)))
                    .offset(y: calm ? 0 : 10 * (1 - reveal))
                    .opacity(reveal)
                    .position(x: center.x, y: feet + 48)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: name))
            }
        }
    }

    // 멈춰 앉을 때 화면 전체가 아주 짧게 흔들린다.
    private func quake(_ t: Double) -> Double {
        guard !calm, phase != .ready else { return 0 }
        let since = t - landAt
        guard since > 0, since < 0.3 else { return 0 }
        return sin(since * 80) * 5 * (1 - since / 0.3)
    }

    // 착지 먼지. 발밑에서 양옆으로 퍼지며 옅어진다.
    private static func dust(_ context: inout GraphicsContext, at feet: CGPoint, since: Double, scale: Double) {
        let life = 1 - since / 0.6
        for index in 0..<10 {
            let side: Double = index % 2 == 0 ? -1 : 1
            let spread = (40 + Double(index / 2) * 22) * scale * (0.4 + since * 2)
            let lift = Double(index % 3) * 8 * scale * since * 3
            let size = (10 + Double(index % 4) * 5) * scale * (1 + since)
            context.fill(Path(ellipseIn: CGRect(x: feet.x + side * spread - size / 2, y: feet.y - lift - size / 2, width: size, height: size * 0.7)),
                         with: .color(Color.white.opacity(0.28 * life)))
        }
    }

    private static func easeOutBack(_ x: Double) -> Double {
        let c1 = 1.70158, c3 = c1 + 1
        return 1 + c3 * pow(x - 1, 3) + c1 * pow(x - 1, 2)
    }
}

private struct ChestPressStyle: ButtonStyle {
    let calm: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(x: configuration.isPressed && !calm ? 1.025 : 1,
                         y: configuration.isPressed && !calm ? 0.94 : 1,
                         anchor: .bottom)
            .brightness(configuration.isPressed ? 0.08 : 0)
            .animation(calm ? nil : .easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

// 여는 화면의 상자 장면. 뚜껑은 opened가 참이 되면 튀어 오르듯 열리고, 안쪽 빛과 점광원이 glow만큼 밝아진다.
struct PetChestSceneView: NSViewRepresentable {
    let chest: PetChest
    let opened: Bool
    let crack: Double
    let glow: Double
    let glowColor: NSColor
    let calm: Bool

    final class Coordinator {
        var lid: SCNNode?
        var inner: SCNNode?
        var light: SCNNode?
        var opened = false
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.allowsCameraControl = false
        view.isPlaying = true
        let scene = SCNScene()
        let holder = SCNNode()
        holder.eulerAngles.y = -0.42
        let base = PetChestModel.base(chest)
        let lid = PetChestModel.lid(chest)
        holder.addChildNode(base)
        holder.addChildNode(lid)
        scene.rootNode.addChildNode(holder)
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 30
        camera.position = SCNVector3(0, 12.5, 25.5)
        camera.look(at: SCNVector3(0, 3.8, 0))
        scene.rootNode.addChildNode(camera)
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 520
        scene.rootNode.addChildNode(ambient)
        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 900
        key.eulerAngles = SCNVector3(-0.9, -0.5, 0)
        scene.rootNode.addChildNode(key)
        // 상자 안에서 위로 비추는 빛. 열리면 뚜껑 안쪽과 테두리를 빛 색으로 물들인다.
        let light = SCNNode()
        light.light = SCNLight()
        light.light?.type = .omni
        light.light?.intensity = 0
        light.light?.attenuationEndDistance = 14
        light.position = SCNVector3(0, PetChestModel.baseHeight + 1.2, 0.5)
        holder.addChildNode(light)
        view.scene = scene
        view.pointOfView = camera
        context.coordinator.lid = lid
        context.coordinator.inner = base.childNode(withName: "glow", recursively: true)
        context.coordinator.light = light
        apply(context.coordinator, animated: false)
        return view
    }

    func updateNSView(_ view: SCNView, context: Context) { apply(context.coordinator, animated: true) }

    private func apply(_ coordinator: Coordinator, animated: Bool) {
        coordinator.light?.light?.color = glowColor
        coordinator.light?.light?.intensity = opened ? 900 + 1600 * glow : 1050 * crack
        coordinator.inner?.geometry?.firstMaterial?.diffuse.contents = glowColor
        guard let lid = coordinator.lid else { return }
        if !opened {
            if coordinator.opened { lid.removeAllActions() }
            coordinator.opened = false
            lid.eulerAngles.x = -0.14 * crack
            return
        }
        guard !coordinator.opened else { return }
        coordinator.opened = opened
        lid.removeAllActions()
        let open: CGFloat = -1.95
        if calm || !animated {
            lid.eulerAngles.x = open
        } else {
            // 확 열려 지나쳤다가 제자리로 튕겨 돌아온다.
            let fling = SCNAction.rotateTo(x: open - 0.3, y: 0, z: 0, duration: 0.13)
            fling.timingMode = .easeOut
            let settle = SCNAction.rotateTo(x: open, y: 0, z: 0, duration: 0.3)
            settle.timingMode = .easeInEaseOut
            lid.runAction(.sequence([fling, settle]))
        }
    }
}

#Preview("보물상자 열기") {
    PetChestOpeningView(item: PetOutfits.consumables.first { $0.isChest }!, onClose: {})
        .environmentObject(PetStore(startTimer: false))
        .frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height)
}

extension View {
    // 보물상자를 열 수 없을 때의 알림. 아이템 화면과 마을의 큰 집이 같이 쓴다. 자라는 펫이 셋이면 하나라도 다 키우라고 알린다(사용자 문구, 2026-12-05).
    func petChestAlert(_ block: Binding<PetChestBlock?>) -> some View {
        alert(Text("보물상자를 열 수 없어요"), isPresented: Binding(get: { block.wrappedValue != nil }, set: { if !$0 { block.wrappedValue = nil } }), presenting: block.wrappedValue) { block in
            if block == .updateRequired {
                Button("업데이트") { AppUpdate.shared.openStore(from: "chest") }
            }
            Button("확인", role: .cancel) {}
        } message: { block in
            Text(verbatim: block.message)
        }
    }
}
