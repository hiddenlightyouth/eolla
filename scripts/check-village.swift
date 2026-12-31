import AppKit
import SceneKit
import SwiftUI

// 마을 검사(docs/feature-village.md). 실행법은 docs/pet-development.md의 "마을 검사"에 있다.
// 실제 관리 창 화면(ContentView)을 화면 밖에 거의 투명하게 띄우고 키와 마우스 이벤트를 직접 넣는다. 저장소는 임시로 만들고, 사용자의 펫과 커서는 건드리지 않는다.
// 숨겨 둔 값(마을에 알린 것, 이웃, 치장)은 Mirror로 읽는다. 이름을 바꾸면 여기도 고친다.

@MainActor private var failures = 0
@MainActor private func check(_ name: String, _ passed: Bool, _ note: @autoclosure () -> String = "") {
    guard !passed else { return }
    failures += 1
    print("Failed: \(name) \(note())")
}

@MainActor private func spin(_ seconds: Double) { autoreleasepool { RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds)) } }

private func hidden<T>(_ label: String, of object: Any, as type: T.Type = T.self) -> T? {
    guard let value = Mirror(reflecting: object).children.first(where: { $0.label == label })?.value else { return nil }
    if let value = value as? T { return value }
    // 옵셔널과 상자는 한 겹 벗긴다.
    return Mirror(reflecting: value).children.first?.value as? T
}

@MainActor private func pet(_ species: String, _ name: String, _ stage: PetStage = .grown) -> PetRecord {
    var pet = PetRecord(species: species)
    pet.family = PetContent.family(of: species)?.id
    pet.color = PetContent.allFamilies.flatMap(\.species).first { $0.id == species }?.colors?.first?.id ?? PetPalette.defaultID
    pet.hatched = true
    pet.activeSeconds = stage.start + 5000
    pet.isRare = false
    pet.name = name
    return pet
}

// 화면 밖에 있어도 앞에 나온 창인 척한다.
private final class FrontWindow: NSWindow {
    var seen = true, zooms = 0, drags = 0, shrinks = 0
    override var isKeyWindow: Bool { true }
    override var canBecomeKey: Bool { true }
    override var occlusionState: NSWindow.OcclusionState { seen ? .visible : [] }
    override func performZoom(_ sender: Any?) { zooms += 1 }
    override func performDrag(with event: NSEvent) { drags += 1 }
    override func performMiniaturize(_ sender: Any?) { shrinks += 1 }
}

// 관리 창 하나. 저장소는 임시로 만들고 끝나면 지운다.
@MainActor private final class Home {
    static var suites: [String] = []
    // 처음 여는 관리 창의 크기(HabitatStyle.opening)와 같다.
    static let size = NSSize(width: 1280, height: 720)
    let store: PetStore
    let host = VillageHost.shared
    let window = FrontWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    let hosting: NSHostingView<AnyView>
    // 화면이 켜져 있으면 장면이 스스로 움직이고, 꺼져 있으면 직접 걸음을 옮긴다.
    private(set) var driven = false

    init(_ setup: (PetStore) -> Void) {
        let suite = "eolla.check-village.\(UUID().uuidString)"
        Self.suites.append(suite)
        store = PetStore(defaults: UserDefaults(suiteName: suite)!, startTimer: false)
        store.habitat.preferences.guideSeen = true
        setup(store)
        host.hour = 11
        hosting = NSHostingView(rootView: AnyView(ContentView().environmentObject(store).environment(\.scenePhase, .active)))
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.contentView = hosting
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.alphaValue = 0.01
        window.orderFrontRegardless()
    }

    var world: VillageWorld! { host.world }
    var view: VillageSCNView! { host.frame?.stage }
    var keys: VillageKeys! { host.frame?.keys }
    var hero: VillageWorld.Place { world.lastPlace! }

    func wait(_ seconds: Double = 40, _ done: () -> Bool) {
        let start = CACurrentMediaTime()
        while !done(), CACurrentMediaTime() - start < seconds { run(0.05); spin(0.01) }
    }
    func run(_ seconds: Double) {
        guard !driven, let world else { spin(seconds); return }
        // 모서리가 돌아오는 때처럼 실제 시각을 보는 것도 있어, 직접 옮길 때도 실제 시간만큼 걸리게 한다.
        let start = CACurrentMediaTime()
        for step in 1...max(1, Int((seconds * 60).rounded())) { autoreleasepool { world.step(1 / 60) }; spin(max(0.001, start + Double(step) / 60 - CACurrentMediaTime())) }
    }
    // 앞의 창에서 있던 자리를 잊는다. 다음 창은 처음 자리(VillagePlan.spawn)에서 북쪽을 보고 시작한다.
    static func forget() {
        VillageGlimpse.finish()
        VillageHost.shared.memo = nil
        try? FileManager.default.removeItem(at: VillageGlimpse.folder!)
    }
    // 마을이 다 지어지고 모두 들어올 때까지 기다린다.
    func settle() {
        driven = true
        wait { self.world != nil && self.view?.open == true }
        guard world != nil, view != nil else { print("Failed: the village did not open"); exit(1) }
        _ = world.rate(); spin(0.6)
        driven = world.rate().frames > 2
        // 직접 옮길 때는 화면이 드문드문 그려지며 같은 마을을 겹쳐 움직이지 않게 한다.
        if !driven { view.delegate = nil }
        wait { self.host.shown && self.world.residentCount == self.store.allPets.count }
        run(0.5)
    }

    // MARK: 마을에 알린 것

    func told<T>(_ label: String) -> T? { hidden("told", of: host, as: Any.self).flatMap { hidden(label, of: Mirror(reflecting: $0).displayStyle == .optional ? Mirror(reflecting: $0).children.first!.value : $0) } }
    var folks: [VillageFolk] { told("folks") ?? [] }
    var folk: VillageFolk? { folks.first { $0.id == store.current?.id } }
    var served: Bool { dish != nil }
    // 큰 집의 진열대에 놓인 아이템의 수.
    var stand: Int {
        guard let box: VillageGoods = hidden("goods", of: world!), let list = Mirror(reflecting: box).children.first(where: { $0.label == "goods" })?.value else { return -1 }
        return Mirror(reflecting: list).children.count
    }
    // 앞에 놓인 음식.
    var dish: SCNNode? {
        guard let box = hidden("dish", of: world!, as: Any.self), let meal = Mirror(reflecting: box).children.first?.value else { return nil }
        return Mirror(reflecting: meal).children.compactMap { $0.value as? SCNNode }.first
    }

    // MARK: 키와 마우스

    func key(_ code: UInt16, _ letter: String, down: Bool, flags: NSEvent.ModifierFlags = []) -> NSEvent {
        NSEvent.keyEvent(with: down ? .keyDown : .keyUp, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: letter, charactersIgnoringModifiers: letter, isARepeat: false, keyCode: code)!
    }
    // 키를 잠깐 누르고, 그동안 간 만큼을 돌려준다.
    func press(_ code: UInt16, _ letter: String, _ seconds: Double = 0.7) -> SIMD3<Float> {
        let before = hero.at
        NSApp.sendEvent(key(code, letter, down: true)); run(seconds)
        NSApp.sendEvent(key(code, letter, down: false)); run(0.4)
        return hero.at - before
    }
    func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat, clicks: Int = 1) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1)!
    }
    func drag(from x: CGFloat, _ y: CGFloat, by dx: Int, _ dy: Int) {
        view.mouseDown(with: mouse(.leftMouseDown, x, y))
        for step in 1...10 {
            let event = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDragged, mouseCursorPosition: CGPoint(x: x + CGFloat(step * dx), y: y - CGFloat(step * dy)), mouseButton: .left)!
            event.setIntegerValueField(.mouseEventDeltaX, value: Int64(dx)); event.setIntegerValueField(.mouseEventDeltaY, value: Int64(dy))
            view.mouseDragged(with: NSEvent(cgEvent: event)!); run(0.03)
        }
        view.mouseUp(with: mouse(.leftMouseUp, x, y)); run(0.2)
    }
}

// 같은 쪽을 보는 두 면이 한 평면에 겹쳐 얼룩덜룩하게 번갈아 비치는 데를 찾는다. 다른 덩어리 속에 묻혀 보이지 않는 것과 색이 같은 것은 뺀다.
private enum VillageFaces {
    // 땅과 집과 살림과 등대섬. 바람에 흔들리는 풀과 꽃은 뺀다.
    static func village() -> [VillageMesh] {
        let plan = VillagePlan(), chunks = (0..<VillageTerrain.chunks * VillageTerrain.chunks).map { ($0 % VillageTerrain.chunks, $0 / VillageTerrain.chunks) }
        return [plan.home, plan.islet] + plan.props + chunks.flatMap { [plan.terrain.tops($0, $1), plan.terrain.sides($0, $1, canvas: plan.canvas)] }
    }

    struct Face { let sign: Float, plane: Float, low: SIMD2<Float>, high: SIMD2<Float>, color: SIMD3<Float> }
    // 면이 놓인 축과, 그 축에서 내려다본 8칸 네모의 자리.
    struct Cell: Hashable { let axis: Int, x: Int, y: Int }

    static func doubled(_ meshes: [VillageMesh]) -> [String] {
        var cells: [Cell: [Face]] = [:]
        for mesh in meshes {
            for at in stride(from: 0, to: mesh.indices.count - 5, by: 6) {
                let ids = Set(mesh.indices[at..<at + 6]).sorted()
                guard ids.count == 4 else { continue }
                // 나뭇잎처럼 결을 둥글린 면도 있어, 꼭짓점에 적힌 쪽이 아니라 세모가 놓인 쪽을 본다.
                let v = ids.map { mesh.vertices[Int($0)] }, turn = (0..<3).map { mesh.vertices[Int(mesh.indices[at + $0])].place }, n = simd_cross(turn[1] - turn[0], turn[2] - turn[0])
                let low = v.map(\.place).reduce(SIMD3(repeating: .infinity), simd_min), high = v.map(\.place).reduce(SIMD3(repeating: -.infinity), simd_max), shade = v[0].shade
                guard let axis = (0..<3).first(where: { high[$0] - low[$0] < 0.001 }) else { continue }
                let a = (axis + 1) % 3, b = (axis + 2) % 3
                let face = Face(sign: n[axis] > 0 ? 1 : -1, plane: low[axis], low: SIMD2(low[a], low[b]), high: SIMD2(high[a], high[b]), color: SIMD3(shade.x, shade.y, shade.z))
                for x in Int((face.low.x / 8).rounded(.down))...Int((face.high.x / 8).rounded(.down)) { for y in Int((face.low.y / 8).rounded(.down))...Int((face.high.y / 8).rounded(.down)) { cells[Cell(axis: axis, x: x, y: y), default: []].append(face) } }
            }
        }
        var found = Set<String>()
        for (cell, list) in cells {
            let sorted = list.sorted { $0.plane < $1.plane }
            for i in sorted.indices {
                let p = sorted[i]
                // 아래를 보는 면은 올려다볼 수 있는 높이에 있는 것만 본다. 땅과 마루에 놓인 것의 밑면은 보이지 않는다.
                for q in sorted[(i + 1)...].prefix(while: { $0.plane - p.plane < 0.03 }) where q.sign == p.sign && (cell.axis != 1 || p.sign > 0) {
                    let low = simd_max(p.low, q.low), high = simd_min(p.high, q.high), plane = max(p.plane * p.sign, q.plane * p.sign) * p.sign
                    guard high.x - low.x > 0.2, high.y - low.y > 0.2, (high.x - low.x) * (high.y - low.y) > 1, simd_length(p.color - q.color) > 0.03 else { continue }
                    let at = (low + high) / 2 + SIMD2(0.013, 0.017)
                    // 다른 칸에서도 똑같이 찾은 자리는 한 번만 센다.
                    guard Int((at.x / 8).rounded(.down)) == cell.x, Int((at.y / 8).rounded(.down)) == cell.y else { continue }
                    // 바깥으로 나가며 빠져나오는 면이 들어서는 면보다 많으면 덩어리 속이다.
                    let deep = sorted.filter { $0.low.x < at.x && $0.high.x > at.x && $0.low.y < at.y && $0.high.y > at.y && ($0.plane - plane) * p.sign > 0.12 }.reduce(0) { $0 + $1.sign * p.sign }
                    if deep > 0 { continue }
                    found.insert("\(["x", "y", "z"][cell.axis])\(p.sign > 0 ? "+" : "-") \(plane) at \(at)")
                }
            }
        }
        return found.sorted()
    }
}

