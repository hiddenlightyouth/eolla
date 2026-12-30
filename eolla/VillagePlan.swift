import Foundation
import simd

// 걷고 헤엄치고 날 수 있는 자리를 네 칸 간격으로 적어 둔 판. 펫의 움직임과 카메라가 함께 쓴다.
nonisolated struct VillageGrid: Sendable {
    static let cell: Float = 4
    static let size = VillageTerrain.posts
    static let dry = VillageTerrain.dry

    // 발을 딛는 높이, 물 높이(없으면 dry), 지나갈 수 없는 칸, 그 자리에서 가장 높은 것(지붕, 나무갓)의 높이.
    private(set) var floor: [Float]
    private(set) var water: [Float]
    private(set) var solid: [Bool]
    private(set) var top: [Float]
    // 카메라가 뚫고 들어가면 안 되는 덩어리(땅과 집)의 높이. 나무와 가로등은 가려진 만큼만 비쳐 보이므로 넣지 않는다.
    private(set) var mass: [Float]
    // 펫을 가릴 만한 것이 찬 칸. 기둥마다 네 칸 높이씩 64층을 비트로 적는다. 무엇이 채웠는지는 VillageThing에 있다.
    private var thick: [UInt64]
    // 비켜나지 않아서 카메라가 그 너머로 넘겨다보는 낮은 것(분수)의 높이.
    private(set) var brims: [Int: Float] = [:]
    // 올라서지는 못하지만 뛰는 동안 고개는 그 위로 넘어가는 낮은 것(벤치의 등받이)의 진짜 높이.
    private(set) var rails: [Int: Float] = [:]
    // 큰 집의 벽과 지붕이 찬 칸. 주인공이 집 안에 있으면 카메라를 막는 벽이 비켜나므로 세지 않는다.
    private var husk: [UInt64]
    // 나는 새를 막는 칸. 둘을 합치고, 겉면만 있는 도형의 속까지 채웠다.
    private var full: [UInt64]
    // 눈에 보이는 것 가운데 가장 높은 데(아무것도 없으면 dry). 나는 새가 이 위로 넘어가고 여기에 내려앉는다(VillageWings). top은 뛰어오르지 못하게 높이 적어 둔 것이 있어 쓰지 않는다.
    private(set) var crest: [Float]
    // 새가 내려앉지 못하는 자리: 불, 새 알의 둥지가 놓이는 접시, 떨어지는 폭포.
    private var perilous: Set<Int> = []
    // 지붕이나 나뭇잎 밑에 선 것(살림, 나무뿌리)의 높이. 새는 그 위를 떠서 지나간다.
    private var ledges: [Int: Float] = [:]

    // 한 기둥에서 도형이 차지한 층. 겉면이 지나는 층(bits)과, 그 가운데 윗면(lids)과 아랫면(soles)이 있는 층, 가장 높은 데(top)를 적는다.
    struct Column: Sendable {
        private(set) var bits: UInt64 = 0
        private(set) var top = -Float.infinity
        private var lids: UInt64 = 0
        private var soles: UInt64 = 0

        mutating func mark(_ layers: UInt64, _ high: Float, _ up: Float) {
            bits |= layers
            if up > 0.5 { lids |= layers } else if up < -0.5 { soles |= layers }
            if high > top { top = high }
        }
        // 속까지 채운 층. 윗면의 밑은 속이고 아랫면의 밑은 허공이다. 한 층에 두 면이 다 있으면 집에서는(boards) 선반이나 들보 같은 얇은 판이라 그 사이가 비었고, 나무에서는 덩어리가 맞닿은 데라 그 사이가 찼다.
        func full(boards: Bool) -> UInt64 {
            var full = bits, marks = lids | soles, last = -1
            while marks != 0 {
                let next = marks.trailingZeroBitCount
                if last >= 0, next > last + 1, lids >> UInt64(next) & 1 == 1, soles >> UInt64(next) & 1 == 0 || soles >> UInt64(last) & 1 == 1 && !(boards && lids >> UInt64(last) & 1 == 1) { full |= VillageGrid.bits(last + 1, next - 1) }
                last = next
                marks &= marks - 1
            }
            // 문틀과 서까래 사이처럼 한 층만 빈 틈도 막는다. 작은 새가 들어가면 그 턱에 걸려 오도 가도 못한다.
            return full | full << 1 & full >> 1
        }
    }

    init(_ terrain: VillageTerrain) {
        floor = terrain.levels
        water = zip(terrain.levels, terrain.waters).map { $0 < $1 ? $1 : Self.dry }
        solid = Array(repeating: false, count: Self.size * Self.size)
        top = floor
        mass = floor
        thick = Array(repeating: 0, count: Self.size * Self.size)
        husk = thick
        full = thick
        crest = Array(repeating: Self.dry, count: Self.size * Self.size)
    }

    static func index(_ x: Float, _ z: Float) -> Int? {
        let i = VillageTerrain.post(x), k = VillageTerrain.post(z)
        return i >= 0 && k >= 0 && i < size && k < size ? k * size + i : nil
    }

    // 판 밖은 어디든 헤엄칠 수 있는 먼바다이고, 등대섬 하나가 있다(VillageIslet).
    func floor(_ x: Float, _ z: Float) -> Float { Self.index(x, z).map { floor[$0] } ?? VillageIslet.level(x, z) ?? -32 }
    func water(_ x: Float, _ z: Float) -> Float? {
        guard let at = Self.index(x, z) else { return VillageIslet.level(x, z) ?? -32 < VillageTerrain.sea ? VillageTerrain.sea : nil }
        return water[at] > Self.dry ? water[at] : nil
    }
    func solid(_ x: Float, _ z: Float) -> Bool { Self.index(x, z).map { solid[$0] } ?? VillageIslet.tower(x, z) }
    func top(_ x: Float, _ z: Float) -> Float { Self.index(x, z).map { top[$0] } ?? Self.far(x, z) }
    private static func far(_ x: Float, _ z: Float) -> Float { VillageIslet.tower(x, z) ? VillageIslet.top.y + 100 : VillageIslet.level(x, z) ?? -32 }
    // 뛰는 동안 고개가 넘어가려면 넘어야 하는 높이.
    func hurdle(_ x: Float, _ z: Float) -> Float { Self.index(x, z).map { rails[$0] ?? top[$0] } ?? Self.far(x, z) }
    func mass(_ x: Float, _ z: Float) -> Float { Self.index(x, z).map { mass[$0] } ?? Self.far(x, z) }
    // 카메라가 넘겨다볼 높이: 땅, 물, 분수, 배.
    func rise(_ x: Float, _ z: Float) -> Float {
        guard let at = Self.index(x, z) else { return max(VillageTerrain.sea, VillageIslet.level(x, z) ?? -32) }
        return max(floor[at], water[at], brims[at] ?? -40, -40)
    }

    // 네모난 자리를 막는다. height는 그 위로 솟은 높이, wall이 아니면 지나갈 수는 있고(나무갓 아래) 높이만 적는다. round면 분수나 둥근 집처럼 모서리가 없는 자리다.
    // rail은 올라서지 못하게 height를 높이 적은 낮은 것의 진짜 높이다. brim이면 그 뒤에 선 작은 펫이 보이게 카메라가 넘겨다본다.
    mutating func block(_ x: Float, _ z: Float, halfX: Float, halfZ: Float, top height: Float, wall: Bool = true, round: Bool = false, rail: Float? = nil, brim: Bool = false) {
        each(x, z, halfX, halfZ) { at in
            if round, Self.corner(at, x, z, halfX, halfZ) { return }
            if brim { brims[at] = height }
            if let rail { rails[at] = rail }
            if wall { solid[at] = true }
            top[at] = max(top[at], height)
        }
    }

    // 뛰어오를 수 있는 물건(바위, 덤불)은 칸마다 눈에 보이는 가장 높은 면을 딛는 높이로 적고, 아무것도 없는 모서리는 다시 터 준다. 허공에 서거나 속에 묻히지 않는다. block으로 막은 뒤에 같은 높이(over)로 부른다.
    mutating func shape(_ mesh: VillageMesh, at spot: SIMD3<Float>, turns: Int = 0, scale: Float = 1, halfX: Float, halfZ: Float, over: Float) {
        var heights: [Int: Float] = [:]
        for face in stride(from: 0, to: mesh.indices.count, by: 3) {
            let corners = (0..<3).map { mesh.vertices[Int(mesh.indices[face + $0])] }
            guard corners[0].normal.y > 0.5 else { continue }
            let points = corners.map { VillagePlan.turned($0.place * scale, turns) + spot }, low = simd_min(simd_min(points[0], points[1]), points[2]), high = simd_max(simd_max(points[0], points[1]), points[2]), middle = (low + high) / 2
            // 칸의 가운데에서 1.3칸 안을 덮는 면만 센다.
            each(middle.x, middle.z, (high.x - low.x) / 2 + 1.3, (high.z - low.z) / 2 + 1.3) { at in heights[at] = max(heights[at] ?? -99, high.y) }
        }
        each(spot.x, spot.z, halfX, halfZ) { at in
            guard solid[at], top[at] == over else { return }
            if let height = heights[at], height > floor[at] + 0.5 { top[at] = height } else { (solid[at], top[at]) = (false, floor[at]) }
        }
    }

    // 분수. 둘레의 턱은 딛고 올라설 수 있고 그 안에는 물이 차 있다. 새 알의 둥지가 놓이는 가운데 접시에는 오르지 못한다.
    mutating func basin(_ spot: SIMD3<Float>, rim: ClosedRange<Float>, tall: Float, deep: Float, level: Float, dish: Float) {
        each(spot.x, spot.z, rim.upperBound, rim.upperBound) { at in
            let far = simd_length(SIMD2(VillageTerrain.middle(at % Self.size) - spot.x, VillageTerrain.middle(at / Self.size) - spot.z))
            guard solid[at] else { return }
            brims[at] = spot.y + (far > dish ? tall : tall + 6)
            guard far > dish else { return }
            top[at] = spot.y + (far > rim.lowerBound ? tall : deep)
            if far <= rim.lowerBound { water[at] = spot.y + level }
        }
    }

    // 카메라도 막는 덩어리로 적는다. 지붕의 윗면을 칸마다 적어, 처마는 낮고 용마루는 높다. 벽 밖으로 나온 처마와 차양은 펫이 그 밑을 걸으므로 세지 않는다.
    mutating func heap(_ mesh: VillageMesh, at spot: SIMD3<Float>, turns: Int, halfX: Float, halfZ: Float, round: Bool = false) {
        var heights: [Int: Float] = [:]
        each(spot.x, spot.z, halfX, halfZ) { at in if !round || !Self.corner(at, spot.x, spot.z, halfX, halfZ) { heights[at] = spot.y + 20 } }
        for face in stride(from: 0, to: mesh.indices.count, by: 3) {
            let corners = (0..<3).map { mesh.vertices[Int(mesh.indices[face + $0])] }
            guard corners[0].normal.y > 0.5 else { continue }
            let points = corners.map { VillagePlan.turned($0.place, turns) }, low = simd_min(simd_min(points[0], points[1]), points[2]), high = simd_max(simd_max(points[0], points[1]), points[2]), middle = (low + high) / 2 + spot
            // 조금이라도 걸친 칸까지 적는다.
            each(middle.x, middle.z, (high.x - low.x) / 2 + 1.9, (high.z - low.z) / 2 + 1.9) { at in if let old = heights[at] { heights[at] = max(old, spot.y + high.y) } }
        }
        for (at, height) in heights { mass[at] = max(mass[at], height) }
    }
    private static func corner(_ at: Int, _ x: Float, _ z: Float, _ halfX: Float, _ halfZ: Float) -> Bool {
        simd_length_squared(SIMD2(VillageTerrain.middle(at % size) - x, VillageTerrain.middle(at / size) - z) / SIMD2(halfX, halfZ)) >= 1
    }

    // 물 위의 다리와 부두처럼 새 바닥을 깐다. 이미 선 것이 있는 칸은 그 높이를 지우지 않는다.
    mutating func pave(_ x: Float, _ z: Float, halfX: Float, halfZ: Float, at height: Float) {
        each(x, z, halfX, halfZ) { at in
            floor[at] = height
            water[at] = Self.dry
            top[at] = solid[at] ? max(top[at], height) : height
            mass[at] = solid[at] ? max(mass[at], height) : height
        }
    }

    // 눈에 보이는 것은 모두 막는다. 발밑에서 세 칸 위부터 열 칸 위까지에 도형이 걸친 칸이면 지나가지 못한다. 어떤 것은 막히고 어떤 것은 뚫고 지나가는 일이 없게 한다(사용자 의견, 2026-12-29).
    // 높이는 칸 한가운데에서 눈에 보이는 윗면이라서, 그루터기나 바위처럼 낮은 것에는 뛰어올라 그 위에 선다. 이미 막아 둔 칸은 그대로 둔다.
    mutating func bar(_ mesh: VillageMesh, _ range: Range<Int>? = nil) {
        var found: [Int: (near: Bool, top: Float, high: Float)] = [:]
        mesh.corners(range) { a, b, c in
            let low = simd_min(simd_min(a, b), c), high = simd_max(simd_max(a, b), c), middle = (low + high) / 2, half = (high - low) / 2 + 1.2
            each(middle.x, middle.z, half.x, half.z) { at in
                let foot = max(floor[at], water[at])
                guard high.y > foot + 3 else { return }
                let old = found[at] ?? (false, foot, foot), spot = SIMD2(VillageTerrain.middle(at % Self.size), VillageTerrain.middle(at / Self.size))
                let tops = [SIMD2<Float>.zero, SIMD2(1.2, 0), SIMD2(-1.2, 0), SIMD2(0, 1.2), SIMD2(0, -1.2)].compactMap { VillageMesh.height(of: a, b, c, at: spot + $0) }
                found[at] = (old.near || low.y < foot + 10, max(old.top, tops.max() ?? foot), max(old.high, high.y))
            }
        }
        // 귀퉁이만 걸친 칸은 걸친 도형의 가장 높은 데로 한다.
        for (at, seen) in found where seen.near && !solid[at] { (solid[at], top[at]) = (true, max(top[at], seen.top > max(floor[at], water[at]) + 1 ? seen.top : seen.high)) }
    }

    // 도형이 지나는 칸을 채운다. 칸에 살짝 걸친 것은 세지 않는다.
    mutating func fill(_ thing: VillageThing) {
        for (at, column) in thing.columns {
            thick[at] |= column.bits
            full[at] |= column.full(boards: false)
            crest[at] = max(crest[at], column.top)
        }
    }
    // 큰 집의 벽과 지붕과, 벽에 붙은 살림.
    mutating func shell(_ mesh: VillageMesh) {
        var columns = Array(repeating: Column(), count: Self.size * Self.size)
        columns.withUnsafeMutableBufferPointer { columns in Self.layers(mesh, 0..<mesh.indices.count) { at, bits, high, up in columns[at].mark(bits, high, up) } }
        for at in columns.indices where columns[at].bits != 0 {
            husk[at] |= columns[at].bits
            full[at] |= columns[at].full(boards: true)
            crest[at] = max(crest[at], columns[at].top)
        }
    }
    // 카메라를 막지 않는 것(다리, 부두, 분수)은 새가 넘어갈 높이만 적는다.
    mutating func cap(_ mesh: VillageMesh, _ range: Range<Int>) {
        crest.withUnsafeMutableBufferPointer { crest in Self.layers(mesh, range) { at, _, high, _ in if high > crest[at] { crest[at] = high } } }
    }
    mutating func cap(_ x: Float, _ z: Float, half: Float, at height: Float) { each(x, z, half, half) { at in crest[at] = max(crest[at], height) } }
    // 새가 내려앉지 못하게 한다.
    mutating func ban(_ x: Float, _ z: Float, halfX: Float, halfZ: Float, round: Bool = false) {
        each(x, z, halfX, halfZ) { at in if !round || !Self.corner(at, x, z, halfX, halfZ) { perilous.insert(at) } }
    }
    // 다 세운 뒤에 한 번 부른다.
    mutating func seal() {
        for at in solid.indices where solid[at] {
            // 뛰어올라 서는 낮은 것(바위, 덤불, 벤치)은 칸 한가운데의 높이를 이미 적어 두었으므로 새도 그 높이에 선다.
            if top[at] < crest[at], top[at] > crest[at] - 6, top[at] < floor[at] + Self.low { crest[at] = top[at] }
            // 걸어서 지나가지 못하는 것은 땅까지 속이 찼다. 층을 적지 않은 것(분수, 벤치, 배, 사진기)은 꼭대기까지 채운다.
            let ground = max(0, Self.layer(floor[at], .up)), risen = full[at] >> UInt64(ground), last = min(63, risen == 0 ? Self.layer(crest[at] - 0.1) : ground + risen.trailingZeroBitCount)
            guard last >= ground else { continue }
            full[at] |= Self.bits(ground, last)
            let end = ground + (~(full[at] >> UInt64(ground))).trailingZeroBitCount
            if end < 64, full[at] >> UInt64(end) != 0 { ledges[at] = Self.base + Float(end) * Self.cell }
        }
    }
    // 뛰어서 오르내리는 높이. 이보다 낮은 것 위에서는 새도 다른 펫처럼 움직인다.
    static let low: Float = 20

    // 도형의 세모마다 지나는 기둥(at)과 그 기둥에서 채운 층(bits), 세모의 가장 높은 데(high). 칸의 경계에 놓인 면은 도형의 안쪽 칸에 넣는다. 바깥 칸에 넣으면 동쪽과 남쪽의 처마 끝이 한 칸씩 부풀어 새가 허공을 딛는다.
    static func layers(_ mesh: VillageMesh, _ range: Range<Int>, _ body: (_ at: Int, _ bits: UInt64, _ high: Float, _ up: Float) -> Void) {
        func span(_ low: Float, _ high: Float) -> ClosedRange<Int> {
            let part = min(0.5, (high - low) / 2)
            return Int(((low + part) / Self.cell).rounded(.down))...Int(((high - part) / Self.cell).rounded(.down))
        }
        mesh.faces(range, inward: 0.01) { low, high, up in
            let floors = span(low.y - Self.base, high.y - Self.base)
            guard floors.lowerBound < 64, floors.upperBound >= 0 else { return }
            let bits = bits(max(0, floors.lowerBound), min(63, floors.upperBound))
            for k in span(low.z, high.z) { for i in span(low.x, high.x) where abs(i * 2 + 1) < size && abs(k * 2 + 1) < size { body((k + size / 2) * size + i + size / 2, bits, high.y, up) } }
        }
    }
    private static let base: Float = -16
    static func level(_ y: Float) -> Int? {
        guard y > base, y < base + cell * 64 else { return nil }
        return Int((y - base) / cell)
    }

    // 그 자리에 눈길을 막는 것이 있는지. 집 안에서는(shell이 false) 집의 벽과 지붕을 세지 않는다.
    func hides(_ p: SIMD3<Float>, shell: Bool = true) -> Bool {
        guard let level = Self.level(p.y), let at = Self.index(p.x, p.z) else { return false }
        return (shell ? thick[at] | husk[at] : thick[at]) >> UInt64(level) & 1 == 1
    }

    // 새가 내려앉는 높이. 눈에 보이는 것의 꼭대기이고, 아무것도 없거나 걸어서 밟고 지나가는 낮은 것이면 nil이다.
    func crest(_ x: Float, _ z: Float) -> Float? {
        guard let at = Self.index(x, z) else { return VillageIslet.crest(x, z) }
        return crest[at] > max(floor[at], water[at]) + (solid[at] ? 0.5 : 3) ? crest[at] : nil
    }
    func perilous(_ x: Float, _ z: Float) -> Bool { Self.index(x, z).map(perilous.contains) ?? false }
    func ledge(_ x: Float, _ z: Float) -> Float? { Self.index(x, z).flatMap { ledges[$0] } }
    // 그 높이의 위에 뚫고 나갈 나뭇잎 같은 것이 있는지. 큰 집의 지붕 밑에서는 매단 등이 있어도 아니다.
    func leafy(_ x: Float, _ z: Float, over y: Float) -> Bool {
        guard let at = Self.index(x, z), let level = Self.level(y) else { return false }
        return thick[at] >> UInt64(level) > 1 && husk[at] >> UInt64(level) <= 1
    }
    // 나는 몸(발 from에서 머리 to까지)이 그 자리에서 무엇에 걸리는지. 층마다 보아 문과 나뭇가지 밑으로는 지나간다.
    func fills(_ x: Float, _ z: Float, from: Float, to: Float) -> Bool {
        guard let at = Self.index(x, z) else { return VillageIslet.crest(x, z).map { $0 > from + 1 } ?? false }
        guard crest[at] > from + 1 else { return false }
        // 발이 걸친 층은 딛고 있는 바닥이 채운 것일 수 있어 그 위부터 본다. 아주 작은 몸도 머리가 있는 층은 본다.
        let head = Self.layer(to - 0.5), last = min(63, head, Self.layer(crest[at] - 0.1)), first = max(0, Self.layer(floor[at], .up), min(Self.layer(from + 1, .up), head))
        return first <= last && full[at] & Self.bits(first, last) != 0
    }
    private static func layer(_ y: Float, _ way: FloatingPointRoundingRule = .down) -> Int { Int(((y - base) / cell).rounded(way)) }
    // from층부터 to층까지의 비트.
    private static func bits(_ from: Int, _ to: Int) -> UInt64 { (UInt64.max >> UInt64(63 - (to - from))) << UInt64(from) }

    private func each(_ x: Float, _ z: Float, _ halfX: Float, _ halfZ: Float, _ body: (Int) -> Void) {
        let size = Self.size
        let low = (Int(((x - halfX) / Self.cell + 0.5).rounded(.down)) + size / 2, Int(((z - halfZ) / Self.cell + 0.5).rounded(.down)) + size / 2)
        let high = (Int(((x + halfX) / Self.cell - 0.5).rounded(.down)) + size / 2, Int(((z + halfZ) / Self.cell - 0.5).rounded(.down)) + size / 2)
        guard low.0 <= high.0, low.1 <= high.1 else { return }
        for k in max(0, low.1)...min(size - 1, max(0, high.1)) { for i in max(0, low.0)...min(size - 1, max(0, high.0)) { body(k * size + i) } }
    }
}

