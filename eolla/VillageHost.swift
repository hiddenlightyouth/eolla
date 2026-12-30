import AppKit
import Combine
import SceneKit
import SwiftUI

// 마을(VillageWorld)과 저장소(PetStore) 사이의 다리(docs/feature-village.md).
// 관리 창이 열리면 마을을 뒤에서 짓고, 펫과 날씨가 바뀔 때마다 알려 주고, 창을 모두 닫으면 허물어 메모리를 돌려준다.
@MainActor
final class VillageHost: ObservableObject {
    static let shared = VillageHost()

    @Published private(set) var world: VillageWorld?
    // 주인공이 들어와 첫 장면이 그려졌는지. 그 전에는 지난번의 마지막 모습(glimpse)이 보이고, 그것도 없으면 하늘빛만 보인다.
    @Published private(set) var shown = false
    @Published private(set) var glimpse: CGImage?
    // 누를 수 있는 펫 위에 커서가 있는지. 손가락 커서를 보인다.
    @Published var pointed = false
    // 정해 둔 시각(디버그 창). nil이면 이 Mac의 시각이다.
    @Published var hour: Float? { didSet { sync() } }
    // 걷는 동안인지. 네 모서리의 글과 버튼을 비워 마을만 보이게 한다(villageCorner, 사용자 요청 2026-12-28).
    @Published private(set) var strolling = false
    // 단체 사진을 찍는 중인지. 그동안 모서리를 비운다(villageCorner). 화면 읽기를 쓰면 비우지 않는다(stroll과 같다).
    @Published private(set) var shooting = false
    var posing: Bool { shooting && !NSWorkspace.shared.isVoiceOverEnabled && !NSWorkspace.shared.isSwitchControlEnabled }
    // 큰 집의 진열대에서 여는 중인 보물상자와, 열 수 없어 띄운 안내(VillageChestLayer).
    struct Chest { let item: PetConsumable; let grant: String; let name: String }
    @Published var chest: Chest?
    @Published var chestBlock: PetChestBlock?

    private weak var store: PetStore?
    // 마을을 그리는 뷰의 틀. 창을 닫을 때 뷰까지 버리게 한다.
    weak var frame: VillageFrame?
    // 장면이 바뀌었으니 한동안 그려 달라고 한다(움직임 줄이기에서는 쉬고 있다).
    var onChange: (() -> Void)?
    // 저장소가 바뀌는 것을 직접 듣는다. 마을 뷰에 넘기는 값이 그대로면 SwiftUI가 updateNSView를 부르지 않아서, 거기에 맡기면 이름, 날씨, 간식, 성장이 마을에 오지 않는다.
    private var link: AnyCancellable?
    private var building = false
    private var opening = 0
    // 창을 닫을 때 남긴 자리. 창을 닫았다 열어도, 앱을 껐다 켜도 있던 자리에서 이어진다(VillageGlimpse). 처음 자리에서 시작해야 하는 검사(scripts/check-village.swift)는 비우고 연다.
    var memo: VillageGlimpse.Memo?
    // 스크롤로 맞춘 거리. 사람마다 편한 거리가 달라서 앱을 껐다 켜도 이어진다. 이 Mac에만 남긴다.
    private static let zoomKey = "eolla.village.zoom"
    private var keep: DispatchWorkItem?

    // 마을에 마지막으로 알린 것. 같으면 다시 보내지 않는다.
    private struct Told: Equatable {
        var folks: [VillageFolk]
        var current: UUID?
        // 받을 수 있는 새 알. 분수 위에 놓인다(VillageNest).
        var egg: VillageFolk?
        var look: VillageLook
        var calm: Bool
        var plated: Bool
        var hour: Float?
    }
    private struct Clothes: Equatable {
        let pet: UUID?
        let model: String
        let outfits: [PetWornOutfit]

