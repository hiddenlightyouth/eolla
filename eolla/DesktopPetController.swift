import AppKit
import SceneKit
import SwiftUI
import os

@MainActor
final class DesktopPetController {
    private let store: PetStore
    private var panel: NSPanel?
    // 끌어 옮기기를 받는 두 창(EOLLA-162). macOS 타일링과 Rectangle 같은 창 정렬 앱은 마우스를 누른 창을 기억했다가
    // 버튼을 쥔 채 그 창이 움직이면 사용자가 창을 끄는 것으로 보고, 화면 가장자리에서 맞출 자리를 보여 주거나 창을 맞췄다.
    // 그래서 끌기가 시작되면 펫 화면을 같은 자리의 다른 창으로 옮겨 그 창을 움직이고, 누르기를 받은 창은 빈 채로 제자리에 둔다.
    // 놓으면 빈 창을 내리고 다음 끌기 때 다시 쓴다.
    private var spare: NSPanel?
    private var pressedPanel: NSPanel?
    // 펫 화면이 옮겨 간 뒤에는 끌기와 놓기 이벤트가 누른 창(빈 창)으로 가므로 앱 안에서 직접 받는다.
    private var dragMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private weak var sceneView: PetSCNView?
    private var routingTimer: Timer?
    private var mouseMonitor: Any?
    private var pressOrigin: NSPoint?
    private var pressMouse: NSPoint?
    // 누르는 중인데 왼쪽 버튼이 떼어져 보이기 시작한 때. 1초 넘게 이어지면 놓기 이벤트를 놓친 것으로 보고 놓는다(EOLLA-275).
    private var looseSince: TimeInterval?
    private var isDragging = false
    private var isTrackingMenu = false
    private var lastHitPoint: NSPoint?
    private var lastMousePoint: NSPoint?
    private var lastHitAt: TimeInterval = 0
    // 돌아다니기. 사용자가 놓아 둔 자리(앵커)에서 옆으로 얼마나 비켜 있는지와 지금 향하는 목표.
    // 위아래로 오르내리던 걸음은 어색하다는 사용자 의견으로 뺐다(2026-11-19). 옆으로만 걷는다.
    private var wandering = false
    private var wanderOffset: CGFloat = 0
    private var wanderTarget: CGFloat?
    private var wanderRuns = false
    private var walkAnchor: NSPoint?
    // 가운데 반대쪽으로 나갔을 때 되돌아올 자리와, 돌아서느라 제자리에 머무는 시각.
    private var wanderReturn: CGFloat?
    private var turnUntil: TimeInterval = 0
    // 방금 내려놓은 자리. 내려앉는 동안에는 저장하지 않고 조금 뒤에 기록한다.
    private var pendingAnchor: NSPoint?
    private var restUntil = Date().addingTimeInterval(4)
    // 걷기 속도(초당 pt). 출발할 때 천천히 붙고 도착할 때 줄어든다. 전에는 첫 프레임부터 끝 프레임까지 같은 속도라
    // 다리가 걸음을 떼기도 전에 몸이 미끄러지고, 도착하면 뚝 멈췄다.
    private var wanderSpeed: CGFloat = 0
    // 걷는 속도를 최고 속도에 대한 비율로 장면에 알린다. 장면이 발 박자에 곱한다(PetSceneController.tick).
    private(set) var stridePace: CGFloat = 1
    // 걷기 자세가 있는 모델인지, 새라면 나는 모습(새가 아니면 nil), 걷는 빠르기(크기 1일 때 초당 pt). 매 프레임 묻으므로 모델 이름이 바뀔 때만 다시 찾는다.
    private var walkable: (model: String, ok: Bool, flight: PetFlight.Style?, pace: CGFloat) = ("", false, nil, 45)
    // 새가 나는 중인 길과 지난 시간(PetFlight). 장면이 같은 값으로 높이와 날갯짓을 그린다(PetSceneController.stepAir). from은 떠난 자리, side는 가는 쪽이다.
    private(set) var flight: (plan: PetFlight, time: Double)?
    private var flightFrom: CGFloat = 0
    private var flightSide: CGFloat = 1
    // 날던 중에 다른 일(먹이, 잠)이 생겼을 때 내려앉으며 조금 더 미끄러져 가는 빠르기(초당 pt)와 넘지 않을 자리. 창이 그 자리에 뚝 멈추지 않게 한다.
    private var coast: (speed: CGFloat, limit: CGFloat)?
    // 참새는 서너 번 콩콩 뛰고, 올빼미는 한참 뒤뚱뒤뚱 걷고 나서 잠깐 멈춰 두리번거린다(PetFlight.Style.stroll). 이번에 이어 갈 거리와, 멈춰 있을 시각이다. 독수리와 갈매기는 멈추지 않고 이어 걷는다.
    private var hopLeft: CGFloat = 0
    private var hopPause: TimeInterval = 0
    private var lastWander = ProcessInfo.processInfo.systemUptime

    func attach(_ view: PetSCNView) { sceneView = view }

    // 새가 높이 날고 있는지를 장면이 프레임마다 알려 준다. 바뀔 때만 발행한다.
    func soar(_ high: Bool) {
        if store.motion.soaring != high { store.motion.soaring = high }
    }

    // 새가 깃을 고르거나 목욕하거나 기지개를 켜는 중인지. 장면이 프레임마다 알려 준다. 그동안은 걷기 시작하지 않는다.
    // 새는 몇 초마다 이런 짓을 해서, 하다 말고 걸어가는 일이 잦았다. 길어야 3초라 끝나면 바로 걷는다.
    private var engaged = false
    func engage(_ acting: Bool) { engaged = acting }

    // 창이 클릭을 뒤 앱으로 흘려보낼지 정한다. 값이 바뀔 때만 넣는다.
    // AppKit은 같은 값을 다시 넣어도 창 서버에 창 태그를 새로 보내서, 매 프레임과 다른 앱 위의 마우스 이동마다
    // 창 서버 트랜잭션과 펜스가 생겼다(설치한 앱을 sample로 확인, 2026-11-17).
    private func passThrough(_ ignores: Bool) {
        guard let panel, panel.ignoresMouseEvents != ignores else { return }
        panel.ignoresMouseEvents = ignores
    }

