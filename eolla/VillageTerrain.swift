import Foundation
import simd

// 마을 섬의 땅(docs/feature-village.md). 가운데 광장을 두고 북서쪽에 층층 폭포가 있는 언덕과 연못, 북동쪽에 풍차 언덕,
// 서쪽에 숲과 시냇물, 동쪽에 꽃밭, 남쪽에 모래밭과 부두가 있다. 사방은 바다다. 북쪽은 -z, 동쪽은 +x다.
// 무엇을 어디에 둘지는 여덟 칸 블록으로 정하고, 땅은 네 칸 기둥으로 쌓아 한 칸씩 오르내린다. 늘 같은 모양이다.
nonisolated struct VillageTerrain: Sendable {
    static let block: Float = 8
    // 한 변의 블록 수와 섬 가운데에서 끝까지의 거리(칸).
    static let size = 96
    static let half = Float(size) / 2 * block
    // 땅을 쌓는 기둥의 너비와 한 변의 기둥 수.
    static let post: Float = 4
    static let posts = size * 2
    // 바다와 연못의 물 높이(칸), 물이 없는 자리, 바다 밑바닥.
    static let sea: Float = -2.5
    static let pond: Float = 13
    static let dry: Float = -1000
    static let deep: Float = -30
    // 마을의 바닥 높이.
    static let lawn: Float = 16

    enum Kind: UInt8, Sendable { case grass, meadow, forest, sand, rock, cobble, trail, bed }

    // 기둥마다 윗면의 높이, 겉의 종류, 물 높이.
    private(set) var levels: [Float]
    private(set) var skins: [Kind]
    private(set) var waters: [Float]
    // 나무나 집이 하늘을 가린 정도(0에서 1, 블록마다). 그늘을 깔고 눈을 덜 쌓는다.
    private(set) var cover: [Float]
    // 마당. 땅 그림(VillageCanvas)이 모서리를 둥글려 칠한다.
    struct Yard: Sendable { let at: SIMD2<Float>, half: SIMD2<Float>, round: Float, kind: Kind }
    private(set) var yards: [Yard] = []

    // MARK: 자리

    static func index(_ i: Int, _ k: Int) -> Int { min(size - 1, max(0, k)) * size + min(size - 1, max(0, i)) }
    // 블록 좌표(가운데가 0)와 칸 번호를 오간다.
    static func column(_ value: Float) -> Int { Int((value + Float(size) / 2).rounded(.down)) }
    static func center(_ index: Int) -> Float { Float(index) + 0.5 - Float(size) / 2 }
    // 칸 좌표를 기둥 번호로, 기둥 번호를 기둥 가운데의 칸 좌표로.
    static func post(_ value: Float) -> Int { Int((value / post).rounded(.down)) + posts / 2 }
    static func middle(_ index: Int) -> Float { (Float(index - posts / 2) + 0.5) * post }

    func level(_ a: Int, _ b: Int) -> Float { a >= 0 && b >= 0 && a < Self.posts && b < Self.posts ? levels[b * Self.posts + a] : Self.deep }
    func level(at x: Float, _ z: Float) -> Float { level(Self.post(x), Self.post(z)) }
    func skin(_ a: Int, _ b: Int) -> Kind { skins[min(Self.posts - 1, max(0, b)) * Self.posts + min(Self.posts - 1, max(0, a))] }
    func skin(at x: Float, _ z: Float) -> Kind { skin(Self.post(x), Self.post(z)) }
    // 물 높이. 땅이 물 위로 나와 있으면 dry다.
    func water(_ a: Int, _ b: Int) -> Float { a >= 0 && b >= 0 && a < Self.posts && b < Self.posts ? waters[b * Self.posts + a] : Self.sea }
    // 블록 하나의 겉과 평균 높이.
    func kind(_ i: Int, _ k: Int) -> Kind { skin(min(Self.size - 1, max(0, i)) * 2, min(Self.size - 1, max(0, k)) * 2) }
    func height(_ i: Int, _ k: Int) -> Float {
        guard i >= 0, k >= 0, i < Self.size, k < Self.size else { return Self.deep }
        return (level(i * 2, k * 2) + level(i * 2 + 1, k * 2) + level(i * 2, k * 2 + 1) + level(i * 2 + 1, k * 2 + 1)) / 4
    }
    // 네 기둥의 높이가 고르지 않은 정도.
    func rough(_ i: Int, _ k: Int) -> Float {
        let four = [level(i * 2, k * 2), level(i * 2 + 1, k * 2), level(i * 2, k * 2 + 1), level(i * 2 + 1, k * 2 + 1)]
        return four.max()! - four.min()!
    }

    // MARK: 생김새

    // 연못 자리(1이면 물가). 폭포 언덕의 남쪽 밑이다.
    static let pondCenter = SIMD2<Float>(-19, -12.5)
    static func pondReach(_ u: Float, _ v: Float) -> Float {
        let away = SIMD2((u - pondCenter.x) / 7.2, (v - pondCenter.y) / 5.4)
        return simd_length(away) + (VillageNoise.smooth(u / 3, v / 3, 5) - 0.5) * 0.35
    }
    // 폭포 물길의 가운데와 층(칸 좌표). 언덕 꼭대기에서 네 번 떨어져 연못에 닿는다.
    static let fallX: Float = -156
    static let fallHalf: Float = 10
    static let tiers: [(from: Float, to: Float, water: Float)] = [(-200, -180, 79), (-180, -164, 63), (-164, -150, 45), (-150, -138, 28)]
    // 풍차가 선 언덕 꼭대기.
    static let mill = SIMD2<Float>(22, -19)

    // 길. 광장에서 부두, 꽃밭, 풍차, 숲을 지난 서쪽 바닷가, 언덕, 큰 집의 문으로 이어진다(블록 좌표). 언덕으로 가는 길은 큰 집을 동쪽으로 돌아간다.
    static let trails: [[SIMD2<Float>]] = [
        [SIMD2(0, 6), SIMD2(0.2, 10), SIMD2(1.6, 16), SIMD2(2.6, 23), SIMD2(4.5, 30), SIMD2(4.5, 34)],
        [SIMD2(6, 0.8), SIMD2(12, 0.8), SIMD2(18, 1.6), SIMD2(24, 4.8), SIMD2(30.5, 9)],
        [SIMD2(20.4, 2.8), SIMD2(23.6, -2.4), SIMD2(23.6, -8), SIMD2(21.5, -14.4)],
        [SIMD2(-6, 1.2), SIMD2(-11, 1.4), SIMD2(-17, 2.8), SIMD2(-23, 4), SIMD2(-28.8, 5.4), SIMD2(-34.4, 4.6)],
        [SIMD2(7, -3), SIMD2(11.4, -7.4), SIMD2(11.8, -17), SIMD2(7.6, -22.4), SIMD2(-1, -23.4), SIMD2(-8, -27.4)],
        [SIMD2(0, -6), SIMD2(0, -9)]
    ]
    // 시냇물. 연못에서 나와 숲길의 다리 밑을 지나 서쪽 바다로 간다.
    static let stream: [SIMD2<Float>] = [SIMD2(-23.5, -10.5), SIMD2(-26.6, -7.4), SIMD2(-25.4, -3), SIMD2(-22.8, 0.6), SIMD2(-22.9, 5), SIMD2(-25.2, 9.6), SIMD2(-29.8, 12.6), SIMD2(-39, 15)]
    // 숲길이 시냇물을 건너는 다리의 가운데(블록 좌표).
    static let bridge = SIMD2<Float>(-23, 4)

    // 꺾인 줄을 이루는 토막 하나. 땅을 짓는 동안 수십만 번 찾아보므로 미리 펴 둔다.
    private struct Piece: Sendable {
        let from: SIMD2<Float>, way: SIMD2<Float>, span: Float

        static func line(_ spots: [SIMD2<Float>]) -> [Piece] { zip(spots, spots.dropFirst()).map { Piece(from: $0, way: $1 - $0, span: simd_length_squared($1 - $0)) } }
        static func distance(_ p: SIMD2<Float>, to pieces: [Piece]) -> Float {
            var near = Float.infinity
            pieces.withUnsafeBufferPointer { pieces in
                VillageWork.loop(pieces.count) { at in
                    let piece = pieces[at], off = p - piece.from
                    near = min(near, simd_length_squared(off - piece.way * min(1, max(0, simd_dot(off, piece.way) / piece.span))))
                }
            }
            return near.squareRoot()
        }
    }
    private static let trailPieces = trails.flatMap(Piece.line), streamPieces = Piece.line(stream)

    // 길 가운데까지의 거리(블록).
    static func trailDistance(_ u: Float, _ v: Float) -> Float { Piece.distance(SIMD2(u, v), to: trailPieces) }
    // 시냇물 자리(1이면 물가).
    static func streamReach(_ u: Float, _ v: Float) -> Float {
        Piece.distance(SIMD2(u, v), to: streamPieces) / (1.3 + (VillageNoise.smooth(u / 2.4, v / 2.4, 12) - 0.5) * 0.7)
    }

    // 섬 가장자리까지의 거리(블록). 바다 쪽이면 음수다.
    static func shore(_ u: Float, _ v: Float) -> Float {
        let angle = atan2(v, u)
        // 동남쪽은 만이라 안으로 파이고, 부두가 있는 남쪽은 조금 나온다.
        func dent(_ at: Float, _ width: Float) -> Float { let d = (angle - at) / width; return exp(-d * d) }
        let radius = 36.5 + 2.2 * sin(2 * angle + 0.6) + 1.8 * sin(3 * angle + 2.1) + 1.1 * sin(5 * angle + 0.3) - 6.5 * dent(0.72, 0.26) + 1.5 * dent(1.6, 0.4)
        return radius - simd_length(SIMD2(u, v)) + (VillageNoise.smooth(u / 4, v / 4, 1) - 0.5) * 2.6 + (VillageNoise.smooth(u / 1.3, v / 1.3, 14) - 0.5) * 0.5
    }

    static func ease(_ x: Float) -> Float { let u = min(1, max(0, x)); return u * u * (3 - 2 * u) }

    // 큰 집, 마을 나무, 벌집이 서는 자리. 둘레를 고르게 둔다.
    private static let flats: [SIMD3<Float>] = [SIMD3(0, -14.5, 11), SIMD3(0, -26.5, 6), SIMD3(27, 2, 4)]

    // 한 자리의 높이와 겉. 물길은 아직 파지 않았다.
    private static func shape(_ u: Float, _ v: Float) -> (level: Float, kind: Kind) {
        let edge = shore(u, v)
        // 바다 바닥은 판의 끝에 닿기 전에 가장 깊어진다. 얕은 채로 끊기면 물빛이 곧은 줄로 갈린다.
        let rim = Float(size / 2) - max(abs(u), abs(v))
        guard edge > 0 else { return (max(deep, min(-3 + edge * 2.5, deep + rim * rim * 1.2).rounded()), .bed) }
        let r = simd_length(SIMD2(u, v))
        // 모래밭은 남쪽이 넓고 북쪽은 바위가 바다와 맞닿는다. 물가는 완만하고 풀밭 쪽으로 갈수록 가파르다.
        let south = v > 0 ? pow(v / max(1, r), 2) : 0
        let beach = 2.2 + 6.4 * south + 2 * VillageNoise.smooth(u / 6, v / 6, 2)
        var level = lawn, kind = Kind.grass
        if edge < beach {
            let t = edge / beach
            level = -3 + 16 * (0.35 * t + 0.65 * t * t)
            kind = .sand
        } else {
            // 풀밭은 바깥쪽만 완만하게 부푼다. 가운데는 넓고 평평해 층진 자리가 눈에 걸리지 않는다.
            var calm = ease((trailDistance(u, v) - 1.8) / 3) * ease((edge - beach) / 3) * ease((r - 19) / 6)
            for spot in flats { calm *= ease((simd_length(SIMD2(u - spot.x, v - spot.y)) - spot.z) / 3) }
            level += max(0, VillageNoise.smooth(u / 6.5, v / 6.5, 9) - 0.4) * 8 * calm
        }
        // 폭포 언덕: 북쪽과 동쪽은 완만하고 연못 쪽은 깎아지른다.
        let peak = simd_length(SIMD2((u + 20) / 15, (v + 27) / 11))
        let bump = ease((1 - peak) * 1.35) * 68 + (peak < 1 ? (VillageNoise.smooth(u / 3, v / 3, 3) - 0.5) * 8 : 0)
        // 풍차 언덕: 꼭대기가 넓고 평평하다. 마당보다 높이 솟으면 계단 끝에서 문 앞으로 떨어지는 구덩이가 된다.
        let round = simd_length(SIMD2((u - mill.x) / 12, (v - mill.y) / 11))
        let rise = min(max(bump, min(16, ease((1 - round) * 1.6) * 32)), edge * 9)
        if rise > 1.5, edge > 0.8 {
            // 낮은 데는 두 칸씩, 높은 데는 네 칸씩 층이 진다.
            let step: Float = rise < 10 ? 2 : 4
            level += (rise / step).rounded() * step
            if kind == .sand, level > 17 { kind = .grass }
        }
        // 숲은 바닥이 고르지 않다.
        let wood = simd_length(SIMD2((u + 29) / 11, (v - 7) / 15))
        if wood < 1, kind == .grass {
            kind = .forest
            level += max(0, VillageNoise.smooth(u / 5, v / 5, 4) - 0.5) * 8 * ease((1 - wood) * 5) * ease((trailDistance(u, v) - 1.6) / 1.6)
        }
        if simd_length(SIMD2((u - 25) / 9.5, (v - 6) / 8.5)) + (VillageNoise.smooth(u / 3, v / 3, 6) - 0.5) * 0.4 < 1, kind == .grass { kind = .meadow }
        // 언덕 위는 바위가 드러난다.
        if level > 62 || (level > 32 && VillageNoise.smooth(u / 2.5, v / 2.5, 7) > 0.7) { kind = .rock }
        if r < 7.7 { return (lawn, .cobble) }
        if kind != .sand, trailDistance(u, v) < 1.3 { kind = .trail }
        return (level.rounded(), kind)
    }

    init() {
        let count = Self.posts
        levels = [Float](repeating: Self.deep, count: count * count)
        skins = [Kind](repeating: .bed, count: count * count)
        waters = [Float](repeating: Self.dry, count: count * count)
        cover = [Float](repeating: 0, count: Self.size * Self.size)
        // 한 줄은 다른 줄에 기대지 않으므로 나눠서 한꺼번에 셈한다.
        rows { b, levels, skins, _ in
            for a in 0..<count { (levels[b * count + a], skins[b * count + a]) = Self.shape(Self.middle(a) / 8, Self.middle(b) / 8) }
        }
        soften()
        rows { b, levels, skins, waters in
            for a in 0..<count {
                let at = b * count + a, x = Self.middle(a), z = Self.middle(b), u = x / 8, v = z / 8, natural = levels[at]
                // 연못은 가운데로 갈수록 깊다.
                let pool = Self.pondReach(u, v)
                if pool < 1 {
                    levels[at] = (Self.pond - 1 - 11 * Self.ease((1 - pool) * 1.7)).rounded()
                    skins[at] = .bed
                    waters[at] = Self.pond
                } else if pool < 1.24, natural < 26, v > -17.2 {
                    levels[at] = Self.lawn
                }
                // 시냇물은 풀밭에서 연못과 같은 높이로 흐르고, 모래밭에서는 층층이 낮아져 바다에 닿는다.
                let run = Self.streamReach(u, v)
                if run < 1, pool >= 1, natural > Self.sea {
                    let water = natural > 13.5 ? Self.pond : ((natural - 1.5) / 4).rounded(.down) * 4 + 0.5
                    if water > Self.sea {
                        waters[at] = water
                        levels[at] = (water - 1 - 5 * Self.ease((1 - run) * 1.8)).rounded()
                    } else { levels[at] = -4 }
                    skins[at] = .bed
                } else if run < 1.7, pool >= 1.1, natural > 15 {
                    // 물가의 둔덕을 고른다.
                    levels[at] = min(natural, Self.lawn + (run > 1.35 ? 1 : 0))
                }
                // 폭포의 물길과 바위 턱.
                let off = abs(x - Self.fallX)
                for tier in Self.tiers where z >= tier.from && z < tier.to {
                    if off < Self.fallHalf {
                        levels[at] = tier.water - 3
                        waters[at] = tier.water
                        skins[at] = .bed
                    } else if off < Self.fallHalf + 10 {
                        levels[at] = max(natural, tier.water + (off < Self.fallHalf + 5 ? 2 : -4) + (VillageNoise.hash(a, b, 15) * 4).rounded())
                        skins[at] = .rock
                    }
                }
                if z > Self.tiers[0].from - 9, z < Self.tiers[0].from, off < Self.fallHalf + 10 {
                    levels[at] = max(natural, Self.tiers[0].water + 3)
                    skins[at] = .rock
                }
                if waters[at] == Self.dry, levels[at] < Self.sea { waters[at] = Self.sea }
            }
        }
    }

    // 기둥 한 줄(b)씩 나눠 여러 스레드에서 한꺼번에 고친다.
    private mutating func rows(_ body: @Sendable (_ b: Int, _ levels: UnsafeMutablePointer<Float>, _ skins: UnsafeMutablePointer<Kind>, _ waters: UnsafeMutablePointer<Float>) -> Void) {
        levels.withUnsafeMutableBufferPointer { levels in
            skins.withUnsafeMutableBufferPointer { skins in
                waters.withUnsafeMutableBufferPointer { waters in
                    nonisolated(unsafe) let levels = levels.baseAddress!, skins = skins.baseAddress!, waters = waters.baseAddress!
                    VillageWork.each(Self.posts) { body($0, levels, skins, waters) }
                }
            }
        }
    }

    // 폭포 벼랑 말고는 기둥 하나에 네 칸보다 높이 오르지 않게 다듬는다. 펫이 막히지 않고 언덕을 오른다.
    private mutating func soften() {
        let count = Self.posts
        for _ in 0..<24 {
            var changed = false
            for b in 1..<count - 1 {
                for a in 1..<count - 1 {
                    let at = b * count + a
                    guard levels[at] > 17, skins[at] != .bed else { continue }
                    let x = Self.middle(a), z = Self.middle(b)
                    // 연못 북쪽 벼랑은 남긴다.
                    if abs(x - Self.fallX) < 52, z < -124, z > -184 { continue }
                    let low = min(levels[at - 1], levels[at + 1], levels[at - count], levels[at + count])
                    if levels[at] - low > 4, low >= -3 {
                        levels[at] = low + 4
                        changed = true
                    }
                }
            }
            if !changed { break }
        }
    }

    // MARK: 고치기

    // 블록 하나를 고르고 겉을 바꾼다.
    mutating func set(_ kind: Kind, _ i: Int, _ k: Int, level: Float) {
        guard i >= 0, k >= 0, i < Self.size, k < Self.size else { return }
        for b in k * 2...k * 2 + 1 {
            for a in i * 2...i * 2 + 1 {
                skins[b * Self.posts + a] = kind
                levels[b * Self.posts + a] = level
                waters[b * Self.posts + a] = Self.dry
            }
        }
    }

    // 둥근 모서리의 마당을 칠한다(칸 좌표).
    mutating func yard(_ kind: Kind, at: SIMD2<Float>, half: SIMD2<Float>, round: Float = 8) { yards.append(Yard(at: at, half: half, round: round, kind: kind)) }

    // 하늘을 가린다. 가운데(블록 좌표)에서 멀수록 옅다.
    mutating func shelter(_ u: Float, _ v: Float, radius: Float, amount: Float) {
        for k in Self.column(v - radius)...Self.column(v + radius) {
            for i in Self.column(u - radius)...Self.column(u + radius) where i >= 0 && k >= 0 && i < Self.size && k < Self.size {
                let d = simd_length(SIMD2(Self.center(i) - u, Self.center(k) - v)) / radius
                guard d < 1 else { continue }
                let at = k * Self.size + i
                cover[at] = max(cover[at], amount * (1 - d * d))
            }
        }
    }

    // 칸 좌표에서 하늘이 가려진 정도. 블록 사이를 부드럽게 잇는다.
    func shade(_ x: Float, _ z: Float) -> Float {
        let u = x / Self.block + Float(Self.size) / 2 - 0.5, v = z / Self.block + Float(Self.size) / 2 - 0.5
        let i = Int(u.rounded(.down)), k = Int(v.rounded(.down)), s = u - Float(i), t = v - Float(k)
        let top = cover[Self.index(i, k)] * (1 - s) + cover[Self.index(i + 1, k)] * s, low = cover[Self.index(i, k + 1)] * (1 - s) + cover[Self.index(i + 1, k + 1)] * s
        return top * (1 - t) + low * t
    }

    // 읽기만 하는 땅. 여러 스레드가 배열을 같이 쥐면 서로 셈을 고치느라 기다리므로(최적화하지 않은 빌드에서는 땅 그림 한 장이 3초를 넘었다) 자리만 넘겨 읽는다. read 안에서만 쓴다.
    struct View: @unchecked Sendable {
        fileprivate let levels: UnsafePointer<Float>, skins: UnsafePointer<Kind>, waters: UnsafePointer<Float>, cover: UnsafePointer<Float>

        func level(_ a: Int, _ b: Int) -> Float { a >= 0 && b >= 0 && a < VillageTerrain.posts && b < VillageTerrain.posts ? levels[b * VillageTerrain.posts + a] : VillageTerrain.deep }
        func skin(_ a: Int, _ b: Int) -> Kind { skins[min(VillageTerrain.posts - 1, max(0, b)) * VillageTerrain.posts + min(VillageTerrain.posts - 1, max(0, a))] }
        // 물 높이. 땅이 물 위로 나와 있으면 dry다.
        func water(_ a: Int, _ b: Int) -> Float { a >= 0 && b >= 0 && a < VillageTerrain.posts && b < VillageTerrain.posts ? waters[b * VillageTerrain.posts + a] : VillageTerrain.sea }
        // 여덟 이웃과 높이가 같은지, 두 기둥 안에 물이 없는지.
        func even(_ a: Int, _ b: Int) -> Bool {
            let level = level(a, b)
            var same = true
            VillageWork.loop(9) { cell in if self.level(a + cell % 3 - 1, b + cell / 3 - 1) != level { same = false } }
            return same
        }
        func arid(_ a: Int, _ b: Int) -> Bool {
            var dry = true
            VillageWork.loop(25) { cell in if water(a + cell % 5 - 2, b + cell / 5 - 2) > VillageTerrain.dry { dry = false } }
            return dry
        }
        // 칸 좌표에서 하늘이 가려진 정도. 블록 사이를 부드럽게 잇는다.
        func shade(_ x: Float, _ z: Float) -> Float {
            let u = x / VillageTerrain.block + Float(VillageTerrain.size) / 2 - 0.5, v = z / VillageTerrain.block + Float(VillageTerrain.size) / 2 - 0.5
            let i = Int(u.rounded(.down)), k = Int(v.rounded(.down)), s = u - Float(i), t = v - Float(k)
            let top = cover[VillageTerrain.index(i, k)] * (1 - s) + cover[VillageTerrain.index(i + 1, k)] * s, low = cover[VillageTerrain.index(i, k + 1)] * (1 - s) + cover[VillageTerrain.index(i + 1, k + 1)] * s
            return top * (1 - t) + low * t
        }
    }
    func read<Result>(_ body: (View) -> Result) -> Result {
        levels.withUnsafeBufferPointer { levels in
            skins.withUnsafeBufferPointer { skins in
                waters.withUnsafeBufferPointer { waters in
                    cover.withUnsafeBufferPointer { cover in body(View(levels: levels.baseAddress!, skins: skins.baseAddress!, waters: waters.baseAddress!, cover: cover.baseAddress!)) }
                }
            }
        }
    }

    // MARK: 도형

    static let chunks = 4

    // 윗면. 색은 땅 그림에서 오므로 꼭짓점에는 자리만 넣는다. 깊은 바다 밑은 보이지 않아 뺀다.
    func tops(_ cx: Int, _ cz: Int) -> VillageMesh {
        var mesh = VillageMesh()
        let span = Self.posts / Self.chunks, h = Self.post / 2
        for b in cz * span..<(cz + 1) * span {
            for a in cx * span..<(cx + 1) * span {
                let y = level(a, b)
                guard y > Self.deep else { continue }
                let x = Self.middle(a), z = Self.middle(b)
                mesh.top((SIMD3(x - h, y, z + h), SIMD3(x + h, y, z + h), SIMD3(x + h, y, z - h), SIMD3(x - h, y, z - h)), reach: Self.half, wet: water(a, b) > y ? 1 : 0)
            }
        }
        return mesh
    }

    // 옆면. 낮은 턱은 풀이 통째로 덮어 비탈처럼 이어지고, 높은 데는 풀 테두리 밑으로 흙이나 바위가 드러난다.
    func sides(_ cx: Int, _ cz: Int, canvas: VillageCanvas) -> VillageMesh {
        var mesh = VillageMesh()
        let span = Self.posts / Self.chunks
        for b in cz * span..<(cz + 1) * span {
            for a in cx * span..<(cx + 1) * span {
                let high = level(a, b)
                guard high > Self.deep else { continue }
                for (da, db) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                    let low = level(a + da, b + db)
                    if low < high { wall(&mesh, a, b, da, db, from: high, to: low, canvas: canvas) }
                }
            }
        }
        return mesh
    }

    private static let sand = (VillageColor.hex(0xF3DFAE), VillageColor.hex(0xE4C98F))
    private static let rock = [VillageColor.hex(0xC4C9C6), VillageColor.hex(0xBBC1BE)]
    private static let soil = [VillageColor.hex(0xC79C72), VillageColor.hex(0xBF9369)]

    private func wall(_ mesh: inout VillageMesh, _ a: Int, _ b: Int, _ da: Int, _ db: Int, from high: Float, to low: Float, canvas: VillageCanvas) {
        let x = Self.middle(a), z = Self.middle(b), h = Self.post / 2, kind = skin(a, b)
        let normal = SIMD3<Float>(Float(da), 0, Float(db)), right = SIMD3<Float>(Float(db), 0, Float(-da))
        let face = SIMD3(x, 0, z) + normal * h, tall = high - low, shade = 1 - 0.26 * self.shade(x, z)
        let turf = kind == .grass || kind == .meadow || kind == .forest || kind == .trail
        // 이웃한 벽과 만나는 안쪽 구석은 어둡다. 낮은 턱은 비탈처럼 빛을 받고 눈도 덮여 줄무늬처럼 도드라지지 않는다.
        func pocket(_ side: Float) -> Bool { level(at: x + right.x * side * 4 + normal.x * 4, z + right.z * side * 4 + normal.z * 4) > low + 0.5 }
        let low4 = tall <= 4, dim: Float = low4 ? 0.95 : 0.86, left: Float = pocket(-1) ? dim : 1, rightSide: Float = pocket(1) ? dim : 1
        // 바닥에 가까울수록 어둡다. 이웃 땅과 만나는 구석이다.
        let depth = 0.26 * min(1, tall / 9), slope = low4 && (kind == .sand || turf)
        func light(_ y: Float) -> Float { shade * (1 - depth + depth * min(1, (y - low) / 9)) }
        func piece(_ from: Float, _ to: Float, _ s: Float, _ e: Float, _ paint: VillageMesh.Paint, _ seed: Float) {
            guard from - to > 0.02 else { return }
            let across = (dx: right * s, dy: right * e)
            func dim(_ at: Float) -> Float { left + (rightSide - left) * (at + 2) / 4 }
            mesh.quad((face + across.dx + SIMD3(0, to, 0), face + across.dy + SIMD3(0, to, 0), face + across.dy + SIMD3(0, from, 0), face + across.dx + SIMD3(0, from, 0)),
                      normal: slope ? simd_normalize(normal * 0.5 + SIMD3(0, 1, 0)) : normal, paint: paint, light: SIMD4(light(to) * dim(s), light(to) * dim(e), light(from) * dim(e), light(from) * dim(s)),
                      offset: SIMD2(Float(((da == 0 ? a : b) % 12) * 4) + s + 2, Float((Int(-from) % 48 + 48) % 48)), span: SIMD2(e - s, min(16, from - to)), seed: seed)
        }
        // 겉 한 겹은 땅 그림의 그 자리 색을 이어 받는다.
        let edge = canvas.tint(x + normal.x * 1.5, z + normal.z * 1.5)
        var y = high
        // 벽의 속. 흙과 바위는 네 칸마다 층이 진다. 옆으로 여덟 칸이 한 덩어리다.
        let cliff = tall >= 11 || kind == .rock
        func body(_ layer: Int) -> (paint: VillageMesh.Paint, seed: Float) {
            let run = (da == 0 ? a : b) + layer % 2, seed = VillageNoise.hash(run / 2 * 5 + da, (da == 0 ? b : a) * 5 + db, layer)
            switch kind {
            case .sand: return (VillageMesh.Paint(color: VillageColor.mix(Self.sand.0, Self.sand.1, min(1, 0.3 + (high - Float(layer) * 4) / 8)), .sand), seed)
            case .bed: return (VillageMesh.Paint(color: edge * 0.88, .sand, .still), seed)
            case .cobble: return (VillageMesh.Paint(color: VillageColor.hex(0xD6CBB6), .plain), seed)
            default:
                let stony = cliff && (kind == .rock || high - Float(layer) * 4 > 5 || VillageNoise.smooth(Float(a + b) / 3, Float(layer) / 1.5, 33) > 0.55)
                return (stony ? VillageMesh.Paint(color: Self.rock[Int(seed * 1.99)], .rock) : VillageMesh.Paint(color: Self.soil[Int(seed * 1.99)], .soil), seed)
            }
        }
        if turf {
            // 풀은 두 칸마다 길이가 조금 다르게 흘러내리고, 짧은 쪽 밑으로 흙이 드러난다.
            let drops = [0, 1].map { low4 ? tall : 2 + (VillageNoise.hash(a * 2 + $0 + da * 7, b * 2 + $0 + db * 5, 35) * 1.99).rounded(.down) }, longest = max(drops[0], drops[1])
            for (index, drop) in drops.enumerated() {
                let s = Float(index) * 2 - 2
                piece(high, high - drop, s, s + 2, VillageMesh.Paint(color: edge * SIMD3(0.92, 0.95, 0.9), .plain, .green), VillageNoise.hash(a + index, b, 36))
                if drop < longest { let (paint, seed) = body(Int(((high - drop) / 4).rounded(.up))); piece(high - drop, high - longest, s, s + 2, paint, seed) }
            }
            y = high - longest
        }
        while y > low + 0.01 {
            let layer = Int((y / 4).rounded(.up)), floor = max(low, Float(layer - 1) * 4), (paint, seed) = body(layer)
            piece(y, floor, -2, 2, paint, seed)
            y = floor
        }
    }
}

