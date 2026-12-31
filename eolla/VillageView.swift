import AppKit
import Combine
import SceneKit
import simd
import SwiftUI
import os

// 관리 창의 마을(docs/feature-village.md). 지금 데리고 있는 펫을 WASD나 방향키로 움직이고, 끌어서 둘러본다.
// 지금까지 만난 펫들이 같이 살고 있고, 우클릭하면 그 펫으로 바꿀 수 있다. 커서는 가두지 않는다.
struct VillageView: View {
    // 보물상자를 여는 연출처럼 창을 거의 가리는 것이 있으면 멈춘다. 보이던 장면은 그대로 남는다.
    var paused = false
    // 위에 다른 화면의 판이나 튜토리얼이 떠 있는지. 마을은 계속 살지만 키와 마우스를 받지 않고, 뒤에 있으므로 덜 자주 그린다.
    var behind = false
    @EnvironmentObject private var store: PetStore
    @ObservedObject private var host = VillageHost.shared
    @Environment(\.scenePhase) private var scenePhase
    // 관리 창이 화면에 보이면 다른 앱을 쓰는 동안에도 움직인다(LivingPetView와 같다).
    @Environment(\.petGlassVisible) private var windowVisible
    @Environment(\.petGround) private var ground

    var body: some View {
        ZStack {
            VillageHaze(look: VillageLook(store.weather), hour: host.hour)
            // 지난번에 창을 닫을 때의 모습. 마을을 짓는 동안 보인다(VillageGlimpse).
            if let glimpse = host.glimpse { Color.clear.overlay { Image(decorative: glimpse, scale: 1).resizable().scaledToFill() }.clipped().allowsHitTesting(false) }
            VillageStage(host: host, world: host.world, resting: paused || scenePhase == .background || !windowVisible, behind: behind, calm: store.reducedMotion, power: store.power)
                .opacity(host.shown ? 1 : 0)
                .animation(store.reducedMotion ? nil : .easeOut(duration: VillageHost.fade), value: host.shown)
                .pointerStyle(host.pointed ? .link : nil)
        }
        .ignoresSafeArea()
        // VoiceOver와 음성 명령에서는 지금 데리고 있는 펫을 누르는 버튼 하나다. 다른 펫으로 바꾸기는 내 펫 화면에서도 할 수 있다.
        .accessibilityElement()
        .accessibilityLabel(Text(store.name))
        .accessibilityHint(store.isEggWaiting ? Text("클릭하면 알이 깨어나요") : Text("클릭하면 반겨 줘요"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if let id = store.current?.id { host.tap(id) } }
        // 사진기가 화면에 없어도 부를 수 있다.
        .accessibilityAction(named: Text("단체 사진")) { host.takePhoto() }
        .onAppear { if windowVisible { host.open(store) } }
        .onChange(of: windowVisible) { _, visible in if visible { host.open(store) } }
        .onChange(of: ground, initial: true) { host.plated = ground == .plate }
    }
}

extension View {
    // 마을 위에 떠 있는 글과 버튼에 붙인다. 이웃의 이름표가 그 뒤로 들어가면 거둔다(VillageWorld.under).
    func villageCover(_ name: String) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { VillageHost.shared.cover(name, $0) }
            .onDisappear { VillageHost.shared.cover(name, nil) }
    }

    // 네 모서리의 묶음에 붙인다. 걷기 시작하면 바로 사라지고 가만히 서면 돌아온다. 자리는 그대로 둔다.
    func villageCorner() -> some View { modifier(VillageCorner()) }
}

private struct VillageCorner: ViewModifier {
    @ObservedObject private var host = VillageHost.shared
    @Environment(\.petCalm) private var calm
    @Environment(\.petCovered) private var covered

    func body(content: Content) -> some View {
        let away = host.strolling || host.posing || covered
        content.opacity(away ? 0 : 1).allowsHitTesting(!away)
            .animation(calm ? nil : .easeInOut(duration: away ? 0.16 : 0.32), value: away)
    }
}

// 마을 위의 버튼에 지금 마을의 빛을 알려 준다(petSun). 1분마다 다시 보고, 날씨가 바뀌면 서서히 옮겨 간다.
struct VillageSunlight: ViewModifier {
    let look: VillageLook
    let calm: Bool
    @State private var hour = VillageHost.shared.hour