// 땅 위에 무엇이 어디에 서는지 정하고, 그릴 도형과 움직일 판을 한꺼번에 만든다(docs/feature-village.md).
// 한눈에 들어오는 마을이 먼저다. 집은 광장 북쪽의 큰 집 한 채뿐이고(사용자 요청, 2026-12-28), 장식은 가짓수와 색을 줄여 펫과 큰 것만 눈에 띄게 한다.
nonisolated struct VillagePlan: Sendable {
    typealias V2 = SIMD2<Float>
    typealias V3 = SIMD3<Float>

    private(set) var terrain = VillageTerrain()
    private(set) var grid: VillageGrid
    // 땅 그림. 날씨가 바뀌면 다시 칠한다.
    private(set) var canvas: VillageCanvas
    // 조각마다의 선 것(나무와 큰 물건), 작은 것(꽃과 풀), 큰 집, 빛나는 창, 먼바다의 섬. 장면에 올린 뒤에는 비운다(shed). 땅은 올릴 때 조각마다 만든다(VillageScenery).
    private(set) var props: [VillageMesh]
    private(set) var plants: [VillageMesh]
    private(set) var home = VillageMesh()
    private(set) var glow = VillageMesh()
    private(set) var isles = VillageMesh()
    private(set) var islet = VillageMesh()
    // 밤에 둘레를 밝히는 등불(자리와 닿는 거리)과 빛무리가 보이는 등불의 자리(크기는 w).
    private(set) var lamps: [SIMD4<Float>] = []
    private(set) var halos: [SIMD4<Float>] = []
    // 연기가 오르는 굴뚝과 꽃잎이 날리는 벚나무.
    private(set) var chimneys: [V3] = []
    private(set) var blossoms: [V3] = []
    // 벌이 드나드는 벌집 문과 모닥불.
    private(set) var hive = V3.zero
    private(set) var fire = V3.zero
    // 모닥불 둘레의 그루터기. 높이는 올라앉는 윗면이다.
    private(set) var stools: [V3] = []
    // 나비가 찾아다니는 꽃무리.
    private(set) var flowers: [V3] = []
    // 카메라를 가리면 통째로 비켜나는 물건들(VillageVeil). 앞의 다섯은 큰 집의 벽과 살림이다(VillageHome.Piece).
    private(set) var things = (1...UInt8(VillageHome.Piece.stand.rawValue)).map { VillageThing(id: $0) }
    // 날개가 따로 도는 풍차의 번호.
    private(set) var mill: UInt8 = 0

    static let spawn = V3(6, 16, 62)
    static let fountain = V3(0, 16, -8)
    // 모닥불의 자리(블록 좌표).
    static let camp = V2(-10.5, -1)
    // 마을 나무의 자리(블록)와 나무갓(가운데와 반지름). 카메라가 잎 속에 들어가지 않게 피한다.
    static let tree = V2(0, -26.5)
    static let canopy = (center: V3(tree.x * 8, 122, tree.y * 8), size: V3(78, 44, 78))
    private var random = VillageRandom(20261227)
    // 블록마다 무엇이 이미 서 있는지.
    private var taken = [Bool](repeating: false, count: VillageTerrain.size * VillageTerrain.size)
    private var stains: [VillageCanvas.Stain] = []
    private var litters: [VillageCanvas.Litter] = []

    init() {
        grid = VillageGrid(terrain)
        let count = VillageTerrain.chunks * VillageTerrain.chunks
        props = Array(repeating: VillageMesh(), count: count)
        plants = Array(repeating: VillageMesh(), count: count)
        canvas = VillageCanvas()
        buildings()
        trees()
        // 큰 집의 벽과 살림은 따로 막아 두었다(hall).
        for part in things.flatMap(\.parts) where part.sheet != .home { if let mesh = sheet(part.sheet) { grid.bar(mesh, part.range) } }
        canvas = VillageCanvas(terrain, stains: stains, litters: litters, warm: V2(fire.x, fire.z))
        greens()
        for index in things.indices {
            for part in things[index].parts { if let mesh = sheet(part.sheet) { things[index].fill(mesh, part.range) } }
            // 큰 집은 따로 적어 두었다(hall). 앞벽과 함께 비켜나는 벤치는 새가 내려앉을 높이만 적는다.
            if index >= VillageHome.Piece.stand.rawValue { grid.fill(things[index]) } else {
                for part in things[index].parts where part.sheet != .home { if let mesh = sheet(part.sheet) { grid.cap(mesh, part.range) } }
            }
        }
        grid.seal()
        distance()
    }

    // 그래픽 카드에 올린 도형은 여기 남겨 두지 않는다.
    mutating func shed() {
        (props, plants) = ([], [])
        home = VillageMesh()
        glow = VillageMesh()
        isles = VillageMesh()
        islet = VillageMesh()
    }

    private static func chunk(_ x: Float, _ z: Float) -> Int {
        let span = VillageTerrain.half * 2 / Float(VillageTerrain.chunks)
        func pick(_ value: Float) -> Int { min(VillageTerrain.chunks - 1, max(0, Int((value + VillageTerrain.half) / span))) }
        return pick(z) * VillageTerrain.chunks + pick(x)
    }

    // MARK: 놓기

    // 블록 좌표의 땅 높이(칸).
    private func ground(_ u: Float, _ v: Float) -> Float { terrain.level(at: u * 8, v * 8) }

    private mutating func occupy(_ u: Float, _ v: Float, _ halfU: Float, _ halfV: Float) {
        for k in VillageTerrain.column(v - halfV)...VillageTerrain.column(v + halfV) { for i in VillageTerrain.column(u - halfU)...VillageTerrain.column(u + halfU) { taken[VillageTerrain.index(i, k)] = true } }
    }

    private mutating func stain(_ x: Float, _ z: Float, _ halfX: Float, _ halfZ: Float, reach: Float = 7, amount: Float = 0.36) { stains.append(.init(at: V2(x, z), half: V2(halfX, halfZ), reach: reach, amount: amount)) }

    // 땅 한 블록의 겉과 높이를 바꾼다. 펫이 딛는 판도 같이 고친다.
    private mutating func lay(_ kind: VillageTerrain.Kind, _ u: Float, _ v: Float, level: Float) {
        let i = VillageTerrain.column(u), k = VillageTerrain.column(v)
        terrain.set(kind, i, k, level: level)
        grid.pave(VillageTerrain.center(i) * 8, VillageTerrain.center(k) * 8, halfX: 4, halfZ: 4, at: level)
    }

    private func sheet(_ sheet: VillageThing.Sheet) -> VillageMesh? {
        switch sheet {
        case .props(let index): props[index]
        case .home: home
        case .glow: glow
        }
    }

    // 물건 하나를 세우고 번호를 돌려준다. id를 주면 그 물건에 덧붙인다. 카메라를 가리면 통째로 비켜난다(VillageVeil).
    @discardableResult
    private mutating func stand(_ model: VillageModel, at: V3, turns: Int = 0, scale: Float = 1, tint: V3 = V3(repeating: 1), as id: UInt8? = nil, home inside: Bool = false) -> UInt8 {
        let id = id ?? UInt8(things.count + 1)
        if Int(id) > things.count { things.append(VillageThing(id: id)) }
        func put(_ mesh: VillageMesh, _ sheet: VillageThing.Sheet, on sheetMesh: inout VillageMesh) {
            guard !mesh.isEmpty else { return }
            let before = sheetMesh.indices.count
            sheetMesh.stamp(mesh, at: at, turns: turns, scale: scale, tint: tint, mark: id)
            things[Int(id) - 1].parts.append(.init(sheet: sheet, range: before..<sheetMesh.indices.count))
        }
        let chunk = Self.chunk(at.x, at.z)
        if inside { put(model.solid, .home, on: &home) } else { put(model.solid, .props(chunk), on: &props[chunk]) }
        put(model.glow, .glow, on: &glow)
        return id
    }

    @discardableResult
    private mutating func place(_ model: VillageModel, _ u: Float, _ v: Float, turns: Int = 0, y: Float? = nil) -> UInt8 { stand(model, at: V3(u * 8, y ?? ground(u, v), v * 8), turns: turns) }

    @discardableResult
    private mutating func place(_ mesh: VillageMesh, _ u: Float, _ v: Float, turns: Int = 0, y: Float? = nil) -> UInt8 { place(VillageModel(solid: mesh), u, v, turns: turns, y: y) }

    // 비켜나지 않는 것. 펫이 딛고 서는 다리와 부두, 새 알이 앉는 분수다. 낮아서 카메라가 넘겨다본다.
    @discardableResult
    private mutating func root(_ mesh: VillageMesh, at: V3) -> (chunk: Int, range: Range<Int>) {
        let chunk = Self.chunk(at.x, at.z), before = props[chunk].indices.count
        props[chunk].stamp(mesh, at: at)
        return (chunk, before..<props[chunk].indices.count)
    }

    // 카메라가 뚫고 들어가면 안 되는 큰 것(벌집, 풍차). 땅에 놓고 그 자리를 막는다.
    @discardableResult
    private mutating func heavy(_ model: VillageModel, _ u: Float, _ v: Float, turns: Int = 0, y: Float, half: Float, top: Float, round: Bool = false) -> UInt8 {
        let id = place(model, u, v, turns: turns, y: y)
        grid.block(u * 8, v * 8, halfX: half, halfZ: half, top: y + top, round: round)
        grid.heap(model.solid, at: V3(u * 8, y, v * 8), turns: turns, halfX: half, halfZ: half, round: round)
        return id
    }

    // 작은 살림. 땅에 놓고 그 자리를 막는다.
    private mutating func set(_ model: VillageModel, _ u: Float, _ v: Float, turns: Int = 0, half: V2, top: Float, shade: Bool = true, as id: UInt8? = nil) {
        let y = ground(u, v), across = turns % 2 == 0 ? half : V2(half.y, half.x)
        stand(model, at: V3(u * 8, y, v * 8), turns: turns, as: id)
        grid.block(u * 8, v * 8, halfX: across.x, halfZ: across.y, top: y + top)
        occupy(u, v, across.x / 8, across.y / 8)
        if shade { stain(u * 8, v * 8, across.x, across.y, reach: 5, amount: 0.34) }
    }

    fileprivate static func turned(_ point: V3, _ turns: Int) -> V3 {
        switch turns % 4 {
        case 1: V3(point.z, point.y, -point.x)
        case 2: V3(-point.x, point.y, -point.z)
        case 3: V3(-point.z, point.y, point.x)
        default: point
        }
    }

    // 광장 북쪽의 큰 집(VillageHome). 문으로 걸어 들어갈 수 있게 벽과 살림만 막고, 방에는 마루를 깐다.
    private mutating func hall() {
        let at = VillageHome.center, outer = VillageHome.outer, room = VillageHome.room, u = at.x / 8, v = at.z / 8
        // 집터를 고르게 다진다. 마루 밑에는 돌을 깔아 풀이 올라오지 않는다.
        for k in VillageTerrain.column(v - outer.y / 8 - 1.2)...VillageTerrain.column(v + outer.y / 8 + 1.2) {
            for i in VillageTerrain.column(u - outer.x / 8 - 1.2)...VillageTerrain.column(u + outer.x / 8 + 1.2) where terrain.kind(i, k) != .cobble {
                let spot = V2(VillageTerrain.center(i), VillageTerrain.center(k)), away = simd_abs(spot * 8 - V2(at.x, at.z)) - outer
                // 문 앞도 광장까지 돌길로 잇는다.
                lay(max(away.x, away.y) < 0 || abs(spot.x) < 3.4 && spot.y > v ? .cobble : terrain.kind(i, k) == .trail ? .trail : .grass, spot.x, spot.y, level: at.y)
            }
        }
        occupy(u, v, outer.x / 8 + 1, outer.y / 8 + 1)
        // 벽마다 따로 비켜나게 번호를 적는다. 지붕과 마루는 늘 그대로다.
        var shell = VillageMesh()
        for (piece, model) in VillageHome.shell() {
            shell.stamp(model.solid, at: .zero)
            if piece == .top { home.stamp(model.solid, at: at) } else { stand(model, at: at, as: UInt8(piece.rawValue), home: true) }
        }
        let (open, wall) = VillageHome.furniture()
        home.stamp(open, at: at)
        stand(wall, at: at, as: UInt8(VillageHome.Piece.stand.rawValue), home: true)
        // 용마루에 매단 등은 카메라를 가리면 저 혼자 비켜난다. 펫의 머리 위에 있어 막는 것으로 세지 않는다.
        stand(VillageHome.chandelier(), at: at, home: true)
        // 벽에 붙은 살림은 그 벽과 함께 비켜나므로 벽과 같이 센다. 마루와 깔개와 방석은 낮아서 펫을 가리지 않으므로 세지 않는다.
        var husk = VillageMesh()
        husk.stamp(shell, at: at)
        husk.stamp(wall.solid, at: at)
        grid.shell(husk)

        grid.pave(at.x, at.z, halfX: outer.x, halfZ: outer.y, at: at.y + VillageHome.deck)
        for part in VillageHome.cushion { grid.pave(at.x + part.at.x, at.z + part.at.y, halfX: part.half.x, halfZ: part.half.y, at: at.y + VillageHome.deck + VillageHome.plump) }
        grid.pave(at.x, at.z + outer.y + 6, halfX: VillageHome.door.x + 4, halfZ: 6, at: at.y + 1)
        // 집 둘레는 지나가되, 새와 나비는 지붕 위로 난다.
        grid.block(at.x, at.z, halfX: outer.x, halfZ: outer.y, top: at.y + VillageHome.ridge, wall: false)
        let side = (outer.x - VillageHome.door.x) / 2, edge = VillageHome.thick / 2
        for (x, z, halfX, halfZ) in [(0, -room.y - edge, outer.x, edge), (-outer.x + side, room.y + edge, side, edge), (outer.x - side, room.y + edge, side, edge), (-room.x - edge, 0, edge, room.y), (room.x + edge, 0, edge, room.y)] as [(Float, Float, Float, Float)] { grid.block(at.x + x, at.z + z, halfX: halfX, halfZ: halfZ, top: at.y + VillageHome.ridge) }
        for block in VillageHome.blocks { grid.block(at.x + block.at.x, at.z + block.at.y, halfX: block.half.x, halfZ: block.half.y, top: at.y + VillageHome.ridge) }
        // 열어서 앞벽에 붙여 둔 문짝.
        for side in [-1, 1] as [Float] { grid.block(at.x + side * (VillageHome.door.x + 9.8), at.z + outer.y + 2, halfX: 8, halfZ: 2, top: at.y + 38) }
        grid.heap(shell, at: at, turns: 0, halfX: outer.x, halfZ: outer.y)
        stain(at.x, at.z, outer.x, outer.y, reach: 13, amount: 0.5)
        terrain.shelter(u, v, radius: outer.x / 8 + 1.2, amount: 0.3)
        lamps.append(SIMD4(at.x, at.y, at.z + outer.y + 12, 74))
        chimneys.append(at + VillageHome.chimney)
    }

    private mutating func lamp(_ u: Float, _ v: Float) {
        let y = ground(u, v)
        place(VillageProps.lamp(), u, v)
        grid.block(u * 8, v * 8, halfX: 2, halfZ: 2, top: y + 39)
        occupy(u, v, 0.4, 0.4)
        stain(u * 8, v * 8, 2.4, 2.4, reach: 5, amount: 0.3)
        lamps.append(SIMD4(u * 8, y, v * 8, 84))
        halos.append(SIMD4(u * 8, y + 32, v * 8, 30))
    }

    // 꽃 한 무더기. 한 무더기는 한 가지 꽃, 한 가지 색이다. 가운데가 촘촘하고 높다.
    private mutating func bouquet(_ kind: VillageTrees.Flower, _ hex: Int, _ u: Float, _ v: Float, radius: Float) {
        let center = V2(u, v) * 8, blooms = (0..<4).map { VillageTrees.flower(kind, hex, $0) }, count = Int(radius * radius * 0.34)
        flowers.append(V3(center.x, terrain.level(at: center.x, center.y), center.y))
        for index in 0..<count {
            let a = Float(index) * 2.39996, r = radius * sqrt((Float(index) + 0.5) / Float(count)), p = center + V2(cos(a), sin(a)) * r + V2(random.range(-0.7, 0.7), random.range(-0.7, 0.7))
            guard canvas.green(p.x, p.y), !grid.solid(p.x, p.y) else { continue }
            plants[Self.chunk(p.x, p.y)].stamp(blooms[index % 4], at: V3(p.x, terrain.level(at: p.x, p.y), p.y), turns: index, scale: 1.02 - r / radius * 0.2 + random.unit() * 0.08)
        }
    }

    // MARK: 집과 살림

    private mutating func buildings() {
        hall()

        // 마을 나무.
        let tree = Self.tree
        for k in -4...3 { for i in -4...3 { lay(.grass, tree.x + Float(i) + 0.5, tree.y + Float(k) + 0.5, level: 16) } }
        // 줄기가 펫을 가리면 줄기만, 카메라가 잎 속에 들어가면 잎만 비켜난다.
        let (trunk, leaves) = VillageTrees.great()
        place(trunk, tree.x, tree.y, y: 16)
        place(leaves, tree.x, tree.y, y: 16)
        // 나무갓은 높아서 그 밑으로 걸어 다닌다. 줄기만 막는다.
        grid.block(tree.x * 8, tree.y * 8, halfX: 15, halfZ: 15, top: 16 + 146)
        occupy(tree.x, tree.y, 3, 3)
        stain(tree.x * 8, tree.y * 8, 11, 11, reach: 26, amount: 0.4)
        terrain.shelter(tree.x, tree.y, radius: 10.5, amount: 0.6)
        lamps.append(SIMD4(tree.x * 8, 16, tree.y * 8 + 22, 96))
        for at in VillageTrees.lanterns { halos.append(SIMD4(tree.x * 8 + at.x, 16 + at.y, tree.y * 8 + at.z, 24)) }

        // 광장의 분수와 벤치.
        let basin = root(VillageBuildings.fountain(), at: Self.fountain)
        grid.block(0, -8, halfX: 28, halfZ: 28, top: 16 + 60, round: true)
        grid.basin(Self.fountain, rim: 20.7...28, tall: 9, deep: 3, level: VillageBuildings.basins[0].level, dish: 12)
        grid.bar(props[basin.chunk], basin.range)
        grid.cap(props[basin.chunk], basin.range)
        grid.ban(0, -8, halfX: 14, halfZ: 14, round: true)
        stain(0, -8, 21, 21, reach: 14, amount: 0.3)
        // 벤치에는 뛰어올라 앉을 수 있다. 등받이까지 막으면 고양이만 한 펫도 머리가 걸려 오르지 못하므로 앉는 판의 높이만 적는다. 큰 집의 앞창 밑에 있어 앞벽과 함께 비켜난다.
        for u in [-6.8, 6.8] as [Float] {
            set(VillageModel(solid: VillageProps.bench()), u, -8, half: V2(13, 5), top: VillageProps.seat, as: UInt8(VillageHome.Piece.south.rawValue))
            // 등받이에는 올라서지 못한다. 벽에 붙어 있어 몸이 벽에 박힌다.
            grid.block(u * 8, -70, halfX: 13, halfZ: 2, top: ground(u, -8) + 60, rail: ground(u, -8) + VillageProps.back)
        }

        // 가로등. 광장 앞쪽과 남쪽 길 어귀에는 두지 않아 처음 화면이 트인다.
        for (u, v) in [(-8.6, -5.2), (8.6, -5.2), (-18.6, 5.2), (13, 3), (27.4, 9.4), (25.6, -8), (13.6, -15.6), (4.4, 19), (0.6, 27)] as [(Float, Float)] { lamp(u, v) }

        // 광장의 사진기. 펫이 뚫고 지나가지 못하게 자리만 막는다. 도형은 따로 그린다(VillagePhoto).
        let photo = VillagePhoto.stand
        grid.block(photo.x, photo.z, halfX: 2, halfZ: 2, top: photo.y + VillagePhoto.tall)
        grid.cap(photo.x, photo.z, half: 2, at: photo.y + VillagePhoto.tall)
        occupy(photo.x / 8, photo.z / 8, 0.6, 0.6)
        stain(photo.x, photo.z, 2.6, 2.6, reach: 6, amount: 0.26)

        // 새집. 큰 집 뒤뜰에 하나 있다.
        let perch = V2(-10.6, -21), perchGround = ground(perch.x, perch.y)
        place(VillageBuildings.birdHouse(), perch.x, perch.y)
        grid.block(perch.x * 8, perch.y * 8, halfX: 2, halfZ: 2, top: perchGround + 53)
        occupy(perch.x, perch.y, 0.8, 0.8)
        stain(perch.x * 8, perch.y * 8, 2, 2, reach: 6)

        // 곤충의 집: 꽃밭 가운데의 짚으로 엮은 벌집.
        let hive = V2(27, 2), hiveGround = ground(hive.x, hive.y)
        for k in -2...1 { for i in -2...1 { lay(.meadow, hive.x + Float(i) + 0.5, hive.y + Float(k) + 0.5, level: hiveGround) } }
        heavy(VillageBuildings.hive(), hive.x, hive.y, y: hiveGround, half: 13, top: 36)
        occupy(hive.x, hive.y, 1.8, 1.8)
        stain(hive.x * 8, hive.y * 8, 14, 14, reach: 9, amount: 0.4)
        self.hive = V3(hive.x * 8, hiveGround + 12, hive.y * 8 + 14)

        // 풍차. 둥근 마당은 길이 끝나는 계단 꼭대기와 높이가 같다.
        let mill = VillageTerrain.mill, millGround = ground(mill.x - 0.5, mill.y + 5.5)
        for k in -5...4 { for i in -5...4 where simd_length(V2(Float(i) + 0.5, Float(k) + 0.5)) < 4.9 { lay(.grass, mill.x + Float(i) + 0.5, mill.y + Float(k) + 0.5, level: millGround) } }
        self.mill = heavy(VillageBuildings.mill(), mill.x, mill.y, y: millGround, half: 24, top: 108, round: true)
        // 문 앞의 디딤돌.
        grid.pave(mill.x * 8, mill.y * 8 + 28, halfX: 9.5, halfZ: 5, at: millGround + 1.8)
        occupy(mill.x, mill.y, 4.4, 4)
        stain(mill.x * 8, mill.y * 8, 20, 20, reach: 14, amount: 0.4)
        terrain.shelter(mill.x, mill.y, radius: 4.4, amount: 0.3)
        lamps.append(SIMD4(mill.x * 8, millGround, mill.y * 8 + 34, 50))

        // 연못가와 바닷가의 바위.
        for (index, spot) in [(26.5, 18.5, 26), (-18.5, 30.5, 26), (-34.5, -4.5, 24), (-26.8, -13.6, 18), (-24.6, -17.2, 22)].enumerated() as EnumeratedSequence<[(Float, Float, Float)]> {
            let y = ground(spot.0, spot.1)
            // 바위의 층과 땅의 층이 한 평면에 겹치면 두 색이 번갈아 비치므로 조금 어긋나게 묻는다.
            let at = V3(spot.0 * 8 + 0.15, y - 0.85, spot.1 * 8 + 0.15)
            stand(VillageModel(solid: VillageTrees.rock(index, size: spot.2)), at: at, turns: index)
            grid.block(spot.0 * 8, spot.1 * 8, halfX: spot.2 * 0.42, halfZ: spot.2 * 0.42, top: y + spot.2 * 0.62)
            grid.shape(VillageTrees.rock(index, size: spot.2), at: at, turns: index, halfX: spot.2 * 0.42 + 1, halfZ: spot.2 * 0.42 + 1, over: y + spot.2 * 0.62)
            occupy(spot.0, spot.1, spot.2 / 20, spot.2 / 20)
            stain(spot.0 * 8, spot.1 * 8, spot.2 * 0.4, spot.2 * 0.36, reach: 6, amount: 0.36)
        }

        // 광장 서쪽의 모닥불. 분수와 나란하고, 처음 화면의 왼쪽에 보인다. 추운 날에는 이웃이 둘러앉는다(VillageHearth).
        // 불 위에는 올라서지 못한다. 뛰어넘을 수도 없다.
        let camp = Self.camp
        set(VillageProps.campfire(), camp.x, camp.y, half: V2(8, 8), top: 90)
        occupy(camp.x, camp.y, 3.2, 3.2)
        terrain.yard(.trail, at: camp * 8, half: V2(22, 22), round: 20)
        fire = V3(camp.x * 8, ground(camp.x, camp.y), camp.y * 8)
        grid.ban(fire.x, fire.z, halfX: 9, halfZ: 9)
        // 둘레의 그루터기에는 뛰어올라 앉을 수 있다.
        for spot in VillageProps.stumps {
            let at = V3(fire.x + spot.x, fire.y + VillageProps.stool, fire.z + spot.y)
            grid.block(at.x, at.z, halfX: 4, halfZ: 4, top: at.y)
            stain(at.x, at.z, 3.4, 3.4, reach: 4, amount: 0.3)
            stools.append(at)
        }
        lamps.append(SIMD4(fire.x, fire.y, fire.z, 96))
        halos.append(SIMD4(fire.x, fire.y + 8, fire.z, 46))

        // 서쪽 숲길이 끝나는 빈터. 고르게 다지되 모래밭까지 쌓아 올리지는 않는다.
        let glade = V2(-29.6, 5), gladeGround = ground(glade.x, glade.y)
        for k in -4...3 { for i in -4...3 where simd_length(V2(Float(i) + 0.5, Float(k) + 0.5)) < 3.8 {
            let u = glade.x + Float(i) + 0.5, v = glade.y + Float(k) + 0.5
            if ground(u, v) > 13 { lay(.forest, u, v, level: gladeGround) }
        } }
        occupy(glade.x, glade.y, 3.2, 3.2)

        // 해변의 파라솔.
        set(VillageProps.parasol(), -9, 30.5, half: V2(4, 4), top: 40)
        occupy(-9, 30.5, 3.4, 2.4)

        water()
        dock()
    }

    // 폭포와 다리.
    private mutating func water() {
        // 폭포 줄기로는 걷거나 헤엄쳐 오르지 못한다. 언덕 위에서 물길로 걸어 들어가지도 않게 둘레의 땅보다 높이 막는다. 바닷가로 층층이 내려가는 시냇물은 얕아서 걸어서 건넌다.
        let first = VillageTerrain.tiers.first!.from, last = VillageTerrain.tiers.last!.to
        grid.block(VillageTerrain.fallX, (first + last) / 2, halfX: VillageTerrain.fallHalf + 6, halfZ: (last - first) / 2, top: 160)
        grid.ban(VillageTerrain.fallX, (first + last) / 2, halfX: VillageTerrain.fallHalf + 6, halfZ: (last - first) / 2)
        let bridge = VillageTerrain.bridge * 8, deck = root(VillageProps.bridge(), at: V3(bridge.x, 16, bridge.y))
        grid.cap(props[deck.chunk], deck.range)
        for x in stride(from: -VillageProps.bridgeLong / 2 + 2, to: VillageProps.bridgeLong / 2, by: 4) { grid.pave(bridge.x + x, bridge.y, halfX: 2, halfZ: VillageProps.bridgeWide / 2, at: 16 + VillageProps.rise(x)) }
        // 난간은 넘지 못한다.
        for side in [-1, 1] as [Float] { grid.block(bridge.x, bridge.y + side * (VillageProps.bridgeWide / 2 - 2), halfX: VillageProps.bridgeLong / 2, halfZ: 2, top: 90) }
        occupy(VillageTerrain.bridge.x, VillageTerrain.bridge.y, 3, 2)
    }

    // 남쪽 부두와 배. 배는 물결에 흔들려 따로 그린다(VillageLife).
    static let boat = V3(74, VillageTerrain.sea - 1, 338), bow: Float = -0.32
    private mutating func dock() {
        var mesh = VillageMesh()
        let x: Float = 36, from: Float = 252, to: Float = 372, y: Float = 8, board = VillageMesh.Paint(0xE0BA88, .plain), beam = VillageMesh.Paint(0xB98A63, .plain)
        for z in stride(from: from, to: to, by: 4) { mesh.box(at: V3(x, y - 0.9, z + 2), size: V3(22, 1.8, 3.7), paint: board) }
        for side in [-8, 8] as [Float] { mesh.box(at: V3(x + side, y - 2.6, (from + to) / 2 + 0.15), size: V3(2, 2, to - from), paint: beam) }
        for z in stride(from: from + 6, through: to - 3, by: 27) { for side in [-10.4, 10.4] as [Float] { mesh.box(at: V3(x + side, -4, z), size: V3(3.6, 34, 3.6), paint: beam) } }
        props[Self.chunk(x, 300)].stamp(mesh, at: .zero)
        grid.pave(x, (from + to) / 2, halfX: 11, halfZ: (to - from) / 2, at: y)
        grid.bar(mesh)
        grid.cap(mesh, 0..<mesh.indices.count)
        // 배에도 뛰어오를 수 있다. 물결에 흔들리는 배(VillageLife)가 가만히 떠 있을 때의 자리로 적는다. 비스듬히 떠 있어 칸마다 배의 자리로 돌려 본다.
        for z in stride(from: Float(-24), through: 24, by: 4) {
            for x in stride(from: Float(-24), through: 24, by: 4) {
                let spot = V2(Self.boat.x + x, Self.boat.z + z)
                if let height = VillageProps.deck(V2(x * cos(Self.bow) - z * sin(Self.bow), x * sin(Self.bow) + z * cos(Self.bow))) {
                    grid.block(spot.x, spot.y, halfX: 2, halfZ: 2, top: Self.boat.y + height, brim: true)
                    grid.cap(spot.x, spot.y, half: 2, at: Self.boat.y + height)
                }
            }
        }
        occupy(x / 8, 38, 2, 8)
        // 풀밭 끝에서 부두까지 모래 위로 비스듬히 내려가는 널길. 널 한 장이 걸어 다니는 칸 한 줄과 같다.
        var walk = VillageMesh()
        let brow: Float = 230, crest: Float = 16.8
        for z in stride(from: Float(222), to: from, by: 4) {
            let top = crest + (y - crest) * max(0, z - brow) / (from + 2 - brow)
            walk.box(at: V3(x, top - 0.6, z), size: V3(16, 1.2, 3.7), paint: board)
            for side in [-6.6, 6.6] as [Float] { walk.box(at: V3(x + side, top - 4.2, z + 0.15), size: V3(1.8, 6, 4), paint: beam) }
            grid.pave(x, z, halfX: 8, halfZ: 2, at: top)
        }
        props[Self.chunk(35, 230)].stamp(walk, at: .zero)
    }

    // MARK: 나무와 풀

    // 나무 한 그루가 설 수 있는지. 길과 집과 물가에서 떨어지고 땅이 고른 곳이어야 한다.
    private func roomy(_ i: Int, _ k: Int, clear: Int) -> Bool {
        let height = terrain.height(i, k)
        for b in -clear...clear {
            for a in -clear...clear {
                guard !taken[VillageTerrain.index(i + a, k + b)] else { return false }
                if abs(a) <= 1, abs(b) <= 1, abs(terrain.height(i + a, k + b) - height) > 5 || terrain.kind(i + a, k + b) == .bed { return false }
            }
        }
        return VillageTerrain.trailDistance(VillageTerrain.center(i), VillageTerrain.center(k)) > 2.5
    }

    private mutating func plant(_ kind: VillageTrees.Kind, _ i: Int, _ k: Int, _ variants: [VillageMesh], radius: Float, top: Float) {
        let u = VillageTerrain.center(i), v = VillageTerrain.center(k), mesh = variants[Int(random.unit() * Float(variants.count))]
        let shift = V2(random.range(-2.5, 2.5), random.range(-2.5, 2.5)), x = u * 8 + shift.x, z = v * 8 + shift.y, y = terrain.level(at: x, z)
        let turns = Int(random.unit() * 4), scale = kind == .bush ? 0.9 + random.unit() * 0.3 : 0.92 + random.unit() * 0.2
        stand(VillageModel(solid: mesh), at: V3(x, y, z), turns: turns, scale: scale, tint: kind == .cherry ? V3(repeating: 1) : hue())
        taken[VillageTerrain.index(i, k)] = true
        grid.block(x, z, halfX: kind == .bush ? 6 : 4, halfZ: kind == .bush ? 6 : 4, top: y + top)
        if kind == .bush { grid.shape(mesh, at: V3(x, y, z), turns: turns, scale: scale, halfX: 6, halfZ: 6, over: y + top) }
        if kind != .bush { grid.block(x, z, halfX: radius * 8 - 4, halfZ: radius * 8 - 4, top: y + top, wall: false) }
        terrain.shelter(x / 8, z / 8, radius: radius + 0.8, amount: kind == .bush ? 0.2 : 0.55)
        stain(x, z, kind == .bush ? 5 : 3, kind == .bush ? 5 : 3, reach: kind == .bush ? 6 : 10, amount: 0.4)
        if kind == .cherry {
            litters.append(.init(at: V2(x, z), radius: 34, colors: [0xF9CEDD], amount: 0.14))
            blossoms.append(V3(x, y + 38, z))
        }
    }

    // 같은 종류의 나무도 잎 색이 아주 조금씩 다르다.
    private mutating func hue() -> SIMD3<Float> { let warm = random.unit(); return SIMD3(0.96 + 0.09 * warm, 1, 1.03 - 0.07 * warm) * (0.97 + random.unit() * 0.05) }

    private mutating func trees() {
        typealias Tree = VillageTrees.Kind
        // 나무의 본은 저마다 따로 만들 수 있어 동시에 만든다.
        let kinds = Tree.allCases
        let models = VillageWork.map(kinds.count * 3) { VillageTrees.tree(kinds[$0 / 3], $0 % 3 + 1) }
        let library = Dictionary(uniqueKeysWithValues: kinds.enumerated().map { ($1, Array(models[$0 * 3..<$0 * 3 + 3])) })
        let palms = (0..<3).map { VillageTrees.palm($0) }
        // 눈에 띄는 벚나무는 세 그루뿐이고 서로 멀리 떨어져 있다.
        for (u, v) in [(-22, -4.6), (17, -11), (-9, 23)] as [(Float, Float)] {
            let i = VillageTerrain.column(u + 0.5), k = VillageTerrain.column(v + 0.5)
            guard !taken[VillageTerrain.index(i, k)], terrain.height(i, k) >= 16, terrain.kind(i, k) != .bed else { continue }
            plant(.cherry, i, k, library[.cherry]!, radius: 3.5, top: 56)
        }
        // 해변의 야자나무.
        for (index, spot) in [(-3.5, 32.5), (20, 23), (-15, 28.5)].enumerated() as EnumeratedSequence<[(Float, Float)]> {
            let i = VillageTerrain.column(spot.0), k = VillageTerrain.column(spot.1), x = VillageTerrain.center(i) * 8, z = VillageTerrain.center(k) * 8, y = terrain.level(at: x, z)
            guard terrain.kind(i, k) == .sand, y >= 1, !taken[VillageTerrain.index(i, k)] else { continue }
            stand(VillageModel(solid: palms[index % 3]), at: V3(x, y, z), turns: index)
            grid.block(x, z, halfX: 3, halfZ: 3, top: y + 56)
            taken[VillageTerrain.index(i, k)] = true
            stain(x, z, 2.6, 2.6, reach: 7)
            terrain.shelter(x / 8, z / 8, radius: 3, amount: 0.3)
        }
        // 나머지는 땅마다 정한 촘촘함으로 흩뿌린다.
        let size = VillageTerrain.size
        var spots = (0..<size * size).filter { let kind = terrain.kind($0 % size, $0 / size); return kind != .bed && kind != .cobble && kind != .trail && kind != .sand }
        spots.shuffle(using: &random)
        for at in spots {
            let i = at % size, k = at / size, u = VillageTerrain.center(i), v = VillageTerrain.center(k), roll = random.unit(), r = simd_length(V2(u, v)), height = terrain.height(i, k)
            // 광장 둘레와 남쪽 풀밭은 비워 둔다. 넓게 트여야 펫이 한눈에 보인다.
            if r < 21 || (abs(u - 1) < 13 && v > 0) { continue }
            switch terrain.kind(i, k) {
            case .forest:
                if roll < 0.2, roomy(i, k, clear: 3) { let pick: Tree = roll < 0.13 ? .round : .tall; plant(pick, i, k, library[pick]!, radius: 2.5, top: 72) }
                else if roll > 0.985, roomy(i, k, clear: 1) { plant(.bush, i, k, library[.bush]!, radius: 1, top: 12) }
            case .meadow: break
            case .rock:
                if roll < 0.05, height < 60, roomy(i, k, clear: 3) { plant(.pine, i, k, library[.pine]!, radius: 2.5, top: 68) }
            default:
                if roll < 0.04, roomy(i, k, clear: 4) { let pick: Tree = v < -8 ? .pine : roll < 0.028 ? .round : .birch; plant(pick, i, k, library[pick]!, radius: 2.5, top: 68) }
                else if roll > 0.99, roomy(i, k, clear: 1) { plant(.bush, i, k, library[.bush]!, radius: 1, top: 12) }
            }
        }
    }

    private mutating func greens() {
        // 꽃은 집과 나무 곁의 몇 군데에만 심는다. 여기저기 흩어 놓으면 펫보다 눈에 띈다.
        for (kind, hex, u, v, radius) in [(.tulip, 0xFFFFFF, -17, -2.6, 7), (.tulip, 0xFFD98A, 21.4, -0.6, 7), (.lavender, 0xC3B0F2, -10.8, 9.2, 8), (.daisy, 0xFFFFFF, 11.2, 17.4, 8), (.tulip, 0xF9B4C6, -9.8, -9.6, 7), (.daisy, 0xFFFFFF, 9.8, -9.6, 7), (.daisy, 0xFFFFFF, -24, -1.2, 7)] as [(VillageTrees.Flower, Int, Float, Float, Float)] { bouquet(kind, hex, u, v, radius: radius) }

        let mushroom = VillageTrees.mushroom(), reeds = (0..<4).map { VillageTrees.reed($0) }, lilies = (0..<2).map { VillageTrees.lily($0) }, shells = (0..<2).map { VillageTrees.shell($0) }
        // 꽃밭은 세 가지 꽃이 저마다 크게 무리 지어 핀다.
        let beds = [(VillageTrees.Flower.daisy, 0xFFFFFF), (.tulip, 0xFFC3CF), (.lavender, 0xC3B0F2)].map { kind, hex in (0..<4).map { VillageTrees.flower(kind, hex, $0) } }
        let count = VillageTerrain.posts
        for b in 2..<count - 2 {
            for a in 2..<count - 2 {
                let kind = terrain.skin(a, b), cx = VillageTerrain.middle(a), cz = VillageTerrain.middle(b), u = cx / 8, v = cz / 8, block = VillageTerrain.index(VillageTerrain.column(u), VillageTerrain.column(v))
                let x = cx + random.range(-1.9, 1.9), z = cz + random.range(-1.9, 1.9), y = terrain.level(a, b), roll = random.unit()
                func put(_ mesh: VillageMesh, _ level: Float? = nil, scale: Float = 1) { plants[Self.chunk(x, z)].stamp(mesh, at: V3(x, level ?? y, z), turns: Int(roll * 997), scale: scale, open: 1 - terrain.shade(x, z)) }
                switch kind {
                case .bed:
                    // 연못의 연잎, 물가의 부들.
                    let level = terrain.water(a, b), pool = VillageTerrain.pondReach(u, v), run = VillageTerrain.streamReach(u, v)
                    guard level == VillageTerrain.pond else { continue }
                    if pool < 0.86, pool > 0.4, v > -15.6, roll < 0.025 { put(lilies[Int(random.unit() * 2)], VillageTerrain.pond, scale: 0.9 + random.unit() * 0.5) } else if min(pool, run) > 0.78, VillageNoise.smooth(u / 2.4, v / 2.4, 55) > 0.62, roll < 0.2, simd_length(V2(u, v) - VillageTerrain.bridge) > 3 { put(reeds[Int(random.unit() * 4)], scale: 0.8 + random.unit() * 0.3) }
                    continue
                case .sand:
                    if y > 0, !taken[block], roll < 0.004 { put(shells[Int(random.unit() * 2)]) }
                    continue
                case .grass, .meadow, .forest, .trail, .rock: break
                default: continue
                }
                guard canvas.green(x, z), !grid.solid(x, z) else { continue }
                let clump = VillageNoise.smooth(u / 1.6, v / 1.6, 54)
                if kind == .meadow, VillageNoise.smooth(u / 3.4, v / 3.4, 52) > 0.54, roll < 0.3 { let part = VillageNoise.smooth(u / 6, v / 6, 53); put(beds[part < 0.42 ? 0 : part < 0.58 ? 1 : 2][Int(random.unit() * 4)], scale: 0.9 + random.unit() * 0.2) }
                else if kind == .forest, roll > 0.996 { put(mushroom, scale: 0.8 + random.unit() * 0.3) }
                // 풀은 군데군데 모여 난다. 나머지는 깎은 잔디처럼 비워 둔다.
                guard random.unit() < (kind == .rock ? 0.03 : 0.5) * max(0, clump - 0.62) / 0.38 else { continue }
                let tall: Float = 2.2 + clump * 1.2, blades = 4 + Int(random.unit() * 2), first = random.unit() * 6.28
                for index in 0..<blades {
                    let way = first + Float(index) * 2.4 + random.range(-0.4, 0.4), out = V2(cos(way), sin(way)), p = V2(x, z) + out * random.range(0.2, 1.1)
                    guard canvas.green(p.x, p.y), terrain.level(at: p.x, p.y) == y else { continue }
                    let base = canvas.tint(p.x, p.y), high = tall * (0.6 + random.unit() * 0.5)
                    plants[Self.chunk(p.x, p.y)].blade(at: V3(p.x, y, p.y), width: 0.7 + random.unit() * 0.3, tall: high, turn: way + 1.57 + random.range(-0.6, 0.6), lean: out * high * random.range(0.16, 0.4), base: base * 0.97, tip: base * 1.1, light: canvas.light(p.x, p.y), open: 1 - terrain.shade(p.x, p.y), seed: random.unit())
                }
            }
        }
    }

    // 등대섬과, 헤엄쳐 닿을 수 없는 먼 섬들. 먼 섬은 안개에 묻혀 흐릿하게 보인다.
    private mutating func distance() {
        let model = VillageIslet.model(), lamp = VillageIslet.top + V3(0, VillageIslet.lamp, 0)
        islet = model.solid
        glow.stamp(model.glow, at: .zero)
        halos.append(SIMD4(lamp, 90))
        for (index, spot) in [(-990, -1270, 1.95), (1610, 210, 2.2), (-1530, 340, 1.8), (1170, 1365, 2.1)].enumerated() as EnumeratedSequence<[(Float, Float, Float)]> {
            let n = 22, h = 9
            var b = VillageBlocks(n, h, n, unit: 14)
            let green = b.paint(.init(0x88C967, .plain, .green)), sand = b.paint(.init(0xF6E5BB, .plain)), c = Float(n - 1) / 2
            for z in 0..<n {
                for x in 0..<n {
                    let p = V2((Float(x) - c) / 10, (Float(z) - c) / 7.4), bump = VillageNoise.smooth(Float(x) / 3.6 + Float(index) * 11, Float(z) / 3.6, 61), tall = (1 - simd_length(p)) * (3 + bump * 9)
                    guard tall > 0 else { continue }
                    for y in 0...min(h - 1, Int(tall)) { b[x, y, z] = y == 0 ? sand : green }
                }
            }
            isles.stamp(b.mesh(), at: V3(spot.0, -8, spot.1), scale: spot.2)
        }
    }
}
