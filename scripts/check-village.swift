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

@MainActor private func pet(_ species: String, _ name: String) -> PetRecord {
    var pet = PetRecord(species: species)
    pet.family = PetContent.family(of: species)?.id
    pet.color = PetContent.allFamilies.flatMap(\.species).first { $0.id == species }?.colors?.first?.id ?? PetPalette.defaultID
    pet.hatched = true
    pet.activeSeconds = PetStage.grown.start + 5000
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
    var hero: VillageWorld.Place { world.lastPlace! }

    func wait(_ seconds: Double = 40, _ done: () -> Bool) {
        let start = CACurrentMediaTime()
        while !done(), CACurrentMediaTime() - start < seconds { run(0.05); spin(0.01) }
    }
    func run(_ seconds: Double) {
        guard !driven, let world else { spin(seconds); return }
        for _ in 0..<max(1, Int(seconds * 60)) { autoreleasepool { world.step(1 / 60) }; spin(0.001) }
    }
    // 마을이 다 지어지고 모두 들어올 때까지 기다린다.
    func settle() {
        driven = true
        wait { self.world != nil && self.view?.open == true }
        guard world != nil, view != nil else { print("Failed: the village did not open"); exit(1) }
        _ = world.rate(); spin(0.6)
        driven = world.rate().frames > 2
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

@main
struct VillageChecks {
    @MainActor static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        precondition(!PetSceneController.modelIDs.isEmpty, "검증 번들에 모델 JSON이 필요합니다")
        // 마을 하나가 수백 MB라 검사마다 치운다.
        for check in [controls, changes, eggs, camera, slopes, sight, walls, tags, house, steps, traps, neighbours, veils, sizes, birds, calm, page, outfits, light] { autoreleasepool { check() } }
        VillageGuide.shared.reset()
        UserDefaults.standard.removeObject(forKey: zoomKey)
        Home.suites.forEach(UserDefaults.standard.removePersistentDomain(forName:))
        print(failures == 0 ? "Passed: village" : "Failed: \(failures)")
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
        let guide = VillageGuide.shared
        check("W walks away from the camera", home.press(13, "w").z < -5)
        check("walking is remembered for the hint", guide.tried == [.walk])
        check("S walks back", home.press(1, "s").z > 5)
        check("A walks left", home.press(0, "a", 0.5).x < -2)
        check("D walks right", home.press(2, "d", 0.6).x > 2)
        for (code, name) in [(126, "up"), (125, "down"), (123, "left"), (124, "right")] as [(UInt16, String)] { check("arrow \(name)", simd_length(home.press(code, "", 0.6)) > 2) }
        check("the same key works while typing Korean", simd_length(home.press(13, "ㅈ")) > 3)
        // 걷기 시작하면 네 모서리가 바로 비고, 가만히 서면 돌아온다. 톡톡 두드려 걷는 동안에는 깜빡이지 않고, 둘러보기만 할 때는 그대로 있다.
        let strolls = !NSWorkspace.shared.isVoiceOverEnabled && !NSWorkspace.shared.isSwitchControlEnabled
        home.run(1); spin(0.5)
        func covers() -> Int { var count = 0; home.world.tell { count = $0.covers.count }; return count }
        let shown = covers()
        check("the corners show while the pet stands", !home.host.strolling && shown > 3, "\(shown)")
        NSApp.sendEvent(home.key(13, "w", down: true)); spin(0.05)
        check("the corners hide as the pet starts to walk", home.host.strolling == strolls && (covers() == 0) == strolls, "\(covers())")
        home.run(1); spin(0.3)
        check("the hidden buttons cannot be pressed", (home.hosting.hitTest(NSPoint(x: 100, y: 120)) === home.view) == strolls)
        check("the corners stay hidden while the pet walks", home.host.strolling == strolls)
        NSApp.sendEvent(home.key(13, "w", down: false))
        // 온 만큼 돌아가며 두드린다.
        for _ in 0..<4 {
            spin(0.25)
            check("the corners do not flicker between taps", home.host.strolling == strolls)
            NSApp.sendEvent(home.key(1, "s", down: true)); home.run(0.3)
            NSApp.sendEvent(home.key(1, "s", down: false))
        }
        spin(0.2)
        check("the corners wait a moment", home.host.strolling == strolls)
        spin(0.9); home.run(0.2)
        check("the corners come back once the pet stands", !home.host.strolling && covers() == shown && home.hosting.hitTest(NSPoint(x: 100, y: 120)) !== home.view, "\(covers())")
        // 마주 보는 두 키는 서로 지운다.
        var was = home.hero.at
        for code in [13, 1] as [UInt16] { NSApp.sendEvent(home.key(code, "", down: true)) }
        home.run(0.6)
        check("opposite keys cancel", simd_distance(home.hero.at, was) < 0.6, "\(was) to \(home.hero.at)")
        for code in [13, 1] as [UInt16] { NSApp.sendEvent(home.key(code, "", down: false)) }
        home.run(0.3)
        // 마을의 것이 아닌 키.
        for flags in [.command, .control, .option] as [NSEvent.ModifierFlags] { check("shortcuts are left alone", !home.view.key(home.key(13, "w", down: true, flags: flags))) }
        for code in [15, 53, 49, 48] as [UInt16] { check("other keys are left alone", !home.view.key(home.key(code, "", down: true))) }
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 100, height: 20))
        home.hosting.addSubview(field); home.window.makeFirstResponder(field)
        check("typing is left alone", home.window.firstResponder is NSText && !home.view.key(home.key(13, "w", down: true)))
        home.window.makeFirstResponder(nil); field.removeFromSuperview()
        // 키를 뗀 것을 알 수 없는 때에는 놓은 것으로 친다.
        NSApp.sendEvent(home.key(13, "w", down: true)); home.run(0.3)
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: home.window); home.run(0.6)
        was = home.hero.at; home.run(0.4)
        check("losing the key window stops walking", simd_distance(home.hero.at, was) < 0.3)

        // 시선은 손으로만 돈다. Q와 E로 돌리고, 끌어서도 둘러본다. 제목 막대 자리는 창의 것이다.
        var looked = home.hero
        check("walking does not turn the view", looked.turn == 0, "\(looked.turn)")
        _ = home.press(12, "q", 0.5)
        check("Q looks left without walking", home.hero.turn > looked.turn + 0.5 && simd_distance(home.hero.at, looked.at) < 0.3 && guide.tried == [.walk, .look], "\(looked.turn) to \(home.hero.turn)")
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
            home.run(0.8); spin(0.8)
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
        check("every hint is done", guide.tried.count == 3)
        check("the new hero walks", simd_length(home.press(13, "w")) > 3)

        // 덮이거나 보이지 않으면 쉰다.
        home.store.homePage = .settings; spin(0.6)
        check("a page rests the village", !home.view.isPlaying && !home.view.open)
        home.store.homePage = nil; spin(0.6)
        check("closing the page wakes it", home.view.isPlaying)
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
        // 먹이. 다른 화면에서 먹은 것은 다시 차리지 않는다.
        change { store.feed(store.foods(.snack).first!.id) }
        home.run(0.4)
        check("a snack is served", home.served)
        check("the pet light reaches the food", lit(home.dish))
        home.run(5)
        check("the snack is eaten up", !home.served)
        if let id = store.meal?.id { store.finishMeal(id) }
        let rest = CACurrentMediaTime()
        while !store.canFeed, CACurrentMediaTime() - rest < 8 { spin(0.05) }
        change { store.homePage = .items }
        change { store.feed(store.foods(.drink).first!.id) }
        let fed = store.meal != nil
        change { store.homePage = nil }
        home.run(0.5)
        check("a drink taken on another page is not served again", fed && !home.served)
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
            // 앞의 검사가 멈춘 자리와 방향에서 이어지므로 알을 바라보고, 무엇에 가려 있으면 다가간다.
            for _ in 0..<24 where fresh(home.world)?.rect.isNull != false { home.host.lookAtEgg(); home.run(2.5); if fresh(home.world)?.rect.isNull != false { _ = home.press(13, "w", 0.8) } }
            home.run(0.5)
            guard let there = fresh(home.world) else { check("the new egg is on the fountain (\(mode))", false); return }
            check("the new egg waits on the fountain (\(mode))", there.id == egg && window.contains(there.label) && window.contains(there.rect) && there.label.maxY <= there.rect.minY + 6, "\(there)")
            check("the sign keeps off the texts (\(mode))", !home.host.covers.values.contains { $0.intersects(there.label) })
            check("the egg is picked at its sign (\(mode))", home.world.pick(at: CGPoint(x: there.label.midX, y: there.label.midY))?.fresh == true)
            // 알 앞에 다른 펫이 서 있으면 그 펫이 먼저다.
            let hit = home.world.pick(at: CGPoint(x: there.rect.midX, y: there.rect.midY))
            check("the egg is picked at its body (\(mode))", hit?.fresh == true || (hit?.far ?? 999) < there.far, "\(String(describing: hit)) at \(there)")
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
            check("looking turns to the egg without walking (\(mode))", home.world.egg.side == 0 && fresh(home.world) != nil && simd_distance(home.hero.at, was.at) < 5, "\(home.world.egg), moved \(simd_distance(home.hero.at, was.at))")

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
            under += world.picks.filter { !$0.fresh && !$0.main && !$0.label.isNull && $0.label.insetBy(dx: $0.label.width * 0.2, dy: $0.label.height * 0.3).intersects(label) }.count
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

    // MARK: 마을만 따로

    @MainActor static func open(_ pets: [PetRecord], at: SIMD3<Float> = VillagePlan.spawn, turn: Float = 0, zoom: Float = 1, calm: Bool = false) -> VillageWorld {
        let world = VillageWorld(look: .clear, hour: 11, place: .init(id: pets[0].id, at: at, yaw: turn + .pi, turn: turn, tilt: 0.36, zoom: zoom), font: PetFont.drawn(14))
        world.tell { $0.folks = pets.map { VillageFolk($0) }; $0.current = pets[0].id; $0.calm = calm; $0.size = SIMD2(Float(Home.size.width), Float(Home.size.height)) }
        return world
    }
    @MainActor static func fill(_ world: VillageWorld, _ count: Int) { for _ in 0..<6000 where !world.ready || world.residentCount < count { spin(0.004); world.step(0) } }
    @MainActor static func run(_ world: VillageWorld, _ seconds: Double) {
        for frame in 0..<Int(seconds * 60) { autoreleasepool { world.step(1 / 60) }; if frame % 30 == 0 { spin(0.001) } }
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
    @MainActor static func seat(_ world: VillageWorld, _ actor: VillageActor) -> (head: Float, middle: Float, feet: Float) {
        let eye = world.camera.simdPosition, back = world.camera.simdOrientation.inverse, half = tan(Float(world.camera.camera?.fieldOfView ?? 0) * .pi / 360)
        func down(_ spot: SIMD3<Float>) -> Float { let local = back.act(spot - eye); return 0.5 - 0.5 * local.y / max(1, -local.z) / half }
        let way = simd_normalize(SIMD3(eye.x - actor.at.x, 0, eye.z - actor.at.z))
        return (down(actor.at + SIMD3(0, actor.height, 0)), down(actor.at + SIMD3(0, actor.height * 0.52, 0)), down(actor.at + way * actor.reach))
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
                    autoreleasepool { world.step(1 / 60) }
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
                    autoreleasepool { world.step(1 / 60) }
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
                autoreleasepool { world.step(1 / 60) }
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
                autoreleasepool { world.step(1 / 60) }
                let now = world.camera.simdPosition, pace = (now - eye) * 60
                if frame > 1, simd_length(pace - speed) > jolt { (jolt, spot) = (simd_length(pace - speed), now) }
                (eye, speed) = (now, pace)
            }
        }
        check("the camera does not jump over a cliff while it is dragged", jolt < 180, "\(jolt) at \(spot)")
        print("Checked: the pet stays low on the screen on the hills")
    }

    // 카메라가 막혀 펫이 안 보이는지. 비쳐 보이는 것(구멍을 낸 나무, 비켜난 집)은 막은 것이 아니다.
    @MainActor static func lost(_ world: VillageWorld, _ actor: VillageActor, _ grid: VillageGrid) -> Bool {
        guard let clearing: VillageClearing = hidden("clearing", of: world) else { return true }
        let eye = world.camera.simdPosition, turn = world.lastPlace?.turn ?? 0, side = SIMD3(cos(turn), 0, -sin(turn)) * actor.reach * 0.6, tall = SIMD3<Float>(0, actor.height, 0)
        return [actor.at + tall * 0.86, actor.at + tall * 0.6, actor.at + tall * 0.75 + side, actor.at + tall * 0.75 - side].allSatisfy { spot in
            let gap = eye - spot, far = simd_length(gap)
            return stride(from: clearing.near * 0.34, to: far - clearing.near * 0.67, by: 3).contains { t in
                let p = spot + gap / far * t
                if grid.floor(p.x, p.z) > p.y { return true }
                guard grid.hides(p), clearing.hole < 2 else { return false }
                // 큰 집은 비켜난 벽과 살림만 비쳐 보인다. 벽에 붙은 것(문짝, 등)은 그 벽과 같이 세고, 지붕은 비켜나지 않으므로 늘 막은 것이다.
                if VillageHome.covers(p) {
                    if grid.hides(p, shell: false) { return true }
                    let q = p - VillageHome.center, over = simd_abs(SIMD2(q.x, q.z)) - VillageHome.outer
                    let near: VillageHome.Piece = q.y > VillageHome.tall ? .top : over.x > over.y ? (q.x > 0 ? .east : .west) : q.z > 0 ? .south : .north
                    // 길 찾기 지도는 칸이 커서 문틀 옆까지 막힌 것으로 센다. 열린 문은 막은 것이 아니다.
                    if q.z > VillageHome.room.y - 6, abs(q.x) < VillageHome.door.x - 1, q.y < VillageHome.door.y { return false }
                    if q.z > -VillageHome.room.y, q.z < -VillageHome.room.y + 22, abs(q.x) < VillageHome.room.x - 1, q.y < 38 { return clearing.stand < 0.6 }
                    let piece = VillageHome.piece(at: p) ?? near
                    return piece == .top || clearing.walls[piece.rawValue - 1] < 0.6
                }
                return clearing.gone < 0.6 || simd_reduce_max(simd_abs(p - clearing.middle) - clearing.half) > 0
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
                autoreleasepool { world.step(1 / 60) }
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

    // 풍차를 등지고 서면 카메라가 다가서고 풍차가 통째로 비켜난다. 걸어 나오면 다시 서고 카메라가 물러난다. 큰 집은 막는 벽만 비켜나고 지붕은 늘 그대로다. 나무 뒤에서는 그 둘레만 비쳐 보이고, 가린 것이 없으면 아무것도 비우지 않는다.
    @MainActor static func walls() {
        func clearing(_ world: VillageWorld) -> VillageClearing { hidden("clearing", of: world) ?? VillageClearing() }
        func reach(_ world: VillageWorld) -> Float { world.lastPlace.map { simd_distance(world.camera.simdPosition, $0.at) } ?? 0 }
        func whole(_ clearing: VillageClearing) -> Bool { clearing.gone == 0 && clearing.walls == .zero && clearing.stand == 0 }
        let mill = VillageTerrain.mill * 8, home = VillageHome.center, star = pet("corgi", "주인공")
        for calm in [false, true] {
            let mode = calm ? "with less motion" : "with motion"
            let yard = open([star], at: SIMD3(mill.x, 0, mill.y + 33), turn: .pi, calm: calm)
            fill(yard, 1); run(yard, 1.5)
            check("the windmill behind the pet steps aside \(mode)", clearing(yard).gone == 1 && clearing(yard).hole < 0 && clearing(yard).walls == .zero, "\(clearing(yard))")
            check("the camera comes closer in front of the windmill \(mode)", reach(yard) < 44, "\(reach(yard))")
            yard.tell { $0.way = SIMD2(0, 1) }; run(yard, 2.4)
            yard.tell { $0.way = .zero }; run(yard, 4)
            check("the windmill stands again \(mode)", whole(clearing(yard)), "\(clearing(yard)) at \(String(describing: yard.lastPlace?.at))")

            // 밖에서 큰 집의 벽을 등지고 서면 그 벽만 비켜난다. 북쪽 벽에 붙은 진열대는 그 벽과 함께다.
            for (index, (name, spot, turn)) in [("north", SIMD2(-40, -56), 0), ("south", SIMD2(-44, 58), Float.pi), ("west", SIMD2(-81, 4), Float.pi / 2), ("east", SIMD2(81, 4), -Float.pi / 2)].enumerated() as EnumeratedSequence<[(String, SIMD2<Float>, Float)]> {
                let world = open([star], at: home + SIMD3(spot.x, 0, spot.y), turn: turn, calm: calm)
                fill(world, 1); run(world, 1.5)
                var only = SIMD4<Float>.zero
                only[index] = 1
                check("only the \(name) wall behind the pet steps aside \(mode)", clearing(world).walls == only && clearing(world).stand == (index == 0 ? 1 : 0) && clearing(world).gone == 0, "\(clearing(world))")
                world.tell { $0.way = SIMD2(0, 1) }; run(world, 1.6)
                world.tell { $0.way = .zero }; run(world, 4)
                check("the \(name) wall stands again \(mode)", whole(clearing(world)), "\(clearing(world)) at \(String(describing: world.lastPlace?.at))")
            }
            // 방 한가운데에서는 카메라도 방 안에 있고, 벽은 하나도 비켜나지 않는다. 남쪽을 볼 때 카메라가 들어선 진열대만 비켜난다.
            for (name, turn) in [("north", 0), ("south", Float.pi), ("east", -Float.pi / 2), ("west", Float.pi / 2)] as [(String, Float)] {
                let world = open([star], at: home + SIMD3(0, 0, 6), turn: turn, calm: calm)
                fill(world, 1); run(world, 1.5)
                check("the walls stay while the pet looks \(name) in the house \(mode)", clearing(world).walls == .zero && clearing(world).stand == (turn == .pi ? 1 : 0) && clearing(world).hole < 0, "\(clearing(world))")
                check("the camera is in the room looking \(name) \(mode)", VillageHome.inside(world.camera.simdPosition) && reach(world) > 34, "\(world.camera.simdPosition), \(reach(world))")
            }
            // 벽에 바짝 붙어 서면 그 벽만 비켜난다. 문을 등지고 서면 열린 문으로 보인다.
            for (index, spot, turn) in [(1, SIMD2(-44, 30), 0), (2, SIMD2(-55, 4), -Float.pi / 2), (3, SIMD2(55, 4), Float.pi / 2), (4, SIMD2(0, 32), 0)] as [(Int, SIMD2<Float>, Float)] {
                let world = open([star], at: home + SIMD3(spot.x, 0, spot.y), turn: turn, calm: calm)
                fill(world, 1); run(world, 1.5)
                var only = SIMD4<Float>.zero
                if index < 4 { only[index] = 1 }
                check(index < 4 ? "only the wall right behind the pet steps aside inside the house \(mode)" : "the pet is seen through the open door \(mode)", clearing(world).walls == only && clearing(world).stand == 0 && clearing(world).hole < 0, "wall \(index), \(clearing(world))")
                check("the camera does not press on the pet by the wall \(mode)", reach(world) > 32, "wall \(index), \(reach(world))")
            }
            let out = open([star], at: home, turn: .pi, calm: calm)
            fill(out, 1); out.tell { $0.way = SIMD2(0, 1) }; run(out, 4)
            out.tell { $0.way = .zero }; run(out, 2)
            check("the whole house stands once the pet is out \(mode)", out.lastPlace.map { $0.at.z > home.z + 90 } == true && whole(clearing(out)), "\(clearing(out)) at \(String(describing: out.lastPlace?.at))")
        }
        let behind = open([star], at: SIMD3(VillagePlan.tree.x * 8 + 28, 16, VillagePlan.tree.y * 8), turn: -.pi / 2)
        fill(behind, 1); run(behind, 1.5)
        check("the pet shows through the village tree", clearing(behind).hole > 5 && whole(clearing(behind)), "\(clearing(behind))")
        for (x, z) in [(6, 62), (0, 30), (20, 180)] as [(Float, Float)] {
            let open = open([star], at: SIMD3(x, 16, z))
            fill(open, 1); run(open, 1.5)
            check("nothing is cut away in the open", clearing(open).hole == -6 && whole(clearing(open)), "\(clearing(open)) at \(x), \(z)")
            check("the camera stands back in the open", reach(open) > 50, "\(reach(open)) at \(x), \(z)")
        }
        print("Checked: only what stands in the way steps aside, and the roof stays")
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
            autoreleasepool { world.step(1 / 60) }
            for (index, guest) in guests.enumerated() where !VillageHome.covers(guest.at) { left[index] = true }
        }
        check("pets left in the house walk out", !left.contains(false), "\(guests.map(\.at))")

        // 진열대. 보관함의 어떤 아이템도 빠짐없이 자리에 놓이고, 자리를 넘지 않으며, 펫의 빛을 받지 않는다.
        let every = PetOutfits.all.map { VillageGoods.Owned(item: $0.id, name: PetContent.localized($0.name), outfit: true) } + PetOutfits.consumables.map { VillageGoods.Owned(item: $0.id, name: PetContent.localized($0.name), outfit: false) }
        let goods = VillageGoods.make(every) { id in PetOutfits.consumables.first { $0.id == id } }
        check("every item can be shown", goods.count == every.count && every.count > 5, "\(goods.count) of \(every.count)")
        for good in goods { check("\(good.name) has a size", simd_reduce_min(good.high - good.low) > 0 && simd_reduce_max(good.high - good.low) < 400, "\(good.low) to \(good.high)") }
        for count in 1...VillageHome.seats {
            let seats = (0..<count).map { VillageHome.seat($0, of: count) }
            check("the seats of \(count) items are on the stand", seats.allSatisfy { seat in VillageHome.blocks.contains { simd_reduce_max(simd_abs(SIMD2(seat.x - home.x, seat.z - home.z) - $0.at) - $0.half) < 0 } })
            check("the names of \(count) items do not lie on each other", zip(seats, seats.dropFirst()).allSatisfy { abs($0.x - $1.x) > 7 })
        }
        world.post(.furnish(Array(goods.prefix(3)), none: "없음")); world.post(.laptop(VillageGoods.laptop()))
        // 진열대 앞에 서면 바로 앞의 이름 하나만 뜬다.
        let hero = actors(world)[pets[0].id]!
        func names() -> [Bool] {
            guard let box: VillageGoods = hidden("goods", of: world), let list = Mirror(reflecting: box).children.first(where: { $0.label == "goods" })?.value else { return [] }
            return Mirror(reflecting: list).children.compactMap { item in Mirror(reflecting: item.value).children.compactMap { $0.value as? VillageTag }.first.map { !$0.node.isHidden } }
        }
        run(world, 0.5)
        check("three items are on the stand", names() == [false, false, false], "\(names())")
        for index in 0..<3 {
            hero.put(SIMD3(VillageHome.seat(index, of: 3).x, 0, home.z - 8), yaw: .pi, grid: grid); run(world, 1)
            check("only the item in front of the pet has a name", names() == (0..<3).map { $0 == index }, "\(names()) at \(index)")
        }
        hero.put(home + SIMD3(0, 0, 60), yaw: .pi, grid: grid); run(world, 1)
        check("names stay in the house", names() == [false, false, false], "\(names())")
        if let box: VillageGoods = hidden("goods", of: world) {
            // 이름표는 빛을 받지 않는다.
            var shapes = 0, dull = 0
            box.node.enumerateHierarchy { node, _ in if let material = node.geometry?.firstMaterial, material.lightingModel != .constant { shapes += 1; if node.categoryBitMask != VillageGoods.mask { dull += 1 } } }
            check("the light of the room reaches every item and nothing else does", shapes > 4 && dull == 0, "\(dull) of \(shapes)")
            check("the laptop is on the desk", box.node.childNodes.contains { simd_distance($0.simdPosition, home + VillageHome.desk) < 0.1 && !$0.isHidden })
        } else { check("the goods are there", false) }
        print("Checked: the big house")
    }

    // 이름은 섬 어디에 있든 보여 숨은 펫도 찾을 수 있고, 그 이름을 눌러 고를 수 있다. 화면의 글과 버튼 뒤로 들어가거나 더 가까운 이름과 겹치면 사라지고, 주인공과 가리킨 펫의 이름은 남는다.
    @MainActor static func tags() {
        let pets = ["corgi", "snow", "mackerel", "gecko", "poodle", "persian", "harp", "forest", "tortoise", "spotted"].map { pet($0, "이름") }, world = open(pets)
        fill(world, pets.count); run(world, 1)
        let star = pets[0].id
        func named() -> Set<UUID> { Set(world.picks.filter { !$0.label.isNull }.map(\.id)).intersection(actors(world).filter { !$0.value.tag.node.isHidden }.keys) }
        // 한 바퀴 둘러보면 모두의 이름이 나온다. 집이나 언덕 뒤에 숨어 몸을 누를 수 없는 펫은 이름으로 고른다.
        var found: Set<UUID> = [], veiled: Set<UUID> = [], wrong = 0, touching = 0
        for _ in 0..<12 {
            world.tell { $0.drag.x += .pi / 6 / 0.0045 }; run(world, 0.7)
            let picks = world.picks, labels = picks.map(\.label).filter { !$0.isNull }
            found.formUnion(named())
            for pick in picks where pick.rect.isNull {
                veiled.insert(pick.id)
                let at = CGPoint(x: pick.label.midX, y: pick.label.midY), body = picks.contains { $0.rect.insetBy(dx: -5, dy: -5).contains(at) }
                if !body, world.pick(at: at)?.id != pick.id { wrong += 1 }
            }
            for (index, a) in labels.enumerated() { for b in labels[(index + 1)...] where a.insetBy(dx: a.width * 0.2, dy: a.height * 0.3).intersects(b.insetBy(dx: b.width * 0.2, dy: b.height * 0.3)) { touching += 1 } }
        }
        check("every name can be found by looking around", found == Set(pets.map(\.id)), "\(found.count) of \(pets.count)")
        check("some pets are hidden and still have a name", !veiled.isEmpty)
        check("a hidden pet is picked by its name", wrong == 0, "\(wrong) misses")
        check("names do not lie on each other", touching == 0, "\(touching)")
        // 숨은 이름은 옅게 한 번 더 그려 무엇에도 가리지 않는다. 데리고 있는 펫의 이름은 늘 맨 앞에 있어 따로 그리지 않는다.
        for (id, actor) in actors(world) {
            let node = actor.tag.node, ghost = node.childNodes.first
            check("only the name of the own pet stays in front", node.geometry?.firstMaterial?.readsFromDepthBuffer == (id != star))
            check("a hidden name shines through", ghost?.isHidden == (id == star) && ghost?.geometry?.firstMaterial?.readsFromDepthBuffer == false && (ghost?.renderingOrder ?? 99) < node.renderingOrder)
        }
        guard let other = named().first(where: { $0 != star }) else { check("a neighbour is on the screen", false); return }
        world.tell { $0.covers = [CGRect(x: -1e5, y: -1e5, width: 2e5, height: 2e5)] }; run(world, 1)
        check("names behind the texts are put away", named() == [star], "\(named().count) left")
        world.tell { $0.hover = other }; run(world, 1)
        check("the name of the pointed pet stays", named() == [star, other])
        world.tell { $0.hover = nil; $0.covers = [] }; run(world, 1)
        check("names come back", named().count > 1)
        print("Checked: names")
    }

    // 마을의 땅과, 그 위에 혼자 세운 펫. 마을 없이 걸음만 본다.
    @MainActor static func land() -> VillageGrid? {
        guard let paths: VillagePaths = hidden("paths", of: open([pet("corgi", "주인공")])) else { check("the paths are there", false); return nil }
        return paths.grid
    }
    @MainActor static let caster = VillageCaster()
    @MainActor static func walker(_ species: String, _ at: SIMD2<Float>, yaw: Float, _ grid: VillageGrid) -> (VillageActor, VillageCast)? {
        let folk = VillageFolk(pet(species, species))
        var made: VillageCast?
        for _ in 0..<2000 where made == nil {
            if let ready = caster.ready(folk.modelID + "-walk", color: folk.color, rare: false) { made = ready } else { caster.load(folk.modelID + "-walk", color: folk.color, rare: false) { _ in }; spin(0.005) }
        }
        guard let made else { check("\(species) has a walking body", false); return nil }
        let actor = VillageActor(folk, cast: made, blob: SCNPlane(width: 1, height: 1), tag: VillageTag(folk.name, main: true, font: PetFont.drawn(14)))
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
            check("the sides of \(species) stay out of the walls", frames > 5000 && Float(sunk) < Float(frames) * 0.05, "\(sunk) of \(frames) frames")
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
        print("Checked: nowhere to get trapped")
    }

    // 이웃은 온 마을에 흩어져 돌아다닌다. 길을 가다 한 장씩 멈칫거리지 않고, 벽에 머리를 넣지 않는다.
    @MainActor static func neighbours() {
        let kinds = ["corgi", "snow", "gecko", "harp", "forest", "poodle", "persian", "spotted", "frilled", "tortoise", "chowchow", "walrus"]
        let pets = kinds.map { pet($0, $0) }, world = open(pets)
        fill(world, pets.count)
        guard let paths: VillagePaths = hidden("paths", of: world) else { check("the paths are there", false); return }
        let grid = paths.grid, list = actors(world).filter { $0.key != pets[0].id }.values
        var last = list.map(\.at), walked: Float = 0, froze = 0, buried = 0, going = 0
        // 가장 가까운 이웃까지의 거리의 합, 넷 넘게 뭉친 때, 저마다 돌아다닌 네모.
        var apart: Float = 0, bunched = 0, looks = 0, low = last, high = last
        for frame in 0..<60 * 90 {
            autoreleasepool { world.step(1 / 60) }
            if frame % 6 == 0 { spin(0.001) }
            for (index, actor) in list.enumerated() {
                let gone = simd_length(SIMD2(actor.at.x - last[index].x, actor.at.z - last[index].z))
                walked += gone
                if actor.speed > 5 { going += 1; if gone * 60 < 0.5 { froze += 1 } }
                let tip = actor.at + SIMD3(actor.forward.x, 0, actor.forward.y) * (actor.snout - 3)
                if grid.solid(tip.x, tip.z), actor.at.y < grid.top(tip.x, tip.z) - 1 { buried += 1 }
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
        check("neighbours keep their heads out of the walls", buried < 60, "\(buried) frames")
        print("Checked: neighbours")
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
                    autoreleasepool { world.step(1 / 60) }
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
            for _ in 0..<20 { autoreleasepool { world.step(1 / 60) } }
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

    // 새도 날지 않고 걷고 뛴다(사용자 결정, 2026-12-27). 뛰어내릴 때 말고는 땅이나 물에서 뜨지 않고, 날개는 접혀 있다.
    @MainActor static func birds() {
        guard let grid = land() else { return }
        // 발밑과 그 둘레의 땅이나 물보다 높이 있으면서 0.2초가 넘게 내려오지 않으면 난 것이다. 턱에 뛰어오르는 것은 그보다 짧다.
        var aloft: [ObjectIdentifier: Int] = [:]
        func flies(_ bird: VillageActor, _ before: Float) -> Bool {
            var ground: Float = -99
            for i in -2...2 { for k in -2...2 { let x = bird.at.x + Float(i) * 4, z = bird.at.z + Float(k) * 4; ground = max(ground, grid.floor(x, z), (grid.water(x, z) ?? -99) - bird.draught) } }
            aloft[ObjectIdentifier(bird)] = bird.at.y > ground + 1 && bird.at.y >= before ? aloft[ObjectIdentifier(bird), default: 0] + 1 : 0
            return aloft[ObjectIdentifier(bird)]! > 12
        }
        func spread(_ bird: VillageActor) -> Bool {
            ["wingL", "wingR", "tipL", "tipR"].contains { bird.part($0, bird.stance) != nil } || ["armL", "armR"].contains { bird.part($0, bird.stance)?.isHidden != false }
        }
        let kinds = ["sparrow", "eagle", "seagull", "owl"]
        for species in kinds {
            var flew = 0, open = 0, fast: Float = 0, swum = 0
            for (at, turn) in [(VillagePlan.spawn, Float(0)), (SIMD3<Float>(0, 16, 230), Float.pi), (SIMD3(-160, 80, -200), Float.pi / 2)] {
                let star = pet(species, "새"), world = VillageChecks.open([star], at: at, turn: turn)
                fill(world, 1)
                guard let bird = actors(world)[star.id] else { check("the \(species) is there", false); continue }
                for way in [SIMD2<Float>(0, 1), SIMD2(1, 1), .zero, SIMD2(-1, 0), SIMD2(0, -1)] {
                    world.tell { $0.way = way }
                    for _ in 0..<200 {
                        let before = bird.at.y
                        autoreleasepool { world.step(1 / 60) }
                        if flies(bird, before) { flew += 1 }
                        if spread(bird) { open += 1 }
                        if bird.wet > 0.9 { swum += 1 } else { fast = max(fast, bird.speed) }
                    }
                }
            }
            check("\(species) never leaves the ground", flew == 0, "\(flew) frames")
            check("\(species) keeps its wings folded", open == 0, "\(open) frames")
            check("\(species) runs", fast > 24, "\(fast)")
            check("\(species) swims in the sea", swum > 60, "\(swum) frames")
        }
        // 이웃으로 사는 새도 같다.
        let pets = [pet("corgi", "강아지")] + (0..<8).map { pet(kinds[$0 % 4], "새\($0)") }, world = VillageChecks.open(pets)
        fill(world, pets.count)
        let flock = actors(world).filter { $0.key != pets[0].id }.map(\.value)
        var flew = 0, open = 0, walked: Float = 0
        for frame in 0..<60 * 60 {
            let before = flock.map(\.at)
            autoreleasepool { world.step(1 / 60) }
            if frame % 6 == 0 { spin(0.001) }
            for (bird, was) in zip(flock, before) {
                walked += simd_length(SIMD2(bird.at.x - was.x, bird.at.z - was.z))
                if flies(bird, was.y) { flew += 1 }
                if spread(bird) { open += 1 }
            }
        }
        check("neighbour birds never fly", flew == 0 && open == 0, "\(flew) and \(open) frames")
        check("neighbour birds walk about", walked > 2000, "\(walked)")
        print("Checked: birds stay on the ground")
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
        repeat { autoreleasepool { world.step(1 / 60) }; frames += 1; spin(0.002) } while world.busy && frames < 3000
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
            world.post(.wear([.init(stance: .stand, part: hat.part, node: made.node)], rise: 4, model: star.modelID))
        }
        func update() { world.tell { $0.folks = [VillageFolk(star)] }; for _ in 0..<90 { spin(0.003); autoreleasepool { world.step(1 / 60) } } }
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
        print("Checked: light on the pets")
    }
}
