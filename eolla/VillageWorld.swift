import AppKit
import os
import SceneKit
import simd

// 마을 하나(docs/feature-village.md). 땅과 하늘과 펫과 카메라를 한 장면에 담고 매 프레임 움직인다.
// 장면은 한 스레드만 고쳐야 한다. 그래서 메인 스레드는 상자(Inbox)에 넣어 두기만 하고, 그리는 스레드가 프레임마다 꺼내 쓴다.
// 메인이 알아야 하는 것(누를 수 있는 펫의 자리)은 게시판(Board)에 적어 두고, 메인만 할 수 있는 일(털색 풀기)은 메인에 부탁한다.
nonisolated final class VillageWorld: NSObject, SCNSceneRendererDelegate, @unchecked Sendable {
    typealias V2 = SIMD2<Float>
    typealias V3 = SIMD3<Float>
    typealias Stance = VillageActor.Stance

    // 걸친 것 하나. 자세마다 붙는 부위와 자리가 다르다.
    struct Wear { let stance: Stance; let part: String; let node: SCNNode }
    // 갈아입는 연출(사용자 요청, 2026-12-30). 무엇을 걸쳤으면 on, 벗기만 했으면 off다.
    enum Change: Sendable { case on, off }

    enum Order {
        // 폴짝 뛰며 반긴다.
        case greet(UUID)
        // 주인공 앞에 놓을 음식. 배부르면 고개를 젓는다.
        case eat(SCNNode)
        case refuse
        // 주인공이 걸칠 것. model은 이 옷을 맞춘 모델이다. change가 있으면 그 자리에서 갈아입는 연출을 하고, 없으면(펫을 바꾸거나 처음 열 때) 바로 바꾼다.
        case wear([Wear], model: String, change: Change? = nil)
        case cast(UUID, key: String, Stance, VillageCast)
        case route(UUID, [V2]?)
        case paint(VillageScenery.Repaint)
        // 새 알 위에 띄울 팻말의 그림과, 새 알이 있는 분수 쪽 바라보기.
        case sign(VillageNest.Sign)
        case look
        // 단체 사진을 찍으러 모두 모이거나(VillagePhoto) 흩어진다. shutter는 사진기 위에 띄울 이름표의 그림이다.
        case photo
        case scatter
        case shutter(idle: VillageLabel.Look, hover: VillageLabel.Look)
        // 큰 집의 진열대에 올릴 아이템과, 그 이름표의 그림. none은 하나도 없을 때 띄울 글이다.
        case furnish([VillageGoods.Good])
        case label([VillageGoods.Sign], none: VillageLabel.Look?)
        case laptop(VillageGoods.Laptop)
    }

    // 메인 스레드가 넣어 두는 것.
    struct Inbox {
        // 가려는 쪽(x는 오른쪽, y는 앞)과 시선을 돌리는 쪽(1은 오른쪽), 그동안 끈 거리(pt), 확대한 만큼.
        var way = V2.zero
        var spin: Float = 0
        // Shift를 누르고 있는지, 스페이스를 누르고 있는지(jump)와 그새 한 번 눌렀는지(leap).
        var fast = false
        var jump = false
        var leap = false
        var drag = V2.zero
        var zoom: Float = 0
        var size = V2(1100, 740)
        // 네 모서리의 글과 버튼이 놓인 자리. Pick과 같이 보기의 왼쪽 위에서 센 pt다.
        var covers: [CGRect] = []
        var hover: UUID?
        var folks: [VillageFolk]?
        var current: UUID?
        // 분수 위에서 받아 가기를 기다리는 새 알(VillageNest). 아직 마을 식구가 아니다.
        var egg: VillageFolk?
        var look = VillageLook.clear
        // 정해 둔 시각(확인용). nil이면 이 Mac의 시각이다.
        var hour: Float?
        // 움직임 줄이기.
        var calm = false
        // 투명도 줄이기나 대비 증가. 이름표의 판이 비치지 않는다.
        var plated = false
        // 그림자 그림의 크기(0이면 그리지 않는다)와 가까이서 살아 움직일 펫의 수.
        var shadow = 2048
        var lively = 26
        var orders: [Order] = []
    }

    // 화면에 보이는 펫 한 마리. rect는 몸, label은 이름표의 자리이고 보기의 왼쪽 위에서 센 pt다. 집이나 언덕 뒤에 숨은 펫은 이름표만 있다. fresh면 분수 위의 새 알이고 label이 팻말이다. item이 있으면 펫이 아니라 큰 집 진열대의 그 아이템이고(VillageGoods), photo면 광장의 사진기다(VillagePhoto).
    struct Pick: Sendable { let id: UUID; let name: String; let rect: CGRect; let label: CGRect; let far: Float; let main: Bool; let egg: Bool; var fresh = false; var item: String?; var photo = false }
    // 분수 위의 새 알이 있는 자리. spot은 알과 팻말을 함께 두른 자리이고, 화면 밖이면 비어 있다. side는 화면 밖일 때 어느 쪽인지다(왼쪽 -1, 오른쪽 1).
    struct Egg: Sendable { var spot = CGRect.null; var side = 0 }
    // 창을 닫았다 열어도 이어질 자리. 창을 닫을 때는 이웃의 자리와 자세, 그때의 바람과 구름(clock)도 같이 적는다(depart).
    struct Place: Codable, Sendable {
        struct Spot: Codable, Sendable { let at: SIMD3<Float>; let yaw: Float; let stance: Stance }
        let id: UUID; let at: SIMD3<Float>; let yaw: Float; let turn: Float; let tilt: Float; let zoom: Float
        var stance = Stance.stand
        var others: [UUID: Spot] = [:]
        var clock: Double = 0
        // 날고 있었거나 지붕 위에 앉아 있었는지. 그 높이에서 그대로 이어진다.
        var lofty: Bool?
    }
    private struct Board { var picks: [Pick] = []; var egg = Egg(); var place: Place?; var ready = false; var busy = true; var flying = false; var onReady: (() -> Void)?; var onPhoto: ((VillagePhoto.Shot) -> Void)? }

    let scene = SCNScene()
    let camera = SCNNode()
    let caster: VillageCaster
    private let inbox: OSAllocatedUnfairLock<Inbox>
    private let board = OSAllocatedUnfairLock(uncheckedState: Board())

    private let plan: VillagePlan
    private let paths: VillagePaths
    private let hearth: VillageHearth
    private let scenery: VillageScenery
    private let veil: VillageVeil
    private let life: VillageLife
    private let sky = VillageSky()
    private let sun: VillageSun
    private let studio: VillageStudio
    private let sparks = VillageSparks()
    private let people = SCNNode()
    private let nest: VillageNest
    private let goods: VillageGoods
    private let photo: VillagePhoto
    private let blob: SCNGeometry
    private let font: CTFont
    private let routes = DispatchQueue(label: "eolla.village.routes", qos: .utility)

    // zoom은 이어질 자리가 없을 때 처음 볼 거리다.
    init(look: VillageLook, hour: Float?, place: Place?, zoom start: Float = 1, font: CTFont, shadowSize: Int = 2048, caster: VillageCaster = VillageCaster()) {
        self.caster = caster
        // 다른 것을 올리기 전에 빛부터 세운다: 해, 펫을 비추는 셋, 진열대를 비추는 셋, 사방의 빛.
        let beams = VillageBeams.line(8, in: scene)
        var plan = VillagePlan()
        paths = VillagePaths(plan)
        hearth = VillageHearth(fire: plan.fire, stools: plan.stools)
        scenery = VillageScenery(plan: plan, look: look)
        life = VillageLife(plan: plan, shade: scenery.shade)
        veil = VillageVeil(plan.things, scenery: scenery, followers: [plan.mill: life.sails])
        nest = VillageNest(shade: scenery.shade)
        studio = VillageStudio(Array(beams[1...3]))
        goods = VillageGoods(Array(beams[4...6]))
        photo = VillagePhoto(shade: scenery.shade)
        // 도형은 장면에 올렸으므로 여기에는 남기지 않는다.
        plan.shed()
        self.plan = plan
        sun = VillageSun(beams[0], around: beams[7], size: shadowSize)
        blob = Self.blobShape()
        self.font = font
        self.place = place
        spots = place?.others ?? [:]
        phase = place?.clock ?? 0
        self.look = look
        hourOverride = hour
        var first = Inbox()
        first.look = look
        first.hour = hour
        first.shadow = shadowSize
        shadow = shadowSize
        inbox = OSAllocatedUnfairLock(uncheckedState: first)
        super.init()
        let lens = SCNCamera()
        lens.fieldOfView = CGFloat(Self.fov * 180 / .pi)
        lens.projectionDirection = .vertical
        lens.zNear = 2
        lens.zFar = 6500
        camera.camera = lens
        for child in [camera, sky.node, sky.clouds, scenery.node, veil.node, life.node, people, goods.node, photo.node, photo.label.node, nest.node, nest.sign, sparks.node] { scene.rootNode.addChildNode(child) }
        scene.fogStartDistance = 420
        scene.fogEndDistance = 2600
        scene.fogDensityExponent = 1
        life.splash = { [weak self] point, size in self?.sparks.splash(at: point, size: size) }
        if let place { (turn, tilt) = (place.turn, max(Self.low, place.tilt)) }
        zoomGoal = min(Self.zooms.upperBound, max(Self.zooms.lowerBound, place?.zoom ?? start))
        zoom = zoomGoal
        focus = (place?.at ?? VillagePlan.spawn) + V3(0, 12, 0)
        glideFrom = focus
        shine(0)
        frame(0, Inbox())
        scenery.step(phase + clock, clearing)
        sky.step(Float(phase))
        sun.aim(focus)
    }

    // 발밑의 둥근 그늘.
    private static func blobShape() -> SCNGeometry {
        var positions = [V3(0, 0, 0)], colors = [SIMD4<Float>(0, 0, 0, 0.34)], indices: [UInt32] = []
        let count = 20
        for (ring, alpha) in [(Float(0.55), Float(0.2)), (1, 0)] {
            for step in 0..<count {
                let a = Float(step) / Float(count) * 2 * .pi
                positions.append(V3(cos(a) * ring, 0, sin(a) * ring))
                colors.append(SIMD4(0, 0, 0, alpha))
            }
        }
        for step in 0..<UInt32(count) {
            let next = (step + 1) % UInt32(count), n = UInt32(count)
            indices += [0, 1 + next, 1 + step, 1 + step, 1 + next, 1 + n + step, 1 + next, 1 + n + next, 1 + n + step]
        }
        let geometry = SCNGeometry(sources: [VillageScenery.source(positions, .vertex, 3), VillageScenery.source(colors, .color, 4)], elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.isDoubleSided = true
        material.writesToDepthBuffer = false
        material.blendMode = .alpha
        geometry.firstMaterial = material
        return geometry
    }

    // MARK: 메인 스레드에서 부르는 것

    func tell(_ change: (inout Inbox) -> Void) { inbox.withLockUnchecked { change(&$0) } }
    func post(_ order: Order) {
        inbox.withLockUnchecked { box in
            // 쉬는 동안 여러 번 갈아입었으면 마지막 것만 입는다. 진열대도 마지막 것만 차린다.
            if case .wear = order { box.orders.removeAll { if case .wear = $0 { true } else { false } } }
            if case .furnish = order { box.orders.removeAll { if case .furnish = $0 { true } else { false } } }
            if case .label = order { box.orders.removeAll { if case .label = $0 { true } else { false } } }
            box.orders.append(order)
        }
    }
    var picks: [Pick] { board.withLockUnchecked { $0.picks } }
    var egg: Egg { board.withLockUnchecked { $0.egg } }
    var lastPlace: Place? { board.withLockUnchecked { $0.place } }
    // 주인공이 마을에 들어와 몇 장이 그려졌는지. 이때부터 화면에 보인다. onReady는 그리는 스레드에서 한 번 부른다.
    var ready: Bool { board.withLockUnchecked { $0.ready } }
    var onReady: (() -> Void)? {
        get { board.withLockUnchecked { $0.onReady } }
        set { board.withLockUnchecked { $0.onReady = newValue } }
    }
    // 단체 사진이 어디까지 됐는지. 그리는 스레드에서 부른다.
    var onPhoto: ((VillagePhoto.Shot) -> Void)? {
        get { board.withLockUnchecked { $0.onPhoto } }
        set { board.withLockUnchecked { $0.onPhoto = newValue } }
    }
    // 움직임을 줄였을 때, 아직 끝나지 않은 움직임이 있는지.
    var busy: Bool { board.withLockUnchecked { $0.busy } }
    // 데리고 있는 새가 날고 있는지. 그동안 스페이스와 Shift는 오르고 내리는 키다(VillageKeys).
    var flying: Bool { board.withLockUnchecked { $0.flying } }

    // 화면의 한 점에 있는 펫. 겹치면 앞에 있는 펫이다. 네모의 귀퉁이에는 몸이 없으므로 둥근 안쪽에 든 펫을 먼저 고르고, 몸이 없으면 이름표로 고른다.
    func pick(at point: CGPoint) -> Pick? {
        let picks = picks, near = picks.filter { $0.rect.insetBy(dx: -5, dy: -5).contains(point) }
        // 새 알의 팻말은 늘 맨 앞에 보인다.
        if let egg = picks.first(where: { $0.fresh && $0.label.contains(point) }) { return egg }
        let hit = near.filter { hypot((point.x - $0.rect.midX) / $0.rect.width, (point.y - $0.rect.midY) / $0.rect.height) < 0.46 }
        let body = (hit.isEmpty ? near : hit).min { $0.far < $1.far }
        // 사진기의 이름표도 버튼이다.
        if let shutter = picks.first(where: { $0.photo && $0.label.contains(point) }), body == nil || shutter.far < body?.far ?? 0 { return shutter }
        // 아이템의 이름표는 버튼이라, 앞에 선 펫이 없으면 그 뒤의 것보다 먼저 눌린다.
        if let sign = picks.filter({ $0.item != nil && $0.label.contains(point) }).min(by: { $0.far < $1.far }), body == nil || body?.item != nil || sign.far < body?.far ?? 0 { return sign }
        return body ?? picks.first { $0.label.insetBy(dx: -4, dy: -3).contains(point) }
    }

    // MARK: 한 프레임

    private var lastTime: Double?
    // 마을의 시계. 멈춰 있던 동안은 흐르지 않는다.
    private var clock: Double = 40
    // 지난번에 창을 닫을 때까지 흐른 물결과 바람과 구름. 다시 열어도 그대로 이어진다.
    private let phase: Double
    // 장면을 움직이는 동안과 마을을 떠나며 자리를 적는 동안 서로 기다린다.
    private let turnstile = OSAllocatedUnfairLock()
    private var frames = 0

    func renderer(_ renderer: any SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let gap = lastTime.map { time - $0 } ?? 0
        lastTime = time
        tally.withLock {
            $0.drawn += 1
            if gap > 0, gap < 0.5 { $0.frames += 1; $0.seconds += gap }
        }
        step(gap > 0 ? Float(min(gap, 0.05)) : 0)
    }

    // 보여 주기 전의 연습(VillageRehearsal). 식구가 들어오기를 잠깐 기다렸다가 지금 모습과 곧 나올 것을 화면 밖에서 그린다. extras는 아직 장면에 없는 것(음식과 옷)이다.
    // 그리는 스레드처럼 장면을 고치므로 뷰에 장면을 넘기기 전에만 부른다. 여기서 그린 것은 보인 것으로 세지 않는다(ready).
    func rehearse(_ stage: VillageRehearsal.Stage, extras: [SCNNode]) {
        guard let rehearsal = VillageRehearsal(scene, camera, on: stage) else { return }
        rehearsing = true
        let start = CACurrentMediaTime()
        // 주인공은 꼭 기다리고, 이웃은 조금만 기다린다. 늦는 이웃은 보인 뒤에 들어온다.
        repeat {
            step(0)
            if hero != nil, !waiting || CACurrentMediaTime() - start > 0.4 { break }
            usleep(2000)
        } while CACurrentMediaTime() - start < 6
        rehearsal.draw()
        for extra in extras { extra.enumerateHierarchy { node, _ in node.categoryBitMask = VillageStudio.mask } }
        // 서서히 나타나고 사라지는 것: 펫과 그 그늘과 이름표, 사진기와 새 알, 비켜나는 물건, 물고기, 튀는 것.
        let pale = [people, photo.node, photo.label.node, nest.node, nest.sign, goods.node, life.sails, sparks.sample] + [veil.sample].compactMap { $0 } + life.swimmers + extras
        rehearsal.draw([scene.rootNode, sparks.sample] + extras, faint: pale, before: camera, in: scene)
        rehearsing = false
    }
    private var rehearsing = false

    // 마지막으로 물은 뒤 그린 장수와 걸린 시간. 그림이 밀리는 Mac에서 덜 그리게 하는 데 쓴다.
    private let tally = OSAllocatedUnfairLock(initialState: (frames: 0, seconds: 0.0, drawn: 0))
    // drawn은 아주 느린 프레임까지 센 장수다. 0이면 그리기가 멈춘 것이다.
    func rate() -> (frames: Int, seconds: Double, drawn: Int) {
        tally.withLock { tally in
            let now = tally
            tally = (0, 0, 0)
            return now
        }
    }

    func step(_ dt: Float) { turnstile.withLockUnchecked { advance(dt) } }
    private func advance(_ dt: Float) {
        let input = inbox.withLockUnchecked { box -> Inbox in
            let now = box
            box.drag = .zero
            box.zoom = 0
            box.leap = false
            box.folks = nil
            box.orders = []
            return now
        }
        clock += Double(dt)
        frames += 1
        take(input)
        shine(dt)
        pose(dt)
        play(dt, input)
        if !calm { live(dt) } else { settle(dt) }
        separate(dt)
        dine(dt, input)
        change(dt)
        frame(dt, input)
        show(dt, input)
        nest.step(dt, clock: clock, calm: calm, away: blocking, sparks: sparks)
        peek(dt)
        goods.step(clock, dt: dt, lens: lens(input), home: indoors, shut: clearing.stand, hover: hovered, names: order.compactMap { residents[$0]?.label }.filter { !$0.isNull }.map { $0.insetBy(dx: 5, dy: 3) }, covers: input.covers, calm: calm)
        photo.step(dt, away: stage > 0.1 || shoot?.crammed == true || tucked, near: shoot == nil && !indoors && hero.map { simd_length($0.at - VillagePhoto.stand) < 64 } ?? false, hovered: hovered == VillagePhoto.id, lens: lens(input), covers: input.covers, names: order.compactMap { residents[$0]?.label }.filter { !$0.isNull }, calm: calm)
        scenery.step(calm ? 0 : phase + clock, clearing)
        life.step(phase + clock, dt: dt, eye: eye, hero: hero?.at ?? V3(0, -999, 0), home: homely)
        if !calm { sky.step(dt) }
        sparks.step(dt, facing: facing)
        publish(input)
    }

    private var calm = false
    private var plated = false
    private var hero: VillageActor? { current.flatMap { residents[$0]?.actor } }

    // MARK: 받은 것 펼치기

    private func take(_ input: Inbox) {
        if input.calm != calm || frames == 1 {
            calm = input.calm
            scenery.shade.breeze(calm ? 0 : 1)
            lightAge = 99
            if calm { for id in order where id != current { ground(residents[id]) } }
        }
        if input.plated != plated {
            plated = input.plated
            for resident in residents.values { resident.actor.tag.write(resident.folk.name, solid: plated) }
        }
        if input.hour != hourOverride { hourOverride = input.hour; lightAge = 99 }
        if input.look != look { weather(input.look) }
        if input.shadow != shadow { shadow = input.shadow; sun.resolution(shadow) }
        if let folks = input.folks { gather(folks) }
        if input.egg != nest.folk, !taken { nestle(input.egg) }
        if input.current != current { crown(input.current) }
        for order in input.orders {
            switch order {
            case .greet(let id): greet(id)
            case .eat(let node): serve(node, input)
            case .refuse: refuseUntil = clock + 1.2
            case .wear(let wears, let model, let change): dress(wears, model, change)
            case .cast(let id, let key, let stance, let cast): arrive(id, key, stance, cast)
            case .route(let id, let route): residents[id]?.mind.receive(route, now: clock)
            case .paint(let paint): if paint.look == look { scenery.swap(paint) }
            case .sign(let sign): nest.wear(sign)
            case .look: (looking, lookSpeed) = (true, 0)
            case .photo: call()
            case .scatter: scatter()
            case .shutter(let idle, let hover): photo.label.write(idle: idle, hover: hover)
            case .furnish(let next): goods.furnish(next)
            case .label(let signs, let none): goods.write(signs, none: none)
            case .laptop(let laptop): goods.place(laptop)
            }
        }
    }

    // MARK: 시각과 날씨

    private var look: VillageLook
    private var shadow: Int
    private var hourOverride: Float?
    private var hour: Float = 12
    private var light = VillageLight.at(hour: 12, look: .clear)
    private var goal = VillageLight.at(hour: 12, look: .clear)
    private var lightAge: Float = 99
    private var lit = false
    // 펫들이 자는 시간(PetStore.sleepIsNight와 같다).
    private var night: Bool { hour >= 23 || hour < 6 }

    private static func localHour() -> Float {
        let now = Calendar.current.dateComponents([.hour, .minute, .second], from: Date())
        return Float(now.hour ?? 12) + Float(now.minute ?? 0) / 60 + Float(now.second ?? 0) / 3600
    }

    private func shine(_ dt: Float) {
        lightAge += dt
        if lightAge > 2 {
            lightAge = 0
            hour = hourOverride ?? Self.localHour()
            goal = VillageLight.at(hour: hour, look: look)
            if light == goal, lit { life.set(hour: hour, look: look, calm: calm, light: light) }
        }
        guard !lit || light != goal else { return }
        // 날씨가 바뀌면 몇 초에 걸쳐 빛이 옮겨 간다.
        light = lit ? VillageLight.mix(light, goal, 1 - exp(-dt / 0.9)) : goal
        if light.near(goal) { light = goal }
        lit = true
        let toward = VillageLight.direction(hour: hour)
        sun.apply(light, toward: toward)
        studio.apply(light, home: homely)
        scenery.apply(light, toward: toward)
        sky.apply(light, hour: hour)
        nest.shine(light.tint)
        for resident in residents.values { resident.actor.tag.shine(light.tint) }
        scene.fogColor = VillageLight.color(light.horizon)
        life.set(hour: hour, look: look, calm: calm, light: light)
    }

    // 주인공이 큰 집 안에 있는지와, 펫이 방의 불빛을 받는 정도. 문턱에서 오락가락하지 않게 나갈 때는 다 나간 뒤에 바꾼다.
    private var indoors = false
    private var homely: Float = 0
    private func enter(_ dt: Float) {
        let at = hero.map { $0.at - VillageHome.center } ?? V3(0, 0, 999), room = VillageHome.room, more: Float = indoors ? 10 : 2
        indoors = abs(at.x) < room.x + 2 && at.z > -room.y - 2 && at.z < room.y + more && at.y + VillageHome.center.y < VillageHome.ceiling(at + VillageHome.center)
        let goal: Float = indoors ? 1 : 0, next = dt == 0 || calm ? goal : homely + max(-dt / 0.4, min(dt / 0.4, goal - homely))
        guard next != homely else { return }
        homely = next
        studio.apply(light, home: homely)
    }

    // 날씨가 바뀌면 땅과 나무를 뒤에서 새로 칠해 두었다가 한꺼번에 바꾼다.
    private func weather(_ next: VillageLook) {
        look = next
        lightAge = 99
        DispatchQueue.global(qos: .userInitiated).async { [weak self, scenery] in
            let paint = scenery.repainted(next)
            self?.post(.paint(paint))
        }
    }

    // MARK: 마을 식구

    private final class Resident {
        var folk: VillageFolk
        let actor: VillageActor
        let mind: VillageMind
        var near = false
        var visible = true
        var far: Float = 0
        // 집이나 언덕에 가렸는지, 이름표가 다른 이름과 겹쳐 물러나 있는지, 이름표가 화면에 놓인 자리.
        var hidden = false
        var crowded = false
        var label = CGRect.null
        var breathAt: Double
        var stepAt: Double = 0
        var wasWet = false
        // 지난번에 앉거나 자고 있었으면 그 몸이 오는 대로 바꿀 자세.
        var pending: Stance?
        // 물에서 나온 뒤 이때까지 몸을 털 틈을 본다.
        var dripUntil: Double = 0
        // 하늘이나 지붕 위에서 내려앉으러 가는 자리(ferry).
        var haven: V2?

        init(_ folk: VillageFolk, _ actor: VillageActor, _ mind: VillageMind, breathAt: Double) {
            self.folk = folk
            self.actor = actor
            self.mind = mind
            self.breathAt = breathAt
        }
    }
    private var folks: [UUID: VillageFolk] = [:]
    private var residents: [UUID: Resident] = [:]
    // 늘 같은 순서로 돈다.
    private var order: [UUID] = []
    private var current: UUID?
    private var place: Place?
    // 지난번에 창을 닫을 때 이웃이 있던 자리. 처음 들어올 때 한 번만 쓴다.
    private var spots: [UUID: Place.Spot] = [:]

    // 창을 닫는다. 다시 열 때 이어질 자리를 모두 적는다. 이 뒤로는 움직이지 않는다.
    func depart() -> Place? {
        turnstile.withLockUnchecked {
            // 단체 사진을 찍던 참이면 마치고, 카메라를 주인공 뒤로 돌려놓는다.
            if shoot != nil || stage > 0 {
                scatter()
                (stage, cut) = (0, true)
                advance(0)
            }
            guard var place = lastPlace else { return nil }
            place.clock = phase + clock
            for (id, resident) in residents {
                if id == place.id { place.stance = resident.actor.stance } else { place.others[id] = .init(at: resident.actor.at, yaw: resident.actor.yaw, stance: resident.actor.stance) }
            }
            return place
        }
    }
    // 그림으로 남기기 전에 이름표를 모두 걷는다(VillageGlimpse).
    func bare() {
        turnstile.withLockUnchecked {
            for resident in residents.values { resident.actor.tag.node.isHidden = true }
            for node in [nest.sign, photo.label.node] { node.isHidden = true }
            goods.bare()
            SCNTransaction.flush()
        }
    }

    // 부른 몸이 다 올 때까지는 움직임을 줄였어도 쉬지 않는다. 모르는 모델은 오지 않으므로 이때까지만 기다린다.
    private var waitUntil: Double = 0
    private var waiting: Bool { nest.waiting || clock < waitUntil && folks.values.contains { folk in residents[folk.id].map { !$0.folk.looksLike(folk) || $0.pending != nil } ?? true } }

    private static func key(_ folk: VillageFolk) -> String { VillageCaster.key(folk.modelID, folk.color, folk.rare) }

    // 있어야 할 식구를 맞춘다. 떠난 펫은 빼고, 새 펫과 모습이 바뀐 펫은 몸을 부른다. 몸이 다 구워지면 arrive로 들어온다.
    private func gather(_ next: [VillageFolk]) {
        let old = folks
        folks = Dictionary(next.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        for id in order where folks[id] == nil { leave(id) }
        for folk in next {
            if let resident = residents[folk.id], resident.folk.looksLike(folk) {
                resident.folk = folk
                resident.actor.folk = folk
                resident.actor.tag.write(folk.name, solid: plated)
                resident.actor.crack(folk.cracks)
            } else if old[folk.id].map({ $0.looksLike(folk) }) != true {
                need(folk, .stand)
                waitUntil = clock + 10
            }
        }
        caster.trim(keeping: next + [nest.folk].compactMap { $0 })
    }

    private func leave(_ id: UUID) {
        guard let resident = residents.removeValue(forKey: id) else { return }
        // 걸친 것은 몸이 장면에 있는 동안 먼저 뗀다. 몸을 뗀 뒤에 새 몸으로 옮기면 SceneKit이 미뤄 둔 일과 순서가 뒤바뀐다(EOLLA-325).
        if id == current { for wear in wardrobe.wears { wear.node.removeFromParentNode() }; finish() }
        order.removeAll { $0 == id }
        for node in [resident.actor.node, resident.actor.blob, resident.actor.tag.node] { node.removeFromParentNode() }
    }

    // 몸을 구워 달라고 한다. 털색을 푸는 일이 메인 스레드의 것이라 메인을 거친다.
    private func need(_ folk: VillageFolk, _ stance: Stance) {
        let id = folk.id, key = Self.key(folk)
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                guard let model = VillageCaster.model(folk, stance) else { return }
                self.caster.load(model, color: folk.color, rare: folk.rare) { [weak self] cast in self?.post(.cast(id, key: key, stance, cast)) }
            }
        }
    }

    // 구운 몸이 왔다. 선 몸이면 마을에 들어오고, 앉거나 자는 몸이면 갈아 끼울 수 있게 건넨다.
    private func arrive(_ id: UUID, _ key: String, _ stance: Stance, _ cast: VillageCast) {
        if folks[id] == nil, let egg = nest.folk, egg.id == id, Self.key(egg) == key {
            // 분수 위의 새 알이다. 보고 있는 동안 왔으면 별이 퍼지며 나타난다.
            nest.sit(cast, fresh: settled && !calm)
            if settled, !calm { sparks.burst(at: nest.middle, scale: VillageSize.base) }
            return
        }
        guard let folk = folks[id], Self.key(folk) == key else { return }
        if let resident = residents[id], resident.folk.looksLike(folk) {
            resident.actor.give(cast, for: stance)
            if resident.pending == stance {
                resident.pending = nil
                if id != current || idle > 5 { resident.actor.turn(to: stance, quietly: true) }
                if id != current, resident.mind.lying(night) == nil { resident.mind.resume(clock, as: stance) }
            }
            if id == current { attach() }
            return
        }
        guard stance == .stand else { return }
        let before = residents[id]?.actor, mine = id == current
        leave(id)
        let actor = VillageActor(folk, cast: cast, blob: blob, tag: VillageTag(folk.name, solid: plated, font: font))
        actor.wants = { [weak self, weak actor] stance in
            guard let self, let folk = actor?.folk else { return }
            self.need(folk, stance)
        }
        actor.crack(folk.cracks)
        actor.tag.shine(light.tint)
        let mind = VillageMind(actor)
        residents[id] = Resident(folk, actor, mind, breathAt: clock + Double(id.uuid.7 % 24) / 10)
        order.append(id)
        for node in [actor.node, actor.blob, actor.tag.node] { people.addChildNode(node) }
        if let before {
            // 깨어났거나 자랐다. 있던 자리에서 별이 퍼지며 새 모습이 나타난다.
            actor.put(before.at, yaw: before.yaw, grid: paths.grid, keeps: before.lofty)
            mind.resume(clock)
            if !calm {
                actor.appear()
                sparks.burst(at: before.at + V3(0, actor.height * 0.5, 0), scale: actor.trim)
            }
            actor.happyUntil = clock + 1.6
        } else if mine, nest.holds(id) {
            hop(actor)
        } else if mine {
            // 처음에는 카메라와 같은 쪽을 보고 선다.
            actor.put(place?.at ?? VillagePlan.spawn, yaw: place.flatMap { $0.id == id ? $0.yaw : nil } ?? turn + .pi - 0.5, grid: paths.grid, keeps: place.map { $0.id == id && $0.lofty == true } ?? false)
            if let place, place.id == id { lull(residents[id], place.stance) }
            place = nil
            (glideAge, cut) = (9, true)
        } else if let spot = spots.removeValue(forKey: id), !settled {
            actor.put(spot.at, yaw: spot.yaw, grid: paths.grid)
            mind.resume(clock)
            lull(residents[id], spot.stance)
        } else {
            // 처음에 다 같이 들어오는 식구는 이미 살고 있던 것처럼 보이고, 나중에 온 식구는 주인공 앞에 폴짝 나타난다.
            mind.settle(around(0), late: settled, few: folks.count < 5)
            // 불가에 둘러앉은 채로 보이게 앉은 몸이 올 때까지 기다린다.
            if let stance = mind.lying(night) { lull(residents[id], stance) }
            if settled, !calm { actor.appear() }
        }
        if mine { attach() }
        // 사진을 찍는 도중에 자랐거나 새로 왔으면 자리를 다시 잡는다.
        if shoot != nil { call() }
    }

    // 지난번처럼 앉거나 눕힌다. 그 몸이 아직 없으면 올 때까지 기다린다(waiting).
    private func lull(_ resident: Resident?, _ stance: Stance) {
        guard let resident, stance != .stand, resident.actor.gait != .egg, resident.actor.wet < 0.5 else { return }
        resident.pending = stance
        // 주인공은 손을 떼고 한참 지난 것으로 친다. 그래야 앉은 채로 이어진다.
        if resident.folk.id == current { idle = 80 }
        need(resident.folk, stance)
    }

    // 주인공이 바뀌었다. 몸은 그대로 두고 조종만 옮겨 간다. 카메라가 새 주인공에게 미끄러져 간다.
    private func crown(_ id: UUID?) {
        scatter()
        let before = current
        current = id
        dish?.node.removeFromParentNode()
        (dish, tray) = (nil, nil)
        (changing, showUntil) = (nil, 0)
        undress()
        if let before, let resident = residents[before] {
            resident.actor.bow = 0
            resident.actor.shake = 0
            resident.mind.resume(clock)
            // 하늘에 있던 새는 스스로 날아 내려온다(ferry). 움직임을 줄였으면 바로 땅에 세운다.
            if calm { ground(resident) }
        }
        guard let id, let resident = residents[id] else { return }
        resident.actor.happyUntil = clock + 1.4
        resident.actor.gaze = nil
        resident.actor.glance = .zero
        resident.actor.bow = 0
        if resident.actor.stance != .stand { resident.actor.turn(to: .stand) }
        if !calm { resident.actor.bounce(0.8) }
        hold = 0
        idle = 0
        // 멀리 있는 펫에게는 조금 더 천천히 간다.
        (spotBefore, wantBefore) = (nil, nil)
        if before != nil { (glideFrom, glideAge, glideTime, cut) = (focus, calm ? 9 : 0, 0.95 + min(0.8, simd_length(aim(resident.actor) - focus) / 320), calm) }
    }

    // MARK: 분수 위의 새 알

    // 받아 간 알은 몸이 마을에 들어올 때까지 분수 위에 그대로 둔다. 거기서 뛰어내리게 한다(hop).
    private var taken: Bool { nest.folk.map { folks[$0.id] != nil } ?? false }
    private var offered: Bool { nest.ready && !taken }
    // 새 알이 주인공 앞을 가리는지와, 화면 밖이면 어느 쪽인지, 그 이름표가 놓인 자리.
    private var blocking = false
    private var side = 0
    private var signed = CGRect.null

    // 알이 왔거나 지나갔다.
    private func nestle(_ next: VillageFolk?) {
        nest.expect(next)
        if let next { need(next, .stand) }
    }

    // 받은 알이 분수에서 뛰어내려 지금 펫이 된다. 카메라가 건너오는 동안 잠깐 기다렸다가 뛴다.
    private func hop(_ actor: VillageActor) {
        let middle = V2(VillagePlan.fountain.x, VillagePlan.fountain.z), out = V2(focus.x, focus.z) - middle, toward = simd_length(out) > 1 ? atan2(out.x, out.y) : 0
        // 카메라가 있던 쪽으로 내려서되, 다른 펫과 겹치거나 카메라 앞에 다른 펫이 서는 자리는 피한다.
        let back = V2(sin(turn), cos(turn)) * 60, others = order.compactMap { residents[$0]?.actor }.filter { $0 !== actor }
        func room(_ spot: V2) -> Float {
            others.map { other in
                let gap = V2(other.at.x, other.at.z) - spot, along = min(1, max(0, simd_dot(gap, back) / simd_dot(back, back)))
                return simd_length(gap - back * along) - other.reach
            }.min() ?? 99
        }
        let spots = ([0, 0.5, -0.5, 0.9, -0.9, 1.3, -1.3, 1.8, -1.8] as [Float]).map { middle + V2(sin(toward + $0), cos(toward + $0)) * 40 }
        let spot = spots.first { room($0) > 14 } ?? spots.max { room($0) < room($1) } ?? middle
        actor.put(V3(spot.x, VillagePlan.fountain.y, spot.y), yaw: 0, grid: paths.grid)
        (spotBefore, wantBefore) = (nil, nil)
        if calm {
            nest.leave(after: -1)
            (glideAge, cut) = (9, true)
            return
        }
        (glideFrom, glideAge, glideTime, cut) = (focus, 0, 0.95 + min(0.8, simd_length(VillageNest.seat - focus) / 320), false)
        let wait = glideTime * 0.55
        actor.dive(from: VillageNest.seat, after: wait)
        actor.happyUntil = clock + Double(wait) + 2
        nest.leave(after: wait)
    }

    private func greet(_ id: UUID) {
        guard let resident = residents[id] else { return }
        let actor = resident.actor
        if actor.stance != .stand, resident.mind.seat == nil { actor.turn(to: .stand) }
        // 사진을 찍는 중이면 제자리에서 뛴다.
        if id == current { idle = 0 } else if resident.mind.seat == nil { resident.mind.resume(clock) }
        actor.happyUntil = clock + 1.6
        if calm { return }
        actor.bounce()
        for index in 0..<(actor.gait == .egg ? 0 : 2) {
            let trim = actor.trim
            sparks.emit(.heart, at: actor.at + V3(0, actor.crown, 0) + V3(Float(index) * 5 - 2.5, 3 + Float(index) * 2, 0) * trim, speed: V3(Float(index) * 3 - 1.5, 13, 0) * trim, size: (4.4 - Float(index) * 1.2) * trim, life: 1.15 + Float(index) * 0.15)
        }
    }

    // MARK: 걸친 것

    private var wardrobe: (wears: [Wear], model: String) = ([], "")
    // 갈아입는 중. 구름이 몸을 덮었을 때(veiled) 옷을 바꾸고, 그 전까지는 앞의 옷을 입고 있다.
    private var changing: (wears: [Wear], model: String, change: Change, age: Float)?
    private static let changeTime: (cloud: Float, veiled: Float, stars: Float, over: Float) = (0.03, 0.17, 0.32, 0.8)

    private func dress(_ wears: [Wear], _ model: String, _ change: Change?) {
        changing = nil
        guard let change, let hero, hero.folk.modelID == model, hero.gait != .egg else { clothe(wears, model); return }
        // 앉거나 자던 펫은 일어나서 입는다.
        if hero.stance != .stand { hero.turn(to: .stand) }
        idle = 0
        hero.happyUntil = max(hero.happyUntil, clock + (change == .on ? 2.2 : 0.9))
        if change == .on { showUntil = clock + 2.4 }
        guard !calm, hero.grown >= 1, !hero.diving else { clothe(wears, model); return }
        changing = (wears, model, change, 0)
        hero.whirl(change == .off ? nil : VillageActor.wrap(turn - hero.yaw) < 0 ? -1 : 1)
    }
    private func clothe(_ wears: [Wear], _ model: String) {
        undress()
        wardrobe = (wears, model)
        attach()
    }
    // 새 옷을 입고 이쪽을 보고 서 있는 때까지. 그새 걸으면 바로 그만둔다.
    private var showUntil: Double = 0
    // 폴짝 뛰어 한 바퀴 도는 사이 구름이 몸을 덮고, 흩어지면 새 옷을 입고 이쪽을 보고 있다. 벗을 때는 돌지 않고 구름도 적다.
    private func change(_ dt: Float) {
        guard let now = changing, let hero else { return }
        let age = now.age + dt, on = now.change == .on, time = Self.changeTime
        changing?.age = age
        func passes(_ moment: Float) -> Bool { now.age < moment && age >= moment }
        if passes(time.cloud) { sparks.cloud(at: hero.at + V3(0, hero.crown * 0.52, 0), half: V2(max(hero.girth, hero.reach * 0.72), hero.crown * 0.54), ahead: hero.bulk * 1.12, eye: eye, count: on ? 20 : 12) }
        if passes(time.veiled) { clothe(now.wears, now.model) }
        if on, passes(time.stars) { sparks.burst(at: hero.at + V3(0, hero.crown * 0.96, 0), count: 9, reach: 20 + hero.reach * 0.6, scale: hero.trim) }
        if age > time.over { changing = nil }
    }
    // 연출이 덜 끝났으면 남은 옷을 버리지 않고 바로 입힌 것으로 친다. 몸이 바뀌면 새 몸에 붙는다(attach).
    private func finish() {
        guard let now = changing else { return }
        changing = nil
        if now.age < Self.changeTime.veiled { wardrobe = (now.wears, now.model) }
    }
    private func undress() {
        for wear in wardrobe.wears { wear.node.removeFromParentNode() }
        wardrobe = ([], "")
    }
    // 그 자세의 몸이 있으면 바로 붙이고, 아직 없으면 몸이 올 때 붙인다. 자라서 몸이 바뀌면 새 몸에 맞춘 옷이 올 때까지 기다린다.
    private func attach() {
        guard let hero, hero.folk.modelID == wardrobe.model else { return }
        for wear in wardrobe.wears {
            guard let part = hero.part(wear.part, wear.stance), wear.node.parent !== part else { continue }
            wear.node.removeFromParentNode()
            part.addChildNode(wear.node)
        }
    }

    // MARK: 먹기

    // 배불러서 고개를 젓는 동안.
    private var refuseUntil: Double = 0
    // 앞에 놓인 음식. 나타나서 세 번에 나눠 줄어든다.
    private var dish: (node: SCNNode, at: V3, age: Float, crumbs: Int)?
    private static let dining: Float = 3.7
    // 날고 있어 아직 차리지 못한 음식. 내려앉으면 차리고, 이때까지 내려앉지 않으면 거둔다.
    private var tray: (node: SCNNode, until: Double)?

    private func serve(_ node: SCNNode, _ input: Inbox) {
        dish?.node.removeFromParentNode()
        (dish, tray) = (nil, nil)
        guard let hero, hero.gait != .egg, hero.wet < 0.5 else { return }
        if hero.flying {
            tray = (node, clock + 14)
            hero.land()
            return
        }
        hero.turn(to: .stand)
        idle = 0
        let yaw = seating(hero, node, input)
        dish = (node, ahead(hero, yaw).at, 0, 0)
        node.simdOrientation = simd_quatf(angle: yaw, axis: V3(0, 1, 0))
        node.simdScale = V3(repeating: 0.01)
        people.addChildNode(node)
    }

    // 이쪽을 보고 섰을 때의 코앞. 낭떠러지나 벽이면(open이 아니면) 발밑 높이에 둔다.
    private func ahead(_ hero: VillageActor, _ yaw: Float) -> (at: V3, open: Bool) {
        let out = V2(sin(yaw), cos(yaw)) * (hero.snout + 3 * hero.trim), x = hero.at.x + out.x, z = hero.at.z + out.y, floor = level(hero, x, z), open = abs(floor - hero.at.y) < 6
        return (V3(x, open ? floor : hero.at.y, z), open)
    }

    // 그 자리의 바닥. 지붕 위에 앉은 새에게는 지붕이다.
    private func level(_ actor: VillageActor, _ x: Float, _ z: Float) -> Float { (actor.roosting ? paths.grid.crest(x, z) : nil) ?? paths.grid.floor(x, z) }

    // 어느 쪽을 보고 먹을지. 카메라를 보고 있으면 음식이 창 아래로 잘리고, 등지고 있으면 제 몸에 가린다. 음식이 다 보이는 쪽 가운데 가장 덜 돌아서는 쪽을 고른다. 이미 잘 보이면 돌지 않는다.
    private func seating(_ hero: VillageActor, _ node: SCNNode, _ input: Inbox) -> Float {
        // 사진을 찍는 동안에는 카메라가 멀리 있어 앞에 놓아도 보인다.
        guard shoot == nil, stage < 0.05 else { return hero.yaw }
        let lens = lens(input), box = node.boundingBox, size = 1.4 * hero.scale, window = CGRect(x: 0, y: 0, width: CGFloat(input.size.x), height: CGFloat(input.size.y)).insetBy(dx: 16, dy: 24)
        // 음식이 화면에 보이는 만큼(1이면 다 보인다).
        func shown(_ yaw: Float) -> Float {
            let place = ahead(hero, yaw), turned = simd_quatf(angle: yaw, axis: V3(0, 1, 0))
            guard place.open, paths.grid.water(place.at.x, place.at.z).map({ $0 > place.at.y + 0.5 }) != true, cos(yaw - turn) > -0.4 else { return 0 }
            var rect = CGRect.null
            for x in [box.min.x, box.max.x] { for y in [box.min.y, box.max.y] { for z in [box.min.z, box.max.z] {
                let spot = lens.spot(place.at + turned.act(V3(Float(x), Float(y), Float(z)) * size))
                guard spot.depth > 1 else { return 0 }
                rect = rect.union(CGRect(x: CGFloat(spot.at.x), y: CGFloat(spot.at.y), width: 0.01, height: 0.01))
            } } }
            func area(_ part: CGRect) -> CGFloat { part.isNull ? 0 : part.width * part.height }
            let seen = rect.intersection(window)
            return Float((area(seen) - input.covers.reduce(0) { $0 + area($1.intersection(seen)) }) / max(0.0001, area(rect)))
        }
        var best = (yaw: hero.yaw, score: shown(hero.yaw))
        for step in 1...12 {
            for way in [Float(1), -1] {
                let yaw = VillageActor.wrap(hero.yaw + way * Float(step) * .pi / 12), score = shown(yaw) - 0.01 * Float(step)
                if score > best.score { best = (yaw, score) }
            }
        }
        return best.yaw
    }

    // 음식이 있는 쪽. 먹을 만큼 떨어져 있지 않고 발밑에 있으면 없다.
    private var table: Float? {
        guard let dish, let hero else { return nil }
        let way = V2(dish.at.x - hero.at.x, dish.at.z - hero.at.z)
        return simd_length(way) > hero.snout * 0.6 ? atan2(way.x, way.y) : nil
    }

    private func dine(_ dt: Float, _ input: Inbox) {
        if let late = tray { if clock > late.until { tray = nil } else if hero?.aloft == false { serve(late.node, input) } }
        guard var meal = dish, let hero else { return }
        meal.age += dt
        let away = simd_length(V2(meal.at.x - hero.at.x, meal.at.z - hero.at.z)) > hero.snout + 13 * max(0.6, hero.trim)
        // 다 돌아선 뒤에 먹기 시작한다.
        if hold == 0, shoot == nil, !away, meal.age > 0.5, meal.age - dt < 0.51, let table, abs(VillageActor.wrap(table - hero.yaw)) > 0.2 { meal.age = 0.5 }
        if meal.age > Self.dining || (away && meal.age < Self.dining - 0.3) { meal.age = max(meal.age, Self.dining - 0.3) }
        let t = meal.age, drop = 1 - VillageActor.ease(t / 0.3), chew = t > 0.6 && t < Self.dining - 0.5 && !away
        // 세 번 베어 먹는다.
        let bites = floor(max(0, min(2.99, (t - 0.6) / 0.86))), size = VillageActor.ease(t / 0.22) * (1 - bites * 0.24) * (1 - VillageActor.ease((t - Self.dining + 0.3) / 0.3))
        meal.node.simdPosition = meal.at + V3(0, drop * 9 * hero.trim, 0)
        meal.node.simdScale = V3(repeating: max(0.01, size * 1.4 * hero.scale))
        hero.bow = chew ? 0.72 + 0.28 * sin(t * 15) : 0
        if chew, Int(t / 0.3) > meal.crumbs, !calm {
            meal.crumbs = Int(t / 0.3)
            let side = Float(meal.crumbs % 3 - 1)
            sparks.emit(.dust, at: meal.at + V3(0, 3, 0) * hero.trim, speed: V3(side * 7, 14, 4 - side * 3) * hero.trim, size: 1.1 * hero.trim, life: 0.5, pull: 60 * hero.trim)
        }
        if t >= Self.dining {
            hero.bow = 0
            meal.node.removeFromParentNode()
            dish = nil
            if !away {
                hero.happyUntil = clock + 1.8
                if !calm { sparks.emit(.heart, at: hero.at + V3(0, hero.crown + 3 * hero.trim, 0), speed: V3(0, 12, 0) * hero.trim, size: 4.4 * hero.trim, life: 1.2) }
            }
        } else {
            dish = meal
        }
    }

    // MARK: 주인공

    // 방향키를 누르고 있은 시간과 손을 뗀 뒤의 시간.
    private var hold: Float = 0
    private var idle: Float = 0
    // 스페이스를 누른 뒤 뛰기를 기다리는 남은 시간과, 발이 땅에 닿아 있던 시간. 내려앉기 바로 전에 눌러도 뛰고, 누르고 있으면 닿을 때마다 다시 뛴다.
    private var eager: Float = 0
    private var landed: Float = 0
    private var glanceAt: Double = 0

    private func play(_ dt: Float, _ input: Inbox) {
        guard let current, let resident = residents[current] else { return }
        let hero = resident.actor, grid = paths.grid
        var way = V2.zero
        // 카메라가 보는 쪽이 앞이다.
        if simd_length(input.way) > 0.05 {
            let ahead = V2(-sin(turn), -cos(turn)), right = V2(cos(turn), -sin(turn))
            way = right * input.way.x + ahead * input.way.y
            way /= max(1, simd_length(way))
            if resident.folk.hatching { way = .zero }
        }
        let going = way != .zero
        hold = going ? hold + dt : 0
        idle = going ? 0 : idle + dt
        if going {
            showUntil = 0
            if hero.stance != .stand { hero.turn(to: .stand) }
            hero.gaze = nil
            hero.glance = .zero
        }
        // 사진을 찍는 동안에는 저절로 제자리로 간다. 제자리에서 뛰는 것은 되고, 걸으면 사진이 끝나 모두 흩어진다.
        if going { scatter() }
        if shoot != nil, resident.mind.seat != nil || calm {
            // 하늘에 있던 새는 먼저 제자리로 날아 내린다.
            if ferry(resident, dt) { idle = 0; traces(resident, dt); return }
            hero.alight(grid)
            let up = hero.aloft
            spring(resident, input, dt)
            if calm {
                hero.move(.zero, 0, swim: 0, dt: dt, grid: grid, quick: false)
                hero.gaze = eye
            } else { resident.mind.tick(around(dt)) }
            if up, !hero.aloft { touch(hero) }
            idle = 0
            traces(resident, dt)
            return
        }
        // 앉은 몸을 아직 펴지 못했으면 다음 프레임에 간다.
        let diving = hero.diving
        let up = hero.aloft
        spring(resident, input, dt)
        hero.drive(hero.stance == .stand ? way : .zero, hold: hold, fast: input.fast, up: input.jump, lid: indoors ? lid(hero) : .infinity, dt: dt, grid: grid)
        if up, !hero.aloft { touch(hero) }
        if diving, !hero.diving { sparks.burst(at: hero.at + V3(0, 3, 0), count: 10, reach: 20, scale: VillageSize.base) }
        hero.shake = resident.folk.hatching ? 1 : resident.folk.ready ? 0.34 : 0
        hero.cold = shivers(hero)
        hero.hot = look == .hot
        if !going { rest(hero, dt) }
        if clock < refuseUntil {
            hero.gaze = nil
            hero.glance = V3(0.06, sin(Float(refuseUntil - clock) * 12) * 0.38, 0)
        }
        traces(resident, dt)
    }

    // 스페이스를 누르면 뛴다. 앉아 있었으면 일어서서 뛴다. 새는 뛰어오른 채 한 번 더 누르거나 계속 누르고 있으면 날아오른다(VillageActor.beat). 사진을 찍는 동안에는 제자리에서 뛰기만 한다.
    private func spring(_ resident: Resident, _ input: Inbox, _ dt: Float) {
        let hero = resident.actor
        landed = hero.aloft ? 0 : landed + dt
        if shoot == nil, hero.beat(input.leap, held: input.jump) {
            eager = 0
            if input.leap || input.jump || input.fast { idle = 0 }
            return
        }
        eager = input.leap ? 0.16 : max(0, eager - dt)
        guard eager > 0 || input.jump && landed > 0.1, !resident.folk.hatching else { return }
        idle = 0
        guard hero.turn(to: .stand) else { return }
        // 큰 집 안에서는 머리가 들보에 닿지 않을 만큼만 뛴다.
        guard hero.leap(room: indoors ? VillageHome.tall - VillageHome.deck - hero.height - 2 : .infinity) else { return }
        eager = 0
        hero.gaze = nil
        hero.glance = .zero
        guard !calm else { return }
        if hero.wet > 0.5 { touch(hero) } else { puff(hero, count: 3) }
    }
    // 뛰었다가 내려앉은 자리의 먼지나 물보라.
    private func touch(_ hero: VillageActor) {
        guard !calm else { return }
        if hero.wet > 0.5 || paths.grid.water(hero.at.x, hero.at.z).map({ $0 > hero.at.y + 0.5 }) == true, let water = paths.grid.water(hero.at.x, hero.at.z) {
            sparks.splash(at: V3(hero.at.x, water, hero.at.z), size: min(1.5, 0.5 + hero.reach / 14))
        } else { puff(hero, count: 5) }
    }
    private func puff(_ hero: VillageActor, count: Int) {
        for index in 0..<count {
            let angle = Float(index) * 2 * .pi / Float(count) + hero.yaw, out = V2(sin(angle), cos(angle))
            sparks.emit(.dust, at: hero.at + V3(out.x * hero.girth, hero.trim, out.y * hero.girth), speed: V3(out.x * 11, 5, out.y * 11) * hero.trim, size: 1.7 * hero.trim, life: 0.4, pull: 14 * hero.trim)
        }
    }

    // 손을 떼면 이따금 둘러보다가 카메라를 돌아보고, 한참 있으면 앉고, 밤이면 잠든다. 잠깐 멈춘 것이면 보던 쪽을 그대로 본다.
    private func rest(_ hero: VillageActor, _ dt: Float) {
        guard dish == nil else {
            hero.gaze = dish?.at
            if let table { hero.face(table, dt: dt, rate: 5, quick: true) }
            return
        }
        if hero.stance == .sleep { return }
        // 새 옷을 이쪽으로 보여 준다. 조금 비스듬히 선다.
        if clock < showUntil {
            (hero.gaze, hero.glance) = (eye, .zero)
            hero.face(turn + (VillageActor.wrap(turn - hero.yaw) < 0 ? 0.3 : -0.3), dt: dt, rate: 9, quick: true)
            return
        }
        // 떠 있는 동안에는 앞을 본다.
        if hero.flying { (hero.gaze, hero.glance) = (nil, .zero); return }
        let ready = hero.still && hero.wet < 0.5
        if idle > 5, hero.stance == .stand {
            let side = VillageActor.wrap(turn - hero.yaw)
            if abs(side) > 0.5 { hero.face(turn - (side > 0 ? 0.32 : -0.32), dt: dt, rate: 3.4) }
        }
        // 알은 금이 간 앞쪽을 보일 뿐이다.
        if hero.gait == .egg { return }
        if clock > glanceAt {
            glanceAt = clock + .random(in: 1.4...4.2)
            hero.glance = idle > 2 && Float.random(in: 0...1) < 0.45 ? V3(.random(in: -0.1...0.12), .random(in: -0.6...0.6), .random(in: -0.13...0.13)) : .zero
            hero.gaze = hero.glance == .zero ? eye : nil
        }
        guard ready else { return }
        if night, idle > 75 { hero.turn(to: .sleep) } else if idle > 18, hero.stance == .stand { hero.turn(to: .sit) }
    }

    // 달리는 발밑의 먼지, 물에 들어갈 때와 헤엄칠 때의 물방울, 자는 숨.
    private func traces(_ resident: Resident, _ dt: Float) {
        guard !calm, resident.near, dt > 0, !resident.actor.away else { return }
        let actor = resident.actor, wet = actor.wet > 0.5
        if wet != resident.wasWet {
            resident.wasWet = wet
            resident.dripUntil = !wet && actor.gait == .paws && resident.folk.family != "turtle" ? clock + 4 : 0
            if wet, clock > 41, let water = paths.grid.water(actor.at.x, actor.at.z) { sparks.splash(at: V3(actor.at.x, water, actor.at.z), size: min(1.5, 0.5 + actor.reach / 14)) }
        }
        if clock > resident.stepAt {
            let back = actor.forward * -actor.reach * 0.7
            if wet, actor.speed > actor.pace.dash * 0.7, let water = paths.grid.water(actor.at.x, actor.at.z) {
                resident.stepAt = clock + 0.24
                for side in [Float(-1), 1] { sparks.emit(.drop, at: V3(actor.at.x + back.x, water, actor.at.z + back.y), speed: V3(back.x * 1.4 + actor.forward.y * side * 6 * actor.trim, 11 * actor.trim, back.y * 1.4 - actor.forward.x * side * 6 * actor.trim), size: actor.trim, life: 0.45, pull: 60 * actor.trim) }
            } else if !wet, !actor.aloft, actor.speed > min(30, actor.pace.run * 0.75) {
                // 아주 빨리 달리면 먼지가 더 자주 인다.
                resident.stepAt = clock + (actor.speed > actor.pace.run * 1.2 ? 0.08 : 0.15)
                sparks.emit(.dust, at: V3(actor.at.x + back.x, actor.at.y + actor.trim, actor.at.z + back.y), speed: V3(.random(in: -4...4), 6, .random(in: -4...4)) * actor.trim, size: 1.7 * actor.trim, life: 0.42, pull: 14 * actor.trim)
            }
        }
        // 뭍에 올라와 걸음을 멈추면 물기를 턴다.
        if clock < resident.dripUntil, clock > resident.dripUntil - 3.6, actor.speed < 6, actor.wet < 0.1, actor.stance == .stand {
            resident.dripUntil = 0
            actor.shakeOff()
        }
        if actor.shivering, clock > resident.stepAt {
            resident.stepAt = clock + 0.05
            let side: Float = Bool.random() ? 1 : -1, out = V2(actor.forward.y, -actor.forward.x) * side
            let along = actor.forward * Float.random(in: -actor.reach * 0.6...actor.reach * 0.5), up = Float.random(in: 6...16)
            sparks.emit(.drop, at: actor.at + V3(out.x * 2 * actor.trim + along.x, actor.height * 0.45, out.y * 2 * actor.trim + along.y), speed: V3(out.x * 20, up, out.y * 20) * actor.trim, size: 0.9 * actor.trim, life: 0.4, pull: 70 * actor.trim)
        }
        if actor.stance == .sleep, clock > resident.breathAt {
            resident.breathAt = clock + 2.5
            let nose = actor.forward * actor.reach * 0.5
            sparks.emit(.sleep, at: V3(actor.at.x + nose.x, actor.at.y + actor.crown + 1.5 * actor.trim, actor.at.z + nose.y), speed: V3(1.6, 4.6, 0) * actor.trim, size: 2.7 * actor.trim, life: 2.2)
        }
    }

    // MARK: 이웃

    private var settled: Bool { clock > 48 }

    private func around(_ dt: Float) -> VillageMind.Around {
        let center = hero?.at ?? focus
        return VillageMind.Around(now: clock, dt: dt, night: night, look: look, hearth: look.chilly ? hearth : nil, hero: hero, center: V2(center.x, center.z), eye: eye, wide: tan(Self.fov / 2) * aspect, others: order.compactMap { $0 == current ? nil : residents[$0]?.actor },
                                  apart: paths.span / sqrt(Float(max(9, folks.count))), paths: paths) { [weak self] id, from, to, swims in
            guard let self else { return }
            let room = residents[id]?.actor.girth ?? 0
            let whim = Int(from.x * 7 + from.y * 13 + to.x * 17 + to.y * 29)
            routes.async { [weak self] in
                guard let self else { return }
                post(.route(id, paths.way(from: from, to: to, swims: swims, whim: whim, room: room)))
            }
        }
    }

    // 추위를 타는지. 모닥불 곁에 있으면 춥지 않다.
    private func shivers(_ actor: VillageActor) -> Bool { look.chilly && !hearth.warms(V2(actor.at.x, actor.at.z)) }

    // 새가 내려앉을 가장 가까운 트인 풀밭. 다른 펫이 있는 자리는 피한다.
    private func haven(_ actor: VillageActor) -> V2 {
        let here = V2(actor.at.x, actor.at.z), others = order.compactMap { residents[$0]?.actor }.filter { $0 !== actor }
        func toll(_ spot: V2) -> Float { simd_length(spot - here) + (others.contains { simd_length(V2($0.at.x, $0.at.z) - spot) < $0.bulk + actor.bulk + 5 } ? 200 : 0) }
        return paths.skies.map { ($0, toll($0)) }.min { $0.1 < $1.1 }?.0 ?? V2(VillagePlan.spawn.x, VillagePlan.spawn.z)
    }
    // 움직임을 줄였을 때 하늘이나 지붕 위에 있던 이웃 새를 날아 내려오는 모습 없이 풀밭에 세운다.
    private func ground(_ resident: Resident?) {
        guard let resident, resident.actor.lofty else { return }
        let seat = resident.mind.seat, spot = seat?.at ?? haven(resident.actor)
        resident.actor.put(V3(spot.x, 0, spot.y), yaw: resident.actor.yaw, grid: paths.grid)
        if seat == nil { resident.mind.resume(clock) }
    }
    // 하늘이나 지붕 위에 있는 새를 땅으로 데려온다. 길은 땅에서만 찾으므로, 사진을 찍으려고 부르거나 주인공이 바뀌면 먼저 날아 내려온다. 이미 땅에 있으면 false다.
    private func ferry(_ resident: Resident, _ dt: Float) -> Bool {
        let actor = resident.actor
        guard actor.lofty else { resident.haven = nil; return false }
        actor.turn(to: .stand)
        (actor.gaze, actor.glance) = (nil, .zero)
        let spot = resident.mind.seat?.at ?? resident.haven ?? haven(actor)
        resident.haven = spot
        guard actor.wing(to: spot, dt, paths.grid) else { return true }
        touch(actor)
        // 내려앉은 자리에서 다시 길을 찾는다.
        if let seat = resident.mind.seat { resident.mind.summon(seat, around(0)) } else { resident.mind.resume(clock) }
        return true
    }

    private func live(_ dt: Float) {
        let world = around(dt)
        for id in order where id != current {
            guard let resident = residents[id] else { continue }
            let actor = resident.actor
            actor.cold = shivers(actor)
            actor.hot = look == .hot
            if !resident.mind.perched { actor.alight(paths.grid) }
            if id == hovered, actor.gait != .egg, actor.stance != .sleep, resident.mind.seat == nil { attend(actor, dt) } else if resident.mind.act == .fly || !ferry(resident, dt) { resident.mind.tick(world) }
            traces(resident, dt)
        }
    }

    // 커서를 올린 이웃은 걸음을 멈추고 이쪽을 본다. 돌아다니는 펫을 누르기 쉽게 한다.
    private func attend(_ actor: VillageActor, _ dt: Float) {
        actor.move(.zero, 0, swim: 0, dt: dt, grid: paths.grid, quick: false)
        actor.gaze = eye
        actor.glance = .zero
        actor.bow = 0
        actor.shut = false
        let side = VillageActor.wrap(turn - actor.yaw)
        if actor.stance == .stand, actor.wet < 0.5, abs(side) > 0.7 { actor.face(turn - (side > 0 ? 0.5 : -0.5), dt: dt, rate: 3.2) }
    }

    // 움직임을 줄였으면 이웃은 가만히 있는다. 걷던 펫은 멈춰 서고, 냄새를 맡던 펫은 고개를 든다.
    private func settle(_ dt: Float) {
        for id in order where id != current {
            guard let actor = residents[id]?.actor else { continue }
            actor.bow = 0
            actor.move(.zero, 0, swim: 0, dt: dt, grid: paths.grid, quick: false)
        }
    }

    // 펫끼리는 뚫고 지나가지 못한다(사용자 의견, 2026-12-29). 부딪치면 서로 밀려나되 무거운 쪽이 덜 밀리고, 앉거나 자는 펫은 거의 그 자리에 있어 걷던 쪽이 돌아간다. 한쪽이 벽에 막혔으면 다른 쪽이 마저 물러난다.
    private func separate(_ dt: Float) {
        guard dt > 0 else { return }
        let list = order.compactMap { residents[$0]?.actor }, hero = hero
        for i in list.indices {
            for k in (i + 1)..<list.count {
                let a = list[i], b = list[k]
                guard let bump = a.bumps(b) else { continue }
                // 겹친 채로 둘 다 앉거나 잠들었으면 천천히 떼어 놓는다.
                let settled = a.planted && b.planted
                // 달려와 부딪친 것은 바로 멈추고, 뛰어내려 깊이 겹친 것은 조금씩 밀어 튀지 않게 한다. 앉거나 누운 펫은 조금만 밀리고, 알은 데굴데굴 밀린다.
                let push = bump.way * min(bump.deep, (settled ? 9 : 60 + (a.speed + b.speed) * 1.2) * dt)
                // 가만히 서 있는 주인공도 지나가는 이웃에게 거의 밀리지 않는다. 손대지 않았는데 자리를 옮기지 않게 한다.
                func stays(_ one: VillageActor) -> Float { one.folk.isEgg ? 0.4 : 0.08 }
                func still(_ one: VillageActor) -> Bool { one === hero && idle > 0 && one.speed < 1 }
                let part = !settled && a.planted ? stays(a) : !settled && b.planted ? 1 - stays(b) : still(a) ? 0.08 : still(b) ? 0.92 : min(0.85, max(0.15, b.weight / (a.weight + b.weight)))
                let left = -push * part - a.budge(-push * part, paths.grid), right = push * (1 - part) - b.budge(push * (1 - part), paths.grid)
                if simd_length_squared(left) > 0.0001 { b.budge(-left, paths.grid) }
                if simd_length_squared(right) > 0.0001 { a.budge(-right, paths.grid) }
                // 똑바로 마주친 채 서로 밀고 있지 않게, 가던 쪽 옆으로 비켜 간다.
                a.pass(b, bump.way, dt, paths.grid)
                b.pass(a, -bump.way, dt, paths.grid)
                if a === hero { a.brake(-push, dt) } else if b === hero { b.brake(push, dt) }
            }
        }
    }

    // MARK: 단체 사진

    private struct Shoot {
        let guests: [VillagePhoto.Guest]
        let seats: [UUID: VillagePhoto.Seat]
        // 사진기가 선 자리까지 줄이 이어져 사진기를 치워 둬야 하는지.
        let crammed: Bool
        var age: Float = 0
        // 다 모였는지.
        var ready = false
        // 멀리 있어 가까운 데로 옮겨 놓은 펫과, 움직임을 줄였을 때 돌려보낼 자리.
        var moved = Set<UUID>()
        var before: [UUID: Place.Spot] = [:]
    }
    private var shoot: Shoot?
    // 찍는 자리로 옮겨 간 정도(0에서 1)와 그 자리. 끌고 확대한 만큼 orbit과 closer로 돌려 본다.
    private var stage: Float = 0
    private var view: (eye: V3, facing: simd_quatf, aspect: Float)?
    private var orbit = V2.zero
    private var closer: Float = 1
    // 찍고 흩어지는 동안 따라가는 카메라가 더 물러나 있는 정도(1에서 0). 작은 펫에게 바로 다가서면 곁에 있던 큰 이웃이 화면을 덮는다.
    private var party: Float = 0

    // 사진기를 눌렀다. 자리를 정해 모두 부른다. 움직임을 줄였으면 바로 그 자리에 세운다.
    private func call() {
        guard let current, let mine = residents[current], !mine.folk.hatching else { return }
        scatter()
        let list = order.compactMap { residents[$0] }.filter { !$0.folk.hatching }
        let guests = list.map { VillagePhoto.Guest(id: $0.folk.id, height: $0.actor.height, girth: $0.actor.girth, reach: $0.actor.reach, snout: $0.actor.snout, main: $0.folk.id == current, sits: $0.actor.gait != .egg) }
        let seats = VillagePhoto.seats(guests), stand = V2(VillagePhoto.stand.x, VillagePhoto.stand.z)
        var next = Shoot(guests: guests, seats: seats, crammed: guests.contains { guest in seats[guest.id].map { simd_length($0.at - stand) < guest.reach + 10 } ?? false })
        (orbit, closer, idle, looking) = (.zero, 1, 0, false)
        view = sight(next)
        let eye = view?.eye ?? eye, world = around(0)
        for resident in list {
            guard let seat = seats[resident.folk.id] else { continue }
            let actor = resident.actor, yaw = atan2(eye.x - seat.at.x, eye.z - seat.at.y)
            guard calm else { resident.mind.summon(.init(at: seat.at, yaw: yaw, sits: seat.sits), world); continue }
            next.before[resident.folk.id] = .init(at: actor.at, yaw: actor.yaw, stance: actor.stance)
            actor.put(V3(seat.at.x, 0, seat.at.y), yaw: yaw, grid: paths.grid)
            actor.turn(to: .stand, quietly: true)
        }
        if !calm { hasten(&next) }
        shoot = next
        announce(.gathering)
    }

    private func sight(_ shoot: Shoot) -> (eye: V3, facing: simd_quatf, aspect: Float) {
        let made = VillagePhoto.view(shoot.guests, shoot.seats, fov: Self.fov, aspect: aspect) { paths.grid.floor($0.x, $0.y) }
        return (made.eye, made.facing, aspect)
    }

    private func announce(_ shot: VillagePhoto.Shot) { board.withLockUnchecked { $0.onPhoto }?(shot) }

    private func pose(_ dt: Float) {
        let goal: Float = shoot == nil ? 0 : 1
        stage = calm || abs(goal - stage) < 0.001 ? goal : stage + max(-dt / 1.1, min(dt / 1.5, goal - stage))
        party = calm ? 0 : shoot == nil ? max(0, party - dt / (1.2 + 3.5 * crowd)) : max(party, stage)
        guard var now = shoot else { return }
        if let view, abs(view.aspect - aspect) > 0.01 { self.view = sight(now) }
        // 다 옮겨 갔으면 따라가는 카메라도 이쪽으로 돌려 둔다. 끝나고 돌아갈 때 크게 돌지 않는다.
        if stage == 1 { turn = VillageActor.wrap(VillagePhoto.turn + orbit.x) }
        now.age += dt
        if calm {
            for guest in now.guests {
                guard let actor = residents[guest.id]?.actor else { continue }
                actor.gaze = eye
                if now.seats[guest.id]?.sits == true, actor.stance == .stand, !actor.aloft { actor.turn(to: .sit, quietly: true) }
            }
        } else { hasten(&now) }
        if !now.ready, calm || now.age > VillagePhoto.patience || !now.guests.contains(where: { residents[$0.id].map { $0.mind.seat != nil && !$0.mind.seated } ?? false }) {
            now.ready = true
            announce(.ready)
            cheer(now)
        }
        shoot = now
    }

    // 다 모이면 같이 폴짝 뛴다.
    private func cheer(_ shoot: Shoot) {
        guard !calm else { return }
        for guest in shoot.guests {
            guard let resident = residents[guest.id], resident.mind.seated else { continue }
            resident.actor.happyUntil = clock + 1.8
            resident.actor.bounce(0.7)
        }
    }

    // 부를 때 멀리 있던 펫은 지금 화면과 찍는 화면에 모두 보이지 않는 가까운 풀밭으로 옮겨, 거기서 달려오게 한다. 섬 끝이나 바다에서 오면 한참 걸린다.
    private func hasten(_ now: inout Shoot) {
        guard let view else { return }
        let wide = tan(Self.fov / 2) * aspect
        // 그 자리에 선 펫이 화면에 들어오는지. 멀어서 몇 점밖에 안 되면 보이지 않는 셈이고, 카메라가 크게 옮겨 가는 동안에는 조금 더 커도 눈에 띄지 않는다.
        let speck: Float = stage > 0.2 && stage < 0.8 ? 0.055 : 0.022
        func seen(_ spot: V2, _ tall: Float, _ eye: V3, _ facing: simd_quatf) -> Bool {
            let local = facing.inverse.act(V3(spot.x, paths.grid.floor(spot.x, spot.y), spot.y) - eye)
            return local.z < 0 && abs(local.x) < -local.z * wide + tall && tall / max(1, -local.z) > speck
        }
        func shows(_ spot: V2, _ tall: Float) -> Bool { seen(spot, tall, eye, facing) || seen(spot, tall, view.eye, view.facing) }
        for guest in now.guests where !now.moved.contains(guest.id) {
            guard let resident = residents[guest.id], let seat = resident.mind.seat, !resident.mind.seated, !resident.actor.lofty else { continue }
            let at = V2(resident.actor.at.x, resident.actor.at.z), reach = resident.mind.hurry * max(0.6, 3.6 - now.age)
            guard simd_length(at - seat.at) > max(80, reach) || resident.mind.lost, !shows(at, guest.height) || resident.hidden else { continue }
            // 주인공은 카메라가 다 옮겨 간 뒤에 옮긴다. 그 전에는 카메라가 따라 튄다.
            guard guest.id != current || stage == 1 else { continue }
            // 오던 쪽에 가장 가까운 데로 들어온다. 먼저 들어온 펫과는 겹치지 않는다. 풀밭이 많아 가벼운 것부터 따지고, 이미 찾은 데보다 못하면 더 보지 않는다.
            let lens = V2(view.eye.x, view.eye.z), others = order.compactMap { residents[$0]?.actor }.filter { $0 !== resident.actor }
            var best: (spot: V2, toll: Float)?
            for spot in paths.lawns {
                let far = simd_length(spot - seat.at), least = best?.toll ?? .infinity
                guard far > 60, far < 170 else { continue }
                var toll = simd_length(spot - at) * 0.4 + max(0, far - reach * 0.85) * 3
                guard toll < least, !shows(spot, guest.height + 8) else { continue }
                // 카메라 앞을 스쳐 지나가는 길은 피한다.
                let line = seat.at - spot, near = spot + line * min(1, max(0, simd_dot(lens - spot, line) / (far * far)))
                if simd_length(near - lens) < guest.reach + 44 { toll += 500 }
                if toll < least, others.contains(where: { simd_length(V2($0.at.x, $0.at.z) - spot) < $0.bulk + guest.reach + 6 }) { toll += 400 }
                if toll < least { best = (spot, toll) }
            }
            guard let door = best?.spot, simd_length(door - seat.at) < simd_length(at - seat.at) else { continue }
            now.moved.insert(guest.id)
            resident.actor.turn(to: .stand, quietly: true)
            resident.actor.put(V3(door.x, 0, door.y), yaw: atan2(seat.at.x - door.x, seat.at.y - door.y), grid: paths.grid)
            resident.mind.summon(seat, around(0))
        }
    }

    // 주인공이 걷기 시작했거나 빈 데를 눌렀다. 저마다 흩어지고 카메라는 다시 주인공을 따라간다. 움직임을 줄였으면 이웃을 있던 자리로 돌려보낸다.
    private func scatter() {
        guard let now = shoot else { return }
        shoot = nil
        for guest in now.guests {
            guard let resident = residents[guest.id] else { continue }
            if guest.id == current {
                resident.mind.resume(clock)
                resident.actor.gaze = nil
            } else if let spot = now.before[guest.id] {
                resident.actor.put(spot.at, yaw: spot.yaw, grid: paths.grid)
                resident.actor.turn(to: spot.stance, quietly: true)
                resident.actor.gaze = nil
            } else {
                if resident.mind.seated { resident.actor.happyUntil = clock + 1.2; resident.actor.bounce(0.6) }
                resident.mind.dismiss(clock, near: hero.map { simd_length(V2(resident.actor.at.x - $0.at.x, resident.actor.at.z - $0.at.z)) < 44 } ?? false)
            }
        }
        idle = 0
        if calm { cut = true }
        announce(.over)
    }

    // 흩어지는 동안 주인공에게서 떨어질 거리. 찍은 자리까지의 거리에서 시작해 이웃이 떠나는 만큼 평소 거리(full)로 다가선다.
    private func retreat(_ full: Float) -> Float {
        guard party > 0, let view, let current, let seat = (shoot ?? last)?.seats[current] else { return full }
        return full + max(0, simd_length(view.eye - V3(seat.at.x, VillagePhoto.stand.y, seat.at.y)) * 0.9 - full) * VillageActor.ease(party)
    }
    // 주인공 바로 곁에 큰 이웃이 남아 있는 정도(0에서 1).
    private var crowd: Float {
        guard party > 0, let hero else { return 0 }
        return residents.values.reduce(0) { most, one in
            guard one.actor !== hero else { return most }
            let gap = simd_length(V2(one.actor.at.x - hero.at.x, one.actor.at.z - hero.at.z)) - one.actor.reach
            return max(most, min(1, one.actor.height / 20) * (1 - VillageActor.ease((gap - 12) / 40)))
        }
    }

    // 찍는 자리에서 끌고 확대하면 모인 펫을 가운데 두고 조금씩 돌려 본다.
    private func compose(_ pull: V2, _ input: Inbox) {
        orbit = V2(min(1.2, max(-1.2, orbit.x - pull.x * 0.0045 - input.spin * 0.02)), min(0.75, max(-0.14, orbit.y - pull.y * 0.0045)))
        closer = min(1.7, max(0.55, closer * exp(input.zoom)))
    }

    // 따라가는 카메라에서 찍는 자리로 옮겨 간 만큼 눈을 옮긴다. 바라보는 쪽을 돌려준다.
    private func stand(aside pitch: Float) -> (turn: Float, pitch: Float) {
        guard stage > 0, let view, let shoot = shoot ?? last else { return (turn, pitch) }
        last = shoot
        let center = shoot.seats.values.reduce(V2.zero) { $0 + $1.at } / Float(max(1, shoot.seats.count)), core = V3(center.x, VillagePhoto.stand.y + 6, center.y), arm = view.eye - core
        let far = simd_length(arm), flat = atan2(arm.x, arm.z) + orbit.x, up = asin(arm.y / far) + orbit.y
        var spot = core + ray(flat, up) * far * closer
        spot.y = max(spot.y, paths.grid.rise(spot.x, spot.z) + 6)
        // 돌려 보아도 모인 펫은 화면의 같은 높이에 있다.
        let ahead = view.facing.act(V3(0, 0, -1)), nod = asin(ahead.y) + asin(arm.y / far), gap = core - spot
        let goal = (turn: flat, pitch: atan2(gap.y, simd_length(V2(gap.x, gap.z))) + nod), t = VillageActor.ease(stage), long = simd_length(spot - eye)
        eye += (spot - eye) * t + V3(0, sin(.pi * t) * min(40, long * 0.12), 0)
        return (VillageActor.wrap(turn + VillageActor.wrap(goal.turn - turn) * t), pitch + (goal.pitch - pitch) * t)
    }
    private var last: Shoot?

    // MARK: 카메라

    // 펫의 뒤를 따라가며 그 머리 너머를 보는 카메라. 보는 쪽은 손으로만 바뀌고 저절로 돌지 않는다. 집이 가로막으면 펫 쪽으로 다가섰다가 트이면 천천히 물러나고, 뒤가 언덕일 때만 그 너머로 조금 더 내려다본다.
    private static let fov: Float = 54 * .pi / 180
    // 카메라가 보는 쪽(0은 북쪽), 펫에게서 카메라를 올려다본 각도, 확대(1이면 처음 거리, 작을수록 가깝다). 처음에는 펫의 머리 너머로 하늘과 마을 나무가 같이 보이는 높이다.
    private var turn: Float = 0
    private var tilt: Float = 0.36
    // 카메라는 땅 가까이까지만 내려간다(low). 더 올려다보면 그 자리에서 고개만 든다(gaze). 천장과 머리 위의 하늘까지 보인다(사용자 의견, 2026-12-29).
    private static let tilts: ClosedRange<Float> = -0.95...1.25
    private static let low: Float = 0.02
    private var level: Float { max(Self.low, tilt) }
    private var gaze: Float { max(0, Self.low - tilt) }
    // 고개를 이만큼 들 때까지는 펫의 머리가 화면 아래쪽에 남는다. 걷기 시작하면 여기까지 내려온다.
    private static let glance: Float = 0.15
    private var zoom: Float = 1
    private static let zooms: ClosedRange<Float> = 0.6...2.4
    // 아직 다 돌리지 않은 끌기와 다 당기지 않은 확대. 조금씩 나눠 쓴다. spin은 키로 시선을 돌리는 빠르기다.
    private var pull = V2.zero
    private var zoomGoal: Float = 1
    private var spin: Float = 0
    // 끌기와 키로 시선이 실제로 도는 빠르기(1초에 라디안).
    private var swing: Float = 0
    private var looking = false
    private var lookSpeed: Float = 0
    // 달리는 만큼 카메라가 조금 뒤처진 정도(0에서 1). 멈추면 다시 다가온다.
    private var rush: Float = 0
    // 나는 새를 따라가는 정도(0에서 1). 그만큼 더 물러나고, 높이 오르면 더 내려다본다.
    private var lofted: Float = 0
    // 지붕이나 마을 나무의 잎보다 높이 있으면 그것도 언덕처럼 넘겨다본다. 그보다 낮으면 걸을 때처럼 벽이다.
    private var lofts = (roof: false, crown: false)
    // 카메라가 따라가는 자리. 늘 데리고 있는 펫의 몸 가운데다.
    private var focus = VillagePlan.spawn
    private var focusSpeed = V3.zero
    private var spotBefore: V3?
    private var wantBefore: V3?
    private var wantSpeed = V3.zero
    // 언덕에 가리지 않게 더 내려다보는 각도와, 카메라까지의 실제 거리, 앞이 트인 지 지난 시간, 카메라가 그 밑으로 내려가지 않는 높이.
    private var over: Float = 0
    private var overSpeed: Float = 0
    private var reach: Float = 70
    private var reachSpeed: Float = 0
    private var freed: Float = 0
    // 펫을 보는 눈길보다 고개를 얼마나 드는지. 그만큼 펫이 화면 아래쪽에 놓인다.
    private var lift = VillageWorld.lifts
    private var liftSpeed: Float = 0
    private var bed: Float = -40
    private var bedSpeed: Float = 0
    private var eyeBefore = V2.zero
    private var eye = V3(6, 42, 131)
    private(set) var facing = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
    private var glideFrom = VillagePlan.spawn
    private var glideAge: Float = 9
    private var glideTime: Float = 1
    // 이번에는 따라가지 않고 바로 옮긴다. 처음 볼 때, 펫이 자리를 옮겨 놓였을 때, 움직임을 줄이고 펫을 바꿀 때다.
    private var cut = true

    private func aim(_ actor: VillageActor) -> V3 { actor.at + V3(0, actor.height * 0.52, 0) }
    // 확대하지 않았을 때 펫에게서 떨어지는 거리. 바로 뒤에서 따라가는 만큼이라, 다 자란 펫은 창 높이의 4분의 1, 아기는 5분의 1쯤으로 보인다.
    private func stretch(_ actor: VillageActor) -> Float { 13.5 + 2.72 * span(actor) }
    // 집을 등지고 섰을 때 다가서는 끝. 더 가까우면 펫이 화면을 덮는다.
    private func nearest(_ actor: VillageActor) -> Float { 11 + 1.5 * span(actor) }
    // 큰 집 안에서 나는 새의 발이 오르는 높이. 머리가 천장에 닿지 않고, 카메라가 물러날 자리가 남는 데까지다. 카메라를 돌리는 동안에도 모자라지 않게 양옆까지 보고, 낮아지는 천장 쪽으로 날면 곧 있을 자리의 천장도 본다.
    private func lid(_ actor: VillageActor) -> Float {
        let sight = ([-0.6, 0, 0.6] as [Float]).map { VillageHome.perch(actor.at, way: ray(turn + $0, -VillageHome.lookup), far: nearest(actor)) }.min()!
        let soon = actor.at + V3(actor.forward.x, 0, actor.forward.y) * actor.speed * 0.25
        return min(min(VillageHome.ceiling(actor.at), VillageHome.ceiling(soon)) - actor.height * 0.9 - 4, sight - actor.height * 0.52)
    }
    // 화면을 채우는 크기. 물범과 바다거북처럼 납작한 몸은 키보다 너비로 센다.
    private func span(_ actor: VillageActor) -> Float { max(actor.height, actor.bulk * 1.4) }
    // 화면 한가운데에서 이만큼 아래의 눈길. 1이면 화면 맨 아래다.
    private static func below(_ share: Float) -> Float { atan(share * tan(fov / 2)) }
    private static let lifts = below(0.4)
    // 한가운데에 두면 펫이 앞을 가려 다른 것을 볼 수 없다. 그래서 창 높이의 70% 자리에 내려 두고 그 머리 너머로 본다(사용자 의견, 2026-12-28).
    // 가까울수록 몸이 크게 보이므로, 카메라 쪽 발끝이 창 밖으로 나가지 않을 만큼만 내린다. 몸을 돌려도 화면이 흔들리지 않게 어느 쪽을 보든 가장 긴 쪽으로 셈한다.
    private func lower(_ actor: VillageActor) -> Float {
        let gap = focus - eye, flat = max(1, simd_length(V2(gap.x, gap.z))), feet = atan2(gap.y - actor.height * 0.52, max(1, flat - actor.reach))
        return min(Self.lifts, max(0, Self.below(0.93) - (atan2(gap.y, flat) - feet)))
    }

    // 카메라가 따라갈 높이와 발밑의 차이. 발밑을 그대로 따라가면 턱을 넘을 때마다 화면이 출렁이고, 늦게 따라가면 비탈과 낭떠러지에서 펫이 제자리를 벗어난다.
    // 그래서 둘레의 땅을 섞어 턱을 비탈처럼 편 높이를 따라간다. 뛰어내릴 때는 발밑에서 멀어진 땅이 저절로 빠져 펫의 높이가 된다.
    // 나는 새는 발밑의 땅과 상관없이 그대로 따라간다.
    private func ease(_ actor: VillageActor) -> Float {
        guard !actor.flying else { return 0 }
        let at = actor.at - V3(0, actor.hop, 0), grid = paths.grid, reach: Float = 16
        var sum: Float = 0, weight: Float = 4
        for i in -4...4 {
            for k in -4...4 {
                let x = VillageTerrain.middle(VillageTerrain.post(at.x) + i), z = VillageTerrain.middle(VillageTerrain.post(at.z) + k), near = 1 - simd_length_squared(V2(x - at.x, z - at.z)) / (reach * reach)
                guard near > 0, actor.roosting || !grid.solid(x, z) else { continue }
                let gap = max(level(actor, x, z), (grid.water(x, z) ?? -99) - actor.draught) - at.y, part = near * near * (1 - VillageActor.ease((abs(gap) - 4) / 8))
                sum += gap * part
                weight += part
            }
        }
        return sum / weight
    }

    private func ray(_ turn: Float, _ pitch: Float) -> V3 { V3(sin(turn) * cos(pitch), sin(pitch), cos(turn) * cos(pitch)) }

    // 집 안이나 마을 나무의 잎 속인지. 언덕은 따로 본다(hill). 주인공이 큰 집 안에 있으면 카메라도 그 방 안에 있으므로(VillageHome.free) 그 집은 세지 않는다.
    private func wall(_ p: V3) -> Bool {
        let mass = paths.grid.mass(p.x, p.z)
        if mass + 3 > p.y, mass > paths.grid.floor(p.x, p.z) + 1, !indoors || !VillageHome.covers(p) { return true }
        return simd_length_squared((p - VillagePlan.canopy.center) / VillagePlan.canopy.size) < 1
    }
    // 카메라를 막는 벽. 지붕과 잎 위에서 내려다볼 때 그것은 벽이 아니라 언덕이다(rise).
    private func bars(_ p: V3) -> Bool {
        if lofts.roof, lofts.crown { return false }
        if lofts.roof { return simd_length_squared((p - VillagePlan.canopy.center) / VillagePlan.canopy.size) < 1 }
        return wall(p)
    }
    // 카메라가 그 위로 넘겨다볼 높이.
    private func rise(_ x: Float, _ z: Float) -> Float {
        var high = paths.grid.rise(x, z)
        if lofts.roof { high = max(high, paths.grid.mass(x, z)) }
        if lofts.crown {
            let (middle, size) = VillagePlan.canopy, off = simd_length_squared((V2(x, z) - V2(middle.x, middle.z)) / V2(size.x, size.z))
            if off < 1 { high = max(high, middle.y + size.y * sqrt(1 - off)) }
        }
        return high
    }
    // 언덕을 살필 눈길이 시작하는 자리. 턱에 올라서는 순간이나 물속에서는 따라가는 자리가 땅이나 물에 잠겨 있다. 거기서부터 보면 바로 막힌 줄 알고 카메라가 펫에게 달려든다.
    private func above(_ p: V3) -> V3 { V3(p.x, max(p.y, max(paths.grid.floor(p.x, p.z), paths.grid.water(p.x, p.z) ?? -40, lofts.roof || lofts.crown ? rise(p.x, p.z) : -40) + 3), p.z) }
    // 땅이나 물이나 분수에 닿을 만큼 낮은지. 펫에게서 멀수록 조금 더 띄운다.
    private func hill(_ p: V3, _ t: Float) -> Bool { rise(p.x, p.z) + min(5, 1 + t * 0.06) > p.y }

    // 막힌 데까지의 거리. 안 막히면 length 그대로다. 땅의 칸 크기만큼 뚝뚝 끊기지 않게 닿은 자리를 다시 좁혀 본다.
    private func open(_ from: V3, _ way: V3, _ length: Float, _ blocked: (V3, Float) -> Bool) -> Float {
        var t: Float = 5
        while t < length {
            if blocked(from + way * t, t) {
                var low = t - 4, high = t
                for _ in 0..<3 { let middle = (low + high) / 2; if blocked(from + way * middle, middle) { high = middle } else { low = middle } }
                return max(0, low)
            }
            t += 4
        }
        return length
    }

    // 집에 막히지 않는 거리. 옆으로 조금 돌린 눈길도 같이 보아, 집 모서리가 다가오면 막히기 전부터 조금씩 다가선다.
    private func arm(_ from: V3, _ pitch: Float, _ full: Float) -> Float {
        var best = full
        for step in -5...5 {
            let side = Float(step) * 0.045, free = max(0, open(from, ray(turn + side, pitch), full + 6) { p, _ in bars(p) } - 6)
            best = min(best, free + (full - free) * VillageActor.ease(abs(side) / 0.27))
        }
        return best
    }

    // 뒤가 언덕일 때 볼 자리. 비탈이면 그 위로 조금 더 내려다보고, 가파르면 그만큼 다가선다. 덜 들고 덜 다가서는 쪽을 고른다.
    private func slope(_ from: V3, _ full: Float, _ least: Float) -> (over: Float, far: Float) {
        func far(_ pitch: Float) -> Float { open(from, ray(turn, pitch), full, hill) }
        func toll(_ far: Float) -> Float { far >= full ? 0 : 0.03 + 1.3 * pow(1 - far / full, 1.5) + max(0, 1 - far / least) }
        var best = (over: Float(0), far: far(level), cost: Float(0))
        best.cost = toll(best.far)
        guard best.cost > 0 else { return (0, best.far) }
        for step in 1...16 {
            let more = Float(step) * 0.07
            guard more * 0.8 < best.cost, level + more < 1.35 else { break }
            let far = far(level + more), cost = more * 0.8 + toll(far)
            if cost < best.cost { best = (more, far, cost) }
        }
        guard best.over > 0 else { return (0, best.far) }
        // 필요한 만큼만 든다.
        var low = best.over - 0.07, high = best.over
        for _ in 0..<4 { let middle = (low + high) / 2; if far(level + middle) >= best.far - 1 { high = middle } else { low = middle } }
        return (high, best.far)
    }

    // 끌기와 확대와 시선을 돌리는 키를 받는다. 손을 따라 바로 움직이되 끝은 부드럽게 잦아든다.
    private func steer(_ dt: Float, _ input: Inbox) {
        let was = turn
        defer { swing = dt > 0 && !cut ? VillageActor.approach(swing, input.spin == 0 ? VillageActor.wrap(turn - was) / dt : -input.spin * 1.9, dt, 0.04) : 0 }
        pull += input.drag
        if shoot == nil, input.zoom != 0 { (zoomGoal, party) = (min(Self.zooms.upperBound, max(Self.zooms.lowerBound, zoomGoal * exp(input.zoom))), 0) }
        let part = cut || calm ? 1 : 1 - exp(-dt / 0.045), now = pull * part
        pull = simd_length(pull - now) < 0.05 ? .zero : pull - now
        if shoot != nil { compose(now, input); return }
        spin = VillageActor.approach(spin, input.spin * 1.9, dt, 0.09)
        if input.spin == 0, abs(spin) < 0.01 { spin = 0 }
        // 끄는 쪽을 바라본다.
        turn = VillageActor.wrap(turn - now.x * 0.0045 - spin * dt)
        // 새 알을 보여 달라고 했으면 분수 쪽으로 돌아선다. 손으로 돌리면 그만둔다.
        if input.drag.x != 0 || input.spin != 0 { looking = false }
        if looking {
            let gap = VillageActor.wrap(atan2(focus.x - VillageNest.seat.x, focus.z - VillageNest.seat.z) - turn)
            turn = VillageActor.wrap(turn + (calm || cut ? gap : VillageActor.chase(0, gap, &lookSpeed, 0.45, dt)))
            if calm || cut || abs(gap) < 0.01 { looking = false }
        }
        tilt = min(Self.tilts.upperBound, max(Self.tilts.lowerBound, tilt - now.y * 0.0045))
        // 고개를 들어 펫이 화면 밖에 있는데 걷거나, 다른 펫에게 건너가거나, 새 알을 찾으면 다시 보이게 고개를 내린다. 손으로 끄는 동안에는 손을 따른다.
        if gaze > Self.glance, hold > 0 || hero?.aloft == true || glideAge < 1 || looking, pull == .zero {
            let goal = Self.low - Self.glance
            tilt = calm || cut ? goal : min(goal, tilt + max(0.02, goal - tilt) * (1 - exp(-dt / 0.22)))
        }
        zoom = cut || calm || abs(zoomGoal - zoom) < 0.0005 ? zoomGoal : zoom * pow(zoomGoal / zoom, 1 - exp(-dt / 0.09))
    }

    // 데리고 있는 펫을 화면의 제자리에 두고 따라간다. 펫이 가는 빠르기만큼 같이 가므로 달려도 그 자리를 벗어나지 않고, 턱을 오르내릴 때의 출렁임만 걸러 낸다.
    private func chase(_ actor: VillageActor, _ dt: Float) {
        let spot = aim(actor), moved = dt > 0 ? (spot - (spotBefore ?? spot)) / dt : .zero
        spotBefore = spot
        // 뛰어오른 높이는 3분의 1만 따라간다. 다 따라가면 뛸 때마다 마을이 출렁이고, 안 따라가면 큰 펫이 화면 위로 나간다.
        let want = spot + V3(0, ease(actor) - actor.hop * 0.67, 0), pace = dt > 0 ? (want - (wantBefore ?? want)) / dt : .zero
        wantBefore = want
        if cut || simd_length(moved) > 700 {
            (focus, focusSpeed, wantSpeed, cut) = (want, .zero, .zero, true)
            return
        }
        guard dt > 0 else { return }
        wantSpeed += (pace - wantSpeed) * (1 - exp(-dt / 0.06))
        // 움직임을 줄였으면 뒤늦게 따라오는 흔들림 없이 펫에 붙어 간다.
        if calm {
            (focus, focusSpeed, glideAge) = (want, wantSpeed, 9)
            return
        }
        if glideAge < 1 {
            glideAge += dt / glideTime
            focus = glideFrom + (want - glideFrom) * VillageActor.ease(glideAge)
            focusSpeed = wantSpeed
            return
        }
        // 가까이서 볼수록 같은 처짐도 크게 보이므로 그만큼 바짝 따라간다.
        let time = min(0.2, max(0.05, 0.095 * reach / stretch(actor)))
        for axis in 0..<3 { focus[axis] = VillageActor.chase(focus[axis], want[axis] + wantSpeed[axis] * time, &focusSpeed[axis], time, dt) }
    }

    private func frame(_ dt: Float, _ input: Inbox) {
        steer(dt, input)
        enter(dt)
        guard let hero else { mount(focus, level, reach, dt); return }
        chase(hero, dt)
        // least보다 가까이 가지 않는다. 카메라가 벽에 들어서면 그 집이 비켜난다(peek).
        let dash = hero.flying ? hero.wings?.speed ?? 1 : hero.pace.dash
        rush = cut || calm ? 0 : VillageActor.approach(rush, min(1, hero.speed / max(1, dash)), dt, 0.45)
        lofted = cut || calm ? (hero.flying ? 1 : 0) : VillageActor.approach(lofted, hero.flying ? 1 : 0, dt, 0.7)
        lofts = hero.lofty && !indoors ? (focus.y > VillageHome.center.y + VillageHome.tall + 2, focus.y > VillagePlan.canopy.center.y) : (false, false)
        let full = retreat(stretch(hero) * zoom * (1 + 0.1 * rush + 0.35 * lofted)), least = min(full, nearest(hero))
        // 이대로 가면 곧 있을 자리도 같이 보아, 집 뒤로 들어가기 전에 다가서기 시작한다. 다른 펫에게 건너가는 동안에는 닿을 자리에서 본다.
        let from = glideAge < 1 ? wantBefore ?? focus : focus, next = from + V3(wantSpeed.x, 0, wantSpeed.z) * 0.3
        var ground = indoors ? (over: stoop(from, least, full), far: full) : slope(above(from), full, least), free = arm(from, level + over, full)
        if simd_length(next - from) > 1, !indoors, !bars(next) {
            let soon = slope(above(next), full, least)
            ground = (max(ground.over, soon.over), min(ground.far, soon.far))
            free = min(free, arm(next, level + over, full))
        }
        // 높이 오를수록 섬이 보이게 더 내려다본다.
        if lofted > 0, !indoors { ground.over = max(ground.over, 0.22 * lofted * VillageActor.ease((hero.at.y - paths.grid.rise(hero.at.x, hero.at.z) - 24) / 130)) }
        // 집을 드나드는 새는 빨라서, 들어올 때는 문에 닿기 전부터, 나갈 때는 문에 닿기 전부터 카메라가 벽을 다 지날 때까지 처마 밑에 머문다. 늦으면 지붕을 뚫고 따라간다.
        let door = from + V3(wantSpeed.x, 0, wantSpeed.z) * 0.4, entering = hero.flying && !indoors && VillageHome.inside(door)
        let leaving = hero.flying && (indoors ? door.z > VillageHome.center.z + VillageHome.room.y : !entering && VillageHome.covers(eye) && eye.z < from.z)
        if entering || leaving { ground.over = min(ground.over, stoop(entering ? door : from, least, full, passing: leaving)) }
        // 큰 집 안에서는 벽과 천장 앞에서 멈추고, 벽이 바로 뒤에 있으면 그 벽 너머까지만 물러난다. 지붕 밑은 벗어나지 않는다.
        let room = home(from, level + over)
        let far = min(ground.far, max(least, free), max(room.wall, least), room.roof)
        if cut { (over, overSpeed, reach, reachSpeed, freed, held) = (ground.over, 0, min(far, max(least, arm(from, level + ground.over, full))), 0, 0, indoors) } else {
            // 나는 새는 지붕과 천장을 빠르게 지나가므로 서두른다.
            over = VillageActor.chase(over, ground.over, &overSpeed, hero.lofty && (indoors || entering || leaving || ground.over > over) ? 0.28 : ground.over > over ? 0.4 : 0.9, dt)
            // 다가설 때는 얼른, 물러날 때는 트인 것을 확인하고 천천히 간다. 손으로 확대할 때는 바로 따라온다.
            freed = far > reach + 1 ? freed + dt : 0
            if far < reach || freed > 0.2 || zoom != zoomGoal { reach = VillageActor.chase(reach, far, &reachSpeed, far < reach ? 0.3 : zoom != zoomGoal ? 0.3 : 0.8, dt) } else { reachSpeed = VillageActor.approach(reachSpeed, 0, dt, 0.08); reach += reachSpeed * dt }
            // 한번 방 안에 들어온 카메라는 빠르게 돌려도 벽이나 천장을 뚫지 않는다. 펫을 따라 문밖에서 들어오는 동안에는 붙잡지 않고 부드럽게 다가선다.
            let now = home(from, level + over), limit = min(max(now.wall, least), now.roof)
            if held, reach > limit { (reach, reachSpeed) = (limit, min(0, reachSpeed)) }
            held = indoors && reach <= limit + 0.5 && (from + ray(turn, level + over) * reach).z < VillageHome.center.z + VillageHome.room.y
        }
        mount(focus, min(1.36, level + over), reach, dt)
        cut = false
    }

    // 큰 집 안에서 높이 내려다보면 천장에 막혀 펫에게 바짝 붙는다. least만큼 떨어질 수 있을 때까지 고개를 낮춘 만큼(0이나 음수). 천장 가까이 나는 새는 밑에서 올려다본다.
    private func stoop(_ from: V3, _ least: Float, _ full: Float, passing: Bool = false) -> Float {
        let flying = hero?.flying == true, lowest: Float = flying ? -VillageHome.lookup : 0.2
        func tight(_ pitch: Float) -> Bool {
            let way = ray(turn, pitch)
            // 나는 새를 볼 때는 비탈을 받친 도리보다 낮은 데 머문다. 더 오르면 도리가 새를 가린다. 카메라가 앞뒤의 벽 너머에 있거나 곧 문을 지나면(passing) 처마 밑이다.
            let brim = VillageHome.center.y + VillageHome.tall - from.y
            return VillageHome.free(from, way).roof < least || flying && (way.y * full > max(0, brim + 8) || (passing ? way.y * reach > brim - 8 : abs(from.z + way.z * reach - VillageHome.center.z) > VillageHome.room.y && way.y * reach > max(0, brim - 5)))
        }
        guard level > lowest, tight(level) else { return 0 }
        var low = lowest, high = level
        for _ in 0..<8 { let middle = (low + high) / 2; if tight(middle) { high = middle } else { low = middle } }
        return low - level
    }

    // 큰 집 안에서 카메라가 물러날 수 있는 거리. 밖에서는 지붕만 본다.
    private var held = false
    private func home(_ from: V3, _ pitch: Float) -> (wall: Float, roof: Float) {
        let way = ray(turn, pitch)
        if indoors { return VillageHome.free(from, way) }
        guard simd_length(from - VillageHome.center) < 260 else { return (.infinity, .infinity) }
        let long: Float = 160, roof = open(from, way, long) { p, _ in VillageHome.piece(at: p) == .top }
        return (.infinity, roof < long ? max(12, roof - 4) : .infinity)
    }

    private func mount(_ focus: V3, _ pitch: Float, _ far: Float, _ dt: Float) {
        eye = focus + ray(turn, pitch) * far
        // 카메라 밑의 땅과 물. 가는 쪽까지 넓게 보고 미리 떠올라, 턱을 지날 때 튀지 않는다.
        let flow = dt > 0 && !cut ? V2(eye.x - eyeBefore.x, eye.z - eyeBefore.y) / dt : .zero
        eyeBefore = V2(eye.x, eye.z)
        func ground(_ x: Float, _ z: Float) -> Float { rise(x, z) }
        var low: Float = -40
        for step in [0.1, 0.2, 0.3] as [Float] { low = max(low, ground(eye.x + flow.x * step, eye.z + flow.y * step)) }
        for spot in [.zero, V2(6, 0), V2(-6, 0), V2(0, 6), V2(0, -6), V2(12, 0), V2(-12, 0), V2(0, 12), V2(0, -12)] as [V2] { low = max(low, ground(eye.x + spot.x, eye.z + spot.y)) }
        // 얼마나 들지가 아니라 그 높이 자체를 따라간다. 뛰어내리는 펫을 따라 빠르게 내려가도 땅에 눌리지 않고, 낭떠러지 끝을 지나도 툭 떨어지지 않는다. 눈보다 한참 낮은 땅은 보지 않는다.
        let room: Float = 8, goal = max(low + 5, eye.y - room), under = ground(eye.x, eye.z) + 2
        if cut || bed < eye.y - room { (bed, bedSpeed) = (cut ? goal : eye.y - room, 0) }
        // 손으로 빠르게 돌리면 떠오를 틈이 짧다. 낭떠러지에 닿기 전에 다 오를 만큼은 서두른다.
        for time in [0.05, 0.1, 0.15, 0.2, 0.25] as [Float] where flow != .zero { bedSpeed = max(bedSpeed, (ground(eye.x + flow.x * time, eye.z + flow.y * time) + 2 - bed) / time) }
        bed = VillageActor.chase(bed, goal, &bedSpeed, goal > bed ? 0.22 : 0.7, dt)
        if bed < under { (bed, bedSpeed) = (under, max(0, bedSpeed)) }
        // 닿기 조금 전부터 둥글게 받친다.
        let near = max(0, room - abs(eye.y - bed))
        eye.y = max(eye.y, bed) + near * near / (room * 4)
        // 펫을 보는 눈길에서 그만큼 고개를 든다. 그래서 어느 쪽에서 보아도 펫은 화면의 같은 자리에 있다.
        let gap = focus - eye, nod = hero.map(lower) ?? lift
        if cut { (lift, liftSpeed) = (nod, 0) } else { lift = VillageActor.chase(lift, nod, &liftSpeed, 0.25, dt) }
        let look = stand(aside: atan2(gap.y, simd_length(V2(gap.x, gap.z))) + lift + gaze)
        facing = simd_quatf(angle: look.turn, axis: V3(0, 1, 0)) * simd_quatf(angle: look.pitch, axis: V3(1, 0, 0))
        camera.simdPosition = eye
        camera.simdOrientation = facing
        sky.node.simdPosition = eye
        studio.face(look.turn)
        // 그림자는 앞쪽을 넓게 덮되, 멀리서 볼 때는 발치까지 닿게 당긴다. 하늘에서는 그 밑의 땅에 맞춘다.
        let ahead = V3(-sin(turn), 0, -cos(turn))
        sun.aim(V3(focus.x, min(focus.y, 60), focus.z) + ahead * (120 - max(0, far - 190) * 0.5))
    }

    // 카메라 앞에서 비켜날 물건을 고르는 데 쓰는 것: 주인공이 가려졌는지와 이어진 시간, 카메라가 큰 집의 벽에 막혔는지, 주인공을 가린 물건과 카메라 코앞을 덮은 물건.
    private var clearing: VillageClearing { veil.clearing }
    private var veiled = false
    private var dimmed: Float = 0
    private var backed = false
    private var near = Set<UInt8>()
    // 사진기가 비켜 있는지.
    private var tucked = false

    // 펫과 카메라 사이를 막은 것은 통째로 비켜난다. 펫의 몸을 거의 다 가렸거나 카메라 코앞을 덮은 나무, 바위, 풍차, 가로등이고, 큰 집은 막는 벽만이다(part). 그 뒤의 그림자와 이름표는 그대로다.
    private func peek(_ dt: Float) {
        guard let hero else { tucked = false; veil.step(dt, leaving: [], hero: V3(0, -999, 0), eye: eye, calm: calm); return }
        let way = simd_normalize(eye - focus), far = simd_length(eye - focus), free = open(focus, way, far + 12) { p, _ in wall(p) }
        if free < far + 2 { if VillageHome.covers(focus + way * (free + 3)) { backed = true } } else if free > far + 5 { backed = false }
        var leaving = part(hero)
        let close = min(24, reach * 0.34), things = plan.things.dropFirst(VillageHome.Piece.stand.rawValue).filter { $0.touches(simd_min(eye, hero.at) - 24, simd_max(eye, hero.at) + 24) && !$0.hides(hero.at - V3(0, 2, 0)) }
        // 다 가려지거나 한쪽만 겨우 보이는 채로 이어지면 비키고, 반이 드러나면 돌아온다. 앞을 지나는 기둥이나 낮은 덤불에는 비키지 않는다.
        let blocks = spots(hero).map { blockers($0, eye, among: things) }, count = blocks.count { !$0.isEmpty }
        dimmed = count > 2 ? dimmed + dt : 0
        veiled = veiled ? count > 2 : count > 3 || dimmed > 0.15
        if veiled { for ids in blocks { leaving.formUnion(ids) } }
        // 카메라 코앞에서 화면을 덮는 잎과 기둥. 화면을 고르게 나눈 열다섯 눈길 가운데 셋을 막으면 비키고, 하나도 막지 않을 때 돌아온다.
        let tall = tan(Self.fov / 2), wide = tall * aspect
        let rays = (-2...2).flatMap { x in (-1...1).map { y in simd_normalize(facing.act(V3(Float(x) * 0.4 * wide, Float(y) * 0.66 * tall, -1))) } }
        var shades: [UInt8: Int] = [:]
        for ray in rays { for id in blockers(eye, eye + ray * (close * (near.isEmpty ? 1 : 1.25)), among: things) { shades[id, default: 0] += 1 } }
        near = Set(shades.compactMap { $1 > (near.contains($0) ? 0 : 2) ? $0 : nil })
        leaving.formUnion(near)
        // 광장의 사진기도 같은 기준으로 비킨다.
        func shut(_ to: V3) -> Bool {
            let gap = to - eye, far = simd_length(gap)
            return stride(from: Float(1), to: far, by: 2).contains { VillagePhoto.hides(eye + gap / max(0.01, far) * $0) }
        }
        let body = spots(hero).count(where: shut), lids = rays.count { shut(eye + $0 * (close * (tucked ? 1.25 : 1))) }
        tucked = tucked ? body > 1 || lids > 0 : body > 2 || lids > 2
        // 단체 사진에서는 모인 펫을 가리거나 그 앞에서 화면 한쪽을 덮는 가로등과 나무도 비킨다. 다 찍고 카메라가 돌아오는 동안에도 코앞에 불쑥 나타나지 않는다.
        if let shoot = shoot ?? last, stage > 0.02 {
            let things = plan.things.dropFirst(VillageHome.Piece.stand.rawValue).filter { $0.touches(simd_min(eye, focus) - 90, simd_max(eye, focus) + 90) }
            for guest in shoot.guests {
                guard let at = shoot.seats[guest.id]?.at else { continue }
                let side = V2(cos(turn), -sin(turn)) * guest.girth * 0.6, floor = paths.grid.floor(at.x, at.y)
                for up in [0.45, 0.85] as [Float] { for aside in [-1, 0, 1] as [Float] { let p = at + side * aside; leaving.formUnion(blockers(eye, V3(p.x, floor + guest.height * up, p.y), among: things)) } }
            }
            let front = shoot.seats.values.reduce(.infinity) { min($0, simd_length($1.at - V2(eye.x, eye.z))) } - 12
            var lids: [UInt8: Int] = [:]
            for x in -4...4 { for y in -2...2 { for id in blockers(eye, eye + simd_normalize(facing.act(V3(Float(x) * 0.24 * wide, Float(y) * 0.45 * tall, -1))) * max(0, front), among: things) { lids[id, default: 0] += 1 } } }
            leaving.formUnion(lids.filter { $1 > (clearing.gone[$0] == nil ? 1 : 0) }.keys)
        }
        veil.step(dt, leaving: leaving, haste: max(1, abs(swing) / 1.9), hero: hero.at + V3(0, hero.height * 0.5, 0), eye: eye, calm: calm)
    }

    // 큰 집의 벽 가운데 주인공과 카메라 사이를 막는 것과, 카메라가 들어선 진열대만 비켜난다. 지붕은 늘 그대로다(사용자 의견, 2026-12-29).
    private func part(_ hero: VillageActor) -> Set<UInt8> {
        func parted(_ eye: V3, _ at: V3) -> Set<UInt8> { Set([VillageHome.Piece.north, .south, .west, .east, .stand].filter { VillageHome.parts($0, eye: eye, hero: V3(at.x, focus.y, at.z), slack: clearing.gone($0) > 0 ? 3 : 0) }.map { UInt8($0.rawValue) }) }
        var leaving = indoors || backed ? parted(eye, hero.at) : []
        // 돌거나 걷는 동안에는 곧 있을 자리도 같이 본다. 카메라가 벽 뒤에 들어선 다음에야 옅어지면 코앞의 벽이 화면을 쓸고 지나간다.
        guard !calm, simd_length(hero.at - VillageHome.center) < 260, abs(swing) > 0.1 || simd_length(V2(wantSpeed.x, wantSpeed.z)) > 2 else { return leaving }
        let body = simd_max(abs(hero.forward) * (hero.snout - 1), V2(4, 4))
        for time in [0.07, 0.14, 0.2] as [Float] {
            let way = ray(turn + swing * time, level + over), at = VillageHome.within(hero.at + V3(wantSpeed.x, 0, wantSpeed.z) * time, from: hero.at, body: body), from = focus + at - hero.at
            let soon = from + way * (held ? min(reach, max(VillageHome.free(from, way).wall, nearest(hero))) : reach)
            if indoors || VillageHome.crosses(soon, from) { leaving.formUnion(parted(soon, at)) }
        }
        return leaving
    }

    // 보여야 할 몸의 네 자리: 머리, 가운데, 등의 양쪽. 다리가 꽃이나 울타리에 묻히는 것은 괜찮다.
    private func spots(_ hero: VillageActor) -> [V3] {
        let side = V3(cos(turn), 0, -sin(turn)) * hero.reach * 0.6, tall = V3(0, hero.height, 0)
        return [hero.at + tall * 0.86, hero.at + tall * 0.6, hero.at + tall * 0.75 + side, hero.at + tall * 0.75 - side]
    }

    // 두 자리 사이를 막은 물건들.
    private func blockers(_ from: V3, _ to: V3, among things: [VillageThing]) -> Set<UInt8> {
        let gap = to - from, far = simd_length(gap), way = gap / max(0.01, far)
        var ids = Set<UInt8>()
        for t in stride(from: Float(2), to: far, by: 3) {
            let p = from + way * t
            guard paths.grid.hides(p, shell: false) else { continue }
            for thing in things where thing.hides(p) { ids.insert(thing.id) }
        }
        return ids
    }

    // 카메라에서 그 자리까지 집이나 언덕에 막히지 않는지. 카메라가 풍차나 벌집 안에 들어와 있으면 비쳐 보이므로 세지 않는다. 큰 집은 비켜난 벽과 열린 문으로 안팎이 보인다.
    private func clear(to spot: V3) -> Bool {
        let gap = spot - eye, far = simd_length(gap), way = gap / max(0.01, far)
        var inside = true, t: Float = 0
        while t < far - 6 {
            let p = eye + way * t
            if VillageHome.covers(p) {
                if let piece = VillageHome.piece(at: p), piece == .top || clearing.walls[piece.rawValue - 1] < 0.5 { return false }
            } else if wall(p) { if !inside { return false } } else { inside = false }
            if paths.grid.floor(p.x, p.z) > p.y { return false }
            t += 4
        }
        return true
    }

    // MARK: 보이기

    private var aspect: Float = 1.5
    private var hovered: UUID?

    private func show(_ dt: Float, _ input: Inbox) {
        aspect = max(0.4, input.size.x / max(1, input.size.y))
        if hovered != input.hover { hovered = input.hover }
        let back = facing.inverse, tall = 1 / tan(Self.fov / 2)
        var list: [Resident] = []
        for id in order {
            guard let resident = residents[id] else { continue }
            let actor = resident.actor, middle = actor.at + V3(0, actor.height * 0.5, 0), local = back.act(middle - eye), depth = -local.z, size = actor.reach + actor.height
            resident.far = simd_length(middle - eye)
            // 화면 밖이라도 그림자가 들어올 만한 자리는 움직인다.
            resident.visible = depth > -size && abs(local.x) * tall / aspect < max(0, depth) + size * 2.4 + 24 && abs(local.y) * tall < max(0, depth) + size * 2.4 + 24
            list.append(resident)
        }
        // 가까운 몇 마리만 부위마다 움직인다. 경계에서 바뀌었다 말았다 하지 않게 지금 움직이는 쪽을 조금 봐준다.
        let ranked = list.filter { $0.visible || $0.actor === hero }.sorted { $0.far - ($0.near ? 20 : 0) < $1.far - ($1.near ? 20 : 0) }
        // 나는 새는 멀어도 날개를 편 채로 보인다. 한 덩어리로 그리는 몸은 날개를 접고 있다.
        for (index, resident) in ranked.enumerated() { resident.near = resident.actor === hero || resident.actor.flying || index < input.lively && resident.far < (resident.near ? 540 : 500) }
        unveil(list)
        for resident in list {
            let actor = resident.actor
            if !resident.visible, actor !== hero { resident.near = false }
            actor.pose(now: clock, dt: dt, near: resident.near, shadow: shadow > 0 && resident.far < 340, grid: paths.grid, calm: calm)
            resident.hidden = resident.visible && actor !== hero && !clear(to: actor.at + V3(0, actor.crown * 0.5, 0))
        }
        label(list, dt, input)
    }

    // 주인공 앞을 지나거나 앞에서 자는 이웃이 주인공을 가리면 비킬 때까지 비워 둔다. 멈춰 선 이웃은 스스로도 비켜 준다(VillageMind.makeWay).
    // 가려지기 시작할 때 비우고 거의 다 비켰을 때 다시 보여, 끝에 걸쳐도 깜빡이지 않는다.
    private func unveil(_ list: [Resident]) {
        let back = facing.inverse, star = hero.flatMap { outline($0, back) }
        for resident in list {
            let actor = resident.actor
            // 단체 사진에서는 카메라 바로 앞을 지나 들어오는 이만 비운다.
            if stage > 0.3 { actor.away = !resident.mind.seated && actor !== hero && simd_length(actor.at + V3(0, actor.crown * 0.5, 0) - eye) < actor.reach + 16; continue }
            // 카메라가 몸속에 들어와 있으면 화면이 그 털로 가득 찬다.
            if actor !== hero, simd_length(actor.at + V3(0, actor.crown * 0.5, 0) - eye) < actor.reach { actor.away = true; continue }
            guard actor !== hero, let star, let one = outline(actor, back), one.depth < star.depth else { actor.away = false; continue }
            let low = simd_max(one.low, star.low), high = simd_min(one.high, star.high), size = star.high - star.low
            let part = max(0, high.x - low.x) * max(0, high.y - low.y) / max(0.0001, size.x * size.y)
            actor.away = part > (actor.away ? 0.06 : 0.18)
        }
    }

    // 화면에 놓인 몸의 네모. 앞에서 보면 좁고 옆에서 보면 길다. 크기는 카메라에서 1만큼 떨어진 곳에서 잰다. 카메라 뒤에 있으면 없다.
    private func outline(_ actor: VillageActor, _ back: simd_quatf) -> (low: V2, high: V2, depth: Float)? {
        let way = actor.forward * (actor.snout - actor.reach), local = back.act(actor.at + V3(way.x, actor.crown * 0.5, way.y) - eye), depth = -local.z
        guard depth > 1 else { return nil }
        let side = abs(sin(actor.yaw - turn)), half = V2(actor.reach * side + actor.girth * sqrt(max(0, 1 - side * side)), actor.crown * 0.5) / depth, middle = V2(local.x, local.y) / depth
        return (middle - half, middle + half, depth)
    }

    // 이름표를 놓는다. 숨은 펫도 찾을 수 있게 섬 어디에 있든 띄우되, 화면의 글이나 버튼과 겹치거나 먼저 놓은 이름과 겹치면 거둔다. 겹치면 둘 다 읽기 어렵다.
    // 가리킨 펫의 이름은 늘 두고, 그다음은 눈에 보이는 가까운 펫부터 놓는다. 주인공의 이름은 화면 왼쪽 위에 있어 머리 위에는 띄우지 않는다(사용자 의견, 2026-12-29).
    private func label(_ list: [Resident], _ dt: Float, _ input: Inbox) {
        func rank(_ resident: Resident) -> Float { resident.folk.id == hovered ? -1 : resident.far + (resident.hidden ? 2000 : 0) }
        let back = facing.inverse, unit = 2 * tan(Self.fov / 2) / max(1, input.size.y)
        // 새 알의 팻말이 먼저다. 이웃의 이름은 그 뒤로 들어가면 거둔다.
        post(input, back: back, unit: unit, dt: dt)
        var taken: [CGRect] = [signed].filter { !$0.isNull }
        // 앞에 있는 펫의 몸. 이름은 물건에 가리지 않으므로, 그대로 두면 뒤에 있는 이웃의 이름이 앞에 있는 펫의 얼굴에 얹혀 그 펫의 이름처럼 보인다. 끝을 조금 스치는 것은 둔다.
        let lens = input.size.y * 0.5 / tan(Self.fov / 2)
        let bodies = list.compactMap { resident -> (id: UUID, depth: Float, rect: CGRect)? in
            guard resident.visible, !resident.actor.away, let one = outline(resident.actor, back) else { return nil }
            let size = (one.high - one.low) * lens, rect = CGRect(x: CGFloat(input.size.x * 0.5 + one.low.x * lens), y: CGFloat(input.size.y * 0.5 - one.high.y * lens), width: CGFloat(size.x), height: CGFloat(size.y))
            return (resident.folk.id, one.depth, rect.insetBy(dx: rect.width * 0.1, dy: rect.height * 0.1))
        }
        for resident in list.sorted(by: { rank($0) < rank($1) }) {
            let actor = resident.actor, mine = actor === hero, head = actor.at + V3(0, actor.crown + 3.2 * min(1, actor.trim), 0), marked = !mine && resident.folk.id == hovered
            let rect = resident.visible && !mine ? seat(back.act(head - eye), actor.tag.size(simd_length(head - eye), marked: marked), input) : .null
            let depth = -back.act(head - eye).z
            // 판끼리 닿기 전에 거두고, 한번 거둔 이름은 넉넉히 떨어진 뒤에 다시 띄워 깜빡이지 않게 한다.
            let room = rect.insetBy(dx: resident.crowded ? -8 : -1, dy: resident.crowded ? -6 : -1)
            resident.crowded = !marked && (taken.contains { $0.intersects(room) } || bodies.contains { $0.id != resident.folk.id && $0.depth < depth && $0.rect.intersects(room) })
            // 집 안에서는 벽 너머 바깥 펫의 이름을 거둔다.
            let covered = mine || stage > 0.05 || !marked && (resident.crowded || indoors && !VillageHome.inside(actor.at) || input.covers.contains { $0.intersects(rect) })
            if !covered, !rect.isNull { taken.append(rect) }
            resident.label = covered ? .null : rect
            actor.tag.place(at: head, eye: eye, facing: facing, unit: unit, marked: marked, hidden: resident.hidden, covered: covered, dt: calm ? 0 : dt)
        }
    }

    // 새 알의 팻말을 띄운다. 알이 옆으로 화면을 벗어나면 거두고 어느 쪽에 있는지만 적는다(VillageEggMark). 뒤에 있으면 가까이 도는 쪽이다.
    private func post(_ input: Inbox, back: simd_quatf, unit: Float, dt: Float) {
        guard offered, stage < 0.05, let size = nest.size else { (side, signed, blocking) = (0, .null, false); nest.hang(nil, window: input.size, unit: unit, eye: eye, facing: facing, dt: dt); return }
        let local = back.act(nest.head - eye), depth = -local.z, scale = 1 / (max(1, depth) * unit), x = depth > 1 ? input.size.x / 2 + local.x * scale : local.x < 0 ? -9999 : 9999
        // 알이 반쯤 창 밖으로 나가면 넘긴다. 끝에서 오락가락하지 않게 돌아올 때는 조금 더 들어온 뒤에 바꾼다.
        let edge = side == 0 ? -2 * scale : 14
        // 바로 뒤에 있을 때도 왼쪽과 오른쪽을 오가지 않게 한다.
        if depth > 1, x > edge, x < input.size.x - edge { side = 0 } else if side == 0 || abs(local.x) > abs(local.z) * 0.12 || depth > 0 { side = local.x < 0 ? -1 : 1 }
        // 알이 카메라와 주인공 사이에 있으면 옅게 비운다.
        blocking = hero.map { hero in
            [Float(0.3), 0.85].contains { part in
                let line = hero.at + V3(0, hero.height * part, 0) - eye, far = simd_length(line), along = simd_dot(nest.middle - eye, line / far)
                return along > 0 && along < far - hero.reach && simd_length(nest.middle - eye - line / far * along) < 9
            }
        } ?? false
        let y = input.size.y / 2 - local.y * scale, low = back.act(nest.middle - eye), middle = input.size.y / 2 - low.y / (max(1, -low.z) * unit)
        let spot = side == 0 ? VillageNest.spot(size, over: V2(x, y), middle: middle, window: input.size, covers: input.covers) : nil
        signed = spot?.board ?? .null
        nest.hover(hovered == nest.folk?.id)
        nest.hang(spot, window: input.size, unit: unit, eye: eye, facing: facing, dt: calm ? 0 : dt)
    }

    private func lens(_ input: Inbox) -> VillageLens { VillageLens(eye: eye, facing: facing, unit: 2 * tan(Self.fov / 2) / max(1, input.size.y), window: input.size) }

    // 카메라에서 본 자리(local) 위에 이만한 이름표를 띄우면 화면에 놓이는 자리.
    private func seat(_ local: V3, _ size: V2, _ input: Inbox) -> CGRect {
        let depth = -local.z, scale = input.size.y * 0.5 / tan(Self.fov / 2) / depth
        guard depth > 1 else { return .null }
        let x = input.size.x * 0.5 + local.x * scale, y = input.size.y * 0.5 - local.y * scale
        return CGRect(x: CGFloat(x - size.x * 0.5), y: CGFloat(y - size.y), width: CGFloat(size.x), height: CGFloat(size.y))
    }

    // 움직임을 줄였을 때 아직 하던 일이 있는지. 걷거나 먹는 중이거나, 화면에 보이는 몸이 아직 다 멈추지 않았다.
    private var stirring: Bool {
        if shoot?.ready == false || stage > 0 && stage < 1 || hold > 0 || hero?.aloft == true || spin != 0 || dish != nil || clock < refuseUntil || hero?.happyUntil ?? 0 > clock { return true }
        return order.contains { id in residents[id].map { !$0.actor.resting || $0.near && !$0.actor.hushed } ?? false }
    }

    private func publish(_ input: Inbox) {
        let back = facing.inverse, tall = 1 / tan(Self.fov / 2), w = input.size.x, h = input.size.y, screen = CGRect(x: 0, y: 0, width: CGFloat(w), height: CGFloat(h))
        var picks: [Pick] = []
        for id in order {
            guard let resident = residents[id], resident.visible else { continue }
            let actor = resident.actor, local = back.act(actor.at + V3(0, actor.crown * 0.5, 0) - eye), depth = -local.z
            var body = CGRect.null
            // 집과 언덕 뒤에 있거나, 주인공을 가려 비워 두었거나, 아주 멀면 이름표로만 누를 수 있다.
            if !resident.hidden, !actor.away, resident.far < 640, depth > 8 {
                let x = (local.x * tall / (depth * aspect) * 0.5 + 0.5) * w, y = (0.5 - local.y * tall / depth * 0.5) * h
                // 멀리 있는 작은 펫도 누를 수 있게 아무리 작아도 이만큼은 된다.
                let halfW = max(actor.reach * 0.82 * tall / depth * 0.5 * h, 10), halfH = max(actor.crown * 0.52 * tall / depth * 0.5 * h, 9)
                body = CGRect(x: CGFloat(x - halfW), y: CGFloat(y - halfH), width: CGFloat(halfW * 2), height: CGFloat(halfH * 2))
            }
            guard body.intersects(screen) || resident.label.intersects(screen) else { continue }
            picks.append(Pick(id: id, name: resident.folk.name, rect: body, label: resident.label, far: resident.far, main: id == current, egg: resident.folk.isEgg))
        }
        picks += goods.picks(lens(input))
        if stage < 0.1, let shutter = photo.pick(lens(input), clear: clear(to: VillagePhoto.stand + V3(0, VillagePhoto.tall * 0.8, 0))) { picks.append(shutter) }
        var egg = Egg(side: side)
        if offered, side == 0, let folk = nest.folk {
            let local = back.act(nest.middle - eye), depth = -local.z, scale = tall / max(1, depth) * 0.5 * h
            // 팻말은 늘 보이고, 알은 가려지지 않았을 때만 누를 수 있다.
            let body = depth > 8 && !blocking && clear(to: nest.middle) ? CGRect(x: CGFloat(w / 2 + local.x * scale - 4.4 * scale), y: CGFloat(h / 2 - local.y * scale - 5.5 * scale), width: CGFloat(8.8 * scale), height: CGFloat(11 * scale)) : .null
            egg.spot = signed.union(body).intersection(screen).integral
            picks.append(Pick(id: folk.id, name: folk.name, rect: body, label: signed, far: simd_length(nest.middle - eye), main: false, egg: true, fresh: true))
        }
        let place = current.flatMap { id in residents[id].map { Place(id: id, at: $0.actor.at, yaw: $0.actor.yaw, turn: turn, tilt: tilt, zoom: zoom, lofty: $0.actor.lofty ? true : nil) } }
        if hero != nil, !rehearsing { drawn += 1 }
        let ready = drawn > 1 && (!waiting || drawn > 24), busy = calm && (stirring || !ready || looking || glideAge < 1 || abs(overSpeed) > 0.005 || abs(reachSpeed) > 0.5 || abs(liftSpeed) > 0.003 || abs(bedSpeed) > 0.5 || light != goal || waiting)
        let flying = hero?.flying == true, tell = board.withLockUnchecked { board -> (() -> Void)? in
            board.picks = picks
            board.egg = egg
            if let place { board.place = place }
            board.busy = busy
            board.flying = flying
            guard ready, !board.ready else { return nil }
            board.ready = true
            return board.onReady
        }
        tell?()
    }
    // 주인공이 들어온 뒤에 그린 장수.
    private var drawn = 0

    // 들어온 식구의 수. 검사(scripts/check-village.swift)와 그림 도구가 읽는다.
    var residentCount: Int { residents.count }
}