        // 같은 펫이 그 자리에서 갈아입었는지. 어느 화면에서 입혔든 연출이 나오고, 펫을 바꾸거나 처음 열거나 크기만 고쳤을 때는 나오지 않는다.
        func change(from old: Clothes) -> VillageWorld.Change? {
            guard pet == old.pet, model == old.model else { return nil }
            let now = Set(outfits.map(\.item)), before = Set(old.outfits.map(\.item))
            return now == before ? nil : now.isSubset(of: before) ? .off : .on
        }
    }
    private var told: Told?
    // 마을 위에 떠 있는 글과 버튼의 자리(villageCover).
    private(set) var covers: [String: CGRect] = [:]
    private var clothes: Clothes?
    // 새 알의 팻말을 그린 모습. 투명도 줄이기나 대비 증가를 켜면 색이 달라진다(PetGround.plate).
    var plated = false { didSet { if plated != oldValue { sync() } } }
    private var signed: Bool?
    // 사진기의 이름표를 그린 모습. 새 알의 팻말과 같다.
    private var lettered: Bool?
    // 큰 집의 진열대에 마지막으로 올린 아이템과, 그 이름표의 그림. 바뀐 것만 다시 그린다.
    private(set) var goods: [VillageGoods.Owned]?
    private var signs: (plated: Bool, drawn: [String: (thing: VillageGoods.Owned, sign: VillageGoods.Sign)]) = (false, [:])
    private var meal: Int?
    // 멈춰 선 뒤 모서리가 돌아올 때까지의 기다림.
    private var pause: DispatchWorkItem?
    private var walked = false

    // MARK: 짓고 허물기