    func body(content: Content) -> some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            let sun = VillageLight.at(hour: hour ?? Self.clock(timeline.date), look: look).tint
            content.environment(\.petSun, sun).environment(\.petCalm, calm).animation(.easeInOut(duration: 1), value: sun)
        }
        .onReceive(VillageHost.shared.$hour) { hour = $0 }
    }

    static func clock(_ date: Date) -> Float {
        let now = Calendar.current.dateComponents([.hour, .minute], from: date)
        return Float(now.hour ?? 12) + Float(now.minute ?? 0) / 60
    }
}

// 마을을 짓는 동안 지난번의 모습도 없으면 보이는 하늘. 마을의 하늘과 같은 색이라 이어져 보인다.
private struct VillageHaze: View {
    let look: VillageLook
    let hour: Float?

    var body: some View {
        let light = VillageLight.at(hour: hour ?? VillageSunlight.clock(Date()), look: look)
        LinearGradient(stops: [.init(color: Color(nsColor: VillageLight.color(light.sky)), location: 0), .init(color: Color(nsColor: VillageLight.color(light.horizon)), location: 0.62)],
                       startPoint: .top, endPoint: .bottom)
    }
}

struct VillageStage: NSViewRepresentable {
    let host: VillageHost
    let world: VillageWorld?
    let resting: Bool
    let behind: Bool
    let calm: Bool
    let power: PetPower

    func makeNSView(context: Context) -> VillageFrame { VillageFrame(host: host) }

    func updateNSView(_ frame: VillageFrame, context: Context) {
        frame.show(world)
        frame.keys.on = !resting && !behind
        if let stage = frame.stage {
            stage.behind = behind
            stage.calm = calm
            stage.power = power
            stage.resting = resting
        }
        host.sync()
        frame.stage?.refresh()
    }

    static func dismantleNSView(_ frame: VillageFrame, coordinator: ()) { frame.show(nil) }
}

// 마을을 그리는 뷰를 담는 틀. 마을을 허물 때는 그리던 뷰도 버린다. 뷰가 남아 있으면 그림판과 SceneKit이 만든 버퍼가 그대로 남아 창을 닫아도 메모리가 돌아오지 않는다.
// 닫힌 창에서는 SwiftUI가 화면을 고치지 않을 수 있어 VillageHost.close가 직접 부른다.
final class VillageFrame: NSView {
    private let host: VillageHost
    private(set) var stage: VillageSCNView?
    // 마을을 짓는 동안에도 키를 듣는다. 누르고 있으면 마을이 보이자마자 걷기 시작한다.
    let keys: VillageKeys

    init(host: VillageHost) {
        self.host = host
        keys = VillageKeys(host: host)
        super.init(frame: .zero)
        host.frame = self
    }
    required init?(coder: NSCoder) { nil }

    override var mouseDownCanMoveWindow: Bool { false }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        keys.window = window
    }

    func show(_ world: VillageWorld?) {
        guard stage?.world !== world else { return }
        stage?.leave()
        stage?.removeFromSuperview()
        stage = nil
        guard let world else { keys.release(); return }
        put(VillageSCNView(host: host, world: world, keys: keys))
    }

    // 그리던 뷰만 새로 만든다. 마을은 그대로 이어진다. 잠자기에서 깬 뒤 뷰의 화면 갱신 신호가 오지 않으면 뷰를 새로 만들어야만 다시 그린다(DesktopPetController.renew).
    func renew() {
        guard let old = stage, let world = old.world else { return }
        let next = VillageSCNView(host: host, world: world, keys: keys, rehearsed: true)
        (next.behind, next.calm, next.power, next.resting) = (old.behind, old.calm, old.power, old.resting)
        old.leave()
        old.removeFromSuperview()
        put(next)
    }

    private func put(_ next: VillageSCNView) {
        next.frame = bounds
        next.autoresizingMask = [.width, .height]
        addSubview(next)
        stage = next
        keys.steer()
    }
}