// 물의 도형. 바다는 섬 둘레를 덮는 큰 판이고, 연못과 시냇물과 폭포는 기둥마다 만든다. 색과 물결은 재질(VillageShade.water)이 정한다.
nonisolated struct VillageWater: Sendable {
    private(set) var positions: [SIMD3<Float>] = []
    private(set) var normals: [SIMD3<Float>] = []
    // 무늬 자리(xy). 폭포의 앞면은 아래로 흐른다.
    private(set) var coords: [SIMD2<Float>] = []
    // 바다는 등대섬 둘레의 깊이와 물가까지의 거리(마지막 값)만 적는다. 마을 둘레는 그림(VillageCanvas.field)에 있다.
    // 깊이(0에서 1), 뭍에 닿은 변(왼쪽 1, 오른쪽 2, 북쪽 4, 남쪽 8), 떨어지는 물인지(1), 뭍에 닿은 귀퉁이(떨어지는 물은 떨어지는 높이).
    // 물가까지의 거리는 셰이더가 칸 안의 자리(within)에서 센다. 꼭짓점에 적어 두면 뭍이 꺾이는 칸의 세모가 통째로 거품이 된다.
    private(set) var traits: [SIMD4<Float>] = []
    // 연못과 시냇물의 칸 안에서의 자리(0에서 4).
    private(set) var within: [SIMD2<Float>] = []
    private(set) var indices: [UInt32] = []

    // 바다. 섬이 가리는 자리까지 한 장으로 깐다.
    static func sea() -> VillageWater {
        var water = VillageWater()
        // 헤엄쳐 다니는 데는 잘게 나눠 안개와 빛이 고르게 이어지고, 먼바다는 크게 깐다. 등대섬 둘레는 물빛과 거품이 물가를 따라가게 칸마다 나눈다.
        // 금은 바다 끝에서 끝까지 이어진다. 한쪽만 잘게 나누면 맞닿은 데가 벌어져 점점이 비친다.
        func lines(_ middle: Float) -> [Float] {
            let step: Float = 144, near = step * 11, fine = stride(from: middle - 2 - VillageIslet.rim, through: middle + 2 + VillageIslet.rim, by: VillageGrid.cell)
            return ([-5200, -3400, -2300, 2300, 3400, 5200] + stride(from: -near, through: near, by: step).filter { abs($0 - middle) > VillageIslet.rim + 8 } + fine).sorted()
        }
        let xs = lines(VillageIslet.top.x), zs = lines(VillageIslet.top.z)
        func trait(_ x: Float, _ z: Float) -> SIMD4<Float> { let shallow = VillageIslet.water(x, z); return SIMD4(shallow.x, 0, 0, shallow.y) }
        var above = xs.map { trait($0, zs[0]) }
        for (z0, z1) in zip(zs, zs.dropFirst()) {
            let below = xs.map { trait($0, z1) }
            for at in 0..<xs.count - 1 {
                let (x0, x1) = (xs[at], xs[at + 1]), y = VillageTerrain.sea
                water.quad((SIMD3(x0, y, z1), SIMD3(x1, y, z1), SIMD3(x1, y, z0), SIMD3(x0, y, z0)), SIMD3(0, 1, 0), (SIMD2(x0, z1), SIMD2(x1, z1), SIMD2(x1, z0), SIMD2(x0, z0)), (below[at], below[at + 1], above[at + 1], above[at]))
            }
            above = below
        }
        return water
    }

    // 분수처럼 둥근 수반에 담긴 물.
    mutating func basin(_ at: SIMD3<Float>, radius: Float) {
        let count = 24, base = UInt32(positions.count)
        positions.append(at); normals.append(SIMD3(0, 1, 0)); coords.append(SIMD2(at.x, at.z)); traits.append(SIMD4(0.34, 0, 0, 0)); within.append(.zero)
        for index in 0..<count {
            let a = Float(index) / Float(count) * 2 * .pi, p = at + SIMD3(cos(a), 0, sin(a)) * radius
            positions.append(p); normals.append(SIMD3(0, 1, 0)); coords.append(SIMD2(p.x, p.z)); traits.append(SIMD4(0.22, 0, 0, 0)); within.append(.zero)
            indices += [base, base + 1 + UInt32((index + 1) % count), base + 1 + UInt32(index)]
        }
    }

    // 연못, 시냇물, 폭포.
    static func fresh(_ terrain: VillageTerrain) -> VillageWater {
        var water = VillageWater()
        let count = VillageTerrain.posts
        func wet(_ a: Int, _ b: Int) -> Float { let w = terrain.water(a, b); return w > VillageTerrain.sea && w > terrain.level(a, b) ? w : VillageTerrain.dry }
        for b in 1..<count - 1 {
            for a in 1..<count - 1 {
                let level = wet(a, b)
                guard level > VillageTerrain.dry else { continue }
                let x = VillageTerrain.middle(a), z = VillageTerrain.middle(b), h = VillageTerrain.post / 2
                func shore(_ da: Int, _ db: Int) -> Bool { wet(a + da, b + db) == VillageTerrain.dry }
                let sides: Float = (shore(-1, 0) ? 1 : 0) + (shore(1, 0) ? 2 : 0) + (shore(0, -1) ? 4 : 0) + (shore(0, 1) ? 8 : 0)
                let nooks: Float = (shore(-1, -1) ? 1 : 0) + (shore(1, -1) ? 2 : 0) + (shore(-1, 1) ? 4 : 0) + (shore(1, 1) ? 8 : 0)
                // 모서리마다 둘레 네 기둥으로 깊이를 정해 색이 이어지게 한다.
                func corner(_ i: Int, _ k: Int) -> SIMD4<Float> {
                    var depth: Float = 0
                    for (p, q) in [(i - 1, k - 1), (i, k - 1), (i - 1, k), (i, k)] where wet(p, q) > VillageTerrain.dry { depth += level - terrain.level(p, q) }
                    return SIMD4(min(1, depth / 4 / 13), sides, 0, nooks)
                }
                // 낮은 물로 떨어지는 쪽이면 떨어진 뒤의 높이.
                func below(_ da: Int, _ db: Int) -> Float? {
                    let next = max(wet(a + da, b + db), terrain.water(a + da, b + db) == VillageTerrain.sea ? VillageTerrain.sea : VillageTerrain.dry)
                    return next > VillageTerrain.dry && level - next > 1 ? next : nil
                }
                // 떨어지는 앞면은 기둥보다 조금 앞에 선다. 윗면과 앞면을 그만큼 내밀어 물 사이로 바닥이 금처럼 비치지 않게 한다.
                func lip(_ da: Int, _ db: Int) -> Float { below(da, db) == nil ? 0 : 0.35 }
                let west = -h - lip(-1, 0), east = h + lip(1, 0), north = -h - lip(0, -1), south = h + lip(0, 1)
                let rim = [SIMD2(west, south), SIMD2(east, south), SIMD2(east, north), SIMD2(west, north)], top = rim.map { SIMD3(x + $0.x, level, z + $0.y) }, flow = rim.map { SIMD2(x, z) + $0 }
                water.quad((top[0], top[1], top[2], top[3]), SIMD3(0, 1, 0), (flow[0], flow[1], flow[2], flow[3]), (corner(a, b + 1), corner(a + 1, b + 1), corner(a + 1, b), corner(a, b)), within: rim.map { $0 + h })
                for (da, db) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                    guard let next = below(da, db) else { continue }
                    let normal = SIMD3<Float>(Float(da), 0, Float(db)), right = SIMD3<Float>(Float(db), 0, Float(-da)), face = SIMD3(x, 0, z) + normal * (h + 0.35)
                    let from = -h - lip(-db, da), to = h + lip(db, -da), start = face + right * from, end = face + right * to
                    let across = da == 0 ? x : z, turn = right.x + right.z, fall = SIMD4<Float>(0.4, 1, 1, level - next)
                    water.quad((start + SIMD3(0, next, 0), end + SIMD3(0, next, 0), end + SIMD3(0, level, 0), start + SIMD3(0, level, 0)), normal,
                               (SIMD2(across + from * turn, level - next), SIMD2(across + to * turn, level - next), SIMD2(across + to * turn, 0), SIMD2(across + from * turn, 0)), (fall, fall, fall, fall))
                }
            }
        }
        return water
    }

    private mutating func quad(_ corners: (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>, SIMD3<Float>), _ normal: SIMD3<Float>, _ uv: (SIMD2<Float>, SIMD2<Float>, SIMD2<Float>, SIMD2<Float>),
                               _ trait: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>), within spots: [SIMD2<Float>] = [.zero, .zero, .zero, .zero]) {
        let base = UInt32(positions.count)
        positions += [corners.0, corners.1, corners.2, corners.3]
        normals += [normal, normal, normal, normal]
        coords += [uv.0, uv.1, uv.2, uv.3]
        traits += [trait.0, trait.1, trait.2, trait.3]
        within += spots
        indices += [base, base + 1, base + 2, base, base + 2, base + 3]
    }
}