    // force는 누르기가 끝났을 때나 화면이 바뀌었을 때처럼 바로 다시 봐야 할 때 준다.
    func refreshMouseRouting(force: Bool = false) {
        guard let panel, panel.isVisible else { return }
        // 자신의 펫에서 누르기 시작했다면 윤곽을 벗어나도 놓을 때까지 입력을 유지한다.
        if pressOrigin != nil || isTrackingMenu {
            // 끄는 도중 Mission Control이나 화면 잠금이 끼면 놓기 이벤트가 오지 않아, 펫이 누르는 중으로 굳어 창 영역의 클릭을 가로채고 걷지 않았다(EOLLA-275).
            // 트랙패드의 탭 클릭과 세 손가락 끌기는 이벤트 사이에 버튼이 떼어져 보일 수 있어 바로 놓지 않고 1초를 기다린다.
            if pressOrigin != nil, !isTrackingMenu, NSEvent.pressedMouseButtons & 1 == 0 {
                let now = ProcessInfo.processInfo.systemUptime
                if let since = looseSince, now - since > 1 {
                    endPress()
                    return
                }
                if looseSince == nil { looseSince = now }
            } else {
                looseSince = nil
            }
            passThrough(false)
            return
        }
        // 뒤 앱에서 시작한 드래그는 펫 위로 지나가도 가로채지 않는다.
        guard NSEvent.pressedMouseButtons == 0, let sceneView else {
            passThrough(true)
            return
        }
        let mousePoint = NSEvent.mouseLocation
        let windowPoint = panel.convertPoint(fromScreen: mousePoint)
        let point = sceneView.convert(windowPoint, from: nil)
        // 커서가 창 밖이면 표면을 볼 필요가 없다.
        guard sceneView.bounds.contains(point) else {
            passThrough(true)
            lastHitPoint = nil
            return
        }
        // 표면 판정은 장면을 잠그고 블록을 훑는다. 커서가 펫 위에 있을 때(내려놓은 직후가 늘 그렇다) 매 프레임 하면 펫의 움직임이 끊겨 보였다.
        // 창만 움직이는 경우는 초당 12번, 실제 마우스 이동은 30번까지 검사한다.
        let now = ProcessInfo.processInfo.systemUptime
        let mouseMoved = mousePoint != lastMousePoint
        let interval = mouseMoved ? 1.0 / 30 : point == lastHitPoint ? 1 : 1.0 / 12
        if !force, now - lastHitAt < interval { return }
        lastMousePoint = mousePoint
        lastHitPoint = point
        lastHitAt = now
        let over = sceneView.containsPet(at: point)
        passThrough(!over)
        // 펫 표면 위에서 커서를 좌우로 문지르면 쓰다듬기다(PetStore.rub).
        if over, mouseMoved { store.rub(x: mousePoint.x) }
    }

    // 돌아다니는 동안 창은 자리가 실제로 바뀔 때만 옮긴다. 매 프레임 같은 자리에 다시 놓으면 메인 스레드와 창 서버만 바쁘다(출시 전 점검, 2026-11-17).
    // 창은 정수 pt에만 놓인다. 레티나에서 0.5pt를 주어도 창 서버가 정수로 맞춰, 초당 45pt(60Hz에서 프레임마다 0.75pt)로 걸으면
    // 1, 1, 1, 0pt처럼 네 프레임에 한 번 멈칫했다(EOLLA-206, 화면 캡처로 측정). 창은 정수 pt로 옮기고 남는 소수는 장면 안에서 옮긴다(walkNudge).
    private var walkNudgeAt: (origin: NSPoint, x: CGFloat)?
    private func moveWhileWalking(_ panel: NSPanel, to point: NSPoint) {
        let snapped = NSPoint(x: point.x.rounded(), y: point.y.rounded())
        if panel.frame.origin != snapped { panel.setFrameOrigin(snapped) }
        walkNudgeAt = (panel.frame.origin, point.x - panel.frame.origin.x)
    }

    // 걷는 자리와 창 자리의 차이(pt, 1보다 작다). 장면이 펫을 그만큼 옆으로 옮겨 그린다(PetSceneController.tick).
    // 끌기나 화면 맞추기처럼 다른 일로 창이 옮겨지면 0이 된다.
    var walkNudge: CGFloat {
        guard let panel, let nudge = walkNudgeAt, panel.frame.origin == nudge.origin else { return 0 }
        return nudge.x
    }