// 키보드. 자판 배열과 입력 언어에 상관없이 같은 자리의 키다. W, A, S, D와 방향키로 움직이고 Q와 E로 시선을 돌린다. 스페이스로 뛰고, Shift를 누르고 있으면 더 빨리 달린다. 새는 뛰어오른 채 스페이스를 한 번 더 누르면 날고, 누를 때마다 더 오르고, Shift로 내려온다(VillageWings).
@MainActor
final class VillageKeys {
    private enum Way { case up, left, down, right, lookLeft, lookRight, jump }
    private static let codes: [UInt16: Way] = [13: .up, 0: .left, 1: .down, 2: .right, 126: .up, 123: .left, 125: .down, 124: .right, 12: .lookLeft, 14: .lookRight, 49: .jump]
    private let host: VillageHost
    private var held: Set<UInt16> = []
    private var fast = false
    private var monitor: Any?
    private var observers: [NSObjectProtocol] = []

    init(host: VillageHost) { self.host = host }

    var holding: Bool { !held.isEmpty || fast && airborne }
    // 데리고 있는 새가 날고 있는지.
    private var airborne: Bool { host.world?.flying == true }
    // 다른 화면이 덮고 있으면 듣지 않는다.
    var on = false { didSet { if on != oldValue { listen() } } }
    weak var window: NSWindow? {
        didSet {
            guard window !== oldValue else { return }
            observers.forEach { NotificationCenter.default.removeObserver($0) }
            observers = []
            release()
            if let window {
                // 메뉴가 열려 있는 동안에는 키를 뗀 것을 알 수 없다.
                for (name, object) in [(NSWindow.didResignKeyNotification, window), (NSApplication.didResignActiveNotification, nil), (NSMenu.didBeginTrackingNotification, nil)] as [(Notification.Name, Any?)] {
                    observers.append(NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.release() } })
                }
            }
            listen()
        }
    }

    private func listen() {
        if on, window != nil {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] event in
                guard let self else { return event }
                return key(event) ? nil : event
            }
        } else {
            release()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }

    // 이 키를 마을이 썼으면 true. 글을 쓰는 중이거나 단축키면 건드리지 않는다.
    func key(_ event: NSEvent) -> Bool {
        let shortcut = !event.modifierFlags.intersection([.command, .control, .option]).isEmpty
        if event.type == .flagsChanged {
            // Command를 누르고 있으면 다른 키를 뗀 것이 오지 않는다.
            if shortcut { release() }
            hurry(event)
            return false
        }
        guard let way = Self.codes[event.keyCode] else { return false }
        if event.type == .keyUp {
            guard held.remove(event.keyCode) != nil else { return false }
            if way == .jump, airborne { VillageGuide.shared.did(.fly) }
            steer()
            return true
        }
        guard let window, event.window === window, window.isKeyWindow, window.attachedSheet == nil, !shortcut, !(window.firstResponder is NSText) else { return false }
        // 키보드로 버튼을 고르고 있으면 스페이스는 그 버튼의 것이다. 걷는 동안에는 버튼이 모두 사라져 있고, 나는 동안에는 스페이스를 누를 때마다 올라야 한다.
        if way == .jump, NSApp.isFullKeyboardAccessEnabled, window.firstResponder !== window, !host.strolling, !airborne { return false }
        hurry(event)
        if held.insert(event.keyCode).inserted {
            switch way {
            case .lookLeft, .lookRight: VillageGuide.shared.did(.look)
            case .jump:
                VillageGuide.shared.did(.jump)
                host.world?.tell { $0.leap = true }
            default: host.walk()
            }
            steer()
        }
        return true
    }

    func release() {
        guard !held.isEmpty || fast else { return }
        held = []
        fast = false
        steer()
    }

    // Shift를 눌렀는지 본다. 나는 새는 다른 키 없이 Shift만으로도 내려온다. 글에 큰 글자를 쓰는 것은 세지 않는다.
    private func hurry(_ event: NSEvent) {
        let next = event.modifierFlags.contains(.shift) && window?.isKeyWindow == true && !(window?.firstResponder is NSText)
        guard next != fast else { return }
        fast = next
        if fast, airborne { VillageGuide.shared.did(.dive) }
        steer()
    }

    // 지금 누르고 있는 키를 마을에 알린다. 마을이 아직 없으면 지어진 뒤에 다시 부른다(VillageFrame.show).
    func steer() {
        var way = SIMD2<Float>.zero, spin: Float = 0
        for key in held {
            switch Self.codes[key] {
            case .up: way.y = min(1, way.y + 1)
            case .down: way.y = max(-1, way.y - 1)
            case .left: way.x = max(-1, way.x - 1)
            case .right: way.x = min(1, way.x + 1)
            case .lookLeft: spin -= 1
            case .lookRight: spin += 1
            case .jump, nil: break
            }
        }
        let jump = held.contains { Self.codes[$0] == .jump }
        host.world?.tell { [fast] in ($0.way, $0.spin, $0.fast, $0.jump) = (way, spin, fast, jump) }
        if fast, way != .zero { VillageGuide.shared.did(.run) }
        host.stroll(way != .zero)
        host.onChange?()
    }

    isolated deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        if let monitor { NSEvent.removeMonitor(monitor) }
    }
}