    // 창을 띄우기 바로 전에 부르고(AppDelegate.showHome), 창에 마을이 나타날 때 한 번 더 부른다. 먼저 불러 둔 만큼 창이 뜨자마자 마을이 보인다.
    func open(_ store: PetStore) {
        if link == nil || self.store !== store {
            self.store = store
            // 값이 바뀌기 직전에 온다. 다음 차례에 읽고, 한꺼번에 바뀐 것은 한 번만 읽는다.
            link = store.objectWillChange.debounce(for: .zero, scheduler: DispatchQueue.main).sink { [weak self] in MainActor.assumeIsolated { self?.sync() } }
        }
        guard world == nil, !building, let current = store.current else { sync(); return }
        building = true
        walked = false
        opening += 1
        let turn = opening, look = VillageLook(store.weather), hour = hour, shadow = VillageGear.current.shadow, zoom = UserDefaults.standard.object(forKey: Self.zoomKey) as? Double ?? 1
        let saved = VillageGlimpse.last(), folks = store.allPets.map { VillageFolk($0) }
        memo = memo ?? saved?.memo
        var place = memo?.place
        if let memo, let folk = folks.first(where: { $0.id == current.id }), memo.fits(folk, look: look, hour: hour ?? VillageSunlight.clock(Date())) {
            // 방금 닫은 모습을 아직 다 남기지 못했으면 그보다 오래된 그림은 쓰지 않는다.
            if saved?.memo.stamp == memo.stamp { glimpse = saved?.image }
        } else {
            // 그림이 맞지 않을 만큼 달라졌으면 이웃은 저마다 새로 자리를 잡는다.
            place?.others = [:]
            place?.clock = 0
        }
        let caster = VillageCaster()
        caster.warm(folks, first: current.id, place: place)
        // 글꼴은 메인 스레드에서 만든다.
        nonisolated(unsafe) let font = PetFont.drawn(VillageTag.points)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let world = VillageWorld(look: look, hour: hour, place: place, zoom: Float(zoom), font: font, shadowSize: shadow, caster: caster)
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.built(world, turn) } }
        }
    }

    private func built(_ next: VillageWorld, _ turn: Int) {
        // 짓는 사이에 창을 닫았으면 버린다.
        guard turn == opening, building else { return }
        building = false
        told = nil
        clothes = nil
        signed = nil
        lettered = nil
        goods = nil
        // 열기 전에 먹기 시작한 것은 다시 차리지 않는다.
        meal = store?.meal?.id
        next.onReady = { [weak self, weak next] in
            DispatchQueue.main.async { MainActor.assumeIsolated { if let self, let next, self.world === next { self.appear() } } }
        }
        next.onPhoto = { [weak self, weak next] shot in
            DispatchQueue.main.async { MainActor.assumeIsolated { if let self, let next, self.world === next { self.shot(shot) } } }
        }
        world = next
        cover()
        next.post(.laptop(VillageGoods.laptop()))
        sync()
    }

    // 마을이 그림 위로 떠오른다. 다 떠오르면 그림은 버린다.
    static let fade = 0.18
    private func appear() {
        shown = true
        let turn = opening
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.fade * 2) { [weak self] in MainActor.assumeIsolated { if let self, self.opening == turn { self.glimpse = nil } } }
    }

    // 창을 모두 닫거나 앱을 끌 때 부른다(AppDelegate). 있던 자리와 마지막 모습을 남긴다.
    func close() {
        link = nil
        opening += 1
        building = false
        let world = world, look = told?.look, seen = shown, size = frame?.stage?.points ?? .zero
        world?.onReady = nil
        world?.onPhoto = nil
        self.world = nil
        shooting = false
        shown = false
        glimpse = nil
        pointed = false
        (chest, chestBlock) = (nil, nil)
        frame?.show(nil)
        VillageGear.rest()
        if seen, let world, let look, let place = world.depart(), let folk = told?.folks.first(where: { $0.id == place.id }) {
            let memo = VillageGlimpse.Memo(hero: VillageCaster.key(folk.modelID, folk.color, folk.rare), look: look, hour: hour ?? VillageSunlight.clock(Date()), place: place)
            self.memo = memo
            VillageGlimpse.keep(world, memo, size: size)
        }
        // 뷰를 버리며 키를 놓았다. 다시 열 때는 처음부터 모서리가 보인다.
        pause?.cancel()
        if strolling { linger() }
    }

    // MARK: 저장소에서 마을로

    func sync() {
        guard let world, let store else { return }
        let id = store.current?.id
        let next = Told(folks: store.allPets.map { VillageFolk($0, hatching: store.hatching && $0.id == id) }, current: id, egg: store.hasRoom ? store.doorEgg.map { VillageFolk($0) } : nil, look: VillageLook(store.weather), calm: store.reducedMotion, plated: plated, hour: hour)
        if next != told {
            let folks = next.folks != told?.folks ? next.folks : nil
            told = next
            world.tell { box in
                if let folks { box.folks = folks }
                box.current = next.current
                box.egg = next.egg
                box.look = next.look
                box.calm = next.calm
                box.plated = next.plated
                box.hour = next.hour
            }
            onChange?()
        }
        if lettered != plated, let pill = VillagePhotoPill.drawn(plated: plated) {
            lettered = plated
            world.post(.shutter(idle: pill.idle, hover: pill.hover))
            onChange?()
        }
        if next.egg != nil, signed != plated, let sign = VillageEggSign.drawn(plated: plated) {
            signed = plated
            world.post(.sign(sign))
            onChange?()
        }
        dress(world, store)
        furnish(world, store)
        if store.meal?.id != meal {
            meal = store.meal?.id
            // 창이 보이지 않거나 보물상자를 여는 동안 먹은 것은 돌아왔을 때 다시 차리지 않는다. 판을 펼쳐 둔 동안에는 뒤의 마을이 살아 있어 그대로 차린다.
            if let meal = store.meal, frame?.stage?.open == true { serve(meal, world) }
        }
    }

    // 마을 위의 글이나 버튼이 이 자리에 놓였다. nil이면 사라졌다.
    func cover(_ name: String, _ rect: CGRect?) {
        guard covers[name] != rect else { return }
        covers[name] = rect
        cover()
        onChange?()
    }
    private func cover() {
        // 비워 둔 모서리 뒤의 이름표는 거두지 않는다. 화면 끝의 새 알 표시는 걷는 동안에도 남아 있다.
        let all = covers.filter { !$0.value.isEmpty && (!strolling && !posing || $0.key == "egg") }.map(\.value)
        world?.tell { $0.covers = all }
    }

    // 걷기 시작하면 바로 모서리를 비우고, 멈춰 서서 잠깐 지나면 다시 보인다. 키를 톡톡 두드려 걷는 동안에는 깜빡이지 않는다.
    // VoiceOver나 스위치 제어를 쓰면 비우지 않는다. 읽거나 고르던 버튼이 사라지면 안 된다.
    static let pauseSeconds = 0.6
    func stroll(_ walking: Bool) {
        pause?.cancel()
        pause = nil
        if walking {
            guard !strolling, !NSWorkspace.shared.isVoiceOverEnabled, !NSWorkspace.shared.isSwitchControlEnabled else { return }
            strolling = true
            cover()
        } else if strolling {
            let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.linger() } }
            pause = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.pauseSeconds, execute: work)
        }
    }
    private func linger() {
        pause = nil
        strolling = false
        cover()
        onChange?()
    }

    // 아직 마을에 없지만 곧 나올 것: 음식 하나와 옷 하나. 처음 나타날 때 멈칫하지 않게 미리 그려 본다(VillageRehearsal).
    func extras() -> [SCNNode] {
        var list = [FoodModel.all.first?.node()].compactMap { $0 }
        if let store, let base = PetSceneController.model(store.modelID), let made = PetOutfits.all.lazy.compactMap({ PetOutfits.node($0, base: base) }).first { list.append(made.node) }
        return list
    }

    // 치장은 지금 데리고 있는 펫만 한다(PetStore.sceneOutfits). 자세마다 목과 머리 자리가 달라 따로 맞춘다(PetOutfits.fitsPose).
    private func dress(_ world: VillageWorld, _ store: PetStore) {
        let next = Clothes(pet: store.current?.id, model: store.modelID, outfits: store.sceneOutfits)
        guard next != clothes else { return }
        let bare = clothes?.outfits.isEmpty != false, change = clothes.flatMap { next.change(from: $0) }
        clothes = next
        if next.outfits.isEmpty, bare { return }
        var wears: [VillageWorld.Wear] = []
        if let base = PetSceneController.model(next.model) {
            for worn in next.outfits {
                guard let outfit = PetOutfits.find(worn.item) else { continue }
                for (stance, pose) in [(VillageActor.Stance.stand, "-walk"), (.sit, ""), (.sleep, "-sleep")] {
                    guard !PetOutfits.hidden(outfit, pose: base.id + pose), let model = PetSceneController.model(base.id + pose),
                          let made = PetOutfits.node(outfit, base: PetOutfits.fitsPose(outfit, pose: model) ? model : base, size: worn.size) else { continue }
                    wears.append(.init(stance: stance, part: outfit.part, node: made.node))
                }
            }
        }
        world.post(.wear(wears, model: next.model, change: change))
        onChange?()
    }

    // 큰 집의 진열대를 내 아이템과 맞춘다. 받거나 쓰거나 숨기면 바로 바뀐다. 입고 벗은 것처럼 놓인 것이 그대로면 이름표만 바꾼다.
    private func furnish(_ world: VillageWorld, _ store: PetStore) {
        let next = VillageGoods.owned(store)
        guard next != goods || signs.plated != plated else { return }
        if next.map(\.item) != goods?.map(\.item) { world.post(.furnish(VillageGoods.make(next, definition: store.consumableDefinition))) }
        goods = next
        if signs.plated != plated { signs = (plated, [:]) }
        signs.drawn = Dictionary(next.compactMap { thing in
            if let old = signs.drawn[thing.item], old.thing == thing { return (thing.item, old) }
            return VillageItemPill.drawn(thing, plated: plated).map { (thing.item, (thing, $0)) }
        }, uniquingKeysWith: { $1 })
        world.post(.label(signs.drawn.values.map(\.sign), none: next.isEmpty ? VillageItemPill.none(plated: plated) : nil))
        onChange?()
    }

    private func serve(_ meal: PetMeal, _ world: VillageWorld) {
        if meal.reaction == .full {
            world.post(.refuse)
        } else if let node = FoodModel.all.first(where: { $0.id == meal.model ?? PetFood.find(meal.food)?.model })?.node() {
            world.post(.eat(node))
        }
        onChange?()
    }

    // MARK: 누르기

    // 주인공이 알이면 저장소에 알려 깨우고, 그 밖에는 마을에서만 폴짝 뛰며 반긴다. 바탕화면 펫은 따라 하지 않는다.
    func tap(_ id: UUID) {
        guard let store else { return }
        if id == store.doorEgg?.id { takeEgg(); return }
        // 마을을 아직 짓는 중이어도 알은 깨운다.
        if id == store.current?.id, store.modelID == "egg" { store.greet() }
        world?.post(.greet(id))
        onChange?()
    }

    // 광장의 사진기를 눌렀다. 모두 분수 앞에 모여 이쪽을 본다. 지금 펫이 걷기 시작하면 흩어지고, 찍는 중에 다시 불러도 그렇다.
    func takePhoto() {
        guard let world else { return }
        world.post(shooting ? .scatter : .photo)
        if !shooting { store?.trackVillagePhoto() }
        onChange?()
    }
    private func shot(_ shot: VillagePhoto.Shot) {
        if shot == .ready { AccessibilityNotification.Announcement(String(localized: "모두 모였어요")).post() }
        let on = shot != .over
        guard shooting != on else { return }
        shooting = on
        cover()
        onChange?()
    }

    // 진열대의 아이템을 바로 쓴다. 치장은 입거나 벗고, 음식은 먹이고, 보물상자는 여는 화면을 띄운다. 할 수 없으면 펫이 고개를 젓고 까닭은 이름표에 뜬다.
    func use(_ item: String) {
        guard let store, let thing = VillageGoods.owned(store).first(where: { $0.item == item }) else { return }
        if let block = thing.block {
            world?.post(.refuse)
            AccessibilityNotification.Announcement(block).post()
        } else {
            switch thing.act {
            case .wear:
                store.toggleWear(record: thing.record, source: "village")
                AccessibilityNotification.Announcement(String(localized: "\(thing.name) 입었어요")).post()
            case .takeOff:
                store.toggleWear(record: thing.record, source: "village")
                AccessibilityNotification.Announcement(String(localized: "\(thing.name) 벗었어요")).post()
            case .feed:
                if store.useConsumable(item, grantID: thing.record, source: "village") { AccessibilityNotification.Announcement(String(localized: "\(thing.name) 하나를 먹였어요")).post() }
            case .open:
                guard let definition = store.consumableDefinition(item) else { break }
                if let block = store.chestBlock(item, grantID: thing.record) {
                    store.trackChestBlocked(item, block)
                    chestBlock = block
                } else { chest = Chest(item: definition, grant: thing.record, name: thing.name) }
            }
        }
        sync()
        onChange?()
    }

    // 주인공을 우클릭하면 바탕화면 펫과 같은 메뉴를, 이웃을 우클릭하면 바꿔 데리고 나오는 메뉴를 띄운다.
    func menu(for pick: VillageWorld.Pick, with event: NSEvent, in view: NSView) {
        guard let store else { return }
        if pick.photo {
            let menu = VillageMenu { [weak self] in self?.takePhoto() }
            withExtendedLifetime(menu) { NSMenu.popUpContextMenu(menu.make(name: String(localized: "단체 사진"), title: String(localized: "모두 모으기"), enabled: true), with: event, for: view) }
        } else if let item = pick.item {
            guard let thing = goods?.first(where: { $0.item == item }) else { return }
            let menu = VillageMenu { [weak self] in self?.use(item) }
            withExtendedLifetime(menu) { NSMenu.popUpContextMenu(menu.make(name: pick.name, title: thing.act.title, enabled: thing.block == nil), with: event, for: view) }
        } else if pick.fresh {
            let menu = VillageMenu { [weak self] in self?.takeEgg() }
            withExtendedLifetime(menu) { NSMenu.popUpContextMenu(menu.make(name: String(localized: "새 알이 도착했어요"), title: String(localized: "알 받기"), enabled: true), with: event, for: view) }
        } else if pick.id == store.current?.id {
            let menu = PetContextMenu(feed: { store.feed($0) }, useItem: { store.useMenuFood($0) }, hide: { store.updatePreferences { $0.visible = false } })
            withExtendedLifetime(menu) { menu.pop(snacks: store.foods(.snack), drink: store.foods(.drink).first, items: store.menuFoods, canFeed: store.canFeed, with: event, for: view) }
        } else {
            let menu = VillageMenu { [weak self] in self?.choose(pick.id) }
            withExtendedLifetime(menu) { NSMenu.popUpContextMenu(menu.make(name: pick.name, enabled: store.canBringOut(pick.id)), with: event, for: view) }
        }
    }

    // 분수 위의 새 알을 받는다. 확인 없이 바로 지금 펫이 되고, 있던 펫은 마을에 남는다(PetStore.takeDoorEgg).
    func takeEgg() {
        store?.takeDoorEgg()
        sync()
    }

    // 화면 밖에 있는 새 알 쪽을 바라본다.
    func lookAtEgg() {
        world?.post(.look)
        onChange?()
    }

    func choose(_ id: UUID) {
        guard let store, store.canBringOut(id) else { return }
        store.bringOut(id: id, source: "village")
        VillageGuide.shared.did(.swap)
        sync()
    }

    // 스크롤이 멎으면 맞춘 거리를 남긴다.
    func zoomed() {
        keep?.cancel()
        let work = DispatchWorkItem { [weak self] in
            if let zoom = self?.world?.lastPlace?.zoom { UserDefaults.standard.set(Double(zoom), forKey: Self.zoomKey) }
        }
        keep = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    // 창을 연 뒤 처음 걸었을 때 한 번만 남긴다.
    func walk() {
        VillageGuide.shared.did(.walk)
        guard !walked, let store else { return }
        walked = true
        store.trackVillageWalk()
    }
}