    private func startMouseRouting() {
        guard routingTimer == nil else { return }
        // 움직이는 장면은 display link에서 검사한다. 멈춘 장면의 윤곽만 초당 한 번 확인한다.
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.refreshMouseMonitor()
                self.recoverStalledScene()
                // 장면이 움직이는 동안은 display link가 매 프레임 검사하므로 건너뛴다. 프레임 구동이 없을 때만 일한다.
                guard self.store.reducedMotion || self.store.renderRest else { return }
                self.refreshMouseRouting()
            }
        }
        timer.tolerance = 0.3
        RunLoop.main.add(timer, forMode: .common)
        routingTimer = timer
        refreshMouseMonitor()
    }

    // 다른 앱에서 마우스를 움직일 때마다 받는 감시는 프레임 구동이 없을 때(움직임 줄이기, 그리기를 멈춘 동안)만 건다.
    // 장면이 움직이는 동안은 display link가 매 프레임 검사하므로 필요 없고, 걸어 두면 마우스를 움직일 때마다 앱이 깨어났다.
    private func refreshMouseMonitor() {
        let wanted = store.reducedMotion || store.renderRest
        if wanted, mouseMonitor == nil {
            mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshMouseRouting() }
            }
        } else if !wanted, let monitor = mouseMonitor {
            NSEvent.removeMonitor(monitor)
            mouseMonitor = nil
        }
    }

    // 사용자가 컴퓨터를 쓰는 동안(기분이 평소일 때) 놓아 둔 자리 양옆으로 조금씩 걷는다.
    // 한 번에 40에서 110pt를 걷고 6에서 15초 쉰다. 거리는 펫 크기에 비례하고, 자리에서 110pt(새는 170pt) 넘게 벗어나지 않는다.
    private func startWandering() {
        guard !wandering else { return }
        lastWander = ProcessInfo.processInfo.systemUptime
        wandering = true
    }

    private func stopWandering() {
        wandering = false
        wanderTarget = nil
        wanderReturn = nil
        flight = nil
        coast = nil
        walkAnchor = nil
        if store.walking != 0 { store.walking = 0 }
    }

    // 걷는 속도(초당 pt, 크기 배율을 곱하기 전). 배고프거나 목마르면(시무룩) 느릿느릿 걷는다. 장면이 이 속도로 발 박자와 다리 각도를 정한다(PetSceneController.footing).
    // walk는 평소에 걷는 빠르기다. 독수리는 서두르지 않는다(PetSceneController.pace).
    static func pace(runs: Bool, sulky: Bool, walk: CGFloat = 45) -> CGFloat { runs ? 110 : sulky ? walk * 26 / 45 : walk }

    // PetSceneController의 display link에서 부른다. 별도 30 Hz 타이머를 두지 않는다.
    // surge는 한 걸음 안에서 빨라졌다 느려지는 비율이다(물범, PetSceneController.crawlSurge). 발 박자(stridePace)는 이 값을 곱하기 전 속도에 맞춘다.
    func advanceWandering(surge: CGFloat = 1) {
        guard wandering else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = CGFloat(min(now - lastWander, 0.1))
        lastWander = now
        guard let panel else { return }
        // 값싼 것부터 본다. 모델 이름은 종족 데이터와 문자열을 거쳐 만들어지므로 맨 뒤에서, 바뀌었을 때만 찾는다.
        var free = pressOrigin == nil && !isTrackingMenu && store.mood.roams && store.meal == nil && store.work == nil && !store.petting && !store.hatching && !store.reducedMotion
        if free {
            let model = store.modelID
            if walkable.model != model { walkable = (model, PetSceneController.hasModel(model + "-walk"), PetSceneController.flight(model), PetSceneController.pace(model)) }
            free = walkable.ok
        }
        guard free else {
            wanderSpeed = 0
            // 멈춘 자리에서 그대로 쉰다. 다시 걸을 수 있게 되면 잠깐 숨을 고른 뒤 걷는다.
            // 날던 새는 그 자리에서 내려앉는다(PetSceneController.stepAir).
            wanderTarget = nil
            wanderReturn = nil
            if let trip = flight {
                let scale = store.habitat.preferences.size, ahead = trip.plan.travelled(at: trip.time + 0.02) - trip.plan.travelled(at: trip.time)
                // 날아오르려고 웅크린 동안은 아직 가지 않았으니 그 자리에 그대로 있는다.
                if ahead > 0 { coast = (flightSide * ahead / 0.02 * scale, flightFrom + flightSide * trip.plan.distance * scale) }
                flight = nil
            }
            // 손에 잡힌 새는 바로 멈춘다.
            if pressOrigin != nil || store.reducedMotion { coast = nil }
            if let slide = coast, let walkAnchor {
                let next = wanderOffset + slide.speed * elapsed
                wanderOffset = slide.speed > 0 ? min(next, slide.limit) : max(next, slide.limit)
                let speed = slide.speed * exp(-elapsed / 0.12)
                coast = abs(speed) < 4 ? nil : (speed, slide.limit)
                moveWhileWalking(panel, to: NSPoint(x: walkAnchor.x + wanderOffset, y: walkAnchor.y))
            }
            if store.walking != 0 { store.walking = 0 }
            restUntil = max(restUntil, Date().addingTimeInterval(3))
            return
        }
        coast = nil
        let scale = store.habitat.preferences.size
        if let trip = flight {
            let time = trip.time + Double(elapsed)
            wanderOffset = flightFrom + flightSide * trip.plan.travelled(at: time) * scale
            if let walkAnchor { moveWhileWalking(panel, to: NSPoint(x: walkAnchor.x + wanderOffset, y: walkAnchor.y)) }
            guard time >= trip.plan.length else { flight = (trip.plan, time); return }
            flight = nil
            if let back = wanderReturn {
                // 가운데 반대쪽으로 날았으면 돌아서서 몇 번 콩콩 뛰어(참새가 아니면 걸어서) 돌아온다.
                wanderReturn = nil
                wanderTarget = back
                wanderSpeed = 0
                hopLeft = abs(back - wanderOffset)
                turnUntil = now + turnTime(0.3)
                store.walking = back > wanderOffset ? 1 : -1
            } else {
                store.walking = 0
                restUntil = Date().addingTimeInterval(.random(in: 6...15))
            }
        } else if let target = wanderTarget {
            // 되돌아서는 동안은 제자리에서 몸만 돌린다. 발은 천천히 디딘다. 갈매기는 앞으로 내딛지 않고 발을 동동 구르며 돌아선다(PetGull).
            guard now >= turnUntil else { stridePace = walkable.flight == .gull ? 0 : 0.35; return }
            // 걷기는 초당 45pt(참새가 아닌 새는 더 느리다, PetSceneController.pace), 달리기는 110pt(크기 배율 곱)다. 0.15초쯤에 걸쳐 그 속도에 붙고(걸음이 커지는 박자와 같다),
            // 남은 거리가 걸음 몇 개(12pt) 안쪽이면 절반 가까이까지 줄인다.
            let distance = target - wanderOffset
            if let stroll = walkable.flight?.stroll {
                if now < hopPause { stridePace = 0; return }
                if hopLeft <= 0, abs(distance) > 18 * scale {
                    hopPause = now + .random(in: stroll.pause)
                    hopLeft = .random(in: stroll.length) * scale
                    wanderSpeed = 0
                    stridePace = 0
                    return
                }
            }
            let top = Self.pace(runs: wanderRuns, sulky: !store.craving.isEmpty, walk: walkable.pace) * scale
            wanderSpeed += (top - wanderSpeed) * min(1, elapsed * 7)
            // 참새는 뛰다가 콕 멈추고, 올빼미는 멈춰 둘러볼 때도 걸음을 늦춘다.
            let left = walkable.flight == .owl && abs(distance) - hopLeft > 18 * scale ? max(0, hopLeft) : abs(distance)
            let brake = max(0.45, min(1, left / (12 * scale)))
            let pace = max(wanderSpeed * brake, 8 * scale)
            let step = pace * surge * elapsed
            // 발 박자를 실제 속도에 맞춘다. 출발과 도착에서 몸은 느린데 발만 바빠 미끄러져 보였다.
            stridePace = max(walkable.flight == .gull ? 0.05 : 0.35, min(1, pace / top))
            hopLeft -= step
            if abs(distance) <= step, let back = wanderReturn {
                // 가운데 반대쪽으로 나갔으면 쉬지 않고 돌아서서 되돌아온다. 걸음을 가운데 쪽에서 끝내야 앉은 뒤에 다시 돌아서지 않는다.
                wanderOffset = target
                wanderReturn = nil
                wanderTarget = back
                turnUntil = now + turnTime(0.35)
                wanderSpeed = 0
                let direction = (back > wanderOffset ? 1 : -1) * (wanderRuns ? 2 : 1)
                if store.walking != direction { store.walking = direction }
            } else if abs(distance) <= step {
                wanderOffset = target
                wanderTarget = nil
                wanderSpeed = 0
                store.walking = 0
                restUntil = Date().addingTimeInterval(.random(in: 6...15))
            } else {
                wanderOffset += distance > 0 ? step : -step
                let direction = (distance > 0 ? 1 : -1) * (wanderRuns ? 2 : 1)
                if store.walking != direction { store.walking = direction }
            }
            if let walkAnchor { moveWhileWalking(panel, to: NSPoint(x: walkAnchor.x + wanderOffset, y: walkAnchor.y)) }
        } else if Date() >= restUntil, !engaged {
            // 화면 가장자리와 앵커 둘레 안에서 갈 수 있는 쪽으로 걷는다. 갈 곳이 좁으면 이번에는 쉰다. 열 번에 한 번 달리고, 기분 좋을 때(PetStore.feelsLively)는 세 번에 한 번 달린다.
            let (low, high) = wanderLimits(size: panel.frame.size)
            if let style = walkable.flight, takeOff(style, low: low, high: high, scale: scale, panel: panel) { return }
            let length = CGFloat.random(in: 40...110) * scale
            var direction: CGFloat = Bool.random() ? 1 : -1
            if wanderOffset + direction * length > high || wanderOffset + direction * length < low { direction = -direction }
            // 앉으면 화면 가운데 쪽을 본다(PetSceneController.updateFacing). 걸음이 가운데 반대쪽에서 끝나면 앉자마자 다시 돌아서서 어색하다.
            // 가운데 쪽으로는 가운데를 넘지 않게 걷고, 반대쪽으로는 나갔다가 절반 넘게 되돌아온다. gap은 가운데까지의 거리다(양수면 오른쪽).
            let gap = (panel.screen ?? NSScreen.main).map { $0.frame.midX - panel.frame.midX } ?? 0
            var plan: (target: CGFloat, back: CGFloat?)?
            for side in [direction, -direction] {
                var target = min(high, max(low, wanderOffset + side * length))
                var back: CGFloat?
                // 정확히 가운데에 있으면(gap이 0) 어느 쪽으로 가도 가운데를 등지므로 되돌아온다.
                if gap * side > 0 {
                    target = gap > 0 ? min(target, wanderOffset + gap) : max(target, wanderOffset + gap)
                } else {
                    back = target - (target - wanderOffset) * CGFloat.random(in: 0.5...1)
                }
                if abs(target - wanderOffset) >= 20 * scale { plan = (target, back); break }
            }
            if let plan {
                walkAnchor = anchor(size: panel.frame.size)
                // 새는 달리는 대신 난다(takeOff).
                wanderRuns = walkable.flight == nil && store.craving.isEmpty && Double.random(in: 0..<1) < (store.feelsLively ? 1.0 / 3 : 0.1)
                if let stroll = walkable.flight?.stroll { hopLeft = .random(in: stroll.length) * scale }
                wanderTarget = plan.target
                wanderReturn = plan.back
                // 앉아 있을 때는 화면 가운데 쪽을 본다. 그 반대로 출발하면 먼저 제자리에서 돌아선다. 바로 걸으면 0.3초쯤 뒷걸음질했다.
                // 같은 쪽으로 출발해도 일어서는 동안(PetSceneController.beginMorph, 0.16초) 잠깐 기다린다. 창이 바로 움직이면 앉은 몸이 미끄러져 보였다.
                let side: CGFloat = plan.target > wanderOffset ? 1 : -1
                turnUntil = now + (gap != 0 && (side > 0) != (gap > 0) ? turnTime(0.35) : walkable.flight == .gull ? 0.25 : 0.2)
                store.walking = Int(side) * (wanderRuns ? 2 : 1)
            } else {
                restUntil = Date().addingTimeInterval(.random(in: 6...15))
            }
        }
    }

    // 제자리에서 돌아설 때 기다리는 시간. 독수리와 갈매기는 천천히 돌아서므로 더 기다린다(PetSceneController.stepTurn). usual은 다른 펫의 시간이다.
    private func turnTime(_ usual: TimeInterval) -> TimeInterval {
        switch walkable.flight {
        case .eagle: 0.6
        case .gull: 0.42
        default: usual
        }
    }

    // 새가 날아서 자리를 옮긴다. 참새는 옮길 때 다섯 번에 세 번, 기분 좋을 때(PetStore.feelsLively)는 열 번에 아홉 번 난다. 나머지는 콩콩 뛴다. 배고프거나 목마르면 날지 않고 천천히 뛴다.
    // 독수리는 도도하게 걷는 모습도 보여 주려고 절반(기분 좋을 때는 넷에 셋)만 난다. 아직 날지 못하는 아기 독수리는 대개 걷고 가끔 파닥이며 뛴다.
    // 갈매기와 올빼미는 걸어 다니기도 좋아한다. 두 번에 한 번, 기분 좋을 때는 다섯 번에 네 번 난다.
    // 가운데 반대쪽을 보고 내려앉게 되면 다시 돌아서서 몇 번 뛰어 돌아온다(걷기와 같은 까닭). 날 만큼 넓은 쪽이 없으면 날지 않고 false를 돌려준다.
    private func takeOff(_ style: PetFlight.Style, low: CGFloat, high: CGFloat, scale: CGFloat, panel: NSPanel) -> Bool {
        let stage = PetSceneController.stage(walkable.model), reach = PetFlight.reach(stage, style: style)
        let often = switch style {
        case .sparrow: store.feelsLively ? 0.9 : 0.6
        case .eagle: stage == "baby" ? 0.3 : store.feelsLively ? 0.75 : 0.5
        case .gull, .owl: store.feelsLively ? 0.8 : 0.5
        }
        guard store.craving.isEmpty, Double.random(in: 0..<1) < often else { return false }
        let first: CGFloat = Bool.random() ? 1 : -1
        for side in [first, -first] {
            let room = (side > 0 ? high - wanderOffset : wanderOffset - low) / scale
            guard room >= reach.lowerBound else { continue }
            let distance = CGFloat.random(in: reach.lowerBound...min(reach.upperBound, room))
            // gap은 화면 가운데까지의 거리다(양수면 오른쪽). 앉으면 가운데 쪽을 본다.
            let gap = (panel.screen ?? NSScreen.main).map { $0.frame.midX - panel.frame.midX } ?? 0
            let turning = gap * side < 0
            flight = (PetFlight.trip(stage, distance: distance, turning: turning, style: style, ceiling: PetSceneController.ceiling(walkable.model, outfits: store.sceneOutfits)), 0)
            flightFrom = wanderOffset
            flightSide = side
            // 가운데를 지나쳐 내려앉는 거리. 그보다 많이 돌아오면 가운데를 다시 등진다.
            let over = distance - gap * side / scale
            wanderReturn = over > 2 ? wanderOffset + side * (distance - min(over, distance * 0.5, .random(in: 24...40))) * scale : nil
            walkAnchor = anchor(size: panel.frame.size)
            wanderSpeed = 0
            store.walking = side > 0 ? 2 : -2
            return true
        }
        return false
    }

    // 사용자가 놓아 둔 자리. 옮긴 적이 없으면 화면 오른쪽 아래다.
    // 기준은 메뉴 막대가 있는 첫 화면이다. NSScreen.main은 앞에 있는 창의 화면을 따라가서, 옮긴 적 없는 펫이 다른 모니터로 건너뛰었다.
    private func anchor(size: NSSize) -> NSPoint {
        let frame = NSScreen.screens.first?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        if let pendingAnchor { return clamped(pendingAnchor, size: size) }
        return clamped(NSPoint(x: store.habitat.preferences.positionX ?? frame.maxX - size.width - 32,
                               y: store.habitat.preferences.positionY ?? frame.minY + 24), size: size)
    }

    private func wanderLimits(size: NSSize) -> (CGFloat, CGFloat) {
        // 나는 새는 걷는 친구보다 멀리까지 다녀온다.
        let model = store.modelID
        let range = (PetSceneController.flight(model).map { PetFlight.roam(PetSceneController.stage(model), style: $0) } ?? 110) * store.habitat.preferences.size
        let point = anchor(size: size)
        let screen = NSScreen.screens.first { $0.visibleFrame.intersects(NSRect(origin: point, size: size)) }?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        let slack = size.width * Self.edgeSlack
        return (min(0, max(-range, screen.minX - slack - point.x)), max(0, min(range, screen.maxX + slack - size.width - point.x)))
    }

    private func placed(size: NSSize) -> NSPoint {
        let (low, high) = wanderLimits(size: size)
        wanderOffset = min(high, max(low, wanderOffset))
        let point = anchor(size: size)
        return NSPoint(x: point.x + wanderOffset, y: point.y)
    }

    private func stopMouseRouting() {
        routingTimer?.invalidate()
        routingTimer = nil
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        mouseMonitor = nil
        if isDragging { store.hold(false) }
        settleHandOff()
        pressOrigin = nil
        pressMouse = nil
        isDragging = false
        passThrough(true)
    }

    func stop() {
        commitAnchor()
        stopMouseRouting()
        stopWandering()
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        panel?.orderOut(nil)
    }

    func beginPress(at mouse: NSPoint) {
        pressOrigin = origin
        pressMouse = mouse
        looseSince = nil
        isDragging = false
        passThrough(false)
    }

    func drag(to mouse: NSPoint) {
        guard let origin = pressOrigin, let initial = pressMouse else { return }
        looseSince = nil
        let dx = mouse.x - initial.x
        let dy = mouse.y - initial.y
        guard isDragging || hypot(dx, dy) >= 4 else { return }
        if !isDragging {
            isDragging = true
            handOff()
            store.hold(true)
        }
        move(to: NSPoint(x: origin.x + dx, y: origin.y + dy), finish: false)
    }

    func endPress() {
        guard pressOrigin != nil else { return }
        if isDragging {
            move(to: origin, finish: true)
            store.hold(false)
        } else { store.greet() }
        let dropped = isDragging
        pressOrigin = nil
        pressMouse = nil
        isDragging = false
        settleHandOff()
        if dropped {
            // 내려앉는 동안에는 표면을 다시 보지 않는다. 커서는 그대로 펫 위에 있으므로 입력만 계속 받는다.
            // 놓는 순간의 표면 판정은 장면을 잠가서 내려앉는 첫 프레임을 늦췄다.
            passThrough(false)
            lastHitAt = ProcessInfo.processInfo.systemUptime + 0.35
        } else {
            refreshMouseRouting(force: true)
        }
    }

    func trackContextMenu(_ action: () -> Void) {
        isTrackingMenu = true
        defer { isTrackingMenu = false; refreshMouseRouting(force: true) }
        action()
    }

    func greet() { store.greet() }
    var isEggWaiting: Bool { store.isEggWaiting }
    var canFeed: Bool { store.canFeed }
    func foods(_ kind: PetFood.Kind) -> [PetFood] { store.foods(kind) }
    func feed(_ id: String) { store.feed(id, side: feedingSide) }
    var menuFoods: [PetMenuFood] { store.menuFoods }
    func useItem(_ food: PetMenuFood) { store.useMenuFood(food) }

    // 음식은 앵커 둘레와 화면 안에서 더 넓게 남은 쪽에 떨어진다. 걸어가도 범위를 벗어나지 않게 한다.
    // 그 쪽에 먹이까지 다 걸어갈 자리(6칸, 기본 크기에서 30pt)가 있으면 앉아서 바라보는 쪽(화면 가운데 쪽, PetSceneController.updateFacing)에 떨어뜨린다.
    // 전에는 넓은 쪽만 보고 정해, 화면 가운데의 반대쪽에서 먹으면 다 먹고 앉은 채로 반대쪽까지 통째로 돌아앉았다(EOLLA-308).
    var feedingSide: Int {
        guard let panel else { return 1 }
        let (low, high) = wanderLimits(size: panel.frame.size)
        let right = high - wanderOffset, left = wanderOffset - low
        if let screen = panel.screen ?? NSScreen.main, screen.frame.width > 0 {
            let toward = screen.frame.midX >= panel.frame.midX ? 1 : -1
            // 6칸은 창 높이(장면 36칸 남짓)의 6분의 1을 넘지 않는다. 크기 설정을 키우면 창과 함께 커진다.
            if (toward > 0 ? right : left) >= panel.frame.height / 6 { return toward }
        }
        return right >= left ? 1 : -1
    }

    // 먹이까지 걷는 동안 창을 출발 자리에서 points만큼 옮긴다(EOLLA-288). 돌아다닐 때처럼 정수 pt로 옮기고 남는 소수는 walkNudge로 넘긴다.
    // 화면 끝에 막히면 덜 옮기고, 실제로 옮긴 거리(pt)를 돌려준다. 장면은 나머지만큼 펫을 창 안에서 옮긴다.
    private var mealStart: (offset: CGFloat, anchor: NSPoint)?

    // 먹이 쪽(side)으로 창이 더 갈 수 있는 거리(pt).
    func mealRoom(side: CGFloat) -> CGFloat {
        guard let panel else { return 0 }
        let (low, high) = wanderLimits(size: panel.frame.size)
        return max(0, side > 0 ? high - wanderOffset : wanderOffset - low)
    }
    // 음식을 떨어뜨리기 전에 창을 먼저 옮길 때도 쓴다(EOLLA-307).
    func mealWalk(to points: CGFloat) -> CGFloat {
        guard let panel else { return 0 }
        let start = mealStart ?? (wanderOffset, anchor(size: panel.frame.size))
        mealStart = start
        // 끌기 시작하면 장면이 먹기를 끝낼 때까지 한두 프레임이 남는다. 그동안 창을 먹이 쪽 자리로 되돌려 커서와 다투지 않게 한다.
        guard !isDragging else { return wanderOffset - start.offset }
        let (low, high) = wanderLimits(size: panel.frame.size)
        let before = panel.frame.origin.x
        wanderOffset = min(high, max(low, start.offset + points))
        moveWhileWalking(panel, to: NSPoint(x: start.anchor.x + wanderOffset, y: start.anchor.y))
        // 누르고 있는 동안 창이 옮겨지면 끌기 기준점도 같이 옮긴다. 그대로 두면 끌기 시작할 때 창이 누른 때 자리로 돌아가 펫이 커서에서 비켜났다.
        if let press = pressOrigin { pressOrigin = NSPoint(x: press.x + panel.frame.origin.x - before, y: press.y) }
        return wanderOffset - start.offset
    }

    // 장면에서 먹이를 향해 걸어간 거리 가운데 창이 아직 옮기지 않은 만큼을 옮기고, 장면 안의 펫은 제자리로 돌아온다. shift는 창 높이에 대한 비율이다.
    // 걷는 동안 창이 따라가므로(mealWalk) 보통 0이다. 관리 창처럼 창이 따라가지 않는 화면에서 걸었을 때와,
    // 음식을 멀리 떨어뜨리려고 창을 먼저 옮긴 뒤 펫이 그만큼 걷기 전에 끝났을 때(끌기 등, EOLLA-307)만 남는다.
    // 창은 걸을 때처럼 정수 pt로 놓고 남는 소수는 walkNudge로 넘긴다. 전에는 계산 오차만 남아도 창을 소수 자리에 다시 놓아
    // walkNudge가 0이 되면서 펫이 반 pt쯤 툭 움직였다.
    func mealEnded(_ id: Int, shift: CGFloat) {
        mealStart = nil
        if let panel, shift != 0 {
            let dx = shift * panel.frame.height
            wanderOffset += dx
            if isDragging {
                // 끌어서 먹기가 끝났으면 창은 커서를 따라가는 중이다. 놓아 둔 자리로 돌리지 않고 지금 자리에서 옮긴다(EOLLA-307).
                panel.setFrameOrigin(NSPoint(x: panel.frame.origin.x + dx, y: panel.frame.origin.y))
            } else {
                moveWhileWalking(panel, to: placed(size: panel.frame.size))
            }
            // 누르고 있으면 끌기 기준점도 같이 옮긴다. 그대로 두면 다음 끌기에서 창이 옮기기 전 자리로 돌아가 펫이 커서에서 그만큼 비켜났다.
            if let press = pressOrigin { pressOrigin = NSPoint(x: press.x + dx, y: press.y) }
        }
        restUntil = Date().addingTimeInterval(.random(in: 6...15))
        store.finishMeal(id)
    }
    func hide() { store.updatePreferences { $0.visible = false } }

    init(store: PetStore) {
        self.store = store
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.sync() }
        }
    }

    func sync() {
        // 튜토리얼 동안은 관리 창 카드에 펫이 나오므로 바탕화면 펫을 잠깐 숨긴다(PetStore.desktopShown).
        guard store.current != nil, store.desktopShown else {
            stopMouseRouting()
            stopWandering()
            panel?.orderOut(nil)
            return
        }
        let size = NSSize(width: 220 * store.habitat.preferences.size, height: 180 * store.habitat.preferences.size)
        var created = false
        if panel == nil {
            let window = Self.makePanel(size: size)
            // 창 크기는 설정의 크기 배율로 직접 정한다. 호스팅 뷰가 내용 크기에 맞춘 제약을 창에 걸지 않게 한다.
            // 걸어 두면 크기를 바꿀 때 제약 갱신이 되풀이될 수 있다.
            window.contentView = makeContent()
            panel = window
            created = true
        }
        guard let panel else { return }
        // 화면 공유와 녹화에서 숨기기(설정, 기본 꺼짐). 켜면 다른 앱이 이 창을 화면 캡처에 넣지 못한다.
        let hidden = store.habitat.preferences.hideInShares == true
        for window in [panel, spare].compactMap({ $0 }) where (window.sharingType == .none) != hidden {
            window.sharingType = hidden ? .none : .readOnly
        }
        let frame = NSRect(origin: placed(size: size), size: size)
        if panel.frame != frame {
            // 슬라이더를 끄는 이벤트 안에서 불리므로 바로 그리지 않고 다음 화면 갱신에 맡긴다.
            panel.setFrame(frame, display: false)
            walkAnchor = anchor(size: size)
        }
        if !panel.isVisible {
            if created { panel.orderFrontRegardless() } else { reattach(panel) }
        }
        startMouseRouting()
        if store.reducedMotion { stopWandering() } else { startWandering() }
        refreshMouseRouting(force: true)
    }

    private func makeContent() -> NSView {
        let hosting = NSHostingView(rootView: DesktopPetView(store: store, motion: store.motion, controller: self))
        hosting.sizingOptions = []
        return hosting
    }

    private static func makePanel(size: NSSize) -> NSPanel {
        let window = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.ignoresMouseEvents = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .floating
        // 전체 화면 공간에는 따라 들어가지 않는다.
        // 바탕화면처럼 제자리에 둔다(stationary). 없으면 "배경화면을 클릭하여 데스크탑 보기"(Sonoma 이후, Tahoe 기본)와 Mission Control이
        // 다른 창처럼 펫을 화면 밖으로 치웠다. 바탕화면을 보려고 누르면 바탕화면에 사는 펫이 사라졌다(EOLLA-210, Tahoe 26.6.2 VM).
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenNone, .stationary]
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = false
        return window
    }

    // 끌기가 시작될 때 펫 화면을 같은 자리의 다른 창으로 옮긴다(EOLLA-162, 이유는 spare 설명).
    // 새 창을 먼저 띄운 뒤 같은 이벤트 안에서 내용을 옮기므로 두 창의 변화가 한 화면 갱신에 함께 반영된다.
    // 새 창에 먼저 넣어야 뷰가 창 없는 상태를 거치지 않는다. 누른 창을 먼저 비우면 그 사이에 장면이 멈췄다가 다시 돌았다
    // (PetSCNView.refreshPlaying, 작은 AppKit 프로그램으로 콜백 순서를 확인).
    private func handOff() {
        guard pressedPanel == nil, let from = panel, let content = from.contentView else { return }
        let to = spare ?? Self.makePanel(size: from.frame.size)
        spare = nil
        to.sharingType = from.sharingType
        to.setFrame(from.frame, display: false)
        to.ignoresMouseEvents = false
        to.orderFrontRegardless()
        // 장면 뷰는 새 창에서 첫 프레임을 그리기 전까지 한 프레임 비어 보였다(화면 녹화로 확인). 옮기기 직전 모습을 누른 창에
        // 그림으로 남겨 그 틈을 덮고, 새 창에서 두 프레임을 그린 뒤 지운다. 그리기가 멈춰 있어도 0.25초 뒤에는 지운다.
        // 움직임 줄이기처럼 매 프레임 그리지 않을 때는 그린 횟수로는 너무 일찍 지워 한 프레임 비었다(화면 녹화로 확인).
        // 이때는 들린 자세도 앉은 모습 그대로라 겹쳐도 티가 나지 않으므로 0.08초 뒤에 지운다.
        let holder = NSView()
        var ghost: NSImageView?
        if let sceneView, sceneView.window === from {
            let image = NSImageView(frame: sceneView.convert(sceneView.bounds, to: nil))
            image.image = sceneView.snapshot()
            image.imageScaling = .scaleAxesIndependently
            image.setAccessibilityElement(false)
            holder.addSubview(image)
            ghost = image
        }
        to.contentView = content
        from.contentView = holder
        if let ghost {
            let clear: () -> Void = { [weak ghost] in ghost?.removeFromSuperview() }
            if let sceneView, sceneView.isPlaying {
                sceneView.afterFrames(2, clear)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: clear)
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: clear)
            }
        }
        pressedPanel = from
        panel = to
        dragMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp]) { [weak self] event in
            let up = event.type == .leftMouseUp
            MainActor.assumeIsolated {
                if up { self?.endPress() } else { self?.drag(to: NSEvent.mouseLocation) }
            }
            return event
        }
    }

    // 펫 화면을 같은 자리의 다른 창(spare)으로 옮겨 띄우고 지금 창은 내린다. 숨겼던 펫을 다시 보일 때와
    // 장면이 새 프레임을 받지 못할 때(recoverStalledScene) 부른다.
    // 펫을 숨긴 채 Mac이 잠자기에 들어갔다 깨고 나서 같은 창을 다시 띄우면, 창은 보이는데 장면이 새 프레임을 그리지 않아
    // 펫이 굳어 있었다(EOLLA-331, 2026-12-14 실기 로그: 11:38 숨김, 13:09 덮개 닫아 잠자기, 13:23 깨어남, 13:47 다시 보이기 뒤 55초 굳음).
    // 그동안 SceneKit은 "child is already inserted in a tree" 오류를 냈고, 끌어서 다른 창으로 옮기자(handOff) 바로 풀렸다.
    // 장면 뷰가 다른 창에 다시 붙으면 화면 갱신 신호와 그리기가 그 창의 화면에 새로 맞춰진다. 숨기기와 다시 보이기만으로는 생기지 않았다.
    private func reattach(_ from: NSPanel) {
        guard let content = from.contentView else {
            from.orderFrontRegardless()
            return
        }
        let to = spare ?? Self.makePanel(size: from.frame.size)
        to.sharingType = from.sharingType
        to.setFrame(from.frame, display: false)
        to.ignoresMouseEvents = from.ignoresMouseEvents
        // handOff처럼 새 창을 먼저 띄운 뒤 내용을 옮겨, 장면 뷰가 창 없는 상태를 거치지 않고 보이는 창에 바로 붙게 한다.
        to.orderFrontRegardless()
        to.contentView = content
        from.contentView = NSView()
        from.orderOut(nil)
        from.ignoresMouseEvents = true
        spare = from
        panel = to
    }

    // 펫 화면을 새로 만들어 같은 창에 넣는다. 잠자기에서 깬 뒤 장면 뷰의 화면 갱신 신호(SceneKit이 안에서 쓰는 CVDisplayLink)가
    // 켜진 채로 더는 오지 않는 일이 있다. 그 신호는 장면 뷰가 사라질 때까지 바뀌지 않아, 창을 옮기거나 재생을 껐다 켜거나 떼었다 붙여도
    // 살아나지 않았고 새로 만든 뷰만 그렸다(굳어 있는 앱에 디버거를 붙여 확인, 2026-12-31).
    private(set) var renewing = false
    private func renew(_ panel: NSPanel) {
        // 옛 장면이 새 장면과 함께 창을 옮기지 않게 먼저 멈춘다.
        if let old = sceneView {
            old.interaction = nil
            old.isPlaying = false
            old.controller?.stopRendering()
        }
        renewing = true
        panel.contentView = makeContent()
        panel.contentView?.layoutSubtreeIfNeeded()
        renewing = false
    }

    // 창이 보이고 장면이 멈추지 않았는데 2초 넘게 새 프레임이 오지 않거나, 프레임은 도는데 장면 뷰가 그리지 않으면
    // 펫 화면을 다른 창으로 옮기거나(tick, reattach) 새로 만든다(render, renew. PetSceneController.stall).
    // 옮긴 지 30초 안에 또 굳으면 옮기기로는 풀리지 않는 것이므로 새로 만든다. 화면이 꺼져 있으면 그리지 않는 것이 맞으므로 기다린다.
    // 다시 보일 때 말고도 같은 굳음이 생길 수 있어(EOLLA-261: 화면이 꺼졌다 켜진 뒤 40초 굳음, EOLLA-332: 다른 창을 연 뒤 굳은 채 미끄러짐) 1초마다 살핀다.
    // 옮겨도 풀리지 않을 때 창을 계속 바꾸지 않도록 10초에 한 번만 한다. 원인을 좁힐 수 있게 풀어 준 때와 까닭을 시스템 로그에 남긴다(EOLLA-333).
    private var lastReattach: TimeInterval = 0
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "dev.hidly.eolla", category: "desktop")
    // 굳음을 처음 본 때와 이 살피기가 마지막으로 돈 때. 두 번 이어서 보여야 옮긴다.
    // 메인 스레드가 2초 넘게 바쁘면(앱을 막 켰을 때 모델 풀기, 느린 Mac) 프레임도 이 타이머도 같이 밀려, 풀리자마자 한 번은 굳은 것처럼 보인다.
    // 가상 머신에서 앱을 켤 때마다 한 번씩 창을 괜히 옮겼다(EOLLA-337). 타이머가 밀렸으면 이번 차례는 세지 않는다.
    private var stallSeenAt: TimeInterval?
    private var lastStallCheck: TimeInterval = 0
    private func recoverStalledScene() {
        let now = ProcessInfo.processInfo.systemUptime
        let late = now - lastStallCheck > 1.6
        lastStallCheck = now
        guard !late, CGDisplayIsAsleep(CGMainDisplayID()) == 0, let panel, panel.isVisible, pressedPanel == nil, !isDragging,
              sceneView?.window === panel, let stall = sceneView?.controller?.stall else { stallSeenAt = nil; return }
        guard let seen = stallSeenAt else { stallSeenAt = now; return }
        guard now - seen >= 0.9, now - lastReattach >= 10 else { return }
        let renews = stall == .render || now - lastReattach < 30
        stallSeenAt = nil
        lastReattach = now
        Self.log.notice("scene stalled (\(stall.rawValue, privacy: .public)), \(renews ? "making a new pet view" : "moving pet to another window", privacy: .public). occlusion=\(panel.occlusionState.rawValue, privacy: .public) window=\(panel.windowNumber, privacy: .public)")
        if renews { renew(panel) } else { reattach(panel) }
        refreshMouseRouting(force: true)
    }

    // 놓은 뒤 빈 창을 내린다. 빈 창은 움직이지 않았으므로 놓는 순간 창 정렬 앱이 맞출 창이 없다.
    private func settleHandOff() {
        if let dragMonitor { NSEvent.removeMonitor(dragMonitor) }
        dragMonitor = nil
        guard let old = pressedPanel else { return }
        pressedPanel = nil
        old.orderOut(nil)
        old.ignoresMouseEvents = true
        spare = old
    }

    // 창은 펫보다 넓어서(양옆이 투명한 여백) 창 전체를 화면 안에 가두면 펫이 화면 끝까지 가지 못한다.
    // 양옆으로 창 너비의 이 비율만큼은 화면 밖으로 나가게 둔다. 펫 몸은 화면 안에 남는다.
    private static let edgeSlack: CGFloat = 0.25

    // 가둘 화면은 끄는 중이면 커서가 있는 화면, 아니면 창과 가장 많이 겹치는 화면이다.
    // 예전에는 목록에서 처음 겹친 화면(대개 주 모니터)이라, 다른 모니터로 끌면 경계에 붙잡혔다가 툭 넘어갔다.
    private func clamped(_ point: NSPoint, size: NSSize) -> NSPoint {
        let rect = NSRect(origin: point, size: size)
        let cursor = isDragging ? NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } : nil
        let overlap = NSScreen.screens.max { a, b in
            let x = a.visibleFrame.intersection(rect), y = b.visibleFrame.intersection(rect)
            return x.width * x.height < y.width * y.height
        }.flatMap { $0.visibleFrame.intersects(rect) ? $0 : nil }
        guard let frame = (cursor ?? overlap ?? NSScreen.screens.first)?.visibleFrame else { return point }
        let slack = size.width * Self.edgeSlack
        return NSPoint(x: min(max(point.x, frame.minX - slack), max(frame.minX, frame.maxX + slack - size.width)),
                       y: min(max(point.y, frame.minY), max(frame.minY, frame.maxY - size.height)))
    }

    func move(to origin: NSPoint, finish: Bool) {
        guard let panel else { return }
        let point = clamped(origin, size: panel.frame.size)
        panel.setFrameOrigin(point)
        if finish {
            // 내려놓은 곳이 새 앵커가 된다. 저장과 화면 갱신은 내려앉은 뒤로 미룬다(놓는 프레임에 하면 그 프레임이 늦는다).
            wanderOffset = 0
            wanderReturn = nil
            pendingAnchor = point
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.commitAnchor() }
        }
    }

    // 미뤄 둔 자리를 기록한다. 그 사이에 다시 들었으면 놓을 때까지 기다린다.
    private func commitAnchor() {
        guard let point = pendingAnchor, !isDragging else { return }
        pendingAnchor = nil
        store.updatePreferences { $0.positionX = point.x; $0.positionY = point.y }
    }

    var origin: NSPoint { panel?.frame.origin ?? .zero }

    func resetPosition() {
        wanderOffset = 0
        pendingAnchor = nil
        stopWandering()
        let frame = NSApp.keyWindow?.screen?.visibleFrame ?? NSScreen.main?.visibleFrame
        let width = 220 * store.habitat.preferences.size
        store.updatePreferences {
            $0.visible = true
            $0.positionX = frame.map { $0.maxX - width - 32 }
            $0.positionY = frame.map { $0.minY + 24 }
        }
    }
}