// 마을을 그리고 마우스를 받는 뷰.
final class VillageSCNView: SCNView {
    private let host: VillageHost
    private let keys: VillageKeys
    // 허물면 놓는다. AppKit이 떼어 낸 뷰를 한동안 쥐고 있어도 마을은 바로 사라진다.
    private(set) var world: VillageWorld?
    // 셰이더와 도형을 미리 그려 보았는지(VillageRehearsal). 그 전에는 그리지 않는다.
    private var prepared = false
    var resting = true
    var behind = false
    var calm = false
    var power = PetPower.plugged

    // rehearsed는 이미 그려 본 마을인지다. 그러면 기다리지 않고 바로 그린다.
    init(host: VillageHost, world: VillageWorld, keys: VillageKeys, rehearsed: Bool = false) {
        self.host = host
        self.world = world
        self.keys = keys
        // 꼭짓점 버퍼(VillageBuffer)를 만든 장치로 그린다.
        super.init(frame: .zero, options: VillageBuffer.device.map { [SCNView.Option.preferredDevice.rawValue: $0] } ?? [SCNView.Option.preferLowPowerDevice.rawValue: true])
        backgroundColor = VillageLight.color(VillageLight.at(hour: 12, look: .clear).horizon)
        autoenablesDefaultLighting = false
        antialiasingMode = VillageGear.current.samples
        host.onChange = { [weak self] in self?.stir() }
        if rehearsed { begin(world); return }
        // 이 뷰와 같은 방식으로 화면 밖에서 먼저 그려 본다. 첫 장면에서도, 비가 오거나 사진을 찍을 때도 멈칫하지 않는다.
        let stage = VillageRehearsal.Stage(color: colorPixelFormat, depth: depthPixelFormat, stencil: stencilPixelFormat, samples: VillageGear.current.samples == .multisampling4X ? 4 : 2)
        nonisolated(unsafe) let extras = host.extras()
        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            world.rehearse(stage, extras: extras)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, let world = self.world else { return }
                    self.begin(world)
                }
            }
        }
    }
    private func begin(_ world: VillageWorld) {
        scene = world.scene
        pointOfView = world.camera
        delegate = world
        prepared = true
        stir()
    }
    required init?(coder: NSCoder) { nil }

    // 마을을 허문다. 이 뒤로는 그리지 않고, 뷰도 곧 사라진다.
    func leave() {
        drop()
        prepared = false
        refresh()
        delegate = nil
        pointOfView = nil
        scene = nil
        world = nil
    }

    // 창에 그리는 점의 수.
    var points: CGSize { let scale = layer?.contentsScale ?? 2; return CGSize(width: bounds.width * scale, height: bounds.height * scale) }

    // MARK: 장면

    override func layout() {
        super.layout()
        fit()
    }
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        fit()
    }

    // 창 크기에 맞춘다. 아주 큰 창에서는 조금 덜 촘촘하게 그려 GPU를 아낀다.
    private func fit() {
        let size = bounds.size
        guard size.width > 1, size.height > 1 else { return }
        let gear = VillageGear.current
        world?.tell {
            $0.size = SIMD2(Float(size.width), Float(size.height))
            $0.shadow = gear.shadow
            $0.lively = gear.lively
        }
        if antialiasingMode != gear.samples { antialiasingMode = gear.samples }
        let scale = min(window?.backingScaleFactor ?? 2, max(1, sqrt(gear.pixels / (size.width * size.height))))
        if let layer, abs(layer.contentsScale - scale) > 0.01 { layer.contentsScale = scale }
        settledAt = CACurrentMediaTime() + 3
        stir()
    }

    // MARK: 그리기와 쉬기

    private var watch: Timer?
    private var observers: [NSObjectProtocol] = []
    private var awaiting = false
    // 움직임 줄이기에서 이때까지만 그린다.
    private var livelyUntil: CFTimeInterval = 0
    private var lightAt: CFTimeInterval = 0
    // 창 크기나 그리는 방식을 바꾼 직후의 느린 프레임은 세지 않는다.
    private var settledAt: CFTimeInterval = 0
    private var slow = 0
    // 재생 중인데 한 장도 그리지 않은 채 지난 살피기의 수.
    private var still = 0
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "dev.hidly.eolla", category: "village")

    // 창이 보이지 않으면 멈춘다. 멈추지 않으면 렌더 스레드가 다음 그림판을 기다리며 SceneKit 잠금을 쥔다(PetSCNView와 같다).
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        awaiting = false
        if let window {
            func watch(_ name: Notification.Name, _ object: Any?, _ action: @escaping (VillageSCNView) -> Void) {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { if let self { action(self) } }
                })
            }
            watch(NSWindow.didChangeOcclusionStateNotification, window) { $0.awaiting = false; $0.refresh() }
            watch(NSApplication.didBecomeActiveNotification, nil) { $0.stir() }
            watch(NSApplication.didResignActiveNotification, nil) { $0.refresh() }
            // 창을 막 띄웠을 때는 창 서버가 보임 상태를 아직 계산하지 않았다. 0.5초까지는 보이는 것으로 둔다.
            if window.isVisible, !window.occlusionState.contains(.visible) {
                awaiting = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    guard let self, awaiting else { return }
                    awaiting = false
                    refresh()
                }
            }
        }
        fit()
        refresh()
    }

    // 지금 그릴 수 있는지: 마을이 있고, 창이 보이고, 다른 화면이 덮지 않았다.
    var open: Bool { prepared && !resting && window != nil && (awaiting || window?.occlusionState.contains(.visible) == true) }
    private var busy: Bool { keys.holding || dragging }

    func refresh() {
        if let metal = layer as? CAMetalLayer, metal.displaySyncEnabled { metal.displaySyncEnabled = false }
        let open = open
        if !open || behind { point(nil) }
        if open, watch == nil {
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.check() } }
            RunLoop.main.add(timer, forMode: .common)
            watch = timer
            settledAt = CACurrentMediaTime() + 4
            // 가려져 있는 동안 펫을 바꾸거나 옷을 갈아입혔을 수 있다. 움직임을 줄였어도 바로 그린다.
            livelyUntil = max(livelyUntil, CACurrentMediaTime() + 1.6)
        } else if !open {
            watch?.invalidate()
            watch = nil
        }
        // 앞에 두고 보는 동안은 60장이다. 사진을 찍거나 카메라가 저절로 옮겨 가는 동안에도 부드럽다. 위에 다른 화면을 띄웠거나, 다른 앱을 쓰거나, 배터리로 켠 채 1분 넘게 손대지 않았으면 30장으로 줄인다. 저전력 모드는 30장과 20장이다.
        let watched = NSApp.isActive && !behind && (power == .plugged || busy || CACurrentMediaTime() < touchedAt + Self.awake)
        let rate = min(VillageGear.current.rate, power == .saver ? (watched ? 30 : 20) : watched ? 60 : 30)
        if preferredFramesPerSecond != rate {
            preferredFramesPerSecond = rate
            settledAt = max(settledAt, CACurrentMediaTime() + 1)
        }
        let playing = open && (!calm || busy || CACurrentMediaTime() < livelyUntil)
        if isPlaying != playing { isPlaying = playing }
    }

    // 무언가 바뀌었다. 움직임 줄이기에서도 한동안 그린다.
    private func stir() {
        touchedAt = CACurrentMediaTime()
        livelyUntil = max(livelyUntil, touchedAt + 1.6)
        refresh()
    }
    // 마지막으로 무언가 바뀌거나 손댄 때와, 그 뒤로 부드럽게 그리는 시간(초).
    private var touchedAt: CFTimeInterval = 0
    private static let awake: CFTimeInterval = 60

    // 1초마다 살핀다. 움직임을 줄였으면 할 일이 끝났는지 보고, 그림이 계속 밀리면 한 단계 가볍게 그린다.
    private func check() {
        guard let world else { return }
        let now = CACurrentMediaTime(), rate = world.rate()
        if calm {
            if world.busy { livelyUntil = now + 1.2 }
            // 멈춰 있어도 낮과 밤은 흐른다.
            if now - lightAt > 120 { lightAt = now; livelyUntil = max(livelyUntil, now + 1.6) }
        }
        refresh()
        // 화면이 켜져 있는데 몇 초째 한 장도 그리지 않았으면 화면 갱신 신호가 끊긴 것이다. 뷰를 새로 만든다.
        still = isPlaying && now > settledAt && rate.drawn == 0 && CGDisplayIsAsleep(CGMainDisplayID()) == 0 ? still + 1 : 0
        if still >= 4 {
            still = 0
            Self.log.notice("village stopped drawing, making a new view")
            (superview as? VillageFrame)?.renew()
            return
        }
        // 한 장도 그리지 않았으면 느린 것과 다르다.
        guard isPlaying, now > settledAt, rate.frames > 0, VillageGear.level < VillageGear.all.count - 1 else { slow = 0; return }
        let wanted = 1 / Double(min(preferredFramesPerSecond, window?.screen?.maximumFramesPerSecond ?? 60))
        slow = rate.seconds / Double(rate.frames) > wanted * 1.34 ? slow + 1 : max(0, slow - 1)
        if slow >= 5 {
            slow = 0
            VillageGear.lower()
            fit()
            refresh()
        }
    }

    // MARK: 마우스

    private var pressed: NSPoint?
    private var dragging = false
    private var tracking: NSTrackingArea?

    // 보기의 왼쪽 위에서 센 자리(VillageWorld.Pick과 같다).
    private func spot(_ event: NSEvent) -> CGPoint {
        let point = convert(event.locationInWindow, from: nil)
        return CGPoint(x: point.x, y: isFlipped ? point.y : bounds.height - point.y)
    }

    override var mouseDownCanMoveWindow: Bool { false }

    // 제목 막대 자리인지. 마을이 그 밑까지 이어지지만, 그 자리는 여느 창처럼 끌면 옮기고 두 번 누르면 키운다.
    private func onTitleBar(_ event: NSEvent) -> Bool {
        guard let window, !window.styleMask.contains(.fullScreen) else { return false }
        return event.locationInWindow.y > window.contentLayoutRect.maxY
    }

    override func mouseDown(with event: NSEvent) {
        if onTitleBar(event), let window {
            guard event.clickCount == 2 else { window.performDrag(with: event); return }
            // 시스템 설정의 "윈도우 제목 막대를 이중 클릭하여" 값을 따른다.
            switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
            case "Minimize": window.performMiniaturize(nil)
            case "None": break
            default: window.performZoom(nil)
            }
            return
        }
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event); return }
        pressed = event.locationInWindow
        dragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let pressed else { return }
        if !dragging {
            guard hypot(event.locationInWindow.x - pressed.x, event.locationInWindow.y - pressed.y) > 3 else { return }
            dragging = true
            NSCursor.closedHand.push()
            VillageGuide.shared.did(.look)
        }
        let shift = SIMD2(Float(event.deltaX), Float(-event.deltaY))
        world?.tell { $0.drag += shift }
        stir()
    }

    override func mouseUp(with event: NSEvent) {
        guard pressed != nil else { return }
        let dragged = dragging
        drop()
        guard !dragged else { return }
        // 찍는 동안 빈 데를 누르면 흩어진다. 키보드로 걷지 않아도 끝낼 수 있다. 사진기를 두 번 누른 것은 한 번으로 친다.
        guard let pick = world?.pick(at: spot(event)), !(pick.photo && host.shooting) else { if host.shooting, event.clickCount == 1 { host.takePhoto() }; return }
        if pick.photo { host.takePhoto() } else if let item = pick.item { host.use(item) } else { host.tap(pick.id) }
    }

    // 끌기를 끝낸다.
    private func drop() {
        pressed = nil
        guard dragging else { return }
        dragging = false
        NSCursor.pop()
        stir()
    }

    override func rightMouseDown(with event: NSEvent) {
        // 끄는 도중에 메뉴를 열면 버튼을 뗀 것이 오지 않는다.
        drop()
        guard !onTitleBar(event), let pick = world?.pick(at: spot(event)) else { return }
        point(pick)
        host.menu(for: pick, with: event, in: self)
        point(nil)
    }

    // 두 손가락을 옆으로 밀면 그쪽을 바라보고, 위아래로 밀거나 벌리면 가까이 보고 멀리 본다. 비스듬히 밀어도 섞이지 않게, 먼저 간 쪽을 손을 뗄 때까지 지킨다.
    private var swipe = CGVector.zero
    override func scrollWheel(with event: NSEvent) {
        // 휠처럼 언제 시작했는지 알려 주지 않는 것은 한 번씩 따로 본다.
        if event.phase == .began || event.phase == [] && event.momentumPhase == [] { swipe = .zero }
        let (dx, dy) = (event.scrollingDeltaX, event.scrollingDeltaY)
        if abs(swipe.dx) + abs(swipe.dy) < 4 { swipe = CGVector(dx: swipe.dx + dx, dy: swipe.dy + dy) }
        if abs(swipe.dx) > abs(swipe.dy) {
            // 손을 뗀 뒤에 미끄러지는 만큼은 돌지 않는다. 끌기와 같이 손이 가는 쪽을 본다.
            guard dx != 0, event.momentumPhase == [] else { return }
            let side = Float(event.isDirectionInvertedFromDevice ? dx : -dx) * (event.hasPreciseScrollingDeltas ? 1 : 12)
            world?.tell { $0.drag.x += side }
            VillageGuide.shared.did(.look)
            stir()
        } else if dy != 0 { zoom(Float(dy) * (event.hasPreciseScrollingDeltas ? 0.004 : 0.05)) }
    }
    override func magnify(with event: NSEvent) { zoom(Float(event.magnification)) }
    private func zoom(_ step: Float) {
        world?.tell { $0.zoom -= step }
        host.zoomed()
        stir()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseMoved(with event: NSEvent) {
        // 커서를 움직이는 것도 보고 있는 것이다. 움직임을 줄였으면 그것만으로는 다시 그리지 않는다.
        if !calm, CACurrentMediaTime() > touchedAt + 5 { touchedAt = CACurrentMediaTime(); refresh() }
        // 위에 놓인 버튼과 판에 커서가 있으면 그 뒤의 펫은 가리키지 않는다.
        guard !onTitleBar(event), let content = window?.contentView, content.hitTest(content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow) === self else { point(nil); return }
        point(world?.pick(at: spot(event)))
    }
    override func mouseExited(with event: NSEvent) { point(nil) }

    // 커서 밑의 펫. 이웃은 걸음을 멈추고 이쪽을 본다. 커서를 두고 자리를 비워도 계속 서 있지 않게 몇 초 뒤에는 놓아 준다.
    private var pointedID: UUID?
    private var letGo: DispatchWorkItem?
    private func point(_ pick: VillageWorld.Pick?) {
        letGo?.cancel()
        letGo = nil
        if pick != nil {
            let work = DispatchWorkItem { [weak self] in self?.point(nil) }
            letGo = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: work)
        }
        guard pointedID != pick?.id else { return }
        pointedID = pick?.id
        let id = pointedID
        world?.tell { $0.hover = id }
        // 화면을 고치는 도중에 불릴 수 있어 다음 차례에 알린다.
        DispatchQueue.main.async { [host] in if host.pointed != (id != nil) { host.pointed = id != nil } }
        stir()
    }

    isolated deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        watch?.invalidate()
    }
}

