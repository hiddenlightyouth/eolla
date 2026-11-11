import AppKit
import SwiftUI

@MainActor
final class DesktopPetController {
    private let store: PetStore
    private var panel: NSPanel?
    private var screenObserver: NSObjectProtocol?
    private weak var sceneView: PetSCNView?
    private var routingTimer: Timer?
    private var mouseMonitor: Any?
    private var pressOrigin: NSPoint?
    private var pressMouse: NSPoint?
    private var isDragging = false
    private var isTrackingMenu = false

    func attach(_ view: PetSCNView) { sceneView = view }

    func refreshMouseRouting() {
        guard let panel, panel.isVisible else { return }
        // 자신의 펫에서 누르기 시작했다면 윤곽을 벗어나도 놓을 때까지 입력을 유지한다.
        if pressOrigin != nil || isTrackingMenu {
            panel.ignoresMouseEvents = false
            return
        }
        // 뒤 앱에서 시작한 드래그는 펫 위로 지나가도 가로채지 않는다.
        guard NSEvent.pressedMouseButtons == 0, let sceneView else {
            panel.ignoresMouseEvents = true
            return
        }
        let windowPoint = panel.convertPoint(fromScreen: NSEvent.mouseLocation)
        let point = sceneView.convert(windowPoint, from: nil)
        panel.ignoresMouseEvents = !sceneView.containsPet(at: point)
    }

    private func startMouseRouting() {
        guard routingTimer == nil else { return }
        // 포인터가 가만히 있어도 숨쉬기와 고개 움직임으로 윤곽이 달라진다.
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshMouseRouting() }
        }
        RunLoop.main.add(timer, forMode: .common)
        routingTimer = timer
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshMouseRouting() }
        }
    }

    private func stopMouseRouting() {
        routingTimer?.invalidate()
        routingTimer = nil
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        mouseMonitor = nil
        if isDragging { store.hold(false) }
        pressOrigin = nil
        pressMouse = nil
        isDragging = false
        panel?.ignoresMouseEvents = true
    }

    func stop() {
        stopMouseRouting()
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        panel?.orderOut(nil)
    }

    func beginPress(at mouse: NSPoint) {
        pressOrigin = origin
        pressMouse = mouse
        isDragging = false
        panel?.ignoresMouseEvents = false
    }

    func drag(to mouse: NSPoint) {
        guard let origin = pressOrigin, let initial = pressMouse else { return }
        let dx = mouse.x - initial.x
        let dy = mouse.y - initial.y
        guard isDragging || hypot(dx, dy) >= 4 else { return }
        if !isDragging { isDragging = true; store.hold(true) }
        move(to: NSPoint(x: origin.x + dx, y: origin.y + dy), finish: false)
    }

    func endPress() {
        guard pressOrigin != nil else { return }
        if isDragging {
            move(to: origin, finish: true)
            store.hold(false)
        } else { store.greet() }
        pressOrigin = nil
        pressMouse = nil
        isDragging = false
        refreshMouseRouting()
    }

    func trackContextMenu(_ action: () -> Void) {
        isTrackingMenu = true
        defer { isTrackingMenu = false; refreshMouseRouting() }
        action()
    }

    func greet() { store.greet() }
    func hide() { store.updatePreferences { $0.visible = false } }

    init(store: PetStore) {
        self.store = store
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.sync() }
        }
    }

    func sync() {
        guard store.current != nil, store.isVisible else {
            stopMouseRouting()
            panel?.orderOut(nil)
            return
        }
        let size = NSSize(width: 220 * store.habitat.preferences.size, height: 180 * store.habitat.preferences.size)
        if panel == nil {
            let window = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.ignoresMouseEvents = true
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.level = .floating
            // 전체 화면 공간에는 따라 들어가지 않는다.
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenNone]
            window.hidesOnDeactivate = false
            window.isReleasedWhenClosed = false
            window.isMovableByWindowBackground = false
            window.contentView = NSHostingView(rootView: DesktopPetView(store: store, controller: self))
            panel = window
        }
        guard let panel else { return }
        let frame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        let origin = NSPoint(x: store.habitat.preferences.positionX ?? frame.maxX - size.width - 32,
                             y: store.habitat.preferences.positionY ?? frame.minY + 24)
        panel.setFrame(NSRect(origin: clamped(origin, size: size), size: size), display: true)
        panel.orderFrontRegardless()
        startMouseRouting()
        refreshMouseRouting()
    }

    private func clamped(_ point: NSPoint, size: NSSize) -> NSPoint {
        let screen = NSScreen.screens.first { $0.visibleFrame.intersects(NSRect(origin: point, size: size)) } ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { return point }
        return NSPoint(x: min(max(point.x, frame.minX), max(frame.minX, frame.maxX - size.width)),
                       y: min(max(point.y, frame.minY), max(frame.minY, frame.maxY - size.height)))
    }

    func move(to origin: NSPoint, finish: Bool) {
        guard let panel else { return }
        let point = clamped(origin, size: panel.frame.size)
        panel.setFrameOrigin(point)
        if finish {
            store.updatePreferences { $0.positionX = point.x; $0.positionY = point.y }
        }
    }

    var origin: NSPoint { panel?.frame.origin ?? .zero }

    func resetPosition() {
        store.updatePreferences { $0.positionX = nil; $0.positionY = nil }
    }
}

struct DesktopPetView: View {
    @ObservedObject var store: PetStore
    let controller: DesktopPetController

    var body: some View {
        PetSceneView(modelID: store.modelID, color: store.color, mood: store.mood, reducedMotion: store.reducedMotion, rare: store.current?.isRare ?? false, interaction: controller)
            .overlay {
                GeometryReader { geometry in
                    if store.greeting {
                        // 말풍선(높이 약 28)을 머리 바로 위에 둔다. 인사할 때 뛰는 높이만큼 틈을 남긴다.
                        Text(store.modelID == "egg" ? "안에 누가 있을까요?" : "여기, 함께 있어요.")
                            .font(.system(size: 11, weight: .medium)).padding(.horizontal, 12).padding(.vertical, 7)
                            .background(.regularMaterial, in: Capsule())
                            .frame(maxWidth: .infinity)
                            .offset(y: max(0, geometry.size.height * PetSceneController.headroom(modelID: store.modelID) - 38))
                    }
                }
                .allowsHitTesting(false)
            }
            .accessibilityLabel("바탕화면의 작은 친구")
            .accessibilityAction(named: "인사하기") { store.greet() }
    }
}

#Preview {
    let store = PetStore(startTimer: false)
    DesktopPetView(store: store, controller: DesktopPetController(store: store)).frame(width: 220, height: 180)
}