extension VillageLook {
    @MainActor init(_ weather: PetWeather?) {
        self = switch weather {
        case nil: .clear
        case .rain: .rain
        case .snow: .snow
        case .cold: .cold
        case .hot: .hot
        }
    }
}

// 마을 이웃을 우클릭했을 때의 메뉴. 항목의 target은 약한 참조라 부르는 쪽이 메뉴가 닫힐 때까지 이 객체를 붙잡아 둔다(PetContextMenu와 같다).
final class VillageMenu: NSObject {
    private let choose: () -> Void

    init(choose: @escaping () -> Void) { self.choose = choose }

    func make(name: String, title: String = String(localized: "펫 바꾸기"), enabled: Bool) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(withTitle: name, action: nil, keyEquivalent: "").isEnabled = false
        menu.addItem(.separator())
        let item = menu.addItem(withTitle: title, action: #selector(pick), keyEquivalent: "")
        item.target = self
        item.isEnabled = enabled
        return menu
    }

    @objc private func pick() { choose() }
}

// 마을을 얼마나 곱게 그릴지. 그림이 밀리면 한 단계씩 낮추고, 창을 닫을 때까지 그대로 둔다.
struct VillageGear {
    let samples: SCNAntialiasingMode
    let shadow: Int
    // 한 장에 그리는 점의 한도. 창이 아주 크면 조금 덜 촘촘하게 그린다.
    let pixels: CGFloat
    let lively: Int
    let rate: Int

    static let all = [
        VillageGear(samples: .multisampling4X, shadow: 2048, pixels: 7_000_000, lively: 26, rate: 60),
        VillageGear(samples: .multisampling2X, shadow: 1024, pixels: 3_600_000, lively: 14, rate: 60),
        VillageGear(samples: .multisampling2X, shadow: 0, pixels: 2_000_000, lively: 8, rate: 30)
    ]
    // Intel Mac은 한 단계 가볍게 시작한다.
    #if arch(x86_64)
    private static let first = 1
    #else
    private static let first = 0
    #endif
    private(set) static var level = first
    static var current: VillageGear { all[level] }

    // 지금까지 낮춘 횟수.
    private static var drops = 0
    static func lower() {
        guard level < all.count - 1 else { return }
        level += 1
        drops += 1
    }
    // 창을 닫으면 처음 등급으로 돌아간다. 다른 앱이 잠깐 바빴던 탓일 수 있다. 여러 번 낮췄으면 이 Mac에 버거운 것이라 그대로 둔다.
    static func rest() { if drops < 4 { level = first } }
}