// MARK: 조작 안내

// 마을에서 해 본 것. 걷기, 달리기, 뛰기, 둘러보기, 펫 바꾸기를 해 보면 안내가 사라지고 다시 나오지 않는다. 날기는 새를 데리고 있을 때만 알려 준다. 이 Mac에만 남긴다.
@MainActor
final class VillageGuide: ObservableObject {
    enum Step: String, CaseIterable { case walk, run, jump, fly, dive, look, swap }
    static let shared = VillageGuide()
    private static let key = "eolla.village.tried"
    @Published private(set) var tried: Set<Step>

    init() { tried = Set((UserDefaults.standard.stringArray(forKey: Self.key) ?? []).compactMap(Step.init(rawValue:))) }

    func did(_ step: Step) {
        guard !tried.contains(step) else { return }
        tried.insert(step)
        UserDefaults.standard.set(tried.map(\.rawValue).sorted(), forKey: Self.key)
    }

    // 튜토리얼을 다시 보면 마을 안내도 다시 보인다.
    func reset() {
        tried = []
        UserDefaults.standard.removeObject(forKey: Self.key)
    }
}

// 화면 오른쪽 아래에 잠깐 뜨는 조작 안내.
struct VillageHint: View {
    // 바꿀 다른 펫이 있는지와, 지금 펫이 날 수 있는지(VillageWings.flies).
    let hasOthers: Bool
    var flies = false
    @ObservedObject private var guide = VillageGuide.shared