struct DesktopPetView: View {
    @ObservedObject var store: PetStore
    // 걷기 상태는 PetStore와 따로 발행한다(PetStore.motion).
    @ObservedObject var motion: DesktopMotion
    let controller: DesktopPetController

    private var showBounds: Bool {
        store.debugBounds
    }

    // 인사 말풍선을 띄울 때. 높이 날고 있던 새는 내려앉으면서 말한다. 움직임 줄이기에서는 날지 않고 장면이 높이를 알려 주지도 않으므로 바로 띄운다.
    private var speaking: Bool { store.greeting && (!motion.soaring || store.reducedMotion) }

    // 말풍선 윗변의 자리. 머리 위에 10pt 띄우고, 반가워 퍼덕이며 떠오르는 참새는 머리가 닿지 않게 더 띄운다. 크게 키울수록 높이 떠올라 창 높이에 맞춘다(크기 1이면 14pt).
    static func bubbleTop(_ modelID: String, height: CGFloat) -> CGFloat {
        max(0, height * PetSceneController.headroom(modelID: modelID) - 42 - (PetSceneController.hops(modelID) ? height * 14 / 180 : 0))
    }

    var body: some View {
        PetSceneView(modelID: store.modelID, color: store.sceneColor, mood: store.mood, reducedMotion: store.reducedMotion, rare: store.current?.isRare ?? false, interaction: controller, egg: store.eggPhase, celebration: store.celebration, showBounds: showBounds, walking: motion.walking, petKey: store.current?.sceneKey, meal: store.meal, work: store.work, petting: store.petting, paused: store.renderRest, weather: store.weather, craving: store.craving, heartbeats: store.welcomeBeats, greets: store.greets, greetLevel: store.greetLevel, power: store.power, upcoming: store.current?.nextModelID, outfits: store.sceneOutfits)
            // 디버그: 투명 창의 테두리. 이 사각형 안이라도 펫 표면이 아니면 클릭은 뒤 앱으로 지나간다.
            .overlay { if showBounds { Rectangle().stroke(.red.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [4, 3])).allowsHitTesting(false) } }
            .overlay {
                GeometryReader { geometry in
                    if store.isEggWaiting {
                        EggCallBubble(reducedMotion: store.reducedMotion, area: geometry.size, top: max(0, geometry.size.height * PetSceneController.headroom(modelID: "egg") - 40))
                            .frame(maxWidth: .infinity)
                            .transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                    } else if speaking {
                        // 말풍선(높이 약 32)을 머리 바로 위에 둔다. 인사할 때 뛰는 높이만큼 틈을 남긴다.
                        // 말이 바뀔 때마다 말풍선이 다시 톡 튀어나온다(FB-19).
                        SpeechBubble(text: store.greetingLine)
                            .id(store.greetingLine)
                            .frame(maxWidth: .infinity)
                            .offset(y: Self.bubbleTop(store.modelID, height: geometry.size.height))
                            .transition(.scale(scale: 0.7, anchor: .bottom).combined(with: .opacity))
                    }
                }
                .allowsHitTesting(false)
                .animation(store.reducedMotion ? nil : .spring(duration: 0.35, bounce: 0.4), value: store.isEggWaiting)
                .animation(store.reducedMotion ? nil : .spring(duration: 0.3, bounce: 0.45), value: speaking)
                .animation(store.reducedMotion ? nil : .spring(duration: 0.3, bounce: 0.45), value: store.greetingLine)
            }
            .accessibilityElement()
            .accessibilityLabel(store.isEggWaiting ? Text("알이 깨어나려고 해요") : Text(verbatim: store.name))
            // 생각 풍선은 그림이라 VoiceOver에는 같은 뜻의 말로 전한다. craving이 바뀔 때 화면이 다시 그려져 값도 바뀐다.
            .accessibilityValue(Text(verbatim: store.craving.isEmpty ? "" : store.needLine ?? ""))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { store.greet() }
            .accessibilityAction(named: store.isEggWaiting ? Text("깨우기") : Text("인사")) { store.greet() }
            .accessibilityAction(named: Text("잠시 숨기기")) { controller.hide() }
    }
}