@main
struct VillageChecks {
    @MainActor static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        precondition(!PetSceneController.modelIDs.isEmpty, "검증 번들에 모델 JSON이 필요합니다")
        // 마지막 모습은 임시 폴더에 남긴다. 사용자의 캐시는 건드리지 않는다.
        let folder = FileManager.default.temporaryDirectory.appending(path: "eolla.check-village.\(UUID().uuidString)", directoryHint: .isDirectory)
        VillageGlimpse.folder = folder
        // 마을 하나가 수백 MB라 검사마다 치운다.
        // 처음 연 화면을 보는 snap이 맨 앞이다. 그다음부터는 앞의 창에서 있던 자리를 이어받는다.
        // 이름을 주면 그 검사만 돈다. 서로 기대지 않으므로, 여러 묶음으로 나누어 식별자가 다른 번들에서 한꺼번에 돌릴 수 있다(docs/pet-development.md).
        let all: [(name: String, run: @MainActor () -> Void)] = [("snap", snap), ("controls", controls), ("glimpse", glimpse), ("changes", changes), ("eggs", eggs), ("photo", photo), ("farewell", farewell), ("meals", meals), ("camera", camera), ("slopes", slopes), ("sight", sight), ("walls", walls), ("doorway", doorway), ("tags", tags), ("house", house), ("shelf", shelf), ("gaze", gaze), ("soles", soles), ("bars", bars), ("leaps", leaps), ("steps", steps), ("traps", traps), ("neighbours", neighbours), ("homing", homing), ("crowds", crowds), ("fire", fire), ("voyage", voyage), ("veils", veils), ("sizes", sizes), ("birds", birds), ("flight", flight), ("flocks", flocks), ("skies", skies), ("calm", calm), ("panels", panels), ("page", page), ("outfits", outfits), ("dressing", dressing), ("light", light), ("lamps", lamps)]
        let picked = Set(CommandLine.arguments.dropFirst()), unknown = picked.subtracting(all.map(\.name))
        precondition(unknown.isEmpty, "모르는 검사: \(unknown.sorted())")
        for check in all where picked.isEmpty || picked.contains(check.name) { autoreleasepool { check.run() } }
        VillageGlimpse.finish()
        try? FileManager.default.removeItem(at: folder)
        VillageGuide.shared.reset()
        UserDefaults.standard.removeObject(forKey: zoomKey)
        Home.suites.forEach(UserDefaults.standard.removePersistentDomain(forName:))
        print(failures == 0 ? "Passed: village" + (picked.isEmpty ? "" : " (\(picked.sorted().joined(separator: ", ")))") : "Failed: \(failures)")
        exit(failures == 0 ? 0 : 1)
    }

    // MARK: 조작, 쉬기, 여닫기

    // 스크롤로 맞춘 거리(VillageHost.zoomKey).
    static let zoomKey = "eolla.village.zoom"

    @MainActor static func controls() {
        VillageGuide.shared.reset()
        UserDefaults.standard.removeObject(forKey: zoomKey)
        let home = Home { store in
            store.habitat.current = pet("mackerel", "주인공")
            store.habitat.collection = ["corgi", "snow", "gecko", "harp", "forest", "eagle"].enumerated().map { pet($1, "펫\($0)") }
        }
        home.settle()
        let guide = VillageGuide.shared, faced = home.hero.turn
        check("W walks away from the camera", home.press(13, "w").z < -5)
        check("walking is remembered for the hint", guide.tried == [.walk])
        check("S walks back", home.press(1, "s").z > 5)
        check("A walks left", home.press(0, "a", 0.5).x < -2)
        check("D walks right", home.press(2, "d", 0.6).x > 2)
        for (code, name) in [(126, "up"), (125, "down"), (123, "left"), (124, "right")] as [(UInt16, String)] { check("arrow \(name)", simd_length(home.press(code, "", 0.6)) > 2) }
        check("the same key works while typing Korean", simd_length(home.press(13, "ㅈ")) > 3)
        // 걷기 시작하면 네 모서리가 바로 비고, 가만히 서면 돌아온다. 톡톡 두드려 걷는 동안에는 깜빡이지 않고, 둘러보기만 할 때는 그대로 있다.
        let strolls = !NSWorkspace.shared.isVoiceOverEnabled && !NSWorkspace.shared.isSwitchControlEnabled
        home.run(1.5)
        func covers() -> Int { var count = 0; home.world.tell { count = $0.covers.count }; return count }
        let shown = covers()
        check("the corners show while the pet stands", !home.host.strolling && shown > 3, "\(shown)")
        NSApp.sendEvent(home.key(13, "w", down: true)); spin(0.05)
        check("the corners hide as the pet starts to walk", home.host.strolling == strolls && (covers() == 0) == strolls, "\(covers())")
        home.run(1.3)
        check("the hidden buttons cannot be pressed", (home.hosting.hitTest(NSPoint(x: 100, y: 120)) === home.view) == strolls)
        check("the corners stay hidden while the pet walks", home.host.strolling == strolls)
        NSApp.sendEvent(home.key(13, "w", down: false))
        // 온 만큼 돌아가며 두드린다.
        for _ in 0..<4 {
            home.run(0.25)
            check("the corners do not flicker between taps", home.host.strolling == strolls)
            NSApp.sendEvent(home.key(1, "s", down: true)); home.run(0.3)
            NSApp.sendEvent(home.key(1, "s", down: false))
        }
        home.run(0.2)
        check("the corners wait a moment", home.host.strolling == strolls)
        home.run(1.1)
        check("the corners come back once the pet stands", !home.host.strolling && covers() == shown && home.hosting.hitTest(NSPoint(x: 100, y: 120)) !== home.view, "\(covers())")
        // 마주 보는 두 키는 서로 지운다.
        var was = home.hero.at
        for code in [13, 1] as [UInt16] { NSApp.sendEvent(home.key(code, "", down: true)) }
        home.run(0.6)
        check("opposite keys cancel", simd_distance(home.hero.at, was) < 0.6, "\(was) to \(home.hero.at)")
        for code in [13, 1] as [UInt16] { NSApp.sendEvent(home.key(code, "", down: false)) }
        home.run(0.3)
        // 마을의 것이 아닌 키.
        for flags in [.command, .control, .option] as [NSEvent.ModifierFlags] { check("shortcuts are left alone", !home.keys.key(home.key(13, "w", down: true, flags: flags))) }
        for code in [15, 53, 36, 48] as [UInt16] { check("other keys are left alone", !home.keys.key(home.key(code, "", down: true))) }
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 100, height: 20))
        home.hosting.addSubview(field); home.window.makeFirstResponder(field)
        check("typing is left alone", home.window.firstResponder is NSText && !home.keys.key(home.key(13, "w", down: true)))
        home.window.makeFirstResponder(nil); field.removeFromSuperview()
        // 키를 뗀 것을 알 수 없는 때에는 놓은 것으로 친다.
        NSApp.sendEvent(home.key(13, "w", down: true)); home.run(0.3)
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: home.window); home.run(0.6)
        was = home.hero.at; home.run(0.4)
        check("losing the key window stops walking", simd_distance(home.hero.at, was) < 0.3)

        // 스페이스로 뛰고, 누르고 있으면 닿을 때마다 다시 뛴다. 모서리는 그대로 있다. Shift를 누르면 처음부터 빨리 달린다.
        func rise(_ seconds: Double) -> (peak: Float, hops: Int) {
            let ground = home.hero.at.y
            var peak: Float = 0, hops = 0, up = false
            for _ in 0..<Int(seconds / 0.03) {
                home.run(0.03)
                let high = home.hero.at.y - ground
                peak = max(peak, high)
                if high > 2, !up { (up, hops) = (true, hops + 1) } else if high < 1 { up = false }
            }
            return (peak, hops)
        }
        NSApp.sendEvent(home.key(49, " ", down: true)); NSApp.sendEvent(home.key(49, " ", down: false))
        var jumped = rise(1)
        check("space jumps once", jumped.peak > 8 && jumped.hops == 1 && guide.tried.contains(.jump), "\(jumped)")
        check("jumping leaves the corners alone", !home.host.strolling)
        NSApp.sendEvent(home.key(49, " ", down: true))
        jumped = rise(2.4)
        NSApp.sendEvent(home.key(49, " ", down: false)); home.run(0.8)
        check("holding space keeps jumping", jumped.hops >= 3, "\(jumped)")
        for flags in [.command, .control, .option] as [NSEvent.ModifierFlags] { check("shortcuts with space are left alone", !home.keys.key(home.key(49, " ", down: true, flags: flags))) }
        // 빈길에 세워 두고 남쪽으로 갔다가 돌아오며, 같은 시간 동안 간 거리를 견준다. 지나가던 이웃에 걸리면 덜 가므로 더 멀리 간 쪽을 본다.
        let lane = VillagePaths(VillagePlan()).grid
        func dash(_ flags: NSEvent.ModifierFlags) -> Float {
            if let id = home.store.current?.id { actors(home.world)[id]?.put(SIMD3(-40, 0, 44), yaw: 0, grid: lane) }
            home.run(0.2)
            return [(1, "s"), (13, "w")].map { (code: UInt16, letter: String) in
                let before = home.hero.at
                NSApp.sendEvent(home.key(code, letter, down: true, flags: flags)); home.run(0.9)
                NSApp.sendEvent(home.key(code, letter, down: false, flags: flags)); home.run(0.5)
                return simd_distance(home.hero.at, before)
            }.max() ?? 0
        }
        let ran = dash([]), sprinted = dash(.shift)
        check("shift runs much faster", sprinted > ran * 1.5 && guide.tried.contains(.run), "\(ran) and \(sprinted)")

        // 시선은 손으로만 돈다. Q와 E로 돌리고, 끌어서도 둘러본다. 제목 막대 자리는 창의 것이다.
        var looked = home.hero
        check("walking does not turn the view", looked.turn == faced, "\(faced) \(looked.turn)")
        _ = home.press(12, "q", 0.5)
        check("Q looks left without walking", home.hero.turn > looked.turn + 0.5 && simd_distance(home.hero.at, looked.at) < 0.3 && guide.tried.contains(.look), "\(looked.turn) to \(home.hero.turn)")
        looked = home.hero
        _ = home.press(14, "e", 0.5)
        check("E looks right", home.hero.turn < looked.turn - 0.5, "\(looked.turn) to \(home.hero.turn)")
        looked = home.hero
        home.drag(from: 600, 300, by: 12, 0)
        check("dragging looks around", home.hero.turn < looked.turn - 0.4)
        looked = home.hero
        home.drag(from: 600, 300, by: 0, -8)
        check("dragging looks up", home.hero.tilt < looked.tilt - 0.05)
        // 위아래로 밀면 가까이 보고 멀리 본다. 맞춘 거리는 앱을 다시 켜도 이어진다. 옆으로 밀면 거리는 그대로 두고 둘러본다.
        func scroll(_ x: Int32, _ y: Int32) {
            for _ in 0..<10 { home.view.scrollWheel(with: NSEvent(cgEvent: CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: y, wheel2: x, wheel3: 0)!)!); home.run(0.03) }
            home.run(1.6)
        }
        // 앞에서 끈 만큼을 다 돌 때까지 기다린다.
        home.run(1)
        check("the first distance is the usual one", home.hero.zoom == 1, "\(home.hero.zoom)")
        for (name, pixels) in [("closer", 9), ("away", -20)] as [(String, Int32)] {
            looked = home.hero
            scroll(2, pixels)
            check("scrolling goes \(name)", pixels > 0 ? home.hero.zoom < looked.zoom - 0.2 : home.hero.zoom > looked.zoom + 0.3, "\(looked.zoom) to \(home.hero.zoom)")
            check("scrolling \(name) does not turn the view", home.hero.turn == looked.turn)
            check("the distance is remembered after going \(name)", abs(UserDefaults.standard.double(forKey: zoomKey) - Double(home.hero.zoom)) < 0.01, "\(UserDefaults.standard.double(forKey: zoomKey)) for \(home.hero.zoom)")
        }
        looked = home.hero
        scroll(12, 3)
        check("scrolling sideways looks around", abs(home.hero.turn - looked.turn) > 0.3 && home.hero.zoom == looked.zoom, "\(looked.turn) to \(home.hero.turn), \(looked.zoom) to \(home.hero.zoom)")
        looked = home.hero
        home.drag(from: 640, Home.size.height - 10, by: 12, 0)
        check("the title bar moves the window", home.window.drags == 1 && abs(home.hero.turn - looked.turn) < 0.02)
        // hitTest는 창의 왼쪽 아래에서 센 자리를 받는다. 버튼은 누를 수 있고, 글 위에서는 마을을 끌 수 있다.
        check("the middle belongs to the village", home.hosting.hitTest(NSPoint(x: 640, y: 360)) === home.view)
        for (name, x, y) in [("hide", 200, 68), ("snack", 100, 120), ("water", 280, 120), ("collection", 970, 648)] as [(String, CGFloat, CGFloat)] { check("the \(name) button stays on top", home.hosting.hitTest(NSPoint(x: x, y: y)) !== home.view) }
        check("the rename button stays on top", stride(from: CGFloat(60), to: 420, by: 6).contains { home.hosting.hitTest(NSPoint(x: $0, y: 600)) !== home.view })
        for (name, x, y) in [("together", 80, 645), ("name", 70, 600), ("status", 90, 550)] as [(String, CGFloat, CGFloat)] { check("the village can be dragged over the \(name)", home.hosting.hitTest(NSPoint(x: x, y: y)) === home.view) }
        // 이웃의 이름표를 거둘 자리를 마을도 안다. 여기는 왼쪽 위에서 센 자리다.
        for (name, x, y) in [("care", 100, 600), ("header", 970, 72), ("identity", 70, 120), ("links", 1200, 686)] as [(String, CGFloat, CGFloat)] { check("the village knows where the \(name) is", home.host.covers[name]?.contains(CGPoint(x: x, y: y)) == true, "\(home.host.covers)") }
        // 가리키기와 바꾸기.
        home.run(0.3)
        if let main = home.world.picks.first(where: \.main) {
            home.view.mouseMoved(with: home.mouse(.mouseMoved, main.rect.midX, Home.size.height - main.rect.midY)); home.run(0.2); spin(0.1)
            check("the pointer changes over a pet", home.host.pointed)
            home.view.mouseExited(with: home.mouse(.mouseMoved, 0, 0)); spin(0.1)
            check("the pointer changes back", !home.host.pointed)
        } else { check("the hero can be picked", false) }
        let other = home.store.habitat.collection[2]
        home.host.choose(other.id); home.run(1.6)
        check("a neighbour becomes the hero", home.store.current?.id == other.id && home.hero.id == other.id && home.world.residentCount == 7)
        // 날기는 나는 새를 데리고 있을 때만 알려 준다(skies).
        check("every hint is done", guide.tried == Set(VillageGuide.Step.allCases).subtracting([.fly, .dive]), "\(guide.tried)")
        check("the new hero walks", simd_length(home.press(13, "w")) > 3)

        // 보이지 않으면 쉰다.
        home.window.seen = false
        NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: home.window); spin(0.3)
        check("a hidden window rests the village", !home.view.isPlaying)
        home.window.seen = true
        NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: home.window); spin(0.3)
        check("a visible window wakes it", home.view.isPlaying)

        // 닫으면 허물고, 다시 열면 있던 자리에서 이어진다.
        let left = home.hero
        for _ in 0..<3 {
            weak let old = home.world
            autoreleasepool { home.host.close() }
            spin(1.4)
            check("closing frees the village", old == nil && home.view == nil)
            home.host.open(home.store); home.settle()
            check("reopening continues at the same place", simd_distance(home.hero.at, left.at) < 8 && home.hero.id == left.id)
        }
        home.host.close(); home.window.orderOut(nil); home.window.contentView = nil; spin(0.5)
        print("Checked: controls, resting, closing and reopening")
    }

    // 창을 닫을 때 남긴 모습이 다시 열자마자 보이고, 마을이 다 지어지면 다들 그 자리와 자세로 이어진다(VillageGlimpse).
    @MainActor static func glimpse() {
        let home = Home { store in
            store.habitat.current = pet("corgi", "주인공")
            store.habitat.collection = ["snow", "gecko", "poodle", "owl", "tortoise"].enumerated().map { pet($1, "펫\($0)") }
        }
        home.settle()
        home.run(3)
        home.world.tell { $0.way = SIMD2(-0.4, 1) }; home.run(1); home.world.tell { $0.way = .zero }; home.run(1.5)
        func shut() -> (place: VillageWorld.Place, spots: [UUID: VillageActor.Stance])? {
            let before = actors(home.world), place = home.world.lastPlace
            home.host.close(); VillageGlimpse.finish()
            return place.map { ($0, before.mapValues(\.stance)) }
        }
        guard let left = shut(), let saved = VillageGlimpse.last() else { check("closing keeps the last look", false); return }
        check("the memo holds everybody", saved.memo.place.id == left.place.id && saved.memo.place.others.count == 5, "\(saved.memo.place.others.count)")
        check("the picture fills the window", saved.image.map { $0.width >= Int(Home.size.width) && $0.height >= Int(Home.size.height) - 60 } ?? false, "\(saved.image.map { "\($0.width)x\($0.height)" } ?? "none")")
        // 여는 그 자리에서 바로 있어야 한다. 마을은 아직 짓는 중이다.
        home.host.open(home.store)
        check("the last look is there at once", home.host.glimpse != nil && home.world == nil)
        home.settle()
        spin(VillageHost.fade * 2 + 0.3)
        check("the picture is dropped when the village is up", home.host.glimpse == nil && home.host.shown)
        let back = actors(home.world)
        check("the current pet and the camera stay put", simd_distance(home.hero.at, left.place.at) < 3 && abs(VillageActor.wrap(home.hero.turn - left.place.turn)) < 0.02, "\(home.hero.at) \(left.place.at)")
        let far = saved.memo.place.others.compactMap { id, spot in back[id].map { simd_distance($0.at, spot.at) } }
        // 다시 열린 뒤 몇 걸음은 걸었을 수 있다.
        check("neighbours stay where they were", far.count == 5 && far.allSatisfy { $0 < 45 }, "\(far)")

        // 지금과 다르면 그림을 쓰지 않는다. 있던 자리는 그대로 쓴다.
        for (name, edit, undo) in [
            ("another pet", { home.store.bringOut(id: home.store.habitat.collection[0].id, source: "village") }, {}),
            ("another coat", { home.store.habitat.current?.color = home.store.habitat.current?.color == "black" ? "white" : "black" }, {}),
            ("nightfall", { home.host.hour = 22 }, { home.host.hour = 11 })] as [(String, () -> Void, () -> Void)] {
            guard shut() != nil else { check("closing with \(name)", false); continue }
            edit()
            home.host.open(home.store)
            check("no old picture after \(name)", home.host.glimpse == nil)
            undo()
            home.settle()
        }
        // 그림이 보이는 동안 누른 키도 잊지 않는다. 마을이 보이자마자 걷기 시작하고 떼면 멈춘다(사용자 요청, 2026-12-30).
        if shut() != nil {
            home.host.open(home.store)
            let early = home.world == nil
            NSApp.sendEvent(home.key(13, "w", down: true))
            home.settle()
            let from = home.hero.at
            home.run(0.5)
            check("a key held before the village is up moves the pet", early && simd_distance(home.hero.at, from) > 5, "\(from) \(home.hero.at)")
            NSApp.sendEvent(home.key(13, "w", down: false)); home.run(1)
            let still = home.hero.at
            home.run(0.4)
            check("letting go stops the pet", simd_distance(home.hero.at, still) < 0.5, "\(still) \(home.hero.at)")
        }
        // 망가진 파일과 없는 파일은 그냥 넘어간다.
        guard shut() != nil, let file = VillageGlimpse.folder?.appending(path: "last.plist") else { return }
        try? Data("broken".utf8).write(to: file)
        home.host.open(home.store)
        check("a broken file is ignored", home.host.glimpse == nil)
        home.settle()
        // 앱을 다시 켠 것처럼 기억을 비우면 파일만 보고 이어진다. 앞의 창과 상관없이 자리와 자세가 남는다.
        home.world.tell { $0.way = SIMD2(1, 0.2) }; home.run(0.8); home.world.tell { $0.way = .zero }; home.run(1)
        let last = shut()
        check("a new launch finds the place in the file", last.map { simd_distance(VillageGlimpse.last()?.memo.place.at ?? .zero, $0.place.at) < 3 } ?? false)
        home.window.orderOut(nil); home.window.contentView = nil; spin(0.3)
        print("Checked: the last look")
    }

    // MARK: 단체 사진

    @MainActor static func minds(_ world: VillageWorld) -> [UUID: VillageMind] {
        guard let residents = Mirror(reflecting: world).children.first(where: { $0.label == "residents" })?.value else { return [:] }
        return Dictionary(uniqueKeysWithValues: Mirror(reflecting: residents).children.compactMap { item in
            let pair = Mirror(reflecting: item.value).children.map(\.value)
            guard pair.count == 2, let id = pair[0] as? UUID, let mind: VillageMind = hidden("mind", of: pair[1]) else { return nil }
            return (id, mind)
        })
    }
    private final class Shots { var list: [VillagePhoto.Shot] = [] }

    // 관리 창에서 사진기를 누른다. 모서리가 비고, 다 찍으면 돌아온다.
    @MainActor static func snap() {
        let home = Home { store in
            store.habitat.current = pet("corgi", "주인공")
            store.habitat.collection = ["snow", "gecko", "poodle"].enumerated().map { pet($1, "펫\($0)") }
        }
        home.settle()
        home.run(0.6)
        let quiet = NSWorkspace.shared.isVoiceOverEnabled || NSWorkspace.shared.isSwitchControlEnabled, window = CGRect(origin: .zero, size: Home.size)
        guard let pick = home.world.picks.first(where: \.photo) else { check("the camera is on the first screen", false); return }
        check("the camera and its label are on the first screen", window.contains(pick.rect) && window.contains(pick.label) && pick.label.maxY <= pick.rect.minY + 8, "\(pick)")
        check("the camera stands beside the current pet", home.world.picks.first(where: \.main).map { !$0.rect.intersects(pick.rect) } ?? false)
        for spot in [CGPoint(x: pick.label.midX, y: pick.label.midY), CGPoint(x: pick.rect.midX, y: pick.rect.midY)] { check("the label and the camera are both buttons", home.world.pick(at: spot)?.photo == true) }
        let x = pick.label.midX, y = Home.size.height - pick.label.midY
        home.view.mouseDown(with: home.mouse(.leftMouseDown, x, y)); home.view.mouseUp(with: home.mouse(.leftMouseUp, x, y))
        home.run(0.4)
        check("a click empties the corners", home.host.posing != quiet)
        check("the camera is put away", !home.world.picks.contains(where: \.photo))
        home.wait(14) { minds(home.world).values.allSatisfy(\.seated) }
        check("everybody comes", minds(home.world).values.allSatisfy(\.seated))
        check("it does not end by itself", home.host.shooting)
        // 사진기를 두 번 누른 것은 한 번으로 치고, 빈 데를 누르면 끝난다.
        func click(_ x: CGFloat, _ y: CGFloat, count: Int = 1) { home.view.mouseDown(with: home.mouse(.leftMouseDown, x, y, clicks: count)); home.view.mouseUp(with: home.mouse(.leftMouseUp, x, y, clicks: count)); home.run(0.3) }
        click(1100, 600, count: 2)
        check("a double click does not end it", home.host.shooting)
        click(1100, 600)
        check("a click on the sky ends it", !home.host.shooting && !home.host.posing && minds(home.world).values.allSatisfy { $0.seat == nil })
        home.wait(4) { home.world.picks.contains(where: \.photo) }
        check("the camera comes back", home.world.picks.contains(where: \.photo))
        // 찍는 도중에 닫아도 다시 열면 여느 때와 같다.
        home.host.takePhoto(); home.run(3)
        home.host.close(); VillageGlimpse.finish()
        check("closing in the middle of a photo ends it", !home.host.posing)
        home.host.open(home.store); home.settle()
        let eye = home.world.camera.simdPosition
        check("the camera is back behind the pet", simd_distance(eye, home.hero.at) < 90 && minds(home.world).values.allSatisfy { $0.seat == nil }, "\(simd_distance(eye, home.hero.at))")
        home.host.close(); home.window.orderOut(nil); home.window.contentView = nil; spin(0.3)
        print("Checked: the camera button")
    }

    // 어디에 흩어져 있든 모두 제자리에 모여 이쪽을 보고, 10초 뒤에 흩어진다.
    @MainActor static func photo() {
        let kinds = ["corgi", "snow", "gecko", "harp", "forest", "eagle", "sparrow", "owl", "seagull", "poodle", "persian", "spotted", "frilled", "tortoise", "walrus", "chowchow", "mackerel", "bichon"]
        // 자리만 따로 셈해 본다. 몇 마리가 어떤 크기로 모여도 서로 겹치지 않고 땅 위에 있으며 화면에 다 담긴다.
        guard let grid = land() else { return }
        var random = VillageRandom(5)
        for count in [1, 2, 3, 4, 5, 7, 9, 12, 16, 24, 40] { for round in 0..<6 {
            let guests = (0..<count).map { index in
                // 작은 펫이 많고 바다코끼리만 한 펫은 드물다.
                let height = 3 + 31 * pow(random.range(0, 1), 2), reach = height * random.range(0.3, 0.75)
                return VillagePhoto.Guest(id: UUID(), height: height, girth: height * random.range(0.25, 0.42), reach: reach, snout: reach * random.range(0.8, 1.1), main: index == 0, sits: true)
            }
            let seats = VillagePhoto.seats(guests), way = SIMD2(sin(VillagePhoto.turn), cos(VillagePhoto.turn)), side = SIMD2(way.y, -way.x)
            check("everyone has a seat", seats.count == count)
            var bad: [String] = []
            for (index, a) in guests.enumerated() {
                guard let at = seats[a.id]?.at else { continue }
                if grid.solid(at.x, at.y) || grid.water(at.x, at.y) != nil { bad.append("blocked \(at)") }
                for b in guests[(index + 1)...] {
                    guard let to = seats[b.id]?.at else { continue }
                    // 몸의 네모끼리 겹치지 않는다. 코에서 꼬리까지가 앞뒤, 너비가 좌우다.
                    let aside = abs(simd_dot(to - at, side)), nose = simd_dot(at, way) + a.snout, other = simd_dot(to, way) + b.snout
                    if aside < a.girth + b.girth, nose - 2 * a.reach < other, other - 2 * b.reach < nose { bad.append("touching") }
                }
            }
            check("seats for \(count) are clear (\(round))", bad.isEmpty, "\(bad.prefix(3))")
            for aspect in [Float(16) / 9, 1.2, 2.4] {
                let view = VillagePhoto.view(guests, seats, fov: 54 * .pi / 180, aspect: aspect) { grid.floor($0.x, $0.y) }, back = view.facing.inverse, tall = tan(Float(27) * .pi / 180)
                let out = guests.filter { guest in
                    let at = seats[guest.id]!.at, floor = grid.floor(at.x, at.y)
                    return [Float(0), guest.height].contains { up in [Float(-1), 1].contains { let q = at + side * (guest.girth * $0), p = back.act(SIMD3(q.x, floor + up, q.y) - view.eye); return p.z > -4 || abs(p.x) > -p.z * tall * aspect * 0.97 || abs(p.y) > -p.z * tall * 0.97 } }
                }
                check("\(count) pets fit in a \(aspect) window", out.isEmpty, "\(out.count) are outside")
            }
        } }

        for (count, start, seconds) in [(1, VillagePlan.spawn, 3.0), (6, VillagePlan.spawn, 24), (14, SIMD3<Float>(-60, 16, -30), 40), (24, SIMD3(560, 0, 60), 16)] {
            let pets = (0..<count).map { pet(kinds[$0 % kinds.count], "펫\($0)") }, world = open(pets, at: start), shots = Shots(), aspect = Float(Home.size.width / Home.size.height), tall = tan(Float(27) * .pi / 180)
            fill(world, count); run(world, seconds)
            world.onPhoto = { shots.list.append($0) }
            let names = "\(count) pets"
            world.post(.photo); run(world, 0.1)
            check("\(names): gathering is told", shots.list == [.gathering])
            var gathered = 0.0
            while !shots.list.contains(.ready), gathered < 20 { run(world, 0.1); gathered += 0.1 }
            let minds = minds(world), late = pets.filter { minds[$0.id]?.seated != true }
            check("\(names): together within \(VillagePhoto.patience) seconds", gathered < Double(VillagePhoto.patience) + 0.3 && late.count <= count / 12, "\(gathered) \(late.map(\.species))")
            // 늦은 펫도 곧 제자리에 앉는다.
            run(world, late.isEmpty ? 2.5 : 6)
            let folk = actors(world), eye = world.camera.simdPosition, back = world.camera.simdOrientation.inverse
            var bad: [String] = []
            for one in pets {
                guard let actor = folk[one.id], let seat = minds[one.id]?.seat else { bad.append("\(one.species) has no seat"); continue }
                if simd_distance(SIMD2(actor.at.x, actor.at.z), seat.at) > 1 { bad.append("\(one.species) off its seat") }
                if abs(VillageActor.wrap(atan2(eye.x - actor.at.x, eye.z - actor.at.z) - actor.yaw)) > 0.25 { bad.append("\(one.species) looks away") }
                if seat.sits != (actor.stance == .sit) { bad.append("\(one.species) \(actor.stance)") }
                if actor.away || !actor.tag.node.isHidden { bad.append("\(one.species) is cleared or named") }
                let p = back.act(actor.at + SIMD3(0, actor.height * 0.5, 0) - eye)
                if p.z > -8 || abs(p.x) > -p.z * tall * aspect || abs(p.y) > -p.z * tall { bad.append("\(one.species) out of the frame") }
            }
            check("\(names): everyone poses", bad.isEmpty, "\(bad)")
            // 저절로 끝나지 않는다. 걷기 시작하면 바로 끝난다.
            run(world, 25)
            check("\(names): they stay until the pet moves", shots.list == [.gathering, .ready] && self.minds(world).values.allSatisfy { $0.seat != nil }, "\(shots.list)")
            world.tell { $0.way = SIMD2(0, 1) }; run(world, 0.1)
            check("\(names): walking ends the photo", shots.list == [.gathering, .ready, .over] && self.minds(world).values.allSatisfy { $0.seat == nil }, "\(shots.list)")
            run(world, 1); world.tell { $0.way = .zero }
            guard count > 1 else { continue }
            let before = folk.mapValues { SIMD2($0.at.x, $0.at.z) }
            run(world, 9)
            let moved = pets.dropFirst().filter { simd_distance(before[$0.id]!, SIMD2(folk[$0.id]!.at.x, folk[$0.id]!.at.z)) > 30 }.count
            check("\(names): they scatter", moved * 4 >= (count - 1) * 3, "\(moved)")
            check("\(names): nobody passes through others afterwards", folk.values.allSatisfy { !$0.ghost && !$0.posed })
            check("\(names): the camera is behind the pet again", simd_distance(world.camera.simdPosition, folk[pets[0].id]!.at) < 90)
        }

        // 제자리에서 뛰는 것은 사진을 끝내지 않고, 걸으면 끝난다. 모이는 도중에도 그렇다.
        let pets = [pet("corgi", "하나"), pet("snow", "둘"), pet("poodle", "셋"), pet("owl", "넷")]
        do {
            let world = open(pets), shots = Shots()
            fill(world, 4); run(world, 2)
            world.onPhoto = { shots.list.append($0) }
            world.post(.photo); run(world, 9)
            let at = actors(world)[pets[0].id]!.at
            world.tell { $0.leap = true }; run(world, 0.15)
            check("jumping in the photo", actors(world)[pets[0].id]!.aloft)
            run(world, 1)
            check("a jump keeps the seat", !shots.list.contains(.over) && simd_distance(actors(world)[pets[0].id]!.at, at) < 1)
            world.tell { $0.way = SIMD2(0, 1) }; run(world, 1.6)
            check("walking leaves the photo", shots.list.last == .over && simd_distance(actors(world)[pets[0].id]!.at, at) > 8, "\(shots.list)")
            check("the camera follows the pet that left", simd_distance(world.camera.simdPosition, actors(world)[pets[0].id]!.at) < 100)
            world.tell { $0.way = .zero }; run(world, 9)
            check("the photo is over once", shots.list.filter { $0 == .over }.count == 1)
            world.post(.photo); run(world, 1); world.tell { $0.way = SIMD2(1, 0) }; run(world, 0.1)
            check("walking stops the gathering", shots.list.last == .over && pets.allSatisfy { minds(world)[$0.id]?.seat == nil })
            world.tell { $0.way = .zero }; run(world, 3)
            // 부르지 않고 흩으면 아무 일도 없다.
            let told = shots.list.count
            world.post(.scatter); run(world, 0.1)
            check("nothing to end", shots.list.count == told)
            // 찍는 도중에 자라면 새 몸도 줄에 선다.
            world.post(.photo); run(world, 9)
            var grown = pets; grown[2].activeSeconds = 100
            world.tell { $0.folks = grown.map { VillageFolk($0) } }
            for _ in 0..<400 where actors(world)[pets[2].id]?.folk.looksLike(VillageFolk(grown[2])) != true { spin(0.004); run(world, 1 / 60) }
            run(world, 9)
            check("a pet that changed takes its seat again", pets.allSatisfy { minds(world)[$0.id]?.seated == true } && shots.list.last == .ready)
            world.tell { $0.folks = pets.map { VillageFolk($0) } }
            for _ in 0..<400 where actors(world)[pets[2].id]?.folk.looksLike(VillageFolk(pets[2])) != true { spin(0.004); run(world, 1 / 60) }
            // 다시 눌러도, 도중에 또 눌러도 된다.
            world.post(.photo); run(world, 1); world.post(.photo); run(world, 9)
            check("pressing twice", shots.list.last == .ready)
            // 다른 펫으로 바꾸면 끝난다.
            world.tell { $0.current = pets[1].id }; run(world, 3)
            check("changing the pet ends the photo", shots.list.last == .over && pets.allSatisfy { minds(world)[$0.id]?.seat == nil })
            check("the camera follows the new pet", world.lastPlace?.id == pets[1].id && simd_distance(world.camera.simdPosition, actors(world)[pets[1].id]!.at) < 90)
        }
        // 알도 굴러와 함께 찍고, 끝나면 있던 데로 돌아간다.
        do {
            var egg = pet("snow", "알"); egg.hatched = false; egg.activeSeconds = 100
            let world = open([pets[0], egg])
            fill(world, 2); run(world, 2)
            guard let actor = actors(world)[egg.id] else { check("the egg is there", false); return }
            let home = actor.at
            world.post(.photo); run(world, 9)
            // 길은 따로 찾아 오므로, 컴퓨터가 바쁘면 조금 늦게 출발한다.
            for _ in 0..<40 where minds(world)[egg.id]?.seated != true { run(world, 0.1) }
            check("the egg joins", minds(world)[egg.id]?.seated == true && simd_distance(actor.at, home) > 10, "\(actor.at) from \(home)")
            world.post(.scatter); run(world, 40)
            check("the egg rolls back home", simd_distance(actor.at, home) < 12, "\(simd_distance(actor.at, home))")
        }
        // 알을 데리고 있어도 찍는다.
        do {
            var egg = pet("snow", "알"); egg.hatched = false; egg.activeSeconds = 100
            let world = open([egg, pets[0], pets[2]]), shots = Shots()
            fill(world, 3); run(world, 1)
            world.onPhoto = { shots.list.append($0) }
            world.post(.photo); run(world, 9)
            check("a photo with the egg in hand", minds(world)[egg.id]?.seated == true && shots.list == [.gathering, .ready])
        }
        // 움직임을 줄였으면 달려오지 않고 바로 자리에 서고, 끝나면 있던 자리에 돌아가 있다.
        do {
            let world = open(pets, calm: true), shots = Shots()
            fill(world, 4); run(world, 2)
            world.onPhoto = { shots.list.append($0) }
            let before = actors(world).mapValues(\.at)
            world.post(.photo); run(world, 0.2)
            check("a calm photo is ready at once", shots.list == [.gathering, .ready])
            let lined = actors(world).mapValues(\.at), eye = world.camera.simdPosition
            run(world, 6)
            check("nobody moves in a calm photo", actors(world).allSatisfy { simd_distance($0.value.at, lined[$0.key]!) < 1 } && simd_distance(world.camera.simdPosition, eye) < 0.5)
            for _ in 0..<150 where world.busy { run(world, 0.2) }
            check("a calm photo rests while it waits", !world.busy && shots.list.last == .ready)
            world.tell { $0.way = SIMD2(0, 1) }; run(world, 0.1); world.tell { $0.way = .zero }; run(world, 0.2)
            check("a calm photo puts the others back", shots.list.last == .over && actors(world).allSatisfy { $0.key == pets[0].id || simd_distance($0.value.at, before[$0.key]!) < 2 }, "\(shots.list)")
            for _ in 0..<150 where world.busy { run(world, 0.2) }
            check("and rests again", !world.busy)
        }
        print("Checked: the group photo")
    }

    // 찍는 동안에는 모인 펫 앞에 선 물건이 사진을 덮지 않고, 다 찍고 흩어질 때는 이웃이 화면을 덮지 않는다.
    // 전에는 가로등 하나가 사진의 한쪽을 덮었고, 카메라가 작은 펫에게 바로 다가서서 곁에 있던 큰 이웃이 코앞을 지나갔다.
    @MainActor static func farewell() {
        let tall = tan(Float(27) * .pi / 180), wide = tall * Float(Home.size.width / Home.size.height)
        // 화면을 고르게 나눈 자리마다 본다. 눈길의 방향은 앞(-z)으로 1칸 갔을 때의 옆과 위다.
        let cells = (0..<32).flatMap { x in (0..<18).map { SIMD2((Float(x) + 0.5) / 16 - 1, (Float($0) + 0.5) / 9 - 1) * SIMD2(wide, tall) } }
        // 이웃의 몸(네모)이 화면을 덮은 몫. 주인공보다 한참 뒤에 있는 이는 뺀다.
        func crowded(_ world: VillageWorld, _ hero: VillageActor, _ others: [VillageActor]) -> Float {
            let eye = world.camera.simdPosition, back = world.camera.simdOrientation.inverse, turn = world.lastPlace?.turn ?? 0, far = simd_distance(eye, hero.at) + 40
            let boxes = others.compactMap { one -> (middle: SIMD2<Float>, half: SIMD2<Float>, left: Float)? in
                let way = one.forward * (one.snout - one.reach), p = back.act(one.at + SIMD3(way.x, one.crown * 0.5, way.y) - eye), side = abs(sin(one.yaw - turn))
                guard p.z < -1, -p.z < far else { return nil }
                return (SIMD2(p.x, p.y) / -p.z, SIMD2(one.reach * side + one.girth * sqrt(max(0, 1 - side * side)), one.crown * 0.5) / -p.z, 1 - one.veil)
            }
            return 1 - cells.reduce(0) { sum, cell in sum + boxes.reduce(1) { let gap = abs(cell - $1.middle); return gap.x < $1.half.x && gap.y < $1.half.y ? $0 * $1.left : $0 } } / Float(cells.count)
        }
        // 앞줄까지의 눈길을 물건이 덮은 몫.
        func covered(_ world: VillageWorld, _ things: [VillageThing]) -> Float {
            let eye = world.camera.simdPosition, face = world.camera.simdOrientation, gone = clearing(world).gone
            let front = minds(world).values.compactMap { $0.seat.map { simd_distance($0.at, SIMD2(eye.x, eye.z)) } }.min() ?? 0
            return cells.reduce(0) { sum, cell in
                let ray = simd_normalize(face.act(SIMD3(cell.x, cell.y, -1)))
                return sum + (stride(from: Float(1), to: front - 8, by: 1.5).contains { far in things.contains { gone[$0.id] ?? 0 < 0.6 && $0.hides(eye + ray * far) } } ? 1 : 0)
            } / Float(cells.count)
        }
        let guests = ["cheese", "walrus", "corgi", "eagle", "nureong", "snow", "poodle", "sparrow"], things = VillagePlan().things.filter { $0.id > UInt8(VillageHome.Piece.stand.rawValue) }
        for (index, kind) in ["gecko", "sparrow", "gecko", "corgi", "gecko"].enumerated() {
            let pets = ([kind] + guests).enumerated().map { pet($1, "펫\($0)") }, world = open(pets, at: SIMD3(20, 16, 100), turn: 0.15), way = [SIMD2<Float>(0, 1), SIMD2(1, 0), SIMD2(0, -1), SIMD2(-1, 0), .zero][index]
            fill(world, pets.count); run(world, 1)
            guard let hero = actors(world)[pets[0].id] else { check("the pet is in the photo", false); return }
            func reach() -> Float { simd_distance(world.camera.simdPosition, hero.at) }
            let near = reach(), shots = Shots(), name = "\(kind), way \(way)"
            world.onPhoto = { shots.list.append($0) }
            world.post(.photo)
            for _ in 0..<100 where !shots.list.contains(.ready) { run(world, 0.1) }
            run(world, 1.5)
            let lens = covered(world, things), back = reach()
            check("nothing stands in front of the photo", lens < 0.04, "\(name): \(lens * 100)%")
            let others = actors(world).values.filter { $0 !== hero }
            if way == .zero { world.post(.scatter) } else { world.tell { $0.way = way } }
            var over = 0, worst: Float = 0, far: Float = 0
            for frame in 0..<420 {
                // 1.2초 걷고 멈춘다.
                if frame == 72 { world.tell { $0.way = .zero } }
                tick(world)
                let share = crowded(world, hero, others)
                (over, worst) = (over + (share > 0.5 ? 1 : 0), max(worst, share))
                if frame == 60 { far = reach() }
            }
            check("the neighbours do not fill the screen as they leave", over < 36 && worst < 0.68, "\(name): \(Float(over) / 60) seconds, at most \(worst * 100)%")
            check("the camera stays back while they leave", far > (near + back) / 2, "\(name): \(near), \(back) in the photo, \(far) after a second")
            check("the camera is near the pet again", reach() < near * 1.15, "\(name): \(reach()) of \(near)")
        }
        // 흩어지는 동안 손으로 거리를 맞추면 그 거리로 바로 간다.
        let pets = ["gecko", "cheese", "walrus", "corgi"].enumerated().map { pet($1, "펫\($0)") }, world = open(pets, at: SIMD3(20, 16, 100), turn: 0.15)
        fill(world, 4); run(world, 1)
        guard let hero = actors(world)[pets[0].id] else { check("the pet is in the photo", false); return }
        func reach() -> Float { simd_distance(world.camera.simdPosition, hero.at) }
        let near = reach()
        world.post(.photo); run(world, 9); world.post(.scatter); run(world, 1.2)
        let far = reach()
        world.tell { $0.zoom = 0.02 }; run(world, 1.2)
        check("zooming by hand brings the camera near at once", far > near * 1.3 && reach() < near * 1.15, "\(near), \(far), \(reach())")
        print("Checked: the end of the group photo")
    }

    // MARK: 먹기

    // 어느 쪽을 보고 있었든 음식이 창 안에 다 보이고, 펫은 그쪽으로 돌아서서 먹는다. 전에는 이쪽을 보고 있으면 음식이 창 아래로 잘렸다.
    @MainActor static func meals() {
        guard let food = FoodModel.all.max(by: { width($0.node()) < width($1.node()) }) else { check("there is food to try", false); return }
        for kind in ["corgi", "gecko", "poodle", "persian", "tortoise", "walrus", "sparrow", "eagle"] { autoreleasepool {
            let record = pet(kind, "펫"), world = open([record])
            fill(world, 1); run(world, 0.5)
            guard let hero = actors(world)[record.id] else { check("\(kind) is there to eat", false); return }
            for size in [SIMD2<Float>(1280, 720), SIMD2(1000, 560), SIMD2(1728, 1080)] {
                let covers = corners(size)
                world.tell { $0.size = size; $0.covers = covers }; run(world, 0.8)
                for step in 0..<8 {
                    hero.yaw = VillageActor.wrap(Float(step) * .pi / 4)
                    run(world, 0.1)
                    let at = hero.at, faced = hero.yaw
                    world.post(.eat(food.node())); run(world, 1.3)
                    guard let dish = dish(world) else { check("\(kind) is served", false); continue }
                    let rect = frame(dish, world, size), window = CGRect(x: 0, y: 0, width: CGFloat(size.x), height: CGFloat(size.y)), note = "\(kind) \(size) \(step) \(rect)"
                    check("the food is inside the window", window.contains(rect), note)
                    check("no button covers the food", !covers.contains { $0.intersects(rect) }, note)
                    let way = dish.simdWorldPosition - hero.at, off = VillageActor.wrap(atan2(way.x, way.z) - hero.yaw)
                    check("the pet faces its food", abs(off) < 0.25, "\(note) \(off)")
                    check("the pet stays where it was", simd_distance(hero.at, at) < 3, "\(note) \(hero.at - at)")
                    // 등지고 먹으면 제 몸에 가린다.
                    check("the pet does not hide its food", cos(hero.yaw) > -0.5, "\(note) \(hero.yaw)")
                    // 이미 옆을 보고 있었으면 돌지 않는다.
                    if step == 2 { check("a pet seen from the side stays that way", abs(VillageActor.wrap(hero.yaw - faced)) < 0.3, "\(note) \(hero.yaw)") }
                    run(world, 3.2)
                    check("the food is eaten up", self.dish(world) == nil, note)
                }
            }
        } }
        // 차린 뒤에 걸어가면 음식은 치워지고 몸이 되돌아가지 않는다.
        do {
            let record = pet("corgi", "펫"), world = open([record])
            fill(world, 1); run(world, 0.5)
            world.post(.eat(food.node())); run(world, 0.1)
            world.tell { $0.way = SIMD2(0, -1) }; run(world, 1.4)
            check("walking off clears the food", dish(world) == nil)
            world.tell { $0.way = .zero }; run(world, 0.5)
            check("a pet that walked off keeps its way", abs(VillageActor.wrap(actors(world)[record.id]!.yaw)) < 0.3)
        }
        // 움직임을 줄였을 때와, 한쪽이 벽이나 물인 자리에서도 돌아서서 다 먹는다.
        for (kind, spot, turn, calm) in [("corgi", VillagePlan.spawn, Float(0), true), ("walrus", VillagePlan.spawn, 0, true), ("corgi", SIMD3(0, 24, -100), 0, false), ("corgi", SIMD3(0, 24, -100), 2, false), ("gecko", SIMD3(34, 16, -20), 1, false)] {
            let record = pet(kind, "펫"), world = open([record], at: spot, turn: turn, calm: calm)
            fill(world, 1); run(world, 0.5)
            guard let hero = actors(world)[record.id] else { check("\(kind) is there to eat", false); continue }
            hero.yaw = turn
            run(world, 0.1)
            let at = hero.at, note = "\(kind) \(spot) \(turn) \(calm)"
            world.post(.eat(food.node())); run(world, 1.3)
            guard let dish = dish(world) else { check("\(kind) is served anywhere", false, note); continue }
            let rect = frame(dish, world, SIMD2(Float(Home.size.width), Float(Home.size.height))), way = dish.simdWorldPosition - hero.at
            check("the food is in sight anywhere", CGRect(origin: .zero, size: Home.size).contains(rect), "\(note) \(rect)")
            check("the pet faces its food anywhere", abs(VillageActor.wrap(atan2(way.x, way.z) - hero.yaw)) < 0.25 && simd_distance(hero.at, at) < 3, note)
            run(world, 3.2)
            check("the food is eaten up anywhere", self.dish(world) == nil, note)
        }
        print("Checked: meals")
    }
    // 네 모서리의 글과 버튼이 놓이는 자리.
    static func corners(_ size: SIMD2<Float>) -> [CGRect] {
        let w = CGFloat(size.x), h = CGFloat(size.y)
        return [CGRect(x: 40, y: 64, width: 170, height: 116), CGRect(x: w - 523, y: 52, width: 483, height: 40), CGRect(x: 40, y: h - 234, width: 320, height: 186), CGRect(x: w - 272, y: h - 44, width: 232, height: 22)]
    }
    @MainActor static func width(_ node: SCNNode) -> CGFloat { let box = node.boundingBox; return max(box.max.x - box.min.x, box.max.z - box.min.z) }
    @MainActor static func dish(_ world: VillageWorld) -> SCNNode? {
        guard let box = hidden("dish", of: world, as: Any.self), let meal = Mirror(reflecting: box).children.first?.value else { return nil }
        return Mirror(reflecting: meal).children.compactMap { $0.value as? SCNNode }.first
    }
    // 도형의 여덟 모서리가 화면에 놓이는 네모(왼쪽 위에서 센 pt).
    @MainActor static func frame(_ node: SCNNode, _ world: VillageWorld, _ size: SIMD2<Float>) -> CGRect {
        let eye = world.camera.simdPosition, back = world.camera.simdOrientation.inverse, half = tan(Float(world.camera.camera?.fieldOfView ?? 0) * .pi / 360), box = node.boundingBox
        var rect = CGRect.null
        for x in [box.min.x, box.max.x] { for y in [box.min.y, box.max.y] { for z in [box.min.z, box.max.z] {
            let local = back.act(node.simdConvertPosition(SIMD3(Float(x), Float(y), Float(z)), to: nil) - eye), scale = size.y * 0.5 / (max(1, -local.z) * half)
            rect = rect.union(CGRect(x: CGFloat(size.x * 0.5 + local.x * scale), y: CGFloat(size.y * 0.5 - local.y * scale), width: 0.01, height: 0.01))
        } } }
        return rect
    }

    // MARK: 저장소에서 마을로

    // 창을 띄워 둔 채 저장소만 바꾼다. updateNSView에 기대면 여기서 모두 실패한다.
    @MainActor static func changes() {
        let home = Home { store in
            store.habitat.current = pet("mackerel", "처음")
            store.habitat.collection = ["corgi", "snow"].enumerated().map { pet($1, "펫\($0)") }
        }
        home.settle()
        let store = home.store, host = home.host
        func change(_ edit: () -> Void) { edit(); spin(0.4) }
        change { store.setName("바뀐이름", finished: true) }
        check("a new name arrives", home.folk?.name == "바뀐이름")
        change { store.habitat.collection.append(pet("gecko", "새펫")) }
        home.wait(10) { home.world.residentCount == 4 }
        check("a new pet moves in", home.folks.count == 4 && home.world.residentCount == 4)
        change { host.hour = 21 }
        check("the clock arrives", home.told("hour") == Float(21))
        change { store.updatePreferences { $0.reducedMotion = true } }
        check("reduced motion arrives", home.told("calm") == true)
        change { store.updatePreferences { $0.reducedMotion = false } }
        // 먹이. 다른 화면의 판이 떠 있어도 뒤에서 먹고, 창이 보이지 않는 동안 먹은 것은 다시 차리지 않는다.
        change { store.feed(store.foods(.snack).first!.id) }
        home.run(0.4)
        check("a snack is served", home.served)
        check("the pet light reaches the food", lit(home.dish))
        home.run(5)
        check("the snack is eaten up", !home.served)
        if let id = store.meal?.id { store.finishMeal(id) }
        let rest = CACurrentMediaTime()
        while !store.canFeed, CACurrentMediaTime() - rest < 8 { spin(0.05) }
        func seen(_ on: Bool) {
            home.window.seen = on
            NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: home.window); spin(0.3)
        }
        seen(false)
        change { store.feed(store.foods(.drink).first!.id) }
        let fed = store.meal != nil
        seen(true)
        home.run(0.5)
        check("a drink taken out of sight is not served again", fed && !home.served)
        if let id = store.meal?.id { store.finishMeal(id) }
        change { store.homePage = .items }
        while !store.canFeed, CACurrentMediaTime() - rest < 30 { spin(0.05) }
        change { store.feed(store.foods(.drink).first!.id) }
        home.run(0.4)
        check("a drink taken on a page is served behind it", home.served, "\(String(describing: store.meal))")
        change { store.homePage = nil }
        home.run(5)
        check("the drink is finished", !home.served)
        if let id = store.meal?.id { store.finishMeal(id) }
        // 알: 금, 깨어날 준비, 깨우기, 아기.
        change { store.habitat.current?.hatched = false; store.habitat.current?.activeSeconds = 1600 }
        check("cracks arrive", (home.folk?.cracks ?? 0) > 0 && home.folk?.modelID == "egg")
        change { store.habitat.current?.activeSeconds = PetRecord.hatchSeconds + 1 }
        check("a ready egg arrives", home.folk?.ready == true)
        change { host.tap(store.current!.id) }
        check("pressing a ready egg wakes it", store.hatching)
        home.wait(12) { home.folk?.stage == "baby" }
        home.run(1)
        check("the baby stands in the village", home.world.picks.first(where: \.main)?.egg == false)
        // 치장.
        change { store.habitat.current?.activeSeconds = PetStage.grown.start + 100 }
        home.run(1)
        if let pet = store.current, let outfit = PetOutfits.all.first(where: { $0.fits(family: pet.family, species: pet.species, stage: pet.shownStage) }) {
            change { store.habitat.outfits = [PetOwnedOutfit(id: "check", item: outfit.id, receivedAt: Date(), expiresAt: nil, source: "gift")]; store.habitat.current?.worn = [outfit.slot: "check"] }
            home.run(0.4)
            check("an outfit arrives", worn(home.world))
            check("the pet light reaches the outfit", (hidden("wardrobe", of: home.world!) as [VillageWorld.Wear]? ?? []).allSatisfy { lit($0.node) })
            change { store.habitat.current?.worn = nil }
            home.run(0.2)
            check("taking it off arrives", !worn(home.world))
        } else { check("there is an outfit to try", false) }
        // 큰 집의 진열대는 내 아이템 화면과 같다. 다 쓰거나 숨기거나 기한이 지나면 빠진다.
        change { store.habitat.outfits = nil; store.habitat.consumables = nil }
        home.run(0.3)
        check("the stand starts empty", VillageGoods.owned(store).isEmpty && home.stand == 0, "\(home.stand)")
        if let outfit = PetOutfits.all.first, let item = store.consumableDefinitions.first {
            change {
                store.habitat.outfits = [PetOwnedOutfit(id: "hat", item: outfit.id, receivedAt: Date(), expiresAt: nil, source: "gift"), PetOwnedOutfit(id: "hat2", item: outfit.id, receivedAt: Date(), expiresAt: nil, source: "gift"), PetOwnedOutfit(id: "old", item: PetOutfits.all.last!.id, receivedAt: Date(), expiresAt: Date(timeIntervalSinceNow: -60), source: "gift")]
                store.habitat.consumables = [PetOwnedConsumable(id: "item", item: item.id, count: 1, receivedAt: Date(), expiresAt: nil, source: "gift")]
            }
            home.run(0.3)
            check("new items are put on the stand once each", VillageGoods.owned(store).map(\.item) == [outfit.id, item.id] && home.stand == 2, "\(VillageGoods.owned(store)), \(home.stand) on the stand")
            change { store.setHidden("hat", true, track: false); store.setHidden("hat2", true, track: false) }
            home.run(0.3)
            check("a hidden item leaves the stand", home.stand == 1, "\(home.stand)")
            change { store.habitat.consumables = nil }
            home.run(0.3)
            check("a used item leaves the stand", home.stand == 0, "\(home.stand)")
        } else { check("there are items to try", false) }
        let next = store.habitat.collection[0].id
        change { store.bringOut(id: next, source: "check") }
        check("switching on another screen arrives", home.told("current") == next)
        host.close(); home.window.orderOut(nil); home.window.contentView = nil; spin(0.5)
        print("Checked: changes in the store reach the village")
    }

    // 분수 위의 새 알. 팻말이나 알을 누르면 뛰어내려 지금 펫이 되고, 화면 밖에 있으면 어느 쪽인지 알려 준다. 자리가 없으면 오지 않는다.
    @MainActor static func eggs() {
        let window = CGRect(origin: .zero, size: Home.size)
        func fresh(_ world: VillageWorld) -> VillageWorld.Pick? { world.picks.first(where: \.fresh) }
        func nest(_ world: VillageWorld) -> VillageNest? { hidden("nest", of: world) }
        func cat() -> PetRecord { PetRecord(species: "snow", color: "white", family: "cat") }
        for calm in [false, true] {
            let mode = calm ? "calm" : "lively"
            let home = Home { store in
                store.habitat.current = pet("corgi", "주인공")
                store.habitat.collection = ["snow", "gecko", "harp"].enumerated().map { pet($1, "펫\($0)") }
                store.habitat.doorEgg = cat()
                store.habitat.preferences.reducedMotion = calm
            }
            home.settle()
            let store = home.store, egg = store.doorEgg!.id, first = store.current!.id
            home.wait(10) { nest(home.world)?.ready == true }
            // 앞의 검사가 멈춘 자리에서 이어진다. 바꾼 이웃이 있던 언덕 너머일 수도 있어 광장으로 옮기고 시작한다.
            if let grid = land() { actors(home.world)[first]?.put(VillagePlan.spawn, yaw: .pi, grid: grid); home.run(1) }
            // 알을 바라보고, 무엇에 가려 있거나 화면의 글 밑이라 팻말이 비켜나 있으면 다가간다.
            func open() -> Bool { fresh(home.world).map { !$0.rect.isNull && window.contains($0.rect) && $0.label.maxY <= $0.rect.minY + 6 } ?? false }
            for _ in 0..<24 where !open() { home.host.lookAtEgg(); home.run(2.5); if !open() { _ = home.press(13, "w", 0.8) }; home.run(0.5) }
            guard let there = fresh(home.world) else { check("the new egg is on the fountain (\(mode))", false); return }
            check("the new egg waits on the fountain (\(mode))", there.id == egg && !there.rect.isNull && window.contains(there.label) && window.contains(there.rect) && there.label.maxY <= there.rect.minY + 6, "\(there)")
            check("the sign keeps off the texts (\(mode))", !home.host.covers.values.contains { $0.intersects(there.label) })
            check("the egg is picked at its sign (\(mode))", home.world.pick(at: CGPoint(x: there.label.midX, y: there.label.midY))?.fresh == true)
            // 알 앞에 다른 펫이 서 있으면 그 펫이 먼저다.
            let hit = home.world.pick(at: CGPoint(x: there.rect.midX, y: there.rect.midY))
            check("the egg is picked at its body (\(mode))", hit?.fresh == true || (hit?.far ?? 999) < there.far, "\(String(describing: hit)) at \(there) from \(String(describing: home.world.lastPlace))")
            // 화면을 읽어 주는 사람을 위한 버튼도 팻말과 알을 덮는다.
            check("the button for VoiceOver covers the sign and the egg (\(mode))", home.world.egg.spot.contains(there.label) && home.world.egg.spot.contains(there.rect.insetBy(dx: 1, dy: 1)))
            home.view.mouseMoved(with: home.mouse(.mouseMoved, there.label.midX, Home.size.height - there.label.midY)); home.run(0.2); spin(0.1)
            check("the pointer changes over the sign (\(mode))", home.host.pointed)
            home.view.mouseExited(with: home.mouse(.mouseMoved, 0, 0)); spin(0.1)

            // 등지고 서면 어느 쪽에 있는지 알려 주고, 바라보기를 누르면 걷지 않고 고개만 돌린다(지나가던 이웃에게 조금 밀릴 수는 있다). 분수 바로 옆에서는 어디를 보아도 알이 보이므로 먼저 물러선다.
            func away() -> Float { simd_distance(SIMD2(home.hero.at.x, home.hero.at.z), SIMD2(VillagePlan.fountain.x, VillagePlan.fountain.z)) }
            for _ in 0..<10 where away() < 75 { _ = home.press(1, "s", 0.5) }
            for _ in 0..<12 where home.world.egg.side == 0 { home.drag(from: 600, 300, by: 14, 0); home.run(0.8) }
            check("an egg out of view tells its side (\(mode))", home.world.egg.side != 0 && home.world.egg.spot.isNull && fresh(home.world) == nil, "\(home.world.egg)")
            let was = home.hero
            home.host.lookAtEgg(); home.run(3)
            check("looking turns to the egg without walking (\(mode))", home.world.egg.side == 0 && fresh(home.world) != nil && simd_distance(home.hero.at, was.at) < 8, "\(home.world.egg), moved \(simd_distance(home.hero.at, was.at))")

            // 팻말을 누르면 확인 없이 지금 펫이 되고, 있던 펫은 마을에 남는다.
            if let sign = fresh(home.world)?.label {
                home.view.mouseDown(with: home.mouse(.leftMouseDown, sign.midX, Home.size.height - sign.midY))
                home.view.mouseUp(with: home.mouse(.leftMouseUp, sign.midX, Home.size.height - sign.midY))
            }
            home.run(4)
            check("pressing the sign takes the egg (\(mode))", store.doorEgg == nil && store.current?.id == egg && store.allPets.contains { $0.id == first })
            check("the egg becomes the hero (\(mode))", home.hero.id == egg && home.world.residentCount == 5 && home.world.picks.contains { $0.main && $0.egg && !$0.rect.isNull }, "\(home.world.residentCount) pets")
            check("the egg lands beside the fountain (\(mode))", away() > 30 && away() < 60 && abs(home.hero.at.y - VillagePlan.fountain.y) < 3, "\(home.hero.at)")
            check("the nest is gone (\(mode))", fresh(home.world) == nil && home.world.egg.side == 0 && home.world.egg.spot.isNull && nest(home.world)?.node.isHidden == true && nest(home.world)?.sign.isHidden == true)
            check("the egg rolls away (\(mode))", simd_length(home.press(13, "w")) > 2)

            // 키우는 펫이 셋이면 알은 오지 않고, 자리가 나면 온다.
            func young(_ name: String) -> PetRecord { var one = pet("snow", name); one.activeSeconds = PetStage.baby.start + 10; return one }
            store.habitat.resting = [young("하나"), young("둘")]; store.habitat.doorEgg = cat(); home.run(2)
            check("no egg comes without room (\(mode))", store.doorEgg != nil && !store.hasRoom && fresh(home.world) == nil && nest(home.world)?.folk == nil)
            store.habitat.resting = [young("하나")]
            home.wait(10) { fresh(home.world) != nil }
            check("the egg comes when there is room (\(mode))", fresh(home.world)?.id == store.doorEgg?.id && nest(home.world)?.node.isHidden == false)
            store.habitat.doorEgg = nil; home.run(1)
            check("an egg that has passed leaves the fountain (\(mode))", fresh(home.world) == nil && nest(home.world)?.node.isHidden == true && nest(home.world)?.sign.isHidden == true)
            home.host.close(); home.window.orderOut(nil); home.window.contentView = nil; spin(0.5)
        }

        // 분수 너머에 선 주인공을 알이 가리면 비켜나고, 옆으로 비키면 다시 보인다. 이웃의 이름은 팻말 뒤로 들어가지 않는다.
        guard let sign = VillageEggSign.drawn(plated: false) else { check("the sign is drawn", false); return }
        let pets = ["corgi", "snow", "mackerel", "gecko", "poodle", "persian", "harp", "forest", "tortoise", "spotted"].map { pet($0, "이름") }, egg = VillageFolk(cat())
        let world = open(pets, at: VillagePlan.fountain + SIMD3(0, 0, -40), zoom: 1.5)
        world.tell { $0.egg = egg }; world.post(.sign(sign))
        fill(world, pets.count)
        for _ in 0..<600 where nest(world)?.ready != true { spin(0.004); world.step(1 / 60) }
        run(world, 1)
        check("an egg in front of the pet steps aside", nest(world)?.node.isHidden == true && fresh(world)?.rect.isNull == true && fresh(world)?.label.isNull == false)
        world.tell { $0.way = SIMD2(1, 0) }
        for _ in 0..<120 where (world.lastPlace?.at.x ?? 99) < VillagePlan.fountain.x + 14 { run(world, 1 / 60) }
        world.tell { $0.way = .zero }; run(world, 0.8)
        check("the egg comes back beside the pet", nest(world)?.node.isHidden == false && fresh(world)?.rect.isNull == false, "\(String(describing: world.lastPlace?.at))")
        var under = 0, seen = 0
        for _ in 0..<36 {
            world.tell { $0.drag.x += .pi / 18 / 0.0045 }; run(world, 0.7)
            guard let label = fresh(world)?.label else { continue }
            seen += 1
            under += world.picks.filter { !$0.fresh && !$0.main && !$0.label.isNull && $0.label.insetBy(dx: 1, dy: 1).intersects(label) }.count
        }
        check("names give way to the sign", under == 0 && seen > 3, "\(under) under the sign in \(seen) looks")

        // 받은 뒤 카메라가 건너가는 동안 튀지 않는다.
        let next = open([pets[0]]), taken = egg
        next.tell { $0.egg = taken }; next.post(.sign(sign))
        fill(next, 1)
        for _ in 0..<600 where nest(next)?.ready != true { spin(0.004); next.step(1 / 60) }
        run(next, 1)
        next.tell { $0.folks = [taken, VillageFolk(pets[0])]; $0.current = taken.id; $0.egg = nil }
        var last = next.camera.simdPosition, leap: Float = 0
        for frame in 0..<300 {
            if frame % 4 == 0 { spin(0.002) }
            autoreleasepool { next.step(1 / 60) }
            leap = max(leap, simd_distance(next.camera.simdPosition, last)); last = next.camera.simdPosition
        }
        check("the camera glides to the egg", leap < 6 && next.lastPlace?.id == taken.id, "\(leap) in one frame")
        print("Checked: the new egg on the fountain")
    }

    // MARK: 등불

    // 등불은 모두 그것을 든 물건 곁의 땅 위에 있다. 바다에 묻힌 가로등의 머리만 물 위로 나와 빛나던 적이 있다(사용자 의견, 2026-12-29).
    // 등이 걸린 높이와 자리. 바깥의 등은 땅 위에, 방 안의 등은 저마다의 벽에 있다.
    @MainActor static func lamps() {
        let plan = VillagePlan(), grid = VillagePaths(plan).grid
        // 방 안의 등(사용자 요청, 2026-12-30). 벽등은 벽에 붙어 그 벽과 함께 비켜나고, 매단 등은 저 혼자 비켜난다. 늘 켜져 있는 것으로 적혀 있다.
        let home = VillageHome.center, bulbs = VillageHome.sconces.map { ($0.lamp, UInt8($0.piece.rawValue)) } + [(VillageHome.reading, UInt8(VillageHome.Piece.stand.rawValue)), (VillageHome.pendant, UInt8(VillageHome.Piece.stand.rawValue) + 1)]
        for (lamp, id) in bulbs {
            let at = home + lamp.at, parts = plan.things.first { $0.id == id }?.parts.filter { $0.sheet == .glow } ?? []
            check("a lamp hangs in the room", VillageHome.inside(home + SIMD3(lamp.at.x, 20, lamp.at.z)) && lamp.at.y > VillageHome.deck + 8 && lamp.power > 0 && lamp.reach > 0, "\(lamp)")
            let shining = parts.contains { part in part.range.contains { index in let vertex = plan.glow.vertices[Int(plan.glow.indices[index])]; return simd_length(vertex.place - at) < 14 && vertex.frame.bend.1 != 0 } }
            check("the lamp shines and leaves with its wall", shining, "\(lamp) as \(id)")
        }
        // 옆벽의 등과 매단 등은 가장 큰 펫의 머리보다 높다.
        if let ground = land(), let (walrus, _) = walker("walrus", SIMD2(0, 100), yaw: 0, ground) {
            for lamp in [VillageHome.pendant] + VillageHome.sconces.filter({ $0.piece != .north }).map(\.lamp) { check("no pet bumps into a lamp", lamp.at.y - 4 > VillageHome.deck + walrus.height * 0.95, "\(lamp.at.y) over \(walrus.height)") }
        }
        // 나뭇잎 속에서 막힌 새는 위로 솟아 나온다. 방 안의 매단 등을 나뭇잎으로 알면 지붕을 뚫고 나간다.
        for (x, z) in [(0, 0), (11, 0), (-11, 0), (0, 11), (0, -11)] as [(Float, Float)] {
            let at = home + SIMD3(VillageHome.pendant.at.x + x, 30, VillageHome.pendant.at.z + z), leaf = VillagePlan.canopy.center
            check("a hanging lamp is not taken for leaves", !grid.leafy(at.x, at.z, over: at.y) && grid.leafy(leaf.x + x * 2, leaf.z + 30 + z, over: leaf.y - 60), "\(at)")
        }
        check("there are lamps", plan.halos.count > 8)
        for halo in plan.halos {
            let near = [SIMD2<Float>(0, 0), SIMD2(12, 0), SIMD2(-12, 0), SIMD2(0, 12), SIMD2(0, -12)].map { SIMD2(halo.x, halo.z) + $0 }
            check("a lamp stands on the ground", near.contains { grid.water($0.x, $0.y) == nil }, "\(halo)")
            let ground = grid.floor(halo.x, halo.z)
            check("a lamp hangs at its height", halo.y > ground + 3, "\(halo) over \(ground)")
        }
        print("Checked: the lamps")
    }

    // MARK: 마을만 따로

    // place는 지난번에 닫을 때 남긴 자리다.
    @MainActor static func open(_ pets: [PetRecord], at: SIMD3<Float> = VillagePlan.spawn, turn: Float = 0, zoom: Float = 1, calm: Bool = false, look: VillageLook = .clear, hour: Float = 11, lofty: Bool? = nil, place: VillageWorld.Place? = nil) -> VillageWorld {
        let world = VillageWorld(look: look, hour: hour, place: place ?? .init(id: pets[0].id, at: at, yaw: turn + .pi, turn: turn, tilt: 0.36, zoom: zoom, lofty: lofty), font: PetFont.drawn(VillageTag.points))
        world.tell { $0.folks = pets.map { VillageFolk($0) }; $0.current = pets[0].id; $0.calm = calm; $0.look = look; $0.hour = hour; $0.size = SIMD2(Float(Home.size.width), Float(Home.size.height)) }
        return world
    }
    @MainActor static func fill(_ world: VillageWorld, _ count: Int) { for _ in 0..<6000 where !world.ready || world.residentCount < count { spin(0.004); world.step(0) } }
    // 한 프레임. 이웃의 길은 뒤에서 찾아 답이 돌아온다(VillageWorld.around). 여기서는 시간이 실제보다 빨리 흐르므로 그 답을 기다렸다가 다음 프레임으로 간다. 기다리지 않으면 바쁜 Mac에서는 이웃이 길을 못 받고 한참 서 있는 것으로 보인다.
    @MainActor static func tick(_ world: VillageWorld) {
        autoreleasepool { world.step(1 / 60) }
        if stepped !== world { (stepped, routes) = (world, hidden("routes", of: world)) }
        guard let routes else { check("the routes are there", false); return }
        routes.sync {}
    }
    @MainActor private static weak var stepped: VillageWorld?
    @MainActor private static var routes: DispatchQueue?
    @MainActor static func run(_ world: VillageWorld, _ seconds: Double) {
        for frame in 0..<Int(seconds * 60) { tick(world); if frame % 30 == 0 { spin(0.001) } }
    }
    @MainActor static func actors(_ world: VillageWorld) -> [UUID: VillageActor] {
        guard let residents = Mirror(reflecting: world).children.first(where: { $0.label == "residents" })?.value else { return [:] }
        return Dictionary(uniqueKeysWithValues: Mirror(reflecting: residents).children.compactMap { item in
            let pair = Mirror(reflecting: item.value).children.map(\.value)
            guard pair.count == 2, let id = pair[0] as? UUID, let actor: VillageActor = hidden("actor", of: pair[1]) else { return nil }
            return (id, actor)
        })
    }
    // 딸린 도형이 모두 펫만 비추는 빛을 받는지.
    @MainActor static func lit(_ node: SCNNode?) -> Bool {
        var shapes = 0, dull = 0
        node?.enumerateHierarchy { node, _ in
            guard node.geometry != nil else { return }
            shapes += 1
            if node.categoryBitMask & VillageStudio.mask == 0 { dull += 1 }
        }
        return shapes > 0 && dull == 0
    }
    @MainActor static func worn(_ world: VillageWorld) -> Bool {
        let wears: [VillageWorld.Wear] = hidden("wardrobe", of: world) ?? []
        return wears.contains { $0.node.parent != nil }
    }

    // 화면에서 펫이 놓인 높이(창의 맨 위가 0, 맨 아래가 1): 머리 꼭대기, 몸 가운데, 카메라 쪽 발끝.
    @MainActor static func seat(_ world: VillageWorld, _ actor: VillageActor, sole: Float = 0) -> (head: Float, middle: Float, feet: Float) {
        let eye = world.camera.simdPosition, back = world.camera.simdOrientation.inverse, half = tan(Float(world.camera.camera?.fieldOfView ?? 0) * .pi / 360)
        func down(_ spot: SIMD3<Float>) -> Float { let local = back.act(spot - eye); return 0.5 - 0.5 * local.y / max(1, -local.z) / half }
        let way = simd_normalize(SIMD3(eye.x - actor.at.x, 0, eye.z - actor.at.z))
        return (down(actor.at + SIMD3(0, actor.height, 0)), down(actor.at + SIMD3(0, actor.height * 0.52, 0)), down(actor.at + SIMD3(0, sole, 0) + way * actor.reach))
    }

    // 데리고 있는 펫은 걷고 달리고 돌고 헤엄쳐도 늘 화면의 같은 자리에 있다. 가로로는 한가운데, 세로로는 위에서 70%쯤이다.
    // 그래서 머리 너머로 마을이 보이고, 다가서도 발이 창 밖으로 나가지 않는다. 처음 거리에서는 바로 뒤에서 따라가는 만큼 크게 보인다.
    @MainActor static func camera() {
        for (species, at, turn) in [("corgi", VillagePlan.spawn, Float(0)), ("gecko", VillagePlan.spawn, 0), ("sparrow", VillagePlan.spawn, 0), ("chowchow", VillagePlan.spawn, 0), ("walrus", VillagePlan.spawn, 0), ("mackerel", SIMD3(10, 16, 236), .pi), ("harp", SIMD3(-330, 0, -80), .pi)] { for zoom in [1, 0.6] as [Float] {
            let star = pet(species, "주인공"), world = open([star], at: at, turn: turn, zoom: zoom)
            fill(world, 1); run(world, 0.5)
            guard let main = world.picks.first, let hero = actors(world)[star.id] else { check("\(species) is on the screen", false); continue }
            if zoom == 1 { check("\(species) is seen from right behind", main.rect.height > Home.size.height * 0.14 && main.rect.height < Home.size.height * 0.34, "\(main.rect)") }
            var side: CGFloat = 0, sway: Float = 0, head: Float = 1, feet: Float = 0, frames = 0, free = 0, swum = 0
            for way in [SIMD2<Float>(0, 1), SIMD2(1, 1), SIMD2(1, 0), .zero, SIMD2(-1, 0), SIMD2(0, -1), .zero, SIMD2(0, 1)] {
                world.tell { $0.way = way }
                for _ in 0..<70 {
                    tick(world)
                    guard let main = world.picks.first(where: \.main) else { check("\(species) never leaves the screen", false); break }
                    let seat = seat(world, hero)
                    side = max(side, abs(main.rect.midX - Home.size.width / 2))
                    frames += 1
                    // 집을 등지면 카메라가 다가서며 발이 보이게 펫을 올려 둔다. 빠른 펫은 그만큼 멀리 가서 집을 만나므로 트인 데서만 본다.
                    if simd_distance(world.camera.simdPosition, hero.at + SIMD3(0, hero.height * 0.52, 0)) > (13.5 + 2.72 * max(hero.height, hero.bulk * 1.4)) * zoom * 0.96 {
                        free += 1
                        (sway, head, feet) = (max(sway, abs(seat.middle - 0.7)), min(head, seat.head), max(feet, seat.feet))
                    }
                    if hero.wet > 0.9 { swum += 1 }
                }
            }
            if species == "harp" { check("the seal really swims", swum > 300, "\(swum) of \(frames) frames") }
            // 갑자기 돌아설 때 잠깐 처지는 것은 창 폭의 2% 안이다. 가까이서 보면 몸이 크게 보여, 발이 보이는 만큼만 내려 둔다.
            check("\(species) stays in the middle from side to side at zoom \(zoom)", frames > 500 && side < Home.size.width * 0.022, "\(side)")
            check("the feet of \(species) stay on the screen at zoom \(zoom)", free > 120 && feet < 1, "\(feet) over \(free) frames")
            guard zoom == 1 else { continue }
            check("\(species) stays low on the screen", sway < 0.03, "\(sway)")
            check("the village shows over the head of \(species)", head > 0.5, "\(head)")
        } }
        print("Checked: the pet stays low on the screen")
    }

    // 언덕을 오르내리고 낭떠러지에서 뛰어내려도 펫은 제자리에서 멀리 벗어나지 않고, 카메라는 땅과 지붕을 넘을 때 툭 튀지 않는다. 뒤가 가팔라 카메라가 다가서면 발이 보이게 펫이 조금 올라온다.
    @MainActor static func slopes() {
        let star = pet("corgi", "주인공")
        guard let paths: VillagePaths = hidden("paths", of: open([star])) else { check("the paths are there", false); return }
        var random = VillageRandom(5), starts: [(at: SIMD3<Float>, turn: Float)] = [(SIMD3(-186, 65, -196), .pi), (SIMD3(-126, 81, -196), .pi), (SIMD3(-110, 70, -200), .pi), (SIMD3(36, 8, 340), -.pi / 2)]
        while starts.count < 20 {
            let x = random.range(-300, 300), z = random.range(-300, 260)
            if !paths.grid.solid(x, z), paths.grid.water(x, z) == nil, paths.grid.floor(x, z) > 20 { starts.append((SIMD3(x, 0, z), random.range(-.pi, .pi))) }
        }
        for (zoom, room, edge) in [(Float(1), Float(0.5)...0.78, Float(1.03)), (0.6, 0.45...0.76, 1.06)] {
            var seats: (low: Float, high: Float) = (1, 0), feet: Float = 0, jolt: Float = 0, fell: Float = 0
            for start in starts { autoreleasepool {
                let world = open([star], at: start.at, turn: start.turn, zoom: zoom)
                fill(world, 1); run(world, 0.5)
                guard let hero = actors(world)[star.id] else { check("the pet is on the hill", false); return }
                var eye = world.camera.simdPosition, speed = SIMD3<Float>.zero, high = hero.at.y
                world.tell { $0.way = SIMD2(0, 1) }
                for frame in 0..<360 {
                    tick(world)
                    let seat = seat(world, hero), now = world.camera.simdPosition, pace = (now - eye) * 60
                    (seats, feet) = ((min(seats.low, seat.middle), max(seats.high, seat.middle)), max(feet, seat.feet))
                    if frame > 1 { jolt = max(jolt, simd_length(pace - speed)) }
                    high = max(high, hero.at.y)
                    fell = max(fell, high - hero.at.y)
                    (eye, speed) = (now, pace)
                }
            } }
            check("the pet stays low on the screen on the hills at zoom \(zoom)", room.contains(seats.low) && room.contains(seats.high), "\(seats)")
            check("the feet stay on the screen on the hills at zoom \(zoom)", feet < edge, "\(feet)")
            check("the camera goes over the hills softly at zoom \(zoom)", jolt < 150, "\(jolt)")
            check("the pet went down the cliffs", fell > 40, "\(fell)")
        }
        // 카메라 쪽으로(S) 언덕을 올라도 카메라가 펫에게 달려들지 않는다. 턱에 올라서는 순간에는 따라가는 자리가 땅에 잠기는데, 거기서부터 보면 바로 막힌 것으로 셈하게 된다.
        var baby = star, near: Float = 999
        baby.activeSeconds = PetStage.baby.start + 10
        for (x, z, turn) in [(-87, -162, -2.02), (-146, -245, 0.72), (-168, -243, -0.11)] as [(Float, Float, Float)] { autoreleasepool {
            let world = open([baby], at: SIMD3(x, 0, z), turn: turn)
            fill(world, 1); run(world, 0.5)
            guard let hero = actors(world)[baby.id] else { check("the baby is on the hill", false); return }
            world.tell { $0.way = SIMD2(0, -1) }
            for _ in 0..<240 {
                tick(world)
                near = min(near, simd_distance(world.camera.simdPosition, hero.at + SIMD3(0, hero.height * 0.52, 0)))
            }
        } }
        check("the camera does not rush at the pet on the hills", near > 24, "\(near)")
        // 손으로 빠르게 돌려 카메라가 낭떠러지 위를 지날 때도 툭 튀어 오르지 않는다. 손을 따라 움직이기 시작하는 것만으로 120쯤 된다.
        var jolt: Float = 0, spot = SIMD3<Float>.zero
        for (x, z) in [(-309, -164), (-72, -340), (1, -335)] as [(Float, Float)] {
            let world = open([star], at: SIMD3(x, 0, z))
            fill(world, 1); run(world, 0.5)
            var eye = world.camera.simdPosition, speed = SIMD3<Float>.zero
            for frame in 0..<60 * 40 {
                let pull: Float = frame % 50 < 36 ? 7.2 : 0
                world.tell { $0.drag += SIMD2(frame < 60 * 20 ? pull : -pull, 0) }
                tick(world)
                let now = world.camera.simdPosition, pace = (now - eye) * 60
                if frame > 1, simd_length(pace - speed) > jolt { (jolt, spot) = (simd_length(pace - speed), now) }
                (eye, speed) = (now, pace)
            }
        }
        check("the camera does not jump over a cliff while it is dragged", jolt < 180, "\(jolt) at \(spot)")
        print("Checked: the pet stays low on the screen on the hills")
    }

    @MainActor static func clearing(_ world: VillageWorld) -> VillageClearing { hidden("veil", of: world, as: VillageVeil.self)?.clearing ?? VillageClearing() }

    // 카메라가 막혀 펫이 안 보이는지. 비켜난 것은 막은 것이 아니다.
    @MainActor static func lost(_ world: VillageWorld, _ actor: VillageActor, _ grid: VillageGrid) -> Bool {
        guard let plan: VillagePlan = hidden("plan", of: world) else { return true }
        let clearing = clearing(world), eye = world.camera.simdPosition, turn = world.lastPlace?.turn ?? 0, side = SIMD3(cos(turn), 0, -sin(turn)) * actor.reach * 0.6, tall = SIMD3<Float>(0, actor.height, 0)
        return [actor.at + tall * 0.86, actor.at + tall * 0.6, actor.at + tall * 0.75 + side, actor.at + tall * 0.75 - side].allSatisfy { spot in
            let gap = eye - spot, far = simd_length(gap)
            return stride(from: Float(2), to: far - 2, by: 3).contains { t in
                let p = spot + gap / far * t
                if grid.floor(p.x, p.z) > p.y { return true }
                if let at = VillageGrid.index(p.x, p.z), let brim = grid.brims[at], brim > p.y { return true }
                if grid.hides(p, shell: false) { return plan.things.contains { $0.hides(p) && clearing.gone[$0.id] ?? 0 < 0.6 } }
                guard grid.hides(p), VillageHome.covers(p) else { return false }
                // 큰 집은 비켜난 벽과 살림만 비쳐 보인다. 벽에 붙은 것(문짝, 등)은 그 벽과 같이 세고, 지붕은 비켜나지 않으므로 늘 막은 것이다.
                let q = p - VillageHome.center, over = simd_abs(SIMD2(q.x, q.z)) - VillageHome.outer
                let near: VillageHome.Piece = q.y > VillageHome.tall ? .top : over.x > over.y ? (q.x > 0 ? .east : .west) : q.z > 0 ? .south : .north
                // 길 찾기 지도는 칸이 커서 문틀 옆까지 막힌 것으로 센다. 열린 문은 막은 것이 아니다.
                if q.z > VillageHome.room.y - 6, abs(q.x) < VillageHome.door.x - 1, q.y < VillageHome.door.y { return false }
                if q.z > -VillageHome.room.y, q.z < -VillageHome.room.y + 22, abs(q.x) < VillageHome.room.x - 1, q.y < 38 { return clearing.stand < 0.6 }
                let piece = VillageHome.piece(at: p) ?? near
                return piece == .top || clearing.walls[piece.rawValue - 1] < 0.6
            }
        }
    }

    // 마을을 아무렇게나 걸어도 시선은 저절로 돌지 않고, 펫은 집과 나무에 오래 가리지 않으며, 카메라는 튀지 않는다. 손으로 돌리는 동안에도, 큰 집에 드나드는 동안에도 같다.
    @MainActor static func sight() {
        for (calm, dragged, homely) in [(false, false, false), (false, true, false), (true, false, false), (false, false, true), (false, true, true), (true, true, true)] {
            let star = pet("corgi", "주인공"), world = open([star], at: homely ? VillageHome.center : VillagePlan.spawn, calm: calm)
            let title = (homely ? "in and out of the house" : "in the village") + (dragged ? " while it is dragged" : "") + (calm ? " with less motion" : "")
            fill(world, 1)
            guard let paths: VillagePaths = hidden("paths", of: world), let actor = actors(world)[star.id] else { check("the paths are there", false); return }
            var random = VillageRandom(77), way = SIMD2<Float>.zero, pull: Float = 0, left = 0, away = 0, spell = 0, longest = 0, jolt: Float = 0, turned: Float = 0, sum = 0.0
            var eye = world.camera.simdPosition, speed = SIMD3<Float>.zero, goals: [SIMD2<Float>] = [], indoors = 0, visits = 0, wasIn = homely, over = 0
            let frames = 60 * 100
            for frame in 0..<frames {
                left -= 1
                if left <= 0 {
                    way = way != .zero && random.unit() < 0.3 ? .zero : SIMD2(Float(Int(random.range(0, 3)) - 1), random.unit() < 0.75 ? 1 : -1)
                    pull = dragged && random.unit() < 0.5 ? random.range(-6, 6) : 0
                    left = Int(random.range(30, 190))
                }
                if homely, let place = world.lastPlace {
                    // 방 안을 돌아다니다가 문으로 나가 집 앞을 거닐고 다시 들어온다.
                    let at = SIMD2(place.at.x, place.at.z), middle = SIMD2(VillageHome.center.x, VillageHome.center.z)
                    if goals.isEmpty {
                        goals = (0..<3).map { _ in middle + SIMD2(random.range(-54, 54), random.range(-12, 30)) } + [middle + SIMD2(random.range(-8, 8), 24), middle + SIMD2(0, 66)]
                        goals += [middle + SIMD2(random.range(-60, 60), random.range(62, 80)), middle + SIMD2(0, 66), middle + SIMD2(random.range(-8, 8), 24)]
                    }
                    let gap = goals[0] - at
                    if simd_length(gap) < 6 { goals.removeFirst() }
                    let ahead = SIMD2(-sin(place.turn), -cos(place.turn)), right = SIMD2(cos(place.turn), -sin(place.turn)), go = simd_length(gap) > 1 ? simd_normalize(gap) : .zero
                    way = left % 100 < 20 ? .zero : SIMD2(simd_dot(go, right), simd_dot(go, ahead))
                    let now = VillageHome.inside(place.at)
                    if now { indoors += 1 }
                    // 방 안에서는 카메라도 지붕 밑에 있다. 지붕을 걷고 위에서 들여다보지 않는다(사용자 의견, 2026-12-29).
                    let up = world.camera.simdPosition - VillageHome.center
                    if now, up.y > VillageHome.tall + max(0, VillageHome.room.y - abs(up.z)) { over += 1 }
                    if now != wasIn { (wasIn, visits) = (now, visits + 1) }
                }
                world.tell { $0.way = way; if left > 20 { $0.drag += SIMD2(pull, 0) } }
                tick(world)
                if frame % 120 == 0 { spin(0.001) }
                guard let place = world.lastPlace else { continue }
                let now = world.camera.simdPosition, pace = (now - eye) * 60
                // 한 프레임에 카메라의 빠르기가 크게 바뀌면 튄 것이다.
                if frame > 1 { jolt = max(jolt, simd_length(pace - speed)) }
                (eye, speed) = (now, pace)
                turned = max(turned, abs(place.turn))
                sum += Double(simd_distance(now, place.at))
                if lost(world, actor, paths.grid) { away += 1; spell += 1; longest = max(longest, spell) } else { spell = 0 }
            }
            check("nothing hides the pet for long \(title)", Float(away) < Float(frames) * 0.03 && longest < 90, "\(away) of \(frames) frames, longest \(longest)")
            check("the camera does not jump \(title)", jolt < (dragged ? 220 : 160), "\(jolt)")
            check("the camera mostly keeps its distance \(title)", sum / Double(frames) > 40, "\(sum / Double(frames))")
            if homely { check("the pet goes in and out \(title)", indoors > frames / 5 && indoors < frames * 4 / 5 && visits > 6, "\(indoors) frames inside, \(visits) times through the door") }
            if homely { check("the camera stays under the roof \(title)", over == 0, "\(over) of \(indoors) frames") }
            if !dragged { check("the view never turns by itself \(title)", turned == 0, "\(turned)") }
        }
        print("Checked: the camera follows and nothing hides the pet for long")
    }

    // 풍차를 등지고 서면 카메라가 다가서고 풍차가 통째로 비켜난다. 걸어 나오면 다시 서고 카메라가 물러난다. 큰 집은 막는 벽만 비켜나고 지붕은 늘 그대로다. 나무 뒤에서는 줄기만 비켜나고, 가린 것이 없으면 아무것도 비우지 않는다.
    @MainActor static func walls() {
        func reach(_ world: VillageWorld) -> Float { world.lastPlace.map { simd_distance(world.camera.simdPosition, $0.at) } ?? 0 }
        func whole(_ clearing: VillageClearing) -> Bool { clearing.gone.isEmpty }
        // 큰 집의 벽 가운데 이것만 비켜났는지.
        func only(_ clearing: VillageClearing, _ pieces: [VillageHome.Piece]) -> Bool { clearing.gone == Dictionary(uniqueKeysWithValues: pieces.map { (UInt8($0.rawValue), Float(1)) }) }
        let plan = VillagePlan()
        let mill = VillageTerrain.mill * 8, home = VillageHome.center, star = pet("corgi", "주인공")
        for calm in [false, true] {
            let mode = calm ? "with less motion" : "with motion"
            let yard = open([star], at: SIMD3(mill.x, 0, mill.y + 33), turn: .pi, calm: calm)
            fill(yard, 1); run(yard, 1.5)
            check("the windmill behind the pet steps aside \(mode)", clearing(yard).gone == [plan.mill: 1], "\(clearing(yard)), the windmill is \(plan.mill)")
            check("the camera comes closer in front of the windmill \(mode)", reach(yard) < 44, "\(reach(yard))")
            yard.tell { $0.way = SIMD2(0, 1) }; run(yard, 2.4)
            yard.tell { $0.way = .zero }; run(yard, 4)
            check("the windmill stands again \(mode)", whole(clearing(yard)), "\(clearing(yard)) at \(String(describing: yard.lastPlace?.at))")

            // 밖에서 큰 집의 벽을 등지고 서면 그 벽만 비켜난다. 북쪽 벽에 붙은 진열대는 그 벽과 함께다.
            for (index, (name, spot, turn)) in [("north", SIMD2(-40, -56), 0), ("south", SIMD2(-44, 58), Float.pi), ("west", SIMD2(-81, 4), Float.pi / 2), ("east", SIMD2(81, 4), -Float.pi / 2)].enumerated() as EnumeratedSequence<[(String, SIMD2<Float>, Float)]> {
                let world = open([star], at: home + SIMD3(spot.x, 0, spot.y), turn: turn, calm: calm)
                fill(world, 1); run(world, 1.5)
                check("only the \(name) wall behind the pet steps aside \(mode)", only(clearing(world), index == 0 ? [.north, .stand] : [VillageHome.Piece(rawValue: index + 1)!]), "\(clearing(world))")
                world.tell { $0.way = SIMD2(0, 1) }; run(world, 1.6)
                world.tell { $0.way = .zero }; run(world, 4)
                check("the \(name) wall stands again \(mode)", clearing(world).walls == .zero && clearing(world).stand == 0, "\(clearing(world)) at \(String(describing: world.lastPlace?.at))")
            }
            // 방 한가운데에서는 카메라도 방 안에 있고, 벽은 하나도 비켜나지 않는다. 남쪽을 볼 때 카메라가 들어선 진열대만 비켜난다.
            for (name, turn) in [("north", 0), ("south", Float.pi), ("east", -Float.pi / 2), ("west", Float.pi / 2)] as [(String, Float)] {
                let world = open([star], at: home + SIMD3(0, 0, 6), turn: turn, calm: calm)
                fill(world, 1); run(world, 1.5)
                check("the walls stay while the pet looks \(name) in the house \(mode)", only(clearing(world), turn == .pi ? [.stand] : []), "\(clearing(world))")
                check("the camera is in the room looking \(name) \(mode)", VillageHome.inside(world.camera.simdPosition) && reach(world) > 34, "\(world.camera.simdPosition), \(reach(world))")
            }
            // 벽에 바짝 붙어 서면 그 벽만 비켜난다. 문을 등지고 서면 열린 문으로 보인다.
            for (index, spot, turn) in [(1, SIMD2(-44, 30), 0), (2, SIMD2(-55, 4), -Float.pi / 2), (3, SIMD2(55, 4), Float.pi / 2), (4, SIMD2(0, 32), 0)] as [(Int, SIMD2<Float>, Float)] {
                let world = open([star], at: home + SIMD3(spot.x, 0, spot.y), turn: turn, calm: calm)
                fill(world, 1); run(world, 1.5)
                check(index < 4 ? "only the wall right behind the pet steps aside inside the house \(mode)" : "the pet is seen through the open door \(mode)", only(clearing(world), index < 4 ? [VillageHome.Piece(rawValue: index + 1)!] : []), "wall \(index), \(clearing(world))")
                check("the camera does not press on the pet by the wall \(mode)", reach(world) > 32, "wall \(index), \(reach(world))")
            }
            let out = open([star], at: home, turn: .pi, calm: calm)
            fill(out, 1); out.tell { $0.way = SIMD2(0, 1) }; run(out, 4)
            out.tell { $0.way = .zero }; run(out, 2)
            check("the whole house stands once the pet is out \(mode)", out.lastPlace.map { $0.at.z > home.z + 90 } == true && whole(clearing(out)), "\(clearing(out)) at \(String(describing: out.lastPlace?.at))")
        }
        let behind = open([star], at: SIMD3(VillagePlan.tree.x * 8 + 28, 16, VillagePlan.tree.y * 8), turn: -.pi / 2)
        fill(behind, 1); run(behind, 1.5)
        let trunk = plan.things.first { $0.hides(SIMD3(VillagePlan.tree.x * 8, 36, VillagePlan.tree.y * 8 + 12)) }?.id ?? 0
        check("only the trunk of the village tree steps aside", clearing(behind).gone == [trunk: 1], "\(clearing(behind)), the trunk is \(trunk)")
        for (x, z) in [(6, 62), (0, 30), (20, 180)] as [(Float, Float)] {
            let open = open([star], at: SIMD3(x, 16, z))
            fill(open, 1); run(open, 1.5)
            check("nothing is cut away in the open", whole(clearing(open)), "\(clearing(open)) at \(x), \(z)")
            check("the camera stands back in the open", reach(open) > 50, "\(reach(open)) at \(x), \(z)")
        }
        // 광장의 사진기도 카메라 코앞을 덮거나 주인공을 가리면 비키고, 걸어 나오면 다시 선다.
        let stand = VillagePhoto.stand, tall = tan(Float(27) * .pi / 180), aspect = Float(Home.size.width / Home.size.height)
        func aside(_ world: VillageWorld) -> Bool { hidden("photo", of: world, as: VillagePhoto.self)?.node.isHidden ?? false }
        func covered(_ from: SIMD3<Float>, _ to: SIMD3<Float>) -> Bool { (0...80).contains { let p = simd_quatf(angle: -0.42 - .pi, axis: SIMD3(0, 1, 0)).act(from + (to - from) * (Float($0) / 80) - stand); return abs(p.x) < 5.5 && p.y > 13.2 && p.y < 20 && abs(p.z) < 2.4 } }
        var stepped = 0, stood = 0
        for kind in ["corgi", "gecko", "walrus"] { for turn in [0.42, 0, 2.2, -1.4] as [Float] { for far in [14, 26, 40, 56, 72, 100] as [Float] {
            let at = SIMD3(stand.x - sin(turn) * far, 16, stand.z - cos(turn) * far), world = open([pet(kind, "주인공")], at: at, turn: turn, calm: true)
            fill(world, 1); run(world, 1)
            guard let hero = actors(world).values.first else { check("the pet is by the camera", false); continue }
            let eye = world.camera.simdPosition, face = world.camera.simdOrientation
            // 화면을 고르게 나눈 자리 가운데 사진기의 몸이 덮은 몫과, 주인공의 머리와 몸이 가렸는지.
            var share = 0
            for x in -10...10 { for y in -6...6 { let ray = face.act(SIMD3(Float(x) / 10 * tall * aspect, Float(y) / 6 * tall, -1)); if covered(eye, eye + ray * 400) { share += 1 } } }
            let hid = [0.86, 0.6].allSatisfy { covered(eye, hero.at + SIMD3(0, hero.height * $0, 0)) }
            if aside(world) { stepped += 1 } else {
                stood += 1
                check("the camera does not cover the screen or the pet", Double(share) / (21 * 13) < 0.2 && !hid, "\(kind), turn \(turn), \(far) away: \(share * 100 / 273)% hidden \(hid)")
            }
            if far == 100 { check("the camera stands while it is out of the way", !aside(world) || share > 10 || hid, "\(kind), turn \(turn)") }
        } } }
        check("the camera both stands and steps aside", stepped > 8 && stood > 8, "\(stepped), \(stood)")
        let past = open([star], at: SIMD3(stand.x - sin(0.42) * 40, 16, stand.z - cos(0.42) * 40), turn: 0.42)
        fill(past, 1); run(past, 1)
        check("the camera steps aside", aside(past))
        past.tell { $0.drag = SIMD2(260, 0) }; run(past, 1.5)
        check("the camera stands again once it is out of the way", !aside(past))
        print("Checked: only what stands in the way steps aside, and the roof stays")
    }

    // 큰 집 문가에서 시선을 돌리거나 걷는 동안에도 벽이 펫을 덮고 지나가지 않는다. 전에는 카메라가 벽 뒤에 들어선 다음에야 벽이 옅어져, 코앞의 벽이 화면을 0.3초쯤 덮었다.
    @MainActor static func doorway() {
        let home = VillageHome.center, tall = tan(Float(27) * .pi / 180), wide = tall * Float(Home.size.width / Home.size.height)
        // 펫까지의 눈길을 벽이 덮은 몫. 화면 전체와, 펫이 있는 가운데. 지붕은 늘 그대로 두므로(사용자 의견) 세지 않는다.
        func covered(_ world: VillageWorld) -> (all: Float, middle: Float) {
            guard let place = world.lastPlace else { return (1, 1) }
            let eye = world.camera.simdPosition, face = world.camera.simdOrientation, walls = clearing(world).walls, far = simd_distance(eye, place.at + SIMD3(0, 8, 0))
            var all: Float = 0, middle: Float = 0
            for x in -10...10 { for y in -6...6 {
                let ray = simd_normalize(face.act(SIMD3(Float(x) / 10 * wide, Float(y) / 6 * tall, -1)))
                var left: Float = 1, seen = Set<Int>()
                for t in stride(from: Float(1), to: far, by: 1.5) {
                    guard let piece = VillageHome.piece(at: eye + ray * t)?.rawValue, piece <= 4, seen.insert(piece).inserted else { continue }
                    left *= VillageActor.ease(walls[piece - 1])
                }
                all += 1 - left
                if abs(x) <= 3, y <= 2, y >= -4 { middle += 1 - left }
            } }
            return (all / 273, middle / 49)
        }
        let spots: [(String, SIMD2<Float>, Float)] = [("inside the door", SIMD2(0, 34), 0), ("beside the door", SIMD2(18, 30), 0), ("in front of the door", SIMD2(0, 50), .pi), ("by the east wall", SIMD2(82, 0), -.pi / 2), ("by the north wall", SIMD2(10, -58), 0)]
        let moves: [(String, (Int, VillageWorld) -> Void)] = [
            ("turning by key", { frame, world in world.tell { $0.spin = frame < 200 ? 1 : 0 } }),
            ("turning the other way", { frame, world in world.tell { $0.spin = frame < 200 ? -1 : 0 } }),
            ("dragging", { frame, world in if frame < 120 { world.tell { $0.drag += SIMD2(7, 0) } } }),
            ("flicking", { frame, world in if frame < 10 { world.tell { $0.drag += SIMD2(-36, 0) } } }),
            ("walking aside", { frame, world in world.tell { $0.way = frame < 150 ? SIMD2(1, 0) : .zero } }),
        ]
        for kind in ["corgi", "eagle"] { for (place, spot, turn) in spots { for (move, drive) in moves {
            let world = open([pet(kind, "주인공")], at: home + SIMD3(spot.x, 2, spot.y), turn: turn)
            fill(world, 1); run(world, 1)
            var hid = 0, over = 0, worst: Float = 0
            for frame in 0..<220 {
                drive(frame, world); tick(world)
                let share = covered(world)
                (hid, over, worst) = (hid + (share.middle > 0.5 ? 1 : 0), over + (share.all > 0.6 ? 1 : 0), max(worst, share.all))
            }
            check("no wall sweeps over the pet \(move) \(place)", hid == 0 && over == 0, "\(kind): \(hid) frames, at most \(worst * 100)% of the screen")
        } } }
        // 벽 앞까지 달려가 멈출 뿐이면 어느 벽도 비켜나지 않는다. 곧 있을 자리를 미리 볼 때 몸이 벽을 지나간다고 보지 않는다.
        for kind in ["sparrow", "cheese", "corgi", "eagle"] { for (spot, turn, way) in [(SIMD2(0, -8), 0, SIMD2(0, 1)), (SIMD2(16, 0), -.pi / 2, SIMD2(0, 1)), (SIMD2(-16, 0), .pi / 2, SIMD2(0, 1)), (SIMD2(20, -8), 0, SIMD2(1, 0)), (SIMD2(-20, -8), 0, SIMD2(-1, 0))] as [(SIMD2<Float>, Float, SIMD2<Float>)] {
            let world = open([pet(kind, "주인공")], at: home + SIMD3(spot.x, 2, spot.y), turn: turn)
            fill(world, 1); run(world, 1)
            var gone = Set<UInt8>()
            world.tell { ($0.way, $0.fast) = (way, true) }
            for _ in 0..<150 { tick(world); gone.formUnion(clearing(world).gone.keys) }
            check("running up to a wall leaves it in place", gone.isEmpty, "\(kind), turn \(turn), way \(way): \(gone.sorted())")
        } }
        print("Checked: no wall sweeps over the screen at the big house")
    }

    // 큰 집 한 채. 누구나 문으로 드나들고 벽을 지나지 못하며, 이웃은 들어가지 않는다. 진열대에는 내 아이템이, 책상에는 맥북이 있다.
    @MainActor static func house() {
        guard let grid = land() else { return }
        let home = VillageHome.center
        func sunk(_ actor: VillageActor) -> Bool { grid.solid(actor.at.x, actor.at.z) }
        for species in ["sparrow", "corgi", "walrus"] { for fps in [20, 60] {
            guard let (actor, _) = walker(species, SIMD2(0, 0), yaw: .pi, grid) else { continue }
            func walk(_ way: SIMD2<Float>, _ seconds: Float) -> Int {
                (0..<Int(seconds * Float(fps))).count { frame in actor.drive(way, hold: Float(frame) / Float(fps), dt: 1 / Float(fps), grid: grid); return sunk(actor) }
            }
            // 문의 한가운데가 아니어도, 문기둥에 살짝 걸려도 들어간다.
            for x in [0, -9, 9, -21, 21] as [Float] {
                actor.put(SIMD3(x, 0, home.z + 70), yaw: .pi, grid: grid)
                var through = walk(SIMD2(0, -1), 5)
                check("\(species) walks in through the door at \(fps) fps", VillageHome.inside(actor.at) && actor.at.y > home.y + 1, "\(actor.at) from \(x)")
                actor.put(SIMD3(x, 0, home.z), yaw: 0, grid: grid)
                through += walk(SIMD2(0, 1), 5)
                check("\(species) walks out through the door at \(fps) fps", actor.at.z > home.z + 60, "\(actor.at) from \(x)")
                check("\(species) does not go through the walls at \(fps) fps", through == 0, "\(through) frames")
            }
            // 벽으로 밀어도 문이 아니면 드나들지 못한다.
            var random = VillageRandom(19), leaks: [SIMD3<Float>] = []
            for round in 0..<40 {
                let inside = round % 2 == 0, angle = random.range(-.pi, .pi), way = SIMD2(sin(angle), cos(angle))
                actor.put(home + (inside ? SIMD3(random.range(-50, 50), 0, random.range(-12, 28)) : SIMD3(way.x * -96, 0, way.y * -76)), yaw: angle, grid: grid)
                guard !sunk(actor) else { continue }
                for frame in 0..<fps * 4 {
                    let before = actor.at
                    actor.drive(way, hold: Float(frame) / Float(fps), dt: 1 / Float(fps), grid: grid)
                    let was = simd_abs(SIMD2(before.x - home.x, before.z - home.z)), now = simd_abs(SIMD2(actor.at.x - home.x, actor.at.z - home.z)), gate = abs(actor.at.x - home.x) < VillageHome.door.x && actor.at.z > home.z
                    if sunk(actor) || !gate && (simd_reduce_max(was - VillageHome.outer) < 0) != (simd_reduce_max(now - VillageHome.outer) < 0) { leaks.append(actor.at); break }
                }
            }
            check("the walls hold \(species) at \(fps) fps", leaks.isEmpty, "\(leaks.prefix(4))")
        } }
        // 이웃이 갈 자리에 집은 없고, 안에 남겨 둔 펫은 걸어 나온다.
        let pets = [pet("corgi", "주인공"), pet("walrus", "큰"), pet("sparrow", "작은")], world = open(pets)
        fill(world, pets.count)
        guard let paths: VillagePaths = hidden("paths", of: world) else { check("the paths are there", false); return }
        check("neighbours never choose the house", [paths.lands, paths.lawns, paths.shades].allSatisfy { !$0.isEmpty && !$0.contains { VillageHome.covers(SIMD3($0.x, home.y, $0.y)) } })
        let guests = actors(world).filter { $0.key != pets[0].id }.map(\.value)
        for (index, guest) in guests.enumerated() { guest.put(home + SIMD3(Float(index) * 40 - 20, 0, 4), yaw: 0, grid: grid) }
        var left = guests.map { _ in false }
        for _ in 0..<120 * 60 where left.contains(false) {
            tick(world)
            for (index, guest) in guests.enumerated() where !VillageHome.covers(guest.at) { left[index] = true }
        }
        check("pets left in the house walk out", !left.contains(false), "\(guests.map(\.at))")
        print("Checked: the big house")
    }

    // 큰 집의 진열대. 방 안에 있는 동안 이름표가 모두 떠 있고, 눌러서 바로 입고 벗고 먹이고 연다.
    @MainActor static func shelf() {
        guard let grid = land() else { return }
        let home = VillageHome.center, star = pet("corgi", "주인공"), world = open([star])
        fill(world, 1)
        // 진열대. 보관함의 어떤 아이템도 빠짐없이 자리에 놓이고, 자리를 넘지 않으며, 펫의 빛을 받지 않는다.
        let every = PetOutfits.all.map { VillageGoods.Owned(item: $0.id, name: PetContent.localized($0.name), outfit: true) } + PetOutfits.consumables.map { VillageGoods.Owned(item: $0.id, name: PetContent.localized($0.name), outfit: false) }
        var goods = VillageGoods.make(every) { id in PetOutfits.consumables.first { $0.id == id } }
        check("every item can be shown", goods.count == every.count && every.count > 5, "\(goods.count) of \(every.count)")
        for good in goods { check("\(good.item) has a size", simd_reduce_min(good.high - good.low) > 0 && simd_reduce_max(good.high - good.low) < 400, "\(good.low) to \(good.high)") }
        for count in 1...VillageHome.seats {
            let seats = (0..<count).map { VillageHome.seat($0, of: count) }
            check("the seats of \(count) items are on the stand", seats.allSatisfy { seat in VillageHome.blocks.contains { simd_reduce_max(simd_abs(SIMD2(seat.x - home.x, seat.z - home.z) - $0.at) - $0.half) < 0 } })
            check("the names of \(count) items do not lie on each other", zip(seats, seats.dropFirst()).allSatisfy { abs($0.x - $1.x) > 7 })
        }
        var signs = every.enumerated().compactMap { index, thing in var thing = thing; thing.worn = index == 1; return VillageItemPill.drawn(thing, plated: false) }
        check("every item has a name to show", signs.count == every.count)
        // 입은 아이템의 이름표에 배지나 표시를 더하지 않는다. 글만 옅어진다(사용자 의견, 2026-12-29).
        if let plain = VillageItemPill.drawn(every[1], plated: false) { check("the name of a worn item has no badge", signs[1].worn && !plain.worn && signs[1].idle.size == plain.idle.size, "\(signs[1].idle.size) and \(plain.idle.size)") }
        // 자리를 다 채우고 이름도 길게 해서 본다.
        for index in goods.count..<max(goods.count, VillageHome.seats) {
            let like = goods[index % every.count], thing = VillageGoods.Owned(item: "more\(index)", name: "이름이 조금 긴 아이템 \(index)", outfit: true)
            goods.append(.init(item: thing.item, node: like.node.clone(), low: like.low, high: like.high))
            signs += [VillageItemPill.drawn(thing, plated: false)].compactMap { $0 }
        }
        world.post(.furnish(goods)); world.post(.label(signs, none: nil)); world.post(.laptop(VillageGoods.laptop()))
        guard let hero = actors(world)[star.id] else { check("the hero is there", false); return }
        func items() -> [VillageWorld.Pick] { world.picks.filter { $0.item != nil } }
        func up() -> Int { items().filter { !$0.label.isNull }.count }
        run(world, 1)
        check("no item can be pressed from outside", items().isEmpty, "\(items().count)")
        // 문간에서 진열대를 보면 아이템 이름이 모두 떠 있고, 이름표를 누르면 그 아이템이다.
        let screen = CGRect(origin: .zero, size: Home.size)
        hero.put(home + SIMD3(0, 0, 20), yaw: .pi, grid: grid); run(world, 2)
        check("every name is up in the house", up() == min(goods.count, VillageHome.seats), "\(up()) of \(goods.count)")
        let main = world.picks.first(where: \.main)
        for pick in items() where screen.contains(CGPoint(x: pick.label.midX, y: pick.label.midY)) && main?.rect.intersects(pick.label) != true {
            check("pressing a name presses its item", world.pick(at: CGPoint(x: pick.label.midX, y: pick.label.midY))?.item == pick.item, "\(pick.name)")
        }
        // 방 안을 다니며 둘러보아도 이름표가 서로 덮지 않고, 펫의 이름과도 겹치지 않는다.
        var touching: Set<String> = [], least = Int.max
        for x in [-40, -14, 14, 40] as [Float] { for z in [-12, 8, 24] as [Float] { for turn in [-0.5, 0, 0.5] as [Float] {
            hero.put(home + SIMD3(x, 0, z), yaw: .pi, grid: grid)
            world.tell { $0.drag.x += (turn - (world.lastPlace?.turn ?? 0)) / -0.0045 }; run(world, 1.2)
            let shown = items().filter { !$0.label.isNull && $0.label.intersects(screen) }
            if turn == 0, abs(x) < 20 { least = min(least, shown.count) }
            for (index, a) in shown.enumerated() { for b in shown[(index + 1)...] where a.label.insetBy(dx: 1, dy: 2).intersects(b.label.insetBy(dx: 1, dy: 2)) { touching.insert("\(a.name) and \(b.name) at \(x), \(z), \(turn)") } }
        } } }
        check("the names of the items do not lie on each other", touching.isEmpty, "\(touching.count): \(touching.sorted().prefix(4))")
        check("most names are up wherever the pet stands", least >= min(goods.count, VillageHome.seats) / 2, "\(least)")
        world.tell { $0.covers = [CGRect(x: -1e5, y: -1e5, width: 2e5, height: 2e5)] }; run(world, 1)
        check("the names of the items go behind the texts and buttons", up() == 0, "\(up())")
        world.tell { $0.covers = [] }
        hero.put(home + SIMD3(0, 0, 110), yaw: 0, grid: grid); run(world, 1.5)
        check("the names of the items stay in the house", items().isEmpty, "\(items().count)")
        if let box: VillageGoods = hidden("goods", of: world) {
            // 이름표는 빛을 받지 않는다.
            var shapes = 0, dull = 0
            box.node.enumerateHierarchy { node, _ in if let material = node.geometry?.firstMaterial, material.lightingModel != .constant { shapes += 1; if node.categoryBitMask != VillageGoods.mask { dull += 1 } } }
            check("the light of the room reaches every item and nothing else does", shapes > 4 && dull == 0, "\(dull) of \(shapes)")
            let laptop = box.node.childNodes.first { simd_distance($0.simdPosition, home + VillageHome.laptop) < 0.1 && !$0.isHidden }
            check("the laptop is on the desk", laptop != nil)
            // 맥북과 등은 저마다 책상 위에 떨어져 놓인다. 뚜껑의 끝이 등갓(반 폭 2.9)을 뚫은 적이 있다(2026-12-30).
            var low = SIMD3<Float>(repeating: 1e5), high = -low
            laptop?.enumerateHierarchy { node, _ in
                guard let (a, b) = node.geometry?.boundingBox else { return }
                for corner in 0..<8 {
                    let p = SIMD3(Float(corner & 1 == 0 ? a.x : b.x), Float(corner & 2 == 0 ? a.y : b.y), Float(corner & 4 == 0 ? a.z : b.z))
                    low = simd_min(low, node.simdConvertPosition(p, to: box.node) - home); high = simd_max(high, node.simdConvertPosition(p, to: box.node) - home)
                }
            }
            let desk = VillageHome.desk, lamp = VillageHome.reading.at
            check("the laptop and the lamp stand apart on the desk", low.x > desk.x - 16 && high.x < lamp.x - 3.9 && lamp.x + 2.9 < desk.x + 16 && low.z > -VillageHome.room.y && high.z < desk.z + 9.8, "\(low) to \(high), the lamp at \(lamp)")
        } else { check("the goods are there", false) }
        press(grid)
        print("Checked: the shelf in the big house")
    }

    // 실제 창에서 진열대의 아이템을 눌러 본다.
    @MainActor static func press(_ grid: VillageGrid) {
        let home = Home { store in store.habitat.current = pet("corgi", "주인공") }
        home.settle()
        let store = home.store, view = home.view!
        func change(_ edit: () -> Void) { edit(); spin(0.4); home.run(0.6) }
        guard let current = store.current, let outfit = PetOutfits.all.first(where: { $0.fits(family: current.family, species: current.species, stage: current.shownStage) }),
              let food = store.consumableDefinitions.first(where: { !$0.isChest }), let chest = store.consumableDefinitions.first(where: \.isChest) else { check("there are items to press", false); return }
        change {
            store.habitat.outfits = [PetOwnedOutfit(id: "wear", item: outfit.id, receivedAt: Date(), expiresAt: nil, source: "gift")]
            store.habitat.consumables = [food, chest].enumerated().map { PetOwnedConsumable(id: "use\($0)", item: $1.id, count: 2, receivedAt: Date(), expiresAt: nil, source: "gift") }
        }
        // 화면이 켜져 있으면 그리는 스레드가 같은 순간에 자리를 도로 써넣을 수 있어, 방 안에 들어설 때까지 옮긴다.
        // 시선은 앞의 검사가 멈춘 방향에서 이어지므로 진열대 쪽으로 돌린다.
        for _ in 0..<5 where home.world.picks.filter({ $0.item != nil && !$0.label.isNull }).count < 3 {
            actors(home.world)[current.id]?.put(VillageHome.center + SIMD3(0, 0, 20), yaw: .pi, grid: grid)
            home.world.tell { [turn = home.hero.turn] in $0.drag.x += turn / 0.0045 }
            home.run(2)
        }
        func spot(_ item: String) -> CGPoint? { home.world.picks.first { $0.item == item }.map { CGPoint(x: $0.label.midX, y: Home.size.height - $0.label.midY) } }
        // 이름표 한가운데를 누른다.
        func click(_ item: String) {
            guard let at = spot(item) else { check("\(item) can be pressed", false, "the pet at \(home.hero.at), \(home.world.picks.filter { $0.item != nil }.count) items, \(home.host.goods?.count ?? -1) on the shelf"); return }
            check("nothing lies over the name of \(item)", home.hosting.hitTest(at) === view)
            view.mouseMoved(with: home.mouse(.mouseMoved, at.x, at.y)); home.run(0.2); spin(0.05)
            check("the pointer changes over \(item)", home.host.pointed)
            view.mouseDown(with: home.mouse(.leftMouseDown, at.x, at.y)); view.mouseUp(with: home.mouse(.leftMouseUp, at.x, at.y)); spin(0.3); home.run(0.6)
        }
        // 진열대에 놓인 그 아이템의 도형이 보이는지.
        func shelved() -> Bool? {
            guard let box: VillageGoods = hidden("goods", of: home.world!), let list = Mirror(reflecting: box).children.first(where: { $0.label == "goods" })?.value else { return nil }
            return Mirror(reflecting: list).children.first { hidden("item", of: $0.value) == outfit.id }.flatMap { hidden("node", of: $0.value, as: SCNNode.self) }.map { !$0.isHidden }
        }
        func named() -> Bool { home.world.picks.contains { $0.item == outfit.id && !$0.label.isNull } }
        check("a hat waits on the shelf", shelved() == true && named())
        click(outfit.id)
        check("pressing a hat puts it on", store.current?.wears("wear") == true && worn(home.world))
        check("the hat on the pet is not on the shelf and its name stays", shelved() == false && named(), "\(String(describing: shelved())), \(named())")
        check("the name shows that it is worn", home.host.goods?.first { $0.item == outfit.id }.map { $0.worn && $0.act == .takeOff } == true)
        click(outfit.id)
        check("pressing it again takes it off", store.current?.wears("wear") == false && !worn(home.world))
        check("the hat is back on the shelf", shelved() == true && named())
        click(food.id)
        check("pressing food feeds the pet", store.ownedConsumables.first { $0.id == "use0" }.map { store.remaining(in: $0) } == 1, "\(store.useBlock(food.id, grantID: "use0")?.message ?? "no block")")
        check("the name counts what is left", home.host.goods?.first { $0.item == food.id }?.count == 1)
        if let id = store.meal?.id { store.finishMeal(id) }
        // 상자는 여는 연출만 띄운다. 열기는 그 화면이 한다(check-chests.swift).
        click(chest.id)
        check("pressing a chest opens it or says why not", home.host.chest?.item.id == chest.id || home.host.chestBlock != nil)
        change { home.host.chest = nil; home.host.chestBlock = nil }
        // 이 펫이 입을 수 없으면 입히지 않고 까닭을 띄운다.
        change { store.habitat.current?.hatched = false; store.habitat.current?.activeSeconds = 100 }
        home.run(1)
        check("an egg cannot wear anything", home.host.goods?.first { $0.item == outfit.id }?.block != nil)
        home.host.use(outfit.id); spin(0.2)
        check("pressing it leaves the egg as it was", store.current?.wears("wear") == false)
        home.host.close(); home.window.orderOut(nil); home.window.contentView = nil; spin(0.5)
    }

    // 땅 가까이 내려간 카메라가 더 올려다보면 고개를 든다. 걷거나 펫을 바꾸면 펫이 다시 보인다. 마을의 어떤 면도 한 평면에 겹치지 않는다. 겹치면 카메라가 움직일 때마다 두 색이 번갈아 지직거린다.
    @MainActor static func gaze() {
        for (name, at) in [("outside", SIMD3<Float>(6, 16, 62)), ("inside", VillageHome.center + SIMD3(0, 0, 10))] {
            let star = pet("gecko", "주인공"), other = pet("corgi", "다른 펫"), world = open([star, other], at: at)
            fill(world, 2); run(world, 1)
            func pitch() -> Float { asin(world.camera.simdOrientation.act(SIMD3(0, 0, -1)).y) }
            let floor = world.camera.simdPosition.y
            world.tell { $0.drag.y += 2000 }; run(world, 1.5)
            let up = max(pitch(), 0)
            check("the view looks far up \(name)", up > 0.8, "\(up)")
            check("the camera stays over the ground \(name)", world.camera.simdPosition.y > at.y - 1 && world.camera.simdPosition.y < floor + 1, "\(world.camera.simdPosition)")
            run(world, 2)
            check("the view stays up while the pet stands \(name)", abs(pitch() - up) < 0.05, "\(up) to \(pitch())")
            world.tell { $0.way = SIMD2(0, 1); $0.drag.y = 0 }; run(world, 1.5)
            let main = world.picks.first(where: \.main)
            check("walking brings the pet back \(name)", main.map { $0.rect.minY < Home.size.height - 40 } == true, "\(String(describing: main?.rect)), \(pitch())")
            world.tell { $0.way = .zero }; run(world, 0.5)
            world.tell { $0.drag.y += 2000 }; run(world, 1)
            world.tell { $0.current = other.id }; run(world, 2.5)
            check("changing the pet shows it \(name)", world.picks.first(where: \.main).map { $0.id == other.id && $0.rect.minY < Home.size.height - 40 } == true)
        }
        let doubled = VillageFaces.doubled(VillageFaces.village())
        check("no two faces in the village share a plane", doubled.isEmpty, "\(doubled.count): \(doubled.prefix(4))")
        print("Checked: looking up")
    }

    // 작은 펫의 발이 깔개와 방석과 널에 묻히지 않는다. 딛는 높이가 눈에 보이는 윗면과 같다.
    @MainActor static func soles() {
        guard let grid = land() else { return }
        let plan = VillagePlan(), home = VillageHome.center
        // 자리와 반 크기.
        let places: [(String, SIMD2<Float>, SIMD2<Float>)] = [
            ("the house", SIMD2(home.x, home.z), VillageHome.room), ("the bridge", VillageTerrain.bridge * 8, SIMD2(VillageProps.bridgeLong / 2, 7)), ("the stairs to the pier", SIMD2(36, 238), SIMD2(7.9, 16)), ("the pier", SIMD2(36, 312), SIMD2(7.9, 58)), ("the beach mat", SIMD2(-57, 244), SIMD2(6, 12)),
        ]
        let faces = ([plan.home] + plan.props).flatMap { mesh in stride(from: 0, to: mesh.indices.count - 2, by: 3).compactMap { at -> (low: SIMD3<Float>, high: SIMD3<Float>)? in
            let v = (0..<3).map { mesh.vertices[Int(mesh.indices[at + $0])] }, p = v.map(\.place)
            guard v[0].normal.y > 0.9 else { return nil }
            return (simd_min(simd_min(p[0], p[1]), p[2]), simd_max(simd_max(p[0], p[1]), p[2]))
        } }
        for (name, middle, half) in places {
            var sunk: [String] = [], cells = 0, tops: [SIMD2<Int>: Float] = [:]
            let near = faces.filter { $0.high.x > middle.x - half.x && $0.low.x < middle.x + half.x && $0.high.z > middle.y - half.y && $0.low.z < middle.y + half.y }
            for x in stride(from: middle.x - half.x + 0.7, to: middle.x + half.x, by: 1.3) { for z in stride(from: middle.y - half.y + 0.7, to: middle.y + half.y, by: 1.3) where !grid.solid(x, z) {
                let floor = grid.floor(x, z)
                cells += 1
                for face in near where face.low.x < x && face.high.x > x && face.low.z < z && face.high.z > z && face.high.y - floor < 5 { tops[SIMD2(Int(x * 10), Int(z * 10))] = max(tops[SIMD2(Int(x * 10), Int(z * 10))] ?? -99, face.high.y - floor) }
            } }
            for (at, gap) in tops where gap > 0.25 { sunk.append(String(format: "%.1f, %.1f by %.2f", Float(at.x) / 10, Float(at.y) / 10, gap)) }
            check("no foot sinks into \(name)", cells > 40 && !tops.isEmpty && sunk.count * 50 < cells, "\(sunk.count) of \(cells): \(sunk.sorted().prefix(4))")
        }
        // 뛰어오를 수 있는 물건은 눈에 보이는 면이 딛는 높이와 같다. 속에 묻히지도 허공에 뜨지도 않는다.
        var tops: [SIMD2<Int>: [Float]] = [:]
        func rise(_ mesh: VillageMesh, _ place: (SIMD3<Float>) -> SIMD3<Float> = { $0 }) {
            mesh.corners { a, b, c in
                let (a, b, c) = (place(a), place(b), place(c)), low = simd_min(simd_min(a, b), c) - 2, high = simd_max(simd_max(a, b), c) + 2
                for i in Int((low.x / 4).rounded(.down))...Int((high.x / 4).rounded(.down)) { for k in Int((low.z / 4).rounded(.down))...Int((high.z / 4).rounded(.down)) {
                    let middle = SIMD2(Float(i), Float(k)) * 4 + 2
                    guard grid.solid(middle.x, middle.y) else { continue }
                    let seen = [Float(-1.9), -0.95, 0, 0.95, 1.9].flatMap { x in [Float(-1.9), -0.95, 0, 0.95, 1.9].compactMap { VillageMesh.height(of: a, b, c, at: middle + SIMD2(x, $0)) } }
                    if let top = seen.max() { tops[SIMD2(i, k), default: []].append(top) }
                } }
            }
        }
        ([plan.home, plan.glow] + plan.props).forEach { rise($0) }
        let swing = simd_quatf(angle: VillagePlan.bow, axis: SIMD3(0, 1, 0))
        rise(VillageProps.boat()) { swing.act($0) + VillagePlan.boat }
        rise(VillageProps.camera()) { VillagePhoto.facing.act($0) + VillagePhoto.stand }
        var odd: [String] = [], stands = 0
        for i in -88..<88 { for k in -88..<88 {
            let x = Float(i) * 4 + 2, z = Float(k) * 4 + 2
            guard grid.solid(x, z) else { continue }
            let top = grid.top(x, z), floor = [(-6, 0), (6, 0), (0, -6), (0, 6)].map { grid.solid(x + $0.0, z + $0.1) ? 999 : max(grid.floor(x + $0.0, z + $0.1), grid.water(x + $0.0, z + $0.1) ?? -99) }.min()!
            guard floor < 900, top - floor < 24 else { continue }
            stands += 1
            if !(tops[SIMD2(i, k)] ?? []).contains(where: { abs($0 - top) < 1.6 }) { odd.append("\(x), \(z) at \(top)") }
        } }
        check("what a pet can jump on is as high as it looks", stands > 200 && odd.isEmpty, "\(odd.count) of \(stands): \(odd.prefix(6))")
        // 가장 작은 펫이 앉고 누워도 배와 꼬리가 깔개 위에 있다.
        check("the smallest pets stand on the rug", grid.floor(home.x, home.z + 6) == home.y + VillageHome.deck)
        print("Checked: feet on the rug and the planks")
    }

    // 눈에 보이는 것은 모두 막고, 아무것도 없는 데는 막지 않는다. 어떤 것은 막히고 어떤 것은 뚫고 지나가는 일이 없다(사용자 의견, 2026-12-29).
    // 몸이 닿는 높이(땅에서 세 칸 위부터 열 칸 위까지)에 도형이 있는 칸을 세어 판과 견준다. 풀, 꽃, 갈대는 헤치고 지나가므로 뺀다.
    @MainActor static func bars() {
        guard let grid = land() else { return }
        let plan = VillagePlan(), swing = simd_quatf(angle: VillagePlan.bow, axis: SIMD3(0, 1, 0)), home = VillageHome.center
        var seen: [SIMD2<Int>: String] = [:], any = Set<SIMD2<Int>>()
        func scan(_ name: String, _ mesh: VillageMesh, _ place: ((SIMD3<Float>) -> SIMD3<Float>)? = nil) {
            func look(_ low: SIMD3<Float>, _ high: SIMD3<Float>, _ up: Float = 0) {
                for i in Int((low.x / 4).rounded(.down))...Int((high.x / 4).rounded(.down)) { for k in Int((low.z / 4).rounded(.down))...Int((high.z / 4).rounded(.down)) {
                    let x = Float(i) * 4 + 2, z = Float(k) * 4 + 2, foot = max(grid.floor(x, z), grid.water(x, z) ?? -99)
                    func crosses(_ half: Float) -> Bool { high.x > x - half && low.x < x + half && high.z > z - half && low.z < z + half }
                    if high.y > foot + 0.4, crosses(1.9) { any.insert(SIMD2(i, k)) }
                    if high.y > foot + 3.2, low.y < foot + 9.8, crosses(1.1) { seen[SIMD2(i, k)] = name }
                } }
            }
            guard let place else { mesh.faces(nil, look); return }
            // 비스듬히 놓인 것은 잘게 나눠 본다.
            mesh.corners { a, b, c in
                let p = place(a), u = (place(b) - p) / 8, v = (place(c) - p) / 8
                for i in 0..<8 { for k in 0..<(8 - i) { let q = p + u * Float(i) + v * Float(k); look(simd_min(simd_min(q, q + u), q + v), simd_max(simd_max(q, q + u), q + v)) } }
            }
        }
        plan.props.forEach { scan("a prop", $0) }
        scan("the house", plan.home); scan("a light", plan.glow)
        scan("the boat", VillageProps.boat()) { swing.act($0) + VillagePlan.boat }
        let ghosts = seen.filter { at, _ in
            let x = Float(at.x) * 4 + 2, z = Float(at.y) * 4 + 2
            // 큰 집의 벽 밑동에 두른 걸레받이는 벽에 붙어 있어 몸이 벽에서 멈춘다.
            let skirt = simd_reduce_max(simd_abs(SIMD2(x - home.x, z - home.z)) - VillageHome.outer - 5) < 0
            return !grid.solid(x, z) && !skirt
        }
        check("whatever stands at the height of a body stops it", seen.count > 700 && ghosts.count < 6, "\(ghosts.count) of \(seen.count): \(ghosts.prefix(6).map { "\($1) at \($0.x * 4 + 2), \($0.y * 4 + 2)" })")
        var empty: [SIMD2<Int>] = [], solids = 0
        for i in -96..<96 { for k in -96..<96 {
            let x = Float(i) * 4 + 2, z = Float(k) * 4 + 2
            guard grid.solid(x, z) else { continue }
            solids += 1
            // 폭포(물 도형이라 여기서 세지 않는다)와 분수의 물은 막힌 데가 맞다.
            let falls = simd_distance(SIMD2(x, z), SIMD2(-156, -168)) < 60, pool = simd_distance(SIMD2(x, z), SIMD2(VillagePlan.fountain.x, VillagePlan.fountain.z)) < 32
            if !falls, !pool, !any.contains(SIMD2(i, k)) { empty.append(SIMD2(i * 4 + 2, k * 4 + 2)) }
        } }
        check("nothing unseen stops a body", solids > 1200 && empty.count < 8, "\(empty.count) of \(solids): \(empty.prefix(6))")
        print("Checked: what is seen stops the pets and what is not does not")
    }

    // 뛰기와 빨리 달리기. 벤치와 분수에 올라서고 다시 내려오며, 벽을 넘거나 물건 속에 갇히지 않는다. 뛰어도 화면은 크게 출렁이지 않는다.
    @MainActor static func leaps() {
        guard let grid = land() else { return }
        func drive(_ actor: VillageActor, _ way: SIMD2<Float>, _ seconds: Float, fast: Bool = false, fps: Float = 60, each: () -> Void = {}) {
            for frame in 0..<Int(seconds * fps) { actor.drive(way, hold: Float(frame) / fps, fast: fast, dt: 1 / fps, grid: grid); each() }
        }
        var peaks: [String: Float] = [:]
        for species in ["gecko", "sparrow", "mackerel", "corgi", "nureong", "eagle", "tortoise", "harp", "walrus"] {
            guard let (actor, _) = walker(species, SIMD2(6, 120), yaw: .pi, grid) else { continue }
            let from = actor.at
            var peak: Float = 0
            check("\(species) can jump", actor.leap() && !actor.leap())
            drive(actor, .zero, 1.2) { peak = max(peak, actor.at.y - from.y) }
            peaks[species] = peak
            check("\(species) lands where it jumped", !actor.aloft && actor.hop < 0.1 && simd_distance(actor.at, from) < 0.5, "\(from) to \(actor.at)")
            // Shift를 누르면 오래 달린 것보다 훨씬 빠르다.
            drive(actor, SIMD2(0, -1), 1.4); let run = actor.speed
            actor.put(from, yaw: .pi, grid: grid)
            drive(actor, SIMD2(0, -1), 0.8, fast: true)
            check("\(species) sprints", actor.speed > run * 1.4, "\(run) to \(actor.speed)")
        }
        check("cats jump high and turtles and seals barely leave the ground", (peaks["mackerel"] ?? 0) > (peaks["corgi"] ?? 99) && (peaks["tortoise"] ?? 99) < 5 && (peaks["harp"] ?? 99) < 7 && (peaks["gecko"] ?? 0) > 5, "\(peaks)")
        // 벤치와 분수.
        for species in ["mackerel", "corgi", "nureong", "eagle"] {
            guard let (actor, _) = walker(species, SIMD2(54, -40), yaw: .pi, grid) else { continue }
            // 발밑에 아무것도 없는데 떠 있지 않다.
            func grounded() -> Bool { abs(actor.at.y - (grid.solid(actor.at.x, actor.at.z) ? grid.top(actor.at.x, actor.at.z) : grid.floor(actor.at.x, actor.at.z))) < 1 }
            drive(actor, SIMD2(0, -1), 0.6)
            check("the bench stops \(species) on foot", !grid.solid(actor.at.x, actor.at.z) && actor.at.y < 17, "\(actor.at)")
            actor.put(SIMD3(54, 16, -58 + actor.snout), yaw: .pi, grid: grid)
            _ = actor.leap(); drive(actor, SIMD2(0, -1), 0.6); drive(actor, .zero, 0.6)
            // 큰 개는 코가 집 벽에 닿아 올라앉지 못하고 도로 내려선다.
            check("\(species) jumps on the bench", species == "nureong" ? grounded() : grid.solid(actor.at.x, actor.at.z) && grounded(), "\(actor.at)")
            if species != "nureong" {
                // 내려앉은 뒤에도 키를 누르고 있으면 벽을 따라 미끄러져 떨어지지 않고 그 자리에 선다. 등받이에 올라서거나 박히지 않는다.
                drive(actor, SIMD2(0, -1), 1.5)
                check("\(species) stays on the bench while the key is held", grid.solid(actor.at.x, actor.at.z) && grounded() && actor.at.z > -65, "\(actor.at)")
                for x in [46, 50, 58, 62] as [Float] {
                    actor.put(SIMD3(x, 0, -62), yaw: .pi, grid: grid); actor.at = SIMD3(x, grid.top(x, -62), -62)
                    drive(actor, SIMD2(0, -1), 1.5)
                    check("\(species) stays anywhere on the bench while the key is held", grid.solid(actor.at.x, actor.at.z) && grounded(), "\(x) to \(actor.at)")
                }
                // 돌아서도 밀려 떨어지지 않는다.
                drive(actor, .zero, 4) { actor.face(0, dt: 1 / 60) }
                check("\(species) turns around on the bench", grid.solid(actor.at.x, actor.at.z) && grounded(), "\(actor.at)")
            }
            drive(actor, SIMD2(0, 1), 1)
            check("\(species) steps down from the bench", actor.at.y == 16 && !grid.solid(actor.at.x, actor.at.z), "\(actor.at)")
            actor.put(SIMD3(0, 16, 24 + actor.snout), yaw: .pi, grid: grid)
            _ = actor.leap(); drive(actor, SIMD2(0, -1), 1.2)
            check("\(species) stands on something by the fountain", grounded(), "\(actor.at)")
            check("\(species) jumps into the fountain", grid.solid(actor.at.x, actor.at.z) && simd_length(SIMD2(actor.at.x, actor.at.z + 8)) < 21, "\(actor.at)")
            check("no one stands on the nest of the new egg", simd_length(SIMD2(actor.at.x, actor.at.z + 8)) > 10, "\(actor.at)")
        }
        // 부두에서 배로 뛰어 건너가 안에 서고, 다시 나온다. 손을 떼는 때에 따라 짧거나 길게 뛴다.
        for species in ["gecko", "mackerel", "corgi"] {
            guard let (actor, _) = walker(species, SIMD2(36, 338), yaw: .pi / 2, grid) else { continue }
            var aboard = false
            for hold in stride(from: Float(0.3), through: 0.9, by: 0.05) where !aboard {
                actor.put(SIMD3(36, 0, 338), yaw: .pi / 2, grid: grid)
                drive(actor, SIMD2(1, 0), 0.15, fast: true); _ = actor.leap()
                drive(actor, SIMD2(1, 0), hold, fast: true); drive(actor, .zero, 1.2)
                aboard = grid.solid(actor.at.x, actor.at.z) && simd_distance(SIMD2(actor.at.x, actor.at.z), SIMD2(VillagePlan.boat.x, VillagePlan.boat.z)) < 18 && abs(actor.at.y - grid.top(actor.at.x, actor.at.z)) < 1
            }
            // 볏도마뱀붙이는 한 번에 닿지 못한다. 부두의 말뚝을 딛고 건너간다.
            check("\(species) can jump into the boat", aboard || species == "gecko", "\(actor.at)")
            let deck = VillagePlan.boat
            actor.put(SIMD3(deck.x, 0, deck.z), yaw: 0, grid: grid); actor.at = SIMD3(deck.x, grid.top(deck.x, deck.z), deck.z)
            for _ in 0..<4 where grid.solid(actor.at.x, actor.at.z) { _ = actor.leap(); drive(actor, SIMD2(0, 1), 1) }
            check("\(species) can leave the boat", !grid.solid(actor.at.x, actor.at.z), "\(actor.at)")
        }
        // 올라선 채 이웃이 되면 어느 물건에서든 벽을 넘지 않는 가까운 빈자리로 내려온다.
        if let (actor, _) = walker("corgi", SIMD2(6, 120), yaw: 0, grid) {
            var tried = 0, bad: [SIMD2<Float>] = []
            for i in -90...90 { for k in -90...90 {
                let spot = SIMD2(Float(i) * 4 + 2, Float(k) * 4 + 2), top = grid.top(spot.x, spot.y)
                guard grid.solid(spot.x, spot.y), top - grid.floor(spot.x, spot.y) < 12 else { continue }
                actor.put(SIMD3(spot.x, 0, spot.y), yaw: 0, grid: grid); actor.at = SIMD3(spot.x, top, spot.y)
                actor.alight(grid)
                for _ in 0..<90 { actor.drive(.zero, hold: 0, dt: 1 / 60, grid: grid) }
                let to = SIMD2(actor.at.x, actor.at.z)
                tried += 1
                if grid.solid(to.x, to.y) || (0...20).contains(where: { let p = spot + (to - spot) * Float($0) / 20; return grid.solid(p.x, p.y) && grid.top(p.x, p.y) > top + 6 }) { bad.append(spot) }
            } }
            check("a pet steps down from anything without crossing a wall", tried > 100 && bad.isEmpty, "\(bad.count) of \(tried): \(bad.prefix(4))")
        }
        // 분수 안에서는 가장 작은 펫도 뛰어 나온다.
        for species in ["gecko", "sparrow", "tortoise", "mackerel"] {
            guard let (actor, _) = walker(species, SIMD2(0, 60), yaw: 0, grid) else { continue }
            actor.at = SIMD3(0, 26, 8)
            drive(actor, .zero, 1)
            for _ in 0..<4 where grid.solid(actor.at.x, actor.at.z) { _ = actor.leap(); drive(actor, SIMD2(0, 1), 1) }
            check("\(species) can leave the fountain", !grid.solid(actor.at.x, actor.at.z), "\(actor.at)")
        }
        // 아무렇게나 뛰고 달려도 벽을 넘거나 물건 속에 들어가지 않고, 걸어 나올 수 없는 곳에 갇히지 않는다.
        let home = VillageHome.center
        for species in ["gecko", "corgi", "eagle", "harp"] { for fps in [20, 60] as [Float] {
            guard let (actor, _) = walker(species, SIMD2(0, 60), yaw: 0, grid) else { continue }
            var random = VillageRandom(UInt64(fps) + 7), sunk: [SIMD3<Float>] = [], crossed: [SIMD3<Float>] = [], stuck: [SIMD3<Float>] = []
            for round in 0..<60 {
                let angle = random.range(-.pi, .pi)
                actor.put(round % 3 == 0 ? home + SIMD3(random.range(-40, 40), 0, random.range(0, 24)) : round % 3 == 1 ? home + SIMD3(sin(angle) * 90, 0, cos(angle) * 70) : SIMD3(sin(angle) * random.range(40, 260), 0, cos(angle) * random.range(40, 260)), yaw: angle, grid: grid)
                guard !grid.solid(actor.at.x, actor.at.z) else { continue }
                for _ in 0..<4 {
                    let angle = random.range(-.pi, .pi), way = SIMD2(sin(angle), cos(angle))
                    for frame in 0..<Int(fps) {
                        if frame % Int(fps * 0.7) == 0 { _ = actor.leap(room: VillageHome.inside(actor.at) ? VillageHome.tall - VillageHome.deck - actor.height - 2 : .infinity) }
                        let before = actor.at
                        actor.drive(way, hold: 1, fast: true, dt: 1 / fps, grid: grid)
                        if grid.solid(actor.at.x, actor.at.z), actor.at.y < grid.top(actor.at.x, actor.at.z) - 2 { sunk.append(actor.at) }
                        let was = simd_abs(SIMD2(before.x - home.x, before.z - home.z)), now = simd_abs(SIMD2(actor.at.x - home.x, actor.at.z - home.z)), gate = abs(actor.at.x - home.x) < VillageHome.door.x && actor.at.z > home.z
                        if !gate, (simd_reduce_max(was - VillageHome.outer) < 0) != (simd_reduce_max(now - VillageHome.outer) < 0) { crossed.append(actor.at) }
                    }
                }
                // 멈췄다가 네 쪽 가운데 어디로든 뛰면 나아간다.
                drive(actor, .zero, 1, fps: fps)
                let here = actor.at
                var far: Float = 0
                for way in [SIMD2<Float>(1, 0), SIMD2(-1, 0), SIMD2(0, 1), SIMD2(0, -1)] where far < 12 { _ = actor.leap(); drive(actor, way, 1.5, fps: fps) { far = max(far, simd_distance(actor.at, here)) } }
                if far < 12 { stuck.append(here) }
            }
            check("\(species) never jumps into a thing at \(fps) fps", sunk.isEmpty, "\(sunk.count): \(sunk.prefix(3))")
            check("\(species) does not jump through the walls at \(fps) fps", crossed.isEmpty, "\(crossed.count): \(crossed.prefix(3))")
            check("\(species) is never stuck at \(fps) fps", stuck.isEmpty, "\(stuck.count): \(stuck.prefix(3))")
        } }
        // 화면: 펫은 화면 안에서 솟고, 카메라는 그 반도 따라가지 않으며 툭 튀지 않는다. 데리고 다니던 펫이 벤치에 선 채 이웃이 되면 내려온다.
        for species in ["gecko", "corgi", "eagle"] {
            let star = pet(species, "주인공"), other = pet("mackerel", "다음"), world = open([star, other], at: SIMD3(6, 16, 120))
            fill(world, 2); run(world, 1)
            guard let hero = actors(world)[star.id] else { check("\(species) is in the village", false); continue }
            let eye = world.camera.simdPosition, from = hero.at
            var peak: Float = 0, drift: Float = 0, jerk: Float = 0, last = eye, high = CGFloat.infinity
            world.tell { $0.leap = true }
            for _ in 0..<80 {
                tick(world)
                let now = world.camera.simdPosition
                (peak, drift, jerk) = (max(peak, hero.at.y - from.y), max(drift, abs(now.y - eye.y)), max(jerk, simd_distance(now, last)))
                last = now
                if let main = world.picks.first(where: \.main) { high = min(high, main.rect.minY) }
            }
            check("space makes \(species) jump in the village", peak > 5 && !hero.aloft, "\(peak)")
            check("the view stays calm while \(species) jumps", drift < peak * 0.5 && jerk < 0.9, "\(drift) of \(peak), \(jerk) in a frame")
            check("\(species) stays on the screen", high > 0 && high < Home.size.height, "\(high)")
            check("the view comes back after \(species) jumps", simd_distance(world.camera.simdPosition, eye) < 0.6, "\(eye) to \(world.camera.simdPosition)")
            guard species != "gecko" else { continue }
            hero.put(SIMD3(54, 16, -40), yaw: .pi, grid: grid); run(world, 1)
            world.tell { $0.way = SIMD2(0, 1) }; run(world, 0.6); world.tell { $0.leap = true }; run(world, 0.6)
            world.tell { $0.way = .zero }; run(world, 0.5)
            check("\(species) sits on the bench", grid.solid(hero.at.x, hero.at.z), "\(hero.at)")
            // 내려온 새는 곧 스스로 날아오를 수도 있어, 땅에 닿은 때를 본다.
            world.tell { $0.current = other.id }
            var down = false
            for _ in 0..<30 where !down { run(world, 0.1); down = !grid.solid(hero.at.x, hero.at.z) && hero.at.y < 18 }
            check("\(species) comes down once it is a neighbour", down, "\(hero.at)")
        }
        print("Checked: jumping and running fast")
    }

    // 이름은 섬 어디에 있든 보여 숨은 펫도 찾을 수 있고, 그 이름을 눌러 고를 수 있다. 화면의 글과 버튼 뒤로 들어가거나 더 가까운 이름과 겹치면 사라지고, 가리킨 펫의 이름은 남는다. 주인공의 이름은 띄우지 않는다.
    @MainActor static func tags() {
        let pets = ["corgi", "snow", "mackerel", "gecko", "poodle", "persian", "harp", "forest", "tortoise", "spotted"].map { pet($0, "이름") }, world = open(pets)
        fill(world, pets.count); run(world, 1)
        let star = pets[0].id
        func named() -> Set<UUID> { Set(world.picks.filter { !$0.label.isNull }.map(\.id)).intersection(actors(world).filter { !$0.value.tag.node.isHidden }.keys) }
        // 둘러보면 모두의 이름이 나온다. 같은 쪽에 겹쳐 선 둘은 가까운 이름만 나오므로, 걸어서 떨어질 때까지 몇 바퀴 본다. 집이나 언덕 뒤에 숨어 몸을 누를 수 없는 펫은 이름으로 고른다.
        var found: Set<UUID> = [], veiled: Set<UUID> = [], wrong = 0, touching = 0
        world.tell { $0.hover = star }
        for _ in 0..<6 where found.count < pets.count - 1 || veiled.isEmpty { for _ in 0..<12 {
            world.tell { $0.drag.x += .pi / 6 / 0.0045 }; run(world, 0.7)
            let picks = world.picks, labels = picks.map(\.label).filter { !$0.isNull }
            found.formUnion(named())
            for pick in picks where pick.rect.isNull && !pick.main {
                veiled.insert(pick.id)
                let at = CGPoint(x: pick.label.midX, y: pick.label.midY), body = picks.contains { $0.rect.insetBy(dx: -5, dy: -5).contains(at) }
                if !body, world.pick(at: at)?.id != pick.id { wrong += 1 }
            }
            for (index, a) in labels.enumerated() { for b in labels[(index + 1)...] where a.insetBy(dx: 1, dy: 1).intersects(b.insetBy(dx: 1, dy: 1)) { touching += 1 } }
        } }
        world.tell { $0.hover = nil }
        check("every name but the own can be found by looking around", found == Set(pets.dropFirst().map(\.id)), "\(found.count) of \(pets.count - 1), \(found.contains(star) ? "with" : "without") the own")
        check("some pets are hidden and still have a name", !veiled.isEmpty)
        check("a hidden pet is picked by its name", wrong == 0, "\(wrong) misses")
        check("names do not lie on each other", touching == 0, "\(touching)")
        // 볼 것만 남기고 나머지 이웃은 카메라 뒤 먼 데에 세워 둔다. 지나가던 이웃의 이름이 끼어들면 무엇을 본 것인지 알 수 없다.
        func away(_ kept: VillageActor..., grid: VillageGrid) -> () -> Void {
            let turn = world.lastPlace!.turn, back = SIMD3<Float>(sin(turn), 0, cos(turn)), at = kept[0].at + back * 200, rest = actors(world).values.filter { one in !kept.contains { $0 === one } }
            return { for (index, one) in rest.enumerated() { one.put(at + SIMD3(back.z, 0, -back.x) * Float(index * 24 - 80), yaw: 0, grid: grid) } }
        }
        // 둘을 나란히 세우고 조금씩 떼어 놓아, 판이 끝만 스쳐도 하나를 거두는지 본다.
        if let grid = land(), let hero = actors(world)[star], let one = actors(world)[pets[1].id], let two = actors(world)[pets[2].id] {
            hero.put(VillagePlan.spawn, yaw: .pi, grid: grid); run(world, 1)
            let turn = world.lastPlace!.turn, ahead = SIMD3<Float>(-sin(turn), 0, -cos(turn)), right = SIMD3<Float>(cos(turn), 0, -sin(turn))
            let clear = away(hero, one, two, grid: grid)
            var close = 0, both = 0, last = 0
            for step in 0..<40 {
                for _ in 0..<16 {
                    clear()
                    one.put(hero.at + ahead * 30 - right * 26, yaw: 0, grid: grid); two.put(hero.at + ahead * 30 - right * (28 + Float(step) * 0.6), yaw: 0, grid: grid)
                    tick(world)
                }
                let labels = [one, two].compactMap { actor in world.picks.first { $0.id == actor.folk.id }?.label }.filter { !$0.isNull }
                if labels.count == 2 { both += 1; last = step; if labels[0].insetBy(dx: 1, dy: 1).intersects(labels[1].insetBy(dx: 1, dy: 1)) { close += 1 } }
            }
            check("two plates side by side do not touch", close == 0 && both > 4 && both < 36 && last == 39, "\(close) of \(both), last \(last)")
        }
        // 뒤에 있는 이웃의 이름은 앞에 있는 펫의 몸에 얹히지 않는다. 얹히면 앞에 있는 펫의 이름처럼 보인다.
        if let grid = land(), let hero = actors(world)[star], let near = actors(world)[pets[4].id], let far = actors(world)[pets[3].id] {
            let turn = world.lastPlace!.turn, ahead = SIMD3<Float>(-sin(turn), 0, -cos(turn)), right = SIMD3<Float>(cos(turn), 0, -sin(turn))
            let clear = away(hero, near, far, grid: grid)
            func line(_ off: Float) -> (near: CGRect, far: CGRect)? {
                for _ in 0..<40 {
                    clear()
                    near.put(hero.at + ahead * 24 + right * 26, yaw: 0, grid: grid); far.put(hero.at + ahead * 34 + right * (26 + off), yaw: 0, grid: grid)
                    tick(world)
                }
                guard let front = world.picks.first(where: { $0.id == near.folk.id }), let back = world.picks.first(where: { $0.id == far.folk.id }) else { return nil }
                return (front.label, back.label)
            }
            let over = line(0), beside = line(30)
            check("a name does not lie on a nearer pet", over?.near.isNull == false && over?.far.isNull == true, "\(String(describing: over))")
            check("the name is back beside it", beside?.near.isNull == false && beside?.far.isNull == false, "\(String(describing: beside))")
        }
        // 이름은 물건에 가려 반만 남지 않고, 숨은 이웃의 것은 통째로 옅은 판으로 바뀐다. 판은 작다.
        func sheets(_ actor: VillageActor) -> [SCNNode] { actor.tag.node.childNodes.sorted { $0.renderingOrder > $1.renderingOrder } }
        for actor in actors(world).values {
            check("every name has the same plate", abs(actor.tag.size(50, marked: false).x - actors(world)[star]!.tag.size(50, marked: false).x) < 0.01)
            check("things do not cut a name", sheets(actor).count == 2 && sheets(actor).allSatisfy { $0.geometry?.firstMaterial?.readsFromDepthBuffer == false })
            check("the names are small", actor.tag.size(50, marked: false).y <= 26 && actor.tag.size(900, marked: false).y >= 21)
        }
        // 큰 집 뒤에 세우면 옅어지고 광장에 세우면 또렷해진다. 그 자리에 가로등 같은 것이 있으면 옆으로 옮겨 다시 본다.
        if let grid = land(), let hero = actors(world)[star], let one = actors(world)[pets[5].id] {
            hero.put(VillagePlan.spawn, yaw: .pi, grid: grid)
            world.tell { $0.drag.x += world.lastPlace!.turn / 0.0045 }; run(world, 1.5)
            let clear = away(hero, one, grid: grid)
            func shares(_ z: Float) -> [CGFloat]? {
                for x in [0, 14, -14, 28, -28, 7, -7] as [Float] {
                    for _ in 0..<90 { clear(); one.put(SIMD3(x, 0, z), yaw: 0, grid: grid); tick(world) }
                    if named().contains(one.folk.id) { return sheets(one).map { $0.isHidden ? 0 : $0.opacity } }
                }
                return nil
            }
            let away = shares(-178), open = shares(34)
            check("the name behind the house is faint", away.map { $0[0] < 0.03 && $0[1] > 0.97 } == true, "\(String(describing: away)), turned \(world.lastPlace!.turn)")
            check("the name in the open is clear", open.map { $0[0] > 0.97 && $0[1] < 0.05 } == true, "\(String(describing: open))")
        }
        // 세워 두었던 이웃을 도로 앞에 흩어 놓는다.
        if let grid = land(), let hero = actors(world)[star] {
            let turn = world.lastPlace!.turn, ahead = SIMD3<Float>(-sin(turn), 0, -cos(turn)), right = SIMD3<Float>(cos(turn), 0, -sin(turn))
            for (index, other) in actors(world).values.filter({ $0 !== hero }).enumerated() { other.put(hero.at + ahead * Float(40 + index % 3 * 30) + right * Float(index * 22 - 88), yaw: 0, grid: grid) }
        }
        world.tell { $0.covers = [CGRect(x: -1e5, y: -1e5, width: 2e5, height: 2e5)] }; run(world, 1)
        check("names behind the texts are put away", named().isEmpty, "\(named().count) left")
        // 이웃은 저마다 걸어 화면 밖으로 나가기도 한다. 화면에 있는 이웃을 차례로 가리켜 본다.
        var pointed: [String] = []
        for other in pets.map(\.id) where other != star && !pointed.contains("stays") {
            world.tell { $0.hover = other }; run(world, 0.6)
            pointed.append(named() == [other] ? "stays" : "\(named().count)")
        }
        check("the name of the pointed pet stays", pointed.contains("stays"), pointed.joined(separator: " "))
        world.tell { $0.hover = nil; $0.covers = [] }; run(world, 1)
        var back = named().count
        for _ in 0..<12 where back < 2 { world.tell { $0.drag.x += .pi / 6 / 0.0045 }; run(world, 0.7); back = named().count }
        check("names come back", back > 1, "\(back)")
        // 다른 펫으로 바꾸면 그 펫의 이름이 사라지고 앞서 데리고 있던 펫의 이름이 나온다.
        if let grid = land(), let old = actors(world)[star], let next = actors(world)[pets[1].id] {
            next.put(old.at + SIMD3(0, 0, 16), yaw: .pi, grid: grid)
            world.tell { $0.current = pets[1].id }
            var back = false, own = false
            run(world, 1)
            for _ in 0..<12 {
                world.tell { $0.drag.x += .pi / 6 / 0.0045 }; run(world, 0.7)
                back = back || named().contains(star); own = own || named().contains(pets[1].id)
            }
            check("changing the pet swaps the names", back && !own, "the old one \(back), the new one \(own)")
        }
        // 투명도 줄이기나 대비 증가를 켜면 숨은 이웃의 판도 비치지 않는다. 판의 왼쪽 가운데 점을 본다.
        func plates(_ actor: VillageActor) -> [CGFloat] {
            sheets(actor).compactMap { sheet in
                guard let any = sheet.geometry?.firstMaterial?.diffuse.contents, CFGetTypeID(any as CFTypeRef) == CGImage.typeID else { return nil }
                let image = any as! CGImage
                return NSBitmapImageRep(cgImage: image).colorAt(x: 16, y: image.height * 2 / 5)?.alphaComponent
            }
        }
        for actor in actors(world).values.prefix(3) {
            let seen = plates(actor)
            check("only the plate of a hidden pet lets the village through", seen.count == 2 && seen[0] == 1 && seen[1] > 0.5 && seen[1] < 0.7, "\(seen)")
        }
        world.tell { $0.plated = true }; run(world, 0.2)
        for actor in actors(world).values.prefix(3) { check("the plates are solid with less transparency", plates(actor) == [1, 1], "\(plates(actor))") }
        print("Checked: names")
    }

    // 마을의 땅과, 그 위에 혼자 세운 펫. 마을 없이 걸음만 본다.
    @MainActor static func land() -> VillageGrid? { trails()?.grid }
    @MainActor static func trails() -> VillagePaths? {
        guard let paths: VillagePaths = hidden("paths", of: open([pet("corgi", "주인공")])) else { check("the paths are there", false); return nil }
        return paths
    }
    @MainActor static let caster = VillageCaster()
    @MainActor static func walker(_ species: String, _ at: SIMD2<Float>, yaw: Float, _ grid: VillageGrid, stage: PetStage = .grown) -> (VillageActor, VillageCast)? {
        let folk = VillageFolk(pet(species, species, stage))
        var made: VillageCast?
        for _ in 0..<2000 where made == nil {
            if let ready = caster.ready(folk.modelID + "-walk", color: folk.color, rare: false) { made = ready } else { caster.load(folk.modelID + "-walk", color: folk.color, rare: false) { _ in }; spin(0.005) }
        }
        guard let made else { check("\(species) has a walking body", false); return nil }
        let actor = VillageActor(folk, cast: made, blob: SCNPlane(width: 1, height: 1), tag: VillageTag(folk.name, font: PetFont.drawn(VillageTag.points)))
        actor.put(SIMD3(at.x, 0, at.y), yaw: yaw, grid: grid)
        return (actor, made)
    }

    // 걸을 때 디딘 발이 미끄러지지 않고, 출발과 도착이 튀지 않으며, 분수처럼 둥근 것은 돌아가고 넓은 벽 앞에서는 멈춘다.
    @MainActor static func steps() {
        guard let grid = land() else { return }
        // 풍차의 마당은 계단 꼭대기와 높이가 같다. 낮으면 등 뒤가 언덕이 되어 카메라가 치솟고 문이 파묻힌다.
        check("the windmill yard is level with its stairs", Set([(172, -108), (176, -118), (164, -118), (190, -118)].map { grid.floor($0.0, $0.1) }).count == 1)
        for species in ["corgi", "mackerel", "gecko", "tortoise", "eagle", "owl"] {
            guard let (actor, cast) = walker(species, SIMD2(6, 100), yaw: 0, grid) else { continue }
            let legs = ["legFL", "legFR", "legBL", "legBR"].filter { cast.pivots[$0] != nil }
            var now = 40.0, last: [SIMD3<Float>] = [], slip: Float = 0, planted: Float = 0, speed: Float = 0, jolt: Float = 0
            for frame in 0..<260 {
                now += 1 / 60
                actor.move(frame < 200 ? SIMD2(0, 1) : .zero, actor.pace.walk, swim: actor.pace.swim, dt: 1 / 60, grid: grid, quick: true)
                actor.pose(now: now, dt: 1 / 60, near: true, shadow: false, grid: grid)
                let soles = legs.compactMap { name in actor.part(name, .stand)?.simdConvertPosition(SIMD3(0, cast.sole - cast.pivots[name]![1], 0), to: nil) }
                if frame > 30, frame < 200 {
                    for (a, b) in zip(last, soles) where max(a.y - grid.floor(a.x, a.z), b.y - grid.floor(b.x, b.z)) < 0.14 * actor.scale {
                        slip += simd_length(SIMD2(b.x - a.x, b.z - a.z)) * 60
                        planted += 1
                    }
                }
                jolt = max(jolt, abs(actor.speed - speed) * 60)
                (last, speed) = (soles, actor.speed)
            }
            check("the planted feet of \(species) do not slide", planted > Float(legs.count) * 36 && slip / max(1, planted) < 1.6 * actor.scale, "slip \(slip / max(1, planted)) over \(planted)")
            check("\(species) starts and stops softly", jolt < 300 && speed == 0, "\(jolt)")
        }
        // 처음 자리에서 앞으로만 가도 분수를 돌아 큰 집 안까지 들어간다. 벽 앞에서는 멈추고 머리가 파묻히지 않는다.
        if let (actor, _) = walker("corgi", SIMD2(6, 62), yaw: .pi, grid) {
            for frame in 0..<330 { actor.drive(SIMD2(0, -1), hold: Float(frame) / 60, dt: 1 / 60, grid: grid); actor.pose(now: 40 + Double(frame) / 60, dt: 1 / 60, near: true, shadow: false, grid: grid) }
            check("walking straight goes round the fountain and into the house", VillageHome.inside(actor.at), "\(actor.at)")
        }
        if let (actor, _) = walker("corgi", SIMD2(-46, -50), yaw: .pi, grid) {
            for frame in 0..<200 { actor.drive(SIMD2(0, -1), hold: Float(frame) / 60, dt: 1 / 60, grid: grid) }
            let stop = actor.at
            for frame in 200..<230 { actor.drive(SIMD2(0, -1), hold: Float(frame) / 60, dt: 1 / 60, grid: grid) }
            let tip = actor.at + SIMD3(actor.forward.x, 0, actor.forward.y) * (actor.snout - 2)
            check("a wide wall stops the walk", simd_distance(actor.at, stop) < 0.2 && actor.speed < 3 && !grid.solid(tip.x, tip.z), "\(stop) to \(actor.at), speed \(actor.speed)")
        }
        // 가로등이나 문기둥의 모서리에 살짝 걸리면 비켜서 지나간다. 고개를 좌우로 떨며 제자리에 서 있지 않는다.
        for fps in [60, 30] {
            guard let (actor, _) = walker("corgi", SIMD2(6, 100), yaw: 0, grid) else { continue }
            // 한쪽 키를 3초 동안 누른다. 마지막 0.5초에 간 거리와 고개를 돌린 양.
            func hold(_ way: SIMD2<Float>, from: SIMD2<Float>) -> (went: Float, swung: Float) {
                actor.put(SIMD3(from.x, 0, from.y), yaw: atan2(way.x, way.y), grid: grid)
                var stop = actor.at, yaw = actor.yaw, swung: Float = 0
                for frame in 0..<fps * 3 {
                    if frame == fps * 5 / 2 { stop = actor.at; swung = 0 }
                    actor.drive(way, hold: Float(frame) / Float(fps), dt: 1 / Float(fps), grid: grid)
                    swung += abs(VillageActor.wrap(actor.yaw - yaw)); yaw = actor.yaw
                }
                return (simd_length(SIMD2(actor.at.x - stop.x, actor.at.z - stop.z)), swung)
            }
            for (x, z, way) in [(-73.4, -60, SIMD2(0, 1)), (-66.8, -60, SIMD2(0, 1)), (-70, -60, SIMD2(0, 1)), (84, -42, SIMD2(-1, 0)), (20, -58, SIMD2(1, 0))] as [(Float, Float, SIMD2<Float>)] {
                let end = hold(way, from: SIMD2(x, z))
                check("the pet slips past a corner from \(x), \(z) at \(fps) fps", end.went > 5, "went \(end.went), swung \(end.swung)")
            }
            var random = VillageRandom(3), hung: [SIMD3<Float>] = [], shaken = 0
            for _ in 0..<1200 {
                var from = SIMD2<Float>.zero
                repeat { from = SIMD2(random.range(-240, 240), random.range(-200, 260)) } while grid.solid(from.x, from.y) || grid.water(from.x, from.y) != nil
                let angle = Float(Int(random.range(0, 8))) * .pi / 4, way = SIMD2(sin(angle), cos(angle)), side = SIMD2(way.y, -way.x), end = hold(way, from: from)
                guard end.went < 2 else { continue }
                if end.swung > 0.15 { shaken += 1 }
                // 섰다면, 옆으로 다섯 칸 안에서 비켜서도 앞으로 갈 수 없는 자리여야 한다. 더 나갈 수 없는 바다 끝은 뺀다.
                guard simd_length(SIMD2(actor.at.x, actor.at.z)) < 340 else { continue }
                func open(_ aside: Float, _ ahead: Float) -> Bool {
                    let spot = SIMD2(actor.at.x, actor.at.z) + side * aside + way * ahead
                    return [SIMD2<Float>.zero, SIMD2(3.6, 0), SIMD2(-3.6, 0), SIMD2(0, 3.6), SIMD2(0, -3.6)].allSatisfy { !grid.solid(spot.x + $0.x, spot.y + $0.y) && grid.floor(spot.x + $0.x, spot.y + $0.y) - actor.at.y < 8.7 }
                }
                let through = (-5...5).contains { aside in
                    let aside = Float(aside)
                    return stride(from: Float(0), through: abs(aside), by: 0.5).allSatisfy { open(aside < 0 ? -$0 : $0, 0) } && stride(from: Float(0), through: 18, by: 1).allSatisfy { open(aside, $0) }
                }
                if through { hung.append(actor.at) }
            }
            check("the pet does not hang on corners at \(fps) fps", hung.count < 4, "\(hung)")
            check("the pet does not shake its head at a wall at \(fps) fps", shaken < 12, "\(shaken) of 1200")
        }
        print("Checked: steps")
    }

    // 어디에 들어가도 키로 나올 수 있고, 집 속으로 걸어 들어가지 않는다.
    @MainActor static func traps() {
        guard let grid = land() else { return }
        func inside(_ actor: VillageActor) -> Bool { grid.solid(actor.at.x, actor.at.z) && actor.at.y < grid.top(actor.at.x, actor.at.z) - 1 }
        // 여덟 쪽을 차례로 누르고 있을 때 가장 멀리 간 거리.
        func reach(_ actor: VillageActor) -> Float {
            let from = actor.at
            var best: Float = 0
            for step in 0..<8 where best < 24 {
                let way = Float(step * 3 % 8) * .pi / 4
                for frame in 0..<120 { actor.drive(SIMD2(sin(way), cos(way)), hold: Float(frame) / 60, dt: 1 / 60, grid: grid) }
                best = max(best, simd_length(SIMD2(actor.at.x - from.x, actor.at.z - from.z)))
            }
            return best
        }
        for species in ["snow", "persian", "corgi", "gecko", "harp"] {
            guard let (actor, _) = walker(species, SIMD2(6, 100), yaw: 0, grid) else { continue }
            // 개울이 바다로 나가는 곳과 섬 아무 데나.
            var random = VillageRandom(31), spots = [SIMD2<Float>(-247.6, 107.6), SIMD2(-246, 105), SIMD2(-240, 101), SIMD2(-252, 108), SIMD2(-234, 98), SIMD2(-226, 95)], stuck: [SIMD2<Float>] = []
            while spots.count < 260 { let spot = SIMD2(random.range(-330, 330), random.range(-330, 330)); if simd_length(spot) < 335, !grid.solid(spot.x, spot.y) { spots.append(spot) } }
            for spot in spots {
                actor.put(SIMD3(spot.x, 0, spot.y), yaw: random.range(-.pi, .pi), grid: grid)
                (actor.at.x, actor.at.z) = (spot.x, spot.y)
                // 볏도마뱀은 헤엄이 느려 바다 끝에서는 2초에 스물 남짓밖에 못 간다.
                if reach(actor) < 18 { stuck.append(spot) }
            }
            check("\(species) can walk out of anywhere", stuck.isEmpty, "stuck at \(stuck.prefix(5)), \(stuck.count) of \(spots.count)")
            // 벌집으로 걸어 들어가지 못한다. 돌아가는 동안에도 벽을 지나지 않는다.
            var walls = 0
            for (x, z, way) in [(180, 16, SIMD2(1, 0)), (180, 24, SIMD2(1, 0)), (216, 54, SIMD2(0, -1)), (188, 44, SIMD2(0.7, -0.7)), (224, -20, SIMD2(0, 1))] as [(Float, Float, SIMD2<Float>)] {
                actor.put(SIMD3(x, 16, z), yaw: atan2(way.x, way.y), grid: grid)
                for frame in 0..<240 { actor.drive(way, hold: Float(frame) / 60, dt: 1 / 60, grid: grid); if inside(actor) { walls += 1 } }
            }
            check("\(species) stays out of the beehive", walls == 0, "\(walls) frames inside")
        }
        // 덩치 큰 펫을 벽 옆으로 몰아도 옆구리가 벽에 오래 파묻혀 있지 않는다.
        for species in ["walrus", "chowchow"] {
            guard let (actor, _) = walker(species, SIMD2(6, 100), yaw: 0, grid) else { continue }
            var random = VillageRandom(7), sunk = 0, frames = 0
            for _ in 0..<220 {
                let spot = SIMD2(random.range(-200, 200), random.range(-200, 200)), way = random.range(-.pi, .pi)
                guard !grid.solid(spot.x, spot.y), grid.water(spot.x, spot.y) == nil else { continue }
                actor.put(SIMD3(spot.x, 0, spot.y), yaw: way, grid: grid)
                for frame in 0..<180 {
                    actor.drive(SIMD2(sin(way), cos(way)), hold: Float(frame) / 60, dt: 1 / 60, grid: grid)
                    guard frame > 60 else { continue }
                    frames += 1
                    let side = SIMD2(actor.forward.y, -actor.forward.x), middle = SIMD2(actor.at.x, actor.at.z) + actor.forward * (actor.snout - actor.reach)
                    if [Float(1), -1].contains(where: { let p = middle + side * (actor.girth * 0.7 * $0); return grid.solid(p.x, p.y) && actor.at.y < grid.top(p.x, p.y) - 1 }) { sunk += 1 }
                }
            }
            // 바다코끼리는 너비가 쉰다섯 칸이라 분수와 집 사이(마흔)와 문에서는 어쩔 수 없이 옆구리가 닿는다.
            check("the sides of \(species) stay out of the walls", frames > 5000 && Float(sunk) < Float(frames) * (species == "walrus" ? 0.09 : 0.05), "\(sunk) of \(frames) frames")
        }
        // 어쩌다 막힌 칸에 놓여도 스스로 나온다(가로등 칸, 분수, 벽 속, 진열대 속).
        if let (actor, _) = walker("corgi", SIMD2(6, 100), yaw: 0, grid) {
            for (x, z) in [(-70, -42), (4, -6), (-50, -74), (-20, -148)] as [(Float, Float)] {
                actor.put(SIMD3(6, 0, 100), yaw: 0, grid: grid)
                actor.at = SIMD3(x, grid.floor(x, z), z)
                guard inside(actor) else { check("the cell at \(x), \(z) is blocked", false); continue }
                for _ in 0..<240 { actor.move(.zero, 0, swim: 0, dt: 1 / 60, grid: grid, quick: true) }
                check("a pet slips out of a blocked cell", !inside(actor), "\(actor.at) from \(x), \(z)")
            }
        }
        // 기둥의 모서리가 두 어깨 사이에 들어와도 이웃은 조금 물러나서 돌아간다. 사진을 찍으러 오던 물범이 사진기의 다리에 걸려 3초 넘게 서 있던 적이 있다.
        let stand = VillagePhoto.stand, post = SIMD2(floor(stand.x / 4), floor(stand.z / 4))
        var low = SIMD2<Float>(repeating: .infinity), high = SIMD2<Float>(repeating: -.infinity)
        for i in -3...3 { for k in -3...3 {
            let cell = (post + SIMD2(Float(i), Float(k))) * 4
            if grid.solid(cell.x + 2, cell.y + 2) { (low, high) = (simd_min(low, cell), simd_max(high, cell + 4)) }
        } }
        check("the camera stands on a small spot", high.x - low.x < 9 && high.y - low.y < 9, "\(low) to \(high)")
        for species in ["harp", "corgi", "owl", "gecko"] {
            guard let (actor, _) = walker(species, SIMD2(6, 100), yaw: 0, grid) else { continue }
            for corner in [low, SIMD2(low.x, high.y), SIMD2(high.x, low.y), high] {
                let way = simd_normalize((low + high) / 2 - corner), from = corner - way * 0.02, goal = corner + way * 34
                actor.put(SIMD3(from.x, 0, from.y), yaw: atan2(way.x, way.y), grid: grid)
                (actor.at.x, actor.at.z) = (from.x, from.y)
                var frames = 0, gap = goal - from
                while frames < 60 * 6, simd_length(gap) > 8 {
                    actor.move(simd_normalize(gap), 50, swim: 50, dt: 1 / 60, grid: grid, quick: false)
                    gap = goal - SIMD2(actor.at.x, actor.at.z)
                    frames += 1
                }
                check("\(species) comes free of a post between its shoulders", frames < 60 * 4, "from \(from), now \(actor.at) after \(frames) frames")
            }
        }
        print("Checked: nowhere to get trapped")
    }

    // 이웃은 온 마을에 흩어져 돌아다닌다. 길을 가다 한 장씩 멈칫거리지 않고, 벽에 머리를 넣지 않는다.
    @MainActor static func neighbours() {
        let kinds = ["corgi", "snow", "gecko", "harp", "forest", "poodle", "persian", "spotted", "frilled", "tortoise", "chowchow", "walrus"]
        let pets = kinds.map { pet($0, $0) }, world = open(pets)
        fill(world, pets.count)
        guard let paths: VillagePaths = hidden("paths", of: world) else { check("the paths are there", false); return }
        let grid = paths.grid, list = actors(world).filter { $0.key != pets[0].id }.values
        var last = list.map(\.at), walked: Float = 0, froze = 0, buried = 0, held = list.map { _ in 0 }, longest = 0, going = 0
        // 가장 가까운 이웃까지의 거리의 합, 넷 넘게 뭉친 때, 저마다 돌아다닌 네모.
        var apart: Float = 0, bunched = 0, looks = 0, low = last, high = last
        for frame in 0..<60 * 90 {
            tick(world)
            if frame % 6 == 0 { spin(0.001) }
            for (index, actor) in list.enumerated() {
                let gone = simd_length(SIMD2(actor.at.x - last[index].x, actor.at.z - last[index].z))
                walked += gone
                if actor.speed > 5 { going += 1; if gone * 60 < 0.5 { froze += 1 } }
                let tip = actor.at + SIMD3(actor.forward.x, 0, actor.forward.y) * (actor.snout - 3)
                held[index] = grid.solid(tip.x, tip.z) && actor.at.y < grid.top(tip.x, tip.z) - 1 ? held[index] + 1 : 0
                (buried, longest) = (buried + min(1, held[index]), max(longest, held[index]))
                last[index] = actor.at
                (low[index], high[index]) = (simd_min(low[index], actor.at), simd_max(high[index], actor.at))
            }
            guard frame % 30 == 0 else { continue }
            looks += 1
            for at in last {
                let gaps = last.map { simd_length(SIMD2($0.x - at.x, $0.z - at.z)) }.sorted()
                apart += gaps[1]
                if gaps[4] < 90 { bunched += 1 }
            }
        }
        check("neighbours walk about", walked > 6000, "\(walked)")
        check("neighbours are spread over the island", apart / Float(looks * list.count) > 70, "\(apart / Float(looks * list.count))")
        check("neighbours do not crowd together", Float(bunched) < Float(looks * list.count) * 0.08, "\(bunched) of \(looks * list.count)")
        let roamed = zip(low, high).map { simd_length(SIMD2($1.x - $0.x, $1.z - $0.z)) }
        check("everyone roams far", roamed.filter { $0 > 150 }.count >= list.count - 2, "\(roamed.map { Int($0) })")
        check("neighbours do not stutter", Float(froze) < Float(going) * 0.004, "\(froze) of \(going) frames")
        // 모퉁이를 돌다가 잠깐 스치는 것은 괜찮고, 묻은 채로 서 있으면 안 된다.
        check("neighbours keep their heads out of the walls", longest < 60 && buried < 200, "\(longest) frames at a time, \(buried) in all")
        print("Checked: neighbours")
    }

    // 걸어서 갈 수 있는 모든 자리. 네 칸마다 하나씩이다. 몸의 다섯 자리로 한 칸씩 넓혀 가며, 뛰어내리고 헤엄쳐서 가는 데도 든다.
    static func reachable(_ grid: VillageGrid) -> [SIMD2<Float>] {
        let half = 352, side = half * 2 + 1
        func foot(_ p: SIMD2<Float>) -> Float { max(grid.floor(p.x, p.y), (grid.water(p.x, p.y) ?? -99) - 4) }
        func stops(_ p: SIMD2<Float>, _ foot: Float) -> Bool { grid.solid(p.x, p.y) ? foot < grid.top(p.x, p.y) - 1 : grid.floor(p.x, p.y) - foot > 8.7 }
        var seen = [Bool](repeating: false, count: side * side), queue = [SIMD2<Int>(6, 100)], cells: [SIMD2<Int>: SIMD2<Float>] = [:]
        seen[(100 + half) * side + 6 + half] = true
        while let at = queue.popLast() {
            let from = SIMD2<Float>(Float(at.x), Float(at.y)), high = foot(from), cell = SIMD2(Int((from.x / 4).rounded(.down)), Int((from.y / 4).rounded(.down)))
            if !grid.solid(from.x, from.y), cells[cell].map({ ($0.y, $0.x) > (from.y, from.x) }) ?? true { cells[cell] = from }
            for step in [SIMD2<Int>(1, 0), SIMD2(-1, 0), SIMD2(0, 1), SIMD2(0, -1)] {
                let next = at &+ step, p = SIMD2<Float>(Float(next.x), Float(next.y)), index = (next.y + half) * side + next.x + half
                guard simd_length(p) < 351, !seen[index], !VillageActor.probes.contains(where: { stops(p + $0, high) && !stops(from + $0, high) }) else { continue }
                seen[index] = true
                queue.append(next)
            }
        }
        return cells.sorted { ($0.key.x, $0.key.y) < ($1.key.x, $1.key.y) }.map(\.value)
    }

    // 이웃은 섬 어디에 서 있어도 마을로 돌아온다. 낭떠러지 아래 모래톱이나 턱과 턱 사이에 서면 길을 찾지 못하거나, 첫 마디를 건너뛰다 턱에 걸려 그대로 서 있던 적이 있다.
    @MainActor static func homing() {
        guard let paths = trails() else { return }
        let plan = VillagePlan(), grid = paths.grid, hearth = VillageHearth(fire: plan.fire, stools: plan.stools), home = SIMD2(VillagePlan.spawn.x, VillagePlan.spawn.z)
        let cells = reachable(grid)
        check("most of the island can be walked", cells.count > 18000, "\(cells.count) cells")
        final class Tally: @unchecked Sendable { let lock = NSLock(); var lost: [SIMD2<Float>] = [] }
        let tally = Tally(), some = stride(from: 0, to: cells.count, by: 3).map { cells[$0] }
        DispatchQueue.concurrentPerform(iterations: some.count) { index in
            guard paths.way(from: some[index], to: home, swims: false, whim: index, room: 4) == nil else { return }
            tally.lock.withLock { tally.lost.append(some[index]) }
        }
        check("every place has a way home", tally.lost.isEmpty, "\(tally.lost.count) of \(some.count): \(tally.lost.prefix(5))")
        // 실제로 갇혔던 자리. 턱에 바짝 붙어 있어 소수점 아래까지 맞춰 놓는다.
        let tight: [SIMD2<Float>] = [SIMD2(-178, -267.6), SIMD2(40, -199.6), SIMD2(-144.0005, -276.0006), SIMD2(-232, -224), SIMD2(-228.0009, -232.0002), SIMD2(-224.0003, -235.6), SIMD2(-231.6002, -225.5251), SIMD2(-99.7385, -276.0002), SIMD2(-172.00005, -268.0002), SIMD2(120.0001, -220.0002), SIMD2(156, -224.0003), SIMD2(-220, -56.000004)]
        for species in ["corgi", "nureong", "cheese", "gecko", "forest"] {
            guard let (actor, _) = walker(species, SIMD2(6, 100), yaw: 0, grid) else { continue }
            var held: [SIMD2<Float>] = []
            for (index, spot) in (tight + stride(from: 0, to: cells.count, by: 173).map { cells[$0] }).enumerated() {
                actor.put(SIMD3(spot.x, 0, spot.y), yaw: Float(index % 7), grid: grid)
                (actor.at.x, actor.at.z) = (spot.x, spot.y)
                let mind = VillageMind(actor)
                mind.resume(0)
                // 추운 날이라 불가로 간다. 눈밭에서 노는 개도 있으므로, 불가까지 오지 않아도 그 자리를 멀리 벗어나면 된다. 몸이 겨우 지나는 틈에서는 여러 번 만에 나오기도 해서 5분까지 본다.
                var asked: (from: SIMD2<Float>, to: SIMD2<Float>, swims: Bool)?, free = false
                for frame in 1...60 * 300 where !free {
                    let now = Double(frame) / 60
                    if let one = asked { asked = nil; mind.receive(paths.way(from: one.from, to: one.to, swims: one.swims, whim: index, room: actor.girth), now: now) }
                    mind.tick(VillageMind.Around(now: now, dt: 1 / 60, night: false, look: .cold, hearth: hearth, hero: nil, center: home, eye: SIMD3(6, 60, 200), wide: 0.6, others: [], apart: 90, paths: paths) { _, from, to, swims in asked = (from, to, swims) })
                    free = mind.act == .warm || simd_length(SIMD2(actor.at.x, actor.at.z) - spot) > 60
                }
                if !free { held.append(spot) }
            }
            check("\(species) walks home from anywhere", held.isEmpty, "\(held.count) stay: \(held.prefix(6))")
        }
        // 연못의 가장 깊은 물가. 물에 깊이 잠기는 고양이와 바닥을 딛고 선 개도 도마뱀과 똑같이 올라선다.
        for species in ["gecko", "cheese", "nureong"] {
            guard let (actor, _) = walker(species, SIMD2(6, 100), yaw: 0, grid) else { continue }
            actor.put(SIMD3(-220, 0, -58), yaw: -1.1, grid: grid)
            (actor.at.x, actor.at.z) = (-220, -56.000004)
            for _ in 0..<60 * 3 { actor.move(SIMD2(-0.894, 0.447), actor.pace.walk, swim: actor.pace.swim, dt: 1 / 60, grid: grid, quick: false) }
            check("\(species) climbs out of the pond", actor.at.x < -230 && actor.at.y > 15, "\(actor.at)")
        }
        print("Checked: a way home from \(cells.count) places")
    }

    // 추운 날에는 종마다 제 버릇대로 모닥불에 모인다. 도마뱀과 땅거북은 다 오고 물범은 오지 않는다. 자리는 겹치지 않고, 불을 보고 앉고, 광장에서 불꽃이 보이게 한쪽을 비운다(사용자 요청, 2026-12-30).
    @MainActor static func fire() {
        let plan = VillagePlan(), hearth = VillageHearth(fire: plan.fire, stools: plan.stools), grid = VillagePaths(plan).grid
        check("the campfire is beside the square", simd_length(hearth.center - SIMD2(VillagePlan.fountain.x, VillagePlan.fountain.z)) < 100, "\(hearth.center)")
        for stool in hearth.stools { check("a stump can be sat on", grid.solid(stool.x, stool.z) && abs(grid.top(stool.x, stool.z) - stool.y) < 0.1, "\(stool)") }
        let kinds = ["corgi", "cheese", "russianblue", "persian", "gecko", "frilled", "tortoise", "sparrow", "sparrow", "owl", "eagle", "seagull", "poodle", "chowchow", "harp", "spotted"]
        // 창을 연 처음 모습. 여러 번 열어 본다.
        var came: [String: Int] = [:], seats = 0
        for (look, hour) in [(VillageLook.snow, Float(11)), (.cold, 15), (.cold, 23.5), (.snow, 2)] {
            var pets = kinds.map { pet($0, $0) }
            var egg = pet("snow", "알")
            egg.hatched = false; egg.activeSeconds = 100
            pets.append(egg)
            let world = open(pets, look: look, hour: hour)
            fill(world, pets.count)
            // 처음부터 불가에 있던 펫만 본다. 곁에 서 있다가 막 걸어온 펫은 아직 앉는 중일 수 있다.
            let seated = Set(minds(world).filter { $0.value.act == .warm }.keys)
            // 앉은 모델은 뒤에서 실려 온다. 여기서는 시간이 실제보다 빨리 흐르므로 바쁜 Mac에서는 다 실릴 때까지 천천히 돌린다.
            for _ in 0..<1200 where actors(world).contains(where: { seated.contains($0.key) && $0.value.stance == .stand }) { spin(0.004); world.step(1 / 240) }
            run(world, 1.5)
            let all = actors(world), souls = minds(world), night = hour > 22 || hour < 6
            let near = pets.dropFirst().filter { seated.contains($0.id) && souls[$0.id]?.act == .warm || $0.id == egg.id && hearth.warms(SIMD2(all[$0.id]!.at.x, all[$0.id]!.at.z)) }
            for one in near { came[one.id == egg.id ? "egg" : one.species, default: 0] += 1 }
            seats += near.count
            for one in near where one.id != egg.id {
                let actor = all[one.id]!, at = SIMD2(actor.at.x, actor.at.z), off = VillageActor.wrap(hearth.facing(at) - actor.yaw), perched = souls[one.id]!.perched
                check("\(one.species) sits by the fire at once", actor.stance != .stand, "\(actor.stance) \(look) \(hour)")
                check("\(one.species) faces the fire", abs(off) < (actor.stance == .sleep ? 0.8 : 0.3), "\(off)")
                check("\(one.species) stays out of the fire", simd_length(at - hearth.center) > VillageHearth.ring + 2)
                check("\(one.species) is not in a stump", perched || !grid.solid(actor.at.x, actor.at.z), "\(actor.at)")
                if night, one.species != "owl", one.species != "cheese", one.species != "russianblue", one.species != "persian", !perched { check("\(one.species) sleeps by the fire at night", actor.stance == .sleep) }
            }
            // 불꽃이 처음 화면에서 보인다. 카메라와 불꽃 사이에 아무도 없다.
            let eye = SIMD3<Float>(6, 42, 131), flame = hearth.flame
            for one in near {
                let actor = all[one.id]!, middle = actor.at + SIMD3(0, actor.crown * 0.5, 0), line = flame - eye, along = simd_dot(middle - eye, line) / simd_length_squared(line)
                guard along < 0.97 else { continue }
                check("\(one.species) does not hide the flame", simd_length(middle - eye - line * along) > min(actor.crown * 0.5, actor.girth) * 0.7, "\(actor.at)")
            }
            for i in near.indices { for k in near.indices where k > i { if let bump = all[near[i].id]!.bumps(all[near[k].id]!) { check("\(near[i].species) and \(near[k].species) do not overlap", bump.deep < 1, "\(bump.deep)") } } }
            guard hour == 15 else { continue }
            // 날이 풀리면 하나둘 흩어지고, 다시 추워지면 걸어서 모인다. 알도 굴러갔다 돌아온다.
            world.tell { $0.look = .clear }
            run(world, 45)
            check("the crowd leaves when it warms up", !minds(world).values.contains { $0.act == .warm }, "\(minds(world).values.filter { $0.act == .warm }.map { "\($0.actor.folk.species) \($0.actor.at) \($0.actor.stance) perched \($0.perched)" })")
            for one in actors(world).values where one.gait == .egg { one.put(SIMD3(40, 16, 90), yaw: 0, grid: grid) }
            world.tell { $0.look = .cold }
            // 섬 끝까지 가던 거북이는 돌아오는 데 오래 걸린다. 다 오면 바로 넘어간다.
            let slow = pets.filter { ["gecko", "frilled", "tortoise"].contains($0.species) }
            for _ in 0..<18 where !slow.allSatisfy({ minds(world)[$0.id]?.act == .warm }) || !hearth.warms(SIMD2(actors(world)[egg.id]!.at.x, actors(world)[egg.id]!.at.z)) { run(world, 10) }
            let back = minds(world)
            for one in slow { check("\(one.species) walks to the fire when it gets cold", back[one.id]?.act == .warm, "\(back[one.id].map { "\($0.act)" } ?? "") at \(actors(world)[one.id]!.at)") }
            // 느린 셋이 마침 가까이 있었으면 멀리 간 다른 펫이 더 늦게 온다.
            func warm() -> [PetRecord] { let now = minds(world); return pets.dropFirst().filter { now[$0.id]?.act == .warm } }
            for _ in 0..<6 where warm().count < 7 { run(world, 10) }
            check("the crowd gathers again", warm().count >= 7, "\(warm().map(\.species))")
            check("the seals keep to the sea", !warm().contains { $0.family == "seal" })
            check("the egg rolls to the fire", hearth.warms(SIMD2(actors(world)[egg.id]!.at.x, actors(world)[egg.id]!.at.z)), "\(actors(world)[egg.id]!.at)")
            world.tell { $0.look = .clear }
            for _ in 0..<10 where simd_distance(actors(world)[egg.id]!.at, SIMD3(40, 16, 90)) > 13 { run(world, 10) }
            check("the egg rolls back when it warms up", simd_distance(actors(world)[egg.id]!.at, SIMD3(40, 16, 90)) < 14, "\(actors(world)[egg.id]!.at)")
        }
        for kind in ["gecko", "frilled", "tortoise", "egg"] { check("\(kind) always comes to the fire", came[kind] == 4, "\(came)") }
        // 코가 긴 개나 덩치 큰 거북도 불가에 오면 곧 앉는다. 그루터기 뒤에 자리를 잡아 물러났다 다가갔다 하며 서 있던 적이 있다.
        let paths = VillagePaths(plan), home = SIMD2(VillagePlan.spawn.x, VillagePlan.spawn.z)
        for species in ["forest", "nureong", "corgi", "coral", "poodle"] {
            var standing = 0, visits = 0
            // 마음의 난수는 펫마다 정해져 있어, 여러 마리로 나누어 본다.
            for round in 0..<8 {
                guard let (actor, _) = walker(species, SIMD2(6, 100), yaw: 0, grid) else { continue }
                for (stance, name) in [(VillageActor.Stance.sit, ""), (.sleep, "-sleep")] {
                    var made: VillageCast?
                    for _ in 0..<2000 where made == nil {
                        if let ready = caster.ready(actor.folk.modelID + name, color: actor.folk.color, rare: false) { made = ready } else { caster.load(actor.folk.modelID + name, color: actor.folk.color, rare: false) { _ in }; spin(0.005) }
                    }
                    if let made { actor.give(made, for: stance) }
                }
                for index in round * 20..<round * 20 + 20 {
                    let spot = paths.lawns[index * 7919 % paths.lawns.count], mind = VillageMind(actor)
                    actor.turn(to: .stand)
                    actor.put(SIMD3(spot.x, 0, spot.y), yaw: Float(index % 7), grid: grid)
                    mind.resume(0)
                    var asked: (from: SIMD2<Float>, to: SIMD2<Float>, swims: Bool)?, came: Int?, done = false
                    for frame in 1...60 * 120 where !done {
                        let now = Double(frame) / 60
                        if let one = asked { asked = nil; mind.receive(paths.way(from: one.from, to: one.to, swims: one.swims, whim: index, room: actor.girth), now: now) }
                        mind.tick(VillageMind.Around(now: now, dt: 1 / 60, night: false, look: .cold, hearth: hearth, hero: nil, center: home, eye: SIMD3(6, 60, 200), wide: 0.6, others: [], apart: 90, paths: paths) { _, from, to, swims in asked = (from, to, swims) })
                        guard mind.act == .warm else { came = nil; continue }
                        came = came ?? frame
                        if actor.stance != .stand { visits += 1; done = true } else if frame - came! > 60 * 8 { standing += 1; done = true }
                    }
                }
            }
            check("\(species) sits down by the fire", standing == 0 && visits > 100, "\(standing) keep standing, \(visits) sit")
        }
        for kind in ["harp", "spotted"] { check("\(kind) never comes to the fire", came[kind] == nil, "\(came)") }
        check("a crowd sits around the fire", seats > 4 * 8, "\(seats) seats")
        print("Checked: the campfire (\(seats / 4) seats at a time)")
    }

    // 펫끼리도 뚫고 지나가지 못한다. 부딪치면 밀거나 비켜 가고, 길목에 누운 이웃에게 갇히지도 않는다(사용자 의견, 2026-12-29).
    @MainActor static func crowds() {
        guard let grid = land() else { return }
        for (mine, theirs, egg) in [("corgi", "mackerel", false), ("corgi", "walrus", false), ("gecko", "nureong", false), ("walrus", "gecko", false), ("nureong", "corgi", true)] {
            let star = pet(mine, "주인공")
            var other = pet(theirs, "이웃")
            if egg { other.hatched = false; other.activeSeconds = 100 }
            for (way, name) in [(SIMD2<Float>(0, 1), "ahead"), (SIMD2(1, 0), "at the side")] {
                let world = open([star, other], at: SIMD3(6, 16, 150))
                fill(world, 2); run(world, 0.5)
                guard let a = actors(world)[star.id], let b = actors(world)[other.id] else { check("the pets are there", false); return }
                a.put(SIMD3(6, 16, 150), yaw: .pi, grid: grid)
                let along = SIMD2(way.x, -way.y), gap = a.snout + b.bulk + 30, spot = SIMD2<Float>(6, 150) + along * gap
                b.put(SIMD3(spot.x, 16, spot.y), yaw: 0, grid: grid)
                var deep: Float = 0, touched = false, walls = 0
                world.tell { $0.way = way; $0.fast = true }
                for _ in 0..<150 {
                    tick(world)
                    if let bump = a.bumps(b) { touched = true; deep = max(deep, bump.deep) }
                    for one in [a, b] where grid.solid(one.at.x, one.at.z) && one.at.y < grid.top(one.at.x, one.at.z) - 1 { walls += 1 }
                }
                check("\(mine) does not run through \(theirs)\(egg ? " in an egg" : "") \(name)", deep < min(a.girth, b.girth) * 0.6, "\(deep) deep, girths \(a.girth) and \(b.girth), touched \(touched)")
                check("nobody is pushed into a wall by \(mine) \(name)", walls == 0, "\(walls) frames")
            }
        }
        // 가만히 서 있는 주인공은 걸어와 부딪친 이웃에게 밀려 자리를 옮기지 않는다.
        for theirs in ["mackerel", "nureong", "walrus"] {
            var met = false, moved: Float = 0, deep: Float = 0
            // 이웃이 제 할 일로 앉아 버리면 처음부터 다시 걷게 한다.
            for _ in 0..<8 where !met {
                let star = pet("corgi", "주인공"), other = pet(theirs, "이웃"), world = open([star, other], at: SIMD3(6, 16, 150))
                fill(world, 2); run(world, 0.5)
                guard let a = actors(world)[star.id], let b = actors(world)[other.id] else { check("the pets are there", false); return }
                a.put(SIMD3(6, 16, 150), yaw: .pi, grid: grid)
                b.put(SIMD3(9, 16, 150 - a.snout - b.bulk - 20), yaw: 0, grid: grid)
                for frame in 0..<180 where b.stance == .stand {
                    b.drive(SIMD2(0, 1), hold: Float(frame) / 60, dt: 1 / 60, grid: grid)
                    tick(world)
                    // 부딪친 것은 그 프레임 안에 떼어 놓으므로, 닿을 만큼 가까웠는지로 본다.
                    if simd_distance(a.at, b.at) < a.bulk + b.bulk + 3 { met = true }
                    if let bump = a.bumps(b) { deep = max(deep, bump.deep) }
                }
                moved = max(moved, simd_distance(a.at, SIMD3(6, a.at.y, 150)))
            }
            check("\(theirs) does not push a standing pet away", met && moved < (theirs == "walrus" ? 8 : 4) && deep < 2.5, "moved \(moved), \(deep) deep, met \(met)")
        }
        // 문간에 자리 잡은 알. 밀고 나갈 수 있어야 한다.
        for species in ["gecko", "corgi", "nureong"] {
            let star = pet(species, "주인공")
            var other = pet("corgi", "알")
            other.hatched = false; other.activeSeconds = 100
            let house = VillageHome.center, world = open([star, other], at: house + SIMD3(0, 0, 0), turn: .pi)
            fill(world, 2); run(world, 0.5)
            guard let a = actors(world)[star.id], let b = actors(world)[other.id] else { check("the pets are there", false); return }
            a.put(house, yaw: 0, grid: grid)
            b.put(house + SIMD3(0, 0, VillageHome.room.y - 4), yaw: 0, grid: grid)
            world.tell { $0.way = SIMD2(0, 1) }; run(world, 8)
            check("an egg in the doorway does not lock \(species) in", a.at.z > house.z + VillageHome.room.y + 10, "\(species) at \(a.at), the egg at \(b.at)")
        }
        // 한자리에 겹쳐 놓여도 튀지 않고 천천히 떨어진다. 벽과 앉은 펫 사이에 끼이면 앉은 펫이 조금씩만 밀려 6초까지 걸린 적이 있다.
        let list = ["corgi", "mackerel", "poodle", "gecko", "tortoise"].map { pet($0, $0) }, world = open(list, at: SIMD3(6, 16, 150))
        fill(world, list.count); run(world, 0.5)
        let heap = Array(actors(world).values)
        for one in heap { one.put(SIMD3(6, 16, 150), yaw: 0, grid: grid) }
        var last = heap.map(\.at), leap: Float = 0, left = heap.count, frames = 0
        while frames < 240 || left > 0 && frames < 900 {
            tick(world)
            frames += 1; left = 0
            for (index, one) in heap.enumerated() { leap = max(leap, simd_length(SIMD2(one.at.x - last[index].x, one.at.z - last[index].z))); last[index] = one.at }
            for i in heap.indices { for k in heap.indices where k > i { if let bump = heap[i].bumps(heap[k]), bump.deep > 1.5 { left += 1 } } }
        }
        check("pets in one spot come apart without a jump", leap < 5 && left == 0, "\(leap) in a frame, \(left) pairs still together after \(frames) frames")
        print("Checked: pets do not pass through each other")
    }

    // 바다로 멀리 나가 등대섬까지 헤엄치고, 더 먼 데서는 부드럽게 멈춘다. 먼바다에 두고 온 펫은 스스로 돌아온다(사용자 의견, 2026-12-29).
    @MainActor static func voyage() {
        guard let grid = land() else { return }
        let islet = VillageIslet.top
        for species in ["corgi", "gecko", "harp"] {
            guard let (actor, _) = walker(species, SIMD2(6, 120), yaw: .pi, grid) else { continue }
            // 북쪽 물가에서 등대까지.
            let from = SIMD2<Float>(138, -400)
            actor.put(SIMD3(from.x, 0, from.y), yaw: .pi, grid: grid); (actor.at.x, actor.at.z) = (from.x, from.y)
            var swum: Float = 0, sunk = 0
            // 등대 둘레의 풀밭에 올라설 때까지. 등대에 막혀 옆으로 돌아가므로 가장 높은 칸을 꼭 밟지는 않는다.
            for frame in 0..<60 * 60 where actor.at.y < islet.y - 5 {
                let before = actor.at
                actor.drive(SIMD2(0, -1), hold: Float(frame) / 60, fast: true, dt: 1 / 60, grid: grid)
                if grid.water(actor.at.x, actor.at.z) != nil { swum += simd_distance(actor.at, before) }
                if actor.at.y < (grid.water(actor.at.x, actor.at.z) ?? -99) - actor.height { sunk += 1 }
            }
            check("\(species) swims to the lighthouse and walks up", swum > 200 && sunk == 0 && actor.at.y > islet.y - 5.5 && simd_distance(actor.at, islet) < 60, "\(actor.at) after \(swum)")
            // 등대 속으로 들어가지 않고 돌아간다.
            var inside = 0
            for _ in 0..<240 { actor.drive(SIMD2(0, -1), hold: 1, dt: 1 / 60, grid: grid); if VillageIslet.tower(actor.at.x, actor.at.z) { inside += 1 } }
            check("the lighthouse stops \(species)", inside == 0, "\(inside) frames inside, \(actor.at)")
            // 어느 쪽으로 나가도 멀리 가고, 끝에서 덜컥 막히지 않고 멈추며, 돌아올 수 있다.
            for angle in [Float(0), 1.9, 4.2] {
                let way = SIMD2(sin(angle), cos(angle)), start = way * 700
                actor.put(SIMD3(start.x, 0, start.y), yaw: angle, grid: grid); (actor.at.x, actor.at.z) = (start.x, start.y)
                var steps: [Float] = [], last = start
                for frame in 0..<60 * 40 { actor.drive(way, hold: Float(frame) / 60, fast: true, dt: 1 / 60, grid: grid); let now = SIMD2(actor.at.x, actor.at.z); steps.append(simd_distance(now, last)); last = now }
                let far = simd_length(last), jerk = zip(steps.dropFirst(60), steps.dropFirst(61)).map { abs($0 - $1) }.max() ?? 0
                check("\(species) goes far out and stops softly", far > 780 && far < 871 && jerk < 0.12, "\(far) out, \(jerk) in a frame")
                for frame in 0..<180 { actor.drive(-way, hold: Float(frame) / 60, dt: 1 / 60, grid: grid) }
                check("\(species) can turn back", simd_length(SIMD2(actor.at.x, actor.at.z)) < far - 15, "\(simd_length(SIMD2(actor.at.x, actor.at.z))) from \(far)")
            }
        }
        // 먼바다와 등대섬에 두고 온 펫.
        let pets = ["corgi", "snow", "harp", "gecko", "poodle"].map { pet($0, $0) }, world = open(pets)
        fill(world, pets.count); run(world, 0.5)
        let list = actors(world), spots: [SIMD2<Float>] = [SIMD2(300, 700), SIMD2(-560, -420), SIMD2(islet.x, islet.z + 40), SIMD2(islet.x - 30, islet.z - 190)]
        for (one, spot) in zip(pets.dropFirst(), spots) { guard let actor = list[one.id] else { continue }; actor.put(SIMD3(spot.x, 0, spot.y), yaw: 0, grid: grid); (actor.at.x, actor.at.z) = (spot.x, spot.y) }
        var home = Set<UUID>()
        for _ in 0..<60 * 150 where home.count < spots.count {
            tick(world)
            for one in pets.dropFirst() { if let at = list[one.id]?.at, simd_length(SIMD2(at.x, at.z)) < 340, one.species == "harp" || grid.water(at.x, at.z) == nil { home.insert(one.id) } }
        }
        check("pets left out at sea come home", home.count == spots.count, "\(pets.dropFirst().filter { !home.contains($0.id) }.map { "\($0.species) at \(list[$0.id]!.at)" })")
        print("Checked: far out at sea")
    }

    // 카메라와 주인공 사이에 이웃이 들어오면 비워 두고, 비키면 다시 보인다. 이름표는 남아 그 펫으로 바꿀 수 있다.
    @MainActor static func veils() {
        guard let grid = land() else { return }
        for calm in [false, true] {
            let pets = [pet("corgi", "주인공"), pet("cheese", "앞"), pet("poodle", "옆")], world = open(pets, calm: calm), mode = calm ? "with less motion" : "with motion"
            fill(world, pets.count)
            run(world, 1)
            let list = actors(world)
            guard let hero = list[pets[0].id], let front = list[pets[1].id], let side = list[pets[2].id] else { check("the pets are there", false); return }
            // 주인공에게서 카메라 쪽으로 along, 옆으로 off만큼 떨어진 자리에 붙잡아 둔다.
            func hold(_ frames: Int, _ actor: VillageActor, _ along: Float, _ off: Float, each: () -> Void = {}) {
                for _ in 0..<frames {
                    actor.put(SIMD3(hero.at.x + off, 0, hero.at.z + along), yaw: .pi / 2, grid: grid)
                    if actor === front { side.put(SIMD3(hero.at.x + 46, 0, hero.at.z), yaw: 0, grid: grid) }
                    tick(world)
                    each()
                }
            }
            hold(30, front, 20, -70)
            check("a pet at the side is shown \(mode)", !front.node.isHidden && front.node.opacity == 1 && !front.blob.isHidden)
            hold(calm ? 1 : 14, front, 20, 0)
            check("a pet in front of mine steps out of sight \(mode)", front.node.isHidden && front.blob.isHidden, "\(front.veil)")
            let pick = world.picks.first { $0.id == front.folk.id }
            check("its name stays \(mode)", !front.tag.node.isHidden && pick?.label.isNull == false && pick?.rect.isNull == true, "\(String(describing: pick))")
            check("the others stay \(mode)", !hero.node.isHidden && hero.node.opacity == 1 && !side.node.isHidden && side.node.opacity == 1)
            // 끝에 걸쳐 오락가락해도 깜빡이지 않는다.
            var edge: Float = 0
            while front.away, edge < 60 { edge += 0.5; hold(1, front, 20, edge) }
            check("the edge is found \(mode)", edge > 4 && edge < 40, "\(edge)")
            var turns = 0, was = front.away
            for step in 0..<40 { hold(3, front, 20, edge + (step % 2 == 0 ? 0.6 : -0.6)) { if front.away != was { turns += 1; was = front.away } } }
            check("it does not flicker at the edge \(mode)", turns < 2, "\(turns) turns")
            hold(calm ? 1 : 14, front, 20, -70)
            check("it is back once it is out of the way \(mode)", !front.node.isHidden && front.node.opacity == 1 && !front.blob.isHidden, "\(front.veil)")
            hold(20, front, -40, 0)
            check("a pet behind mine is shown \(mode)", !front.node.isHidden && front.node.opacity == 1)
            // 비워 둔 펫으로 바꾸면 그 펫이 바로 나온다.
            hold(20, front, 20, 0)
            world.tell { $0.current = front.folk.id }
            for _ in 0..<20 { tick(world) }
            check("a pet out of sight is shown once it is mine \(mode)", !front.node.isHidden && front.node.opacity == 1, "\(front.veil)")
        }
        print("Checked: nobody covers the pet")
    }

    // 몸의 크기는 종의 덩치를 따른다. 어느 종이나 자라면 커지고, 알은 모두 같다.
    @MainActor static func sizes() {
        guard let grid = land() else { return }
        func bulk(_ species: String) -> Float { walker(species, SIMD2(6, 100), yaw: 0, grid).map { let (actor, _) = $0; return actor.height * actor.reach * actor.girth } ?? 0 }
        let line = ["gecko", "pomeranian", "cheese", "corgi", "nureong", "spotted", "walrus"].map(bulk)
        check("bigger animals are bigger", bulk("sparrow") < bulk("owl") && zip(line, line.dropFirst()).allSatisfy { $0 < $1 }, "\(line)")
        // 실제로 보는 만큼 차이가 난다(사용자 요청, 2026-12-29).
        func tall(_ species: String) -> Float { walker(species, SIMD2(6, 100), yaw: 0, grid)?.0.height ?? 0 }
        let cat = tall("cheese")
        check("a sparrow is tiny, a dog is well above a cat and a walrus towers over them", tall("sparrow") < cat * 0.4 && tall("nureong") > cat * 1.5 && tall("walrus") > tall("nureong") * 1.5, "\(tall("sparrow")), \(cat), \(tall("nureong")), \(tall("walrus"))")
        check("every pet fits under the door", PetContent.allFamilies.flatMap(\.species).allSatisfy { tall($0.id) < VillageHome.door.y }, "\(tall("walrus"))")
        for species in PetContent.allFamilies.flatMap(\.species) {
            var egg = PetRecord(species: species.id)
            egg.family = PetContent.family(of: species.id)?.id
            check("the egg of \(species.id) keeps the secret", VillageFolk(egg).isEgg && VillageSize.scale(VillageFolk(egg)) == VillageSize.base)
            let folk = VillageFolk(pet(species.id, species.id)), scale = VillageSize.scale(folk)
            check("\(species.id) has a size", (0.25...2.5).contains(scale), "\(scale)")
        }
        // 그려진 몸과 계산에 쓰는 키가 같고, 가까운 몸과 먼 몸의 크기도 같다.
        for species in ["sparrow", "gecko", "corgi", "walrus"] {
            guard let (actor, cast) = walker(species, SIMD2(6, 100), yaw: 0, grid) else { continue }
            actor.pose(now: 40, dt: 0, near: true, shadow: false, grid: grid)
            let scale = VillageSize.scale(actor.folk)
            check("\(species) is drawn at its size", abs(actor.node.simdScale.y - scale) < 0.001 && abs(actor.height - cast.height * scale) < 0.001, "\(actor.node.simdScale)")
        }
        print("Checked: sizes")
    }

    // MARK: 날기

    static let flock = ["sparrow", "eagle", "seagull", "owl"]
    // 발이 떨어져 있는지. 낮은 턱에서 툭 떨어지는 동안에도 날개로 받친다.
    @MainActor static func aired(_ bird: VillageActor) -> Bool { bird.aloft || hidden("fall", of: bird, as: Float.self) ?? 0 != 0 }
    // 편 날개가 보이거나 접은 날개가 사라졌는지.
    @MainActor static func spread(_ bird: VillageActor) -> Bool {
        ["wingL", "wingR", "tipL", "tipR"].contains { bird.part($0, bird.stance)?.isHidden == false } || ["armL", "armR"].contains { bird.part($0, bird.stance)?.isHidden != false }
    }

    // 새도 스페이스를 한 번 더 누르기 전에는 걷고 콩콩 뛰고 헤엄치며, 그동안 날개는 접혀 있다. 뛰어오른 채 한 번 더 누르거나 누르고 있으면 날고, 누를수록 오르고, Shift로 내려와 앉는다(사용자 요청, 2026-12-30).
    @MainActor static func birds() {
        guard let paths = trails() else { return }
        let grid = paths.grid
        for species in flock {
            var rose = 0, open = 0, fast: Float = 0, swum = 0
            for (at, turn) in [(VillagePlan.spawn, Float(0)), (SIMD3<Float>(0, 16, 230), Float.pi), (SIMD3(-160, 80, -200), Float.pi / 2)] {
                let star = pet(species, "새"), world = VillageChecks.open([star], at: at, turn: turn)
                fill(world, 1)
                guard let bird = actors(world)[star.id] else { check("the \(species) is there", false); continue }
                var high = 0, down = 999
                for way in [SIMD2<Float>(0, 1), SIMD2(1, 1), .zero, SIMD2(-1, 0), SIMD2(0, -1)] {
                    world.tell { $0.way = way }
                    for _ in 0..<200 {
                        let before = bird.at.y
                        tick(world)
                        // 발밑과 그 둘레의 땅이나 물보다 높이 있으면서 0.2초가 넘게 내려오지 않으면 스스로 난 것이다. 턱에 뛰어오르는 것은 그보다 짧다.
                        var ground: Float = -99
                        for i in -2...2 { for k in -2...2 { let x = bird.at.x + Float(i) * 4, z = bird.at.z + Float(k) * 4; ground = max(ground, grid.floor(x, z), (grid.water(x, z) ?? -99) - bird.draught) } }
                        high = bird.at.y > ground + 1 && bird.at.y >= before ? high + 1 : 0
                        if high > 12 { rose += 1 }
                        // 내려앉은 뒤 날개를 다 접는 데 2초쯤 걸린다.
                        down = aired(bird) ? 0 : down + 1
                        if down > 140, spread(bird) { open += 1 }
                        if bird.wet > 0.9 { swum += 1 } else if !bird.aloft { fast = max(fast, bird.speed) }
                    }
                }
            }
            check("\(species) never leaves the ground by itself", rose == 0, "\(rose) frames")
            check("\(species) keeps its wings folded on foot", open == 0, "\(open) frames")
            check("\(species) runs", fast > 24, "\(fast)")
            check("\(species) swims in the sea", swum > 60, "\(swum) frames")
        }
        for (species, stage) in flock.map({ ($0, PetStage.grown) }) + flock.map({ ($0, .little) }) { autoreleasepool {
            guard let (bird, _) = walker(species, SIMD2(6, 120), yaw: .pi, grid, stage: stage), let wings = bird.wings else { check("\(species) has wings", false); return }
            let name = "\(stage) \(species)", start = bird.at
            var now = 40.0
            func fly(_ seconds: Float, _ way: SIMD2<Float> = .zero, up: Bool = false, down: Bool = false, each: () -> Void = {}) {
                for _ in 0..<Int(seconds * 60) {
                    _ = bird.beat(false, held: up)
                    bird.drive(way, hold: 1, fast: down, up: up, dt: 1 / 60, grid: grid)
                    now += 1 / 60
                    bird.pose(now: now, dt: 1 / 60, near: true, shadow: false, grid: grid)
                    each()
                }
            }
            func hang(_ x: Float, _ y: Float, _ z: Float) { bird.put(SIMD3(x, y, z), yaw: 0, grid: grid, keeps: true) }
            check("\(name) does not fly while it stands", !bird.beat(true, held: true) && !bird.flying)
            _ = bird.leap(); fly(1.2)
            check("\(name) only jumps at the first press", !bird.flying && !bird.aloft && simd_distance(bird.at, start) < 0.5, "\(bird.at)")
            _ = bird.leap(); fly(0.12)
            check("\(name) takes off at the second press", bird.beat(true, held: false) && bird.flying)
            fly(0.4)
            check("\(name) opens its wings", spread(bird))
            bird.put(start, yaw: .pi, grid: grid)
            _ = bird.leap(); fly(0.5, up: true)
            check("holding space takes \(name) off", bird.flying)
            // 누를 때마다 솟고, 손을 놓으면 그 자리에 머문다.
            func tap(_ count: Int) -> Float { let from = bird.at.y; for _ in 0..<count { _ = bird.beat(true, held: false); fly(0.3) }; return bird.at.y - from }
            let once = tap(1), more = tap(5)
            check("\(name) climbs with every press", once > 5 && more > once * 3, "\(once) and \(more)")
            fly(2)
            let hover = bird.at
            var drift: Float = 0
            fly(4) { drift = max(drift, simd_distance(bird.at, hover)) }
            check("\(name) stays in the air without a key", bird.flying && drift < 0.6, "\(drift)")
            var top: Float = 0
            fly(9, up: true) { top = max(top, bird.at.y) }
            check("\(name) stops at its ceiling", top <= wings.ceiling + 0.5 && bird.at.y > wings.ceiling - 3, "\(top) of \(wings.ceiling)")
            fly(2, SIMD2(0, 1))
            check("\(name) flies faster than it runs", bird.speed > bird.pace.run * 1.3, "\(bird.speed) and \(bird.pace.run)")
            // Shift만 눌러도 내려와 서고, 날개를 접는다.
            hang(6, 90, 120); fly(6, down: true)
            check("\(name) comes down with shift alone", !bird.flying && !bird.aloft && !bird.roosting && abs(bird.at.y - start.y) < 0.1, "\(bird.at) \(bird.flying)")
            fly(2.4)
            check("\(name) folds its wings after landing", !spread(bird))
            // 한참 그대로 두면 스스로 내려앉는다.
            hang(6, 60, 120); fly(10)
            check("\(name) keeps flying for a while", bird.flying && abs(bird.at.y - 60) < 1, "\(bird.at.y)")
            fly(8)
            check("\(name) lands when it is left alone", !bird.flying && !bird.aloft, "\(bird.at)")
            // 앞으로 날며 내려와도 멈춰 선 데가 땅이다.
            hang(6, 50, 200); fly(2.4, SIMD2(0, -1), down: true); fly(0.8)
            check("\(name) lands while it flies forward", !bird.flying && abs(bird.at.y - grid.floor(bird.at.x, bird.at.z)) < 9, "\(bird.at) over \(grid.floor(bird.at.x, bird.at.z))")
            // 벤치와 지붕과 큰 나무 위에 앉고, 거기서 걸어 내려오거나 다시 난다.
            for (place, x, z) in [("the bench", 54, -62), ("the roof", 20, -100), ("the great tree", 8, -212)] as [(String, Float, Float)] {
                guard let crest = grid.crest(x, z) else { check("\(place) can be landed on", false); continue }
                if crest + 24 > wings.ceiling { continue }
                hang(x, crest + 24, z); fly(4, down: true)
                check("\(name) lands on \(place)", !bird.flying && (bird.roosting || grid.solid(x, z)) && abs(bird.at.y - crest) < 6.5, "\(bird.at) of \(crest)")
                let perch = bird.at
                fly(3)
                check("\(name) stays on \(place)", bird.at.y == perch.y || simd_distance(bird.at, perch) < 0.3, "\(perch) to \(bird.at)")
                _ = bird.leap(); fly(0.12)
                check("\(name) takes off from \(place)", bird.beat(true, held: false) && bird.flying)
                fly(1, up: true)
                check("\(name) rises from \(place)", bird.at.y > perch.y + 15, "\(perch.y) to \(bird.at.y)")
            }
            // 물에 내려앉고, 물에서 다시 난다.
            if let sea = (60..<110).lazy.map({ Float($0) * 4 + 2 }).first(where: { z in (-3...3).allSatisfy { k in grid.water(2, z + Float(k) * 4).map { $0 - grid.floor(2, z + Float(k) * 4) > 8 } == true } }), let level = grid.water(2, sea) {
                hang(2, level + 40, sea); fly(5, down: true)
                check("\(name) lands on the sea", !bird.flying && bird.wet > 0.5 && abs(bird.at.y - level + bird.draught) < 1.5, "\(bird.at) of \(level), wet \(bird.wet)")
                _ = bird.leap(); fly(0.12)
                check("\(name) takes off from the sea", bird.beat(true, held: false) && bird.flying)
                fly(1, up: true)
                check("\(name) dries in the air", bird.at.y > level + 15 && bird.wet < 0.05, "\(bird.at.y), wet \(bird.wet)")
            } else { check("there is deep water to try", false) }
        } }
        // 불과 둥지와 폭포에는 내려앉지 않고, 아기와 새가 아닌 펫은 날지 못한다.
        var hot: [SIMD2<Float>] = []
        for i in -110..<110 { for k in -110..<110 { let p = SIMD2(Float(i) * 4 + 2, Float(k) * 4 + 2); if grid.perilous(p.x, p.y) { hot.append(p) } } }
        check("there are places not to land on", hot.count > 20, "\(hot.count)")
        for species in flock {
            guard let (bird, _) = walker(species, SIMD2(6, 120), yaw: 0, grid) else { continue }
            var burnt: [SIMD3<Float>] = [], hung: [SIMD3<Float>] = []
            for (index, p) in hot.enumerated() where index % 3 == 0 {
                bird.put(SIMD3(p.x, max(grid.crest(p.x, p.y) ?? -99, grid.floor(p.x, p.y), grid.water(p.x, p.y) ?? -99) + 30, p.y), yaw: Float(index), grid: grid, keeps: true)
                guard bird.flying else { continue }
                for _ in 0..<480 where bird.flying { bird.drive(.zero, hold: 0, fast: true, dt: 1 / 60, grid: grid) }
                if bird.flying { hung.append(bird.at) } else if grid.perilous(bird.at.x, bird.at.z) { burnt.append(bird.at) }
            }
            check("\(species) never lands on the fire, the nest or the waterfall", burnt.isEmpty, "\(burnt.count): \(burnt.prefix(3))")
            check("\(species) finds a place to land", hung.isEmpty, "\(hung.count) of \(hot.count / 3): \(hung.prefix(3))")
        }
        for (species, stage) in flock.map({ ($0, PetStage.baby) }) + [("corgi", .grown), ("mackerel", .grown), ("gecko", .grown), ("harp", .grown)] {
            guard let (actor, _) = walker(species, SIMD2(6, 120), yaw: 0, grid, stage: stage) else { continue }
            var flew = false, peak: Float = 0
            for frame in 0..<240 {
                if frame % 60 == 0 { _ = actor.leap() }
                if actor.beat(frame % 12 == 0, held: true) || actor.flying { flew = true }
                actor.drive(SIMD2(0, -1), hold: 1, up: true, dt: 1 / 60, grid: grid)
                peak = max(peak, actor.hop)
            }
            check("\(stage) \(species) cannot fly", !flew && peak < 30, "\(peak)")
            let folk = actor.folk
            check("the hint knows that \(stage) \(species) cannot fly", !VillageWings.flies(folk))
        }
        // 아무 데서나 아무 쪽으로 날아도 갇히지 않는다. 멈춰 서면 스페이스나 뒤로 가기로 늘 빠져나온다. 앞으로 나는 동안 지붕이나 나무를 스쳐도 내려앉지 않고, 큰 집에서는 문으로만 나온다.
        final class Tally: @unchecked Sendable { let lock = NSLock(); var ran = 0, stuck = 0, sunk = 0, homes = 0, called = 0; var trapped: [String] = [], landed: [String] = [], leaks: [String] = [], shaken: [String] = [], lost: [String] = [] }
        let tally = Tally(), lanes = 8
        func brood(_ stage: PetStage) -> [[VillageActor]] { (0..<lanes).map { _ in flock.compactMap { walker($0, SIMD2(6, 120), yaw: 0, grid, stage: stage)?.0 } } }
        nonisolated(unsafe) let birds = brood(.grown), young = brood(.little)
        guard (birds + young).allSatisfy({ $0.count == flock.count }) else { return }
        DispatchQueue.concurrentPerform(iterations: lanes) { lane in
            var random = VillageRandom(UInt64(lane) + 41)
            for round in 0..<480 {
                let homely = round % 24 >= 16, high = random.range(20, 130), heading = random.range(-.pi, .pi), way = SIMD2(sin(heading), cos(heading)), walks = round % 8 < 4
                let bird = birds[lane][round % 4], middle = SIMD2(VillageHome.center.x, VillageHome.center.z), from = homely ? middle + SIMD2(random.range(-62, 62), random.range(-38, 38)) : SIMD2(random.range(-280, 280), random.range(-320, 240))
                // 큰 집 안에서는 마을이 천장(VillageWorld.lid)을 정해 준다.
                func fly(_ way: SIMD2<Float>, up: Bool = false, down: Bool = false) {
                    let roof = VillageHome.ceiling(bird.at), inside = VillageHome.inside(SIMD3(bird.at.x, 20, bird.at.z)) && bird.at.y < roof
                    bird.drive(way, hold: 1, fast: down, up: up, lid: inside ? roof - bird.height * 0.9 - 4 : .infinity, dt: 1 / 60, grid: grid)
                }
                if walks {
                    // 땅에서 뛰어올라 잠깐 오르며 앞으로 간다.
                    guard !grid.solid(from.x, from.y), grid.water(from.x, from.y) == nil else { continue }
                    bird.put(SIMD3(from.x, 0, from.y), yaw: heading, grid: grid)
                    guard bird.leap() else { continue }
                    for _ in 0..<8 { fly(way) }
                    _ = bird.beat(true, held: true)
                } else {
                    if let crest = grid.crest(from.x, from.y), crest > high { continue }
                    bird.put(SIMD3(from.x, high, from.y), yaw: heading, grid: grid, keeps: true)
                }
                guard bird.flying else { continue }
                let rising = walks ? Int(random.range(6, 138)) : 0
                var still = 0, longest = 0, buried = 0, down = false, housed = false, leak = false, last = bird.at, halt = bird.at, travel: Float = 0
                for frame in 0..<360 {
                    let before = bird.at
                    fly(way, up: frame < rising)
                    // 마지막 1초 동안 움직인 거리. 많이 움직였는데 거의 제자리면 벽이나 잎에 대고 떨고 있는 것이다.
                    if frame < 300 { last = bird.at } else { travel += simd_distance(bird.at, before) }
                    // 방에 있다가 문을 지나지 않고 바깥벽이나 지붕 너머에 있으면 뚫고 나간 것이다.
                    let q = simd_abs(SIMD2(bird.at.x, bird.at.z) - middle), roof = VillageHome.ceiling(bird.at)
                    if q.x < VillageHome.room.x, q.y < VillageHome.room.y, bird.at.y < roof { housed = true } else if bird.at.z > middle.y, q.x < VillageHome.door.x + 1, bird.at.y < 60 { housed = false } else if housed, q.x > VillageHome.outer.x + 1 || q.y > VillageHome.outer.y + 1 || bird.at.y > roof + 6 { leak = true }
                    still = simd_distance(bird.at, before) * 60 < 7 ? still + 1 : 0
                    if still > longest { (longest, halt) = (still, bird.at) }
                    if grid.hides(bird.at + SIMD3(0, bird.height * 0.5, 0)) { buried += 1 }
                    if !bird.flying { down = true }
                }
                let note = "\(bird.folk.species) from \(from) at \(walks ? 0 : high) to \(heading), now \(bird.at)", shook = travel > 8 && simd_distance(bird.at, last) < travel / 3
                var freed = longest < 72
                for (turn, up) in [(Float(0), true), (.pi, false), (.pi / 2, false), (-.pi / 2, false)] where !freed {
                    let was = bird.at
                    for _ in 0..<150 { fly(SIMD2(sin(heading + turn), cos(heading + turn)), up: up) }
                    freed = simd_distance(bird.at, was) > 16
                }
                tally.lock.lock()
                tally.ran += 1
                // 방 안과 큰 나무 밑에서는 벽을 마주 보고 멈추는 것이 맞다. 트인 데에서는 넘거나 비켜 가야 한다.
                if longest >= 72, !VillageHome.inside(SIMD3(halt.x, 20, halt.z)), simd_distance(SIMD2(halt.x, halt.z), SIMD2(VillagePlan.canopy.center.x, VillagePlan.canopy.center.z)) > 82 { tally.stuck += 1 }
                if homely { tally.homes += 1 } else if buried > 12 { tally.sunk += 1 }
                if leak { tally.leaks.append(note) }
                if shook { tally.shaken.append(note + ", \(travel) in a second") }
                if !freed { tally.trapped.append(note) }
                if down { tally.landed.append(note) }
                tally.lock.unlock()
            }
        }
        check("many flights were tried", tally.ran > 2000 && tally.homes > 500, "\(tally.ran), \(tally.homes) in the house")
        check("a bird leaves the house only by the door", tally.leaks.isEmpty, "\(tally.leaks.count) of \(tally.homes): \(tally.leaks.prefix(3))")
        check("a bird is never trapped", tally.trapped.isEmpty, "\(tally.trapped.count) of \(tally.ran): \(tally.trapped.prefix(3))")
        check("a bird rarely stops in front of something", tally.stuck < tally.ran / 100, "\(tally.stuck) of \(tally.ran)")
        check("a bird flying forward does not land by accident", tally.landed.isEmpty, "\(tally.landed.count): \(tally.landed.prefix(3))")
        check("a bird does not sink into things", tally.sunk < tally.ran / 50, "\(tally.sunk) of \(tally.ran)")
        check("a bird held against something hovers instead of shaking", tally.shaken.count < tally.ran / 200, "\(tally.shaken.count) of \(tally.ran): \(tally.shaken.prefix(3))")
        // 스스로 날아가던 이웃도, 지붕이나 나무 위에 앉아 있던 이웃도 사진을 찍으려고 부르면 늘 내려온다. 처마와 나뭇잎 밑에 걸린 새나 큰 나무를 넘지 못한 꼬마가 끝내 오지 못한 적이 있다.
        nonisolated(unsafe) let (skies, lands) = (paths.skies.filter { grid.crest($0.x, $0.y) == nil }, paths.lands.filter { grid.crest($0.x, $0.y) == nil })
        let front = SIMD2(sin(VillagePhoto.turn), cos(VillagePhoto.turn)), fountain = SIMD2(VillagePlan.fountain.x, VillagePlan.fountain.z), tripod = SIMD2(VillagePhoto.stand.x, VillagePhoto.stand.z)
        DispatchQueue.concurrentPerform(iterations: lanes) { lane in
            var random = VillageRandom(UInt64(lane) + 97)
            func spot(_ list: [SIMD2<Float>]) -> SIMD2<Float> { list[min(list.count - 1, Int(random.unit() * Float(list.count)))] }
            func find(_ make: () -> SIMD2<Float>, _ fits: (SIMD2<Float>) -> Bool) -> SIMD2<Float> { var found = make(); while !fits(found) { found = make() }; return found }
            for round in 0..<1200 {
                let bird = (round % 8 < 4 ? birds : young)[lane][round % 4]
                if round % 24 < 16 {
                    let start = spot(lands), aim = find({ spot(skies) }) { simd_distance($0, start) > 110 }
                    bird.put(SIMD3(start.x, 0, start.y), yaw: random.range(-.pi, .pi), grid: grid)
                    guard bird.launch() else { continue }
                    for _ in 0..<Int(random.range(0, 900)) where bird.flying { _ = bird.wing(to: aim, 1 / 60, grid) }
                } else {
                    let perch = find({ SIMD2(random.range(-280, 280), random.range(-320, 240)) }) { p in grid.crest(p.x, p.y).map { $0 > grid.floor(p.x, p.y) + 16 } == true }
                    bird.put(SIMD3(perch.x, grid.crest(perch.x, perch.y)!, perch.y), yaw: random.range(-.pi, .pi), grid: grid, keeps: true)
                }
                guard bird.lofty else { continue }
                let from = bird.at, seat = find({ fountain + front * random.range(40, 90) + SIMD2(front.y, -front.x) * random.range(-65, 65) }) { grid.crest($0.x, $0.y) == nil && !grid.solid($0.x, $0.y) && simd_distance($0, tripod) > 7 }
                // 지붕이나 나무 위에 내려앉은 것은 아직 온 것이 아니다. 마을도 땅에 닿을 때까지 다시 띄운다(VillageWorld.ferry).
                var frames = 0
                while frames < 60 * 25, !bird.wing(to: seat, 1 / 60, grid) || bird.lofty { frames += 1 }
                tally.lock.lock()
                tally.called += 1
                if frames >= 60 * 25 || simd_distance(SIMD2(bird.at.x, bird.at.z), seat) > 20 { tally.lost.append("\(bird.folk.stage) \(bird.folk.species) from \(from) to \(seat), now \(bird.at) after \(frames / 60)s") }
                tally.lock.unlock()
            }
        }
        check("many birds were called", tally.called > 5000, "\(tally.called)")
        check("a bird that is called always comes down", tally.lost.isEmpty, "\(tally.lost.count) of \(tally.called): \(tally.lost.prefix(3))")
        print("Checked: birds fly")
    }

    // 마을에서 데리고 있는 새. 창을 닫았다 열어도 하늘에서 이어지고, 바꾸거나 먹이거나 사진을 찍으면 내려온다. 큰 집 안에서도 지붕 밑에서 날고, 카메라가 따라간다.
    @MainActor static func flight() {
        guard let food = FoodModel.all.first else { check("there is food to try", false); return }
        func tap(_ world: VillageWorld, _ count: Int = 1) { for _ in 0..<count { world.tell { $0.leap = true }; run(world, 0.2) } }
        // 새가 어디쯤 보이는지. 나는 동안에도 늘 가로로는 한가운데이고, 머리부터 발끝까지 창 안에 있다.
        func framed(_ world: VillageWorld, _ bird: VillageActor) -> Bool {
            guard let main = world.picks.first(where: \.main) else { return false }
            // 날 때는 다리를 접어 몸이 발밑보다 조금 위에서 끝난다.
            let seat = seat(world, bird, sole: world.flying ? bird.height * 0.2 : 0)
            return seat.head > 0 && seat.feet < 1.02 && abs(main.rect.midX - Home.size.width / 2) < Home.size.width * 0.03
        }
        for species in flock { autoreleasepool {
            let star = pet(species, "새"), other = pet("mackerel", "다음"), world = open([star, other])
            fill(world, 2); run(world, 0.8)
            guard let paths: VillagePaths = hidden("paths", of: world), let bird = actors(world)[star.id], let cat = actors(world)[other.id] else { check("the pets are there", false); return }
            let grid = paths.grid
            func landed() -> Bool { !bird.lofty && !bird.aloft && !grid.solid(bird.at.x, bird.at.z) && abs(bird.at.y - grid.floor(bird.at.x, bird.at.z)) < 2 }
            tap(world); run(world, 1)
            check("\(species) only jumps at first", !world.flying && landed())
            tap(world, 2)
            check("\(species) flies at the second press", world.flying && bird.flying)
            tap(world, 5); run(world, 1.6)
            let high = bird.at.y
            run(world, 2)
            check("\(species) climbs and stays in the air", world.flying && high > 45 && abs(bird.at.y - high) < 1, "\(high) to \(bird.at.y)")
            check("\(species) is framed in the air", framed(world, bird), "\(seat(world, bird)) \(world.picks.first(where: \.main)?.rect ?? .null)")
            // 창을 닫았다 열면 그 자리에서 그대로 난다. 하늘에 있었다는 것을 적지 않은 예전 자리면 땅에 선다.
            guard let place = world.lastPlace else { check("the place is remembered", false); return }
            check("\(species) is remembered in the air", place.lofty == true && simd_distance(place.at, bird.at) < 1)
            for lofty in [true, false] {
                let data = try! JSONEncoder().encode(place)
                var json = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
                if !lofty { json["lofty"] = nil }
                guard let kept = try? JSONDecoder().decode(VillageWorld.Place.self, from: JSONSerialization.data(withJSONObject: json)) else { check("an older place can be read", false); continue }
                let again = open([star, other], place: kept)
                fill(again, 2)
                guard let bird = actors(again)[star.id] else { check("\(species) is there again", false); continue }
                if lofty { check("\(species) flies on after the window is opened again", again.flying && simd_distance(bird.at, place.at) < 1, "\(place.at) to \(bird.at)") } else { check("\(species) stands on the ground without the note", !again.flying && !bird.lofty && bird.at.y < 40, "\(bird.at)") }
                run(again, 1)
                check("\(species) stays there", again.flying == lofty && (!lofty || simd_distance(bird.at, place.at) < 2), "\(place.at) to \(bird.at)")
            }
            // 다른 펫으로 바꾸면 스스로 가까운 풀밭에 내려앉아 이웃으로 산다. 새로 고른 펫은 바로 걷는다.
            world.tell { $0.current = other.id; $0.way = SIMD2(0, 1) }
            let from = cat.at
            run(world, 1.4)
            check("the next pet walks while \(species) comes down", simd_distance(cat.at, from) > 10 && !world.flying)
            world.tell { $0.way = .zero }
            var waited = 0.0
            while bird.lofty, waited < 30 { run(world, 0.1); waited += 0.1 }
            check("\(species) comes down once it is a neighbour", landed(), "\(bird.at) after \(waited)s")
            // 하늘에서 간식을 주면 내려와서 먹는다.
            world.tell { $0.current = star.id }; run(world, 1)
            for _ in 0..<40 where !world.flying { tap(world) }
            tap(world, 4); run(world, 0.5)
            world.post(.eat(food.node())); run(world, 0.3)
            check("\(species) does not eat in the air", dish(world) == nil && bird.lofty)
            waited = 0
            while dish(world) == nil, waited < 20 { run(world, 0.1); waited += 0.1 }
            check("\(species) comes down to eat", dish(world) != nil && !bird.lofty, "after \(waited)s")
            run(world, 5)
            check("\(species) eats it up", dish(world) == nil)
            // 하늘에서 사진을 찍으면 제자리로 날아 내려와 같이 찍는다.
            tap(world, 6); run(world, 0.5)
            check("\(species) is in the air again", world.flying)
            let shots = Shots()
            world.onPhoto = { shots.list.append($0) }
            world.post(.photo)
            waited = 0
            while !shots.list.contains(.ready), waited < 20 { run(world, 0.1); waited += 0.1 }
            run(world, 1.5)
            if let seat = minds(world)[star.id]?.seat { check("\(species) flies to its seat for the photo", !bird.lofty && simd_distance(SIMD2(bird.at.x, bird.at.z), seat.at) < 1.5 && waited < Double(VillagePhoto.patience) + 0.3, "\(bird.at) for \(seat.at) after \(waited)s") } else { check("\(species) has a seat", false) }
            world.post(.scatter); run(world, 1)
            // 움직임을 줄였어도 키로는 난다.
            world.tell { $0.calm = true }; run(world, 0.5)
            tap(world, 3)
            check("\(species) flies with less motion", world.flying)
            run(world, 0.5); world.tell { $0.fast = true }; run(world, 5); world.tell { $0.fast = false }
            check("\(species) lands with less motion", !world.flying && !bird.lofty, "\(bird.at)")
            tap(world, 4)
            check("\(species) flies again", world.flying)
            world.tell { $0.current = other.id }; run(world, 0.1)
            check("\(species) is put on the ground at once with less motion", landed(), "\(bird.at)")
        } }
        // 지붕에 앉은 채 닫았다 열면 지붕에서 이어진다.
        for species in flock { autoreleasepool {
            guard let grid = land(), let crest = grid.crest(20, -100) else { check("the roof can be landed on", false); return }
            let star = pet(species, "새"), world = open([star], at: SIMD3(20, crest, -100), lofty: true)
            fill(world, 1); run(world, 1)
            guard let bird = actors(world)[star.id] else { check("\(species) is on the roof", false); return }
            check("\(species) sits on the roof again", bird.roosting && !world.flying && abs(bird.at.y - crest) < 1, "\(bird.at) of \(crest)")
            let seen = framed(world, bird), covered = lost(world, bird, grid)
            check("\(species) is framed on the roof", seen && !covered, "\(seat(world, bird))")
            check("the roof is remembered", world.lastPlace?.lofty == true)
            // 지붕을 걸어 내려오면 날개를 펴고 땅에 내려선다.
            world.tell { $0.way = SIMD2(0, -1) }; run(world, 4); world.tell { $0.way = .zero }; run(world, 7)
            check("\(species) walks off the roof", !bird.lofty && bird.at.y < 40, "\(bird.at)")
        } }
        // 큰 집 안에서 난다. 천장에 머리를 박지 않고, 카메라는 지붕 밑에 있고, 새가 다 보인다. 문으로 날아 나온다.
        for species in flock { autoreleasepool {
            let star = pet(species, "새"), world = open([star], at: VillageHome.center + SIMD3(0, 2, 12))
            fill(world, 1); run(world, 0.8)
            guard let paths: VillagePaths = hidden("paths", of: world), let bird = actors(world)[star.id] else { check("\(species) is in the room", false); return }
            var bumped: Float = -99, above = 0, cut = 0, away = 0, frames = 0
            @MainActor func watch(_ seconds: Double) {
                for _ in 0..<Int(seconds * 60) {
                    tick(world)
                    // 지붕 위로 나간 것은 세지 않는다.
                    guard VillageHome.inside(SIMD3(bird.at.x, 20, bird.at.z)), bird.at.y < VillageHome.ceiling(bird.at) else { continue }
                    frames += 1
                    let eye = world.camera.simdPosition
                    bumped = max(bumped, bird.at.y + bird.height * 0.9 - VillageHome.ceiling(bird.at))
                    if VillageHome.inside(SIMD3(eye.x, 20, eye.z)), eye.y > VillageHome.ceiling(eye) { above += 1 }
                    if !framed(world, bird) { cut += 1 }
                    if lost(world, bird, paths.grid) { away += 1 }
                }
            }
            tap(world, 3); check("\(species) takes off in the room", world.flying)
            world.tell { $0.jump = true }; watch(3); world.tell { $0.jump = false }
            for way in [SIMD2<Float>(1, 0), SIMD2(0, 1), SIMD2(-1, 0), SIMD2(-1, 1), SIMD2(1, -1)] {
                world.tell { $0.way = way; $0.spin = way.y == 0 ? way.x : 0 }; watch(1.6)
            }
            world.tell { $0.way = .zero; $0.spin = 0 }; watch(1.5)
            check("\(species) never bumps its head in the room", bumped < 0, "\(bumped)")
            check("the camera stays under the roof while \(species) flies", above == 0, "\(above) of \(frames) frames")
            check("\(species) is not cut off in the room", cut < frames / 20, "\(cut) of \(frames) frames")
            check("nothing hides \(species) in the room", away < frames / 12, "\(away) of \(frames) frames")
            bird.put(VillageHome.center + SIMD3(0, 16, 10), yaw: 0, grid: paths.grid, keeps: true)
            world.tell { $0.way = SIMD2(-sin(world.lastPlace?.turn ?? 0), -cos(world.lastPlace?.turn ?? 0)) }
            for _ in 0..<240 {
                // 카메라가 어느 쪽을 보든 남쪽(문)으로 간다.
                let turn = world.lastPlace?.turn ?? 0
                world.tell { $0.way = SIMD2(-sin(turn), -cos(turn)) }
                tick(world)
            }
            check("\(species) flies out of the door", bird.at.z > VillageHome.center.z + VillageHome.outer.y + 10 && world.flying, "\(bird.at)")
        } }
        // 하늘에서 자라도 그 자리에서 그대로 난다. 모습을 아기로 바꾸면 날지 못하므로 땅에 선다.
        for species in flock { autoreleasepool {
            var star = pet(species, "꼬마", .little)
            let world = open([star], at: SIMD3(40, 84, 90), lofty: true)
            fill(world, 1); run(world, 1)
            check("a little \(species) flies", world.flying)
            @MainActor func change(_ seconds: Double) -> (from: VillageActor?, to: VillageActor?) {
                let before = actors(world)[star.id]
                world.tell { $0.folks = [VillageFolk(star)] }
                for _ in 0..<1500 { tick(world); if actors(world)[star.id] !== before { break }; spin(0.002) }
                let after = actors(world)[star.id]
                run(world, seconds)
                return (before, after)
            }
            star.activeSeconds = PetStage.grown.start + 5000
            let grown = change(1.2)
            if let from = grown.from, let to = grown.to { check("\(species) flies on after growing up in the air", from !== to && to.folk.stage == "grown" && world.flying && simd_distance(from.at, to.at) < 8, "\(from.at) to \(to.at)") } else { check("\(species) is there after growing up", false) }
            star.look = "baby"
            let small = change(0.5)
            if let to = small.to { check("\(species) stands on the ground as a baby", small.from !== to && to.folk.stage == "baby" && !to.lofty && to.at.y < 40, "\(to.folk.stage) \(to.at)") } else { check("\(species) is there as a baby", false) }
        } }
        // 문으로 날아 들어가고 나올 때 카메라가 지붕을 뚫고 지나가지 않는다.
        for species in flock { for (from, to, high, turn) in [(SIMD2<Float>(62, -10), SIMD2<Float>(-48, -128), Float(34), Float(0)), (SIMD2(-62, -10), SIMD2(48, -128), 28, 0), (SIMD2(62, -10), SIMD2(-48, -128), 30, -0.7), (SIMD2(20, -34), SIMD2(-20, -140), 26, 0.5), (SIMD2(-44, 6), SIMD2(12, -140), 30, 0.2)] { autoreleasepool {
            let star = pet(species, "새"), world = open([star], at: SIMD3(from.x, high, from.y), turn: turn, lofty: true)
            fill(world, 1); run(world, 0.8)
            guard let bird = actors(world)[star.id] else { check("\(species) is before the door", false); return }
            for (goal, title) in [(to, "into"), (from, "out of")] {
                var pierced = 0, frames = 0, first = "", inside = false, went = false, now = false
                for frame in 0..<300 {
                    let door = SIMD2<Float>(0, VillageHome.center.z + VillageHome.outer.y), here = SIMD2(bird.at.x, bird.at.z)
                    if simd_length(door - here) < 9 { went = true }
                    let gap = (went ? goal : door) - here, d = simd_length(gap) > 6 ? simd_normalize(gap) : .zero
                    world.tell { $0.way = SIMD2(d.x * cos(turn) - d.y * sin(turn), -d.x * sin(turn) - d.y * cos(turn)) }
                    tick(world)
                    frames = frame + 1
                    now = VillageHome.inside(SIMD3(bird.at.x, 20, bird.at.z)) && bird.at.y < VillageHome.ceiling(bird.at)
                    if now { inside = true }
                    let eye = world.camera.simdPosition, spot = bird.at + SIMD3(0, bird.height * 0.6, 0)
                    // 천장에 거의 닿은 것은 뚫은 것이 아니다.
                    if stride(from: Float(0), through: 1, by: 0.02).contains(where: { VillageHome.piece(at: spot + (eye - spot) * $0 - SIMD3(0, 2, 0)) == .top }) { pierced += 1; if first.isEmpty { first = "\(bird.at) from \(eye)" } }
                    if d == .zero { break }
                }
                check("\(species) flies \(title) the house", inside && now == (title == "into"), "\(bird.at)")
                check("the camera follows \(species) \(title) the house without crossing the roof", pierced == 0, "\(pierced) of \(frames) frames from \(from) at \(high) \(turn), \(first)")
            }
        } } }
        // 방 안 높은 데서 등 뒤의 카메라와 함께 문으로 나갈 때도 지붕과 처마를 뚫지 않는다.
        for species in flock { for (x, turn) in [(Float(0), Float.pi), (18, 2.7), (-18, -2.7), (6, 2.2)] { autoreleasepool {
            let star = pet(species, "새"), world = open([star], at: VillageHome.center + SIMD3(x, 16, -6), turn: turn, lofty: true)
            fill(world, 1); run(world, 0.8)
            guard let bird = actors(world)[star.id] else { check("\(species) is in the room to leave", false); return }
            world.tell { $0.jump = true }; run(world, 1.6); world.tell { $0.jump = false }
            var pierced = 0, frames = 0, first = "", away = 0
            for _ in 0..<240 {
                let gap = SIMD2<Float>(0, VillageHome.center.z + VillageHome.outer.y + 130) - SIMD2(bird.at.x, bird.at.z), d = simd_normalize(gap)
                if simd_length(gap) < 12 { break }
                world.tell { $0.way = SIMD2(d.x * cos(turn) - d.y * sin(turn), -d.x * sin(turn) - d.y * cos(turn)) }
                tick(world)
                frames += 1
                let eye = world.camera.simdPosition, spot = bird.at + SIMD3(0, bird.height * 0.6, 0)
                let shut = stride(from: Float(0), through: 1, by: 0.02).contains { VillageHome.piece(at: spot + (eye - spot) * $0 - SIMD3(0, 2, 0)) == .top }
                if shut { pierced += 1; if first.isEmpty { first = "\(bird.at) from \(eye)" } }
                if !framed(world, bird) { away += 1 }
            }
            check("\(species) flies out ahead of the camera", bird.at.z > VillageHome.center.z + VillageHome.outer.y + 40 && world.flying, "\(bird.at)")
            check("the camera flies out after \(species) without crossing the roof", pierced == 0, "\(pierced) of \(frames) frames from \(x) \(turn), \(first)")
            check("\(species) stays in the frame on its way out", away < 10, "\(away) of \(frames) frames from \(x) \(turn)")
        } } }
        // 섬을 아무렇게나 날아다녀도 시선은 저절로 돌지 않고, 새는 화면에 있고, 오래 가리지 않으며, 카메라는 튀지 않는다.
        for species in flock { autoreleasepool {
            let star = pet(species, "새"), world = open([star])
            fill(world, 1); run(world, 0.5)
            guard let paths: VillagePaths = hidden("paths", of: world), let bird = actors(world)[star.id] else { check("\(species) is there to fly", false); return }
            var random = VillageRandom(31), left = 0, away = 0, spell = 0, longest = 0, jolt: Float = 0, turned: Float = 0, out = 0, flew = 0, under = 0, tops: Float = 0
            var eye = world.camera.simdPosition, speed = SIMD3<Float>.zero
            for frame in 0..<60 * 90 {
                left -= 1
                if left <= 0 {
                    let way = random.unit() < 0.2 ? SIMD2<Float>.zero : SIMD2(Float(Int(random.range(0, 3)) - 1), random.unit() < 0.75 ? 1 : -1), high = bird.at.y
                    // 섬 밖으로 멀리 가지 않게 가끔 안쪽으로 돌린다. 시선은 손으로 돌린다.
                    let far = simd_length(SIMD2(bird.at.x, bird.at.z)) > 260
                    world.tell { $0.way = way; $0.jump = random.unit() < (high < 60 ? 0.6 : 0.15); $0.fast = high > 90 && random.unit() < 0.5; $0.spin = 0 }
                    if far { bird.put(SIMD3(random.range(-120, 120), 0, random.range(60, 160)), yaw: 0, grid: paths.grid); (eye, speed) = (.zero, .zero) }
                    left = Int(random.range(30, 150))
                }
                if !world.flying, frame % 14 == 0 { world.tell { $0.leap = true } }
                tick(world)
                let now = world.camera.simdPosition, pace = (now - eye) * 60
                defer { eye = now }
                guard eye != .zero, world.flying else { speed = .zero; continue }
                if speed != .zero { jolt = max(jolt, simd_length(pace - speed)) }
                speed = pace
                flew += 1
                tops = max(tops, bird.at.y)
                turned = max(turned, abs(world.lastPlace?.turn ?? 0))
                if now.y < max(paths.grid.floor(now.x, now.z), paths.grid.water(now.x, now.z) ?? -99) + 1 { under += 1 }
                if !framed(world, bird) { out += 1 }
                if lost(world, bird, paths.grid) { away += 1; spell += 1; longest = max(longest, spell) } else { spell = 0 }
            }
            check("\(species) flies about", flew > 3000 && tops > 80, "\(flew) frames up to \(tops)")
            check("the view never turns by itself while \(species) flies", turned == 0, "\(turned)")
            check("\(species) stays in the frame", out < flew / 50, "\(out) of \(flew) frames")
            check("nothing hides \(species) for long", away < flew * 4 / 100 && longest < 90, "\(away) of \(flew) frames, longest \(longest)")
            check("the camera does not jump while \(species) flies", jolt < 160, "\(jolt)")
            check("the camera stays above the ground while \(species) flies", under == 0, "\(under) frames")
        } }
        print("Checked: flying with my bird")
    }

    // 이웃 새도 가끔 날아 다른 풀밭으로 간다. 늘 내려앉아 다시 걷고, 비가 오면 날지 않으며, 아기 새는 걸어만 다닌다.
    @MainActor static func flocks() {
        // 날아서 떠나고 내리는 자리는 날개 폭만큼 둘레가 트여 있다. 나뭇잎 끝에 붙은 자리로 내려오던 새가 나무 위에 내려앉아 뛰어다닌 적이 있다.
        if let paths = trails() {
            let tight = paths.skies.filter { spot in (-7...7).contains { x in (-7...7).contains { paths.grid.crest(spot.x + Float(x), spot.y + Float($0)) != nil } } }
            check("a bird has open sky where it lands", paths.skies.count > 1000 && tight.isEmpty, "\(tight.count) of \(paths.skies.count): \(tight.prefix(4))")
        }
        for (look, calm) in [(VillageLook.clear, false), (.rain, false), (.clear, true)] {
            let babies = flock.map { pet($0, "아기", .baby) }, grown = flock.map { pet($0, "어른") } + flock.map { pet($0, "꼬마", .little) }, pets = [pet("corgi", "강아지")] + grown + babies
            let world = open(pets, look: look)
            fill(world, pets.count)
            guard let paths: VillagePaths = hidden("paths", of: world) else { check("the paths are there", false); return }
            let list = actors(world), birds = grown.compactMap { list[$0.id] }, chicks = babies.compactMap { list[$0.id] }, title = "\(look)" + (calm ? " with less motion" : "")
            var flights = 0, since = [Int](repeating: 0, count: birds.count), longest = 0, rough = 0, open = 0, folded = [Int](repeating: 999, count: birds.count), walked: Float = 0, strays = 0, hatchlings = 0
            if calm { for _ in 0..<2400 where !birds.contains(where: \.flying) { tick(world) }; world.tell { $0.calm = true }; run(world, 0.1); check("a flying neighbour is on the ground at once with less motion", birds.allSatisfy { !$0.lofty }) }
            // 높은 턱에서 걸어 내려올 때는 비가 와도 날개를 펴고 미끄러진다. 스스로 날아오른 것만 센다.
            let souls = minds(world), moods = grown.compactMap { souls[$0.id] }
            for frame in 0..<60 * (calm ? 20 : 110) {
                let before = birds.map(\.at)
                tick(world)
                if frame % 6 == 0 { spin(0.001) }
                if chicks.contains(where: \.flying) { hatchlings += 1 }
                for (index, bird) in birds.enumerated() {
                    walked += bird.flying ? 0 : simd_length(SIMD2(bird.at.x - before[index].x, bird.at.z - before[index].z))
                    if bird.flying {
                        if since[index] == 0, moods[index].act == .fly { flights += 1 }
                        since[index] += 1
                        longest = max(longest, since[index])
                        folded[index] = 0
                    } else {
                        // 내려앉은 데는 트인 땅이다. 이따금 자리를 지나쳐 벤치에 앉기도 하는데, 곧 뛰어내리므로 괜찮다.
                        if since[index] > 0, bird.roosting || paths.grid.solid(bird.at.x, bird.at.z) && bird.at.y < paths.grid.top(bird.at.x, bird.at.z) - 1 { rough += 1 }
                        since[index] = 0
                        folded[index] = aired(bird) ? 0 : folded[index] + 1
                        if folded[index] > 140, spread(bird) { open += 1 }
                    }
                    if bird.lofty, !bird.flying { strays += 1 }
                }
            }
            if look == .rain || calm { check("no neighbour flies in \(title)", flights == 0, "\(flights) flights") } else {
                check("neighbours fly now and then", (3...60).contains(flights), "\(flights) flights")
                check("a neighbour does not fly forever", longest < 60 * 50, "\(longest / 60) seconds")
                check("a neighbour lands on open ground", rough == 0 && strays == 0, "\(rough) and \(strays)")
                check("neighbour birds walk about", walked > 2000, "\(walked)")
            }
            check("neighbours fold their wings on the ground in \(title)", open == 0, "\(open) frames")
            check("baby birds never fly in \(title)", hatchlings == 0, "\(hatchlings) frames")
        }
        print("Checked: neighbour birds")
    }

    // 실제 관리 창에서 나는 새의 키. 스페이스를 두 번 누르면 날고, 떠 있는 동안에는 모서리의 버튼이 보이고, Shift만 눌러도 내려온다. 안내는 해 본 것부터 사라진다.
    @MainActor static func skies() {
        VillageGuide.shared.reset()
        // 앞의 검사가 큰 집 안에서 끝났으면 천장에 막혀 오르지 못한다.
        Home.forget()
        let home = Home { store in
            store.habitat.current = pet("eagle", "독수리")
            store.habitat.collection = [pet("corgi", "강아지")]
            store.habitat.resting = [pet("sparrow", "아기 새", .baby)]
        }
        home.settle()
        let guide = VillageGuide.shared, ground = home.hero.at.y
        func space(_ seconds: Double = 0.05) { for down in [true, false] { NSApp.sendEvent(home.key(49, " ", down: down)); if down { home.run(seconds) } } }
        func shift(_ down: Bool) { NSApp.sendEvent(NSEvent.keyEvent(with: .flagsChanged, location: .zero, modifierFlags: down ? .shift : [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: home.window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 56)!) }
        space(); home.run(1.2)
        check("one press only jumps in the window", !home.world.flying && guide.tried == [.jump] && abs(home.hero.at.y - ground) < 1, "\(guide.tried)")
        space(); home.run(0.12); space(); home.run(0.1)
        check("two presses fly in the window", home.world.flying)
        space(); home.run(0.3)
        check("flying is remembered for the hint", guide.tried == [.jump, .fly], "\(guide.tried)")
        for _ in 0..<4 { space(); home.run(0.2) }
        home.run(1.4)
        let high = home.hero.at.y
        check("pressing space climbs in the window", high > ground + 35, "\(ground) to \(high)")
        home.run(1)
        check("the bird stays in the air in the window", home.world.flying && abs(home.hero.at.y - high) < 1 && !home.host.strolling, "\(high) to \(home.hero.at.y)")
        let flown = home.press(13, "w", 0.8)
        check("W flies forward", flown.z < -20 && home.world.flying && abs(flown.y) < 12, "\(flown)")
        // 창을 닫았다 열면 하늘에서 이어진다.
        let left = home.hero
        autoreleasepool { home.host.close() }; spin(1.2)
        home.host.open(home.store); home.settle()
        check("the window opens again in the air", home.world.flying && simd_distance(home.hero.at, left.at) < 3, "\(left.at) to \(home.hero.at)")
        shift(true); home.run(0.4)
        check("shift alone comes down", home.hero.at.y < left.at.y - 4 && guide.tried.contains(.dive), "\(left.at.y) to \(home.hero.at.y)")
        home.run(6); shift(false); home.run(0.3)
        check("the bird lands in the window", !home.world.flying && home.hero.lofty == nil, "\(home.hero.at)")
        // 아기 새로 바꾸면 스페이스를 연달아 눌러도 뛰기만 한다.
        let chick = home.store.resting[0].id
        home.host.choose(chick); home.run(2)
        for _ in 0..<4 { space(); home.run(0.12) }
        check("a baby bird only jumps in the window", home.hero.id == chick && !home.world.flying, "\(home.hero.at)")
        home.host.close(); home.window.orderOut(nil); home.window.contentView = nil; spin(0.4)
        VillageGuide.shared.reset()
        print("Checked: flying with the keys")
    }

    // 움직임 줄이기: 걷던 이웃이 멈춘 뒤 쉬고, 늦게 온 펫까지 모두 들어온다.
    @MainActor static func calm() {
        let kinds = ["corgi", "snow", "gecko", "harp", "forest", "eagle", "sparrow", "owl", "seagull", "poodle", "persian", "spotted", "frilled", "tortoise"]
        let many = (0..<28).map { pet(kinds[$0 % kinds.count], "펫\($0)") }
        var moving = 0
        for round in 0..<3 {
            let world = open(many)
            fill(world, many.count)
            run(world, 30 + Double(round) * 7)
            moving += actors(world).values.filter { $0.speed > 2 }.count
            world.tell { $0.calm = true }
            run(world, 1.6)
            for _ in 0..<150 where world.busy { run(world, 0.2) }
            check("reduced motion stops every neighbour", !world.busy && actors(world).values.allSatisfy { $0.speed == 0 })
            let frozen = actors(world).values.compactMap { actor in odd(actor).map { "\(actor.folk.species) \($0)" } }
            check("nobody freezes in the middle of a move", frozen.isEmpty, "\(frozen)")
        }
        check("neighbours were moving before", moving > 0)
        var crowd = (0..<58).map { pet(kinds[$0 % kinds.count], "펫\($0)") }
        crowd[57].species = "nobody"; crowd[57].family = "nobody"
        let world = open(crowd, calm: true)
        var frames = 0
        repeat { tick(world); frames += 1; spin(0.002) } while world.busy && frames < 3000
        check("everyone arrives in a calm village", world.residentCount >= 57 && frames < 1000, "\(world.residentCount) after \(frames) frames")
        // 걷다가 아무 때나 멈춰도 눈을 뜨고, 뛰던 몸이 내려와 있다.
        for (species, egg) in [("corgi", false), ("sparrow", false), ("corgi", true)] {
            var star = pet(species, "주인공")
            if egg { star.hatched = false; star.activeSeconds = 100 }
            let world = open([star], calm: true)
            fill(world, 1); run(world, 3)
            guard let actor = actors(world)[star.id], let body = actor.part("body", .stand)?.parent else { check("\(species) is there", false); continue }
            let rest = body.simdPosition.y
            var bad: [String] = []
            for round in 0..<14 {
                world.tell { $0.way = SIMD2(round % 2 == 0 ? 1 : -1, 0) }; run(world, 0.3 + Double(round % 7) * 0.09)
                world.tell { $0.way = .zero }
                for _ in 0..<160 where round == 0 || world.busy { run(world, 0.1) }
                if world.busy { bad.append("busy") } else if abs(body.simdPosition.y - rest) > 0.3 { bad.append("hanging") } else if let odd = odd(actor) { bad.append(odd) }
            }
            check("\(egg ? "an egg" : species) comes to rest in a calm village", bad.isEmpty, "\(bad)")
        }
        // 카메라가 다른 펫으로 옮겨 가는 도중에 켜도 다 쉰다.
        let pair = [pet("corgi", "하나"), pet("snow", "둘")], other = open(pair)
        fill(other, 2); run(other, 2)
        other.tell { $0.current = pair[1].id }; run(other, 0.3)
        other.tell { $0.calm = true }; run(other, 8)
        check("a camera on its way comes to rest", !other.busy)
        print("Checked: reduced motion")
    }

    // 가까이에서 부위마다 그려진 몸이 어떻게 굳었는지. 제자리에 있으면 nil이다.
    @MainActor static func odd(_ actor: VillageActor) -> String? {
        guard let root = actor.part("body", actor.stance)?.parent?.parent, !root.isHidden else { return nil }
        if actor.stance != .sleep, actor.part("eyesClosed", actor.stance)?.isHidden == false { return "with shut eyes" }
        if actor.part("armL", actor.stance)?.isHidden == true { return "with open wings" }
        if abs(actor.node.simdScale.y / actor.scale - 1) > 0.01 { return "squashed" }
        if actor.bow != 0 { return "sniffing the ground" }
        guard actor.gait == .paws, actor.stance == .stand, actor.wet < 0.1 else { return nil }
        let stride = ["legFL", "legFR", "legBL", "legBR"].compactMap { actor.part($0, .stand)?.simdOrientation.act(SIMD3(0, -1, 0)).z }.map(abs).max() ?? 0
        return stride > 0.25 ? "in mid stride" : nil
    }

    // 내 펫, 아이템 같은 화면은 마을 위의 판에 뜬다. 마을은 뒤에서 계속 살지만 키와 마우스를 받지 않고, X나 Esc나 판 바깥으로 닫는다.
    @MainActor static func panels() {
        let home = Home { store in
            store.habitat.current = pet("corgi", "하나")
            store.habitat.collection = ["mackerel", "gecko"].enumerated().map { pet($1, "펫\($0)") }
            store.habitat.consumables = store.consumableDefinitions.map { PetOwnedConsumable(id: "c" + $0.id, item: $0.id, count: 2, receivedAt: Date(), expiresAt: nil, source: "gift") }
        }
        home.settle()
        let store = home.store, size = Home.size
        // 창의 왼쪽 위에서 센 자리를 누른다.
        func click(_ x: CGFloat, _ y: CGFloat) {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] { home.window.sendEvent(home.mouse(type, x, size.height - y)); spin(0.03) }
            home.run(0.4)
        }
        func escape() {
            for down in [true, false] { NSApp.sendEvent(home.key(53, "\u{1b}", down: down)); spin(0.03) }
            home.run(0.4)
        }
        // 이벤트와 공지사항은 서버에 물으므로 여기서는 열지 않는다. 같은 판을 쓴다.
        for (name, page) in [("settings", PetHomePage.settings), ("collection", .collection), ("pets", .pets), ("items", .items), ("feedback", .feedback)] {
            store.homePage = page; home.run(0.6)
            let stood = home.hero.at
            check("the village lives behind \(name)", home.view.open && home.view.isPlaying && home.host.shown)
            check("the village draws less often behind \(name)", home.view.preferredFramesPerSecond <= 30, "\(home.view.preferredFramesPerSecond)")
            // 물 위나 비탈에서는 가만히 있어도 위아래로 출렁이므로 옆으로 움직인 거리만 본다.
            _ = home.press(13, "w", 0.5)
            let shift = home.hero.at - stood, went = simd_length(SIMD2(shift.x, shift.z))
            check("keys do not reach the village behind \(name)", went < 0.5 && !home.host.strolling, "\(went)")
            // 제목 줄의 빈 데.
            click(700, 84)
            check("a press inside keeps \(name) open", store.homePage == page)
            // 글을 쓰고 있으면 Esc는 입력란이 먼저 받는다.
            if page != .feedback {
                escape()
                check("Esc closes \(name)", store.homePage == nil)
                store.homePage = page; home.run(0.5)
            }
            click(24, 400)
            check("a press outside closes \(name)", store.homePage == nil)
            store.homePage = nil; home.run(0.4)
        }
        check("keys work again after a page", simd_length(home.press(13, "w")) > 3)
        // 아이템 화면에서 연 보물상자는 창 전체를 덮는다. Esc는 위에 있는 것부터 닫는다.
        if let chest = store.consumableDefinitions.first(where: \.isChest) {
            store.homePage = .items; home.run(0.5)
            home.host.chest = .init(item: chest, grant: "c" + chest.id, name: "상자"); spin(0.6)
            check("a chest rests the village", !home.view.open)
            escape(); spin(0.4)
            check("Esc closes the chest first", home.host.chest == nil && store.homePage == .items, "\(String(describing: store.homePage)) \(home.host.chest == nil)")
            escape()
            check("the next Esc closes the page", store.homePage == nil)
            home.run(0.3)
            check("the village wakes after the chest", home.view.open)
        } else { check("there is a chest to try", false) }
        home.host.close(); home.window.orderOut(nil); home.window.contentView = nil; spin(0.5)
        print("Checked: pages float over the village")
    }

    // 움직임을 줄이면 마을은 할 일이 없을 때 그리지 않는다. 내 펫 같은 화면에 덮인 동안 펫을 바꿔도, 그 화면을 닫으면 바로 새 펫이 보여야 한다.
    @MainActor static func page() {
        let home = Home { store in
            store.habitat.current = pet("mackerel", "하나")
            store.habitat.collection = [pet("corgi", "둘")]
            store.habitat.preferences.reducedMotion = true
        }
        home.settle()
        // 화면이 꺼져 있으면 마을이 그리려고 할 때만 직접 걸음을 옮긴다.
        func pass(_ seconds: Double, until done: () -> Bool = { false }) {
            let start = CACurrentMediaTime()
            while CACurrentMediaTime() - start < seconds, !done() { if !home.driven, home.view.isPlaying { autoreleasepool { home.world.step(1 / 60) } }; spin(1.0 / 60) }
        }
        pass(12) { !home.view.isPlaying }
        check("a calm village rests", !home.view.isPlaying)
        let next = home.store.habitat.collection[0].id
        home.store.homePage = .items; pass(0.6)
        home.store.bringOut(id: next, source: "check"); pass(2.5)
        home.store.homePage = nil; pass(3) { home.world.lastPlace?.id == next }
        check("a pet chosen on another page shows up at once in a calm village", home.world.lastPlace?.id == next)
        home.host.close(); home.window.orderOut(nil); home.window.contentView = nil; spin(0.5)
        print("Checked: changes behind a page")
    }

    // 치장한 채로 색이 바뀌거나 자라도 따라간다.
    @MainActor static func outfits() {
        guard let hat = PetOutfits.all.first(where: { $0.part == "head" }) else { check("there is a hat", false); return }
        var star = pet("corgi", "강아지")
        let world = open([star, pet("snow", "고양이")])
        fill(world, 2)
        func dress() {
            guard let base = PetSceneController.model(star.modelID), let made = PetOutfits.node(hat, base: base, size: PetOutfitSize.allCases[0]) else { check("the hat is made", false); return }
            world.post(.wear([.init(stance: .stand, part: hat.part, node: made.node)], model: star.modelID))
        }
        func update() { world.tell { $0.folks = [VillageFolk(star)] }; for _ in 0..<90 { spin(0.003); tick(world) } }
        dress(); run(world, 0.5)
        check("the hat is on", worn(world))
        for color in PetContent.allFamilies.flatMap(\.species).first(where: { $0.id == "corgi" })?.colors ?? [] {
            star.color = color.id; star.isRare.toggle(); update()
            check("the hat follows a new coat", worn(world), color.id)
        }
        for stage in [PetStage.little, .grown] {
            star.activeSeconds = stage.start + 10
            world.tell { $0.folks = [VillageFolk(star)] }
            dress(); update()
            check("the hat follows a new stage", worn(world), star.modelID)
        }
        print("Checked: outfits")
    }

    // 갈아입는 연출(사용자 요청, 2026-12-30). 폴짝 뛰어 한 바퀴 도는 사이 구름이 몸을 덮고, 그 속에서 새 옷으로 바뀌고, 흩어지면 이쪽을 보고 있다. 벗을 때는 돌지 않는다.
    @MainActor static func dressing() {
        let hats = PetOutfits.all.filter { $0.slot == "head" }
        guard hats.count > 1 else { check("there are two hats", false); return }
        @MainActor func wears(_ star: PetRecord, _ hat: PetOutfit) -> [VillageWorld.Wear] {
            guard let base = PetSceneController.model(star.modelID), let made = PetOutfits.node(hat, base: base, size: hat.size) else { check("\(hat.id) fits \(star.modelID)", false); return [.init(stance: .stand, part: hat.part, node: SCNNode())] }
            return [.init(stance: .stand, part: hat.part, node: made.node)]
        }
        // 한 번 갈아입는 동안 옷이 붙고 떨어진 때, 몸이 돈 각도, 뜬 높이.
        @MainActor func watch(_ world: VillageWorld, _ star: PetRecord, _ seconds: Double = 2) -> (on: Double?, off: Double?, turned: Float, rose: Float, puffs: Int, end: Float) {
            var on: Double?, off: Double?, turned: Float = 0, rose: Float = 0, puffs = 0, before: Float?, was = worn(world)
            let ground = actors(world)[star.id]?.at.y ?? 0
            for frame in 1...Int(seconds * 60) {
                tick(world)
                guard let actor = actors(world)[star.id] else { continue }
                let ahead = actor.node.simdOrientation.act(SIMD3(0, 0, 1)), aside = VillageActor.wrap(atan2(ahead.x, ahead.z) - actor.yaw), now = worn(world)
                if let before { turned += VillageActor.wrap(aside - before) }
                before = aside
                rose = max(rose, actor.at.y - ground)
                if now, !was, on == nil { on = Double(frame) / 60 }
                if !now, was, off == nil { off = Double(frame) / 60 }
                was = now
                if let sparks: VillageSparks = hidden("sparks", of: world) { puffs = max(puffs, sparks.node.childNodes.count { !$0.isHidden }) }
            }
            return (on, off, turned, rose, puffs, before ?? 9)
        }
        for species in ["corgi", "snow", "harp", "owl", "gecko", "tortoise"] { autoreleasepool {
            let star = pet(species, "모델"), other = pet("cheese", "다음"), world = open([star, other], turn: 0.4)
            fill(world, 2); run(world, 0.8)
            guard let actor = actors(world)[star.id] else { check("\(species) is there to dress up", false); return }
            let facing = { abs(VillageActor.wrap((world.lastPlace?.turn ?? 0) - actor.yaw)) }
            // 처음 열었을 때처럼 연출 없이 입힌다.
            world.post(.wear(wears(star, hats[0]), model: star.modelID)); var seen = watch(world, star, 0.5)
            check("\(species) is dressed at once without a change", (seen.on ?? 9) < 0.03 && abs(seen.turned) < 0.01 && seen.rose < 0.5, "\(seen)")
            let first = wears(star, hats[1])
            world.post(.wear(first, model: star.modelID, change: .on)); seen = watch(world, star, 0.1)
            check("\(species) keeps the old hat until the cloud is up", seen.on == nil && seen.off == nil && first[0].node.parent == nil, "\(seen)")
            seen = watch(world, star)
            check("the new hat of \(species) is on after the cloud", worn(world) && first[0].node.parent != nil && seen.off == nil, "\(seen)")
            check("\(species) looks at me in the new hat", facing() < 0.4 && !actor.away, "\(facing())")
            // 벗을 때.
            world.post(.wear([], model: star.modelID, change: .off)); seen = watch(world, star)
            check("\(species) takes the hat off without turning", (0.1...0.25).contains(seen.off ?? 9) && !worn(world) && abs(seen.turned) < 0.05, "\(seen)")
            // 아무것도 없다가 입을 때는 한 바퀴를 다 돌고 제자리로 온다.
            world.post(.wear(wears(star, hats[0]), model: star.modelID, change: .on)); seen = watch(world, star)
            check("\(species) turns once while it changes", (0.1...0.25).contains(seen.on ?? 9) && abs(abs(seen.turned) - 2 * .pi) < 0.1 && abs(seen.end) < 0.02, "\(seen)")
            check("\(species) hops in its cloud", seen.rose > 1 && seen.puffs >= 20, "\(seen)")
            // 연출이 끝나기 전에 또 갈아입으면 나중 것만 남는다.
            let quick = wears(star, hats[1]), last = wears(star, hats[0])
            world.post(.wear(quick, model: star.modelID, change: .on)); run(world, 0.1)
            world.post(.wear(last, model: star.modelID, change: .on)); run(world, 1.5)
            check("only the last hat stays on \(species)", quick[0].node.parent == nil && last[0].node.parent != nil)
            // 걸으면 바로 걷고, 옷은 마저 입는다.
            world.post(.wear(wears(star, hats[1]), model: star.modelID, change: .on)); run(world, 0.05)
            let from = actor.at
            world.tell { $0.way = SIMD2(0, -1) }; run(world, 1.2); world.tell { $0.way = .zero }
            check("\(species) walks away while it changes", simd_distance(actor.at, from) > (species == "tortoise" ? 3 : 8) && worn(world), "\(simd_distance(actor.at, from))")
            // 갈아입다가 다른 펫으로 바꾸면 옷이 엉뚱한 데 남지 않는다.
            let left = wears(star, hats[0])
            world.post(.wear(left, model: star.modelID, change: .on)); run(world, 0.1)
            world.tell { $0.current = other.id }; run(world, 1)
            check("no hat is left behind when the pet is changed", left[0].node.parent == nil && !worn(world))
            // 움직임을 줄였으면 바로 바뀐다.
            world.tell { $0.current = star.id; $0.calm = true }; run(world, 0.5)
            world.post(.wear(wears(star, hats[1]), model: star.modelID, change: .on)); seen = watch(world, star, 1)
            check("\(species) changes at once with less motion", (seen.on ?? 9) < 0.03 && abs(seen.turned) < 0.01 && seen.rose < 0.5 && seen.puffs == 0, "\(seen)")
        } }
        // 갈아입다가 자라면 새 몸에 맞는 옷만 남는다.
        autoreleasepool {
            var star = pet("corgi", "꼬마", .little)
            let world = open([star])
            fill(world, 1); run(world, 0.5)
            let small = wears(star, hats[0])
            world.post(.wear(small, model: star.modelID, change: .on)); run(world, 0.1)
            star.activeSeconds = PetStage.grown.start + 10
            let big = wears(star, hats[0])
            world.tell { $0.folks = [VillageFolk(star)] }; world.post(.wear(big, model: star.modelID))
            for _ in 0..<120 { spin(0.003); tick(world) }
            check("only the hat of the grown body is on", small[0].node.parent == nil && big[0].node.parent != nil)
        }
        // 나는 새는 떠 있는 채로 갈아입는다.
        for species in ["sparrow", "eagle", "seagull", "owl"] { autoreleasepool {
            let star = pet(species, "새"), world = open([star], at: SIMD3(40, 90, 80), lofty: true)
            fill(world, 1); run(world, 0.8)
            guard let actor = actors(world)[star.id] else { check("\(species) is there to dress up in the air", false); return }
            let from = actor.at
            world.post(.wear(wears(star, hats[0]), model: star.modelID, change: .on)); let seen = watch(world, star)
            check("\(species) changes in the air", world.flying && worn(world) && simd_distance(actor.at, from) < 4 && abs(abs(seen.turned) - 2 * .pi) < 0.1, "\(seen) \(from) to \(actor.at)")
        } }
        // 관리 창에서는 입고 벗을 때만 연출이 나온다. 펫을 바꾸면 나오지 않는다.
        let home = Home { store in
            store.habitat.current = pet("corgi", "강아지")
            store.habitat.collection = [pet("snow", "고양이")]
            store.habitat.outfits = hats.prefix(2).map { PetOwnedOutfit(id: "o" + $0.id, item: $0.id, receivedAt: Date(), expiresAt: nil, source: "gift") }
        }
        home.settle()
        let store = home.store
        func changing(_ edit: () -> Void) -> Bool { edit(); spin(0.3); home.run(0.06); return Mirror(reflecting: home.world!).children.contains { $0.label == "changing" && Mirror(reflecting: $0.value).children.count > 0 } }
        let on = changing { store.toggleWear(record: "o" + hats[0].id) }
        home.run(1.5)
        check("wearing in the app plays the change", on && worn(home.world))
        let swapped = changing { store.toggleWear(record: "o" + hats[1].id) }
        home.run(1.5)
        check("another hat plays the change", swapped && worn(home.world))
        let off = changing { store.toggleWear(record: "o" + hats[1].id) }
        home.run(1.5)
        check("taking it off plays the change", off && !worn(home.world))
        store.toggleWear(record: "o" + hats[0].id); spin(0.3); home.run(1.5)
        let moved = changing { home.host.choose(store.habitat.collection[0].id) }
        check("another pet does not play the change", !moved)
        for still in [true, false] { fitting(still) }
        print("Checked: dressing up")
    }

    // 아이템 화면의 펫(still)과 바탕화면 펫도 같은 연출로 갈아입는다. 구름이 덮은 다음에 옷이 바뀌고, 구름과 돌던 몸은 남지 않는다.
    @MainActor static func fitting(_ still: Bool) {
        let place = still ? "on the items page" : "on the desktop", controller = PetSceneController(), corgi = pet("corgi", "강아지"), renderer = SCNRenderer(device: nil, options: nil)
        controller.displayOnly = still
        controller.still = still
        renderer.scene = controller.scene
        renderer.pointOfView = controller.camera
        @MainActor func show(_ items: [PetOutfit], on who: String = "a", reduced: Bool = false) {
            controller.dress(items.map { PetWornOutfit(item: $0.id, size: $0.size) }, on: who, reduced: reduced)
            controller.update(modelID: corgi.modelID, color: corgi.sceneColor, mood: .idle, reduced: reduced)
            if still { controller.fit(aspect: 1, fill: 0.6) }
        }
        // 그리는 장마다 look을 부른다.
        @MainActor func wait(_ seconds: Double, _ look: @MainActor () -> Void = {}) {
            let start = CACurrentMediaTime()
            repeat { spin(0.008); _ = renderer.snapshot(atTime: CACurrentMediaTime(), with: CGSize(width: 32, height: 26), antialiasingMode: .none); look() } while CACurrentMediaTime() - start < seconds
        }
        func worn() -> Int { controller.scene.rootNode.childNodes { node, _ in node.name == "outfit" }.count }
        func nodes() -> Int { var count = 0; controller.scene.rootNode.enumerateHierarchy { _, _ in count += 1 }; return count }
        // 몸이 도는 노드(whirl)의 각도.
        func turned() -> Float { (hidden("whirl", of: controller, as: SCNNode.self)?.presentation.simdOrientation).map { 1 - abs($0.real) } ?? 9 }
        guard let hat = PetOutfits.all.first(where: { $0.slot == "head" }) else { return }
        show([]); wait(0.4)
        let bare = nodes()
        show([hat]); wait(0.05)
        check("the old look stays until the cloud is up \(place)", worn() == 0 && nodes() > bare + 15, "\(worn()) worn, \(nodes() - bare) new nodes")
        var most: Float = 0
        // 반 바퀴를 돌았을 때 1이다. 다른 검사와 같이 돌려 장이 드물어도 그 곁의 한 장은 본다.
        wait(0.45) { most = max(most, turned()) }
        check("the hat is on behind the cloud \(place)", worn() == 1 && most > 0.6, "\(worn()) worn, turned \(most)")
        wait(1.6)
        check("nothing is left of the change \(place)", turned() < 0.0001 && nodes() < bare + 30 && worn() == 1, "\(turned()) turned, \(nodes() - bare) new nodes")
        show([]); wait(0.05)
        check("the hat stays on until the cloud is up \(place)", worn() == 1)
        wait(0.3)
        check("the hat is off behind the cloud \(place)", worn() == 0 && turned() < 0.0001)
        wait(0.6)
        // 도중에 되돌리면 나중 것만 남는다.
        show([hat]); wait(0.05); show([]); wait(0.6)
        check("only the last choice stays \(place)", worn() == 0)
        show([hat], on: "b"); wait(0.03)
        check("another pet is dressed at once \(place)", worn() == 1)
        show([], on: "b", reduced: true); wait(0.03)
        check("less motion changes at once \(place)", worn() == 0)
    }

    // 펫만 비추는 빛(VillageStudio)은 펫의 몸, 치장, 음식에 빠짐없이 닿고 땅과 집에는 닿지 않는다.
    @MainActor static func light() {
        check("outfits and food carry the mask of the pet light", VillageStudio.mask == PetEffects.foodMask)
        let world = open(["corgi", "snow", "sparrow", "harp"].map { pet($0, $0) })
        fill(world, 4)
        // 가까이서는 부위마다, 멀리서는 한 덩어리로 그린다. 둘 다 본다.
        for lively in [20, 0] {
            world.tell { $0.lively = lively }
            run(world, 1)
            var lit = 0, dull: [String] = [], spilled = 0
            world.scene.rootNode.enumerateHierarchy { node, _ in
                guard let material = node.geometry?.firstMaterial else { return }
                let reached = node.categoryBitMask & VillageStudio.mask != 0
                if material === world.caster.material { if reached { lit += 1 } else { dull.append(node.name ?? "whole") } } else if reached { spilled += 1 }
            }
            check("the pet light reaches every body part", lit > 20 && dull.isEmpty, "\(lit) lit, dull: \(dull)")
            check("the pet light stays off the scenery", spilled == 0, "\(spilled) nodes")
        }
        let lamps = world.scene.rootNode.childNodes { node, _ in node.light?.categoryBitMask == VillageStudio.mask }
        check("the pet light is in the village", lamps.count == 3 && lamps.allSatisfy { $0.light?.type == .directional && ($0.light?.intensity ?? 0) > 20 })
        // 빛을 더하거나 빼거나 숨기면 SceneKit이 셰이더를 모두 다시 만드느라 한동안 멈춘다. 날씨와 시각이 바뀌고 먹고 사진을 찍어도 처음 켠 빛 그대로여야 한다.
        func beams() -> [String] { world.scene.rootNode.childNodes { node, _ in node.light != nil }.map { "\(ObjectIdentifier($0)) \($0.isHidden) \($0.light!.type.rawValue) \($0.light!.castsShadow)" } }
        let first = beams(), food = FoodModel.all.first
        for (look, hour, order) in [(.rain, 12, nil), (.snow, 22, food.map { .eat($0.node()) }), (.clear, 19, .photo), (.hot, 5, .scatter)] as [(VillageLook, Float, VillageWorld.Order?)] {
            world.tell { ($0.look, $0.hour) = (look, hour) }
            if let order { world.post(order) }
            run(world, 1)
            check("no light comes or goes", first.count == 8 && beams() == first, "\(look) at \(hour): \(beams().count) of \(first.count)")
        }
        print("Checked: light on the pets")
    }
}
