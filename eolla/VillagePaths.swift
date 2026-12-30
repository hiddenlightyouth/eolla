import Foundation
import simd

// 마을 펫이 갈 만한 자리와 그곳까지 가는 길(docs/feature-village.md). 블록 한 칸을 한 마디로 보고 집과 나무와 물을 돌아간다.
// 땅은 바뀌지 않으므로 한 번 만들어 두고 백그라운드에서 길을 찾는다.
nonisolated struct VillagePaths: Sendable {
    typealias V2 = SIMD2<Float>
    typealias V3 = SIMD3<Float>

    // edge는 땅과 물이 섞인 물가다. 헤엄치는 펫만 지난다.
    enum Ground: UInt8, Sendable { case blocked, land, edge, water }

    let grid: VillageGrid
    // 블록마다 지나갈 수 있는지와 높이. 물에서는 물 높이다.
    private(set) var ground: [Ground]
    private(set) var level: [Float]
    // 처음 자리에서 걸어서 오갈 수 있는 마을 땅.
    private var mainland: [Bool] = []
    // 처음 자리에서 걸어갈 수 있는 온 섬의 땅(풀밭, 언덕, 모래밭)과, 그 가운데 쉬기 좋은 고른 땅.
    private(set) var lands: [V2] = []
    private(set) var lawns: [V2] = []
    // 그 가운데 머리 위가 트여 새가 뜨고 내리는 자리.
    private(set) var skies: [V2] = []
    // 비를 피할 그늘, 헤엄칠 물, 물에서 올라와 쉬는 모래밭.
    private(set) var shades: [V2] = []
    private(set) var waters: [V2] = []
    private(set) var shores: [V2] = []
    // 걸어 다닐 땅의 넓이를 정사각형으로 쳤을 때의 한 변.
    var span: Float { sqrt(Float(lands.count)) * VillageTerrain.block }

    private static let size = VillageTerrain.size
    private static func spot(_ index: Int) -> V2 { V2(VillageTerrain.center(index % size), VillageTerrain.center(index / size)) * VillageTerrain.block }
    private static func index(_ at: V2) -> Int { VillageTerrain.index(VillageTerrain.column(at.x / VillageTerrain.block), VillageTerrain.column(at.y / VillageTerrain.block)) }
    // 길을 찾는 데까지의 거리. 그 너머는 먼바다다.
    static let rim: Float = 352
    // 한 번에 오르내릴 수 있는 높이.
    private static let step: Float = 8.6

    init(_ plan: VillagePlan) {
        grid = plan.grid
        let size = Self.size, grid = plan.grid
        ground = Array(repeating: .blocked, count: size * size)
        level = Array(repeating: -32, count: size * size)
        for at in 0..<size * size {
            let center = Self.spot(at)
            var open = true, floor: Float = 0, low = Float.infinity, high = -Float.infinity, wet = 0, surface: Float = -32
            for (x, z) in [(-2, -2), (2, -2), (-2, 2), (2, 2)] as [(Float, Float)] {
                let p = center + V2(x, z)
                if grid.solid(p.x, p.y) { open = false }
                let height = grid.floor(p.x, p.y)
                floor += height / 4
                (low, high) = (min(low, height), max(high, height))
                if let water = grid.water(p.x, p.y), water - grid.floor(p.x, p.y) > 3 { wet += 1; surface = max(surface, water) }
            }
            level[at] = wet > 0 ? surface : floor
            // 이웃은 섬에서 너무 멀리 나가지 않고, 한 블록 안에 오르지 못할 낭떠러지가 있는 곳도 지나지 못한다.
            guard open, simd_length(center) < Self.rim, high - low < Self.step else { continue }
            ground[at] = wet >= 3 ? .water : wet == 0 ? .land : .edge
        }
        mainland = flood(from: V2(VillagePlan.spawn.x, VillagePlan.spawn.z))
        // 넓은 마을 나무 밑에만 몰리지 않게, 그늘은 네 블록마다 두 자리만 둔다.
        var shaded: [Int: Int] = [:]
        for at in 0..<size * size {
            let center = Self.spot(at), i = at % size, k = at / size
            guard i > 4, k > 4, i < size - 5, k < size - 5 else { continue }
            // 이웃은 큰 집에 들어가지 않는다. 안에 남은 펫은 걸어 나온다.
            if VillageHome.covers(V3(center.x, VillageHome.center.y, center.y)) { continue }
            let around = [at - 1, at + 1, at - size, at + size]
            switch ground[at] {
            case .land:
                func gentle(_ most: Float) -> Bool { around.allSatisfy { ground[$0] == .land && abs(level[$0] - level[at]) < most } }
                guard mainland[at], gentle(Self.step) else { continue }
                if level[at] > -1.2 { lands.append(center) }
                guard gentle(4.5) else { continue }
                if plan.terrain.cover[at] > 0.34, shaded[k / 4 * size + i / 4, default: 0] < 2 {
                    shaded[k / 4 * size + i / 4, default: 0] += 1
                    shades.append(center)
                }
                if level[at] >= 4 {
                    lawns.append(center)
                    // 둘레 여덟 칸이 대각선까지 모두 트여 있어야 한다. 나뭇잎 끝에 붙은 자리로 내려오던 새는 잎 위에 내려앉았다.
                    let open = ([-7, -3, 3, 7] as [Float]).allSatisfy { x in ([-7, -3, 3, 7] as [Float]).allSatisfy { grid.crest(center.x + x, center.y + $0) == nil && !grid.perilous(center.x + x, center.y + $0) } }
                    if open { skies.append(center) }
                }
                if level[at] < 8, plan.terrain.kind(i, k) == .sand, (-4...4).contains(where: { ground[at + $0] == .water || ground[at + $0 * size] == .water }) { shores.append(center) }
            case .water:
                if around.allSatisfy({ ground[$0] == .water }), level[at] - grid.floor(center.x, center.y) > 9 { waters.append(center) }
            case .edge, .blocked: break
            }
        }
    }

    // 한 자리에서 걸어서 닿는 땅.
    private func flood(from start: V2) -> [Bool] {
        let size = Self.size
        var reached = [Bool](repeating: false, count: size * size), queue = [Self.index(start)]
        reached[queue[0]] = true
        while let at = queue.popLast() {
            for next in [at - 1, at + 1, at - size, at + size] where ground.indices.contains(next) && !reached[next] && ground[next] == .land && abs(level[next] - level[at]) < Self.step {
                reached[next] = true
                queue.append(next)
            }
        }
        return reached
    }

    // 걸어서 닿을 수 있는 땅인지. 길은 블록 단위로 찾으므로 벽이나 그루터기에 걸친 블록은 빈 데가 있어도 닿지 못한다.
    func opens(_ at: V2) -> Bool { ground[Self.index(at)] == .land }

    // 서서 쉬거나 앉을 만큼 고른 자리인지.
    func flat(_ at: V2) -> Bool {
        let here = grid.floor(at.x, at.y)
        return [V2(6, 0), V2(-6, 0), V2(0, 6), V2(0, -6)].allSatisfy { abs(grid.floor(at.x + $0.x, at.y + $0.y) - here) < 2.6 }
    }

    // 둘레 room 안에 벽이나 나무나 높은 턱이 없는지. 덩치 큰 펫이 옆구리를 벽에 묻고 서지 않게 한다.
    func roomy(_ at: V2, _ room: Float) -> Bool {
        let floor = grid.floor(at.x, at.y)
        return (0..<8).allSatisfy { step in
            let angle = Float(step) * .pi / 4, p = at + V2(sin(angle), cos(angle)) * room
            return !grid.solid(p.x, p.y) && grid.floor(p.x, p.y) - floor < Self.step
        }
    }

    // 두 자리 사이를 곧장 걸을 수 있는지. room은 몸 너비의 반이다.
    func clear(_ a: V2, _ b: V2, swims: Bool, room: Float = 0) -> Bool {
        let along = b - a, length = simd_length(along)
        guard length > 0.1 else { return true }
        // 한 블록 너비의 틈은 몸이 꼭 끼므로 곧장 지나는 길로 치지 않는다.
        let way = along / length, across = V2(-way.y, way.x), side = across * 4.1, wide = room > 6 ? [across * room, across * -room] : []
        var last = grid.floor(a.x, a.y), step: Float = 0
        while true {
            let p = a + way * step, floor = max(grid.floor(p.x, p.y), swims ? VillageTerrain.sea - 4 : -32)
            if abs(floor - last) > 8.5 { return false }
            for q in [p, p + side, p - side] {
                // 어깨가 닿을 만큼 가까운 낭떠러지도 벽이다. 오르막에서는 아직 오르지 않은 높이에서 어깨가 먼저 닿는다.
                if grid.solid(q.x, q.y) || grid.floor(q.x, q.y) - min(floor, last) > 8.5 { return false }
                if !swims, let water = grid.water(q.x, q.y), water - grid.floor(q.x, q.y) > 3 { return false }
            }
            // 옆구리가 스칠 벽도 피한다. 떠나는 자리와 닿는 자리는 이미 좁을 수 있어 그 사이만 본다.
            if step > room, step < length - room, wide.contains(where: { grid.solid(p.x + $0.x, p.y + $0.y) || grid.floor(p.x + $0.x, p.y + $0.y) - floor > 8.5 }) { return false }
            if step >= length { return true }
            last = floor
            step = min(length, step + 3)
        }
    }

    // 이웃이 갈 길. 모래톱이나 낭떠러지 중턱처럼 마을 땅과 이어지지 않은 데나, 물건과 턱 사이의 좁은 틈에 서 있으면 먼저 가장 가까운 마을 땅으로 나온 다음에 간다. 못 가면 nil이다.
    func way(from a: V2, to b: V2, swims: Bool, whim: Int = 0, room: Float = 0) -> [V2]? {
        let near = route(from: a, to: b, swims: swims, whim: whim, room: room)
        if let near, strides(a, near[0]) { return near }
        guard near != nil || !mainland[Self.index(a)], let out = exit(from: a), let last = out.last, let rest = route(from: last, to: b, swims: swims, whim: whim, room: room) else { return near }
        return out + rest
    }

    // 블록이 아니라 몸이 지나갈 수 있는지로 본다(VillageActor.free). 헤엄치거나 뛰어내려도 되고, 이미 걸친 데는 빠져나갈 수 있게 세지 않는다.
    private func passes(_ a: V2, _ b: V2) -> Bool {
        let foot = foot(a)
        return !VillageActor.probes.contains { stops(b + $0, foot) && !stops(a + $0, foot) }
    }
    private func foot(_ p: V2) -> Float { max(grid.floor(p.x, p.y), (grid.water(p.x, p.y) ?? -99) - 4) }
    private func stops(_ p: V2, _ foot: Float) -> Bool { grid.solid(p.x, p.y) || grid.floor(p.x, p.y) - foot > Self.step }
    // 첫 걸음 몇을 곧장 디딜 수 있는지. 그 너머는 가면서 본다.
    func strides(_ a: V2, _ b: V2, _ most: Float = 14) -> Bool {
        let gap = b - a, length = simd_length(gap)
        guard length > 0.1 else { return true }
        let steps = stride(from: Float(0), to: min(length, most), by: 1).map { a + gap / length * $0 }
        return zip(steps, steps.dropFirst() + [a + gap / length * min(length, most)]).allSatisfy { passes($0, $1) }
    }

    private static let around: [SIMD2<Int>] = (0..<25).map { SIMD2<Int>($0 % 5 - 2, $0 / 5 - 2) }.sorted { ($0 &* $0).wrappedSum() < ($1 &* $1).wrappedSum() }
    // 가장 가까운 마을 땅까지 두 칸씩 나가는 걸음.
    private func exit(from a: V2) -> [V2]? {
        typealias Cell = SIMD2<Int>
        func spot(_ cell: Cell) -> V2 { V2(Float(cell.x), Float(cell.y)) * 2 }
        let start = Cell(Int((a.x / 2).rounded()), Int((a.y / 2).rounded()))
        var came = [start: start], queue = [start], next = 0
        while next < queue.count {
            let cell = queue[next], here = cell == start ? a : spot(cell)
            next += 1
            if cell != start, mainland[Self.index(here)], !VillageActor.probes.contains(where: { stops(here + $0, foot(here)) }) {
                var cells = [here], at = cell
                while let from = came[at], from != start { cells.append(spot(from)); at = from }
                // 곧장 갈 수 있는 걸음은 건너뛴다.
                var way: [V2] = [], from = a
                for index in cells.indices.reversed() where index == 0 || !strides(from, cells[index - 1], .infinity) { way.append(cells[index]); from = cells[index] }
                return way
            }
            // 떠나는 자리는 두 칸 간격에 딱 맞지 않으므로 둘레를 넓게 본다.
            for turn in cell == start ? Self.around : [Cell(1, 0), Cell(-1, 0), Cell(0, 1), Cell(0, -1)] {
                let step = cell &+ turn
                guard came[step] == nil, simd_length(spot(step)) < Self.rim + 24, passes(here, spot(step)) else { continue }
                came[step] = cell
                queue.append(step)
            }
        }
        return nil
    }

    // 막힌 곳을 돌아가는 길. 못 가면 nil이다. 끝에는 가려던 자리 그대로를 넣는다.
    // whim은 길마다 다른 변덕이다. 어떤 데는 조금 꺼리고 돌아가, 다들 같은 길로 줄지어 다니지 않는다.
    // room은 몸 너비의 반이다. 덩치가 크면 옆구리가 닿을 데를 더 멀리 돌아가고, 다른 길이 없을 때만 지난다.
    func route(from a: V2, to b: V2, swims: Bool, whim: Int = 0, room: Float = 0) -> [V2]? {
        // 먼바다에서는 섬 가까이까지 곧장 헤엄쳐 온 뒤에 길을 찾는다. 등대섬이 가로막으면 돌아온다.
        if simd_length(a) > Self.rim {
            // 배처럼 막힌 데를 피해 들어올 자리를 고른다.
            let gate = (0..<12).lazy.map { step in
                let angle = atan2(a.x, a.y) + Float((step + 1) / 2) * (step % 2 == 0 ? 0.08 : -0.08)
                return V2(sin(angle), cos(angle)) * (Self.rim - 12)
            }.first { ground[Self.index($0)] == .water && roomy($0, 16) }
            guard let gate, let rest = route(from: gate, to: b, swims: true, whim: whim, room: room) else { return nil }
            return VillageIslet.around(from: a, to: gate) + [gate] + rest
        }
        if clear(a, b, swims: swims, room: room) { return [b] }
        let size = Self.size, start = Self.index(a), goal = Self.index(b)
        func passable(_ at: Int) -> Bool { ground[at] == .land || (swims && ground[at] != .blocked) }
        // 벽과 나무에 바짝 붙어 다니지 않고, 둘 사이의 한 블록 틈은 다른 길이 없을 때만 지난다.
        func tight(_ at: Int) -> Float {
            func wall(_ next: Int) -> Bool { ground[next] == .blocked || level[next] - level[at] > Self.step }
            let west = wall(at - 1), east = wall(at + 1), north = wall(at - size), south = wall(at + size)
            let near: Float = west && east || north && south ? 4 : west || east || north || south ? 0.5 + max(0, room - 6) * 0.3 : 0
            guard room > 12, near < 4 else { return near }
            let i = at % size, k = at / size
            guard i > 1, k > 1, i < size - 2, k < size - 2 else { return near }
            return max(near, [at - 2, at + 2, at - 2 * size, at + 2 * size, at - 1 - size, at + 1 - size, at - 1 + size, at + 1 + size].contains(where: wall) ? (room - 9) * 0.2 : 0)
        }
        guard passable(goal), start != goal else { return nil }
        var cost = [Float](repeating: .infinity, count: size * size), came = [Int32](repeating: -1, count: size * size), done = [Bool](repeating: false, count: size * size)
        let target = Self.spot(goal)
        var heap = Heap()
        cost[start] = 0
        heap.push(start, 0)
        while let at = heap.pop() {
            if at == goal { break }
            if done[at] { continue }
            done[at] = true
            let i = at % size, k = at / size
            for (di, dk) in [(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)] {
                let ni = i + di, nk = k + dk
                guard ni > 0, nk > 0, ni < size - 1, nk < size - 1 else { continue }
                let next = nk * size + ni
                // 서 있는 자리의 높이는 어림이라 내려서는 것은 봐주지만, 부두 옆의 물에서 부두 위로 오르지는 못한다.
                guard !done[next], passable(next), at == start && level[next] < level[at] || abs(level[next] - level[at]) < Self.step else { continue }
                // 모서리를 비스듬히 스치지 않는다.
                if di != 0, dk != 0, !passable(k * size + ni) || !passable(nk * size + i) { continue }
                let slow: Float = (swims && ground[next] == .land ? 2.4 : 1) + abs(level[next] - level[at]) * 0.12 + tight(next) + 1.5 * VillageNoise.smooth(Float(ni) / 6, Float(nk) / 6, whim)
                let total = cost[at] + (di != 0 && dk != 0 ? 1.414 : 1) * slow
                guard total < cost[next] else { continue }
                cost[next] = total
                came[next] = Int32(at)
                heap.push(next, total + simd_length(Self.spot(next) - target) / VillageTerrain.block)
            }
        }
        guard came[goal] >= 0 else { return nil }
        var nodes = [b], at = goal
        while came[at] >= 0 {
            at = Int(came[at])
            if at != start { nodes.append(Self.spot(at)) }
        }
        nodes.reverse()
        // 곧장 갈 수 있는 마디는 건너뛴다. 블록을 따라 꺾이지 않고 비스듬히 걷는다.
        var path: [V2] = [], from = a, index = 0
        while index < nodes.count {
            var reach = index
            for ahead in stride(from: min(nodes.count - 1, index + 12), to: index, by: -1) where clear(from, nodes[ahead], swims: swims, room: room) {
                reach = ahead
                break
            }
            path.append(nodes[reach])
            from = nodes[reach]
            index = reach + 1
        }
        return path
    }

    private struct Heap {
        private var items: [(at: Int, cost: Float)] = []

        mutating func push(_ at: Int, _ cost: Float) {
            items.append((at, cost))
            var child = items.count - 1
            while child > 0 {
                let parent = (child - 1) / 2
                guard items[child].cost < items[parent].cost else { break }
                items.swapAt(child, parent)
                child = parent
            }
        }

        mutating func pop() -> Int? {
            guard let first = items.first else { return nil }
            let last = items.removeLast()
            guard !items.isEmpty else { return first.at }
            items[0] = last
            var parent = 0
            while true {
                var least = parent
                for child in [parent * 2 + 1, parent * 2 + 2] where child < items.count && items[child].cost < items[least].cost { least = child }
                guard least != parent else { break }
                items.swapAt(parent, least)
                parent = least
            }
            return first.at
        }
    }
}