// 펫의 말풍선. 바탕화면 위에서 어떤 배경에도 읽히도록 흰 바탕에 진한 둥근 글자, 아래로 꼬리가 달린다.
// 담백하게: 색은 쓰지 않는다. 그림자는 바탕화면에서 떠 보일 만큼만 아주 옅게.
struct SpeechBubble: View {
    let text: String
    // 펫 아래에 띄울 때는 꼬리가 위를 향한다(튜토리얼).
    var tailUp = false

    var body: some View {
        VStack(spacing: -1) {
            if tailUp { BubbleTail().fill(Color.white).frame(width: 10, height: 6).rotationEffect(.degrees(180)) }
            Text(text)
                .petFont(12.5, .semibold)
                .foregroundStyle(Color.black.opacity(0.82))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            if !tailUp { BubbleTail().fill(Color.white).frame(width: 10, height: 6) }
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.18), radius: 4, y: 1)
        .accessibilityHidden(true)
    }
}

// 다 자란 알이 머리 위에 띄우는 느낌표. 누르면 깨어난다는 신호다. 입력은 받지 않는다.
// 위아래로 3pt 오르내리는 움직임(0.8초 easeInOut, 왕복 반복)은 Core Animation이 렌더 서버에서 돌린다(최적화, EOLLA-41).
// SwiftUI의 repeatForever는 알이 기다리는 내내 앱이 매 프레임 화면을 다시 계산해 CPU를 약 3% 썼고, 이 방식은 0%다.
// 곡선, 길이, 거리는 예전 SwiftUI 애니메이션(.offset(y: 1)에서 -2까지)과 같다.
// 레이아웃 자리는 보이지 않는 말풍선이 잡고, 실제 말풍선은 놓일 곳(area) 전체 크기의 층에 예전과 같은 배치로 그린다.
// 말풍선만 담은 층을 띄우면 AppKit이 층의 위치를 정수 pt로 맞춰 꼬리가 0.25pt 어긋났다. 전체 크기 층은 원점이 0이라 그대로다.
// 예전 것과 나란히 띄워 찍어 보니 멈춘 상태와 나타나는 전환은 픽셀까지 같았다. 흔들리는 동안은 둘 다 픽셀 사이까지
// 부드럽게 옮겨 그리고, 같은 순간끼리 맞대면 가장자리 몇 픽셀의 밝기만 조금 다르다(255단계 중 대부분 8 이하).
struct EggCallBubble: View {
    var reducedMotion = false
    // 말풍선을 놓는 곳의 크기와, 그 위에서 말풍선 윗변까지의 거리.
    var area: CGSize
    var top: CGFloat

