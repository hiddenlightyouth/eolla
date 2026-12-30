import AppKit
import SceneKit
import simd
import SwiftUI

// 광장의 사진기와 단체 사진(docs/feature-village.md). 누르면 온 마을의 펫이 분수 앞에 모여 이쪽을 보고, 지금 펫이 걷기 시작하면 흩어진다(사용자 결정, 2026-12-29).
// 여기에는 사진기의 도형과 이름표, 설 자리와 찍는 자리를 셈하는 일을 둔다. 부르고 흩는 일은 VillageWorld와 VillageMind가 한다.
nonisolated final class VillagePhoto: @unchecked Sendable {
    typealias V2 = SIMD2<Float>
    typealias V3 = SIMD3<Float>

    // 메인 스레드에 알리는 것: 모이는 중, 다 모였다, 끝났다.
    enum Shot: Sendable { case gathering, ready, over }
    // 늦는 펫을 기다리는 시간(초).
    static let patience: Float = 8
    static let id = UUID(uuidString: "00000000-0000-4000-8000-0000000000CA")!

    // 다 같이 바라보는 쪽. 찍으면 분수와 큰 집이 뒤에 담긴다.
    static let turn: Float = 0.12
    private static let way = V2(sin(turn), cos(turn)), side = V2(cos(turn), -sin(turn))
    private static let middle = V2(VillagePlan.fountain.x, VillagePlan.fountain.z)
    // 사진기는 분수에서 이쪽으로 비켜서 있다. 처음 보는 화면의 오른쪽에 놓이고, 다 찍고 나도 주인공 앞을 막지 않는다.
    private static let lean: Float = 0.42
    static let stand = V3(middle.x + sin(lean) * 80, VillagePlan.fountain.y, middle.y + cos(lean) * 80)
    static let tall: Float = 20
    // 렌즈(+z)가 분수를 본다.
    static let facing = simd_quatf(angle: lean + .pi, axis: V3(0, 1, 0))

    let node: SCNNode
    let label = VillageLabel()
    private var shown: Float = 1

    init(shade: VillageShade) {
        node = SCNNode(geometry: VillageProps.camera().geometry(shade.solid))
        node.simdPosition = Self.stand
        node.simdOrientation = Self.facing
    }

    // MARK: 설 자리

    struct Guest { let id: UUID; let height, girth, reach, snout: Float; let main: Bool; let sits: Bool }
    struct Seat { let at: V2; let sits: Bool }

    // 작은 펫이 앞줄, 큰 펫이 뒷줄에 선다. 지금 데리고 있는 펫은 앞줄의 가운데다. 앞줄보다 훨씬 크면 뒷줄의 가운데에 서도 잘 보인다.
    // 옆과 앞뒤로 서로 닿지 않게 띄우고, 뒷줄은 앞줄의 틈으로 얼굴이 보이게 옆으로 비켜 선다.
    static func seats(_ guests: [Guest]) -> [UUID: Seat] {
        func wide(_ guest: Guest) -> Float { 2 * max(guest.girth, 2) * 1.12 + 2.4 }
        let sorted = guests.sorted { ($0.height, $0.id.uuidString) < ($1.height, $1.id.uuidString) }, total = sorted.reduce(0) { $0 + wide($1) }
        let count = guests.count < 4 ? 1 : min(4, max(2, Int((total / 130).rounded(.up))))
        var rows = [[Guest]](repeating: [], count: count), sum: Float = 0
        for guest in sorted {
            rows[min(count - 1, Int((sum + wide(guest) / 2) / total * Float(count)))].append(guest)
            sum += wide(guest)
        }
        rows.removeAll { $0.isEmpty }
        if let main = sorted.first(where: \.main), main.height < (rows[0].map(\.height).max() ?? 0) * 1.6 {
            for index in rows.indices { rows[index].removeAll { $0.main } }
            rows[0].append(main)
            rows.removeAll { $0.isEmpty }
        }
        // 가운데부터 큰 순서로 좌우에 번갈아 세운다. 주인공이 없는 줄은 줄 전체를 가운데에 맞춘다. room은 옆과 더 띄우는 너비다.
        func line(_ row: [Guest], room: Float) -> [(guest: Guest, x: Float)] {
            let order = row.sorted { ($0.main ? 1 : 0, $0.height, $0.id.uuidString) > ($1.main ? 1 : 0, $1.height, $1.id.uuidString) }
            var left = -(wide(order[0]) + room) / 2, right = -left, found = [(guest: order[0], x: Float(0))]
            for guest in order.dropFirst() {
                let half = (wide(guest) + room) / 2
                if -left <= right { found.append((guest, left - half)); left -= half * 2 } else { found.append((guest, right + half)); right += half * 2 }
            }
            let shift = order[0].main ? 0 : -(left + right) / 2
            return found.map { ($0.guest, $0.x + shift) }
        }
        // 뒤에서 앞으로 줄의 깊이를 먼저 정한다. 한 줄은 코끝을 맞춰 서서 작은 펫이 옆의 큰 몸에 가리지 않고, 코가 앞줄의 꼬리에 닿지 않는다.
        var depths: [Float] = [], back: Float = 34
        for row in rows.reversed() {
            var far = back + (row.map { 2 * $0.reach }.max() ?? 0)
            // 사진기의 다리 위에는 서지 않는다.
            let tripod = simd_dot(V2(stand.x, stand.z) - middle, way)
            if row.contains(where: { abs(far - $0.snout - tripod) < 7 }) { far += 12 }
            depths.insert(far, at: 0)
            back = far + 3.5
        }
        var found: [UUID: Seat] = [:], ahead: [(guest: Guest, x: Float, far: Float)] = []
        for (index, row) in rows.enumerated() {
            let far = depths[index], sits = rows.count > 1 && index < rows.count - 1
            var best: (line: [(guest: Guest, x: Float)], toll: Float)?
            for room in row.count > 1 && index > 0 ? [0, 3, 6, 9, 12] as [Float] : [0] {
                let base = line(row, room: room)
                for shift in index > 0 && !base[0].guest.main ? Array(stride(from: Float(-16), through: 16, by: 2)) : [0] {
                    var toll = room * 0.01 + abs(shift) * 0.006
                    for (guest, x) in base {
                        for one in ahead {
                            // 앞에 선 이의 머리끝을 스쳐 본 높이. 얼굴이 있는 위쪽이 가릴수록 나쁘다.
                            let cover = (one.guest.height - (one.far - far + guest.snout) * 0.24) / guest.height, side = min(x + shift + guest.girth, one.x + one.guest.girth) - max(x + shift - guest.girth, one.x - one.guest.girth)
                            if side > 0 { toll += side / (2 * guest.girth) * min(1, max(0, cover - 0.25)) }
                        }
                    }
                    if toll < best?.toll ?? .infinity { best = (base.map { ($0.guest, $0.x + shift) }, toll) }
                }
            }
            for (guest, x) in best?.line ?? [] {
                found[guest.id] = Seat(at: middle + way * (far - guest.snout) + side * x, sits: guest.sits && sits)
                ahead.append((guest, x, far - guest.snout))
            }
        }
        return found
    }

    // 모두 담기는 카메라의 자리. 조금 위에서 내려다보고, 펫은 화면의 아래쪽에 둔다. 위로는 분수와 큰 집과 하늘이 보인다.
    static func view(_ guests: [Guest], _ seats: [UUID: Seat], fov: Float, aspect: Float, floor: (V2) -> Float) -> (eye: V3, facing: simd_quatf) {
        var corners: [V3] = []
        for guest in guests {
            guard let seat = seats[guest.id] else { continue }
            let y = floor(seat.at)
            for x in [-1, 1] as [Float] { for z in [guest.snout, guest.snout - 2 * guest.reach] { for up in [0, guest.height] {
                let p = seat.at + side * (x * guest.girth) + way * z
                corners.append(V3(p.x, y + up, p.y))
            } } }
        }
        let low = corners.reduce(V3(repeating: .infinity), simd_min), high = corners.reduce(V3(repeating: -.infinity), simd_max), center = corners.isEmpty ? stand : (low + high) / 2
        let tall = tan(fov / 2), wide = tall * aspect, pitch: Float = guests.count > 9 ? 0.27 : 0.21, spin = simd_quatf(angle: turn, axis: V3(0, 1, 0))
        var best = (eye: center, facing: spin)
        let away = V3(way.x * cos(pitch), sin(pitch), way.y * cos(pitch)), back = spin.inverse
        // 이만큼 물러서면 모두 담기는지.
        func fits(_ far: Float) -> Bool {
            let eye = center + away * far, local = corners.map { back.act($0 - eye) }
            guard local.allSatisfy({ $0.z < -8 }) else { return false }
            // 가장 낮은 발끝이 화면 아래에서 조금 위에 오게 고개를 든다.
            let least = local.map { atan2($0.y, -$0.z) }.min() ?? 0, nod = least + atan(0.74 * tall), lean = spin * simd_quatf(angle: nod, axis: V3(1, 0, 0)), up = lean.inverse
            best = (eye, lean)
            return corners.allSatisfy { let p = up.act($0 - eye); return abs(p.x) < -p.z * wide * 0.84 && p.y < -p.z * tall * 0.46 }
        }
        // 성큼성큼 물러서다가 다 담기면 한 걸음 앞에서부터 다시 좁혀 본다.
        let rough = stride(from: Float(34), through: 418, by: 24).first(where: fits) ?? 418
        _ = stride(from: max(34, rough - 21), through: 418, by: 3).first(where: fits)
        return best
    }

    // MARK: 사진기

    // 세 다리 위의 몸이 이 자리를 덮는지. 다리는 가늘어 가리는 것으로 치지 않는다.
    static func hides(_ p: V3) -> Bool {
        let local = facing.inverse.act(p - stand)
        return abs(local.x) < 6 && local.y > 12 && local.y < tall + 1 && local.z > -3 && local.z < 5
    }

    // away는 사진을 찍는 자리에서 보고 있거나 주인공을 가려 사진기를 치웠는지, near는 주인공이 곁에 있는지다. 곁에 있거나 가리켰을 때 이름표가 뜬다.
    func step(_ dt: Float, away: Bool, near: Bool, hovered: Bool, lens: VillageLens, covers: [CGRect], names: [CGRect], calm: Bool) {
        shown = calm || dt == 0 ? (away ? 0 : 1) : min(1, max(0, shown + (away ? -dt : dt) / 0.25))
        if node.isHidden != (shown == 0) { node.isHidden = shown == 0 }
        if abs(Float(node.opacity) - shown) > 0.004 { node.opacity = CGFloat(shown) }
        var taken = names
        label.place(at: Self.stand + V3(0, Self.tall + 2, 0), foot: Self.stand, up: true, lens: lens, shown: !away && (near || hovered), hovered: hovered, taken: &taken, covers: covers, dt: calm ? 0 : dt)
    }

    // 누를 수 있는 자리. 치웠거나 화면 밖이면 없다.
    func pick(_ lens: VillageLens, clear: Bool) -> VillageWorld.Pick? {
        guard shown > 0.5 else { return nil }
        let (spot, depth) = lens.spot(Self.stand + V3(0, Self.tall / 2, 0)), scale = 1 / (max(1, depth) * lens.unit), half = V2(max(9, 7 * scale), max(11, Self.tall / 2 * scale))
        let body = clear && depth > 8 && depth < 500 ? CGRect(x: CGFloat(spot.x - half.x), y: CGFloat(spot.y - half.y), width: CGFloat(half.x * 2), height: CGFloat(half.y * 2)) : .null
        guard body.union(label.rect).intersects(CGRect(x: 0, y: 0, width: CGFloat(lens.window.x), height: CGFloat(lens.window.y))) else { return nil }
        return VillageWorld.Pick(id: Self.id, name: "", rect: body, label: label.rect, far: simd_length(Self.stand - lens.eye), main: false, egg: false, photo: true)
    }
}