    private var steps: [VillageGuide.Step] {
        VillageGuide.Step.allCases.filter { step in
            guard !guide.tried.contains(step) else { return false }
            // 한꺼번에 다 늘어놓지 않는다. 달리기와 점프는 걸어 본 뒤에, 날기는 뛰어 본 뒤에, 내려오기는 날아 본 뒤에 알려 준다.
            return switch step {
            case .run, .jump: guide.tried.contains(.walk)
            case .fly: flies && guide.tried.contains(.jump)
            case .dive: flies && guide.tried.contains(.fly)
            case .swap: hasOthers
            case .walk, .look: true
            }
        }
    }

    var body: some View {
        let steps = steps
        ZStack {
            if !steps.isEmpty {
                VStack(alignment: .trailing, spacing: 11) {
                    ForEach(steps, id: \.self) { step in row(step).transition(.opacity) }
                }
                .lineLimit(1).fixedSize()
                .petPlate(in: RoundedRectangle(cornerRadius: 16, style: .continuous), reach: CGSize(width: 16, height: 14))
                .transition(.opacity)
                .accessibilityElement(children: .combine)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: steps)
        .allowsHitTesting(false)
        // 걷기와 둘러보기를 해 봤으면 마지막 줄은 조금 더 보여 주고 거둔다.
        .task(id: steps == [.swap]) {
            guard steps == [.swap] else { return }
            try? await Task.sleep(for: .seconds(20))
            if !Task.isCancelled { guide.did(.swap) }
        }
    }

    @ViewBuilder private func row(_ step: VillageGuide.Step) -> some View {
        switch step {
        case .walk:
            HStack(spacing: 8) {
                line("움직이기")
                caps("W", "A", "S", "D")
            }
        case .run:
            HStack(spacing: 8) {
                line("달리기")
                caps("Shift")
            }
        case .jump:
            HStack(spacing: 8) {
                line("점프")
                caps("Space")
            }
        case .fly:
            HStack(spacing: 8) {
                line("날아오르기")
                caps("Space", "Space")
            }
        case .dive:
            HStack(spacing: 8) {
                line("내려오기")
                caps("Shift")
            }
        case .look:
            HStack(spacing: 8) {
                line("끌어서 둘러보기")
                caps("Q", "E")
            }
        case .swap:
            HStack(spacing: 8) {
                line("우클릭해서 펫 바꾸기")
                Image(systemName: "computermouse.fill").font(.system(size: 15, weight: .medium)).petOutline()
            }
        }
    }

    private func line(_ title: LocalizedStringKey) -> some View { Text(title).petFont(13, .medium).petOutline() }

    private func caps(_ letters: String...) -> some View {
        HStack(spacing: 3) { ForEach(letters, id: \.self) { cap($0) } }
    }

    // 버튼과 같은 모양의 작은 키.
    private func cap(_ letter: String) -> some View {
        Text(verbatim: letter).petFont(12, .medium).foregroundStyle(PetPill.color(PetPill.ink))
            .padding(.horizontal, letter.count > 1 ? 8 : 0).frame(minWidth: 22, minHeight: 22, maxHeight: 22)
            .background { PetPill(radius: 7) }
    }
}

#Preview("마을") {
    let store = PetStore(startTimer: false)
    VillageView().environmentObject(store).frame(width: 1280, height: 720)
}

#Preview("조작 안내") {
    VillageHint(hasOthers: true).padding(40).foregroundStyle(.white).background(Color(red: 0.5, green: 0.75, blue: 0.9)).environment(\.petGround, .village)
}