    var body: some View {
        SpeechBubble(text: "!").hidden()
            .frame(maxWidth: .infinity)
            .overlay(alignment: .topLeading) {
                BobbingLayer(animated: !reducedMotion) {
                    SpeechBubble(text: "!").offset(y: 1)
                        .frame(maxWidth: .infinity)
                        .offset(y: top)
                        .frame(width: area.width, height: area.height, alignment: .topLeading)
                }
                .frame(width: area.width, height: area.height)
            }
            .accessibilityHidden(true)
    }
}

// 안의 SwiftUI 내용을 층 애니메이션으로 위아래로 흔든다. 누름과 손쉬운 사용은 받지 않고 뒤로 넘긴다.
private struct BobbingLayer<Content: View>: NSViewRepresentable {
    var animated: Bool
    @ViewBuilder var content: Content

    func makeNSView(context: Context) -> BobbingView<Content> {
        BobbingView(rootView: content, animated: animated)
    }

    func updateNSView(_ view: BobbingView<Content>, context: Context) {
        view.hosting.rootView = content
        view.animated = animated
    }
}

private final class InertHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }
    override func accessibilityChildren() -> [Any]? { [] }
}

private final class BobbingView<Content: View>: NSView {
    private static var key: String { "eggBob" }
    let hosting: InertHostingView<Content>
    var animated: Bool { didSet { if animated != oldValue { refresh() } } }