// MARK: 이름표와 버튼

// 사진기 위에 뜨는 흰 알약.
struct VillagePhotoPill: View {
    @Environment(\.petGround) private var ground

    var body: some View {
        PetWhole {
            HStack(spacing: 5) {
                Image(systemName: "camera").font(.system(size: 11, weight: .medium))
                Text("단체 사진").petFont(12.5, .medium).lineLimit(1).fixedSize()
            }
        }
        .foregroundStyle(PetPill.color(ground == .plate ? PetPill.deepInk : PetPill.ink))
        .padding(.horizontal, 11).frame(height: VillageItemPill.height)
    }

    static func drawn(plated: Bool) -> (idle: VillageLabel.Look, hover: VillageLabel.Look)? {
        guard let idle = VillageItemPill.drawn(Self(), tone: .milk, plated: plated), let hover = VillageItemPill.drawn(Self(), tone: .milk, hovered: true, plated: plated) else { return nil }
        return (idle, hover)
    }
}

// 사진기와 같은 자리에 두는 보이지 않는 버튼. VoiceOver와 음성 명령과 키보드로도 찍는다. 찍는 동안에는 화면 가운데에 있고, 누르면 흩어진다. 마우스는 마을이 받는다(VillageSCNView.mouseUp).
struct VillagePhotoMark: View {
    @ObservedObject private var host = VillageHost.shared

    var body: some View {
        GeometryReader { window in
            TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                let screen = CGRect(origin: .zero, size: window.size), spot = host.shooting ? screen.insetBy(dx: window.size.width * 0.25, dy: window.size.height * 0.25) : host.world?.picks.first(where: \.photo).map { $0.rect.union($0.label).intersection(screen) } ?? .null
                if !spot.isNull {
                    Button { host.takePhoto() } label: { Color.clear.frame(width: spot.width, height: spot.height) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("단체 사진")).accessibilityHint(host.shooting ? Text("클릭하면 모두 흩어져요") : Text("클릭하면 모두 분수 앞에 모여요"))
                        .allowsHitTesting(false).position(x: spot.midX, y: spot.midY)
                }
            }
        }
        .ignoresSafeArea()
    }
}

#Preview("사진기 이름표") {
    VillagePhotoPill().background { PetPill(tone: .milk) }.padding(40).background(Color(red: 0.62, green: 0.82, blue: 0.42)).environment(\.petGround, .village)
}