    init(rootView: Content, animated: Bool) {
        hosting = InertHostingView(rootView: rootView)
        self.animated = animated
        super.init(frame: .zero)
        wantsLayer = true
        hosting.wantsLayer = true
        addSubview(hosting)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }
    override func accessibilityChildren() -> [Any]? { [] }

    override func layout() {
        super.layout()
        hosting.frame = bounds
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refresh()
    }

    private func refresh() {
        guard let layer = hosting.layer else { return }
        guard animated, window != nil else { layer.removeAnimation(forKey: Self.key); return }
        guard layer.animation(forKey: Self.key) == nil else { return }
        // 화면에서 3pt 위로 올라갔다 내려온다. 이 뷰는 뒤집히지 않은 좌표라 위가 양수다.
        let bob = CABasicAnimation(keyPath: "transform.translation.y")
        bob.fromValue = 0
        bob.toValue = isFlipped ? -3 : 3
        bob.duration = 0.8
        bob.autoreverses = true
        bob.repeatCount = .infinity
        // SwiftUI의 .easeInOut과 같은 곡선이다.
        bob.timingFunction = CAMediaTimingFunction(controlPoints: 0.42, 0, 0.58, 1)
        bob.isRemovedOnCompletion = false
        layer.add(bob, forKey: Self.key)
    }
}

private struct BubbleTail: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

#Preview("느낌표") {
    GeometryReader { geometry in EggCallBubble(area: geometry.size, top: 30) }.frame(width: 120, height: 90)
}

#Preview {
    let store = PetStore(startTimer: false)
    DesktopPetView(store: store, motion: store.motion, controller: DesktopPetController(store: store)).frame(width: 220, height: 180)
}
